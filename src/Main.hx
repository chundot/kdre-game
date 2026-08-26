package;

import kd.res.Assets;

class Main extends hxd.App {

	var game:kd.core.Game;

	override function init() {
		super.init();
		hxd.Window.getInstance().title = "熱血格闘伝説 PC Remake (heaps.io)";
		// 320x240 原生逻辑分辨率 (KD.exe sub_49DB43: 屏 320x240, 缩放 256/256)
		s2d.scaleMode = Stretch(320, 240);
		fitCanvas();

		Assets.onLoaded = () -> {
			#if js
			if( js.Browser.location.search.indexOf("autotest") >= 0 ) {
				kd.core.AutoTest.seven = js.Browser.location.search.indexOf("seven") >= 0;
				kd.core.AutoTest.run();
				return;
			}
			#end
			game = new kd.core.Game(this);
			#if js
			// 调试钩子: 浏览器控制台/自动化可只读检查运行时状态
			js.Syntax.code("window.__kd = {0}", game);
			var q = js.Browser.location.search;
			if( q.indexOf("demo=") >= 0 ) {
				var m = ~/demo=([a-zA-Z0-9_]+)/;
				var name = "Opening";
				if( m.match(q) ) name = m.matched(1);
				game.gotoDemo(name);
				return;
			}
			if( q.indexOf("menu=1") >= 0 ) {
				game.gotoMenu();
				return;
			}
			if( q.indexOf("battle=1") >= 0 ) {
				// 调试: 跳过菜单直接进战斗 (P1 vs CPU, Stage01)
				game.mode = 0;
				game.p1Char = 0;
				game.p2Char = 1;
				game.p1Pal = 0;
				game.p2Pal = 1;
				game.p2Cpu = true;
				game.gotoBattle();
				return;
			}
			if( q.indexOf("flow=1") >= 0 ) {
				kd.core.FlowTest.run(game);
			}
			#end
		};
		Assets.loadAll();
	}

	override function onResize() {
		super.onResize();
		fitCanvas();
	}

	/** 使 canvas 物理尺寸与 CSS 尺寸保持 320x240 的强制整数倍 (Pixel-Perfect Integer Scaling) */
	function fitCanvas() {
		#if js
		var cv:js.html.CanvasElement = cast js.Browser.document.getElementById('webgl');
		if( cv == null ) return;
		var winW:Float = js.Browser.window.innerWidth;
		var winH:Float = js.Browser.window.innerHeight;
		// 强制计算最大整数倍比例 (如 1x, 2x, 3x, 4x...)，彻底消除非整数缩放带来的 1px 细线缝隙
		var scale = Math.max(1, Math.min(Math.floor(winW / 320), Math.floor(winH / 240)));
		var targetW = Std.int(320 * scale);
		var targetH = Std.int(240 * scale);

		cv.width = targetW;
		cv.height = targetH;
		cv.style.width = targetW + "px";
		cv.style.height = targetH + "px";

		haxe.Timer.delay(() -> {
			if( s2d != null ) {
				s2d.scaleMode = Stretch(320, 240);
				s2d.checkResize();
			}
		}, 50);
		#end
	}

	override function update(dt:Float) {
		super.update(dt);
		if( game != null ) game.tick(dt);
	}

	static function main() {
		new Main();
	}
}
