package kd.ui;

/** 原版状态16：显示本回合各场名次，确认时才统一提交 POINT。 */
class StoryResultState extends h2d.Object {
	var game:kd.core.Game;
	var built = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(build);
	}

	function teamName(team:Int):String {
		if( team == 0 ) return kd.core.StoryData.profiles[0].name + "チーム";
		var mem = kd.core.StoryData.teams[team];
		return kd.res.Assets.chars[mem[0]].name + "チーム";
	}

	function build() {
		if( built ) return;
		built = true;
		UiKit.menuBackground(this);
		UiKit.menuWindowTiles(this, 5, 1, 30, 3, true);
		KFont.drawText(this, 160, 16, "だい" + KFont.fw(kd.core.StoryData.round) + "かいせん　けっか", 4);
		UiKit.menuWindowTiles(this, 3, 5, 34, 18, true);
		var S = kd.core.StoryData;
		var rows:Array<{ team:Int, rank:Int, gain:Int }> = [];
		for( bi in 0...S.battles.length ) {
			var g = S.battles[bi];
			for( s in 0...g.length ) {
				var rank = S.resultRanks[bi][s];
				var gain = g.length == 2 ? (rank == 1 ? 4 : 2) : 5 - rank;
				rows.push({ team: g[s], rank: rank, gain: gain });
			}
		}
		rows.sort((a, b) -> a.rank == b.rank ? a.team - b.team : a.rank - b.rank);
		for( i in 0...rows.length ) {
			if( i >= 8 ) break;
			var r = rows[i];
			var x = i < 4 ? 40 : 176;
			var y = 56 + (i % 4) * 32;
			KFont.drawText(this, x, y, KFont.fw(r.rank) + "い　" + teamName(r.team));
			KFont.drawText(this, x + 40, y + 16, "+" + KFont.fw(r.gain) + " POINT");
		}
		KFont.drawText(this, 160, 216, "Ａ　つぎへ", 4);
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			kd.res.SoundBank.playSe("Click");
			kd.core.StoryData.commitRoundPoints();
			if( kd.core.StoryData.round <= 15 && kd.core.StoryData.round % 5 == 0 )
				game.playStoryDemo("TigerDemo01", () -> game.gotoStoryRanking(false));
			else
				game.gotoStoryRanking(false);
		}
	}
}
