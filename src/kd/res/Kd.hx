package kd.res;

import haxe.io.Bytes;

/**
 * 资源加载器：与 viewer 相同的 /KD/ 约定，运行时 XHR 读取仓库 KD/ 原始资源。
 * - 二进制: XHR arraybuffer → haxe.io.Bytes
 * - 文本:   优先读取 UTF-8，兼容原版 CP932 文本
 * 串行队列，前一项完成后推下一项。
 *
 * pack 模式 (tools/pack_assets.mjs 产物): 首请求先拉 assets/manifest.json，
 * 命中清单的路径直接从对应 .pack 内存切片返回——整个游戏只发 manifest +
 * core.pack (+ 惰性 bgm.pack) 两三个请求；manifest 404 时回退散文件模式
 * (开发环境 /KD/ 逐文件, 行为不变)。清单外路径仍走 HTTP (Replay.bin 等可选件)。
 */
class Kd {

	static var queue : Array<(Void->Void)->Void> = [];
	static var running = false;
	public static var root = "/KD/";
	/** 加载/解析失败的文件 (Assets.checkDone 汇总报错, 避免 404 时白屏无限轮询) */
	public static var failures:Array<String> = [];

	// ---- pack 模式状态 ----
	static var manifest : Dynamic = null;      // {packs:{id:{u,g}}, files:{path:[packId,off,len]}}
	static var manifestState = 0;              // 0 未试 / 1 拉取中 / 2 pack 模式 / 3 散文件模式
	static var manifestWaiters : Array<Void->Void> = [];
	static var packCache = new Map<String, Bytes>();
	static var packPending = new Map<String, Array<Bytes->Void>>();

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
				cb(bytes == null ? null : decodeText(bytes));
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
		// Demo 脚本等来源可能给出 "Graphic//x.bmp" 双斜杠路径 (原文件用 \\ 分隔)
		// —— 散文件模式服务器松散解析, pack 的 manifest 键必须归一化才能命中
		path = StringTools.replace(path, "\\", "/");
		while( path.indexOf("//") >= 0 ) path = StringTools.replace(path, "//", "/");
		while( StringTools.startsWith(path, "/") ) path = path.substr(1);
		ensureManifest(() -> {
			if( manifestState == 2 ) {
				var e:Array<Dynamic> = Reflect.field(manifest.files, path);
				if( e != null ) {
					var pid:String = e[0], off:Int = e[1], len:Int = e[2];
					ensurePack(pid, bytes -> {
						if( bytes == null ) { fail(path, 'pack $pid'); cb(null); }
						else cb(bytes.sub(off, len));
					});
					return;
				}
				// 清单外路径 → HTTP (Replay.bin 等运行时放入的可选件)
			}
			fetchHttp(path, cb, quiet);
		});
		#else
		cb(null);
		#end
	}

	/** 异步投递 — pack 命中时也必须保持 fetch 的异步语义:
	 *  调用方依赖「Kd.load 返回后同步代码先跑完, 回调稍后到」(StageSelectState
	 *  build() 在入队后才创建 strip)。同步回调会让 !strip 守卫丢弃位图。 */
	static function defer(f:Void->Void) {
		#if js
		js.Syntax.code("Promise.resolve().then({0})", f);
		#else
		f();
		#end
	}

	/** 原始 HTTP fetch (散文件模式 / 清单外路径) */
	static function fetchHttp(path:String, cb:Bytes->Void, quiet:Bool = false) {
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
	}

	/** manifest.json 只拉一次; 全部并发请求收进 waiters 等其判定 */
	static function ensureManifest(done:Void->Void) {
		if( manifestState >= 2 ) { defer(done); return; }
		manifestWaiters.push(done);
		if( manifestState == 1 ) return;
		manifestState = 1;
		var p : js.lib.Promise<Dynamic> = js.Syntax.code("fetch({0})", "assets/manifest.json");
		p.then(function(r:Dynamic) {
			if( !r.ok ) throw "HTTP " + r.status;
			return r.json();
		}).then(function(j:Dynamic) {
			manifest = j;
			manifestState = (manifest != null && manifest.packs != null && manifest.files != null) ? 2 : 3;
		}).catchError(function(e:Dynamic) {
			manifestState = 3; // 无包 → 散文件模式 (开发)
		}).finally(function() {
			var w = manifestWaiters;
			manifestWaiters = [];
			for( f in w ) f();
		});
	}

	/** 按 pack id 取整包字节 (优先 .gz + DecompressionStream, 无则 .pack 原始) */
	static function ensurePack(pid:String, cb:Bytes->Void) {
		var b = packCache.get(pid);
		if( b != null ) { defer(() -> cb(b)); return; }
		var pend = packPending.get(pid);
		if( pend != null ) { pend.push(cb); return; }
		packPending.set(pid, [cb]);
		var pk:Dynamic = Reflect.field(manifest.packs, pid);
		var useGz:Bool = pk.g != null && js.Syntax.code("'DecompressionStream' in window");
		var p : js.lib.Promise<Dynamic> = js.Syntax.code("fetch({0})", useGz ? pk.g : pk.u);
		p.then(function(r:Dynamic) {
			if( !r.ok ) throw "HTTP " + r.status;
			return r.arrayBuffer();
		}).then(function(ab:Dynamic) {
			if( !useGz ) return js.lib.Promise.resolve(ab);
			return js.Syntax.code("new Response(new Response({0}).body.pipeThrough(new DecompressionStream('gzip'))).arrayBuffer()", ab);
		}).then(function(ab:Dynamic) {
			var bytes = haxe.io.Bytes.ofData(ab);
			packCache.set(pid, bytes);
			flushPack(pid, bytes);
		}).catchError(function(e:Dynamic) {
			trace('[KD] pack $pid 拉取失败: $e');
			flushPack(pid, null);
		});
	}

	static function flushPack(pid:String, bytes:Bytes) {
		var pend = packPending.get(pid);
		packPending.remove(pid);
		if( pend != null ) for( f in pend ) f(bytes);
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

	/** Bundled text is UTF-8. Original loose files may still contain CP932. */
	public static function tryUtf8(b:Bytes):Null<String> {
		#if js
		try return js.Syntax.code("new TextDecoder('utf-8', { fatal: true }).decode({0})", b.getData())
		catch (_:Dynamic) return null;
		#else
		return b.toString();
		#end
	}

	static function decodeText(b:Bytes):String {
		var text = tryUtf8(b);
		return text == null ? bytesToSjis(b) : text;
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