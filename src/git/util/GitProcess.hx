package git.util;

import haxe.io.Bytes;

typedef GitResult = {
	stdout:Bytes,
	stderr:String,
	exitCode:Int
}

class GitProcess {

	public static function run(args:Array<String>):GitResult
		return runWithInput(args, Bytes.alloc(0));

	public static function runWithInput(args:Array<String>, input:Bytes):GitResult {
		var proc = new sys.io.Process("git", args);

		if (input.length > 0) {
			try proc.stdin.write(input)
			catch (e:Dynamic) trace('GitProcess stdin error: $e');
		}
		try proc.stdin.close() catch (_:Dynamic) {}

		var stdoutBytes:Bytes = Bytes.alloc(0);
		var stderrStr = "";
		var stderrDone = false;

		// Drenar stderr en hilo aparte para evitar deadlock en Windows
		sys.thread.Thread.create(() -> {
			try stderrStr = proc.stderr.readAll().toString() catch (_:Dynamic) {}
			stderrDone = true;
		});

		try stdoutBytes = proc.stdout.readAll()
		catch (e:Dynamic) trace('GitProcess stdout error: $e');

		while (!stderrDone) Sys.sleep(0.001);

		var code = proc.exitCode();
		proc.close();
		return {stdout: stdoutBytes, stderr: stderrStr, exitCode: code};
	}
}
