package;

import sys.net.Socket;
import sys.net.Host;
import haxe.io.Bytes;
import haxe.ds.StringMap;
import git.GitHttpHandler;

using StringTools;

class SimpleHttpServer {
	var port:Int;
	var handler:GitHttpHandler;

	public function new(port:Int, handler:GitHttpHandler) {
		this.port = port;
		this.handler = handler;
	}

	public function run() {
		var server = new sys.net.Socket();
		server.setBlocking(true);
		server.bind(new Host("0.0.0.0"), port);
		server.listen(32);
		trace('server hearing $port');
		while (true) {
			var client = server.accept();
			var h = handler;
			sys.thread.Thread.create(() -> handleClient(client, h));
		}
	}

	static function handleClient(client:Socket, handler:GitHttpHandler) {
		try {
			client.setBlocking(true);
			client.setTimeout(30.0);
			var input = client.input;
			var output = client.output;

			var requestLine = readLine(input);
			if (requestLine == null || requestLine == "") {
				client.close();
				return;
			}

			var parts = requestLine.split(" ");
			if (parts.length < 2) {
				client.close();
				return;
			}
			var method = parts[0];
			var fullPath = parts[1];

			var path = fullPath;
			var query = new StringMap<String>();
			var qidx = fullPath.indexOf("?");
			if (qidx >= 0) {
				var qstr = fullPath.substr(qidx + 1);
				path = fullPath.substr(0, qidx);
				for (pair in qstr.split("&")) {
					var eqIdx = pair.indexOf("=");
					if (eqIdx > 0)
						query.set(pair.substr(0, eqIdx), pair.substr(eqIdx + 1));
				}
			}

			var headers = new StringMap<String>();
			var contentLength = 0;
			var isChunked = false;
			while (true) {
				var line = readLine(input);
				if (line == null || line == "")
					break;
				var colon = line.indexOf(":");
				if (colon > 0) {
					var key = line.substr(0, colon).toLowerCase().trim();
					var val = line.substr(colon + 1).trim();
					headers.set(key, val);
					if (key == "content-length") {
						var v = Std.parseInt(val);
						if (v != null)
							contentLength = v;
					} else if (key == "transfer-encoding" && val.toLowerCase().indexOf("chunked") >= 0) {
						isChunked = true;
					}
				}
			}

			var body = Bytes.alloc(0);
			if (isChunked) {
				body = readChunked(input);
			} else if (contentLength > 0) {
				var buf = Bytes.alloc(contentLength);
				var read = 0;
				while (read < contentLength) {
					var n = input.readBytes(buf, read, contentLength - read);
					if (n <= 0)
						break;
					read += n;
				}
				body = buf;
			}

			trace('$method $path (body=${body.length}b)');

			var resp = handler.handleRequest(path, method, query, headers, body);

			var statusText = switch (resp.code) {
				case 200: "OK";
				case 201: "Created";
				case 400: "Bad Request";
				case 401: "Unauthorized";
				case 403: "Forbidden";
				case 404: "Not Found";
				case 405: "Method Not Allowed";
				case 409: "Conflict";
				case 500: "Internal Server Error";
				default: "OK";
			};
			output.writeString('HTTP/1.1 ${resp.code} $statusText\r\n');
			output.writeString('Content-Length: ${resp.body.length}\r\n');
			output.writeString('Cache-Control: no-cache\r\n');
			output.writeString('Connection: close\r\n');
			for (k in resp.headers.keys())
				output.writeString('$k: ${resp.headers.get(k)}\r\n');
			output.writeString("\r\n");
			output.write(resp.body);
			output.flush();
			client.close();
		} catch (e:Dynamic) {
			trace('handleClient error: $e');
			try
				client.close()
			catch (_:Dynamic) {}
		}
	}

	static function readChunked(input:haxe.io.Input):Bytes {
		var out = new haxe.io.BytesOutput();
		while (true) {
			var line = readLine(input);
			if (line == null)
				break;
			var semi = line.indexOf(";");
			if (semi >= 0)
				line = line.substr(0, semi);
			line = line.trim();
			if (line == "")
				continue;
			var size = Std.parseInt("0x" + line);
			if (size == null || size == 0)
				break;
			var buf = Bytes.alloc(size);
			var read = 0;
			while (read < size) {
				var n = input.readBytes(buf, read, size - read);
				if (n <= 0)
					break;
				read += n;
			}
			out.write(buf);
			readLine(input); // \r\n
		}
		return out.getBytes();
	}

	static function readLine(input:haxe.io.Input):String {
		try {
			var line = input.readLine();
			if (line.endsWith("\r"))
				line = line.substr(0, line.length - 1);
			return line;
		} catch (e:haxe.io.Eof) {
			return null;
		} catch (e:Dynamic) {
			return null;
		}
	}
}
