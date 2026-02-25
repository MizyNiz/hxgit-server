package git.handlers;

import haxe.io.Bytes;
import git.db.UserStore;
import git.auth.AuthMiddleware;
import git.util.HttpResponse;
import git.util.PathUtils;
import git.util.GitProcess;

class ReceivePackHandler {
	public static function handle(path:String, body:Bytes, authHeader:String, repoBase:String, store:UserStore, auth:AuthMiddleware) {
		var authResult = auth.requireBasic(authHeader);
		if (!authResult.ok)
			return authResult.response;

		var repoPath = PathUtils.extractRepoPath(path, "/git-receive-pack", repoBase);
		if (repoPath == null || !sys.FileSystem.exists(repoPath))
			return HttpResponse.notFound("Repo no encontrado");

		var parts = PathUtils.extractUserAndRepo(path.substr(0, path.indexOf("/git-receive-pack")));
		if (parts != null && authResult.username != parts.user)
			return HttpResponse.json(403, {error: "Solo el owner puede hacer push"});

		var result = GitProcess.runWithInput(["receive-pack", "--stateless-rpc", repoPath], body);
		if (result.exitCode != 0) {
			trace('ReceivePack: failed (${result.exitCode}): ${result.stderr}');
			return HttpResponse.serverError('git receive-pack failed: ${result.stderr}');
		}

		return HttpResponse.ok("application/x-git-receive-pack-result", result.stdout);
	}
}
