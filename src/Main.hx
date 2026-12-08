package;

import kd.res.Assets;
import kd.ui.KFont;

class Main extends hxd.App {

	var game:kd.core.Game;

	override function init() {
		super.init();
		hxd.Window.getInstance().title = "熱血格闘伝説 PC Remake (heaps.io)";
		kd.core.Config.load();
		// 原版 KD.ini 兼容读 (C sub_450FF8): /KD/KD.ini 存在则打底应用, localStorage 改动优先
		kd.res.Kd.loadText("KD.ini", t -> { if( t != null ) kd.core.Config.loadIni(t); }, true);
		#if js
		#if kd_debug
		kd.core.DebugRouter.installGlobals();
		#end
		// F1-F4 拦截浏览器默认动作 (F3=查找栏等) — 原版键位: F3 录像 / F4 回放 / F1 退标题
		js.Syntax.code("window.addEventListener('keydown', function(e){ if(e.keyCode>=112 && e.keyCode<=115) e.preventDefault(); }, true)");
		#end
		// 320x240 原生逻辑分辨率: canvas 像素缓冲区固定 320x240, 由 CSS/GPU 执行点对点整数倍缩放
		s2d.scaleMode = Stretch(320, 240);

		Assets.onLoaded = () -> {
			#if (js && kd_debug)
			if( kd.core.DebugRouter.runPreGame() ) return;
			#end
			game = new kd.core.Game(this);
			#if (js && kd_debug)
			kd.core.DebugRouter.routeGame(game);
			#end
		};
		// 资源加载失败屏: 默认字体绘制 (KFont 依赖的字体资源可能同样失败), 黑底列出缺失文件
		Assets.onLoadFail = files -> {
			var o = new h2d.Object(s2d);
			var bg = new h2d.Graphics(o);
			bg.beginFill(0x000000);
			bg.drawRect(0, 0, 320, 240);
			bg.endFill();
			var title = new h2d.Text(hxd.res.DefaultFont.get(), o);
			title.scale(0.5);
			title.x = 8; title.y = 8;
			title.textColor = 0xFF6060;
			title.text = "ASSET LOAD FAILED";
			var list = new h2d.Text(hxd.res.DefaultFont.get(), o);
			list.scale(0.5);
			list.x = 8; list.y = 24;
			list.textColor = 0xFFFFFF;
			list.text = files.slice(0, 8).join("\n") + (files.length > 8 ? "\n..." : "");
			var hint = new h2d.Text(hxd.res.DefaultFont.get(), o);
			hint.scale(0.5);
			hint.x = 8; hint.y = 214;
			hint.textColor = 0xB0B0B0;
			hint.text = "serve via http://localhost:8080/ (not file://)";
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
		kd.core.InputEdge.init(); // 渲染帧层捕获按键沿 (逻辑 tick 与渲染帧解耦后必须缓冲)
		// 逻辑固定 60Hz 定步: 用真实时间戳累积 (hxd.Timer.dt 是 0.95 平滑 EMA, 不反映真实间隔),
		// 与显示刷新率无关 (144Hz 屏不再整体加速)。
		// 菜单/演出固定60Hz；GameSpeed仅在战斗逻辑内按原版跳帧。
		var now = haxe.Timer.stamp();
		var realDt = lastStamp <= 0 ? 1 / 60 : now - lastStamp;
		lastStamp = now;
		speedAcc += realDt * 60;
		if( speedAcc > 2 ) speedAcc = 2; // 卡顿后不追帧, 避免一帧内多次 tick 重放输入
		var outputFrame = speedAcc >= 1;
		if( outputFrame ) {
			speedAcc -= 1;
			if( game != null ) {
				game.advanceUiFrame(); // Once per output dispatch; skipped battle simulation still advances UI time.
				game.tick(dt);
			}
			kd.core.InputEdge.endTick();
			kd.core.UiInput.endTick(); // 手柄沿/连发基线刷新
		}
		updateFps(realDt, outputFrame);
	}

	// ---- FPS 表示 (コンフィグ ＦＰＳのひょうじ) ----
	var speedAcc:Float = 0;
	var lastStamp:Float = 0;
	var fpsAcc:Float = 0;
	var fpsFrames:Int = 0;
	var fpsValue:Int = 0;
	var fpsShown:Int = -1;
	var fpsObj:h2d.Object = null;

	function updateFps(dt:Float, outputFrame:Bool) {
		// C L62003-62016: count output dispatches regardless of ShowFPS,
		// then publish the count after strictly more than one second (no averaging).
		fpsAcc += dt;
		if( outputFrame ) {
			fpsFrames++;
			if( fpsAcc > 1 ) {
				fpsValue = fpsFrames;
				fpsFrames = 0;
				fpsAcc = 0;
			}
		}
		if( !kd.core.Config.fpsDisplay ) {
			if( fpsObj != null ) { fpsObj.remove(); fpsObj = null; }
			fpsShown = -1;
			return;
		}
		if( fpsObj != null && fpsShown == fpsValue ) return;
		KFont.ensure(() -> {
			if( !kd.core.Config.fpsDisplay ) return;
			if( fpsObj != null ) fpsObj.remove();
			// sub_47BC5A uses Font00 digits (ASCII code+15), not Font01 drawHalf.
			fpsObj = KFont.drawText(s2d, 0, 0, KFont.fw(fpsValue));
			fpsShown = fpsValue;
		});
	}

	static function main() {
		new Main();
	}
}
