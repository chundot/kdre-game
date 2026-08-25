package;

import kd.res.Assets;

class Main extends hxd.App {

	var game:kd.core.Game;

	override function init() {
		super.init();
		hxd.Window.getInstance().title = "熱血格闘伝説 PC Remake (heaps.io)";
		// 640x480 逻辑分辨率, 窗口自适应
		s2d.scaleMode = Stretch(640, 480);
		fitCanvas();

		Assets.onLoaded = () -> {
			#if js
			if( js.Browser.location.search.indexOf("autotest") >= 0 ) {
				kd.core.AutoTest.seven = js.Browser.location.search.indexOf("seven") >= 0;
				kd.core.AutoTest.run();
				return;
			}
			if( js.Browser.location.search.indexOf("demo=") >= 0 ) {
				var m = ~/demo=([a-zA-Z0-9_]+)/;
				var name = "Opening";
				if( m.match(js.Browser.location.search) ) name = m.matched(1);
				game = new kd.core.Game(this);
				game.gotoDemo(name);
				return;
			}
			#end
			game = new kd.core.Game(this);
			#if js
			if( js.Browser.location.search.indexOf("flow=1") >= 0 ) {
				kd.core.FlowTest.run(game);
			}
			#end
		};
		Assets.loadAll();
	}

	override function onResize() {
		super.onResize();
		if( s2d != null ) s2d.checkResize();
	}

	/** 使 canvas 物理尺寸跟随窗口 (headless/浏览器 resize 无事件时也生效) */
	function fitCanvas() {
		#if js
		var cv = js.Syntax.code("document.getElementById('webgl')");
		var w = js.Syntax.code("window.innerWidth");
		var h = js.Syntax.code("window.innerHeight");
		cv.width = w;
		cv.height = h;
		haxe.Timer.delay(() -> {
			if( s2d != null ) s2d.checkResize();
		}, 100);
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
