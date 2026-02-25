package git.util;

import haxe.crypto.Sha256;
import haxe.crypto.Hmac;
import haxe.io.Bytes;
import haxe.Json;

/**
 * JWT minimalista — HS256 (HMAC-SHA256).
 *
 * Formato: base64url(header) + "." + base64url(payload) + "." + base64url(signature)
 *
 * Payload contiene: { sub, username, exp }
 *   sub      = userId (Int)
 *   username = string
 *   exp      = timestamp de expiracion en SEGUNDOS (standard JWT)
 *
 * Configurar en .env:
 *   JWT_SECRET=un_string_largo_y_aleatorio
 *
 * Si el secreto cambia, todos los tokens existentes quedan invalidos automaticamente.
 */
class JWT {
	static var _secret:Bytes = null;

	public static function init(secret:String) {
		if (secret == null || secret.length < 16)
			throw "JWT_SECRET debe tener al menos 16 caracteres";
		_secret = Bytes.ofString(secret);
	}

	/**
	 * Genera un token JWT valido por `ttlDays` dias.
	 * Devuelve el token string.
	 */
	public static function sign(userId:Int, username:String, ttlDays:Int = 30):String {
		if (_secret == null)
			throw "JWT.init() no fue llamado";

		var header = b64url(Bytes.ofString('{"alg":"HS256","typ":"JWT"}'));
		var expSecs = Std.int(Date.now().getTime() / 1000) + ttlDays * 24 * 60 * 60;
		var payload = b64url(Bytes.ofString(Json.stringify({
			sub: userId,
			username: username,
			exp: expSecs
		})));

		var sig = sign256('$header.$payload');
		return '$header.$payload.$sig';
	}

	/**
	 * Verifica un token JWT.
	 * Devuelve { userId, username } si es valido.
	 * Lanza excepcion string si es invalido o expirado.
	 */
	public static function verify(token:String):{userId:Int, username:String} {
		if (_secret == null)
			throw "JWT.init() no fue llamado";
		if (token == null)
			throw "Token nulo";

		var parts = token.split(".");
		if (parts.length != 3)
			throw "Formato JWT invalido";

		var expected = sign256('${parts[0]}.${parts[1]}');
		if (!constTimeEq(expected, parts[2]))
			throw "Firma invalida";

		var payload:Dynamic;
		try {
			payload = Json.parse(b64urlDecode(parts[1]).toString());
		} catch (_:Dynamic)
			throw "Payload JWT invalido";

		var nowSecs = Std.int(Date.now().getTime() / 1000);
		if ((payload.exp : Int) < nowSecs)
			throw "Token expirado";

		return {userId: (payload.sub : Int), username: (payload.username : String)};
	}

	static function sign256(data:String):String {
		var hmac = new Hmac(SHA256);
		return b64url(hmac.make(_secret, Bytes.ofString(data)));
	}

	/** Base64url encode (sin padding) */
	static function b64url(data:Bytes):String {
		return haxe.crypto.Base64.encode(data).split("+").join("-").split("/").join("_").split("=").join("");
	}

	/** Base64url decode */
	static function b64urlDecode(s:String):Bytes {
		var pad = s.length % 4;
		if (pad == 2)
			s += "==";
		else if (pad == 3)
			s += "=";
		s = s.split("-").join("+").split("_").join("/");
		return haxe.crypto.Base64.decode(s);
	}

	/**
	 * Comparacion en tiempo constante — previene timing attacks.
	 * Nunca cortar el loop antes de comparar todos los chars.
	 */
	static function constTimeEq(a:String, b:String):Bool {
		if (a.length != b.length)
			return false;
		var diff = 0;
		for (i in 0...a.length)
			diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
		return diff == 0;
	}
}
