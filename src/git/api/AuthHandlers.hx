package git.api;

import haxe.io.Bytes;
import haxe.Json;
import git.db.UserStore;
import git.util.HttpResponse;
import git.util.Crypto;

class RegisterHandler {
	public static function handle(body:Bytes, store:UserStore) {
		var data:Dynamic;
		try {
			data = Json.parse(body.toString());
		} catch (_:Dynamic)
			return HttpResponse.badRequest("Body debe ser JSON valido");

		var username:String = data.username;
		var password:String = data.password;
		if (username == null || password == null)
			return HttpResponse.badRequest("Se requieren username y password");

		var result = store.register(username, password);
		if (!result.ok)
			return HttpResponse.conflict(result.error);

		return HttpResponse.json(201, {ok: true, userId: result.userId, username: username});
	}
}

class LoginHandler {
	public static function handle(body:Bytes, store:UserStore) {
		var data:Dynamic;
		try {
			data = Json.parse(body.toString());
		} catch (_:Dynamic)
			return HttpResponse.badRequest("Body debe ser JSON valido");

		var username:String = data.username;
		var password:String = data.password;
		if (username == null || password == null)
			return HttpResponse.badRequest("Se requieren username y password");

		var user = store.authenticate(username, password);
		if (user == null)
			return HttpResponse.unauthorized("Credenciales incorrectas");

		var token = store.createToken(user.id, user.username);
		if (token == null)
			return HttpResponse.serverError("No se pudo crear el token");

		return HttpResponse.json(200, {
			ok: true,
			token: token,
			username: user.username,
			userId: user.id,
			expiresIn: "30 days"
		});
	}
}

class LogoutHandler {
	public static function handle(authHeader:String, store:UserStore) {
		// var token = Crypto.extractBearerToken(authHeader);
		// if (token == null) return HttpResponse.badRequest("No hay token que invalidar");
		// store.revokeToken(token);
		// return HttpResponse.json(200, {ok: true, message: "Sesion cerrada"});
		return HttpResponse.json(501, {ok: true, message: "Logout no implementado (tokens JWT no se pueden revocar)"});
	}
}
