package kd.ui;

/** 状态 25..27 第一阶段合并页：奖项 → 总分领奖台 → KK_End。 */
class KnockoutFinalState extends h2d.Object {
	var game:kd.core.Game;
	var built = false;
	var phase = 0;
	var dyn:h2d.Object;

	public function new(game:kd.core.Game) {
		super(); this.game = game;
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return; built = true;
		UiKit.menuBackground(this);
		dyn = new h2d.Object(this); refresh();
	}

	function refresh() {
		dyn.removeChildren();
		UiKit.menuWindowTiles(dyn, 5, 2, 30, 20, true);
		var d = game.knockout, rank = d.overallRank();
		if( phase == 0 ) {
			KFont.drawText(dyn, 160, 26, "かちぬき　しょう", 4);
			KFont.drawText(dyn, 64, 70, "さいたしょうりチーム　ＴＥＡＭ " + KFont.fw(rank[0] + 1));
			KFont.drawText(dyn, 64, 102, "ベストファイト　　　ＴＥＡＭ " + KFont.fw(rank[1] + 1));
			KFont.drawText(dyn, 64, 134, "Ａ：ひょうしょうだいへ");
		} else {
			KFont.drawText(dyn, 160, 26, "さいしゅう　じゅんい", 4);
			for( i in 0...4 ) {
				var t = rank[i];
				KFont.drawText(dyn, 80, 62 + i * 28, KFont.fw(i + 1) + "い　ＴＥＡＭ " + KFont.fw(t + 1)
					+ "　" + KFont.fw(d.teams[t].score) + "Ｐ");
			}
			KFont.drawText(dyn, 104, 180, "Ａ：エンディング");
		}
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			kd.res.SoundBank.playSe("Click");
			if( phase == 0 ) { phase = 1; refresh(); }
			else game.playKnockoutEnd();
		}
	}
}
