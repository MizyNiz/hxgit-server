package git.handlers;

import haxe.Json;
import haxe.io.Bytes;
import git.db.UserStore;
import git.auth.AuthMiddleware;
import git.util.HttpResponse;
import git.util.PathUtils;

/**
 * PATCH /repos/:user/:repo/privacy
 * Header: Authorization: Bearer <token>
 * Body:   { "keep_private": true } o { "keep_private": false }
 *
 * Solo el owner puede cambiar la visibilidad.
 */
class RepoPrivacyHandler {
	public static function handle(path:String, body:Bytes, authHeader:String, store:UserStore, auth:AuthMiddleware) {
		var authResult = auth.requireBearer(authHeader);
		if (!authResult.ok)
			return authResult.response;

		var basePath = path.endsWith("/privacy") ? path.substr(0, path.length - "/privacy".length) : path;

		var parts = PathUtils.extractUserAndRepo(basePath);
		if (parts == null)
			return HttpResponse.badRequest("URL invalida");

		if (authResult.username != parts.user)
			return HttpResponse.json(403, {error: "Solo el owner puede cambiar la visibilidad"});

		if (!store.repoExists(parts.user, parts.repo))
			return HttpResponse.notFound('Repo "${parts.user}/${parts.repo}" no encontrado');

		var data:Dynamic;
		try {
			data = Json.parse(body.toString());
		} catch (_:Dynamic)
			return HttpResponse.badRequest("Body debe ser JSON: { \"keep_private\": true/false }");

		if (data.keep_private == null)
			return HttpResponse.badRequest("Se requiere el campo \"keep_private\" (true o false)");

		var isPrivate:Bool = data.keep_private == true;
		store.setRepoPrivacy(parts.user, parts.repo, isPrivate);

		trace('Privacy actualizada: ${parts.user}/${parts.repo} -> ${isPrivate ? "privado" : "publico"}');

		return HttpResponse.json(200, {
			ok: true,
			owner: parts.user,
			name: parts.repo,
			keep_private: isPrivate
		});
	}
}
