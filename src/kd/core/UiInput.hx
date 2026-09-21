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

	public static function up() return InputEdge.repeated(hxd.Key.UP) || InputEdge.repeated(hxd.Key.W) || InputEdge.repeated(kb(0));
	public static function down() return InputEdge.repeated(hxd.Key.DOWN) || InputEdge.repeated(hxd.Key.S) || InputEdge.repeated(kb(1));
	public static function left() return InputEdge.repeated(hxd.Key.LEFT) || InputEdge.repeated(hxd.Key.A) || InputEdge.repeated(kb(2));
	public static function right() return InputEdge.repeated(hxd.Key.RIGHT) || InputEdge.repeated(hxd.Key.D) || InputEdge.repeated(kb(3));

	/** 严格读取指定玩家的方向绑定，index依次为上/下/左/右，无额外键盘别名。 */
	public static function playerDirection(player:Int, index:Int):Bool {
		var keys = Config.keyBindings[player];
		return keys != null && index >= 0 && index < 4 && index < keys.length && InputEdge.repeated(keys[index]);
	}

	/** 确认: 拳/Start 键 (默认 J/ENTER) */
	public static function ok() return InputEdge.pressed(kb(4)) || InputEdge.pressed(kb(10));
	/** 原始按钮分离：需要区分 A / Select / Start 的原版界面使用。 */
	public static function confirm() return InputEdge.pressed(kb(4));
	/** 仅1P原始B按钮，无固定ESC别名。 */
	public static function cancelButton() return InputEdge.pressed(kb(5));
	/** 结算快进：任一参加游戏的人类玩家按 A。 */
	public static function anyPlayerConfirm(playerCount:Int):Bool {
		for( p in 0...Std.int(Math.min(playerCount, Config.keyBindings.length)) ) {
			var row = Config.keyBindings[p];
			if( row != null && row.length > 4 && InputEdge.pressed(row[4]) ) return true;
		}
		return false;
	}
	public static function select() return InputEdge.pressed(kb(9));
	public static function startButton() return InputEdge.pressed(kb(10)) || InputEdge.pressed(hxd.Key.SPACE);
	/** 取消: 踢键 (默认 K) + ESC */
	public static function cancel() return InputEdge.pressed(kb(5)) || InputEdge.pressed(hxd.Key.ESCAPE);
	/** 开始/决定: SPACE + Select 键 (默认 SHIFT) */
	public static function start() return InputEdge.pressed(hxd.Key.SPACE) || InputEdge.pressed(kb(9));
	/** 标题画面仅1P拳/踢/防御推进（C L44163）；Select/Start没有独立确认作用。 */
	public static function any() return InputEdge.pressed(kb(4)) || InputEdge.pressed(kb(5)) || InputEdge.pressed(kb(6));
}
