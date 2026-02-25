package git.api;

import git.db.UserStore;
import git.db.Database;
import git.util.HttpResponse;

class UsersHandler {

	/**
	 * GET /api/users
	 * Lista pública de usuarios registrados.
	 */
	public static function handleList(db:Database) {
		var rs = db.conn.request("SELECT id, username, display_name, bio FROM users ORDER BY id ASC");
		var users = [];
		for (row in rs) {
			users.push({
				username:    (row.username     : String),
				displayName: (row.display_name : String),
				bio:         (row.bio          : String)
			});
		}
		return HttpResponse.json(200, {ok: true, users: users});
	}
}
