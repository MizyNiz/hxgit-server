package git.auth;

import git.db.UserStore;
import git.util.Crypto;
import git.util.HttpResponse;

typedef AuthResult = {
	ok:Bool,
	?userId:Int,
	?username:String,
	?isAdmin:Bool,
	?response:Response
}

class AuthMiddleware {
	var store:UserStore;

	public function new(store:UserStore)
		this.store = store;

	/**
	 * Valida Bearer token.
	 * Verifica: firma JWT + usuario existe en BD + no esta baneado.
	 */
	public function requireBearer(authHeader:String):AuthResult {
		var token = Crypto.extractBearerToken(authHeader);
		if (token == null)
			return fail(HttpResponse.unauthorized("Se requiere Bearer token"));

		var session = store.validateToken(token);
		if (session == null)
			return fail(HttpResponse.unauthorized("Token invalido, expirado, o usuario no existe"));

		// Usuario baneado — dar razon en el error
		if (session.banReason != null)
			return fail(HttpResponse.json(403, {
				error: "Tu cuenta ha sido suspendida",
				reason: session.banReason
			}));

		return {
			ok: true,
			userId: session.userId,
			username: session.username,
			isAdmin: session.isAdmin
		};
	}

	/**
	 * Valida Basic auth (para operaciones git).
	 * Verifica: password correcto + usuario existe + no esta baneado.
	 */
	public function requireBasic(authHeader:String):AuthResult {
		var creds = Crypto.decodeBasicAuth(authHeader);
		if (creds == null)
			return fail(HttpResponse.unauthorized("Se requiere autenticacion Basic"));

		var user = store.authenticate(creds.user, creds.pass);
		if (user == null)
			return fail(HttpResponse.unauthorized("Credenciales incorrectas"));

		// Verificar ban despues de autenticar
		if (store.isUserBanned(user.id))
			return fail(HttpResponse.json(403, {error: "Tu cuenta ha sido suspendida"}));

		return {
			ok: true,
			userId: user.id,
			username: user.username,
			isAdmin: user.isAdmin
		};
	}

	/** Solo para rutas de admin */
	public function requireAdmin(authHeader:String):AuthResult {
		var result = requireBearer(authHeader);
		if (!result.ok)
			return result;
		if (!result.isAdmin)
			return fail(HttpResponse.json(403, {error: "Se requieren permisos de admin"}));
		return result;
	}

	static inline function fail(r:Response):AuthResult
		return {ok: false, response: r};
}
