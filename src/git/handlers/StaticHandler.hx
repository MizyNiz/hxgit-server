package git.handlers;

import sys.FileSystem;
import sys.io.File;
import haxe.io.Bytes;
import git.util.HttpResponse;

/**
 * Sirve archivos estaticos desde public/web/.
 * Rutas:
 *   GET /         -> public/web/index.html
 *   GET /app.js   -> public/web/app.js
 *   GET /style.css -> public/web/style.css
 *   etc.
 */
class StaticHandler {
	static var BASE = "public/web";

	public static function handle(path:String):Null<Response> {
		// Solo GET de rutas que no son API ni git
		var filePath = if (path == "/" || path == "") BASE + "/index.html" else BASE + path;

		if (filePath.indexOf("..") >= 0)
			return HttpResponse.badRequest("Ruta invalida");

		if (!FileSystem.exists(filePath) || FileSystem.isDirectory(filePath)) {
			filePath = BASE + "/index.html";
			if (!FileSystem.exists(filePath))
				return null; // dejar que el router devuelva 404
		}

		var bytes:Bytes;
		try {
			bytes = File.getBytes(filePath);
		} catch (_:Dynamic)
			return null;

		var mime = getMime(filePath);
		return HttpResponse.ok(mime, bytes);
	}

	static function getMime(path:String):String {
		if (path.endsWith(".html"))
			return "text/html; charset=utf-8";
		if (path.endsWith(".css"))
			return "text/css; charset=utf-8";
		if (path.endsWith(".js"))
			return "application/javascript; charset=utf-8";
		if (path.endsWith(".png"))
			return "image/png";
		if (path.endsWith(".jpg") || path.endsWith(".jpeg"))
			return "image/jpeg";
		if (path.endsWith(".svg"))
			return "image/svg+xml";
		if (path.endsWith(".ico"))
			return "image/x-icon";
		if (path.endsWith(".json"))
			return "application/json";
		return "application/octet-stream";
	}
}
