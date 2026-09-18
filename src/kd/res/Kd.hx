package kd.res;

import haxe.io.Bytes;

/**
 * 资源加载器：与 viewer 相同的 /KD/ 约定，运行时 XHR 读取仓库 KD/ 原始资源。
 * - 二进制: XHR arraybuffer → haxe.io.Bytes
 * - 文本:   TextDecoder('shift-jis') 解码 (浏览器原生)
 * 串行队列，前一项完成后推下一项。
 */
class Kd {

	static var queue : Array<(Void->Void)->Void> = [];
	static var running = false;
	public static var root = "/KD/";
	/** 加载/解析失败的文件 (Assets.checkDone 汇总报错, 避免 404 时白屏无限轮询) */
	public static var failures:Array<String> = [];

	public static function load<T>(path:String, parse:Bytes->T, cb:T->Void, optional:Bool = false) {
		queue.push((done:Void->Void) -> {
			fetch(path, bytes -> {
				if( bytes == null && !optional ) fail(path);
				var r : T = try parse(bytes) catch(e:Dynamic) {
					fail(path, e);
					null;
				}
				// 失败也回调 null: 完成计数型调用方 (StageView.load 的 remain) 依赖回调必达
				cb(r);
				done();
			}, optional);
		});
		pump();
	}

	public static function loadText(path:String, cb:String->Void, optional:Bool = false) {
		queue.push((done:Void->Void) -> {
			fetch(path, bytes -> {
				if( bytes == null && !optional ) fail(path);
				cb(bytes == null ? null : bytesToSjis(bytes));
				done();
			}, optional);
		});
		pump();
	}

	static function fail(path:String, ?e:Dynamic) {
		if( failures.indexOf(path) >= 0 ) return; // 同一路径只记一次 (fetch 404 已报 → 上层不再打第二条 null)
		failures.push(path);
		trace('[KD] FAIL $path : $e');
	}

	public static function fetch(path:String, cb:Bytes->Void, quiet:Bool = false) {
		#if js
		var p : js.lib.Promise<Dynamic> = js.Syntax.code("fetch({0} + {1})", root, path);
		p.then(function(r:Dynamic) {
			if( !r.ok ) throw "HTTP " + r.status;
			return r.arrayBuffer();
		}).then(function(ab:Dynamic) {
			cb(haxe.io.Bytes.ofData(ab));
		}).catchError(function(e:Dynamic) {
			if( !quiet ) fail(path, e);
			cb(null);
		});
		#else
		cb(null);
		#end
	}

	static function pump() {
		if( running ) return;
		running = true;
		run();
	}

	static function run() {
		if( queue.length == 0 ) {
			running = false;
			return;
		}
		var f = queue.shift();
		f(() -> run());
	}

	/** Shift-JIS(CP932) → UTF-8 字符串 (浏览器 TextDecoder) */
	public static function bytesToSjis(b:Bytes):String {
		if( b == null ) return "";
		#if js
		return js.Syntax.code("new TextDecoder('shift-jis').decode({0})", b.getData());
		#else
		return b.toString();
		#end
	}

	/** UTF-8 → haxe.io.Bytes */
	public static function utf8(s:String):Bytes {
		return haxe.io.Bytes.ofString(s);
	}
}