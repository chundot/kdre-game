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

	public static function up() return InputEdge.pressed(hxd.Key.UP) || InputEdge.pressed(hxd.Key.W) || InputEdge.pressed(kb(0));
	public static function down() return InputEdge.pressed(hxd.Key.DOWN) || InputEdge.pressed(hxd.Key.S) || InputEdge.pressed(kb(1));
	public static function left() return InputEdge.pressed(hxd.Key.LEFT) || InputEdge.pressed(hxd.Key.A) || InputEdge.pressed(kb(2));
	public static function right() return InputEdge.pressed(hxd.Key.RIGHT) || InputEdge.pressed(hxd.Key.D) || InputEdge.pressed(kb(3));

	/** 确认: 拳/Start 键 (默认 J/ENTER) */
	public static function ok() return InputEdge.pressed(kb(4)) || InputEdge.pressed(kb(10));
	/** 取消: 踢键 (默认 K) + ESC */
	public static function cancel() return InputEdge.pressed(kb(5)) || InputEdge.pressed(hxd.Key.ESCAPE);
	/** 开始/决定: SPACE + Select 键 (默认 SHIFT) */
	public static function start() return InputEdge.pressed(hxd.Key.SPACE) || InputEdge.pressed(kb(9));
	/** 标题画面: 任一动作键推进 (原版任意按钮: 拳/踢/防御/Select/Start, 不含 ESC) */
	public static function any() return InputEdge.pressed(kb(4)) || InputEdge.pressed(kb(5)) || InputEdge.pressed(kb(6))
		|| InputEdge.pressed(kb(9)) || InputEdge.pressed(kb(10)) || InputEdge.pressed(hxd.Key.SPACE);
}
