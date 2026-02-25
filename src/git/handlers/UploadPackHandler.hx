package git.handlers;

import haxe.io.Bytes;
import git.db.UserStore;
import git.auth.AuthMiddleware;
import git.util.HttpResponse;
import git.util.PathUtils;
import git.util.GitProcess;

class UploadPackHandler {

	public static function handle(
		path:String,
		body:Bytes,
		authHeader:String,
		repoBase:String,
		store:UserStore,
		auth:AuthMiddleware
	) {
		var repoPath = PathUtils.extractRepoPath(path, "/git-upload-pack", repoBase);
		if (repoPath == null || !sys.FileSystem.exists(repoPath))
			return HttpResponse.notFound("Repo no encontrado");

		// Auth solo si el repo es privado
		var parts     = PathUtils.extractUserAndRepo(path.substr(0, path.indexOf("/git-upload-pack")));
		var isPrivate = parts != null && store.getRepo(parts.user, parts.repo)?.isPrivate == true;

		if (isPrivate) {
			var authResult = auth.requireBasic(authHeader);
			if (!authResult.ok) return authResult.response;
		}

		var result = GitProcess.runWithInput(["upload-pack", "--stateless-rpc", repoPath], body);
		if (result.exitCode != 0) {
			trace('UploadPack: failed (${result.exitCode}): ${result.stderr}');
			return HttpResponse.serverError('git upload-pack failed: ${result.stderr}');
		}

		return HttpResponse.ok("application/x-git-upload-pack-result", result.stdout);
	}
}
