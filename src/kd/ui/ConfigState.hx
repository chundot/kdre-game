package kd.ui;

/**
 * ConfigState — 设置菜单 (复刻 KD.exe 状态 5: sub_44E835 / sub_455782 / sub_4557D1)。
 * 布局与文字全部取自原版:
 * - 标题窗口: 图块 (13,1) 14x3, "コンフィグ　メニュー" (exe 0x4B20CC);
 * - 主设置窗口: 图块 (10,5) 20x18, 容纳 7 行可见项目 (全量 10 个项目, 0..3 级纵向滚动);
 * - 上下翻页指示符: 顶部 ▲ (字形 199, 156,44) / 底部 ▼ (字形 200, 156,168), 闪烁;
 * - 10 大设置项:
 *   0: ＦＰＳの　ひょうじ (ON/OFF)
 *   1: ゲームスピード (100%/90%/88%/87%/85%/83%/80%/75%/66%/50%)
 *   2: ヒットストップ (ON/OFF)
 *   3: どうキャラたいせん (ON/OFF)
 *   4: ダメージひょうじ (ON/OFF)
 *   5: ぶきのかず (0..8)
 *   6: こうげきボタンガード (ON/OFF)
 *   7: ランダムかくとうタイプ (ON/OFF)
 *   8: ぶきのしゅつげんりつ (子菜单)
 *   9: キーコンフィグ (子菜单)
 * - 底部说明区: (16,208) / (16,224) 两行原版说明。
 */
class ConfigState extends h2d.Object {

	static final ITEMS = [
		"ＦＰＳの　ひょうじ",
		"ゲームスピード",
		"ヒットストップ",
		"どうキャラたいせん",
		"ダメージひょうじ",
		"ぶきのかず",
		"こうげきボタンガード",
		"ランダムかくとうタイプ",
		"ぶきのしゅつげんりつ",
		"キーコンフィグ",
	];

	static final DESCS = [
		"ＯＮにすると　ＦＰＳをひょうじします",
		"ゲームスピードを　せっていできます",
		"ＯＮにすると　ヒットストップを　しようします",
		"ＯＮにすると　おなじキャラで　たいせんできるように　なります",
		"ＯＮにすると　ダメージを　ひょうじします",
		"しようする　ぶきのかずを　せっていできます",
		"ＯＮにすると　こうげきボタンによる　ガードを　しようします",
		"ＯＮにすると　キャラを　ランダムで　けっていしたとき\nかくとうタイプも　ランダムで　けっていされるように　なります",
		"ぶきの　しゅつげんする　かくりつを　へんこうできます",
		"キーコンフィグモードに　うつります",
	];

	static final SPEEDS = ["100%", " 50%", " 66%", " 75%", " 80%", " 83%", " 85%", " 87%", " 88%", " 90%"];

	// 全局配置持久化静态变量 (与 KD.exe 内存对齐)
	public static var fpsDisplay:Bool = false;
	public static var speedIndex:Int = 0;
	public static var hitStop:Bool = true;
	public static var sameChar:Bool = false;
	public static var damageDisplay:Bool = true;
	public static var weaponCount:Int = 4;
	public static var attackButtonGuard:Bool = true;
	public static var randomMartialType:Bool = false;

	var game:kd.core.Game;
	var sel = 0;
	var scrollOffset = 0;
	var itemRoot:h2d.Object;
	var cursorIcon:h2d.Bitmap;
	var upArrow:h2d.Bitmap;
	var downArrow:h2d.Bitmap;
	var descRoot:h2d.Object;
	var subRoot:h2d.Object = null;
	var inSubMenu = false;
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

		// 1. 菜单背景 (System04.bmp: 错位平铺 + 分隔线 + 底部黑底)
		UiKit.menuBackground(this);

		// 2. 标题窗口 "コンフィグ　メニュー" (图块 13,1 / 14x3)
		UiKit.menuWindowTiles(this, 13, 1, 14, 3, true);
		KFont.drawText(this, 160, 16, "コンフィグ　メニュー", 4);

		// 3. 主设置窗口 (图块 10,5 / 20x18)
		UiKit.menuWindowTiles(this, 10, 5, 20, 18, true);

		// 4. 上下翻页三角指示符 (▲ 字形 199 / ▼ 字形 200)
		upArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (199 % 16), 8 * Std.int(199 / 16), 8, 8), this);
		upArrow.x = 156;
		upArrow.y = 44;
		downArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (200 % 16), 8 * Std.int(200 / 16), 8, 8), this);
		downArrow.x = 156;
		downArrow.y = 168;

		// 5. 光标 (54 号实心三角 ▶, 常亮)
		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), this);
		cursorIcon.x = 92;
		cursorIcon.y = 60;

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
			var y = 60 + i * 16;
			// 选项名称 (104, y)
			KFont.drawText(itemRoot, 104, y, ITEMS[idx]);
			// 选项当前值 (200, y / 192, y)
			var valStr = getValueString(idx);
			if( valStr != "" ) {
				var vx = (idx == 1) ? 192 : 200;
				KFont.drawText(itemRoot, vx, y, valStr);
			}
		}

		cursorIcon.y = 60 + (sel - scrollOffset) * 16;
	}

	function getValueString(idx:Int):String {
		return switch( idx ) {
			case 0: fpsDisplay ? "ON" : "OFF";
			case 1: SPEEDS[speedIndex % SPEEDS.length];
			case 2: hitStop ? "ON" : "OFF";
			case 3: sameChar ? "ON" : "OFF";
			case 4: damageDisplay ? "ON" : "OFF";
			case 5: KFont.fw(weaponCount);
			case 6: attackButtonGuard ? "ON" : "OFF";
			case 7: randomMartialType ? "ON" : "OFF";
			default: "";
		};
	}

	function updateDesc() {
		if( descRoot != null ) descRoot.remove();
		descRoot = KFont.drawMulti(this, 16, 208, DESCS[sel]);
	}

	function showKeyConfig() {
		inSubMenu = true;
		if( subRoot != null ) subRoot.remove();
		subRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(subRoot, 4, 3, 32, 19, true);
		KFont.drawText(subRoot, 160, 32, "キーコンフィグ", 4);
		var lines = [
			"1P: カーソルキー(移動)　J:パンチ　K:キック",
			"　　L:ガード　Enter:スタート",
			"2P: WASD(移動)　F:パンチ　G:キック　H:ガード",
			"Ａ＋Ｂ: ジャンプ　Ａ＋Ｃ: つかむ",
			"ダッシュ: 進行方向を素早く２回押し",
		];
		for( i in 0...lines.length )
			KFont.drawText(subRoot, 48, 64 + i * 18, lines[i]);
		KFont.drawText(subRoot, 160, 164, "Ｋ / ＥＳＣ　もどる", 4);
	}

	function showWeaponRate() {
		inSubMenu = true;
		if( subRoot != null ) subRoot.remove();
		subRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(subRoot, 6, 4, 28, 17, true);
		KFont.drawText(subRoot, 160, 40, "ぶきのしゅつげんりつ", 4);
		var lines = [
			"きづち (木槌)　　　　ふつう",
			"タイヤ (輪胎)　　　　ふつう",
			"ドラムかん (油桶)　　ふつう",
			"ばくだん (炸弾)　　　ふつう",
		];
		for( i in 0...lines.length )
			KFont.drawText(subRoot, 64, 72 + i * 18, lines[i]);
		KFont.drawText(subRoot, 160, 152, "Ｋ / ＥＳＣ　もどる", 4);
	}

	function closeSubMenu() {
		inSubMenu = false;
		if( subRoot != null ) { subRoot.remove(); subRoot = null; }
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;

		// 上下三角指示符闪烁 (5 ticks 交替, 对应 sub_44E835: dword_4B93B0 / 5 % 2)
		var blink = (Std.int(tickCount / 5) % 2) == 1;
		upArrow.visible = (scrollOffset > 0) && blink;
		downArrow.visible = (scrollOffset < (ITEMS.length - 7)) && blink;

		if( inSubMenu ) {
			if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE)
				|| hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
				closeSubMenu();
			}
			return;
		}

		// 上下移动光标并滚动
		if( hxd.Key.isPressed(hxd.Key.UP) || hxd.Key.isPressed(hxd.Key.W) ) {
			sel = (sel + ITEMS.length - 1) % ITEMS.length;
			if( sel < scrollOffset ) scrollOffset = sel;
			else if( sel >= scrollOffset + 7 ) scrollOffset = sel - 6;
			refreshItems();
			updateDesc();
		}
		if( hxd.Key.isPressed(hxd.Key.DOWN) || hxd.Key.isPressed(hxd.Key.S) ) {
			sel = (sel + 1) % ITEMS.length;
			if( sel >= scrollOffset + 7 ) scrollOffset = sel - 6;
			else if( sel < scrollOffset ) scrollOffset = sel;
			refreshItems();
			updateDesc();
		}

		// 左右修改具体设置项值
		var change = 0;
		if( hxd.Key.isPressed(hxd.Key.LEFT) || hxd.Key.isPressed(hxd.Key.A) ) change = -1;
		if( hxd.Key.isPressed(hxd.Key.RIGHT) || hxd.Key.isPressed(hxd.Key.D) ) change = 1;

		if( change != 0 ) {
			switch( sel ) {
				case 0: fpsDisplay = !fpsDisplay;
				case 1: speedIndex = (speedIndex + SPEEDS.length + change) % SPEEDS.length;
				case 2: hitStop = !hitStop;
				case 3: sameChar = !sameChar;
				case 4: damageDisplay = !damageDisplay;
				case 5: weaponCount = (weaponCount + 9 + change) % 9;
				case 6: attackButtonGuard = !attackButtonGuard;
				case 7: randomMartialType = !randomMartialType;
				default:
			}
			refreshItems();
		}

		// 确认键 (进入子菜单或切换)
		if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
			switch( sel ) {
				case 0: fpsDisplay = !fpsDisplay; refreshItems();
				case 1: speedIndex = (speedIndex + 1) % SPEEDS.length; refreshItems();
				case 2: hitStop = !hitStop; refreshItems();
				case 3: sameChar = !sameChar; refreshItems();
				case 4: damageDisplay = !damageDisplay; refreshItems();
				case 5: weaponCount = (weaponCount + 1) % 9; refreshItems();
				case 6: attackButtonGuard = !attackButtonGuard; refreshItems();
				case 7: randomMartialType = !randomMartialType; refreshItems();
				case 8: showWeaponRate();
				case 9: showKeyConfig();
			}
		}

		// 返回菜单
		if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
			game.gotoMenu();
		}
	}
}
