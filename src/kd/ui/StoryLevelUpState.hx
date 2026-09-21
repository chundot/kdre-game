package kd.ui;

/**
 * 原版状态 18 レベルアップ (init `sub_45CF7B` L47809 / 帧 `sub_45D7AB` L48051 / 成长 `sub_45D835` L48078)。
 *
 * - 标题窗 tile(5,1,30,3) → px(40,8) 240×24; 标题 "$1れべるあっぷ　はっぴょう$1" 居中 @ (160,16);
 * - 两栏面板 tile(20*i,5,20,15) → px(0,40)/(160,40) 各 160×120;
 *   栏基准 v22 = 160i+8、首行 v21 = 48;
 * - 角色名 @ (v22+8,48); 「ＬＶ」@ (v22,64) + LV 增量 "+%2d"/"---" 半宽 @ (v22+40,64);
 * - 10 项标签 (顺序: ＨＰ/てわざ/あしわざ/なげわざ/ばね/ぶき/ぶきなげ/ぼうぎょ/すばやさ/りばーす)
 *   标签 @ (v22 + 80*((j-1)/5), 80 + 16*((j-1)%5)), 前 5 项左栏、后 5 项右栏;
 *   增量 "+%2d"/"---" 半宽左对齐 @ 标签 +40px;
 * - 成长在 init 一次性应用 (applyPendingGrowth), 渲染只显示增量; 无闪烁; 确认 → 状态 19;
 * - 底部一行 @ (16,208)「レベルアップ　おめでとうございます$1」。
 */
class StoryLevelUpState extends h2d.Object {

	/** 显示标签 (原版顺序, 对应角色属性子集)。索引 = 该行取用的内部增量下标。 */
	static final LABELS:Array<String> = ["ＨＰ", "てわざ", "あしわざ", "なげわざ", "ばね", "ぶき", "ぶきなげ", "ぼうぎょ", "すばやさ", "りばーす"];
	/** 标签 → applyPendingGrowth 返回的增量数组下标
	 *  (增量数组序: 0=HP 1=拳 2=踢 3=投 4=武器 5=武器投 6=防御 7=敏捷 8=跳跃 9=逆转)。 */
	static final DELTA_INDEX:Array<Int> = [0, 1, 2, 3, 8, 4, 5, 6, 7, 9];

	var game:kd.core.Game;
	var built = false;
	var leaving = false;
	var deltas:Array<Array<Int>>;
	/** 两名 profile 成长前后的实际 LV 差值，包含等级上限裁剪。 */
	var lvGains:Array<Int> = [];

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		var beforeLevels = [for( p in kd.core.StoryData.profiles ) p.level];
		deltas = kd.core.StoryData.applyPendingGrowth();
		lvGains = [for( i in 0...kd.core.StoryData.profiles.length ) kd.core.StoryData.profiles[i].level - beforeLevels[i]];
		kd.core.StoryData.unlockHiddenSkills();
		KFont.ensure(build);
	}

	/** C "%2d" 带正号: "+%2d" (不足两位前补空格) 或 "---" (0)。 */
	static function gainText(v:Int):String {
		if( v == 0 ) return "---";
		var s = Std.string(v);
		while( s.length < 2 ) s = " " + s;
		return "+" + s;
	}

	function build() {
		if( built ) return;
		built = true;
		UiKit.menuBackground(this);
		UiKit.menuWindowTiles(this, 5, 1, 30, 3, true);
		KFont.drawText(this, 160, 16, "$1れべるあっぷ　はっぴょう$1", 4);
		for( i in 0...2 ) UiKit.menuWindowTiles(this, 20 * i, 5, 20, 15, true);
		for( p in 0...2 ) {
			var v22 = 160 * p + 8;
			var v21 = 48;
			var prof = kd.core.StoryData.profiles[p];
			var name = prof.baseCharId > 0
				? kd.res.Assets.chars[prof.baseCharId - 1].name
				: (prof.name != "" ? prof.name : "ゆうしゃ");
			var d = p < deltas.length ? deltas[p] : [for( _ in 0...10 ) 0];
			KFont.drawText(this, v22 + 8, v21, name);
			KFont.drawText(this, v22, v21 + 16, "ＬＶ");
			KFont.drawHalf(this, v22 + 40, v21 + 16, gainText(p < lvGains.length ? lvGains[p] : 0));
			for( j in 0...10 ) {
				var col = Std.int(j / 5);
				var row = j % 5;
				var lx = v22 + 80 * col;
				var ly = v21 + 16 * row + 32;
				KFont.drawText(this, lx, ly, LABELS[j]);
				var idx = DELTA_INDEX[j];
				var gain = idx < d.length ? d[idx] : 0;
				KFont.drawHalf(this, lx + 40, ly, gainText(gain));
			}
		}
		KFont.drawText(this, 16, 208, "レベルアップ　おめでとうございます$1");
	}

	public function tick() {
		if( !built || leaving ) return;
		if( kd.core.UiInput.confirm() ) {
			leaving = true;
			kd.res.SoundBank.playSe("Click");
			game.gotoAnteroom(game.lastRoundWinTeam);
		}
	}
}
