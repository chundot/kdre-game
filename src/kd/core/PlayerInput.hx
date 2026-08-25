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

	// 双击检测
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

		left = l; right = r; up = u; down = d;
		aDown = a; bDown = b; cDown = c; startDown = st;

		// 双击冲刺: 同向两次按下且间隔 <= 14 ticks
		var dir = l && !r ? 1 : (r && !l ? 2 : 0);
		if( dir != 0 && dir != lastDirKey && tick - lastDirTick <= 14 ) {
			dashed = true;
			dashedDir = dir;
			lastDirKey = 0;
		} else {
			dashed = false;
		}
		if( dir != 0 ) {
			if( dir != lastDirKey || tick - lastDirTick > 14 ) {
				lastDirTick = tick;
				lastDirKey = dir;
			}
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