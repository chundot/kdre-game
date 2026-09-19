package kd.core;

/**
 * 确定性 RNG — 对应 KD.exe 的 srand/rand (MSVC LCG)。
 * 战斗域一切随机数必须走这里 (F3 录像在战斗开始时写入种子, F4 回放以同种子重放,
 * CPU/物理/道具的 rand 调用序列在录放两侧逐 tick 一致 → 确定性复现)。
 * 算法: seed = seed*214013+2531011, 输出 (seed>>16)&0x7FFF — 与 MSVCRT rand() 同序列,
 * Rnd.n(k) ≡ rand()%k 保持原版取模偏差特性。
 */
class Rnd {

	public static var seed:Int = 1;

	static var state:Int = 1;

	public static function init(s:Int) {
		seed = s;
		state = s;
	}

	/** 非战斗域缺省种子 (标题/菜单期随机仍走此处时) — 战斗开始时必重新 init。 */
	public static function initRandom() {
		init(Std.int(haxe.Timer.stamp() * 1000) & 0x7FFFFFFF);
	}

	/** C rand() 等价: 0..0x7FFF */
	public static inline function next():Int {
		state = (state * 214013 + 2531011) & 0x7FFFFFFF;
		return (state >>> 16) & 0x7FFF;
	}

	/** C rand() % k 等价 (含原版的模偏差); k<=0 返回 0 */
	public static inline function n(k:Int):Int {
		return k <= 0 ? 0 : next() % k;
	}

	/** Math.random()<p 等价物 (用于浮点概率判定) */
	public static inline function chance(p:Float):Bool {
		return next() / 32768.0 < p;
	}
}
