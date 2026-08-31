package kd.ui;

/** 原版状态17：联赛 POINT 排名；正常进入时确认后结算两名 profile 的经验。 */
class StoryRankingState extends h2d.Object {
	var game:kd.core.Game;
	var viewOnly:Bool;
	var built = false;

	public function new(game:kd.core.Game, viewOnly:Bool) {
		super();
		this.game = game;
		this.viewOnly = viewOnly;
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
		UiKit.menuWindowTiles(this, 8, 1, 24, 3, true);
		KFont.drawText(this, 160, 16, "ランキング", 4);
		UiKit.menuWindowTiles(this, 2, 5, 36, 18, true);
		var S = kd.core.StoryData;
		var order = [for( i in 0...S.points.length ) i];
		order.sort((a, b) -> S.points[a] == S.points[b] ? a - b : S.points[b] - S.points[a]);
		for( i in 0...order.length ) {
			if( i >= 8 ) break;
			var team = order[i];
			var rank = 1;
			for( p in S.points ) if( p > S.points[team] ) rank++;
			var x = i < 4 ? 32 : 168;
			var y = 56 + (i % 4) * 32;
			KFont.drawText(this, x, y, KFont.fw(rank) + "い　" + teamName(team));
			KFont.drawText(this, x + 48, y + 16, KFont.fw(S.points[team]) + " POINT");
		}
		KFont.drawText(this, 160, 216, "Ａ　つぎへ", 4);
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			kd.res.SoundBank.playSe("Click");
			if( viewOnly ) game.gotoAnteroom(game.lastRoundWinTeam, false);
			else if( kd.core.StoryData.calculateExperience() ) game.gotoStoryLevelUp();
			else game.gotoAnteroom(game.lastRoundWinTeam);
		}
	}
}
