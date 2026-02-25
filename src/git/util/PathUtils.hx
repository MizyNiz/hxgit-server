package git.util;

using StringTools;

class PathUtils {
	/**
	 * Extrae la ruta fisica del repo desde la URL.
	 * Acepta con y sin prefijo /repos/:
	 *
	 *   /repos/alice/myrepo.git/info/refs  ->  <base>/alice/myrepo.git
	 *   /alice/myrepo.git/info/refs        ->  <base>/alice/myrepo.git
	 *   /alice/myrepo.git/git-upload-pack  ->  <base>/alice/myrepo.git
	 */
	public static function extractRepoPath(urlPath:String, suffix:String, repoBase:String):Null<String> {
		var p = urlPath;

		if (p.endsWith(suffix))
			p = p.substr(0, p.length - suffix.length);

		if (p.startsWith("/repos/"))
			p = p.substr("/repos/".length);
		else if (p.startsWith("/"))
			p = p.substr(1);

		if (p.endsWith(".git"))
			p = p.substr(0, p.length - 4);

		var parts = p.split("/");
		if (parts.length != 2) {
			trace('extractRepoPath: formato invalido "$p" (parts=${parts.length}) desde "$urlPath"');
			return null;
		}

		var user = parts[0];
		var repo = parts[1];
		if (!validName(user) || !validName(repo)) {
			trace('extractRepoPath: nombre invalido user="$user" repo="$repo"');
			return null;
		}

		return repoBase + "/" + user + "/" + repo + ".git";
	}

	/**
	 * Extrae { user, repo } desde la URL para crear repos.
	 * Acepta /repos/:user/:repo y /:user/:repo
	 */
	public static function extractUserAndRepo(urlPath:String):{user:String, repo:String} {
		var p = urlPath;

		if (p.startsWith("/repos/"))
			p = p.substr("/repos/".length);
		else if (p.startsWith("/"))
			p = p.substr(1);

		if (p.endsWith(".git"))
			p = p.substr(0, p.length - 4);

		var slash = p.indexOf("/");
		if (slash <= 0)
			return null;

		var user = p.substr(0, slash);
		var repo = p.substr(slash + 1);

		if (!validName(user) || !validName(repo))
			return null;
		return {user: user, repo: repo};
	}

	public static function validName(s:String):Bool {
		if (s == null || s == "")
			return false;
		return ~/^[a-zA-Z0-9_\-\.]+$/.match(s);
	}

	public static function pktLine(s:String):String {
		var len = s.length + 4;
		return StringTools.hex(len, 4).toLowerCase() + s;
	}

	public static function getExtension(path:String) {
		var dot = path.lastIndexOf(".");
		if (dot < 0 || dot == path.length - 1)
			return null;
		return path.substr(dot + 1).toLowerCase();
	}
}
