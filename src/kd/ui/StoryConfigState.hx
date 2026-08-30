package kd.ui;

/**
 * StoryConfigState — ストーリーモードコンフィグ (复刻 KD.exe 状态 4: init sub_47482E / 帧 sub_474BC1)。
 * 按 C 实测 9 项表 (字符串地址 0x4B6FF8..0x4B7124):
 *   なんいど(ちょやさ/やさしい/ふつう/むずかしい/ちょむず) みかたどうしのあたりはんてい(OFF/ON)
 *   ＣＰＵチームのくみあわせ(ファイル/ランダム) ぶきのかず(0..8) さんかするチームすう(2..16)
 *   いちどにたたかうチームすう(2..4, 总队伍数强制为其倍数) がったいわざのしよう(OFF/ON)
 *   ちけいダメージ(なし/あり) そくしちけい(あり/なし)
 * - 光标 `>>` 实心 (sub_4805DF); 滚动箭头 ▲▼ 按 tick/5%2 闪烁 (L63301-63319, 10 帧周期);
 * - 任意项上确认 → 自创编辑流程 (+112==3 → +108=13, L57271-57289); 取消 → 模式菜单。
 */
class StoryConfigState extends h2d.Object {

	static final ITEMS = [
		"なんいど",
		"みかたどうしのあたりはんてい",
		"ＣＰＵチームのくみあわせ",
		"ぶきのかず",
		"さんかするチームすう",
		"いちどにたたかうチームすう",
		"がったいわざのしよう",
		"ちけいダメージ",
		"そくしちけい",
	];

	static final DESCS = [
		"なんいどを　へんこうできます",
		"おなじチームの　キャラに　こうげきが　あたるかどうかを　せっていします\nＯＮにすると　こうげきが　あたるように　なります",
		"ＣＰＵチームの　くみあわせをけっていするとき　ファイルをもとにするか\nランダムで　えらぶかを　せっていします",
		"しようする　ぶきのかずを　せっていします",
		"たいかいに　さんかする　チームの　かずを　せっていします\nプレイヤーの　チームも　ふくんだ　かずなので　ちゅうい",
		"いちどの　たたかいに　さんかする　チームのかずを　せっていします",
		"がったいわざを　しようするか　しないかを　せっていします",
		"ちけいからの　ダメージを　うけるかどうかを　せっていします",
		"そくしするちけいを　ゆうこうにするかどうかを　せっていします",
	];

	static final DIFFICULTIES = ["ちょやさ", "やさしい", "ふつう", "むずかしい", "ちょむず"];
	static final CPU_COMBOS = ["ファイル", "ランダム"];

	var game:kd.core.Game;
	var sel:Int = 0;
	var scrollOffset:Int = 0;
	var itemRoot:h2d.Object;
	var cursorIcon:h2d.Bitmap;
	var upArrow:h2d.Bitmap;
	var downArrow:h2d.Bitmap;
	var descRoot:h2d.Object;
	var tickCount = 0;
	var built = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return;
		built = true;

		UiKit.menuBackground(this);

		// 标题窗 (sub_47482E: 0x4B3E50 ストーリーモードコンフィグ)
		UiKit.menuWindowTiles(this, 12, 1, 17, 3, true);
		KFont.drawText(this, 160, 14, "ストーリーモードコンフィグ", 4);

		// 主窗 (25x16 → 可见 7 行 + 滚动)
		UiKit.menuWindowTiles(this, 8, 5, 25, 16, true);

		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), this);
		upArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (198 % 16), 8 * Std.int(198 / 16), 8, 8), this);
		downArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (200 % 16), 8 * Std.int(200 / 16), 8, 8), this);
		upArrow.x = 156;
		downArrow.x = 156;

		itemRoot = new h2d.Object(this);
		refreshItems();
		updateDesc();
	}

	function refreshItems() {
		if( itemRoot == null ) return;
		itemRoot.removeChildren();

		for( i in 0...7 ) {
			var idx = scrollOffset + i;
			if( idx >= ITEMS.length ) break;
			var y = 58 + i * 16;
			KFont.drawText(itemRoot, 88, y, ITEMS[idx]);
			var valStr = getValueString(idx);
			if( valStr != "" ) KFont.drawRight(itemRoot, 240, y, valStr);
		}
		cursorIcon.x = 76;   // 项目文本 x=88 左侧 (原版 `>>` 实心光标 sub_4805DF)
		cursorIcon.y = 58 + (sel - scrollOffset) * 16;
		upArrow.y = 40;
		downArrow.y = 170;
		// ▲▼ 闪烁 (原版 L63301-63319: tick/5%2==0 才画); 滚动箭头仅在可滚动方向显示
		var blink = (Std.int(tickCount / 5) % 2) == 0;
		upArrow.visible = (scrollOffset > 0) && blink;
		downArrow.visible = (scrollOffset < ITEMS.length - 7) && blink;
	}

	function getValueString(idx:Int):String {
		return switch( idx ) {
			case 0: DIFFICULTIES[kd.core.StoryData.difficulty % DIFFICULTIES.length];
			case 1: kd.core.StoryData.friendlyFire ? "ＯＮ" : "ＯＦＦ";
			case 2: CPU_COMBOS[kd.core.StoryData.cpuCombo % CPU_COMBOS.length];
			case 3: KFont.fw(kd.core.StoryData.weaponCount);
			case 4: KFont.fw(kd.core.StoryData.totalTeams);
			case 5: KFont.fw(kd.core.StoryData.battleTeams);
			case 6: kd.core.StoryData.combineMove ? "ＯＮ" : "ＯＦＦ";
			case 7: kd.core.StoryData.groundDamage ? "あり" : "なし";
			case 8: kd.core.StoryData.instantKillGround ? "あり" : "なし";
			default: "";
		};
	}

	function updateDesc() {
		if( descRoot != null ) descRoot.remove();
		descRoot = KFont.drawMulti(this, 16, 208, DESCS[sel]);
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;

		if( kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W) ) {
			sel = (sel + ITEMS.length - 1) % ITEMS.length;
			if( sel < scrollOffset ) scrollOffset = sel;
			else if( sel >= scrollOffset + 7 ) scrollOffset = sel - 6;
			kd.res.SoundBank.playSe("Cursour");
			refreshItems();
			updateDesc();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S) ) {
			sel = (sel + 1) % ITEMS.length;
			if( sel >= scrollOffset + 7 ) scrollOffset = sel - 6;
			else if( sel < scrollOffset ) scrollOffset = sel;
			kd.res.SoundBank.playSe("Cursour");
			refreshItems();
			updateDesc();
		}

		var change = 0;
		if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) change = -1;
		if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) change = 1;

		if( change != 0 ) {
			var S = kd.core.StoryData;
			switch( sel ) {
				case 0: S.difficulty = (S.difficulty + DIFFICULTIES.length + change) % DIFFICULTIES.length;
				case 1: S.friendlyFire = !S.friendlyFire;
				case 2: S.cpuCombo = (S.cpuCombo + CPU_COMBOS.length + change) % CPU_COMBOS.length;
				case 3: S.weaponCount = (S.weaponCount + 9 + change) % 9;
				case 4:
					// さんかするチームすう 2..16, 且强制为 いちどにたたかうチームすう 的倍数 (L69876-69880)
					var v = S.totalTeams + change;
					v = Std.int(Math.max(2, Math.min(16, v)));
					var b = Std.int(Math.max(2, S.battleTeams));
					v = Std.int(v / b) * b;
					if( v < b ) v = b;
					S.totalTeams = v;
				case 5:
					// いちどにたたかうチームすう 2..4 (L69862-69874); 调整后总队伍数取倍数
					S.battleTeams = Std.int(Math.max(2, Math.min(4, S.battleTeams + change)));
					var b = S.battleTeams;
					S.totalTeams = Std.int(Math.max(b, Std.int(S.totalTeams / b) * b));
			}
			kd.res.SoundBank.playSe("Cursour");
			refreshItems();
		}

		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			// 任意项确认 → 自创编辑流程 (原版 L57271-57289: +112==3 → +108=13)
			kd.res.SoundBank.playSe("Click");
			var players = game.storyPlayerCount;
			kd.core.StoryData.reset();
			kd.core.StoryData.editMode = players;
			kd.core.StoryData.editIdx = 0;
			game.gotoStoryEdit(0);
		}

		if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
			game.gotoMenu();
		}
	}
}
