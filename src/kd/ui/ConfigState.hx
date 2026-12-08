package kd.ui;

import kd.res.Assets;
import kd.i18n.Locale;
import kd.core.Config;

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

	static final ITEMS = ["fps", "speed", "hitStop", "sameChar", "damage", "weapons",
		"guard", "randomStyle", "rates", "keys", "export", "import", "language"];
	static inline var LANGUAGE_ROW = 12;

	// 14 种武器对应的 CG 帧号 (KD.exe dword_4B719C)
	static final WEAPON_CG_FRAMES = [8, 21, 22, 23, 36, 53, 59, 67, 72, 84, 99, 123, 157, 183];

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
	var weaponEditing = false;
	var weaponScrollRow = 0; // 0..3 (4行可见)
	var weaponCursor:h2d.Bitmap;
	var weaponUpArrow:h2d.Bitmap;
	var weaponDownArrow:h2d.Bitmap;
	var weaponTitlePoints:h2d.Object;

	// State 7 键位设置
	var keyRoot:h2d.Object;
	var keyValsRoot:h2d.Object;
	var keyPlayerSel = 0; // 0..7，四列窗口跟随选择滚动。
	var keyScroll = 0;
	var keyCursor:h2d.Bitmap;
	// 顺序捕获改键 (原版状态 7 相位 2 L42694-42723: 逐键按下→松开生效, 11 项设满退出)
	var keyCaptureSlot:Int = -1;   // -1=未捕获; 0..10 = Config.keyBindings 槽
	var keyDeviceSelect = false;
	var keyCaptureStates:Array<Int> = []; // 2=入场持键待释放，0=空闲，1=已按下待提交。
	var joyCaptureStates:Array<Int> = []; // 摇杆侧同款 (扫码 -4..15 → 20 槽)
	var keyReleaseRun = 2;
	static final ROW_KEYS = ["device", "up", "down", "left", "right", "a", "b", "c", "ab", "ac", "select", "start"];
	static final KEY_ROW_YS = [30, 44, 56, 68, 80, 95, 107, 119, 131, 143, 159, 171];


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
	function label(parent:h2d.Object, x:Int, y:Int, text:String, centered = false):h2d.Object {
		if( Config.language == "ja" )
			return KFont.drawMulti(parent, x, y, text, centered ? 4 : 0);
		return MenuFont.draw(parent, x, y, text, centered);
	}

	function changeLanguage(step:Int) {
		var choices = Locale.languages;
		Config.language = choices[(choices.indexOf(Config.language) + choices.length + step) % choices.length];
		Config.save();
		for( root in [mainRoot, weaponRoot, keyRoot] ) root.removeChildren();
		buildMainMenu();
		buildWeaponMenu();
		buildKeyMenu();
		updateDesc();
	}

	function buildMainMenu() {
		// 标题窗口 (13,1 / 14x3)
		UiKit.menuWindowTiles(mainRoot, 13, 1, 14, 3, true);
		label(mainRoot, 160, 16, Locale.text("config.title"), true);

		// 主窗口 (10,5 / 20x18: 160x144, Y=40..184)
		UiKit.menuWindowTiles(mainRoot, 10, 5, 20, 18, true);

		// 上下指示符
		upArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (199 % 16), 8 * Std.int(199 / 16), 8, 8), mainRoot);
		upArrow.x = 160; upArrow.y = 44;
		downArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (200 % 16), 8 * Std.int(200 / 16), 8, 8), mainRoot);
		downArrow.x = 160; downArrow.y = 168;

		// 光标
		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), mainRoot);
		cursorIcon.x = 92; cursorIcon.y = 60;

		itemRoot = new h2d.Object(mainRoot);
		refreshMainItems();
	}

	function refreshMainItems() {
		if( itemRoot == null ) return;
		itemRoot.removeChildren();

		for( i in 0...7 ) {
			var idx = scrollOffset + i;
			if( idx >= ITEMS.length ) break;
			var y = 60 + i * 16;
			// 选项名称 (104, y)
			label(itemRoot, 104, y, Locale.text("config." + ITEMS[idx]));
			// C sub_4557D1: 数值为半宽，速度x192，其余x200。
			var valStr = getValueString(idx);
			if( valStr != "" ) {
				if( idx == LANGUAGE_ROW ) MenuFont.draw(itemRoot, 182, y, valStr);
				else if( Config.language == "ja" ) KFont.drawHalf(itemRoot, idx == 1 ? 192 : 200, y, valStr);
				else MenuFont.draw(itemRoot, 200, y, valStr);
			}
		}
		cursorIcon.y = 60 + (sel - scrollOffset) * 16;
	}

	function getValueString(idx:Int):String {
		return switch( idx ) {
			case 0: fpsDisplay ? Locale.text("value.on") : Locale.text("value.off");
			case 1: SPEEDS[speedIndex % SPEEDS.length];
			case 2: hitStop ? Locale.text("value.on") : Locale.text("value.off");
			case 3: sameChar ? Locale.text("value.on") : Locale.text("value.off");
			case 4: damageDisplay ? Locale.text("value.on") : Locale.text("value.off");
			case 5: Std.string(weaponCount);
			case 6: attackButtonGuard ? Locale.text("value.on") : Locale.text("value.off");
			case LANGUAGE_ROW: Locale.text("language.name");
			case 7: randomMartialType ? Locale.text("value.on") : Locale.text("value.off");
			default: "";
		};
	}

	// =========================================================================
	// STATE 6: 武器出现率设置 (ぶきのしゅつげんりつ)
	// =========================================================================
	function buildWeaponMenu() {
		// 标题窗口 (2,1 / 25x3: 200x24)
		UiKit.menuWindowTiles(weaponRoot, 2, 1, 25, 3, true);
		label(weaponRoot, 24, 18, Locale.text("weapon.points"));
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
		var remStr = StringTools.lpad(Std.string(remainPts), " ", 4) + "P(" +
			StringTools.lpad(Std.string(Std.int(remPct100 / 100)), " ", 3) + "." +
			StringTools.lpad(Std.string(remPct100 % 100), "0", 2) + "%)";
		KFont.drawHalf(weaponTitlePoints, 96, 18, remStr);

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
			KFont.drawText(weaponItemsRoot, xLeft + 40, yTop + 4, "　　　Ｐ");
			KFont.drawText(weaponItemsRoot, xLeft + 32, yTop + 16, "（　　　　　　％）");
			var ptsStr = StringTools.lpad(Std.string(pts), " ", 3);
			KFont.drawHalf(weaponItemsRoot, xLeft + 40, yTop + 4, ptsStr);

			// 4. 百分比 (X=xLeft+32, Y=yTop+16)
			var pct100 = Std.int(10000 * pts / 140);
			var pctStr = StringTools.lpad(Std.string(Std.int(pct100 / 100)), " ", 3) + "." +
				StringTools.lpad(Std.string(pct100 % 100), "0", 2);
			KFont.drawHalf(weaponItemsRoot, xLeft + 40, yTop + 16, pctStr);
		}

		// 更新光标位置
		var selCol = weaponSel % 2;
		var selRow = Std.int(weaponSel / 2) - weaponScrollRow;
		weaponCursor.x = 136 * selCol + (weaponEditing ? 64 : 24);
		weaponCursor.y = 34 * selRow + (weaponEditing ? 48 : 52);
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

		// 左侧行标 (顺序对应原版状态 7 相位 2 的 11 键: Up/Down/Left/Right/T1..T5/Select/Start)
		for( i in 0...ROW_KEYS.length ) {
			var row = Locale.text("controls." + ROW_KEYS[i]);
			if( Config.language == "ja" ) KFont.drawHalf(keyRoot, 16, KEY_ROW_YS[i], row);
			else MenuFont.draw(keyRoot, 16, KEY_ROW_YS[i], row);
		}

		// 值列实时读 Config.keyBindings (子容器, 每次刷新清空防文字堆叠)
		keyValsRoot = new h2d.Object(keyRoot);

		keyCursor = new h2d.Bitmap(KFont.pairGlyphTile(">>"), keyRoot);
		refreshKeyMenu();
	}

	/** 摇杆绑定值显示名 (-1..-4=轴方向, >=0=按钮号) */
	static function joyName(v:Int):String {
		return switch( v ) {
			case -1: "Y-"; case -2: "Y+"; case -3: "X-"; case -4: "X+";
			default: v >= 0 ? "B" + v : "?" + v;
		}
	}

	/** 已连接手柄的最高设备号 +1 (InitDevice 值域 -1..pads-1) */
	static function padCount():Int {
		#if js
		var pads = js.Browser.navigator.getGamepads();
		if( pads == null ) return 0;
		var n = 0;
		for( i in 0...pads.length ) {
			var p:Dynamic = pads[i];
			if( p != null && p.connected == true ) n = i + 1;
		}
		return n;
		#else
		return 0;
		#end
	}

	static function keyName(vk:Int):String {
		return switch( vk ) {
			case 37: Locale.text("key.left"); case 38: Locale.text("key.up"); case 39: Locale.text("key.right"); case 40: Locale.text("key.down");
			case 16: "Shift"; case 17: "Ctrl"; case 18: "Alt"; case 13: Locale.text("key.enter"); case 9: "Tab"; case 32: Locale.text("key.space");
			case 8: Locale.text("key.backspace"); case 27: "Esc";
			default: vk >= 65 && vk <= 90 ? String.fromCharCode(vk)
				: vk >= 48 && vk <= 57 ? String.fromCharCode(vk)
				: vk >= 112 && vk <= 135 ? "F" + (vk - 111)
				: vk >= 96 && vk <= 105 ? "N" + (vk - 96)
				: "K" + vk;
		}
	}

	static function anyKeyDown():Bool {
		for( vk in 1...256 )
			if( hxd.Key.isDown(vk) ) return true;
		return false;
	}

	function drawBinding(center:Int, y:Int, text:String) {
		if( Config.language == "ja" ) KFont.drawHalf(keyValsRoot, center - 4 * text.length, y, text);
		else MenuFont.draw(keyValsRoot, center, y, text, true);
	}

	function refreshKeyMenu() {
		if( keyPlayerSel < keyScroll ) keyScroll = keyPlayerSel;
		if( keyPlayerSel >= keyScroll + 4 ) keyScroll = keyPlayerSel - 3;
		// 值列实时重画 (Config.keyBindings 即时反映, 战斗中改键同样生效)
		if( keyValsRoot != null ) {
			keyValsRoot.removeChildren();
			if( keyScroll > 0 ) KFont.drawText(keyValsRoot, 64, 16, "<-");
			if( keyScroll < kd.core.Config.keyBindings.length - 4 ) KFont.drawText(keyValsRoot, 298, 16, "->");
			for( p in keyScroll...Std.int(Math.min(keyScroll + 4, kd.core.Config.keyBindings.length)) ) {
				var center = 98 + 52 * (p - keyScroll);
				var dev = kd.core.Config.initDevices[p];
				var isJoy = dev >= 0 && kd.core.Config.joyBindings[p] != null;
				KFont.drawHalf(keyValsRoot, center - 8, 16, (p + 1) + "P");
				var device = isJoy ? Locale.text("controls.pad") + (dev + 1) : Locale.text("controls.keyboard");
				drawBinding(center, KEY_ROW_YS[0], device);
				var binds = isJoy ? kd.core.Config.joyBindings[p] : kd.core.Config.keyBindings[p];
				for( s in 0...11 ) {
					var name = isJoy ? joyName(binds[s]) : keyName(binds[s]);
					drawBinding(center, KEY_ROW_YS[s + 1], name);
				}
			}
		}
		var column = keyPlayerSel - keyScroll;
		if( keyDeviceSelect ) {
			keyCursor.x = 76 + 52 * column;
			keyCursor.y = KEY_ROW_YS[0];
		} else if( keyCaptureSlot < 0 ) {
			keyCursor.x = 78 + 52 * column;
			keyCursor.y = 16;
		} else {
			keyCursor.x = 68 + 52 * column;
			keyCursor.y = KEY_ROW_YS[keyCaptureSlot + 1];
		}
	}

	// =========================================================================
	// 说明与交互循环
	// =========================================================================
	function updateDesc() {
		if( descRoot != null ) descRoot.remove();
		var message = switch( mode ) {
			case 1:
				var points = weaponRemaining() != 0 ? 10 : 0;
				StringTools.replace(Locale.text(weaponEditing ? "weapon.edit" : "weapon.pick"), "{n}",
					Config.language == "ja" ? KFont.fw(points) : Std.string(points));
			case 2: Locale.text(keyCaptureSlot >= 0 ? "controls.capture" : keyDeviceSelect ? "controls.deviceHelp" : "controls.player");
			default: Locale.text("help." + ITEMS[sel]);
		};
		descRoot = label(this, 16, 208, message);
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;

		var blink = (Std.int(game.uiFrame / 5) % 2) == 1;

		if( mode == 0 ) {
			// 主菜单
			upArrow.visible = (scrollOffset > 0) && blink;
			downArrow.visible = (scrollOffset < (ITEMS.length - 7)) && blink;

			if( kd.core.UiInput.up() ) {
				sel = (sel + ITEMS.length - 1) % ITEMS.length;
				if( sel < scrollOffset ) scrollOffset = sel;
				else if( sel >= scrollOffset + 7 ) scrollOffset = sel - 6;
				// 光标音 (sub_44E835 L42374: 上下光标移动播 Cursour)
				kd.res.SoundBank.playSe("Cursour");
				refreshMainItems();
				updateDesc();
			}
			if( kd.core.UiInput.down() ) {
				sel = (sel + 1) % ITEMS.length;
				if( sel >= scrollOffset + 7 ) scrollOffset = sel - 6;
				else if( sel < scrollOffset ) scrollOffset = sel;
				kd.res.SoundBank.playSe("Cursour");
				refreshMainItems();
				updateDesc();
			}

			var change = 0;
			if( kd.core.UiInput.left() ) change = -1;
			if( kd.core.UiInput.right() ) change = 1;
			if( change != 0 ) {
				switch( sel ) {
					case 0: fpsDisplay = !fpsDisplay;
					case 1:
						// 原版从50到100夹紧；右降低，左提高，不在端点循环。
						var position = speedIndex == 0 ? SPEEDS.length - 1 : speedIndex - 1;
						position = Std.int(Math.max(0, Math.min(SPEEDS.length - 1, position - change)));
						speedIndex = position == SPEEDS.length - 1 ? 0 : position + 1;
					case 2: hitStop = !hitStop;
					case 3: sameChar = !sameChar;
					case 4: damageDisplay = !damageDisplay;
					case 5: weaponCount = (weaponCount + 9 + change) % 9;
					case 6: attackButtonGuard = !attackButtonGuard;
					case 7: randomMartialType = !randomMartialType;
					case LANGUAGE_ROW: changeLanguage(change);
					default:
				}
				if( sel < 8 || sel == LANGUAGE_ROW ) kd.res.SoundBank.playSe("Cursour");
				refreshMainItems();
			}

			if( kd.core.UiInput.ok() ) {
				switch( sel ) {
					case 0, 1, 2, 3, 4, 5, 6, 7:
						kd.res.SoundBank.playSe("Click");
						game.gotoMenu();
						return;
					case 8:
						// 进入子菜单确认音 (sub_44E835 L42390: 项 8/9 确认播 Click)
						kd.res.SoundBank.playSe("Click");
						mode = 1;
						weaponSel = weaponScrollRow = 0;
						weaponEditing = false;
						if( weaponRemaining() < 0 ) weaponPoints = [for( i in 0...14 ) 10];
						mainRoot.visible = false;
						weaponRoot.visible = true;
						refreshWeaponMenu();
						updateDesc();
					case 9:
						kd.res.SoundBank.playSe("Click");
						mode = 2;
						keyPlayerSel = keyScroll = 0;
						keyDeviceSelect = false;
						keyCaptureSlot = -1;
						mainRoot.visible = false;
						keyRoot.visible = true;
						refreshKeyMenu();
						updateDesc();
					case 10: exportIni();
					case 11: importIni();
					case LANGUAGE_ROW: if( change == 0 ) changeLanguage(1);
				}
			}

			if( kd.core.UiInput.cancel() ) {
				game.gotoMenu();
			}
		} else if( mode == 1 ) {
			weaponUpArrow.visible = weaponScrollRow > 0 && !blink;
			weaponDownArrow.visible = weaponScrollRow < 3 && !blink;
			tickWeaponMenu();
		} else if( mode == 2 ) {
			tickKeyMenu();
		}
	}

	function weaponRemaining():Int {
		var total = 0;
		for( p in weaponPoints ) total += p;
		return 140 - total;
	}

	function tickWeaponMenu() {
		var dy = keyInput(0, 1, true) ? 1 : (keyInput(0, 0, true) ? -1 : 0);
		var dx = keyInput(0, 2, true) ? -1 : (keyInput(0, 3, true) ? 1 : 0);
		var a = keyInput(0, 4), b = keyInput(0, 5), select = keyInput(0, 9);
		if( dx == 0 && dy == 0 && !a && !b && !select ) return;
		if( dx != 0 || dy != 0 ) {
			kd.res.SoundBank.playSe("Cursour");
			if( weaponEditing ) {
				var delta = 5 * dy + dx;
				delta = Std.int(Math.max(-weaponPoints[weaponSel], Math.min(weaponRemaining(), delta)));
				if( delta != 0 ) { weaponPoints[weaponSel] += delta; kd.core.Config.save(); }
			} else {
				var col = weaponSel % 2;
				if( dx != 0 ) col = 1 - col;
				var row = Std.int(Math.max(0, Math.min(6, Std.int(weaponSel / 2) + dy)));
				weaponSel = row * 2 + col;
				if( row < weaponScrollRow ) weaponScrollRow = row;
				if( row >= weaponScrollRow + 4 ) weaponScrollRow = row - 3;
			}
		}
		if( a ) {
			weaponEditing = !weaponEditing;
			kd.res.SoundBank.playSe("Click");
		}
		if( b ) {
			if( weaponEditing ) weaponEditing = false;
			else { mode = 0; weaponRoot.visible = false; mainRoot.visible = true; refreshMainItems(); }
		}
		if( select ) {
			var fill = weaponRemaining() != 0 ? 10 : 0;
			weaponPoints = [for( i in 0...14 ) fill];
			kd.res.SoundBank.playSe("Click");
		}
		refreshWeaponMenu(); updateDesc();
	}

	function keyInput(player:Int, slot:Int, repeat:Bool = false):Bool {
		var keys = kd.core.Config.keyBindings[player];
		if( keys != null && keys.length > slot
			&& (repeat ? kd.core.InputEdge.repeated(keys[slot]) : kd.core.InputEdge.pressed(keys[slot])) )
			return true;
		// 摇杆设备玩家走 joyBindings (C: 配置界面按所选玩家的设备槽读输入)
		return repeat ? kd.core.UiInput.joyRepeat(player, slot) : kd.core.UiInput.joyPressed(player, slot);
	}

	function tickKeyMenu() {
		if( keyCaptureSlot >= 0 ) {
			if( kd.core.Config.initDevices[keyPlayerSel] >= 0 ) {
				// 摇杆捕获 (sub_44ED4D L42729-42756): 扫码 -4..15 (轴方向 + 按钮位),
				// 同键盘「入场按住先松开 → 按下→松开提交」状态机, 写 joyBindings
				var pad = kd.core.PlayerInput.gamepadAt(kd.core.Config.initDevices[keyPlayerSel]);
				var releasedCode = 16;
				for( code in -4...16 ) {
					var down = pad != null && kd.core.PlayerInput.evalJoyBound(code, pad.axes, pad.btns);
					var ci = code + 4;
					if( down ) {
						if( joyCaptureStates[ci] == 0 ) joyCaptureStates[ci] = 1;
					} else {
						var released = joyCaptureStates[ci] == 1;
						joyCaptureStates[ci] = 0;
						if( released ) { releasedCode = code; break; }
					}
				}
				keyReleaseRun = releasedCode != 16 ? (keyReleaseRun + 1) & 255 : 0;
				if( keyReleaseRun == 1 ) {
					kd.core.Config.joyBindings[keyPlayerSel][keyCaptureSlot] = releasedCode;
					kd.core.Config.save();
					kd.res.SoundBank.playSe("Click");
					if( ++keyCaptureSlot >= 11 ) keyCaptureSlot = -1;
					refreshKeyMenu(); updateDesc();
				}
			} else {
				// C L42694-42723: 入场按住键先松开；随后按住→松开才提交，按VK升序。
				var releasedVK = 0;
				for( vk in 1...256 ) {
					if( hxd.Key.isDown(vk) ) {
						if( keyCaptureStates[vk] == 0 ) keyCaptureStates[vk] = 1;
					} else {
						var released = keyCaptureStates[vk] == 1;
						keyCaptureStates[vk] = 0;
						if( released ) {
							releasedVK = vk;
							break;
						}
					}
				}
				keyReleaseRun = releasedVK > 0 ? (keyReleaseRun + 1) & 255 : 0;
				if( keyReleaseRun == 1 ) {
					kd.core.Config.keyBindings[keyPlayerSel][keyCaptureSlot] = releasedVK;
					kd.core.Config.save();
					kd.res.SoundBank.playSe("Click");
					if( ++keyCaptureSlot >= 11 ) keyCaptureSlot = -1;
					refreshKeyMenu(); updateDesc();
				}
			}
		} else if( keyDeviceSelect ) {
			// 设备行: 左右在 KB(-1) ↔ JS1..JSn (0基 Gamepad 序号) 间循环, 由所选玩家操作
			var delta = (keyInput(keyPlayerSel, 3, true) ? 1 : 0) - (keyInput(keyPlayerSel, 2, true) ? 1 : 0);
			if( delta != 0 ) {
				var maxDev = padCount() - 1;
				var dev = kd.core.Config.initDevices[keyPlayerSel] + delta;
				if( dev > maxDev ) dev = -1; else if( dev < -1 ) dev = maxDev;
				if( dev != kd.core.Config.initDevices[keyPlayerSel] ) {
					kd.core.Config.initDevices[keyPlayerSel] = dev;
					kd.core.Config.save();
				}
				kd.res.SoundBank.playSe("Cursour");
				refreshKeyMenu();
			} else if( keyInput(keyPlayerSel, 4) ) {
				keyDeviceSelect = false;
				keyCaptureSlot = 0;
				keyCaptureStates = [for( vk in 0...256 ) 2];
				joyCaptureStates = [for( i in 0...20 ) 2];
				keyReleaseRun = 2;
				kd.res.SoundBank.playSe("Click");
				refreshKeyMenu(); updateDesc();
			} else if( keyInput(keyPlayerSel, 5) ) {
				keyDeviceSelect = false;
				refreshKeyMenu(); updateDesc();
			}
		} else {
			var delta = (keyInput(0, 3, true) ? 1 : 0) - (keyInput(0, 2, true) ? 1 : 0);
			if( delta != 0 ) {
				keyPlayerSel = Std.int(Math.max(0, Math.min(kd.core.Config.keyBindings.length - 1, keyPlayerSel + delta)));
				kd.res.SoundBank.playSe("Cursour");
				refreshKeyMenu();
			}
			if( keyInput(0, 4) ) {
				keyDeviceSelect = true;
				kd.res.SoundBank.playSe("Click");
				refreshKeyMenu(); updateDesc();
			} else if( keyInput(0, 5) ) {
				mode = 0;
				keyRoot.visible = false;
				mainRoot.visible = true;
				refreshMainItems(); updateDesc();
			}
		}
	}

	/** 项 10: 当前设置导出为原版格式 KD.ini 下载 (C sub_44FE88 写盘等价物) */
	function exportIni() {
		kd.res.SoundBank.playSe("Click");
		#if js
		var blob = new js.html.Blob([kd.core.Config.toIni()], { type: "text/plain" });
		var url = js.html.URL.createObjectURL(blob);
		var a = js.Browser.document.createAnchorElement();
		a.href = url;
		a.download = "KD.ini";
		a.click();
		js.html.URL.revokeObjectURL(url);
		#end
	}

	/** 项 11: 文件选择器导入原版 KD.ini (C sub_450FF8 读盘等价物) */
	function importIni() {
		#if js
		var inp = js.Browser.document.createInputElement();
		inp.type = "file";
		inp.accept = ".ini";
		inp.onchange = function(_) {
			var f = inp.files != null && inp.files.length > 0 ? inp.files[0] : null;
			if( f == null ) return;
			var r = new js.html.FileReader();
			r.onload = function(_) {
				kd.core.Config.loadIni(cast r.result);
				kd.core.Config.save();
				kd.res.SoundBank.playSe("Click");
				refreshMainItems();
				updateDesc();
			};
			r.readAsText(f);
		};
		inp.click();
		#end
	}
}
