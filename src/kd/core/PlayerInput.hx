package kd.core;

/**
 * 玩家输入 — 对应 KD.exe sub_476009 / sub_476DC7 的输入对象。
 * 13 键位掩码 + 边沿检测 (byte_4B93B4 按下帧表) + 双击冲刺检测。
 * P1 默认: 方向键 + J拳 K踢 L防 Enter开始
 * P2 默认: WASD + F拳 G踢 H防 Shift开始
 */
class PlayerInput {

	public static inline var A = 0; // 拳
	public static inline var B = 1; // 踢
	public static inline var C = 2; // 防
	public static inline var START = 3;
	public static inline var SELECT = 4;

	public var idx:Int;
	public var left = false;
	public var right = false;
	public var up = false;
	public var down = false;
	public var aDown = false;
	public var bDown = false;
	public var cDown = false;
	public var startDown = false;

	public var pressedA = false;
	public var pressedB = false;
	public var pressedC = false;
	public var pressedStart = false;
	public var pressedSelect = false;

	var prevLeft = false;
	var prevRight = false;
	var lastDirKey = 0;   // 1=左 2=右
	var lastDirTick = 0;
	public var dashed = false;
	var dashedDir = 0;

	var tick = 0;

	public function new(idx:Int) {
		this.idx = idx;
	}

	public function sample() {
		tick++;
		var l = key(leftKey()), r = key(rightKey());
		var u = key(upKey()), d = key(downKey());
		var a = key(aKey()), b = key(bKey()), c = key(cKey());
		var st = key(startKey());

		pressedA = a && !aDown;
		pressedB = b && !bDown;
		pressedC = c && !cDown;
		pressedStart = st && !startDown;
		// Select = Shift / Ctrl
		var sel = idx == 0 ? hxd.Key.isDown(hxd.Key.SHIFT) : hxd.Key.isDown(hxd.Key.CTRL);
		pressedSelect = sel && !selDown;
		selDown = sel;

		var lPressed = l && !prevLeft;
		var rPressed = r && !prevRight;
		prevLeft = l;
		prevRight = r;

		left = l; right = r; up = u; down = d;
		aDown = a; bDown = b; cDown = c; startDown = st;

		// 双击冲刺: 同一方向键在 14 tick 内连续按下 2 次
		dashed = false;
		if( lPressed ) {
			if( lastDirKey == 1 && (tick - lastDirTick) <= 14 ) {
				dashed = true;
				dashedDir = 1;
				lastDirKey = 0;
			} else {
				lastDirKey = 1;
				lastDirTick = tick;
			}
		} else if( rPressed ) {
			if( lastDirKey == 2 && (tick - lastDirTick) <= 14 ) {
				dashed = true;
				dashedDir = 2;
				lastDirKey = 0;
			} else {
				lastDirKey = 2;
				lastDirTick = tick;
			}
		} else if( tick - lastDirTick > 14 ) {
			lastDirKey = 0;
		}
	}

	public function consumeDash() {
		dashed = false;
	}

	var selDown = false;

	inline function key(k:Int):Bool {
		return hxd.Key.isDown(k);
	}

	// ---- 键位表 (可在 CONFIG 态重绑) ----
	public function leftKey():Int return idx == 0 ? hxd.Key.LEFT : hxd.Key.A;
	public function rightKey():Int return idx == 0 ? hxd.Key.RIGHT : hxd.Key.D;
	public function upKey():Int return idx == 0 ? hxd.Key.UP : hxd.Key.W;
	public function downKey():Int return idx == 0 ? hxd.Key.DOWN : hxd.Key.S;
	public function aKey():Int return idx == 0 ? hxd.Key.J : hxd.Key.F;
	public function bKey():Int return idx == 0 ? hxd.Key.K : hxd.Key.G;
	public function cKey():Int return idx == 0 ? hxd.Key.L : hxd.Key.H;
	public function startKey():Int return idx == 0 ? hxd.Key.ENTER : hxd.Key.SHIFT;
}