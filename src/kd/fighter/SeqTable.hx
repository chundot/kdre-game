package kd.fighter;

import kd.fighter.Aids;

/**
 * 状态码 (ActionID) → 动画帧序列权威表。
 * 移植自 viewer/src/parsers/actionSequences.ts (STATE_ANIMATION_SEQUENCES)。
 * 每条规则 = 若干 [{durTicks, frames[]}] 分段; frames 在段内均匀循环。
 * spec: 0 = 基础库 CharGraphic00, 1..5 = 流派专属库 CharGraphic01..05。
 */
typedef SeqSeg = { dur:Int, frames:Array<Int> }
typedef SeqDef = { aid:Int, name:String, loop:Bool, spec:Int, segs:Array<SeqSeg> }

class SeqTable {

	public static var LIST:Array<SeqDef> = [];

	static function seg(segs:Array<SeqSeg>):SeqSeg {
		// 单段便捷构造 (留给数据使用)
		return segs[0];
	}

	static function S(aid:Int, name:String, loop:Bool, spec:Int, arr:Array<Array<Dynamic>>):SeqDef {
		var segs:Array<SeqSeg> = [];
		for( e in arr ) {
			var dur:Int = e[0];
			var frames:Array<Int> = cast e[1];
			segs.push({ dur: dur, frames: frames });
		}
		return { aid: aid, name: name, loop: loop, spec: spec, segs: segs };
	}

	static function init():Void {
		if( LIST.length > 0 ) return;
		var base = 0;
		var spec01 = 1;
		var defs:Array<SeqDef> = [
			// ---------- 基础姿态与移动 (sub_4097FE) ----------
			S(Aids.IDLE, "待机", true, base, [[10000, [0]]]),
			S(Aids.IDLE_WINK, "待机眨眼", true, base, [[10000, [4]]]),
			S(Aids.IDLE_LOOK, "待机转头", true, base, [[10000, [3]]]),
			S(Aids.WALK, "行走", true, base, [[10, [1]], [10, [0]], [10, [2]], [10, [0]]]),
			S(Aids.TAKEOFF, "起跳", false, base, [[8, [6]], [8, [5]]]),
			S(Aids.DASH, "冲刺", true, base, [[8, [6]], [30, [7, 8, 9, 10, 11, 12]]]),
			S(Aids.AIR, "腾空循环", true, base, [[30, [7, 8, 9, 10, 11, 12]]]),
			S(Aids.LAND, "着地缓冲", false, base, [[30, [4]], [4, [0]]]),
			S(Aids.HIT1, "受击硬直", false, base, [[6, [6]], [4, [0]]]),
			S(Aids.HIT2, "受击硬直2", false, base, [[6, [6]], [4, [0]]]),
			S(Aids.KNOCKBACK_L, "轻击退", false, base, [[15, [13]], [4, [0]]]),
			S(Aids.HIT_BEND, "重受击弯腰", false, base, [[8, [14]], [8, [15]]]),
			S(Aids.BLOWBACK_START, "击飞起手", false, base, [[5, [13]], [20, [16]]]),
			S(Aids.SPIN_DOWN, "旋转倒地", true, base, [[8, [72, 73]]]),
			S(Aids.FALL, "倒地下坠", true, base, [[16, [174, 175]]]),
			S(Aids.BLOWBACK, "重击吹飞", true, base, [[24, [16]], [24, [19]]]),
			S(Aids.ROLL1, "滚地1", true, base, [[8, [176, 177]]]),
			S(Aids.ROLL2, "滚地2", true, base, [[12, [178, 179, 180]]]),
			S(Aids.ROLL3, "滚地3", true, base, [[8, [185, 186]]]),
			S(Aids.ROLL4, "滚地4", true, base, [[16, [174, 175]]]),
			S(Aids.ROLL5, "滚地5", true, base, [[8, [176, 177]]]),
			S(Aids.ROLL6, "滚地6", true, base, [[12, [178, 179, 180]]]),
			S(Aids.DOWN, "被击倒地", false, base, [[12, [6]], [4, [0]]]),
			S(Aids.DOWN2, "被击倒地2", false, base, [[12, [6]], [4, [0]]]),
			S(Aids.LAUNCH_L, "击飞轻", true, base, [[12, [16]], [12, [26]]]),
			S(Aids.LAUNCH, "击飞", true, base, [[12, [16]], [12, [26]]]),
			S(Aids.LAUNCH_ARC, "击飞抛物线", true, base, [[12, [16]], [12, [26]]]),
			S(Aids.LAUNCH_HEAVY, "重击抛物线", false, base, [[14, [16, 26]], [7, [17, 28]], [14, [19]]]),
			S(Aids.S38, "状态38", false, base, [[12, [16]]]),
			S(Aids.S39, "状态39", true, base, [[16, [16]], [16, [17]]]),
			S(Aids.S40, "状态40", false, base, [[8, [16]], [8, [17]]]),
			S(Aids.S41, "状态41", true, base, [[12, [16]], [12, [26]]]),
			S(Aids.ROLL_SLAM, "滚地连续翻摔", true, base, [[8, [22]], [8, [21]], [8, [20]], [8, [23]]]),
			S(Aids.HELD_FRONT, "被抱正面", true, base, [[10000, [18]]]),
			S(Aids.HELD_SIDE, "被抱侧位", true, base, [[10000, [27]]]),
			S(Aids.HELD_BEHIND, "被抱背面", true, base, [[10000, [17]]]),
			S(Aids.HELD_SIDE2, "被抱侧位2", true, base, [[10000, [28]]]),
			S(Aids.GRAB1, "抓取1", false, base, [[6, [6]], [20, [25]]]),
			S(Aids.GRAB2, "抓取2", false, base, [[6, [6]], [20, [25]]]),
			S(58, "投掷持续", false, base, [[8, [15]], [16, [16]], [16, [17]], [8, [6]]]),
			S(Aids.HIT_HEAVY, "承受重击", false, base, [[5, [16]], [5, [17]], [5, [18]], [12, [17]]]),
			S(Aids.HIT_GUARD, "防御受击", false, base, [[12, [49]], [12, [28]]]),
			S(Aids.SHOCK1, "触电", false, base, [[8, [39]], [12, [40]], [10, [41]]]),
			S(Aids.SHOCK2, "触电2", false, base, [[8, [42]], [9, [40]], [10, [41]]]),
			S(Aids.HANG, "悬挂", true, base, [[40, [56]]]),
			S(Aids.CLIMB, "攀爬", false, base, [[8, [57]], [12, [58]]]),
			S(Aids.HOIST, "扛举起身", false, base, [[3, [24]], [4, [249]], [4, [250]], [4, [251]], [4, [252]]]),
			S(Aids.THROWN_F, "被投摔面", false, base, [[9, [13]], [4, [16]], [4, [17]], [4, [18]]]),
			S(Aids.THROWN_B, "被投摔背", false, base, [[9, [13]], [4, [26]], [4, [27]], [4, [28]]]),
			S(Aids.GUARD, "防御格挡", true, base, [[10000, [61]]]),
			S(Aids.CAROUSEL, "大风车回旋", true, base, [[24, [29, 173, 173, 29, 173, 173]]]),
			S(Aids.SPIN_LAUNCH, "旋转打飞", true, base, [[10, [36]], [10, [38]]]),
			S(Aids.SPIN_LAUNCH_BOSS, "旋转打飞Boss", true, base, [[10, [36]], [10, [37]]]),

			// ---------- 攻击状态 123..143 (sub_426990; spec 分支默认 Type0/格斗家) ----------
			S(123, "攻击123", false, spec01, [[4, [9]], [4, [10]], [6, [11]], [6, [0]]]),
			S(124, "攻击124", false, spec01, [[4, [9]], [4, [10]], [6, [11]], [6, [0]]]),
			S(125, "攻击125", false, spec01, [[4, [9]], [4, [10]], [6, [11]], [6, [0]]]),
			S(126, "攻击126", false, base, [[30, [61]]]),
			S(127, "攻击127", false, spec01, [[4, [9]], [4, [10]], [6, [11]], [6, [0]]]),
			S(128, "攻击128", false, base, [[4, [2]], [4, [3]], [4, [2]]]),
			S(129, "攻击129", false, spec01, [[6, [20]]]),
			S(130, "攻击130", false, spec01, [[6, [8]]]),
			S(131, "状态131", true, base, [[10000, [54]]]),
			S(132, "状态132", true, base, [[10000, [55]]]),
			S(133, "状态133", true, base, [[10000, [54]]]),
			S(134, "状态134", false, base, [[5, [6]], [5, [7]], [5, [8]], [5, [9]]]),
			S(135, "旋转打飞Boss帧", true, base, [[10, [36]], [10, [37]]]),
			S(136, "状态136", true, base, [[16, [17]], [16, [28]]]),
			S(137, "状态137", true, base, [[16, [17]], [16, [28]]]),
			S(138, "状态138", false, base, [[10, [49]]]),
			S(139, "状态139", true, base, [[10000, [55]]]),
			S(140, "状态140", true, base, [[16, [234, 235, 236, 237]]]),
			S(141, "状态141", true, base, [[16, [234, 235, 236, 237]]]),
			S(142, "状态142", false, base, [[5, [135]], [3, [140]], [3, [141]], [3, [142]]]),
			S(143, "状态143..198", false, base, [[5, [135]], [4, [140]], [8, [144]]]),
		];
		LIST = defs;
	}

	/** 查序列表 (未初始化则惰性构建) */
	public static function get(aid:Int):SeqDef {
		init();
		for( s in LIST ) {
			if( s.aid == aid ) return s;
		}
		return null;
	}

	/** 依 aid+tick 取帧号 (未命中 → -1); loopOut 允许循环回绕 */
	public static function frame(aid:Int, tick:Int, ?loopOut:Bool = true):Int {
		var s = get(aid);
		if( s == null ) return -1;
		var total = 0;
		for( seg in s.segs ) total += seg.dur;
		if( total <= 0 ) return -1;
		var t = tick;
		if( t >= total ) {
			if( !s.loop && loopOut ) {
				// 播完停在末帧
				t = total - 1;
			} else {
				t = t % total;
			}
		}
		var acc = 0;
		for( seg in s.segs ) {
			if( t < acc + seg.dur ) {
				var lt = t - acc;
				if( seg.frames.length == 1 ) return seg.frames[0];
				var idx = Std.int(Math.min(seg.frames.length - 1, Math.floor(lt * seg.frames.length / seg.dur)));
				return seg.frames[idx];
			}
			acc += seg.dur;
		}
		return s.segs[s.segs.length - 1].frames[0];
	}

	/** 序列总长 (ticks) */
	public static function total(aid:Int):Int {
		var s = get(aid);
		if( s == null ) return 0;
		var t = 0;
		for( seg in s.segs ) t += seg.dur;
		return t;
	}
}