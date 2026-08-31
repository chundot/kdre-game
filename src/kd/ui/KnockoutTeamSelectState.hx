package kd.ui;

/** 状态 22 第一阶段：固定四队、每队六候补的随机建队确认骨架。 */
class KnockoutTeamSelectState extends h2d.Object {
	var game:kd.core.Game;
	var built = false;
	var teamIdx = 0;
	var dyn:h2d.Object;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return;
		built = true;
		UiKit.menuBackground(this);
		UiKit.menuWindowTiles(this, 4, 1, 32, 3, true);
		KFont.drawText(this, 160, 10, "チーム　エントリー", 4);
		if( game.knockout.teams[0].members.length != 6 ) game.knockout.randomFill();
		dyn = new h2d.Object(this);
		refresh();
	}

	function refresh() {
		dyn.removeChildren();
		var d = game.knockout;
		for( t in 0...4 ) {
			var y = 42 + t * 36;
			UiKit.menuWindowTiles(dyn, 3, Std.int(y / 8), 34, 4, false);
			var mark = t < teamIdx ? "ＯＫ" : (t == teamIdx ? "＞" : "　");
			var ctrl = d.teams[t].controller >= 0 ? KFont.fw(d.teams[t].controller + 1) + "Ｐ" : "ＣＰＵ";
			KFont.drawText(dyn, 32, y, mark + "　ＴＥＡＭ " + KFont.fw(t + 1) + "　" + ctrl);
			var ids = "";
			for( m in d.teams[t].members ) ids += KFont.fw(m.charId + 1) + " ";
			KFont.drawText(dyn, 48, y + 16, ids);
		}
		KFont.drawText(dyn, 16, 202, "Ａ：けってい　Ｃ：さいせん　ＳＴＡＲＴ：すべてけってい");
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		var ok = kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER);
		var cancel = kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE);
		var reroll = kd.core.InputEdge.pressed(hxd.Key.L);
		var start = kd.core.InputEdge.pressed(hxd.Key.SPACE) || kd.core.InputEdge.pressed(hxd.Key.SHIFT);
		if( reroll && teamIdx < 4 ) {
			game.knockout.randomizeTeam(teamIdx);
			kd.res.SoundBank.playSe("Cursour"); refresh();
		}
		if( start ) {
			game.knockout.randomFill();
			teamIdx = 4;
			kd.res.SoundBank.playSe("Click");
			game.gotoKnockoutStagePlan();
			return;
		}
		if( ok ) {
			teamIdx++;
			kd.res.SoundBank.playSe("Click");
			if( teamIdx >= 4 ) game.gotoKnockoutStagePlan(); else refresh();
		} else if( cancel ) {
			if( teamIdx > 0 ) { teamIdx--; refresh(); }
			else game.gotoMenu();
		}
	}
}
