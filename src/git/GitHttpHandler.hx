package git;

import haxe.io.Bytes;
import haxe.ds.StringMap;
import git.auth.AuthMiddleware;
import git.db.UserStore;
import git.util.HttpResponse;
import git.handlers.InfoRefsHandler;
import git.handlers.UploadPackHandler;
import git.handlers.ReceivePackHandler;
import git.handlers.CreateRepoHandler;
import git.handlers.RepoPrivacyHandler;
import git.handlers.StaticHandler;
import git.api.AuthHandlers;
import git.api.AvatarHandler;
import git.api.BanHandler;
import git.api.UserHandler;
import git.api.UsersHandler;
import git.api.RepoViewHandler;

/**
 * Router principal de hxgit.
 *
 * ── Auth ──────────────────────────────────────────────
 *   POST /api/auth/register
 *   POST /api/auth/login
 *   POST /api/auth/logout
 *
 * ── Users ─────────────────────────────────────────────
 *   GET  /api/users                          — lista de usuarios
 *   GET  /api/users/:u/profile               — perfil público
 *   PATCH /api/users/:u/profile              — editar perfil (Bearer)
 *   GET  /api/users/:u/repos                 — repos del usuario
 *   POST /api/users/:u/avatar                — subir avatar (Bearer)
 *
 * ── Repos CRUD ────────────────────────────────────────
 *   POST  /repos/:u/:r                       — crear repo (Bearer)
 *   PATCH /repos/:u/:r/privacy               — cambiar visibilidad (Bearer)
 *
 * ── Repo view ─────────────────────────────────────────
 *   GET /api/repos/:u/:r/info
 *   GET /api/repos/:u/:r/branches
 *   GET /api/repos/:u/:r/commits?ref=&limit=
 *   GET /api/repos/:u/:r/tree?ref=&path=
 *   GET /api/repos/:u/:r/blob?ref=&path=
 *
 * ── Admin ─────────────────────────────────────────────
 *   POST /api/admin/ban
 *   POST /api/admin/unban
 *
 * ── Git Smart HTTP (con y sin /repos/) ────────────────
 *   GET  .../:r.git/info/refs
 *   POST .../:r.git/git-upload-pack
 *   POST .../:r.git/git-receive-pack
 *
 * ── Avatares públicos ──────────────────────────────────
 *   GET /public/users/:u.png
 *
 * ── Estáticos (SPA) ───────────────────────────────────
 *   GET /* → public/web/
 */
class GitHttpHandler {
	var repoBase:String;
	var store:UserStore;
	var auth:AuthMiddleware;

	public function new(repoBase:String, store:UserStore) {
		this.repoBase = repoBase;
		this.store = store;
		this.auth = new AuthMiddleware(store);
	}

	public function handleRequest(path:String, method:String, query:StringMap<String>, headers:StringMap<String>, body:Bytes):Response {
		var ah = headers.get("authorization");

		if (path == "/api/auth/register" && method == "POST")
			return RegisterHandler.handle(body, store);
		if (path == "/api/auth/login" && method == "POST")
			return LoginHandler.handle(body, store);
		if (path == "/api/auth/logout" && method == "POST")
			return LogoutHandler.handle(ah, store);

		if (path == "/api/admin/ban" && method == "POST")
			return BanHandler.handleBan(body, ah, store, auth);
		if (path == "/api/admin/unban" && method == "POST")
			return BanHandler.handleUnban(body, ah, store, auth);

		if (path == "/api/users" && method == "GET")
			return UsersHandler.handleList(store.db);

		if (path.startsWith("/api/users/")) {
			var rest = path.substr("/api/users/".length);
			var slash = rest.indexOf("/");
			var username = slash > 0 ? rest.substr(0, slash) : rest;
			var sub = slash > 0 ? rest.substr(slash + 1) : "";

			if (method == "GET") {
				if (sub == "")
					return UserHandler.handleGetProfile(username, store);
				if (sub == "profile")
					return UserHandler.handleGetProfile(username, store);
				if (sub == "repos")
					return UserHandler.handleListRepos(username, ah, store, repoBase);
			}
			if (sub == "profile" && method == "PATCH")
				return UserHandler.handleUpdateProfile(username, body, ah, store, auth);
			if (sub == "avatar" && method == "POST")
				return AvatarHandler.handleUpload(username, body, ah, auth);
		}
		if (path.startsWith("/api/repos/") && method == "GET") {
			var rest = path.substr("/api/repos/".length);
			var parts = rest.split("/");
			if (parts.length >= 3) {
				var user = parts[0];
				var repo = parts[1];
				var sub = parts.slice(2).join("/");
				if (sub == "info")
					return RepoViewHandler.handleInfo(user, repo, repoBase, store, ah, auth);
				if (sub == "branches")
					return RepoViewHandler.handleBranches(user, repo, repoBase, store, ah, auth);
				if (sub == "commits")
					return RepoViewHandler.handleCommits(user, repo, query, repoBase, store, ah, auth);
				if (sub == "tree")
					return RepoViewHandler.handleTree(user, repo, query, repoBase, store, ah, auth);
				if (sub == "blob")
					return RepoViewHandler.handleBlob(user, repo, query, repoBase, store, ah, auth);
			}
		}

		if (path == "/api/repos/create-branch" && method == "POST") {
			try {
				var data = haxe.Json.parse(body.toString());
				var repoUrl = data.repoUrl;
				var branch = data.branch;
				return CreateRepoHandler.handleCreateBranch(repoUrl, branch);
			} catch (e:Dynamic) {
				return HttpResponse.badRequest("JSON inválido o campos faltantes");
			}
		}

		if (path.endsWith("/info/refs"))
			return InfoRefsHandler.handle(path, query, ah, repoBase, store, auth);
		if (path.endsWith("/git-upload-pack")) {
			if (method != "POST")
				return HttpResponse.methodNotAllowed();
			return UploadPackHandler.handle(path, body, ah, repoBase, store, auth);
		}
		if (path.endsWith("/git-receive-pack")) {
			if (method != "POST")
				return HttpResponse.methodNotAllowed();
			return ReceivePackHandler.handle(path, body, ah, repoBase, store, auth);
		}
		if (path.startsWith("/repos/")) {
			if (method == "PATCH" && path.endsWith("/privacy"))
				return RepoPrivacyHandler.handle(path, body, ah, store, auth);
			if (method == "POST")
				return CreateRepoHandler.handle(path, body, ah, repoBase, store, auth);
		}

		if (path.startsWith("/public/users/") && method == "GET") {
			var file = path.substr("/public/users/".length);
			var username = file.endsWith(".png") ? file.substr(0, file.length - 4) : file;
			return AvatarHandler.handleServe(username);
		}

		if (method == "GET") {
			var sr = StaticHandler.handle(path);
			if (sr != null)
				return sr;
		}

		trace('404: $method $path');
		return HttpResponse.notFound();
	}
}
