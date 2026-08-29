package;

import kd.res.Assets;
import kd.ui.KFont;

class Main extends hxd.App {

	var game:kd.core.Game;

	override function init() {
		super.init();
		hxd.Window.getInstance().title = "熱血格闘伝説 PC Remake (heaps.io)";
		kd.core.Config.load();
		#if js
		js.Syntax.code("window.__cfg = {0}", kd.core.Config); // 调试句柄
		js.Syntax.code("window.__kf = {0}", kd.ui.KFont);     // 调试句柄
		js.Syntax.code("window.__sb = {0}", kd.res.SoundBank); // 调试句柄: 音频
		js.Syntax.code("window.__snd = {0}", hxd.snd.Manager.get()); // 调试句柄: 混音器
		#end
		// 320x240 原生逻辑分辨率: canvas 像素缓冲区固定 320x240, 由 CSS/GPU 执行点对点整数倍缩放
		s2d.scaleMode = Stretch(320, 240);

		Assets.onLoaded = () -> {
			#if js
			if( js.Browser.location.search.indexOf("autotest") >= 0 ) {
				kd.core.AutoTest.seven = js.Browser.location.search.indexOf("seven") >= 0;
				kd.core.AutoTest.run();
				return;
			}
			if( js.Browser.location.search.indexOf("jumptest=1") >= 0 ) {
				kd.core.JumpTest.run();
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
			if( q.indexOf("anim=") >= 0 ) {
				// 调试: 动画帧查看器 (?anim=1 或 ?anim=<人物号>)
				var startChar = 0;
				var m2 = ~/anim=([0-9]+)/;
				if( m2.match(q) ) startChar = Std.parseInt(m2.matched(1)) - 1;
				var viewer = new kd.ui.AnimViewerState(game, startChar);
			game.installState(viewer);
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
		if( s2d != null ) {
			s2d.scaleMode = Stretch(320, 240);
			s2d.checkResize();
		}
	}

	override function update(dt:Float) {
		super.update(dt);
		// ゲームスピード 设置: 按百分比节流逻辑帧 (100%=每帧推进)
		var pct = kd.core.Config.speedPercent();
		speedAcc += pct;
		if( speedAcc >= 100 ) {
			speedAcc -= 100;
			if( game != null ) game.tick(dt);
		}
		updateFps(dt);
	}

	// ---- FPS 表示 (コンフィグ ＦＰＳのひょうじ) ----
	var speedAcc:Float = 0;
	var fpsAcc:Float = 0;
	var fpsFrames:Int = 0;
	var fpsObj:h2d.Object = null;

	function updateFps(dt:Float) {
		if( !kd.core.Config.fpsDisplay ) {
			if( fpsObj != null ) { fpsObj.remove(); fpsObj = null; }
			return;
		}
		fpsFrames++;
		fpsAcc += dt;
		if( fpsAcc < 0.5 ) return;
		var v = Std.int(fpsFrames / fpsAcc);
		fpsAcc = 0;
		fpsFrames = 0;
		KFont.ensure(() -> {
			if( fpsObj != null ) fpsObj.remove();
			fpsObj = KFont.drawText(s2d, 4, 4, v + "FPS", 0);
		});
	}

	static function main() {
		new Main();
	}
}
