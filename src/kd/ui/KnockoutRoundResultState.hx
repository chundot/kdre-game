package kd.ui;

/** 状态 24：显示本场四队名次并提交 200/150/100/50。 */
class KnockoutRoundResultState extends h2d.Object {
	var game:kd.core.Game;
	var built = false;

	public function new(game:kd.core.Game) {
		super(); this.game = game;
		game.knockout.applyPlacement();
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return; built = true;
		UiKit.menuBackground(this);
		UiKit.menuWindowTiles(this, 7, 2, 26, 19, true);
		KFont.drawText(this, 160, 26, "しあい　けっか", 4);
		var d = game.knockout;
		var order = [0, 1, 2, 3];
		order.sort(function(a, b) return d.roundPlacement[a] - d.roundPlacement[b]);
		var points = [200, 150, 100, 50];
		for( i in 0...4 ) {
			var t = order[i], rank = d.roundPlacement[t];
			KFont.drawText(this, 64, 62 + i * 28, KFont.fw(rank) + "い　ＴＥＡＭ " + KFont.fw(t + 1)
				+ "　＋" + KFont.fw(points[rank - 1]) + "　ごうけい " + KFont.fw(d.teams[t].score));
		}
		KFont.drawText(this, 88, 184, d.isFinished() ? "Ａ：さいしゅうけっかへ" : "Ａ：つぎのしあいへ");
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			kd.res.SoundBank.playSe("Click");
			if( game.knockout.isFinished() ) game.gotoKnockoutFinal(); else game.gotoKnockoutLineup();
		}
	}
}
