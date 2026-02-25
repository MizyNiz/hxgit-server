package git.api;

import haxe.Json;
import haxe.ds.StringMap;
import sys.FileSystem;
import git.db.UserStore;
import git.auth.AuthMiddleware;
import git.util.HttpResponse;
import git.util.GitProcess;
import git.util.PathUtils;

/**
 * Endpoints de visualizacion de repos — ejecuta comandos git read-only.
 *
 * GET /api/repos/:user/:repo/branches
 * GET /api/repos/:user/:repo/commits?ref=main&limit=30
 * GET /api/repos/:user/:repo/tree?ref=main&path=
 * GET /api/repos/:user/:repo/blob?ref=main&path=README.md
 * GET /api/repos/:user/:repo/info        — metadata del repo
 *
 * Respuesta de blob:
 *   Texto/SVG  → { category:"text",  content:"...",        contentBase64: null }
 *   Imagen     → { category:"image", content: null,        contentBase64:"..." }
 *   Audio      → { category:"audio", content: null,        contentBase64:"..." }
 *   Video      → { category:"video", content: null,        contentBase64:"..." }
 *   Otros bin  → { category:"binary",content: null,        contentBase64: null }
 *
 * El frontend puede hacer:  `data:${mimeType};base64,${contentBase64}`
 */
class RepoViewHandler {
	static function resolveRepo(user:String, repo:String, repoBase:String, store:UserStore, authHeader:String, auth:AuthMiddleware):{
		ok:Bool,
		?repoPath:String,
		?response:Response
	} {
		var row = store.getRepo(user, repo);
		if (row == null)
			return {ok: false, response: HttpResponse.notFound('Repo "$user/$repo" no encontrado')};

		if (row.isPrivate) {
			var ar = auth.requireBearer(authHeader);
			if (!ar.ok)
				return {ok: false, response: ar.response};
		}

		var repoPath = repoBase + "/" + user + "/" + repo + ".git";
		if (!FileSystem.exists(repoPath))
			return {ok: false, response: HttpResponse.notFound("Repo no existe en disco")};

		return {ok: true, repoPath: repoPath};
	}

	public static function handleBranches(user:String, repo:String, repoBase:String, store:UserStore, authHeader:String, auth:AuthMiddleware) {
		var res = resolveRepo(user, repo, repoBase, store, authHeader, auth);
		if (!res.ok)
			return res.response;

		var r = GitProcess.run([
			"--git-dir",
			res.repoPath,
			"branch",
			"-a",
			"--format=%(refname:short)|%(objectname:short)|%(subject)"
		]);
		if (r.exitCode != 0)
			return HttpResponse.json(200, {ok: true, branches: [], defaultBranch: null});

		var lines = r.stdout.toString().split("\n").filter(l -> l.trim() != "");
		var branches = lines.map(l -> {
			var p = l.split("|");
			{name: p[0], sha: p.length > 1 ? p[1] : "", subject: p.length > 2 ? p[2] : ""}
		}).filter(b -> !b.name.startsWith("remotes/"));

		var headR = GitProcess.run(["--git-dir", res.repoPath, "symbolic-ref", "--short", "HEAD"]);
		var defaultBranch = headR.exitCode == 0 ? headR.stdout.toString().trim() : (branches.length > 0 ? branches[0].name : null);

		return HttpResponse.json(200, {ok: true, branches: branches, defaultBranch: defaultBranch});
	}

	public static function handleCommits(user:String, repo:String, query:StringMap<String>, repoBase:String, store:UserStore, authHeader:String,
			auth:AuthMiddleware) {
		var res = resolveRepo(user, repo, repoBase, store, authHeader, auth);
		if (!res.ok)
			return res.response;

		var ref = query.get("ref") ?? "HEAD";
		var limit = Std.parseInt(query.get("limit") ?? "30") ?? 30;
		if (limit > 100)
			limit = 100;

		var fmt = "%H|%an|%ae|%aI|%s";
		var r = GitProcess.run(["--git-dir", res.repoPath, "log", ref, '--pretty=format:$fmt', '-$limit']);
		if (r.exitCode != 0)
			return HttpResponse.json(200, {ok: true, commits: []});

		var commits = [];
		for (line in r.stdout.toString().split("\n")) {
			var t = line.trim();
			if (t == "")
				continue;
			var p = t.split("|");
			if (p.length < 5)
				continue;
			commits.push({
				hash: p[0],
				hashShort: p[0].substr(0, 7),
				author: p[1],
				email: p[2],
				date: p[3],
				subject: p.slice(4).join("|")
			});
		}
		return HttpResponse.json(200, {ok: true, ref: ref, commits: commits});
	}

	public static function handleTree(user:String, repo:String, query:StringMap<String>, repoBase:String, store:UserStore, authHeader:String,
			auth:AuthMiddleware) {
		var res = resolveRepo(user, repo, repoBase, store, authHeader, auth);
		if (!res.ok)
			return res.response;

		var ref = query.get("ref") ?? "HEAD";
		var path = StringTools.urlDecode(query.get("path") ?? "");

		function listTree(treeRef:String, basePath:String):Array<Dynamic> {
			var r = GitProcess.run(["--git-dir", res.repoPath, "ls-tree", "--long", treeRef]);
			var entries:Array<Dynamic> = [];
			if (r.exitCode != 0)
				return entries;

			for (line in r.stdout.toString().split("\n")) {
				var t = line.trim();
				if (t == "")
					continue;
				var tab = t.indexOf("\t");
				if (tab < 0)
					continue;
				var meta = t.substr(0, tab).trim().split(" ").filter(s -> s != "");
				var name = t.substr(tab + 1);
				if (meta.length < 4)
					continue;
				var entry:Dynamic = {
					mode: meta[0],
					type: meta[1],
					hash: meta[2],
					size: meta[3] == "-" ? null : Std.parseInt(meta[3]),
					name: name,
					path: basePath == "" ? name : '$basePath/$name',
					entries: null
				};
				if (entry.type == "tree") {
					entry.entries = listTree(ref + ":" + entry.path, entry.path);
				}
				entries.push(entry);
			}
			return entries;
		}

		var treeRef = path == "" ? ref : '$ref:$path';
		var entries = listTree(treeRef, path);

		var logArgs = ["--git-dir", res.repoPath, "log", "-1", '--pretty=format:%H|%an|%aI|%s', ref];
		if (path != "") {
			logArgs.push("--");
			logArgs.push(path);
		}
		var logR = GitProcess.run(logArgs);
		var lastCommit = null;
		if (logR.exitCode == 0) {
			var p = logR.stdout.toString().trim().split("|");
			if (p.length >= 4)
				lastCommit = {
					hash: p[0],
					hashShort: p[0].substr(0, 7),
					author: p[1],
					date: p[2],
					subject: p.slice(3).join("|")
				};
		}

		return HttpResponse.json(200, {
			ok: true,
			ref: ref,
			path: path,
			entries: entries,
			lastCommit: lastCommit
		});
	}

	public static function handleBlob(user:String, repo:String, query:StringMap<String>, repoBase:String, store:UserStore, authHeader:String,
			auth:AuthMiddleware) {
		var res = resolveRepo(user, repo, repoBase, store, authHeader, auth);
		if (!res.ok)
			return res.response;

		var ref = query.get("ref") ?? "HEAD";
		var path = StringTools.urlDecode(query.get("path") ?? "");
		if (path == "")
			return HttpResponse.badRequest("Se requiere path");

		var r = GitProcess.run(["--git-dir", res.repoPath, "show", '$ref:$path']);
		if (r.exitCode != 0)
			return HttpResponse.notFound('Archivo no encontrado: $path');

		var bytes = r.stdout;
		var ext = PathUtils.getExtension(path).toLowerCase();

		var textExts = [
			"txt",
			"md",
			"json",
			"xml",
			"html",
			"css",
			"js",
			"hx",
			"h",
			"c",
			"cpp",
			"py",
			"java",
			"sh",
			"go",
			"rs",
			"php",
			"rb",
			"pl",
			"swift",
			"kt",
			"scala",
			"lua",
			"yml",
			"yaml",
			"toml",
			"ini",
			"conf",
			"cfg",
			"log",
			"csv",
			"tsv",
			"bat",
			"cmd",
			"ps1",
			"makefile",
			"dockerfile",
			"gitignore",
			"gitattributes",
			"editorconfig",
			"env",
			"example",
			"sample",
			"template",
			"config",
			"tex",
			"r",
			"jl",
			"dart",
			"clj",
			"cljs",
			"coffee",
			"lisp",
			"cl",
			"scm",
			"fs",
			"fsi",
			"fsx",
			"fsproj",
			"fsxproj",
			"svg" // SVG is XML, which is text, so
		];

		var mimeMap:StringMap<String> = [
			// Images
			"png" => "image/png",
			"jpg" => "image/jpeg",
			"jpeg" => "image/jpeg",
			"gif" => "image/gif",
			"bmp" => "image/bmp",
			"ico" => "image/x-icon",
			"svg" => "image/svg+xml",
			"webp" => "image/webp",
			"tiff" => "image/tiff",
			"tif" => "image/tiff",
			// Audio
			"mp3" => "audio/mpeg",
			"wav" => "audio/wav",
			"ogg" => "audio/ogg",
			"flac" => "audio/flac",
			"aac" => "audio/aac",
			"m4a" => "audio/mp4",
			"opus" => "audio/opus",
			// Video
			"mp4" => "video/mp4",
			"webm" => "video/webm",
			"ogv" => "video/ogg",
			"mov" => "video/quicktime",
			"avi" => "video/x-msvideo",
			"mkv" => "video/x-matroska",
			// Binarios sin preview
			"pdf" => "application/pdf",
			"zip" => "application/zip",
			"tar" => "application/x-tar",
			"gz" => "application/gzip",
			"7z" => "application/x-7z-compressed",
			"exe" => "application/octet-stream",
			"dll" => "application/octet-stream",
			"so" => "application/octet-stream",
			"bin" => "application/octet-stream",
			"doc" => "application/msword",
			"docx" => "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
			"xls" => "application/vnd.ms-excel",
			"xlsx" => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
		];

		var previewableExts = [
			"png", "jpg", "jpeg", "gif", "bmp", "ico", "webp", "tiff", "tif", "mp3", "wav", "ogg", "flac", "aac", "m4a", "opus", "mp4", "webm", "ogv", "mov"
		];

		var isBinary:Bool;
		var mimeType:Null<String> = mimeMap.get(ext);

		if (textExts.indexOf(ext) >= 0) {
			isBinary = false;
		} else if (mimeMap.exists(ext)) {
			isBinary = true;
		} else {
			isBinary = isBinaryBytes(bytes);
			if (isBinary && mimeType == null)
				mimeType = "application/octet-stream";
		}

		if (mimeType == null)
			mimeType = isBinary ? "application/octet-stream" : "text/plain";

		var category:String = if (!isBinary) "text" else if (["png", "jpg", "jpeg", "gif", "bmp", "ico", "webp", "tiff", "tif", "svg"].indexOf(ext) >= 0)
			"image" else if (["mp3", "wav", "ogg", "flac", "aac", "m4a", "opus"].indexOf(ext) >= 0) "audio" else
			if (["mp4", "webm", "ogv", "mov", "avi", "mkv"].indexOf(ext) >= 0) "video" else if (ext == "pdf") "pdf" else "binary";

		var content:Null<String> = null;
		var contentBase64:Null<String> = null;

		if (!isBinary) {
			content = bytes.toString();
		} else if (previewableExts.indexOf(ext) >= 0) {
			contentBase64 = haxe.crypto.Base64.encode(bytes);
		}

		var size = bytes.length;

		var logR = GitProcess.run([
			"--git-dir",
			res.repoPath,
			"log",
			"-1",
			'--pretty=format:%H|%an|%aI|%s',
			ref,
			"--",
			path
		]);
		var lastCommit = null;
		if (logR.exitCode == 0) {
			var p = logR.stdout.toString().trim().split("|");
			if (p.length >= 4)
				lastCommit = {
					hash: p[0],
					hashShort: p[0].substr(0, 7),
					author: p[1],
					date: p[2],
					subject: p.slice(3).join("|")
				};
		}

		return HttpResponse.json(200, {
			ok: true,
			path: path,
			ref: ref,
			isBinary: isBinary,
			category: category, // "text" | "image" | "audio" | "video" | "pdf" | "binary"
			mimeType: mimeType, // ej: "image/png", "audio/mpeg", "video/mp4"
			size: size,
			content: content, // string si text/SVG, null si binario
			contentBase64: contentBase64, // base64 si imagen/audio/video previewable, null si no
			lastCommit: lastCommit
		});
	}

	public static function handleInfo(user:String, repo:String, repoBase:String, store:UserStore, authHeader:String, auth:AuthMiddleware) {
		var row = store.getRepo(user, repo);
		if (row == null)
			return HttpResponse.notFound('Repo "$user/$repo" no encontrado');

		if (row.isPrivate) {
			var ar = auth.requireBearer(authHeader);
			if (!ar.ok)
				return ar.response;
		}

		var repoPath = repoBase + "/" + user + "/" + repo + ".git";
		var exists = FileSystem.exists(repoPath);

		var commitCount = 0;
		var isEmpty = true;
		if (exists) {
			var r = GitProcess.run(["--git-dir", repoPath, "rev-list", "--count", "HEAD"]);
			if (r.exitCode == 0) {
				commitCount = Std.parseInt(r.stdout.toString().trim()) ?? 0;
				isEmpty = false;
			}
		}

		return HttpResponse.json(200, {
			ok: true,
			owner: user,
			name: repo,
			description: row.description,
			isPrivate: row.isPrivate,
			isEmpty: isEmpty,
			commitCount: commitCount,
			cloneUrl: '/repos/$user/$repo.git'
		});
	}

	static function isBinaryBytes(b:haxe.io.Bytes):Bool {
		var textChars = 0;
		var binaryChars = 0;
		for (i in 0...b.length) {
			var byte = b.get(i);
			if (byte == 0) {
				binaryChars++;
			} else if ((byte >= 7 && byte <= 14) || (byte >= 32 && byte <= 126)) {
				textChars++;
			} else {
				binaryChars++;
			}
		}
		if (binaryChars == 0)
			return false;
		if (textChars == 0)
			return true;
		return binaryChars / (textChars + binaryChars) > 0.3;
	}
}
