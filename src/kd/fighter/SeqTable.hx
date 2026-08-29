package kd.fighter;

import kd.fighter.Aids;

/**
 * 状态码 (ActionID) → 动画帧序列权威表。
 * 依据 docs/animations.md (sub_4097FE:12997 / sub_426990:25369) 逐条对齐;
 * TY 分支 (57/58/123..130/134 等) 按流派 ty 各建一条 SeqDef (ty=0..4), 无 ty=-1 为通用。
 * 每条规则 = 若干 [{durTicks, frames[]}] 分段; frames 在段内按 tick 均匀展开。
 * spec: 0 = 基础库 CharGraphic00, 1..5 = 流派专属库 CharGraphic01..05 (SO=1, 渲染时切库)。
 */
typedef SeqSeg = { dur:Int, frames:Array<Int> }
typedef SeqDef = { aid:Int, name:String, loop:Bool, spec:Int, segs:Array<SeqSeg>, ty:Int }

class SeqTable {

	public static var LIST:Array<SeqDef> = [];

	static function S(aid:Int, name:String, loop:Bool, spec:Int, arr:Array<Array<Dynamic>>, ty:Int = -1):SeqDef {
		var segs:Array<SeqSeg> = [];
		for( e in arr ) {
			var dur:Int = e[0];
			var frames:Array<Int> = cast e[1];
			segs.push({ dur: dur, frames: frames });
		}
		return { aid: aid, name: name, loop: loop, spec: spec, segs: segs, ty: ty };
	}

	static function init():Void {
		if( LIST.length > 0 ) return;
		var base = 0;
		var spec01 = 1;
		var defs:Array<SeqDef> = [
			// ---------- 基础姿态与移动 (sub_4097FE, animations.md §3) ----------
			S(Aids.IDLE, "待机", true, base, [[10000, [0]]]),
			S(Aids.IDLE_WINK, "待机眨眼", true, base, [[10000, [4]]]),
			S(Aids.IDLE_LOOK, "待机转头", true, base, [[10000, [3]]]),
			S(Aids.WALK, "行走", true, base, [[10, [1]], [10, [0]], [10, [2]], [10, [0]]]),
			S(Aids.TAKEOFF, "起跳", false, base, [[8, [6]], [8, [5]]]),
			S(Aids.DASH, "助跑跳空中", false, base, [[8, [6]], [8, [5]]]),
			S(Aids.RUN, "奔跑", true, base, [[30, [7, 8, 9, 10, 11, 12]]]),
			S(Aids.AIR, "腾空循环", true, base, [[30, [7, 8, 9, 10, 11, 12]]]),
			S(Aids.LAND, "奔跑急停", true, base, [[10000, [4]]]),
			S(Aids.HIT1, "轻受击A", true, base, [[10000, [6]]]),
			S(Aids.HIT2, "轻受击B", true, base, [[10000, [6]]]),
			S(Aids.KNOCKBACK_L, "腹击预备", true, base, [[10000, [13]]]),
			S(Aids.HIT_BEND, "腹击弯腰", false, base, [[10, [14]], [10000, [15]]]),
			S(Aids.BLOWBACK_START, "重击承受", false, base, [[5, [13]], [10000, [16]]]),
			S(Aids.SPIN_DOWN, "撞墙反弹", true, base, [[8, [72, 73]]]),
			S(Aids.FALL, "吹飞滞空", true, base, [[16, [174, 175]]]),
			S(Aids.ROLL4, "机关击飞", true, base, [[16, [174, 175]]]),
			S(Aids.BLOWBACK, "旋转吹飞", true, base, [[24, [16]], [24, [19]]]),
			S(Aids.ROLL1, "吹飞变体A", true, base, [[8, [176, 177]]]),
			S(Aids.ROLL5, "吹飞变体B", true, base, [[8, [176, 177]]]),
			S(Aids.ROLL2, "落地翻滚A", true, base, [[12, [178, 179, 180]]]),
			S(Aids.ROLL6, "落地翻滚B", true, base, [[12, [178, 179, 180]]]),
			S(Aids.ROLL3, "翻滚变体", true, base, [[8, [185, 186]]]),
			S(Aids.DOWN, "被击倒地", false, base, [[12, [6]], [4, [0]]]),
			S(Aids.DOWN2, "被击倒地2", false, base, [[12, [6]], [4, [0]]]),
			S(Aids.LAUNCH_L, "受击硬直A", true, base, [[12, [16]], [12, [26]]]),
			S(Aids.LAUNCH, "受击硬直B", true, base, [[12, [16]], [12, [26]]]),
			S(Aids.LAUNCH_ARC, "受击硬直C", true, base, [[12, [16]], [12, [26]]]),
			S(Aids.LAUNCH_HEAVY, "重受击三段", false, base, [[14, [16]], [7, [17]], [10000, [19]]]),
			S(Aids.S38, "触电旋转", true, base, [[10000, [16]]]),
			S(Aids.S39, "延迟落点受击", true, base, [[10000, [16]]]),
			S(Aids.S40, "腹击吹飞", false, base, [[8, [16]], [10000, [17]]]),
			S(Aids.S41, "状态41(占位)", true, base, [[12, [16]], [12, [26]]]),
			S(Aids.ROLL_SLAM, "倒地翻滚", true, base, [[32, [23, 22, 21, 20]]]),
			S(Aids.HELD_FRONT, "俯卧被压", true, base, [[10000, [18]]]),
			S(Aids.HELD_SIDE, "仰卧被压", true, base, [[10000, [27]]]),
			S(Aids.HELD_BEHIND, "俯卧起身中", true, base, [[10000, [17]]]),
			S(Aids.HELD_SIDE2, "仰卧起身中", true, base, [[10000, [28]]]),
			S(Aids.GRAB1, "抓取", false, base, [[5, [6]], [9995, [212, 213]]]),
			S(Aids.GRAB2, "抓取2", false, base, [[5, [6]], [9995, [212, 213]]]),
			S(Aids.THROW_HOLDON, "投技 TY0格斗", false, spec01, [[6, [31]], [6, [30]], [12, [11]], [6, [12]], [24, [13]], [10000, [6]]], 0),
			S(Aids.THROW_HOLDON, "投技 TY1拳击", false, spec01, [[8, [15]], [16, [16]], [16, [17]], [10000, [6]]], 1),
			S(Aids.THROW_HOLDON, "投技 TY2功夫", false, base, [[4, [52]], [16, [53]], [10000, [33]]], 2),
			S(Aids.THROW_HOLDON, "投技 TY3柔道", false, spec01, [[4, [31]], [4, [30]], [4, [21]], [4, [20]], [4, [18]], [8, [19]], [8, [18]], [10000, [20]]], 3),
			S(Aids.HIT_HEAVY, "承受重击", false, base, [[5, [16]], [5, [17]], [5, [18]], [12, [17]]]),
			S(Aids.HIT_GUARD, "被抓反弹", false, base, [[12, [49]], [12, [28]]]),
			S(Aids.SHOCK1, "触电A", false, base, [[8, [39]], [13, [40]], [10000, [41]]]),
			S(Aids.SHOCK2, "触电B", false, base, [[8, [42]], [10, [40]], [10000, [41]]]),
			S(Aids.HANG, "攀平台上", true, base, [[10000, [56]]]),
			S(Aids.CLIMB, "攀平台中", false, base, [[8, [57]], [9992, [58]]]),
			S(Aids.HOIST, "平台投技", false, base, [[3, [24]], [4, [249]], [4, [250]], [4, [251]], [4, [252]]]),
			S(Aids.THROWN_F, "平台被投正", false, base, [[9, [13]], [4, [16]], [4, [17]], [4, [18]]]),
			S(Aids.THROWN_B, "平台被投背", false, base, [[9, [13]], [4, [26]], [4, [27]], [4, [28]]]),
			S(Aids.GUARD, "防御格挡", true, base, [[10000, [61]]]),
			S(Aids.CAROUSEL, "大风车回旋", true, base, [[15, [29]], [15, [173]], [15, [173]], [15, [29]]]),
			S(Aids.SPIN_LAUNCH, "旋转打飞", true, base, [[10, [36]], [10, [38]]]),
			S(Aids.SPIN_LAUNCH_BOSS, "旋转打飞Boss", true, base, [[10, [36]], [10, [37]]]),
			S(Aids.AIR_DASH_KICK, "冲刺跳踢", true, base, [[10000, [54]]]),
			S(132, "状态132", true, base, [[10000, [55]]]),
			S(133, "状态133", true, base, [[10000, [54]]]),
			S(136, "状态136", true, base, [[16, [17]], [16, [28]]]),
			S(137, "状态137", true, base, [[16, [17]], [16, [28]]]),
			S(138, "状态138", false, base, [[10, [49]]]),
			S(139, "状态139", true, base, [[10000, [55]]]),
			S(140, "状态140", true, base, [[16, [234, 235, 236, 237]]]),
			S(141, "状态141", true, base, [[16, [234, 235, 236, 237]]]),
			S(142, "状态142", false, base, [[5, [135]], [3, [140]], [3, [141]], [3, [142]]]),
			S(143, "状态143..198", false, base, [[5, [135]], [4, [140]], [8, [144]]]),

			// ---------- 攻击状态 123..134 (sub_426990 片1, animations.md §5.1; TY 分支) ----------
			S(123, "攻击123 TY0格斗", false, spec01, [[5, [0]], [5, [1]], [10000, [0]]], 0),
			S(123, "攻击123 TY1拳击", false, spec01, [[5, [2]], [5, [3]], [10000, [2]]], 1),
			S(123, "攻击123 TY2功夫", false, spec01, [[4, [3]], [8, [4]], [4, [3]], [10000, [0]]], 2),
			S(123, "攻击123 TY3柔道", false, spec01, [[4, [3]], [8, [4]], [4, [3]], [4, [5]], [10000, [0]]], 3),
			S(123, "攻击123 TY4虎面", false, spec01, [[4, [4]], [4, [5]], [4, [4]], [10000, [3]]], 4),
			S(124, "攻击124 TY0格斗", false, spec01, [[4, [4]], [4, [2]], [4, [3]], [10000, [2]]], 0),
			S(124, "攻击124 TY1拳击", false, spec01, [[4, [4]], [4, [0]], [4, [1]], [10000, [0]]], 1),
			S(124, "攻击124 TY2功夫", false, spec01, [[4, [0]], [4, [1]], [4, [2]], [4, [1]], [10000, [0]]], 2),
			S(124, "攻击124 TY3柔道", false, spec01, [[4, [0]], [4, [1]], [4, [2]], [4, [1]], [10000, [0]]], 3),
			S(124, "攻击124 TY4虎面", false, spec01, [[4, [0]], [4, [1]], [4, [2]], [10000, [3]]], 4),
			S(125, "攻击125 TY0格斗", false, spec01, [[10000, [9]]], 0),
			S(125, "攻击125 TY1拳击", false, spec01, [[10000, [3]]], 1),
			S(125, "攻击125 TY2功夫", false, spec01, [[4, [14]], [10000, [15]]], 2),
			S(125, "攻击125 TY3柔道", false, spec01, [[5, [32]], [10000, [33]]], 3),
			S(125, "攻击125 TY4虎面", false, spec01, [[10000, [13]]], 4),
			S(126, "攻击126 TY0格斗", false, spec01, [[10000, [10]]], 0),
			S(126, "攻击126 TY1拳击", false, spec01, [[10, [8]], [10000, [9]]], 1),
			S(126, "攻击126 TY2功夫", false, spec01, [[4, [12]], [10000, [13]]], 2),
			S(126, "攻击126 TY3柔道", false, spec01, [[20, [10, 11, 12, 13]], [10000, [6]]], 3),
			S(126, "攻击126 TY4虎面", false, spec01, [[10000, [13]]], 4),
			S(127, "攻击127 TY0格斗", false, spec01, [[5, [0]], [5, [1]], [10000, [0]]], 0),
			S(127, "攻击127 TY1拳击", false, spec01, [[5, [2]], [5, [3]], [10000, [2]]], 1),
			S(127, "攻击127 TY2功夫", false, spec01, [[4, [3]], [8, [4]], [4, [3]], [10000, [0]]], 2),
			S(127, "攻击127 TY3柔道", false, spec01, [[4, [3]], [8, [4]], [4, [3]], [4, [5]], [10000, [0]]], 3),
			S(127, "攻击127 TY4虎面", false, spec01, [[4, [4]], [4, [5]], [4, [4]], [10000, [3]]], 4),
			S(128, "攻击128 TY0格斗", false, spec01, [[4, [4]], [4, [2]], [4, [3]], [10000, [2]]], 0),
			S(128, "攻击128 TY1拳击", false, spec01, [[4, [4]], [4, [0]], [4, [1]], [10000, [0]]], 1),
			S(128, "攻击128 TY2功夫", false, spec01, [[4, [0]], [4, [1]], [4, [2]], [4, [1]], [10000, [0]]], 2),
			S(128, "攻击128 TY3柔道", false, spec01, [[4, [0]], [4, [1]], [4, [2]], [4, [1]], [10000, [0]]], 3),
			S(128, "攻击128 TY4虎面", false, spec01, [[4, [0]], [4, [1]], [4, [2]], [10000, [3]]], 4),
			S(129, "攻击129 TY0格斗", false, spec01, [[10000, [7]]], 0),
			S(129, "攻击129 TY1拳击", false, spec01, [[10000, [3]]], 1),
			S(129, "攻击129 TY2功夫", false, spec01, [[10000, [16]]], 2),
			S(129, "攻击129 TY3柔道", false, spec01, [[10000, [31]]], 3),
			S(129, "攻击129 TY4虎面", false, spec01, [[10000, [12]]], 4),
			S(130, "攻击130 TY0格斗", false, spec01, [[10000, [8]]], 0),
			S(130, "攻击130 TY1拳击", false, spec01, [[10000, [28]]], 1),
			S(130, "攻击130 TY2功夫", false, spec01, [[4, [1]], [10000, [2]]], 2),
			S(130, "攻击130 TY3柔道", false, spec01, [[10000, [2]]], 3),
			S(130, "攻击130 TY4虎面", false, spec01, [[10000, [1]]], 4),
			S(134, "状态134 TY0格斗", false, spec01, [[4, [4]], [4, [5]], [12, [6]], [10000, [4]]], 0),
			S(134, "状态134 TY1拳击", false, spec01, [[4, [4]], [4, [5]], [2, [6]], [11, [7]], [10000, [29]]], 1),
			S(134, "状态134 TY2功夫", false, spec01, [[4, [5]], [4, [6]], [4, [7]], [4, [8]], [4, [9]], [4, [10]], [4, [11]], [10000, [3]]], 2),
			S(134, "状态134 TY3柔道", false, spec01, [[4, [6]], [4, [7]], [4, [8]], [4, [9]], [4, [3]], [4, [6]], [10000, [0]]], 3),
			S(134, "状态134 TY4虎面", false, spec01, [[4, [6]], [4, [7]], [4, [8]], [4, [9]], [10, [10]], [4, [11]], [4, [7]], [10000, [6]]], 4),
		];
		LIST = defs;
	}

	/** 查序列定义: 优先 ty 精确匹配, 否则通用 (ty=-1), 否则该 aid 第一条 */
	public static function defOf(aid:Int, ty:Int = 0):Null<SeqDef> {
		init();
		var first:Null<SeqDef> = null;
		var generic:Null<SeqDef> = null;
		for( s in LIST ) {
			if( s.aid != aid ) continue;
			if( first == null ) first = s;
			if( s.ty == ty ) return s;
			if( s.ty < 0 ) generic = s;
		}
		return generic != null ? generic : first;
	}

	/** 查序列表 (未初始化则惰性构建) — 兼容旧调用, 返回该 aid 首条 */
	public static function get(aid:Int):Null<SeqDef> {
		init();
		for( s in LIST ) {
			if( s.aid == aid ) return s;
		}
		return null;
	}

	/** 依 aid+type+tick 取帧号 (未命中 → -1, 调用方应保留前一帧) */
	public static function frame(aid:Int, tick:Int, ty:Int = 0, ?loopOut:Bool = true):Int {
		var s = defOf(aid, ty);
		if( s == null ) return -1;
		return frameOf(s, tick, loopOut);
	}

	/** 依指定 SeqDef + tick 取帧号; loopOut 允许播完停末帧 */
	public static function frameOf(s:SeqDef, tick:Int, ?loopOut:Bool = true):Int {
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

	/** 有限动画段总长；默认忽略仅用于保持末帧的超长尾段。 */
	public static function total(aid:Int, ty:Int = 0, includeHold:Bool = false):Int {
		return totalOf(defOf(aid, ty), includeHold);
	}

	public static function totalOf(s:Null<SeqDef>, includeHold:Bool = false):Int {
		if( s == null ) return 0;
		var t = 0;
		for( i in 0...s.segs.length ) {
			var seg = s.segs[i];
			var hold = i == s.segs.length - 1 && seg.dur >= 9000;
			if( includeHold || !hold ) t += seg.dur;
		}
		return t;
	}

	/**
	 * 动作逻辑退出 tick。不能由动画总长推导：动画允许用超长尾段保持末帧，
	 * 而原版状态机会按 TY/BO 的独立阈值提交下一状态。
	 */
	public static function transitionTick(aid:Int, ty:Int = 0, bossType:Int = 0):Int {
		if( bossType == 2 && aid >= 123 && aid <= 128 ) return 18;
		if( bossType == 1 ) {
			if( aid == 124 || aid == 128 ) return 20;
			if( aid == 126 ) return 46;
		}
		return switch( aid ) {
			case 123, 127: [16, 16, 20, 24, 16][clampTy(ty)];
			case 124, 128: [17, 17, 20, 20, 16][clampTy(ty)];
			case 125, 126: 31;
			case 129, 130: -1; // 空中动作由落地状态分派结束
			default: total(aid, ty);
		}
	}

	public static function transitionNext(aid:Int, airborne:Bool, bossType:Int = 0):Int {
		if( bossType == 1 && (aid == 124 || aid == 128 || aid == 126) ) return Aids.IDLE;
		return switch( aid ) {
			case 125, 126: Aids.IDLE_WINK;
			default: airborne ? Aids.GRAB1 : Aids.IDLE_WINK;
		}
	}

	static inline function clampTy(ty:Int):Int {
		return ty < 0 ? 0 : (ty > 4 ? 4 : ty);
	}
}
