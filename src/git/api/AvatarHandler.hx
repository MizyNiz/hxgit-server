package git.api;

import sys.FileSystem;
import sys.io.File;
import haxe.io.Bytes;
import git.db.UserStore;
import git.auth.AuthMiddleware;
import git.util.HttpResponse;

/**
 * Manejo de avatares de usuario.
 *
 * POST /api/users/:username/avatar
 *   Header: Authorization: Bearer <token>
 *   Body: bytes raw de la imagen (PNG o JPG)
 *   Query: ?format=png (opcional, default png)
 *
 *   Guarda en: public/users/<username>.png
 *   Respuesta: { ok: true, url: "/public/users/<username>.png" }
 *
 * GET /public/users/:username.png
 *   Sirve la imagen directamente (no requiere auth)
 *
 * Limites:
 *   - Maximo 2MB
 *   - Solo PNG y JPG (detectado por magic bytes, no por extension)
 */
class AvatarHandler {
	static inline var MAX_SIZE = 2 * 1024 * 1024; // 2MB
	static inline var AVATAR_DIR = "public/users";

	public static function handleUpload(username:String, body:Bytes, authHeader:String, auth:AuthMiddleware) {
		var authResult = auth.requireBearer(authHeader);
		if (!authResult.ok)
			return authResult.response;

		if (authResult.username != username)
			return HttpResponse.json(403, {error: "Solo puedes cambiar tu propio avatar"});

		if (body == null || body.length == 0)
			return HttpResponse.badRequest("Body vacio — envia los bytes de la imagen");

		if (body.length > MAX_SIZE)
			return HttpResponse.badRequest('Imagen demasiado grande (max 2MB, recibido ${body.length} bytes)');

		var format = detectImageFormat(body);
		if (format == null)
			return HttpResponse.badRequest("Formato no soportado. Envia PNG o JPG");

		if (!FileSystem.exists(AVATAR_DIR))
			FileSystem.createDirectory(AVATAR_DIR);

		var savePath = '$AVATAR_DIR/$username.png';

		try {
			File.saveBytes(savePath, body);
		} catch (e:Dynamic) {
			trace('Avatar save error: $e');
			return HttpResponse.serverError("No se pudo guardar el avatar");
		}

		trace('Avatar actualizado: $savePath (${body.length} bytes, $format)');

		return HttpResponse.json(200, {
			ok: true,
			username: username,
			url: '/public/users/$username.png',
			format: format,
			size: body.length
		});
	}

	/** Sirve un archivo de avatar estatico */
	public static function handleServe(username:String) {
		if (username == null || username.indexOf("..") >= 0 || username.indexOf("/") >= 0)
			return HttpResponse.notFound();

		var filePath = '$AVATAR_DIR/$username.png';

		if (!FileSystem.exists(filePath))
			return HttpResponse.notFound('Avatar no encontrado para "$username"');

		try {
			var bytes = File.getBytes(filePath);
			return HttpResponse.ok("image/png", bytes);
		} catch (e:Dynamic) {
			return HttpResponse.serverError("No se pudo leer el avatar");
		}
	}

	/** Detecta PNG o JPG por magic bytes */
	static function detectImageFormat(data:Bytes):Null<String> {
		if (data.length < 4)
			return null;
		// PNG: 89 50 4E 47
		if (data.get(0) == 0x89 && data.get(1) == 0x50 && data.get(2) == 0x4E && data.get(3) == 0x47)
			return "png";
		// JPG: FF D8 FF
		if (data.get(0) == 0xFF && data.get(1) == 0xD8 && data.get(2) == 0xFF)
			return "jpg";
		// WEBP: 52 49 46 46 ?? ?? ?? ?? 57 45 42 50
		if (data.get(0) == 0x52 && data.get(1) == 0x49 && data.get(2) == 0x46 && data.get(3) == 0x46 && data.length > 12 && data.get(8) == 0x57
			&& data.get(9) == 0x45 && data.get(10) == 0x42 && data.get(11) == 0x50)
			return "webp";
		// gif (animados !!): 47 49 46 38
		if (data.get(0) == 0x47 && data.get(1) == 0x49 && data.get(2) == 0x46 && data.get(3) == 0x38)
			return "gif";

		if (data.get(0) == 0x42 && data.get(1) == 0x4D)
			return "bmp";

		return null;
	}
}
