package git.api;

import haxe.io.Bytes;
import haxe.Json;
import git.db.UserStore;
import git.auth.AuthMiddleware;
import git.util.HttpResponse;

/**
 * POST /api/admin/ban
 * Header: Authorization: Bearer <token admin>
 * Body:   { "username": "alice", "reason": "spam" }
 *
 * POST /api/admin/unban
 * Header: Authorization: Bearer <token admin>
 * Body:   { "username": "alice" }
 */
class BanHandler {

	public static function handleBan(body:Bytes, authHeader:String, store:UserStore, auth:AuthMiddleware) {
		var authResult = auth.requireAdmin(authHeader);
		if (!authResult.ok) return authResult.response;

		var data:Dynamic;
		try { data = Json.parse(body.toString()); }
		catch (_:Dynamic) return HttpResponse.badRequest("Body debe ser JSON valido");

		var username:String = data.username;
		var reason:String   = data.reason != null ? Std.string(data.reason) : "Sin razon especificada";

		if (username == null) return HttpResponse.badRequest("Se requiere username");

		var result = store.banUser(username, reason, true);
		if (!result.ok) return HttpResponse.badRequest(result.error);

		return HttpResponse.json(200, {ok: true, banned: username, reason: reason});
	}

	public static function handleUnban(body:Bytes, authHeader:String, store:UserStore, auth:AuthMiddleware) {
		var authResult = auth.requireAdmin(authHeader);
		if (!authResult.ok) return authResult.response;

		var data:Dynamic;
		try { data = Json.parse(body.toString()); }
		catch (_:Dynamic) return HttpResponse.badRequest("Body debe ser JSON valido");

		var username:String = data.username;
		if (username == null) return HttpResponse.badRequest("Se requiere username");

		var result = store.unbanUser(username, true);
		if (!result.ok) return HttpResponse.badRequest(result.error);

		return HttpResponse.json(200, {ok: true, unbanned: username});
	}
}
