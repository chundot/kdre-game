package kd.ui;

import kd.res.Assets;

/**
 * ConfigState — 完整复刻原版设置菜单 (KD.exe 状态 5, 6, 7)。
 * 完美对齐原版截图:
 * 1. 主设置菜单 (State 5: sub_44E835 / sub_4557D1):
 *    - 标题窗口 (13,1 / 14x3): "コンフィグ　メニュー";
 *    - 主设置窗口 (10,5 / 20x18): 居中纵向 7 行滚动视口 (Y=58..154), 右对齐数值 (X=224), ▲/▼ 闪烁指示符;
 * 2. 武器出现率设置 (State 6: sub_466E2D / sub_466F20):
 *    - 顶部头条窗口 (2,1 / 25x3): "のこりポイント" + " %4dP( %3d.%02d%%)";
 *    - 主窗口 (2,4 / 36x19): 2列x4行 8 个武器槽位, #C67100 纯色底框 + 居中武器图标 (WeaponCG/TP) + 点数 + 百分比;
 *    - 总点数 140P, Select(Shift) 清零, 左右微调;
 * 3. 键位设置 (State 7: sub_44FE2E / sub_455268):
 *    - 全屏大窗 (1,1 / 38x22): DEVICE / 方向键 / A,B,C,A+B,A+C / SELECT,START;
 *    - 1P..4P 键位表格展示与玩家切换。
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

	// 14 种武器对应的 CG 帧号 (KD.exe dword_4B719C)
	static final WEAPON_CG_FRAMES = [8, 21, 22, 23, 34, 48, 57, 65, 69, 80, 96, 111, 173, 180];

	// ---- 配置项统一转发到 kd.core.Config (单一来源 + localStorage 持久化) ----
	static var fpsDisplay(get, set):Bool;
	static function get_fpsDisplay() return kd.core.Config.fpsDisplay;
	static function set_fpsDisplay(v:Bool) { kd.core.Config.fpsDisplay = v; kd.core.Config.save(); return v; }

	static var speedIndex(get, set):Int;
	static function get_speedIndex() return kd.core.Config.speedIndex;
	static function set_speedIndex(v:Int) { kd.core.Config.speedIndex = v; kd.core.Config.save(); return v; }

	static var hitStop(get, set):Bool;
	static function get_hitStop() return kd.core.Config.hitStop;
	static function set_hitStop(v:Bool) { kd.core.Config.hitStop = v; kd.core.Config.save(); return v; }

	static var sameChar(get, set):Bool;
	static function get_sameChar() return kd.core.Config.sameChar;
	static function set_sameChar(v:Bool) { kd.core.Config.sameChar = v; kd.core.Config.save(); return v; }

	static var damageDisplay(get, set):Bool;
	static function get_damageDisplay() return kd.core.Config.damageDisplay;
	static function set_damageDisplay(v:Bool) { kd.core.Config.damageDisplay = v; kd.core.Config.save(); return v; }

	static var weaponCount(get, set):Int;
	static function get_weaponCount() return kd.core.Config.weaponCount;
	static function set_weaponCount(v:Int) { kd.core.Config.weaponCount = v; kd.core.Config.save(); return v; }

	static var attackButtonGuard(get, set):Bool;
	static function get_attackButtonGuard() return kd.core.Config.attackButtonGuard;
	static function set_attackButtonGuard(v:Bool) { kd.core.Config.attackButtonGuard = v; kd.core.Config.save(); return v; }

	static var randomMartialType(get, set):Bool;
	static function get_randomMartialType() return kd.core.Config.randomMartialType;
	static function set_randomMartialType(v:Bool) { kd.core.Config.randomMartialType = v; kd.core.Config.save(); return v; }

	static var weaponPoints(get, set):Array<Int>;
	static function get_weaponPoints() return kd.core.Config.weaponPoints;
	static function set_weaponPoints(v:Array<Int>) { kd.core.Config.weaponPoints = v; kd.core.Config.save(); return v; }

	static final SPEEDS = kd.core.Config.SPEEDS;

	var game:kd.core.Game;
	var mode:Int = 0; // 0=主菜单 (State 5), 1=武器出现率 (State 6), 2=键位 (State 7)

	// State 5 主菜单
	var sel = 0;
	var scrollOffset = 0;
	var mainRoot:h2d.Object;
	var itemRoot:h2d.Object;
	var cursorIcon:h2d.Bitmap;
	var upArrow:h2d.Bitmap;
	var downArrow:h2d.Bitmap;

	// State 6 武器出现率
	var weaponRoot:h2d.Object;
	var weaponItemsRoot:h2d.Object;
	var weaponSel = 0; // 0..13
	var weaponScrollRow = 0; // 0..3 (4行可见)
	var weaponCursor:h2d.Bitmap;
	var weaponUpArrow:h2d.Bitmap;
	var weaponDownArrow:h2d.Bitmap;
	var weaponTitlePoints:h2d.Object;

	// State 7 键位设置
	var keyRoot:h2d.Object;
	var keyPlayerSel = 0; // 0..3 (1P..4P)
	var keyCursor:h2d.Bitmap;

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

		// 底层平铺背景
		UiKit.menuBackground(this);

		mainRoot = new h2d.Object(this);
		buildMainMenu();

		weaponRoot = new h2d.Object(this);
		weaponRoot.visible = false;
		buildWeaponMenu();

		keyRoot = new h2d.Object(this);
		keyRoot.visible = false;
		buildKeyMenu();

		updateDesc();
	}

	// =========================================================================
	// STATE 5: 主设置菜单
	// =========================================================================
	function buildMainMenu() {
		// 标题窗口 (13,1 / 14x3)
		UiKit.menuWindowTiles(mainRoot, 13, 1, 14, 3, true);
		KFont.drawText(mainRoot, 160, 16, "コンフィグ　メニュー", 4);

		// 主窗口 (10,5 / 20x18: 160x144, Y=40..184)
		UiKit.menuWindowTiles(mainRoot, 10, 5, 20, 18, true);

		// 上下指示符
		upArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (199 % 16), 8 * Std.int(199 / 16), 8, 8), mainRoot);
		upArrow.x = 156; upArrow.y = 46;
		downArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (200 % 16), 8 * Std.int(200 / 16), 8, 8), mainRoot);
		downArrow.x = 156; downArrow.y = 170;

		// 光标
		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), mainRoot);
		cursorIcon.x = 92; cursorIcon.y = 58;

		itemRoot = new h2d.Object(mainRoot);
		refreshMainItems();
	}

	function refreshMainItems() {
		if( itemRoot == null ) return;
		itemRoot.removeChildren();

		for( i in 0...7 ) {
			var idx = scrollOffset + i;
			if( idx >= ITEMS.length ) break;
			var y = 58 + i * 16;
			// 选项名称 (104, y)
			KFont.drawText(itemRoot, 104, y, ITEMS[idx]);
			// 选项值 (右对齐至 X=224, 完美对齐原版截图 1)
			var valStr = getValueString(idx);
			if( valStr != "" ) {
				KFont.drawRight(itemRoot, 224, y, valStr);
			}
		}
		cursorIcon.y = 58 + (sel - scrollOffset) * 16;
	}

	function getValueString(idx:Int):String {
		return switch( idx ) {
			case 0: fpsDisplay ? "ON" : "OFF";
			case 1: SPEEDS[speedIndex % SPEEDS.length];
			case 2: hitStop ? "ON" : "OFF";
			case 3: sameChar ? "ON" : "OFF";
			case 4: damageDisplay ? "ON" : "OFF";
			case 5: Std.string(weaponCount);
			case 6: attackButtonGuard ? "ON" : "OFF";
			case 7: randomMartialType ? "ON" : "OFF";
			default: "";
		};
	}

	// =========================================================================
	// STATE 6: 武器出现率设置 (ぶきのしゅつげんりつ)
	// =========================================================================
	function buildWeaponMenu() {
		// 标题窗口 (2,1 / 25x3: 200x24)
		UiKit.menuWindowTiles(weaponRoot, 2, 1, 25, 3, true);
		KFont.drawText(weaponRoot, 24, 18, "のこりポイント");
		weaponTitlePoints = new h2d.Object(weaponRoot);

		// 主窗口 (2,4 / 36x19: 288x152)
		UiKit.menuWindowTiles(weaponRoot, 2, 4, 36, 19, true);

		// 上下指示符
		weaponUpArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (199 % 16), 8 * Std.int(199 / 16), 8, 8), weaponRoot);
		weaponUpArrow.x = 160; weaponUpArrow.y = 36;
		weaponDownArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (200 % 16), 8 * Std.int(200 / 16), 8, 8), weaponRoot);
		weaponDownArrow.x = 160; weaponDownArrow.y = 176;

		// 光标
		weaponCursor = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), weaponRoot);

		weaponItemsRoot = new h2d.Object(weaponRoot);
	}

	function refreshWeaponMenu() {
		if( weaponItemsRoot == null ) return;
		weaponItemsRoot.removeChildren();
		if( weaponTitlePoints != null ) weaponTitlePoints.removeChildren();

		var totalPts = 0;
		for( p in weaponPoints ) totalPts += p;
		var remainPts = 140 - totalPts;
		if( remainPts < 0 ) remainPts = 0;
		var remPct100 = Std.int(10000 * remainPts / 140);
		var remStr = StringTools.lpad(Std.string(remainPts), " ", 3) + "P(" +
			StringTools.lpad(Std.string(Std.int(remPct100 / 100)), " ", 3) + "." +
			StringTools.lpad(Std.string(remPct100 % 100), "0", 2) + "%)";
		KFont.drawRight(weaponTitlePoints, 204, 18, remStr);

		// 绘制 8 个可见武器槽 (2 列 x 4 行)
		for( j in 0...8 ) {
			var wIdx = j + 2 * weaponScrollRow;
			if( wIdx >= 14 ) break;

			var col = j % 2;
			var row = Std.int(j / 2);
			var xLeft = 136 * col + 36;
			var yTop = 34 * row + 44;

			// 1. 棕黄色底框 (24x24, #C67100 / sub_49FFEC(0xC6, 0x71, 0))
			var bgTile = h2d.Tile.fromColor(0xffc67100, 24, 24);
			var bgBm = new h2d.Bitmap(bgTile, weaponItemsRoot);
			bgBm.x = xLeft; bgBm.y = yTop;

			// 2. 居中武器图标 (xLeft + 12, yTop + 20)
			drawWeaponIcon(weaponItemsRoot, wIdx, xLeft + 12, yTop + 20);

			// 3. 点数 (X=xLeft+48, Y=yTop+4)
			var pts = weaponPoints[wIdx];
			var ptsStr = StringTools.lpad(Std.string(pts), " ", 2) + "P";
			KFont.drawText(weaponItemsRoot, xLeft + 48, yTop + 4, ptsStr);

			// 4. 百分比 (X=xLeft+32, Y=yTop+16)
			var pct100 = Std.int(10000 * pts / 140);
			var pctStr = "(" + StringTools.lpad(Std.string(Std.int(pct100 / 100)), " ", 3) + "." +
				StringTools.lpad(Std.string(pct100 % 100), "0", 2) + "%)";
			KFont.drawText(weaponItemsRoot, xLeft + 32, yTop + 16, pctStr);
		}

		// 更新光标位置
		var selCol = weaponSel % 2;
		var selRow = Std.int(weaponSel / 2) - weaponScrollRow;
		weaponCursor.x = 136 * selCol + 24;
		weaponCursor.y = 34 * selRow + 52;
	}

	function drawWeaponIcon(parent:h2d.Object, wIdx:Int, cx:Float, cy:Float) {
		var cgIdx = WEAPON_CG_FRAMES[wIdx];
		var bmp = Assets.weaponBmp;
		var cg = Assets.weaponCg;
		var tp = Assets.weaponTp;
		if( bmp == null || cg == null || tp == null || cgIdx >= cg.length ) return;

		var tex = kd.gfx.Bmp2Tile.get("weapon", bmp, bmp.palette, 0);
		var frame = cg[cgIdx];
		for( part in frame.parts ) {
			if( part.tpIndex < 0 || part.tpIndex >= tp.length ) continue;
			var pat = tp[part.tpIndex];
			var flipX = (part.flags1 & 1) != 0;
			var flipY = (part.flags1 & 2) != 0;

			for( r in 0...pat.height ) {
				for( c in 0...pat.width ) {
					var tIdx = pat.tileIndices[r * pat.width + c];
					if( tIdx <= 0 ) continue;
					var tile0 = tIdx - 1;
					var subTile = tex.sub((tile0 % 16) * 8, Std.int(tile0 / 16) * 8, 8, 8);
					var bm = new h2d.Bitmap(subTile, parent);
					bm.x = cx + part.offsetX + (flipX ? (pat.width - 1 - c) * 8 : c * 8);
					bm.y = cy + part.offsetY + (flipY ? (pat.height - 1 - r) * 8 : r * 8);
					if( flipX ) { bm.scaleX = -1; bm.x += 8; }
					if( flipY ) { bm.scaleY = -1; bm.y += 8; }
				}
			}
		}
	}

	// =========================================================================
	// STATE 7: 键位设置 (キーコンフィグ)
	// =========================================================================
	function buildKeyMenu() {
		// 全屏大窗口 (1,1 / 38x22: 304x176)
		UiKit.menuWindowTiles(keyRoot, 1, 1, 38, 22, true);

		// 顶部标签 (1P..4P, > 指示符)
		KFont.drawText(keyRoot, 90, 16, "1P");
		KFont.drawText(keyRoot, 142, 16, "2P");
		KFont.drawText(keyRoot, 194, 16, "3P");
		KFont.drawText(keyRoot, 246, 16, "4P");
		KFont.drawText(keyRoot, 296, 16, "->");

		// 左侧行标 (严格对应 sub_455268)
		var labels = [
			{ y: 32, t: "DEVICE" },
			{ y: 52, t: "UP" }, { y: 62, t: "DOWN" }, { y: 72, t: "LEFT" }, { y: 82, t: "RIGHT" },
			{ y: 102, t: "A" }, { y: 112, t: "B" }, { y: 122, t: "C" },
			{ y: 132, t: "A+B" }, { y: 142, t: "A+C" },
			{ y: 162, t: "SELECT" }, { y: 172, t: "START" }
		];
		for( l in labels ) KFont.drawText(keyRoot, 16, l.y, l.t);

		// 1P..4P 默认按键表 (原版截图 3)
		var colData = [
			{ x: 90, vals: ["KB", "W", "S", "A", "D", "J", "K", "L", "U", "I", "Shift", "Enter"] },
			{ x: 142, vals: ["KB", "Num 8", "Num 2", "Num 4", "Num 6", "I", "O", "P", "K", "L", "8", "9"] },
			{ x: 194, vals: ["KB", "Y", "B", "G", "J", "A", "S", "D", "Z", "X", "Q", "W"] },
			{ x: 246, vals: ["KB", "Num 8", "Num 2", "Num 4", "Num 6", "I", "O", "P", "K", "L", "8", "9"] },
		];
		var rowYs = [32, 52, 62, 72, 82, 102, 112, 122, 132, 142, 162, 172];
		for( c in colData ) {
			for( ri in 0...rowYs.length ) {
				KFont.drawText(keyRoot, c.x, rowYs[ri], c.vals[ri]);
			}
		}

		keyCursor = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), keyRoot);
		refreshKeyMenu();
	}

	function refreshKeyMenu() {
		var xs = [90, 142, 194, 246];
		keyCursor.x = xs[keyPlayerSel % 4] - 12;
		keyCursor.y = 16;
	}

	// =========================================================================
	// 说明与交互循环
	// =========================================================================
	function updateDesc() {
		if( descRoot != null ) descRoot.remove();
		if( mode == 0 ) {
			descRoot = KFont.drawMulti(this, 16, 208, DESCS[sel]);
		} else if( mode == 1 ) {
			descRoot = KFont.drawMulti(this, 16, 208, "へんこうする　ぶきを　えらんでください\nセレクトで　すべての　ぶきを　０ポイントに　します");
		} else if( mode == 2 ) {
			descRoot = KFont.drawMulti(this, 16, 208, "せっていを　へんこうする　プレイヤーを　えらんでください");
		}
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;

		var blink = (Std.int(tickCount / 5) % 2) == 1;

		if( mode == 0 ) {
			// 主菜单
			upArrow.visible = (scrollOffset > 0) && blink;
			downArrow.visible = (scrollOffset < (ITEMS.length - 7)) && blink;

			if( kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W) ) {
				sel = (sel + ITEMS.length - 1) % ITEMS.length;
				if( sel < scrollOffset ) scrollOffset = sel;
				else if( sel >= scrollOffset + 7 ) scrollOffset = sel - 6;
				// 光标音 (sub_44E835 L42374: 上下光标移动播 Cursour)
				kd.res.SoundBank.playSe("Cursour");
				refreshMainItems();
				updateDesc();
			}
			if( kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S) ) {
				sel = (sel + 1) % ITEMS.length;
				if( sel >= scrollOffset + 7 ) scrollOffset = sel - 6;
				else if( sel < scrollOffset ) scrollOffset = sel;
				kd.res.SoundBank.playSe("Cursour");
				refreshMainItems();
				updateDesc();
			}

			var change = 0;
			if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) change = -1;
			if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) change = 1;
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
				refreshMainItems();
			}

			if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
				switch( sel ) {
					case 0: fpsDisplay = !fpsDisplay; refreshMainItems();
					case 1: speedIndex = (speedIndex + 1) % SPEEDS.length; refreshMainItems();
					case 2: hitStop = !hitStop; refreshMainItems();
					case 3: sameChar = !sameChar; refreshMainItems();
					case 4: damageDisplay = !damageDisplay; refreshMainItems();
					case 5: weaponCount = (weaponCount + 1) % 9; refreshMainItems();
					case 6: attackButtonGuard = !attackButtonGuard; refreshMainItems();
					case 7: randomMartialType = !randomMartialType; refreshMainItems();
					case 8:
						// 进入子菜单确认音 (sub_44E835 L42390: 项 8/9 确认播 Click)
						kd.res.SoundBank.playSe("Click");
						mode = 1;
						mainRoot.visible = false;
						weaponRoot.visible = true;
						refreshWeaponMenu();
						updateDesc();
					case 9:
						kd.res.SoundBank.playSe("Click");
						mode = 2;
						mainRoot.visible = false;
						keyRoot.visible = true;
						refreshKeyMenu();
						updateDesc();
				}
			}

			if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
				game.gotoMenu();
			}
		} else if( mode == 1 ) {
			// 武器出现率
			weaponUpArrow.visible = (weaponScrollRow > 0) && blink;
			weaponDownArrow.visible = (weaponScrollRow < 3) && blink;

			if( kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W) ) {
				if( weaponSel >= 2 ) weaponSel -= 2;
				if( Std.int(weaponSel / 2) < weaponScrollRow ) weaponScrollRow = Std.int(weaponSel / 2);
				refreshWeaponMenu();
			}
			if( kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S) ) {
				if( weaponSel + 2 < 14 ) weaponSel += 2;
				if( Std.int(weaponSel / 2) >= weaponScrollRow + 4 ) weaponScrollRow = Std.int(weaponSel / 2) - 3;
				refreshWeaponMenu();
			}
			if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) {
				if( weaponSel % 2 == 1 ) weaponSel -= 1;
				refreshWeaponMenu();
			}
			if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
				if( weaponSel % 2 == 0 && weaponSel + 1 < 14 ) weaponSel += 1;
				refreshWeaponMenu();
			}

			// J / L 增减当前选中武器的点数
			if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.L) ) {
				weaponPoints[weaponSel] = (weaponPoints[weaponSel] + 1) % 141;
				refreshWeaponMenu();
			}
			// Select / Shift 清零所有武器点数
			if( kd.core.InputEdge.pressed(hxd.Key.SHIFT) ) {
				for( i in 0...14 ) weaponPoints[i] = 0;
				refreshWeaponMenu();
			}

			if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
				mode = 0;
				weaponRoot.visible = false;
				mainRoot.visible = true;
				refreshMainItems();
				updateDesc();
			}
		} else if( mode == 2 ) {
			// 键位设置
			if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) {
				keyPlayerSel = (keyPlayerSel + 4 - 1) % 4;
				// 玩家列表切换音 (sub_44ED4D L42535: 列表滚动播 Cursour)
				kd.res.SoundBank.playSe("Cursour");
				refreshKeyMenu();
			}
			if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
				keyPlayerSel = (keyPlayerSel + 1) % 4;
				kd.res.SoundBank.playSe("Cursour");
				refreshKeyMenu();
			}

			if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE)
				|| kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
				if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) )
					kd.res.SoundBank.playSe("Click");
				mode = 0;
				keyRoot.visible = false;
				mainRoot.visible = true;
				refreshMainItems();
				updateDesc();
			}
		}
	}
}
