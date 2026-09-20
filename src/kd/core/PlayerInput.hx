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
	public var pressedUp = false;
	public var pressedDown = false;
	public var pressedLeft = false;
	public var pressedRight = false;

	// 原版键计数窗 (v59/v53 = 0<+230<5, sub_402C05 L10449-10504): 新按后按住 1..4 tick 内视为「新按」,
	// 第 5 tick 起饱和失效 — A+C 抓投/拾取等组合键允许先后 1..4 tick 按下 (复刻旧版 1-tick 边沿导致 L→J 永远抓不上)
	public var recentA = false;
	public var recentB = false;
	public var recentC = false;
	public var aBufferTicks = 0;
	public var bBufferTicks = 0;
	public var cBufferTicks = 0;
	var aTicks = 0;
	var bTicks = 0;
	var cTicks = 0;

	var prevLeft = false;
	var prevRight = false;
	var prevUp = false;
	var prevDown = false;
	var lastDirKey = 0;   // 1=左 2=右
	var lastDirTick = 0;
	public var dashed = false;
	public var dashedDir = 0;
	public var dashDown = false;
	var lastDownTick = 0;
	public var dashUp = false;   // +420 上双击 (与 +419 下同式 1/2/-1 状态机, L11055 消费: 0x22→94 / 0x27→96)
	var lastUpTick = 0;

	public var tick = 0;

	public function new(idx:Int) {
		this.idx = idx;
	}

	// ---- F3 录像采样面 (C provider +269..274: 方向码 + 4 按钮) ----
	// 方向码: 1=中 2=上 3=右上 4=右 5=右下 6=下 7=左下 8=左 9=左上; 按钮 = 合并后 拳/踢/防/Select
	public var rawDir:Int = 1;
	public var rawA = false;
	public var rawB = false;
	public var rawC = false;
	public var rawSel = false;

	public function sample() {
		tick++;
		var l = key(leftKey()), r = key(rightKey());
		var u = key(upKey()), d = key(downKey());
		var a = key(aKey()), b = key(bKey()), c = key(cKey());
		var st = key(startKey());
		// 槽 7/8 = 专用合键 Trigger4 "A+B" / Trigger5 "A+C" (C 10485-10494 复制步):
		// 按下时同 tick 点亮对应按钮计时器 (+233>0 → +230=+231; +234>0 → +230=+232),
		// T4 → 拳+踢同沿 = 跳 (10955 v59&&v55), +400 不可用时落拳树; T5 → 拳+防 = 抓投/防御
		var t4 = key(Config.keyBindings[idx][7]);
		var t5 = key(Config.keyBindings[idx][8]);
		a = a || t4 || t5;
		b = b || t4;
		c = c || t5;
		var sel = hxd.Key.isDown(Config.keyBindings[idx][9]);
		applyRaw(l, r, u, d, a, b, c, st, sel);
	}

	/**
	 * 原始输入 → 派生字段 (边沿/缓冲/双击) — 设备与回放 provider 共用同一条派生链
	 * (C: provider +269..274 输出 → sub_402C05 同式生成 fighter +224..234)。
	 * 回放侧由 ReplayInput.sample() 以流值调用本函数。
	 */
	public function applyRaw(l:Bool, r:Bool, u:Bool, d:Bool, a:Bool, b:Bool, c:Bool, st:Bool, sel:Bool) {
		rawDir = u ? (r ? 3 : l ? 9 : 2) : d ? (r ? 5 : l ? 7 : 6) : r ? 4 : l ? 8 : 1;
		rawA = a; rawB = b; rawC = c; rawSel = sel;

		pressedA = a && !aDown;
		pressedB = b && !bDown;
		pressedC = c && !cDown;
		pressedStart = st && !startDown;
		if( pressedA ) aBufferTicks = 8; else if( aBufferTicks > 0 ) aBufferTicks--;
		if( pressedB ) bBufferTicks = 8; else if( bBufferTicks > 0 ) bBufferTicks--;
		if( pressedC ) cBufferTicks = 8; else if( cBufferTicks > 0 ) cBufferTicks--;
		// 键计数窗 (C +230/+231/+232 按住递增 1..5 饱和): 按下当 tick=1, 持住 1..5 视为新按; 松开后 8 ticks 缓冲期内仍生效
		aTicks = a ? (pressedA ? 1 : aTicks + 1) : 0;
		bTicks = b ? (pressedB ? 1 : bTicks + 1) : 0;
		cTicks = c ? (pressedC ? 1 : cTicks + 1) : 0;
		recentA = (a && aTicks <= 6) || aBufferTicks > 0;
		recentB = (b && bTicks <= 6) || bBufferTicks > 0;
		recentC = (c && cTicks <= 6) || cBufferTicks > 0;
		pressedSelect = sel && !selDown;
		selDown = sel;

		pressedLeft = l && !prevLeft;
		pressedRight = r && !prevRight;
		pressedUp = u && !prevUp;
		pressedDown = d && !prevDown;
		prevLeft = l;
		prevRight = r;
		prevUp = u;
		prevDown = d;

		left = l; right = r; up = u; down = d;
		aDown = a; bDown = b; cDown = c; startDown = st;

		// 双击冲刺: 同一方向键在 14 tick 内连续按下 2 次
		dashed = false;
		if( pressedLeft ) {
			if( lastDirKey == 1 && (tick - lastDirTick) <= 14 ) {
				dashed = true;
				dashedDir = 1;
				lastDirKey = 0;
			} else {
				lastDirKey = 1;
				lastDirTick = tick;
			}
		} else if( pressedRight ) {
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

		dashDown = false;
		if( pressedDown ) {
			if( (tick - lastDownTick) <= 14 ) {
				dashDown = true;
				lastDownTick = 0;
			} else {
				lastDownTick = tick;
			}
		} else if( tick - lastDownTick > 14 ) {
			lastDownTick = 0;
		}

		dashUp = false;
		if( pressedUp ) {
			if( (tick - lastUpTick) <= 14 ) {
				dashUp = true;
				lastUpTick = 0;
			} else {
				lastUpTick = tick;
			}
		} else if( tick - lastUpTick > 14 ) {
			lastUpTick = 0;
		}
	}

	public function consumeDash() {
		dashed = false;
		dashDown = false;
		dashUp = false;
	}

	public function consumeA() {
		pressedA = false;
		recentA = false;
		aBufferTicks = 0;
	}

	public function consumeB() {
		pressedB = false;
		recentB = false;
		bBufferTicks = 0;
	}

	public function consumeC() {
		pressedC = false;
		recentC = false;
		cBufferTicks = 0;
	}

	public function reset() {
		left = false;
		right = false;
		up = false;
		down = false;
		aDown = false;
		bDown = false;
		cDown = false;
		startDown = false;
		pressedA = false;
		pressedB = false;
		pressedC = false;
		pressedStart = false;
		pressedSelect = false;
		pressedLeft = false;
		pressedRight = false;
		pressedUp = false;
		pressedDown = false;
		recentA = false;
		recentB = false;
		recentC = false;
		aBufferTicks = 0;
		bBufferTicks = 0;
		cBufferTicks = 0;
		aTicks = 0;
		bTicks = 0;
		cTicks = 0;
		dashed = false;
		dashDown = false;
		dashUp = false;
		// 双击追踪器必须一并清: READY/结算锁期间 reset 每 tick 跑,
		// 不清则按住的键每 tick 产生伪边沿 → 解锁当 tick 误判第二击 = 冲刺
		lastDirKey = 0;
		lastDirTick = 0;
		lastDownTick = 0;
		lastUpTick = 0;
		prevLeft = false;
		prevRight = false;
		prevUp = false;
		prevDown = false;
	}

	var selDown = false;

	inline function key(k:Int):Bool {
		return hxd.Key.isDown(k);
	}

	// ---- 键位表 (Config.keyBindings, コンフィグ→キーコンフィグ 改键即时生效; 原版 byte_4B9410) ----
	// 槽序: 0=上 1=下 2=左 3=右 4=拳 5=踢 6=防 7=T4 8=T5 9=Select 10=Start
	public function upKey():Int return Config.keyBindings[idx][0];
	public function downKey():Int return Config.keyBindings[idx][1];
	public function leftKey():Int return Config.keyBindings[idx][2];
	public function rightKey():Int return Config.keyBindings[idx][3];
	public function aKey():Int return Config.keyBindings[idx][4];
	public function bKey():Int return Config.keyBindings[idx][5];
	public function cKey():Int return Config.keyBindings[idx][6];
	public function startKey():Int return Config.keyBindings[idx][10];
}

/**
 * 回放输入 provider — C sub_4844AE + sub_402C05 链:
 * provider +269..274 流输出 → 与设备输入同一条派生链 (边沿/缓冲/双击)。
 * 流耗尽输出中立 (dir=1/按钮全 0), 战斗模拟自然延续。
 * Start 不入流 (C 键 3/4 恒 0) — 暂停/步进是回放器的本地控制, 不属模拟输入。
 */
class ReplayInput extends PlayerInput {

	public var prov:kd.parsers.ReplayFile.ReplayProvider;

	public function new(idx:Int, prov:kd.parsers.ReplayFile.ReplayProvider) {
		super(idx);
		this.prov = prov;
	}

	override public function sample() {
		tick++;
		prov.tick();
		var dir = prov.outDir;
		// 方向码 → l/r/u/d (1=中 2=上 3=右上 4=右 5=右下 6=下 7=左下 8=左 9=左上)
		var l = dir == 7 || dir == 8 || dir == 9;
		var r = dir == 3 || dir == 4 || dir == 5;
		var u = dir == 2 || dir == 3 || dir == 9;
		var d = dir == 5 || dir == 6 || dir == 7;
		applyRaw(l, r, u, d, prov.outA, prov.outB, prov.outC, false, prov.outSel);
	}
}