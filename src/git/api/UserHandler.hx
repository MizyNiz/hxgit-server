package git.api;

import haxe.io.Bytes;
import haxe.Json;
import sys.FileSystem;
import git.db.UserStore;
import git.auth.AuthMiddleware;
import git.util.HttpResponse;

class UserHandler {
	/**
	 * GET /api/users/:username/repos
	 * Publico — devuelve repos del usuario.
	 * Si hay Bearer token y es el mismo usuario, incluye repos privados.
	 */
	public static function handleListRepos(username:String, authHeader:String, store:UserStore, repoBase:String) {
		var isSelf = false;
		if (authHeader != null) {
			var token = git.util.Crypto.extractBearerToken(authHeader);
			if (token != null) {
				var session = store.validateToken(token);
				if (session != null && session.username == username)
					isSelf = true;
			}
		}

		var rows = store.listRepos(username);

		// Filter if theyre not the owner --- IGNORE --- !!
		var visible = isSelf ? rows : rows.filter(r -> !r.isPrivate);

		var host = "localhost:8080"; // client should adjust this
		var result = visible.map(r -> {
			id: r.id,
			owner: r.owner,
			name: r.name,
			description: r.description,
			isPrivate: r.isPrivate,
			cloneUrl: '/repos/${r.owner}/${r.name}.git'
		});

		return HttpResponse.json(200, {ok: true, repos: result});
	}

	/**
	 * GET /api/users/:username/profile
	 * Publico — devuelve info del perfil.
	 */
	public static function handleGetProfile(username:String, store:UserStore) {
		var user = store.getUser(username);
		if (user == null)
			return HttpResponse.notFound('Usuario "$username" no encontrado');

		return HttpResponse.json(200, {
			ok: true,
			username: user.username,
			displayName: user.displayName,
			bio: user.bio,
			isAdmin: user.isAdmin
		});
	}

	/**
	 * PATCH /api/users/:username/profile
	 * Bearer token requerido, solo el propio usuario.
	 * Body: { displayName?, bio? }
	 */
	public static function handleUpdateProfile(username:String, body:Bytes, authHeader:String, store:UserStore, auth:AuthMiddleware) {
		var authResult = auth.requireBearer(authHeader);
		if (!authResult.ok)
			return authResult.response;

		if (authResult.username != username)
			return HttpResponse.json(403, {error: "Solo puedes editar tu propio perfil"});

		var data:Dynamic;
		try {
			data = Json.parse(body.toString());
		} catch (_:Dynamic)
			return HttpResponse.badRequest("Body debe ser JSON");

		var displayName:String = data.displayName != null ? Std.string(data.displayName) : "";
		var bio:String = data.bio != null ? Std.string(data.bio) : "";

		if (bio.length > 1024)
			bio = bio.substr(0, 1024);
		if (displayName.length > 64)
			displayName = displayName.substr(0, 64);

		store.updateProfile(authResult.userId, displayName, bio);

		return HttpResponse.json(200, {
			ok: true,
			username: username,
			displayName: displayName,
			bio: bio
		});
	}
}
