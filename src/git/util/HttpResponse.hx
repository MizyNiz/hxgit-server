package git.util;

import haxe.io.Bytes;
import haxe.ds.StringMap;

typedef Response = {
	code:Int,
	headers:StringMap<String>,
	body:Bytes
}

class HttpResponse {

	public static function ok(contentType:String, body:Bytes):Response
		return make(200, contentType, body);

	public static function created(contentType:String, body:Bytes):Response
		return make(201, contentType, body);

	public static function json(code:Int, data:Dynamic):Response
		return make(code, "application/json", Bytes.ofString(haxe.Json.stringify(data)));

	public static function plain(code:Int, msg:String):Response
		return make(code, "text/plain", Bytes.ofString(msg));

	public static function notFound(?msg:String):Response
		return json(404, {error: msg != null ? msg : "Not Found"});

	public static function methodNotAllowed():Response
		return plain(405, "Method Not Allowed");

	public static function badRequest(msg:String):Response
		return json(400, {error: msg});

	public static function conflict(msg:String):Response
		return json(409, {error: msg});

	public static function serverError(msg:String):Response
		return json(500, {error: msg});

	public static function unauthorized(?msg:String):Response {
		var h = new StringMap<String>();
		h.set("Content-Type", "application/json");
		// WWW-Authenticate hace que git muestre el prompt de usuario/contraseña
		h.set("WWW-Authenticate", 'Basic realm="hxgit"');
		var body = Bytes.ofString(haxe.Json.stringify({error: msg != null ? msg : "Unauthorized"}));
		return {code: 401, headers: h, body: body};
	}

	public static function make(code:Int, contentType:String, body:Bytes):Response {
		var h = new StringMap<String>();
		h.set("Content-Type", contentType);
		return {code: code, headers: h, body: body};
	}
}
