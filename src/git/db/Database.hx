package git.db;

import sys.db.Sqlite;
import sys.db.Connection;

/**
 * SQLite para hxgit.
 * Timestamps como REAL (Float64) — evita overflow de Int32.
 */
class Database {
	public var conn:Connection;

	public function new(path:String = "hxgit.db") {
		conn = Sqlite.open(path);
		conn.request("PRAGMA journal_mode=WAL");
		createTables();
		trace('SQLite $path initialized');
	}

	function createTables() {
		conn.request("
			CREATE TABLE IF NOT EXISTS users (
				id            INTEGER PRIMARY KEY AUTOINCREMENT,
				username      TEXT    NOT NULL UNIQUE,
				password_hash TEXT    NOT NULL,
				salt          TEXT    NOT NULL,
				is_admin      INTEGER NOT NULL DEFAULT 0,
				display_name  TEXT    NOT NULL DEFAULT '',
				bio           TEXT    NOT NULL DEFAULT '',
				created_at    REAL    NOT NULL
			)
		");
		conn.request("
			CREATE TABLE IF NOT EXISTS repos (
				id          INTEGER PRIMARY KEY AUTOINCREMENT,
				owner       TEXT    NOT NULL,
				name        TEXT    NOT NULL,
				description TEXT    NOT NULL DEFAULT '',
				is_private  INTEGER NOT NULL DEFAULT 0,
				created_at  REAL    NOT NULL,
				UNIQUE(owner, name)
			)
		");
		conn.request("
			CREATE TABLE IF NOT EXISTS bans (
				id         INTEGER PRIMARY KEY AUTOINCREMENT,
				user_id    INTEGER NOT NULL UNIQUE,
				reason     TEXT    NOT NULL DEFAULT '',
				banned_at  REAL    NOT NULL,
				FOREIGN KEY (user_id) REFERENCES users(id)
			)
		");
	}

	public function insertUser(username:String, passwordHash:String, salt:String):Int {
		var now:Float = Date.now().getTime();
		try {
			conn.request('
				INSERT INTO users (username, password_hash, salt, created_at)
				VALUES (${q(username)}, ${q(passwordHash)}, ${q(salt)}, $now)
			');
			return conn.lastInsertId();
		} catch (e:Dynamic) {
			trace('insertUser error: $e');
			return -1;
		}
	}

	public function findUserByUsername(username:String):Null<UserRow> {
		var rs = conn.request('
			SELECT id, username, password_hash, salt, is_admin, display_name, bio
			FROM users WHERE username = ${q(username)} LIMIT 1
		');
		if (rs.length == 0)
			return null;
		var row = rs.next();
		return {
			id: (row.id : Int),
			username: (row.username : String),
			passwordHash: (row.password_hash : String),
			salt: (row.salt : String),
			isAdmin: (row.is_admin : Int) == 1,
			displayName: (row.display_name : String),
			bio: (row.bio : String)
		};
	}

	public function findUserById(id:Int):Null<UserRow> {
		var rs = conn.request('
			SELECT id, username, password_hash, salt, is_admin, display_name, bio
			FROM users WHERE id = $id LIMIT 1
		');
		if (rs.length == 0)
			return null;
		var row = rs.next();
		return {
			id: (row.id : Int),
			username: (row.username : String),
			passwordHash: (row.password_hash : String),
			salt: (row.salt : String),
			isAdmin: (row.is_admin : Int) == 1,
			displayName: (row.display_name : String),
			bio: (row.bio : String)
		};
	}

	/** Actualiza display_name y bio del usuario. */
	public function updateUserProfile(userId:Int, displayName:String, bio:String):Bool {
		try {
			conn.request('
				UPDATE users SET display_name = ${q(displayName)}, bio = ${q(bio)}
				WHERE id = $userId
			');
			return true;
		} catch (e:Dynamic) {
			trace('updateUserProfile error: $e');
			return false;
		}
	}

	public function userExists(username:String):Bool {
		var rs = conn.request('SELECT COUNT(*) as n FROM users WHERE username = ${q(username)}');
		return (rs.next().n : Int) > 0;
	}

	public function banUser(userId:Int, reason:String):Bool {
		var now:Float = Date.now().getTime();
		try {
			conn.request('
				INSERT OR REPLACE INTO bans (user_id, reason, banned_at)
				VALUES ($userId, ${q(reason)}, $now)
			');
			return true;
		} catch (e:Dynamic) {
			trace('banUser error: $e');
			return false;
		}
	}

	public function unbanUser(userId:Int):Bool {
		try {
			conn.request('DELETE FROM bans WHERE user_id = $userId');
			return true;
		} catch (e:Dynamic) {
			trace('unbanUser error: $e');
			return false;
		}
	}

	public function isUserBanned(userId:Int):Bool {
		var rs = conn.request('SELECT COUNT(*) as n FROM bans WHERE user_id = $userId');
		return (rs.next().n : Int) > 0;
	}

	public function getBan(userId:Int):Null<BanRow> {
		var rs = conn.request('
			SELECT user_id, reason, banned_at FROM bans WHERE user_id = $userId LIMIT 1
		');
		if (rs.length == 0)
			return null;
		var row = rs.next();
		return {
			userId: (row.user_id : Int),
			reason: (row.reason : String),
			bannedAt: (row.banned_at : Float)
		};
	}

	public function insertRepo(owner:String, name:String, description:String, isPrivate:Bool):Int {
		var now:Float = Date.now().getTime();
		var priv:Int = isPrivate ? 1 : 0;
		try {
			conn.request('
				INSERT INTO repos (owner, name, description, is_private, created_at)
				VALUES (${q(owner)}, ${q(name)}, ${q(description)}, $priv, $now)
			');
			return conn.lastInsertId();
		} catch (e:Dynamic) {
			trace('insertRepo error: $e');
			return -1;
		}
	}

	public function repoExists(owner:String, name:String):Bool {
		var rs = conn.request('
			SELECT COUNT(*) as n FROM repos WHERE owner = ${q(owner)} AND name = ${q(name)}
		');
		return (rs.next().n : Int) > 0;
	}

	public function findRepo(owner:String, name:String):Null<RepoRow> {
		var rs = conn.request('
			SELECT id, owner, name, description, is_private
			FROM repos WHERE owner = ${q(owner)} AND name = ${q(name)} LIMIT 1
		');
		if (rs.length == 0)
			return null;
		var row = rs.next();
		return {
			id: (row.id : Int),
			owner: (row.owner : String),
			name: (row.name : String),
			description: (row.description : String),
			isPrivate: (row.is_private : Int) == 1
		};
	}

	public function setRepoPrivacy(owner:String, name:String, isPrivate:Bool):Bool {
		var priv:Int = isPrivate ? 1 : 0;
		try {
			conn.request('
				UPDATE repos SET is_private = $priv
				WHERE owner = ${q(owner)} AND name = ${q(name)}
			');
			return true;
		} catch (e:Dynamic) {
			trace('setRepoPrivacy error: $e');
			return false;
		}
	}

	public function listRepos(owner:String):Array<RepoRow> {
		var rs = conn.request('
			SELECT id, owner, name, description, is_private
			FROM repos WHERE owner = ${q(owner)} ORDER BY created_at DESC
		');
		var result:Array<RepoRow> = [];
		for (row in rs)
			result.push({
				id: (row.id : Int),
				owner: (row.owner : String),
				name: (row.name : String),
				description: (row.description : String),
				isPrivate: (row.is_private : Int) == 1
			});
		return result;
	}

	public inline function q(s:String):String
		return conn.quote(s);

	public function close()
		conn.close();
}

typedef UserRow = {id:Int, username:String, passwordHash:String, salt:String, isAdmin:Bool, displayName:String, bio:String}
typedef RepoRow = {id:Int, owner:String, name:String, description:String, isPrivate:Bool}
typedef BanRow = {userId:Int, reason:String, bannedAt:Float}
