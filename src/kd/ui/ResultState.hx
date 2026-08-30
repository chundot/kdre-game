package kd.ui;

/**
 * ResultState — 胜负结算画面 (320x240 原生, KFont 原版字体)。
 * 原版用语: ＯＫ! (0x4B1F1C), ひきわけ等; WIN!! 呼语 = System03 第 3 段。
 */
class ResultState extends h2d.Object {

	var game:kd.core.Game;
	var winTeam:Int;
	var tickCount = 0;

	public function new(game:kd.core.Game, winTeam:Int) {
		super();
		this.game = game;
		this.winTeam = winTeam;

		// 半透明黑底 (320x240)
		var g = new h2d.Graphics(this);
		g.beginFill(0x000000, 0.75);
		g.drawRect(0, 0, 320, 240);
		g.endFill();

		KFont.ensure(() -> {
			if( winTeam < 0 ) {
				KFont.drawText(this, 160, 100, "ひきわけ", 4, true);
			} else {
				kd.res.SoundBank.playBgm(winTeam == 0 ? "Winner" : "Loser");
				var mark = winTeam == 0 ? "1>" : "2>";
				KFont.drawText(this, 160, 92, mark, 4);
				KFont.drawText(this, 160, 108, "チーム　ＯＫ！", 4, true, winTeam == 0 ? 0x66ff66 : 0xff6060);
			}
			KFont.drawText(this, 160, 140, "Ｊ　つぎへ　　Ｋ　メニュー", 4);
			KFont.drawText(this, 160, 164, "ＯＫ　" + fw(game.winHistory.length), 4);
		});
	}

	static function fw(n:Int):String {
		var s = Std.string(n);
		var out = "";
		for( i in 0...s.length ) {
			var d = s.charCodeAt(i) - "0".code;
			out += String.fromCharCode(0xFF10 + d);
		}
		return out;
	}

	public function tick() {
		tickCount++;
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			game.winHistory.push(winTeam);
			// 再来一局 (同一配置)
			game.gotoBattle();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
			game.gotoMenu();
		}
	}
}
