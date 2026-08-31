package kd.ui;

/** 原版状态18：init 时永久应用升级，显示两名 profile 的属性增量。 */
class StoryLevelUpState extends h2d.Object {
	static final LABELS = ["ＨＰ", "てわざ", "あしわざ", "なげわざ", "ぶき", "ぶきなげ", "ぼうぎょ", "すばやさ", "ばね", "りばーす"];
	var game:kd.core.Game;
	var built = false;
	var deltas:Array<Array<Int>>;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		deltas = kd.core.StoryData.applyPendingGrowth();
		KFont.ensure(build);
	}

	function build() {
		if( built ) return;
		built = true;
		UiKit.menuBackground(this);
		UiKit.menuWindowTiles(this, 8, 1, 24, 3, true);
		KFont.drawText(this, 160, 16, "レベルアップ", 4);
		UiKit.menuWindowTiles(this, 2, 5, 36, 18, true);
		for( p in 0...2 ) {
			var x = p == 0 ? 24 : 168;
			var prof = kd.core.StoryData.profiles[p];
			KFont.drawText(this, x, 48, prof.name + "　LV" + KFont.fw(prof.level));
			for( i in 0...10 ) {
				var gain = deltas[p][i];
				KFont.drawText(this, x, 64 + i * 14, LABELS[i]);
				KFont.drawRight(this, x + 120, 64 + i * 14, gain > 0 ? "+" + KFont.fw(gain) : "---");
			}
		}
		KFont.drawText(this, 160, 216, "Ａ　つぎへ", 4);
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			kd.res.SoundBank.playSe("Click");
			game.gotoAnteroom(game.lastRoundWinTeam);
		}
	}
}
