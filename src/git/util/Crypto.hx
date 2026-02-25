package git.util;

import haxe.crypto.Sha256;

/**
 * Hashing de passwords con pepper + salt.
 *
 * Hash = SHA-256(pepper + ":" + salt + ":" + password)
 *
 *   pepper  — secreto global del .env (APP_PEPPER), nunca va a la BD
 *   salt    — 32 bytes random por usuario, guardado en la BD
 *
 * Si alguien roba la BD sin el .env no puede crackear los hashes.
 * Si dos usuarios tienen la misma password, sus hashes son distintos (por el salt).
 */
class Crypto {

	static var _pepper:String = null;

	public static function init(pepper:String) {
		if (pepper == null || pepper.length < 16)
			throw "APP_PEPPER debe tener al menos 16 caracteres";
		_pepper = pepper;
	}

	public static function generateSalt():String return randomHex(32);

	public static function hashPassword(password:String, salt:String):String {
		if (_pepper == null) throw "Crypto.init() no fue llamado";
		return Sha256.encode(_pepper + ":" + salt + ":" + password);
	}

	public static function verifyPassword(password:String, salt:String, storedHash:String):Bool
		return hashPassword(password, salt) == storedHash;

	public static function decodeBasicAuth(header:String):{user:String, pass:String} {
		if (header == null || !header.startsWith("Basic ")) return null;
		var decoded:String;
		try { decoded = haxe.crypto.Base64.decode(header.substr(6)).toString(); }
		catch (_:Dynamic) return null;
		var colon = decoded.indexOf(":");
		if (colon <= 0) return null;
		return {user: decoded.substr(0, colon), pass: decoded.substr(colon + 1)};
	}

	public static function extractBearerToken(header:String):Null<String> {
		if (header == null || !header.startsWith("Bearer ")) return null;
		return header.substr(7);
	}

	static function randomHex(bytes:Int):String {
		var buf = new StringBuf();
		for (_ in 0...bytes)
			buf.add(StringTools.hex(Std.int(Math.random() * 256), 2).toLowerCase());
		return buf.toString();
	}
}
