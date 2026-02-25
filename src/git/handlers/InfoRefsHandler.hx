package git.handlers;

import haxe.io.Bytes;
import haxe.io.BytesOutput;
import haxe.ds.StringMap;
import git.db.UserStore;
import git.auth.AuthMiddleware;
import git.util.HttpResponse;
import git.util.PathUtils;
import git.util.GitProcess;

class InfoRefsHandler {
	public static function handle(path:String, query:StringMap<String>, authHeader:String, repoBase:String, store:UserStore, auth:AuthMiddleware) {
		var service = query.get("service");
		trace('InfoRefs: path=$path service=$service auth=${authHeader != null ? "si" : "no"}');

		var repoPath = PathUtils.extractRepoPath(path, "/info/refs", repoBase);
		trace('InfoRefs: repoPath=$repoPath');
		if (repoPath == null)
			return HttpResponse.notFound("URL de repo invalida");

		var parts = PathUtils.extractUserAndRepo(path.substr(0, path.indexOf("/info/refs")));

		var isPush = (service == "git-receive-pack");
		var isPrivate = parts != null && store.getRepo(parts.user, parts.repo)?.isPrivate == true;
		var needsAuth = isPush || isPrivate;

		if (needsAuth) {
			var authResult = auth.requireBasic(authHeader);
			if (!authResult.ok) {
				trace('InfoRefs: auth requerida y fallida (push=$isPush private=$isPrivate)');
				return authResult.response;
			}
			if (isPush && parts != null && authResult.username != parts.user)
				return HttpResponse.json(403, {error: "Solo el owner puede hacer push"});
		}

		if (!sys.FileSystem.exists(repoPath)) {
			trace('InfoRefs: repo no existe en disco: $repoPath');
			return HttpResponse.notFound('Repo no encontrado');
		}

		if (service == null || (service != "git-upload-pack" && service != "git-receive-pack"))
			return HttpResponse.badRequest('Unsupported service: $service');

		var subCmd = (service == "git-upload-pack") ? "upload-pack" : "receive-pack";
		var result = GitProcess.run([subCmd, "--stateless-rpc", "--advertise-refs", repoPath]);

		if (result.exitCode != 0) {
			trace('InfoRefs: git $subCmd failed (${result.exitCode}): ${result.stderr}');
			return HttpResponse.serverError('git $subCmd failed: ${result.stderr}');
		}

		var header = PathUtils.pktLine("# service=" + service + "\n") + "0000";
		var out = new BytesOutput();
		out.write(Bytes.ofString(header));
		out.write(result.stdout);

		trace('InfoRefs: OK ${out.length}b');

		var contentType = (service == "git-upload-pack") ? "application/x-git-upload-pack-advertisement" : "application/x-git-receive-pack-advertisement";

		return HttpResponse.ok(contentType, out.getBytes());
	}
}
