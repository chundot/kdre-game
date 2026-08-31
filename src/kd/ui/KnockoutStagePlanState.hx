package kd.ui;

/** 状态 21：开赛前为全部 1..9 场预选场地；END 处再次确认才进入状态 23。 */
class KnockoutStagePlanState extends h2d.Object {
	static inline var COLS = 5;
	var game:kd.core.Game;
	var built = false;
	var stageIdx = 0;
	var locked = 0;
	var dyn:h2d.Object;

	public function new(game:kd.core.Game) {
		super(); this.game = game;
		locked = game.knockout.stagePlan.length;
		if( locked > 0 ) stageIdx = game.knockout.stagePlan[locked - 1] - 1;
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return; built = true;
		UiKit.menuBackground(this);
		UiKit.menuWindowTiles(this, 7, 1, 26, 3, true);
		KFont.drawText(this, 160, 10, "ステージ　よせん", 4);
		dyn = new h2d.Object(this); refresh();
	}

	function refresh() {
		dyn.removeChildren();
		UiKit.menuWindowTiles(dyn, 5, 5, 30, 14, true);
		for( i in 0...13 ) {
			var x = 56 + (i % COLS) * 48, y = 52 + Std.int(i / COLS) * 28;
			KFont.drawText(dyn, x, y, (i == stageIdx && locked < game.knockout.gameCount ? "＞" : " ") + KFont.fw(i + 1));
		}
		if( locked < game.knockout.gameCount )
			KFont.drawText(dyn, 64, 148, "だい" + KFont.fw(locked + 1) + "しあい　ステージ " + KFont.fw(stageIdx + 1));
		else KFont.drawText(dyn, 136, 148, "＞ＥＮＤ＜");
		var plan = "";
		for( i in 0...game.knockout.stagePlan.length ) plan += KFont.fw(i + 1) + ":" + KFont.fw(game.knockout.stagePlan[i]) + " ";
		KFont.drawText(dyn, 32, 172, plan);
		KFont.drawText(dyn, 16, 208, "Ａ：けってい　Ｂ：ひとつもどる　ＳＴＡＲＴ：ランダム");
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		var d = game.knockout;
		var left = kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A);
		var right = kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D);
		var up = kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W);
		var down = kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S);
		var ok = kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER);
		var cancel = kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE);
		var start = kd.core.InputEdge.pressed(hxd.Key.SPACE) || kd.core.InputEdge.pressed(hxd.Key.SHIFT);
		if( locked < d.gameCount && (left || right || up || down) ) {
			var delta = left ? -1 : (right ? 1 : (up ? -COLS : COLS));
			stageIdx = (stageIdx + delta + 26) % 13;
			kd.res.SoundBank.playSe("Cursour"); refresh();
		}
		if( start && locked < d.gameCount ) {
			while( d.stagePlan.length < d.gameCount ) d.stagePlan.push(1 + Std.int(Math.random() * 13));
			locked = d.gameCount; kd.res.SoundBank.playSe("Click"); refresh();
			return;
		}
		if( ok ) {
			kd.res.SoundBank.playSe("Click");
			if( locked >= d.gameCount ) game.gotoKnockoutLineup();
			else { d.stagePlan.push(stageIdx + 1); locked++; refresh(); }
		} else if( cancel ) {
			if( locked > 0 ) {
				locked--; stageIdx = d.stagePlan.pop() - 1; refresh();
			} else game.gotoKnockoutTeamSelect();
		}
	}
}
