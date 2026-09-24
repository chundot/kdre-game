package kd.fighter;

/**
 * ActionID 常量 — 对应 KD.exe 反编译状态码 (sub_4097FE 0..83 / sub_426990 84..198)
 */
class Aids {
	public static inline var READY = 0;          // 开战准备待机 (sub_41BF1D 初始化, sub_408F50 16325-16375: F3 与 F70 呼吸交替, 120 tick 后转 4)
	public static inline var SPAWN_WAIT = 1;     // 入场/复活待机 (sub_41D697 复活体 +428=1, sub_402C05 16302-16322: +176=tick/2%2 闪, +177=1 无敌, tick≥120 → +392?51:4 且清 +177/+176/+178=1)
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
	/** 26 緊急回避 / 前滚受身 (case 0x1A, L15815-15849): 防御中已格挡 ≥5 次(+221>=5)时按方向键发动,
	 *  方向存 +436/+440, 滚动位移 +372=500×+436 / +376=180×+440。(原版手册「緊急回避」) */
	public static inline var EVADE_ROLL = 26;
	public static inline var DOWN = 27;
	public static inline var DOWN2 = 28;
	public static inline var LAUNCH_RECOVER = 29; // 空中受身击飞 (115 释放后进入, sub_4126CE 落地转 44/45)
	public static inline var LAUNCH_L = 34;
	public static inline var LAUNCH = 35;
	public static inline var LAUNCH_ARC = 36;
	public static inline var LAUNCH_HEAVY = 37;
	public static inline var S38 = 38;
	public static inline var S39 = 39;
	public static inline var S40 = 40;
	public static inline var S41 = 41;
	public static inline var S30 = 30;          // 表里反转吹飞 (击飞类型 12: 受害 +424 取反+方向取反; 入口 ±400/-150 g30; 落地→42)
	public static inline var ROLL_SLAM = 42;
	public static inline var HELD_FRONT = 44;   // 俯卧被压 (倒地)
	public static inline var HELD_SIDE = 45;    // 仰卧被压 (倒地)
	public static inline var HELD_BEHIND = 46;  // 俯卧起身中
	public static inline var HELD_SIDE2 = 47;   // 仰卧起身中
	public static inline var S33 = 33;          // 受击硬直 (F16/F26 方向帧组)
	public static inline var GETUP = 48;        // 起身 (F24; 方向输入 → 49)
	public static inline var GETUP_MOVE = 49;   // 起身移动 (+340=350×+436, +344=180×+440)
	public static inline var GRAB1 = 50;        // 下落/落地缓冲A (走跑失地 SA=50; tick≥5 输入使能)
	public static inline var GRAB2 = 51;        // 下落/落地缓冲B
	public static inline var DEAD_PRONE = 78;   // 死亡俯卧受身 (hp尽 44/46→78; F18/17 交替, +176=tick/5%2 闪烁; tick≥80→80)
	public static inline var DEAD_SUPINE = 79;  // 死亡仰卧受身 (hp尽 45/47→79; F27/28 交替)
	public static inline var DEAD_GONE = 80;    // 消滅 (tick==1: F27+随机掉落+队伍存活-1; 无出口; 渲染层 +428==80 跳过)
	public static inline var HELD_GROUND = 60;  // 被抓·背后 (58/182 配对; +324=攻方流派; TY3 tick16→61 反弹)
	public static inline var GRAB_MOUNT = 57;   // 骑乘压制/面对面抓 (A+C 正面; TY 计时退出 81/60/8/40)
	public static inline var HELD_AIR = 59;     // 被抓·正面 (57 配对; +324=攻方流派; 简化 tick28 结局→44)
	public static inline var HOLD_WAIT = 75;    // 被持释放待机 (54/55 超时去向; F59/F60; >120→3)
	public static inline var THROW_HOLDON = 58; // 投技/背后抓 (A+C 背后; TY 计时退出 64/56/20/16; TY3 tick16 释放受害)
	public static inline var HOLD_FRONT = 52;   // 持人·正面抱 (空手按前命中弯腰者 15; A→57 骑乘, B→62 摇耍; >120→4)
	public static inline var HOLD_BACK = 53;    // 持人·背后抱 (A→58 投技, B→63 摇耍, 方向→56; >120→4)
	public static inline var HELD_FRONT2 = 54;  // 被持·正面 (52 配对; 无挣脱, tick>120→75; 被击不换态名单外)
	public static inline var HELD_BACK2 = 55;   // 被持·背后 (53/56 配对; tick>120→75; 换态免役只扣血)
	public static inline var HOLD_CARRY = 56;   // 举人头顶搬运 (53/56+方向进入; 松方向→53; 目标须 55)
	public static inline var HIT_GUARD = 61;
	public static inline var SHOCK1 = 62;
	public static inline var SHOCK2 = 63;
	public static inline var HANG = 69;
	public static inline var CLIMB = 70;
	public static inline var HOIST = 71;
	public static inline var THROWN_F = 72;
	public static inline var THROWN_B = 73; // 被举者挣脱 (sub_4097FE case 'I' L15511-15582): 异队起身挣脱对;
	                                        // 帧 F6→F259→F258 与 SeqTable 条目一致 (旧注「平台被投摔」系误标)
	public static inline var CARRY_RELEASE = 74; // 搬运者承接 (case 'J' L15534 区): F14→F13, ≥20 → 40 强制下坠
	public static inline var GUARD = 77;
	public static inline var BOSS_COMBO = 97;    // Boss 系二段击 (奔跑/助跑跳 特技 0x28)
	public static inline var COMBINE_WAIT = 82;  // 同队合体待机 (sub_465E7E L51316, F29, 双方相向 8..16px)
	public static inline var COMBINE_FLY = 84;   // 同队举起投出·追踪飞踢 (sub_426990; F169..172; 同队 +292 投出经 sub_420FA1)
	public static inline var COMBINE_ATTACK = 85; // 多段瞬移拳·合体绝招 (sub_426990:28304-28621, 瞬移换位+升空重击)
	public static inline var CAROUSEL = 85;       // 旧别名兼容
	public static inline var ATK_BASE = 123;     // 123..143 攻击状态
	public static inline var GROUND_KICK = 123;  // 地面踢默认 (踢树 default)
	public static inline var AIR_KICK = 127;     // 空中踢 (普通跳 7 / 下落 50/51)
	public static inline var GROUND_PUNCH = 124; // 地面拳默认 (拳树非近身)
	public static inline var AIR_PUNCH = 128;    // 空中拳 (普通跳 7 / 下落 50/51)
	public static inline var RUN_KICK = 125;     // 奔跑踢 (奔跑中踢键, 特技 0x16 除外)
	public static inline var RUN_PUNCH = 126;    // 奔跑拳 (奔跑中拳键默认)
	public static inline var AIR_KICK_DASH = 129; // 空中踢 (助跑跳 8)
	public static inline var AIR_PUNCH_DASH = 130; // 空中拳 (助跑跳 8)
	public static inline var AIR_DASH_KICK = 131; // 131: 冲刺跳踢；撞墙反弹使用 LAUNCH_L(34)
	public static inline var GRAB_STRIKE = 134;  // 近身抓投 (+436: 0=拳起手 1=踢起手)
	public static inline var PUNCH_RUSH = 144;   // 拳连打 (踢侧特技 1 升级)
	public static inline var KICK_RUSH = 145;    // 踢连打 (拳侧特技 2 升级)
	public static inline var SLIDE = 146;        // 滑铲 (踢必杀 特技 3)
	public static inline var MACH_FUMIFUMI = 148; // マッハふみふみ (站立踩倒地 特技 5 踢, KD.exe.c L11818/29563)
	public static inline var JUMP_GUILLOTINE = 151; // ジャンプギロチン (下落中 特技 8 踢)
	public static inline var JUMP_ELBOW = 152;   // ジャンプエルボー (下落中 特技 9 拳)
	public static inline var DROP_KICK = 152;    // 落地踢 (旧别名兼容)
	public static inline var JUMP_HEAVY = 155;   // 跳重击 (踢必杀 特技 0xC)
	public static inline var AIR_VOLLEY = 157;   // 空中连踢 (特技 0xE)
	public static inline var DASH_JUMP_PUNCH = 159; // 冲刺跳拳 (特技 0x11)
	public static inline var DASH_PUNCH_ALT = 160;  // 冲刺拳变体 (特技 0x12)
	public static inline var JUMP_PUNCH = 161;   // 原地跳拳 (特技 0x13)
	public static inline var RUN_RUSH = 165;     // 奔跑连击 (特技 0x17)
	public static inline var RUN_SPIN = 166;     // 奔跑旋转击 (特技 0x18)
	public static inline var DASH_GRAB = 167;    // 冲刺抓投 (特技 0x19)
	public static inline var UPDOWN_KICK = 177;  // 下上踢 (特技 0x23 / 纵向双击)
	public static inline var WALL_BOUNCE_AIR = 179; // 空中下踢 (特技 0x25)
	public static inline var QUAD_COMBO = 181;   // 四段连击 (踢侧特技 0x2E)
	public static inline var MACH_PUNCH = 182;   // マッハパンチII (0x2F りき): 拳树出口无条件升级 (11196)。
	                                             // 真实实现在 sub_426990 哨兵块 34737-35217 (2026-09 再勘, 非软锁):
	                                             // 逐 TY 拳帧梯 + 伤害窗 (tick1 拳×75%, 终结 20/20/23/23 拳×85%), 退出 36/33/36/36
	public static inline var RUN_ROLL_CRASH = 187; // 冲刺翻滚撞墙 (特技 0x35)
	public static inline var SUKURYU2 = 188;    // すくりゅうII 弹飞滚动 (特技 0x36, +416==255 闩触发; case 0xBC L33174)
	public static inline var CONVULSE = 135;    // 痉挛 (被 62 摇耍强制进入; ±180 走动, tick>240→42; 27990-28043)
	public static inline var CONVULSE2 = 89;    // 痉挛短 (被 63 摇耍强制进入; tick>120→42)

	// ---- 专用投 (sub_41B6F5 L19924-19968 技能替换块, 2026-09 核对) ----
	public static inline var THROW_SCREW = 90;     // スクリューＰＰ (0x10 とらいち/とらじ): 飞身旋砸, 伤害落点在受害首落
	public static inline var THROW_SPIKE = 93;     // ひのたまスパイク (0x1B 国夫): tick16 跳起, tick36 把受害当人体弹砸出
	public static inline var THROW_TRIPLE = 101;   // さんれんぱんち (0x2D 阿力): 吸附三连拳, tick40 换重基数
	public static inline var FACE_GRAB = 102;      // 0x30 あんますぺしゃる: 踢树对倒地 44/45 抓脸拖行 (L11810/33056)
	public static inline var THROW_SHOULDER = 103; // 0x37 おんそくなげ 过肩摔 (非 0x30)
	public static inline var THROW_SPIN = 104;     // 0x38 だぶるすくりゅー (非 0x31 かっくんしゅーと)
	public static inline var THROW_HUG = 105;      // 0x39 ごーじゃすぱんち (非 0x32 あっしゅくしゅーと)
	public static inline var THROW_WINDMILL = 106; // 0x3A ころころどん (非 0x33 おぶおぶしゅーと)
	public static inline var THROW_PIN = 107;      // 0x3B すーぱーげんこつ (非 0x34 なっつしゅーと)
	public static inline var THROW_OVERHEAD = 108; // 0x47 オーバーヘッドキック, 链同 93→169
	public static inline var VICTIM_SCREW = 110;   // 90 受害: 无约束环绕飞行, 首落扣血弹开, 二落→44
	public static inline var VICTIM_SPIKE = 111;   // 93 受害: 约束吸附攻前上抛, 攻 tick36 释放→169
	public static inline var VICTIM_TRIPLE = 115;  // 101 受害: 约束吸附吃三拳 (tick9/25/41), 41 自身击飞→29
	public static inline var VICTIM_FACE_GRAB = 116; // 102 受害: 身前 16px / z−4px 拖行, tick8/14/20/26 挨踢 (33089-33133)
	public static inline var VICTIM_SHOULDER = 117;
	public static inline var VICTIM_SPIN = 118;
	public static inline var VICTIM_HUG = 119;
	public static inline var VICTIM_WINDMILL = 120;
	public static inline var VICTIM_PIN = 121;
	public static inline var VICTIM_OVERHEAD = 122;
	public static inline var BODY_PROJECTILE = 169; // 人体弹 (111 释放落点): +240 对第三方 每 tick +1; 首触 (未撞人) Hit03+自伤+242 弹 vz=-400, 二触 44/45 (17377-17433)
	public static inline var YAMADA_FLASH = 94;    // 0x22 やまだのじゅつ, tick>60 → 176
	public static inline var MORPH = 95;            // 0x26 へんしんわざ
	public static inline var STUN_BURST = 96;       // 起身爆气 (特技 0x27): AID15 弯腰中 +420 上双击 → 96
	                                                // (sub_402C05 L11055-11061 门; tick体 sub_426990 case0x60 L31721-31759:
	                                                //  t1 特效17+清命中槽 / t15 Special18 / t60 +240=7×maxHP/20,+248=2,+254=2
	                                                //  + t60/61/63 屏闪 / t≥75→3; 不写 FrameID 保持 F15)
	public static inline var YAMADA_STRIKE = 176;  // 94 后段防御取消攻
	public static inline var REBOUND_UP = 76;       // 反弹起身 (sub_417C83 被持受害释放通用出口:
	                                                //  t1 全速清零+vz=-300/g30/+304=0, F16 恒; 落地 →44/45, L17439)
	public static inline var MATE_THROW = 86;       // 美铃同伴投·攻方 (sub_41B6F5: +188==1 且 rand%2 → 86 代 57;
	                                                //  case体 L35224-35398: t1 受害+242=投stat+清受害场+索敌定向,
	                                                //  t16 Tsukitobashi, t21 受害→88 发射, >40/受害失联→3)
	public static inline var MATE_HELD = 87;        // 同伴投·被持受害 (case 0x57 L28628-28649:
	                                                //  +392=1 恒, t≥2 持有者非86/断链 → air?50:3)
	public static inline var MATE_FLY = 88;         // 同伴投·飞行受害体 (case 0x58 L28650-28667:
	                                                //  t1 +240=+242/+248=0/+253=1/+254=2 直伤/清命中槽, F214 恒; 落地走 169 族)
	public static inline var COUNTER_THROW = 98;    // J·スルー反身投·攻方 (97 命中且受害 +469≠0 → 98, L40643-40653;
	                                                //  case 0x62 L31955-31981: t1 翻面, F129/130/133/134 梯, t>24→4)
	public static inline var COUNTER_VICTIM = 112;  // 反掷受害飞行体 (case 0x70 L31982-32098:
	                                                //  t1 --469/vx=±400/vz=-550/+254=1/+177 无敌; t8 再加速 ±700/vz=-100;
	                                                //  t2-7 攻方非98 → +469 归还 →76; 落地计入 37/169 族 L17377)
	public static inline var BOSS_SUPER_A = 201;    // BO超杀A (206 tick<10 命中升级 → 201, L12490-12492;
	                                                //  case 0xC9 L34581-34665: t1 +248=7/+259=1/+240=投×2.5, t8 腾空 ±200/vz-600, t28 停进)
	public static inline var BOSS_SUPER_B = 204;    // CPU ki≥100 指令2 (BO2)
	public static inline var BOSS_SUPER_C = 205;    // CPU ki≥100 指令3
	public static inline var BOSS_SUPER_D = 206;    // CPU ki≥100 指令2 (BO3)

	// ---- 倒地体交互 (sub_402C05 拳/踢树 + sub_4097FE/426990, 2026-09 逆向) ----
	public static inline var LIFT_BODY = 64;        // 举起倒地体 (0x40; F6, tick>8 挂接 sub_41714D; 15727-15761)
	public static inline var THROW_BODY_A = 65;     // A 投出·地面 (F29 恒, tick>20→4; 15776-15790)
	public static inline var THROW_BODY_AIR = 66;   // A 投出·空中 (F29, 落地 default→13)
	public static inline var THROW_BODY_B = 67;     // B 投出·地面 (F29, tick>20→4; 15762-15775)
	public static inline var THROW_BODY_B_AIR = 68; // B 投出·空中
	public static inline var STOMP_STAND = 69;      // 骑上倒地体 (0x45; F56 吸附站桩, 仅 A 键; 13559-13585)
	public static inline var STOMP_HIT = 70;        // 骑乘踩踏 (0x46; F57→F58, tick8 直扣 拳/15, ≥20→69; 13586-13630)
	public static inline var POUND_KICK = 132;      // 地面殴打·踢 (0x84; 跳砸, 踢×1.2+跳加成; 27395-27427)
	public static inline var POUND_PUNCH = 133;     // 地面殴打·拳 (0x85; 跳砸, 拳×1.2+跳加成; 27362-27394)
	public static inline var MOUNT_JUMP = 139;      // 骑乘中按 B 跳踩 (踢树 case 0x45, 11632-11637): 与 132 共 tick1 体;
	                                                // 落地 +304 目标仍 44..47 → 回 69 重骑 (17537-17563)
	public static inline var ACTION_STOMP_RAPID = 100; // 特技 0x2A マッハきうきう (骑乘连打, 32482-32524)
	public static inline var RYUBI_KICK = 154;         // 特技 0x0B りゅうびらんぷうきゃく (Double Dragon Jump B, 29759-29825)
	public static inline var AURA_PUNCH_CHARGE = 91;   // 特技 0x14 オーラパンチ 蓄力 (30382-30477)
	public static inline var AURA_PUNCH_RELEASE = 162; // 特技 0x14 オーラパンチ 释放 (30478-30550)
	public static inline var CHARGE_PUNCH_CHARGE = 92; // 特技 0x15 ためパンチ 蓄力 (西村, 30561-30681)
	public static inline var CHARGE_PUNCH_RELEASE = 163; // 特技 0x15 ためパンチ 释放 (30682-30730)
	public static inline var KUBIKARI_THROW = 99;      // 特技 0x29 くびかりなげ 攻 (32099-32150)
	public static inline var VICTIM_KUBIKARI_AIR = 113; // 特技 0x29 くびかりなげ 受害空 (32344-32398)
	public static inline var VICTIM_KUBIKARI_LAND = 114; // 特技 0x29 くびかりなげ 受害地 (32448-32480)

	// ---- 武器系统 (manager+7524; 拾取 SA 27/28, 10814-11043; 持械分派 11235-11274/11632-11830) ----
	public static inline var PICKUP_ITEM = 27;      // 捡道具 (KO 掉落; 2026-09 勘正非"空中受身")
	public static inline var PICKUP_WEAPON = 28;    // 捡武器 (sub_41F24C 挂手 +480; tick≥12 → air?10:3)
	public static inline var WEAPON_PUNCH = 142;    // 武器拳 (默认持械攻击; 帧按武器类型 4 套)
	public static inline var WEAPON_THROW = 143;    // 武器投掷 (tick9/10 掷出; 171..198 变体共享 case 0xC6)
	public static inline var TORNADO_ATTACK = 149; // 特技 6 トルネードアタック (助跑跳踢129命中派生, sub_407756:12439 / sub_426990:29596)
	public static inline var HIGH_SPIN_KICK = 150; // 特技 7 ハイスピンキック (冲刺跳+下键, sub_402C05:11097 / sub_426990:29622)
	public static inline var BAKURETSU_KICK = 146; // 特技 0x03 バクレツキック (落地取消B, sub_402C05:11391)
	public static inline var SPIN_ATTACK = 147;    // 特技 0x04 スピンアタック (落地取消A, sub_402C05:11135)
	public static inline var BAKUMA_KICK = 155;    // 特技 0x0C ばくまりゅうじんきゃく (落地取消B, sub_402C05:11396)
	public static inline var TENSATSU_PUNCH = 156; // 特技 0x0D てんさつりゅうじんけん (落地取消A, sub_402C05:11140)
	public static inline var BOMB_PUNCH = 158;     // 特技 0x0F ばくだんパンチ (落地取消A, sub_402C05:11149)
	public static inline var DOUBLE_CHOP = 159;    // 特技 0x11 ダブルチョップ (斜跳/冲刺跳A, sub_402C05:11331)
	public static inline var BRAIN_CHOP = 161;     // 特技 0x13 のーてんチョップ (垂直跳A, sub_402C05:11336)
	public static inline var HEADBUTT = 164;       // 特技 0x16 ずつきスペシャル (冲刺/地面踢, sub_402C05:11823)
	public static inline var HUMAN_TORPEDO = 178;  // 特技 0x24 にんげんぎょらい (柴田背投B, sub_417173:18068)
	public static inline var SELF_TORPEDO = 179;   // 特技 0x25 じぶんぎょらい (空中下+A, sub_402C05:11158)
	public static inline var TELEPORT = 200;       // 特技 0x48 テレポート (落地取消A/B, sub_402C05:11154/11401)

	public static inline var CANNON_FLIGHT = 140;   // 机关大炮飞行 (sub_41D580, KD.exe.c:20698, sub_426990:28090)
	public static inline var CANNON_FLIGHT2 = 141;  // 机关大炮弹跳飞行 (sub_41D580, KD.exe.c:20702, sub_426990:28115)

	public static inline var VICTORY = 81;          // 胜利姿势 (sub_41BEBA 唯一写点 L20163-20173; 帧梯 sub_4097FE
	                                                // case 0x51 L15873-16240 按体格/流派; 输入使能全清, 无出口定格)
}
