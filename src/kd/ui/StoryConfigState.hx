package kd.ui;

/**
 * StoryConfigState — 故事模式专属设置 (复刻 KD.exe 状态 4: sub_47482E / sub_47494F / sub_474BC1)。
 * 完美对齐原版截图 3:
 * - 标题窗口 "ストーリーモードコンフィグ" (12,1 / 17x3);
 * - 主窗口 (8,5 / 24x18): 包含难度、队友碰撞、CPU组合、武器数、参赛队伍数、同时对战队伍数、合体技等;
 * - 底部原版多行说明联动。
 */
class StoryConfigState extends h2d.Object {

	static final ITEMS = [
		"なんいど",
		"みかたどうしのあたりはんてい",
		"CPUチームのくみあわせ",
		"ぶきのかず",
		"さんかするチームすう",
		"いちどにたたかうチームすう",
		"がったいわざのしよう",
		"ちけいからのダメージ",
		"そくしするちけい",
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

	static final DIFFICULTIES = ["やさしい", "ふつう", "むずかしい"];
	static final CPU_COMBOS = ["ファイル", "ランダム"];

	public static var difficulty:Int = 1; // 0=やさしい, 1=ふつう, 2=むずかしい
	public static var friendlyFire:Bool = false;
	public static var cpuCombo:Int = 0;
	// 武器数与其他设置界面共享同一持久化来源 (kd.core.Config)
	public static var weaponCount(get, set):Int;
	static function get_weaponCount() return kd.core.Config.weaponCount;
	static function set_weaponCount(v:Int) { kd.core.Config.weaponCount = v; kd.core.Config.save(); return v; }
	public static var totalTeams:Int = 8;
	public static var battleTeams:Int = 4;
	public static var combineMove:Bool = true;
	public static var groundDamage:Bool = true;
	public static var instantKillGround:Bool = true;

	var game:kd.core.Game;
	var sel:Int = 0;
	var scrollOffset:Int = 0;
	var itemRoot:h2d.Object;
	var cursorIcon:h2d.Bitmap;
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

		// 1. 背景 (System04.bmp)
		UiKit.menuBackground(this);

		// 2. 标题窗口 (12,1 / 17x3)
		UiKit.menuWindowTiles(this, 12, 1, 17, 3, true);
		KFont.drawText(this, 160, 14, "ストーリーモードコンフィグ", 4);

		// 3. 主窗口 (8,5 / 24x18)
		UiKit.menuWindowTiles(this, 8, 5, 24, 18, true);

		// 光标
		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), this);
		cursorIcon.x = 76;
		cursorIcon.y = 58;

		// 下翻页箭头
		downArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (200 % 16), 8 * Std.int(200 / 16), 8, 8), this);
		downArrow.x = 160;
		downArrow.y = 170;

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
			if( valStr != "" ) {
				KFont.drawRight(itemRoot, 240, y, valStr);
			}
		}
		cursorIcon.y = 58 + (sel - scrollOffset) * 16;
		downArrow.visible = (scrollOffset < ITEMS.length - 7);
	}

	function getValueString(idx:Int):String {
		return switch( idx ) {
			case 0: DIFFICULTIES[difficulty % DIFFICULTIES.length];
			case 1: friendlyFire ? "ON" : "OFF";
			case 2: CPU_COMBOS[cpuCombo % CPU_COMBOS.length];
			case 3: Std.string(weaponCount);
			case 4: Std.string(totalTeams);
			case 5: Std.string(battleTeams);
			case 6: combineMove ? "ON" : "OFF";
			case 7: groundDamage ? "ON" : "OFF";
			case 8: instantKillGround ? "ON" : "OFF";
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
			// 光标音 (原版故事菜单态 L47648/L47748/L49492 同模式: 光标移动播 Cursour)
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
			switch( sel ) {
				case 0: difficulty = (difficulty + DIFFICULTIES.length + change) % DIFFICULTIES.length;
				case 1: friendlyFire = !friendlyFire;
				case 2: cpuCombo = (cpuCombo + CPU_COMBOS.length + change) % CPU_COMBOS.length;
				case 3: weaponCount = (weaponCount + 9 + change) % 9;
				case 4: totalTeams = Math.round(Math.max(2, Math.min(8, totalTeams + change)));
				case 5: battleTeams = Math.round(Math.max(2, Math.min(4, battleTeams + change)));
				case 6: combineMove = !combineMove;
				case 7: groundDamage = !groundDamage;
				case 8: instantKillGround = !instantKillGround;
			}
			refreshItems();
		}

		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			// 确认音 (原版故事菜单态 L47666/L47754 同模式: 确认播 Click)
			kd.res.SoundBank.playSe("Click");
			if( sel < ITEMS.length - 1 ) {
				sel++;
				if( sel >= scrollOffset + 7 ) scrollOffset = sel - 6;
				refreshItems();
				updateDesc();
			} else {
				game.gotoStoryCharSelect();
			}
		}

		if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
			game.gotoMenu();
		}
	}
}
