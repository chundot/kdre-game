package kd.fighter;

/**
 * ActionID 常量 — 对应 KD.exe 反编译状态码 (sub_4097FE 0..83 / sub_426990 84..198)
 */
class Aids {
	public static inline var IDLE = 3;
	public static inline var IDLE_WINK = 4;
	public static inline var IDLE_LOOK = 5;
	public static inline var WALK = 6;
	public static inline var TAKEOFF = 7; // 普通(垂直)跳 空中段
	public static inline var DASH = 8;    // 助跑(带惯性)跳 空中段
	public static inline var AIR = 10;
	public static inline var RUN = 10;    // 地面奔跑 / 空中腾空循环 (同 ID 双义)
	public static inline var LAND = 11;
	public static inline var HIT1 = 12;
	public static inline var HIT2 = 13;
	public static inline var KNOCKBACK_L = 14;
	public static inline var HIT_BEND = 15;
	public static inline var BLOWBACK_START = 16;
	public static inline var SPIN_DOWN = 17;
	public static inline var FALL = 18;
	public static inline var BLOWBACK = 19;
	public static inline var ROLL1 = 20;
	public static inline var ROLL2 = 21;
	public static inline var ROLL3 = 22;
	public static inline var ROLL4 = 23;
	public static inline var ROLL5 = 24;
	public static inline var ROLL6 = 25;
	public static inline var DOWN = 27;
	public static inline var DOWN2 = 28;
	public static inline var LAUNCH_L = 34;
	public static inline var LAUNCH = 35;
	public static inline var LAUNCH_ARC = 36;
	public static inline var LAUNCH_HEAVY = 37;
	public static inline var S38 = 38;
	public static inline var S39 = 39;
	public static inline var S40 = 40;
	public static inline var S41 = 41;
	public static inline var ROLL_SLAM = 42;
	public static inline var HELD_FRONT = 44;
	public static inline var HELD_SIDE = 45;
	public static inline var HELD_BEHIND = 46;
	public static inline var HELD_SIDE2 = 47;
	public static inline var GRAB1 = 50;
	public static inline var GRAB2 = 51;
	public static inline var THROW_HOLDON = 58;
	public static inline var HIT_HEAVY = 60;
	public static inline var HIT_GUARD = 61;
	public static inline var SHOCK1 = 62;
	public static inline var SHOCK2 = 63;
	public static inline var HANG = 69;
	public static inline var CLIMB = 70;
	public static inline var HOIST = 71;
	public static inline var THROWN_F = 72;
	public static inline var THROWN_B = 73;
	public static inline var GUARD = 77;
	public static inline var CAROUSEL = 85;
	public static inline var SPIN_LAUNCH = 89;
	public static inline var ATK_BASE = 123; // 123..143 攻击状态
	public static inline var AIR_DASH_KICK = 131; // 131: 冲刺跳踢；撞墙反弹使用 LAUNCH_L(34)
	public static inline var SPIN_LAUNCH_BOSS = 135;
}
