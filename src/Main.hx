package;

import sys.FileSystem;
import sys.io.File;
import haxe.ds.StringMap;
import git.db.Database;
import git.db.UserStore;
import git.util.Crypto;
import git.util.JWT;
import git.GitHttpHandler;

class Main {
	static function main() {
		var env = loadEnv(".env");

		var port = Std.parseInt(env.get("PORT"));
		if (port == null)
			port = 8080;

		var repoBase = env.get("REPO_PATH");
		if (repoBase == null)
			repoBase = "./repos";

		var dbPath = env.get("DB_PATH");
		if (dbPath == null)
			dbPath = "hxgit.db";

		var pepper = env.get("APP_PEPPER");
		var jwtSecret = env.get("JWT_SECRET");

		if (pepper == null || pepper.length < 16) {
			Sys.println("ERROR: APP_PEPPER no configurado en .env (min 16 chars)");
			Sys.println("Genera uno: -join ((1..40)|ForEach{[char](Get-Random -Min 33 -Max 126)})");
			Sys.exit(1);
		}
		if (jwtSecret == null || jwtSecret.length < 16) {
			Sys.println("ERROR: JWT_SECRET no configurado en .env (min 16 chars)");
			Sys.println("Genera uno: -join ((1..40)|ForEach{[char](Get-Random -Min 33 -Max 126)})");
			Sys.exit(1);
		}

		Crypto.init(pepper);
		JWT.init(jwtSecret);

		if (!FileSystem.exists(repoBase))
			FileSystem.createDirectory(repoBase);
		if (!FileSystem.exists("public"))
			FileSystem.createDirectory("public");
		if (!FileSystem.exists("public/users"))
			FileSystem.createDirectory("public/users");
		if (!FileSystem.exists("public/web"))
			FileSystem.createDirectory("public/web");

		var db = new Database(dbPath);
		var store = new UserStore(db);
		var handler = new GitHttpHandler(repoBase, store);
		var server = new SimpleHttpServer(port, handler);

		trace('hxgit-server in port $port | repos: $repoBase | db: $dbPath');

		server.run();
	}

	static function loadEnv(path:String):StringMap<String> {
		var env = new StringMap<String>();
		if (!FileSystem.exists(path))
			return env;
		for (line in File.getContent(path).split("\n")) {
			var t = StringTools.trim(line);
			if (t == "" || t.charAt(0) == "#")
				continue;
			var eq = t.indexOf("=");
			if (eq > 0)
				env.set(StringTools.trim(t.substr(0, eq)), StringTools.trim(t.substr(eq + 1)));
		}
		return env;
	}
}
