package kd.core;

/**
 * UiInput — 菜单统一输入: 方向/确认/取消/开始, 读 Config.keyBindings[0] (1P) 改键即时生效。
 * 原版菜单与战斗共用同一手柄键位, 这里以键位表为准 (默认 = 方向键 + J/K/L + ENTER);
 * 方向额外保留 WASD 惯用导航, ESCAPE 为固定退出键不入表。
 */
class UiInput {

	static function kb(i:Int):Int {
		var row = Config.keyBindings[0];
		return row != null && i < row.length ? row[i] : -1;
	}

	// ---- 手柄 UI 输入 (initDevices[p]>=0 → Gamepad; 沿/连发语义同 InputEdge) ----
	// C: 菜单与战斗共用同一设备槽 — 原版严格按槽分派(键盘槽不吃手柄); 复刻为并集:
	// 键盘绑定对所有人都保持有效, 手柄只在玩家槽选了摇杆设备时叠加生效。
	static var joyDown:Map<Int, Bool> = new Map();
	static var joyHeld:Map<Int, Int> = new Map();

	static function joyNow(p:Int, i:Int):Bool {
		var dev = Config.initDevices[p];
		if( dev < 0 ) return false;
		var pad = PlayerInput.gamepadAt(dev);
		var jb = Config.joyBindings[p];
		return pad != null && jb != null && i < jb.length
			&& PlayerInput.evalJoyBound(jb[i], pad.axes, pad.btns);
	}

	public static function joyPressed(p:Int, i:Int):Bool {
		return joyNow(p, i) && joyDown.get(p * 16 + i) != true;
	}

	public static function joyRepeat(p:Int, i:Int):Bool {
		var k = p * 16 + i;
		if( joyPressed(p, i) ) return true;
		if( !joyNow(p, i) ) return false;
		var held = joyHeld.get(k);
		var tick = (held == null ? 0 : held) + 1;
		return tick == 1 || (tick >= 10 && (tick - 10) % 4 == 0);
	}

	/** 每个逻辑 tick 结束调用 (Main.hx, InputEdge.endTick 之后): 刷新手柄沿/连发基线。
	 *  全量扫 8×11 槽 — 沿判定依赖 joyDown 的「上 tick 电平」, 未登记键会每 tick 误触。 */
	public static function endTick() {
		for( p in 0...8 ) {
			var dev = Config.initDevices[p];
			if( dev < 0 ) continue;
			var pad = PlayerInput.gamepadAt(dev);
			var jb = Config.joyBindings[p];
			for( i in 0...11 ) {
				var k = p * 16 + i;
				var now = pad != null && jb != null && i < jb.length
					&& PlayerInput.evalJoyBound(jb[i], pad.axes, pad.btns);
				joyDown.set(k, now);
				var held = joyHeld.get(k);
				joyHeld.set(k, now ? (held == null ? 1 : held + 1) : 0);
			}
		}
	}

	static function devRepeat(i:Int):Bool return InputEdge.repeated(kb(i)) || joyRepeat(0, i);
	static function devPress(i:Int):Bool return InputEdge.pressed(kb(i)) || joyPressed(0, i);

	public static function up() return InputEdge.repeated(hxd.Key.UP) || InputEdge.repeated(hxd.Key.W) || devRepeat(0);
	public static function down() return InputEdge.repeated(hxd.Key.DOWN) || InputEdge.repeated(hxd.Key.S) || devRepeat(1);
	public static function left() return InputEdge.repeated(hxd.Key.LEFT) || InputEdge.repeated(hxd.Key.A) || devRepeat(2);
	public static function right() return InputEdge.repeated(hxd.Key.RIGHT) || InputEdge.repeated(hxd.Key.D) || devRepeat(3);

	/** 严格读取指定玩家的方向绑定，index依次为上/下/左/右，无额外键盘别名。 */
	public static function playerDirection(player:Int, index:Int):Bool {
		var keys = Config.keyBindings[player];
		return keys != null && index >= 0 && index < 4 && index < keys.length
			&& (InputEdge.repeated(keys[index]) || joyRepeat(player, index));
	}

	/** 确认: 拳/Start 键 (默认 J/ENTER) */
	public static function ok() return devPress(4) || devPress(10);
	/** 原始按钮分离：需要区分 A / Select / Start 的原版界面使用。 */
	public static function confirm() return devPress(4);
	/** 仅1P原始B按钮，无固定ESC别名。 */
	public static function cancelButton() return devPress(5);
	/** 结算快进：任一参加游戏的人类玩家按 A。 */
	public static function anyPlayerConfirm(playerCount:Int):Bool {
		for( p in 0...Std.int(Math.min(playerCount, Config.keyBindings.length)) ) {
			var row = Config.keyBindings[p];
			if( row != null && row.length > 4
				&& (InputEdge.pressed(row[4]) || joyPressed(p, 4)) ) return true;
		}
		return false;
	}
	public static function select() return devPress(9);
	public static function startButton() return devPress(10) || InputEdge.pressed(hxd.Key.SPACE);
	/** 取消: 踢键 (默认 K) + ESC */
	public static function cancel() return devPress(5) || InputEdge.pressed(hxd.Key.ESCAPE);
	/** 开始/决定: SPACE + Select 键 (默认 SHIFT) */
	public static function start() return InputEdge.pressed(hxd.Key.SPACE) || devPress(9);
	/** 标题画面仅1P拳/踢/防御推进（C L44163）；Select/Start没有独立确认作用。 */
	public static function any() return devPress(4) || devPress(5) || devPress(6);
}
