package git.handlers;

import sys.FileSystem;
import haxe.Json;
import haxe.io.Bytes;
import git.db.UserStore;
import git.auth.AuthMiddleware;
import git.util.HttpResponse;
import git.util.PathUtils;
import git.util.GitProcess;

/**
 * POST /repos/:user/:repo
 * Body JSON opcional: { "description": "...", "keep_private": true }
 * Default: publico
 */
class CreateRepoHandler {
	public static function handle(path:String, body:Bytes, authHeader:String, repoBase:String, store:UserStore, auth:AuthMiddleware) {
		var authResult = auth.requireBearer(authHeader);
		if (!authResult.ok)
			return authResult.response;

		var parts = PathUtils.extractUserAndRepo(path);
		if (parts == null)
			return HttpResponse.badRequest("URL invalida. Formato: /repos/:user/:repo");

		if (authResult.username != parts.user)
			return HttpResponse.json(403, {error: "Solo puedes crear repos bajo tu propio usuario"});

		if (store.repoExists(parts.user, parts.repo))
			return HttpResponse.conflict('El repo "${parts.user}/${parts.repo}" ya existe');

		var isPrivate = false;
		var description = "";
		if (body != null && body.length > 0) {
			try {
				var data:Dynamic = Json.parse(body.toString());
				if (data.keep_private == true)
					isPrivate = true;
				if (data.description != null)
					description = Std.string(data.description);
			} catch (_:Dynamic) {} // body invalido
		}

		var userDir = repoBase + "/" + parts.user;
		var repoPath = userDir + "/" + parts.repo + ".git";

		if (!FileSystem.exists(userDir))
			FileSystem.createDirectory(userDir);

		var result = GitProcess.run(["init", "--bare", repoPath]);
		if (result.exitCode != 0) {
			trace('CreateRepo: git init --bare failed: ${result.stderr}');
			return HttpResponse.serverError('git init --bare fallo: ${result.stderr}');
		}

		store.createRepo(parts.user, parts.repo, description, isPrivate);

		trace('Repo creado: ${parts.user}/${parts.repo} (${isPrivate ? "privado" : "publico"})');

		return HttpResponse.json(201, {
			ok: true,
			owner: parts.user,
			name: parts.repo,
			description: description,
			keep_private: isPrivate,
			cloneUrl: 'http://<host>/repos/${parts.user}/${parts.repo}.git'
		});
	}

	public static function handleCreateBranch(repoUrl:String, branch:String) {
		if (repoUrl == null || repoUrl == "" || branch == null || branch == "")
			return HttpResponse.badRequest("Faltan repoUrl o branch");

		var repoPath = repoUrl;
		if (repoPath.indexOf("/repos/") >= 0) {
			repoPath = repoPath.substr(repoPath.indexOf("/repos/"));
		}
		if (repoPath.startsWith("/"))
			repoPath = repoPath.substr(1);
		repoPath = sys.FileSystem.absolutePath(repoPath);

		if (!sys.FileSystem.exists(repoPath))
			return HttpResponse.notFound("Repo no existe en disco: " + repoPath);

		var base = "master";
		var rHead = GitProcess.run(["--git-dir=" + repoPath, "rev-parse", "master"]);
		if (rHead.exitCode != 0) {
			var rHead2 = GitProcess.run(["--git-dir=" + repoPath, "rev-parse", "HEAD"]);
			if (rHead2.exitCode == 0) {
				base = "HEAD";
			} else {
				return HttpResponse.serverError("El repo está vacío, haz un push antes de crear ramas.");
			}
		}

		var r = GitProcess.run(["--git-dir=" + repoPath, "branch", branch, base]);
		if (r.exitCode != 0)
			return HttpResponse.serverError("Error creando branch: " + r.stderr.toString());

		return HttpResponse.json(200, {ok: true, branch: branch, repoPath: repoPath});
	}
}
