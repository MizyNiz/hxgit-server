package git.db;

import git.db.Database.RepoRow;
import git.db.Database.UserRow;
import git.util.Crypto;
import git.util.JWT;

class UserStore {
	public var db:Database;

	public function new(db:Database)
		this.db = db;

	public function register(username:String, password:String):{ok:Bool, ?userId:Int, ?error:String} {
		if (username == null || username.length < 3)
			return {ok: false, error: "Username debe tener al menos 3 caracteres"};
		if (password == null || password.length < 6)
			return {ok: false, error: "Password debe tener al menos 6 caracteres"};
		if (!~/^[a-zA-Z0-9_\-\.]+$/.match(username))
			return {ok: false, error: "Username solo puede tener letras, numeros, -, _ y ."};
		if (db.userExists(username))
			return {ok: false, error: "El usuario ya existe"};

		var salt = Crypto.generateSalt();
		var hash = Crypto.hashPassword(password, salt);
		var id = db.insertUser(username, hash, salt);
		if (id < 0)
			return {ok: false, error: "Error al guardar el usuario"};
		return {ok: true, userId: id};
	}

	/** Verifica credenciales. Devuelve { id, username, isAdmin } o null. */
	public function authenticate(username:String, password:String):{id:Int, username:String, isAdmin:Bool} {
		var user = db.findUserByUsername(username);
		if (user == null)
			return null;
		if (!Crypto.verifyPassword(password, user.salt, user.passwordHash))
			return null;
		return {id: user.id, username: user.username, isAdmin: user.isAdmin};
	}

	public function createToken(userId:Int, username:String):String
		return JWT.sign(userId, username, 30);

	/**
	 * Valida el JWT Y verifica que el usuario:
	 *   A. Exista en la BD (no fue eliminado)
	 *   B. No este baneado
	 *
	 * Devuelve { userId, username, isAdmin } o null.
	 * Si esta baneado devuelve el motivo en banReason.
	 */
	public function validateToken(token:String):{
		userId:Int,
		username:String,
		isAdmin:Bool,
		?banReason:String
	} {
		var claims:{userId:Int, username:String};
		try {
			claims = JWT.verify(token);
		} catch (e:String) {
			trace('JWT invalido: $e');
			return null;
		}

		var user = db.findUserById(claims.userId);
		if (user == null) {
			trace('Token valido pero usuario ${claims.userId} no existe en BD');
			return null;
		}

		var ban = db.getBan(claims.userId);
		if (ban != null) {
			trace('Usuario ${user.username} esta baneado: ${ban.reason}');
			return {
				userId: user.id,
				username: user.username,
				isAdmin: user.isAdmin,
				banReason: ban.reason
			};
		}

		return {userId: user.id, username: user.username, isAdmin: user.isAdmin};
	}

	public function banUser(username:String, reason:String, callerIsAdmin:Bool):{ok:Bool, ?error:String} {
		if (!callerIsAdmin)
			return {ok: false, error: "Solo admins pueden banear usuarios"};
		var user = db.findUserByUsername(username);
		if (user == null)
			return {ok: false, error: 'Usuario "$username" no encontrado'};
		if (user.isAdmin)
			return {ok: false, error: "No se puede banear a un admin"};
		db.banUser(user.id, reason);
		trace('Usuario baneado: $username — $reason');
		return {ok: true};
	}

	public function unbanUser(username:String, callerIsAdmin:Bool):{ok:Bool, ?error:String} {
		if (!callerIsAdmin)
			return {ok: false, error: "Solo admins pueden desbanear usuarios"};
		var user = db.findUserByUsername(username);
		if (user == null)
			return {ok: false, error: 'Usuario "$username" no encontrado'};
		db.unbanUser(user.id);
		trace('Usuario desbaneado: $username');
		return {ok: true};
	}

	public function isUserBanned(userId:Int):Bool
		return db.isUserBanned(userId);

	public function updateProfile(userId:Int, displayName:String, bio:String):Bool
		return db.updateUserProfile(userId, displayName, bio);

	public function getUser(username:String):Null<UserRow>
		return db.findUserByUsername(username);

	public function createRepo(owner:String, name:String, ?description:String, isPrivate:Bool = false):Int
		return db.insertRepo(owner, name, description != null ? description : "", isPrivate);

	public function repoExists(owner:String, name:String):Bool
		return db.repoExists(owner, name);

	public function getRepo(owner:String, name:String):Null<RepoRow>
		return db.findRepo(owner, name);

	public function setRepoPrivacy(owner:String, name:String, isPrivate:Bool):Bool
		return db.setRepoPrivacy(owner, name, isPrivate);

	public function listRepos(owner:String):Array<RepoRow>
		return db.listRepos(owner);
}
