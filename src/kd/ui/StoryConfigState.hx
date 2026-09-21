package kd.ui;

/**
 * StoryConfigState — ストーリーモードコンフィグ (复刻 KD.exe 状态 4: init sub_47482E / 帧 sub_474BC1)。
 * 按 C 实测 9 项表 (字符串地址 0x4B6FF8..0x4B7124):
 *   なんいど(ちょやさ/やさしい/ふつう/むずかしい/ちょむず) みかたどうしのあたりはんてい(OFF/ON)
 *   ＣＰＵチームのくみあわせ(ファイル/ランダム) ぶきのかず(0..8) さんかするチームすう(2..16)
 *   いちどにたたかうチームすう(2..4, 总队伍数强制为其倍数) がったいわざのしよう(OFF/ON)
 *   ちけいダメージ(なし/あり) そくしちけい(あり/なし)
 * - 光标 `>>` 实心 (sub_4805DF): x=76, y=68+16×(光标−滚动); 滚动箭头 ▲▼ 字形 199/200 @ x=164,
 *   ▲ y=56 / ▼ y=173, tick/5%2 闪烁 (L63301-63319);
 * - 布局 (sub_4803D8 63223-63265): 项名 x=88 / 值 x=216 (均左对齐, 数值走半宽 Font01 sub_47BC5A) /
 *   行 y=68+16i, 可见 7 行逐行滚动; 标题左锚定 (112,28) (63235-63239);
 * - 任意项上确认 → 自创编辑流程 (+112==3 → +108=13, L57271-57289); **原版无取消出口** (57271-57301 无取消分支)。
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
	var resumeFromSave:Bool;
	var sel:Int = 0;
	var scrollOffset:Int = 0;
	var itemRoot:h2d.Object;
	var cursorIcon:h2d.Bitmap;
	var upArrow:h2d.Bitmap;
	var downArrow:h2d.Bitmap;
	var descRoot:h2d.Object;
	var tickCount = 0;
	var built = false;

	public function new(game:kd.core.Game, resumeFromSave:Bool = false) {
		super();
		this.game = game;
		this.resumeFromSave = resumeFromSave;
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return;
		built = true;

		UiKit.menuBackground(this);

		// 标题窗 (sub_47482E: 0x4B3E50 ストーリーモードコンフィグ; 左锚定 (112,28) 63235-63239)
		UiKit.menuWindowTiles(this, 12, 2, 17, 4, true);
		KFont.drawText(this, 112, 28, "ストーリーモードコンフィグ");

		// 主窗 (25x16 → 可见 7 行 + 滚动)
		UiKit.menuWindowTiles(this, 8, 7, 25, 16, true);

		cursorIcon = new h2d.Bitmap(KFont.pairGlyphTile(">>"), this);
		upArrow = new h2d.Bitmap(KFont.glyphTile(199), this);  // ▲ (SJIS 0x81AA → 字形 199; 198 是 "ＶＳ")
		downArrow = new h2d.Bitmap(KFont.glyphTile(200), this);
		upArrow.x = 164;   // 4*byte6+8*byte4 (63305-63310)
		downArrow.x = 164;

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
			var y = 68 + i * 16;   // 8*byte5+12=68, 行距 16 (63236-63240)
			KFont.drawText(itemRoot, 88, y, ITEMS[idx]);
			// 值列 x=216 左对齐 (byte29=19); 数字走半宽 Font01 (sub_47BC5A), 文本值走全角 (sub_47B91A)
			if( idx >= 3 && idx <= 5 ) KFont.drawHalf(itemRoot, 216, y, getValueString(idx));
			else {
				var valStr = getValueString(idx);
				if( valStr != "" ) KFont.drawText(itemRoot, 216, y, valStr);
			}
		}
		// 原版 sub_4805DF (L63288-63295): sub_47B91A(8*(+28) + 8*(+4) - 12, ...) 的 a1 是
		// **文本块右边缘**, 字形 tile 落在 [a1-8, a1); +28=3(边框), +4=8 → a1=76, tile x=[68,76)。
		// 项目文本 x=88, 故光标与文字间隔 12px (与 AnteroomConfig/菜单一致)。
		cursorIcon.x = 68;
		cursorIcon.y = 68 + (sel - scrollOffset) * 16;
		upArrow.y = 56;
		downArrow.y = 173;   // 8*byte7+8*byte5-11 (63311-63319)
		updateArrows();
	}

	/** ▲▼ 滚动条件 + tick/5%2 闪烁门 (sub_4805DF L63301-63319) — 原版随光标绘制每帧求值, 须逐 tick 刷新 */
	function updateArrows() {
		var blink = (Std.int(game.uiFrame / 5) % 2) == 0;
		upArrow.visible = (scrollOffset > 0) && blink;
		downArrow.visible = (scrollOffset < ITEMS.length - 7) && blink;
	}

	function getValueString(idx:Int):String {
		return switch( idx ) {
			case 0: DIFFICULTIES[kd.core.StoryData.difficulty % DIFFICULTIES.length];
			case 1: kd.core.StoryData.friendlyFire ? "ＯＮ" : "ＯＦＦ";
			case 2: CPU_COMBOS[kd.core.StoryData.cpuCombo % CPU_COMBOS.length];
			case 3: Std.string(kd.core.StoryData.weaponCount);
			case 4: Std.string(kd.core.StoryData.totalTeams);
			case 5: Std.string(kd.core.StoryData.battleTeams);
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

		updateArrows();

		// Shared C menu dispatcher: A > B > horizontal > vertical (L63170-63192).
		if( kd.core.UiInput.confirm() ) {
			kd.res.SoundBank.playSe("Click");
			if( resumeFromSave ) {
				kd.core.StoryData.resumeCycleFromSave();
				game.gotoAnteroom(-1, false, false);
				return;
			}
			var players = game.storyPlayerCount;
			kd.core.StoryData.reset();
			kd.core.StoryData.editMode = players;
			kd.core.StoryData.editIdx = 0;
			game.gotoStoryEdit(0);
			return;
		}
		// B consumes this frame, but this menu has no cancel destination.
		if( kd.core.UiInput.cancel() ) return;

		var change = (kd.core.UiInput.right() ? 1 : 0) - (kd.core.UiInput.left() ? 1 : 0);
		var move = (kd.core.UiInput.down() ? 1 : 0) - (kd.core.UiInput.up() ? 1 : 0);

		if( change != 0 ) {
			var S = kd.core.StoryData;
			switch( sel ) {
				case 0: S.difficulty = (S.difficulty + DIFFICULTIES.length + change) % DIFFICULTIES.length;
				case 1: S.friendlyFire = !S.friendlyFire;
				case 2: S.cpuCombo = (S.cpuCombo + CPU_COMBOS.length + change) % CPU_COMBOS.length;
				case 3: S.weaponCount = (S.weaponCount + 9 + change) % 9;
				case 4:
					// さんかするチームすう 2..16, 且强制为 いちどにたたかうチームすう 的倍数 (L69876-69880)
					var b = Std.int(Math.max(2, S.battleTeams));
					// Menu step equals battleTeams, and wraps before normalization.
					var v = S.totalTeams + change * b;
					if( v > 16 ) v = 2;
					else if( v < 2 ) v = 16;
					v = Std.int(v / b) * b;
					if( v < b ) v = b;
					S.totalTeams = v;
				case 5:
					// いちどにたたかうチームすう 2..4 (L69862-69874); 调整后总队伍数取倍数
					S.battleTeams = 2 + (S.battleTeams - 2 + 3 + change) % 3;
					var b = S.battleTeams;
					S.totalTeams = Std.int(Math.max(b, Std.int(S.totalTeams / b) * b));
				case 6: S.combineMove = !S.combineMove;
				case 7: S.groundDamage = !S.groundDamage;
				case 8: S.instantKillGround = !S.instantKillGround;
			}
			kd.res.SoundBank.playSe("Cursour");
			refreshItems();
		} else if( move != 0 ) {
			sel = (sel + ITEMS.length + move) % ITEMS.length;
			if( sel < scrollOffset ) scrollOffset = sel;
			else if( sel >= scrollOffset + 7 ) scrollOffset = sel - 6;
			kd.res.SoundBank.playSe("Cursour");
			refreshItems();
			updateDesc();
		}
		// 原版此画面无取消出口 (57271-57301 v6==2 无分支): 只能确认进入编辑流程
	}
}
