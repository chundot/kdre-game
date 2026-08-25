package kd.ui;

/**
 * ResultState — 胜负结算画面。
 */
class ResultState extends h2d.Object {

	var game:kd.core.Game;
	var winTeam:Int;
	var tickCount = 0;

	public function new(game:kd.core.Game, winTeam:Int) {
		super();
		this.game = game;
		this.winTeam = winTeam;

		// 半透明黑底
		var g = new h2d.Graphics(this);
		g.beginFill(0x000000, 0.75);
		g.drawRect(0, 0, 640, 480);
		g.endFill();

		if( winTeam < 0 ) {
			UiKit.text("引き分け (平局)", 240, 120, this, 0xcccccc, 34);
		} else {
			kd.res.SoundBank.playBgm(winTeam == 0 ? "Winner" : "Loser");
			var isP1 = winTeam == 0;
			var t = UiKit.text(isP1 ? "1P チーム勝利!" : "2P/CPU チーム勝利!", 200, 110, this, isP1 ? 0x66ff66 : 0xff6666, 36);
		}
		UiKit.text("J=继续下一局  K=返回菜单", 190, 250, this, 0x9fd8ff, 20);
		UiKit.text("戦績: " + game.winHistory.length + " 戦", 270, 300, this, 0xffffff, 18);
	}

	public function tick() {
		tickCount++;
		if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
			game.winHistory.push(winTeam);
			// 再来一局 (同一配置)
			game.gotoBattle();
		}
		if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
			game.gotoMenu();
		}
	}
}