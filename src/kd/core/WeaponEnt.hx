package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;
import kd.stage.StageMap;

/**
 * 场上武器/投掷物实体 (对应 KD.exe manager+7524 数组, 每槽 196B; 2026-09 逆向
 * sub_4914CC 战斗循环每 tick / sub_49507B 状态机 / sub_4917E7 投掷生成 / sub_4950AF 威力词)。
 *
 * 状态机 (+12): 0=躺地待拾 1=被持 2=飞行 3=滚动 5=悬浮(AID94 吸附) 6=重生过渡 7=被打飞(sub_494257) 8=爆炸(12 tick 后消失)。
 * 无耐久/损坏; type11(爆弾)/13(大爆弾) 引信 +84 到 0 → 爆炸。全部消失 → 全槽重生 (rand 100..159 tick)。
 * 坐标 ×100 定点, z 负值向上 (与 Fighter.wx/wy/wz 同系)。绘制由 BattleScene 按 WeaponCG/WeaponTP 合成。
 */
class WeaponEnt {
	public static inline var LIE = 0;
	public static inline var HELD = 1;
	public static inline var FLY = 2;
	public static inline var ROLL = 3;
	public static inline var RISE = 4;       // 172 もずおとし 高空追逐后下砸 (C +12=4)
	public static inline var HOVER = 5;
	public static inline var RESPAWN = 6;
	public static inline var KNOCK = 7;
	public static inline var BOOM = 8;

	/** 14 种武器名 (手册 KD/manual/weapon.html 顺序, 0 起) */
	public static var NAMES:Array<String> = [
		"木刀", "メリケンサック", "まいぼうる", "タイヤ", "鉄アレイ", "チェーン", "鉄パイプ", "石",
		"木箱", "ゴミ箱", "岩", "爆弾", "ドッジボール", "大爆弾",
	];

	public var battle:Battle;
	public var active:Bool = false;          // +4 槽占用
	public var snapAid:Int = 0;              // +8 掷出时持有者 AID 快照 (飞行特判分支用)
	public var state:Int = LIE;              // +12
	public var frame:Int = 0;                // +20 WeaponCG 帧号
	public var variant:Int = 0;              // +22 帧变体 (自旋/闪色)
	public var holder:Null<Fighter> = null;  // +56
	public var track:Null<Fighter> = null;   // +60 追踪目标 (WP12 定向投)
	public var wtype:Int = 0;                // +72 武器类型 0..13 (sub_425CB0)
	public var roll:Int = 0;                 // +76 滚动相位 (type2/13 滚转链)
	public var timer:Int = 0;                // +80
	public var fuse:Int = -1;                // +84 引信 (type11/13; C 出生/重生/爆风中写 -1 未装, 投掷时才随机武装)
	public var fuseSnap:Int = 0;             // +80 爆弾引信快照 (武装时复制 +84, 爆炸伤害用原值而非残量 L74401-74403)
	public var x:Int = 0;                    // +96
	public var y:Int = 0;                    // +100
	public var z:Int = 0;                    // +104
	public var vx:Int = 0;                   // +120
	public var vy:Int = 0;                   // +124
	public var vz:Int = 0;                   // +128
	public var ax:Int = 0;                   // +144
	public var ay:Int = 0;                   // +148
	public var az:Int = 0;                   // +152
	public var phase:Int = 0;                // +156 相位 tick (状态迁移清 0)
	public var bounces:Int = 0;              // +180 触地计数 (弹跳次数; 停场/重抛/反弹清 0)
	public var lastState:Int = -1;           // sub_4914CC +12/+16 搬运检测用
	public var spin:Int = 0;                 // +80 type3/球自旋累加 (帧=+80/1000+27 / +80/500+165, ≥4000 归 0)
	public var dir:Int = 1;                  // +164 朝向镜像
	public var hitOk:Bool = false;           // +168 可被命中
	public var thrown:Bool = false;          // +172 投出 one-shot (命中登记有效)
	public var blink:Bool = false;           // +176 闪烁 (state6/8)
	public var hitReg:Array<Bool> = [for( _ in 0...10 ) false]; // +181..188 按斗士槽命中登记
	public var drawOmit:Int = 0;             // 水面浸入截断像素 (KD.exe L74572-74628, 贴水面时为 8)
	public var power:Int = 200;              // +190 威力词 (sub_4950AF 按类型随机, ×100)
	public var dmg:Int = 0;                  // +192 当前伤害 (投掷/爆炸时算好)
	public var kType:Int = 5;                // +195 纵深容差 (投出=5 爆炸=16/24)
	public var hitType:Int = 0;              // +194 命中受击属性 (常规投掷/打飞=0, 定向投/爆炸=3)
	public var variantAid:Int = 0;           // 投掷变体 AID (143/171..198; 伤害/弹道修正)
	public var thrower:Null<Fighter> = null; // 伤害归属 (C 走 +56; 投出后仍持有)
	public var flashKind:Int = 0;            // +71: 0 关 / 1 シュート 4 相橙循环 / 2 大炸弹实心橙 (31,15,0)
	public var isFactoryBall:Bool = false;   // 场景 12 工厂刷出的移动躲避球
	public var specialShoot:Int = 0;         // 场景 12 特殊投射类型 (1..5 对应 SHOOT1..5)
	public var piercing:Bool = false;        // 贯通属性 (不因单次命中阻断, 穿透)
	public var shootFlash:Bool = false;      // +71 シュート调色循环
	public var dmgRamp:Int = 0;              // +88 189 每 tick 加伤害
	public var savedVx:Int = 0;              // +88/+132 180/197 存速
	public var savedVy:Int = 0;
	public var upperHit:Int = 0;             // 190 +88 命中后上抛/下砸
	public var chaosLeft:Int = 0;            // 198 乱飘重roll 倒数
	public var splitOffY:Int = 0;            // 193 分体 Y 三角 (绘制偏移, 不改弹道)
	public var lostTimer:Int = 0;            // 消失倒计时 (BALLLOST 闪烁 60 ticks)
	public var hazardTimer:Int = 0;          // 落穴/伤害地面超时闪烁消失计时器

	public function new(b:Battle) {
		battle = b;
	}

	// ---- 类型分类 (sub_494AA9 = sub_4771C5, L58846-58868) ----
	// class0={3,8,9,10,13} 重型 / class1={0,6} 棒 / class2={1,2,7,11} / class3=其余(∉{3,8,9,10,12,13})
	public static inline function isHeavy(t:Int):Bool return t == 3 || t == 8 || t == 9 || t == 10 || t == 13;
	public static inline function isStaff(t:Int):Bool return t == 0 || t == 6;
	public static inline function isClass2(t:Int):Bool return t == 1 || t == 2 || t == 7 || t == 11; // 158 落地取消持械门 (L11152)
	public static inline function isBomb(t:Int):Bool return t == 11 || t == 13;
	public static inline function isBall(t:Int):Bool return t == 12;

	/** 默认投掷水平初速 (C L72129-72149): min-clamp 440 **先于** 叠加 |velX|。 */
	static function defaultThrowSpd(base:Int, velX:Int):Int {
		var spd = 2 * base + 320;
		if( spd < 440 ) spd = 440;
		spd += velX < 0 ? -velX : velX;
		if( spd > 1000 ) spd = 1000;
		return spd;
	}

	/** 威力词随机 (sub_4950AF 72812-72889; 值域即 ×100 倍率) */
	public static function rollPower(t:Int):Int {
		inline function rr(a:Int, b:Int):Int return a + Rnd.n(b - a + 1);
		return switch( t ) {
			case 0: rr(175, 215);
			case 1: rr(155, 244);
			case 2, 11: rr(195, 235);
			case 3: rr(225, 245);
			case 4: rr(200, 240);
			case 5: rr(185, 225);
			case 6: rr(190, 230);
			case 7: rr(150, 170);
			case 8, 9, 10, 13: rr(225, 255);
			default: rr(125, 145); // 12 躲避球
		}
	}

	/** 固定140点抽取；-1表示未分配概率（C返回0），不是存储类型0。 */
	public static function rollType():Int {
		var acc = 0;
		var r = Rnd.n(140);
		for( i in 0...14 ) {
			acc += kd.core.Config.weaponPoints[i];
			if( r < acc ) return i;
		}
		return -1;
	}

	/**
	 * 战斗开始布武器 (sub_4647F2 尾循环 50793-50799 → sub_490BDC 落下支 L70993-70998):
	 * 随机合法格 + fall=1 (`a3+16`) → z=−100×地面高、+12=+16=0 **直接躺地** (0 px, 非天降)。
	 * rollflag=1 (`a3+24`) 只走 sub_4950AF 摇威力, 不置 +172/+168。
	 * 天降 z=−24000 仅重生 state6 (L74281-74302)。
	 * +20 由 state0 else 支 (L74471) 在首个 tick 写为持械姿势表姿势类 7 列。
	 */
	public static function spawnInitial(b:Battle):WeaponEnt {
		var w = new WeaponEnt(b);
		var cell = b.randomGroundCell();
		w.active = true;
		w.state = LIE;
		var rolledType = rollType();
		w.wtype = rolledType >= 0 ? rolledType : 0;
		w.power = rollPower(w.wtype);
		w.x = cell.x; w.y = cell.y;
		w.z = -b.groundZAt(w.x, w.y);
		w.vx = w.vy = w.vz = w.ax = w.ay = w.az = 0;
		w.hitOk = false;
		w.thrown = false;
		w.roll = 0;
		w.frame = heldFrame(w.wtype, 7);
		w.variant = 0;
		w.dir = 0;
		// C L71004-71017: 空抽仍占用槽，停在场外，不变成场内的类型0。
		if( rolledType < 0 ) w.park();
		return w;
	}

	/**
	 * 持械姿势表 dword_4B7180 (KD.exe .data VA 0x4B7180, 2026-09 提取; sub_498F3D L74512-74537 /
	 * sub_4967E4 case1 L73436-73457 消费): 扁平 14 类型 × 11 姿势类, WORD 下标 = 11×存储类型 + 姿势类。
	 * 姿势类 = 角色当前 CG 帧记录 +10 (sub_425B70); 值 = WeaponCG 帧号 (无基址加算, 被持 +22 恒 0)。
	 * 姿势类 0 该帧不画武器 (sub_40230C 10188 门); 类型 0 类 0 的 43905 为表前杂散数据 (永不消费)。
	 */
	public static var HELD_POSES:Array<Int> = [
		43905, 0, 2, 2, 2, 2, 2, 8, 9, 9, 10,
		13, 3, 6, 3, 4, 5, 3, 21, 3, 3, 11,
		3, 7, 7, 7, 7, 7, 7, 22, 7, 7, 12,
		7, 24, 25, 26, 25, 24, 24, 23, 24, 24, 24,
		24, 34, 35, 35, 35, 35, 35, 36, 37, 37, 38,
		39, 48, 48, 48, 48, 48, 48, 53, 49, 50, 51,
		52, 57, 58, 58, 58, 58, 58, 59, 60, 60, 61,
		62, 65, 65, 65, 65, 65, 65, 67, 65, 65, 66,
		65, 69, 70, 71, 70, 69, 69, 72, 0, 0, 0,
		0, 80, 81, 82, 83, 80, 80, 84, 0, 0, 0,
		0, 96, 97, 98, 97, 96, 96, 99, 0, 0, 0,
		0, 111, 111, 111, 111, 111, 111, 123, 111, 111, 117,
		111, 173, 157, 157, 157, 157, 157, 157, 157, 157, 157,
		157, 180, 181, 182, 181, 181, 181, 183, 0, 0, 0,
	];

	/** 被持武器帧 (poseClass 已由调用方保证 ≠0); 越界/表值 0 → 0 (C 越界读到表后零填充) */
	public static function heldFrame(wtype:Int, poseClass:Int):Int {
		var idx = 11 * wtype + poseClass;
		if( wtype < 0 || wtype > 13 || poseClass < 0 || idx >= HELD_POSES.length ) return 0;
		return HELD_POSES[idx];
	}

	/**
	 * 投出 (sub_4917E7 71392; 调用方 = 持械投掷 AID 143/171..198 的释放 tick):
	 * 伤害 = (基数(+510) + 冲刺?敏×基数/250 + 空中?跳×基数/250) × (威力 + [0x85&&type12 ? 50:0]) / 100 + 50,
	 * 再按变体 AID 修正 {184:+25% 186:+15% 191:+10% 192:+20% 194:+10% 195/171:÷2 172:×3/4 198:×0.5..2}。
	 * 初速: 默认支 C L72129-72149 `spd=2×+510+320` → min 440 → **再** +|holder.velX| → max 1000
	 * (下限在叠加跑动之前, 低 wt 时 velX 不会被 440 地板吞掉); 空中 vz=+|vx|/2 az=0, 地面 vz=az=0;
	 * type2 ±150/-860/az30; type3 ±250/-300; type8/9/10/13 ±300/-180; 球定向投仅地面, 速 160 vz≤0 瞄 targetZ−1500;
	 * 变体 189 平射 ax=±10000 等。出手位 = 手部锚点 + z−400 (锚点先于速度求值)。
	 */
	public function throwFrom(f:Fighter, variantAid:Int) {
		this.variantAid = variantAid;
		var base = f.wtVal();
		if( f.hasSkill(0x87) && Rnd.n(2) == 0 ) base += 50; // ぶきなげかくせい: 50% 概率基准+50 (L71519)
		var dash = f.actionId == Aids.RUN && !f.airborne ? Std.int(f.agl * base / 250) : 0; // +237 冲刺 → 基准×(1+敏/250)
		var air = f.airborne ? Std.int(f.jmp * base / 250) : 0;
		var p = power + (isBall(wtype) && f.hasSkill(0x85) ? 50 : 0);
		dmg = Std.int((base + dash + air) * p / 100) + 50;
		switch( variantAid ) {
			case 184: dmg = dmg + Std.int(dmg * 25 / 100);
			case 186: dmg = dmg + Std.int(dmg * 15 / 100);
			case 191: dmg = dmg + Std.int(dmg * 10 / 100);
			case 192: dmg = dmg + Std.int(dmg * 20 / 100);
			case 194: dmg = dmg + Std.int(dmg * 10 / 100);
			case 195, 171: dmg = Std.int(dmg / 2);
			case 172: dmg = Std.int(dmg * 3 / 4);
			case 198: dmg = Std.int(dmg * (5 + Rnd.n(16)) / 10);
			default:
		}
		kType = 5;
		hitType = (isBall(wtype) && track != null) ? 3 : 0; // L71563/L72239: 常规投掷=0 (轻受击), 定向投=3 (LAUNCH_ARC)
		shootFlash = false;
		dmgRamp = 0;
		upperHit = 0;
		savedVx = 0;
		savedVy = 0;
		chaosLeft = 0;
		piercing = false;
		applyShootFlags();
		state = FLY;
		thrown = true;
		hitOk = true;
		blink = false;
		roll = 0; // 重掷清滚动位 (球滚中再拾再掷不得延续贴地滑)
		bounces = 0;
		// 引信武装 (L71584-71587/72742-72745): 仅未装 (+84<0) 时随机 300..599 并快照进 +80;
		// 已装爆弾再掷保留残量引信与原快照 — 空中接力越掷越临近爆炸
		if( isBomb(wtype) && fuse < 0 ) { fuse = 300 + Rnd.n(300); fuseSnap = fuse; }
		dir = f.facing > 0 ? 1 : 0;
		var dirS = dir == 0 ? -1 : 1; // +164 是 0/1 朝向码, 速度须用带符号朝向
		snapAid = f.actionId;
		thrower = f;
		holder = null;
		for( i in 0...hitReg.length ) hitReg[i] = false;
		// 出手位置先行 (C: 被持态每 tick 重算手部锚点 sub_4967E4 case1 L73440-73448 + 掷出公共段唯一
		// z 写点 +104-=400 L71569): 瞄准支的 Δz 必须用出手位, 不能用被持期间的陈旧 z (跳投/高低差时 otherwise 平飞不俯冲)
		var hx = 0;
		var hy = -14;
		f.resolveFrame();
		var cf = f.currentFrame();
		if( cf != null ) {
			hx = cf.handX;
			hy = cf.handY;
		}
		x = f.wx + (dir == 1 ? -hx : hx) * 100;
		y = f.wy;
		z = f.wz + hy * 100 - 400;
		// 初速 (L71626-72305)
		vx = 0; vy = 0; vz = 0; ax = 0; ay = 0; az = 0;
		if( applyShootLaunch(f, dirS, base) ) {
			if( wtype == 2 ) x = f.wx + vx;
			return;
		}
		if( isBall(wtype) && track != null && !f.airborne ) {
			// 定向投 (L72233-72305): vz = sin(atan2(Δz,Δx))×160, Δz 以 targetZ−1500 (目标脚下上方 15px)
			// 为基且钳制 ≤0 (永不向上/下扎) — 地面平投即平飞; vx/vy 先 cos/sin 分解, |vx|<|vy| 时保号交换
			// (L72273-94) → 净 |vx| = 160×max(|cos|,|sin|) 且按朝向定号, vy 恒 0 (L72304); az 无写点 →
			// 继承被持复位 0 = 无重力直线 (L72722); 发射后不读 +60 (无逐 tick 跟踪)
			var dz = (track.wz - 1500) - z;
			var dxx = track.wx - x;
			if( dxx == 0 ) dxx = dirS;
			var ang = Math.atan2(dz, dxx);
			var sv = Math.sin(ang);
			var cv = Math.cos(ang);
			vx = Std.int((Math.abs(cv) >= Math.abs(sv) ? cv : sv) * 160);
			if( vx < 0 ) vx = -vx;
			vx *= dirS;
			vy = 0;
			vz = Std.int(sv * 160);
			if( vz > 0 ) vz = 0;
			az = 0;
		} else if( variantAid >= 171 && variantAid <= 198 ) {
			// 特殊投掷变体初速 (L71590-72305): 优先于重武器类型拦截, 叠加跑动惯性
			var spd = 2 * base + 320 + Std.int(Math.abs(f.velX));
			if( variantAid == 186 ) {
				spd = Std.int(spd * 15 / 10);
				if( spd > 1500 ) spd = 1500;
			} else if( variantAid == 185 ) {
				spd = Std.int(defaultThrowSpd(base, f.velX) / 4);
			} else if( variantAid == 193 ) {
				spd = Std.int(spd / 2);
			} else if( variantAid == 191 ) {
				if( spd > 800 ) spd = 800;
			} else if( variantAid == 192 || variantAid == 194 || variantAid == 196 ) {
				spd = 2 * base + 150 + Std.int(Math.abs(f.velX) / 2);
				if( spd < 200 ) spd = 200;
				if( spd > 600 ) spd = 600;
			} else if( variantAid == 198 ) {
				spd = Rnd.n(2) == 0 ? 10 : -10;
			} else {
				spd = defaultThrowSpd(base, f.velX);
			}
			vx = spd * dirS;
			if( variantAid == 189 ) { vx = 0; ax = 10000 * dirS; }
			if( variantAid == 180 ) {
				vz = -Std.int(Math.abs(vx) * 3 / 4);
				az = Std.int(-vz / 30);
			} else if( f.airborne ) {
				vz = Std.int(Math.abs(vx) / 2);
				az = 0;
			} else {
				vz = 0; az = 0;
			}
		} else switch( wtype ) {
			case 2: vx = (150 + Std.int(Math.abs(f.velX) / 2)) * dirS; vz = -860; az = 30;
			case 3: vx = (250 + Std.int(Math.abs(f.velX) / 2)) * dirS; vz = -300; az = 30;
			case 8, 9, 10, 13: vx = (300 + Std.int(Math.abs(f.velX) / 2)) * dirS; vz = -180; az = 30;
			default:
				var spd = defaultThrowSpd(base, f.velX);
				vx = spd * dirS;
				if( f.airborne ) {
					vz = Std.int(Math.abs(vx) / 2);
					az = 0;
				} else {
					vz = 0; az = 0;
				}
		}
		if( wtype == 2 ) x = f.wx + vx; // type2 前置偏移: +96 = vx + 持有者x (L72195-72196, 在速度之后)
		if( variantAid == 192 ) vz = -600;
		if( variantAid == 194 ) vy -= 600;
		if( variantAid == 197 ) { savedVx = vx; savedVy = vy; }
		if( variantAid == 189 ) {
			dmgRamp = Std.int(dmg / 85);
			if( dmgRamp < 1 ) dmgRamp = 1;
		}
	}

	/** +71/+68/+194 等掷出旗 (sub_4917E7 L71589-72062)。 */
	function applyShootFlags() {
		switch( variantAid ) {
			case 173:
				piercing = true; shootFlash = true; hitType = 3;
			case 180:
				shootFlash = true; hitType = 11;
			case 183:
				shootFlash = true; hitType = 3;
			case 184:
				shootFlash = true; hitType = 11;
			case 185, 186, 189, 191, 192, 193, 194, 197:
				shootFlash = true; hitType = 3;
			case 190:
				piercing = true; shootFlash = true; hitType = 5;
			case 195:
				shootFlash = true; hitType = 11;
			case 196:
				piercing = true; shootFlash = true; hitType = 2;
			case 198:
				shootFlash = true;
				hitType = Rnd.n(14);
				if( Rnd.n(3) == 0 ) piercing = true;
			default:
		}
	}

	/** 171 瞬移 / 172 升空 / 183 瞄准 / 195 爬行 / 198 ±10。true = 已写完速度。 */
	function applyShootLaunch(f:Fighter, dirS:Int, base:Int):Bool {
		var tgt = (f.battle != null) ? f.battle.findNearestEnemy(f) : null;
		if( variantAid == 171 && tgt != null ) {
			x = tgt.wx; y = tgt.wy; z = tgt.wz - 800;
			vx = 0; vy = 0; vz = 0; az = 30;
			return true;
		}
		if( variantAid == 172 && tgt != null ) {
			track = tgt;
			timer = 120 + Rnd.n(60);
			vx = 0; vy = 0; vz = -1500; az = 0;
			state = RISE;
			return true;
		}
		if( variantAid == 183 && tgt != null ) {
			track = tgt;
			vx = 160 * dirS; vy = 0; vz = 0; az = 0;
			return true;
		}
		if( variantAid == 195 && tgt != null ) {
			track = tgt;
			vx = 10 * dirS;
			vy = 0;
			vz = f.airborne ? 5 : 1;
			az = 0;
			return true;
		}
		if( variantAid == 198 ) {
			vx = 10 * dirS; vy = 0; vz = 0; az = 0;
			chaosLeft = 8;
			return true;
		}
		return false;
	}

	/** 飞行逐 tick (sub_4967E4 case2/3 switch +8 L73463-73754)。触地后 +8=83 不再进支。 */
	function tickShootVariant() {
		if( variantAid < 171 || variantAid > 198 ) return;
		switch( variantAid ) {
			case 180:
				if( phase == 20 ) {
					savedVx = vx; savedVy = vy;
					ax = -Std.int(vx / 12); ay = -Std.int(vy / 12);
				} else if( phase == 30 ) {
					ax = Std.int(ax / 10); ay = Std.int(ay / 10);
					vz = Std.int(vz / 2); az = Std.int(az / 4);
				} else if( phase == 50 ) {
					ax = -Std.int(savedVx / 10); ay = -Std.int(savedVy / 10);
					az *= 4;
				} else if( phase == 61 ) {
					ax = ay = az = 0;
				}
			case 183:
				if( phase == 60 ) { vx = vy = vz = 0; ax = ay = az = 0; }
				else if( phase == 80 ) {
					if( track != null && !track.gone() ) {
						var dx = track.wx - x;
						vx = dx >= 0 ? 500 : -500;
						vy = 0;
					} else az = 30;
				}
			case 185:
				if( (phase & 1) == 0 && thrower != null ) {
					vx += thrower.velX;
					vy += thrower.velY;
				}
			case 189:
				dmg += dmgRamp;
				if( phase == 30 ) vz = 0;
			case 190:
				if( z < -24000 ) { vx = 0; ax = 0; az = 0; vz = 0; }
				if( upperHit == 1 && phase >= 40 ) { vz = 1200; upperHit = 2; }
			case 191:
				if( phase % 6 == 1 ) {
					var amp = 800 + Rnd.n(3) * 400;
					vz = (Rnd.n(2) == 0 ? amp : -amp);
				}
			case 192:
				if( phase == 1 ) vz = -600;
				az = (Std.int((phase - 1) / 8) % 2 == 0) ? 150 : -150;
				ax = (vx >= 0 ? 10 : -10) * ((Std.int((phase - 1) / 8) % 2 == 0) ? 1 : -1);
			case 193:
				var t = phase % 16;
				var tri = t < 8 ? t : 16 - t;
				splitOffY = (t < 8 ? tri : -tri) * 100;
			case 194:
				if( phase == 1 ) vy -= 600;
				ay = (Std.int((phase - 1) / 8) % 2 == 0) ? 150 : -150;
				ax = (vx >= 0 ? 10 : -10) * ((Std.int((phase - 1) / 8) % 2 == 0) ? 1 : -1);
			case 195:
				if( track != null && !track.gone() ) {
					var sdx = track.wx - x;
					var sdy = track.wy - y;
					if( sdx > 10 ) sdx = 10; else if( sdx < -10 ) sdx = -10;
					if( sdy > 10 ) sdy = 10; else if( sdy < -10 ) sdy = -10;
					x += sdx; y += sdy;
				}
			case 196:
				ax = Std.int(vx / 5);
				ay = Std.int(vy / 5);
				if( (phase % 32) == 16 ) { ax = -ax; ay = -ay; }
			case 197:
				if( thrower != null ) {
					vx = savedVx + thrower.velX;
					vy = savedVy + thrower.velY;
				}
			case 198:
				if( chaosLeft > 0 ) chaosLeft--;
				if( chaosLeft <= 0 ) {
					chaosLeft = 4 + Rnd.n(21);
					var dirS = dir == 0 ? -1 : 1;
					vx = (10 + Rnd.n(400)) * (Rnd.n(2) == 0 ? dirS : -dirS);
					vy = Rnd.n(201) - 100;
					vz = Rnd.n(401) - 200;
				}
			default:
		}
	}

	/** 逐 tick 物理/状态机 (sub_4914CC 状态搬运 + sub_4967E4 switch(+12) 73438; 战斗循环在角色命中扫描后调用) */
	public function update() {
		if( !active ) return;
		// +84 引信全局递减 (L73429-73433): 爆弾系不分状态每 tick −1 (手持/飞行/躺地/击飞同);
		// 归零 → C else 支写 +16=8 提交爆风态 (L74494-74501) — 复刻为即炸
		if( isBomb(wtype) && fuse > 0 ) { fuse--; if( fuse <= 0 ) { explode(); return; } }
		// C L74474-74476: parked slots only count as lost; the battle revives all slots together.
		if( state == LIE && x == -32000 && y == -24000 ) return;
		if( state != lastState ) {
			// 状态迁移: +156 清 0 后重入 (sub_4914CC L71284-71288) — 首个 tick 相位=1
			phase = 0;
			lastState = state;
		}
		// 类型帧块的 roll 状态机 (state2/3 共用, 每 tick 检查):
		// type2/13 roll==2 → 起跳 (L73786-73796: +172=1/+168=0/vz=−300/az30); type3 roll==3 → 起跳 (L73856-73867)
		if( state == FLY || state == ROLL ) {
			if( (wtype == 2 || wtype == 13) && roll == 2 ) {
				roll = 3; bounces = 0; thrown = true; hitOk = false;
				vx = 0; vz = -300; az = 30;
			} else if( wtype == 3 && roll == 3 ) {
				roll = 4; bounces = 0; thrown = true; hitOk = false;
				vx = 0; vy = 0; vz = -300; az = 30;
			}
			if( wtype == 12 && thrown && roll != 0 ) roll = 0; // 球被投出时滚动位强制清 (L74024-74025)
		}
		phase++;
		if( isFactoryBall && lostTimer > 0 ) {
			lostTimer--;
			vx = vy = vz = ax = ay = az = 0;
			blink = (lostTimer % 4 < 2);
			if( lostTimer <= 0 ) park();
			return;
		}
		if( state != HELD && state != RESPAWN && state != BOOM && !isFactoryBall ) {
			var inHazard = false;
			if( battle != null && battle.map != null ) {
				var xPx = Std.int(x / 100);
				var yPx = Std.int(y / 100);
				var g = battle.map.groundPx(xPx, yPx);
				var cell = battle.map.cellOf(xPx, yPx);
				var isPit = (g == StageMap.PIT) || (cell != null && (cell.terrainType == 7 || cell.terrainType == 10)) || (z > 3200);
				var isDamage = battle.map.damageFloorAt(xPx, yPx) != null;
				var outOfBounds = (x < -1000 || x > (battle.fieldWidth() + 10) * 100 || y < -1000 || y > (battle.fieldDepth() + 10) * 100);
				var inTrap = false;
				if( battle.stage != null && battle.stage.vm != null ) {
					for( obj in battle.stage.vm.objects ) {
						var box = obj.attackBox;
						if( box == null || box.damage <= 0 ) continue;
						var ox = Std.int(obj.x * 100); var oy = Std.int(obj.y * 100);
						if( y >= oy + box.z1 * 100 && y <= oy + box.z2 * 100 ) {
							var minX = ox + (box.x1 < box.x2 ? box.x1 : box.x2) * 100;
							var maxX = ox + (box.x1 > box.x2 ? box.x1 : box.x2) * 100;
							if( x >= minX - 800 && x <= maxX + 800 ) inTrap = true;
						}
					}
				}
				if( isPit || isDamage || outOfBounds || inTrap ) inHazard = true;
			}
			if( inHazard ) {
				hazardTimer++;
				if( hazardTimer >= 40 ) {
					blink = (hazardTimer % 4 < 2);
				}
				if( hazardTimer >= 100 ) {
					hazardTimer = 0;
					blink = false;
					toRespawn();
					return;
				}
			} else if( hazardTimer > 0 ) {
				hazardTimer = 0;
				blink = false;
			}
		} else {
			hazardTimer = 0;
		}
		var wasThrown = thrown;
		switch( state ) {
			case LIE:
				// state0 else 支 (L74460-74472): 每 tick 清全部速度/加速度/+168, +20 重写为姿势表姿势类 7 列 (躺地图按类型);
				// +22 不清 (type9/10 投掷落地的变体残量保留, 再拾时 L74523 清 0)
				vx = vy = vz = ax = ay = az = 0;
				frame = heldFrame(wtype, 7);
				if( isFactoryBall && lostTimer == 0 ) {
					lostTimer = 60;
					hitOk = false;
					thrown = false;
				}
				// 躺地武器无地面环境推力 — C state0 每 tick 清全部速度/加速度, 不读传送带/水流
				// (sub_495368 只读地面高+坡度; 坡滑是落地时 +120±3*(slope±1) 速度注入, 非位置推)
			case HELD:
				// case1 (L73440-73448): 每 tick 重算手部锚点 (+164 朝向随持有者) — 引信递减 (ぼんばーまん 0x8A 冻结)
				if( holder != null ) {
					dir = holder.facing > 0 ? 1 : 0;
					var cf = holder.sprite != null ? holder.sprite.frame() : null;
					var hx2 = cf != null ? cf.handX : 0;
					var hy2 = cf != null ? cf.handY : 0;
					x = holder.wx + (dir == 1 ? -hx2 : hx2) * 100;
					y = holder.wy;
					z = holder.wz + hy2 * 100;
				}
				// 引信走全局递减 (顶部 L490) — C 手持态无 0x8A 冻结支 (0x8A 仅作用于打击/落地 → +84=0 即炸)
			case RISE: // 172 もずおとし state4 L74199-74225: 升空钉 z、追目标, 计时后下砸
				if( z > -20000 ) z += vz; // vz 负值向上
				if( z < -20000 ) z = -20000;
				if( track != null && !track.gone() ) {
					x += Std.int((track.wx - x) / 4);
					y += Std.int((track.wy - y) / 4);
				}
				timer--;
				updateTypeFrame();
				if( timer <= 0 ) {
					state = FLY;
					vz = 1500; az = 30; vx = 0; vy = 0;
				}
			case FLY:
				if( roll == 1 || roll == 2 ) {
					groundRoll();
					return;
				}
				tickShootVariant();
				var originX = x;
				vx += ax; vy += ay;
				// x 扫掠先于 z 积分 (C sub_495368: 步进扫掠用移动前 +104, L73129-30 才 +128+=+152/+104+=+128):
				// 墙必反弹; (+172=1) 平地/坡格升 >2px 反弹, 越坡直通交落点判别 — 不依赖 groundZAt 的 −1 哨兵
				if( scanTerrainX(originX) ) return;
				x += vx; y += vy;
				if( isFactoryBall && specialShoot == 4 ) {
					// 30 ticks 周期地面二维正弦蛇行回旋: 15 ticks 换 ax, 30 ticks 换 ay
					if( phase > 0 && phase % 15 == 0 ) {
						if( Std.int(phase / 15) % 2 == 1 ) {
							ax = -ax;
						} else {
							ay = -ay;
						}
					}
					z = -1200;
					vz = 0;
					az = 0;
				} else {
					vz += az; z += vz;
				}
				updateTypeFrame();
				// 引信走全局递减 (顶部 L490) — FLY 支不另扣
				// 坑底 32px 下 → 出场瞬移 (L73131-73139); 落地 = 向下穿越地面平面
				// (L73142-73144: +104 > 地面线 且 +172; 平射弹 vz=0/az=0 永不触发, 直接飞越坑口)
				if( z >= 3200 ) { park(); return; }
				var g = battle.groundZAt(x, y);
				if( g >= 0 && thrown && vz >= 0 && -z <= g ) land(g);
				if( isFactoryBall ) {
					if( (vx > 0 && x > (battle.fieldWidth() + 20) * 100) || (vx < 0 && x < -2000) ) park();
				} else if( x < 0 || x > battle.fieldWidth() * 100 || y < 0 || y > battle.fieldDepth() * 100 ) {
					// 出场 → 停场 (C L73131-73141: x=−32000 躺地计入丢失; 全槽丢失才整批重生)
					park();
				}
			case ROLL:
				// state3 与 state2 共用 sub_495368 + 类型帧块 (L73457-73459) — 行为同贴地滚
				groundRoll();
				if( state == ROLL && roll == 0 && vx == 0 && vy == 0 && !thrown ) {
					// 掉落残位 (roll=0 零速) 收停为躺地
					state = LIE;
					hitOk = false;
				}
			case KNOCK:
				// state7 被打飞滑行 (sub_494257 a2=1 入场; case7 块 L74316 — 块首即 sub_495368
				// 步进扫掠, 与 state2/3 同段: 墙/升坎阻挡 → 回退格缘 + sub_494754 state7 支 vx=-vx 等速折返)
				var originX = x;
				x += vx; y += vy;
				if( scanTerrainX(originX) ) return;
				vz += az; z += vz;
				knockFrame();
				if( wtype == 10 && phase % 4 == 0 ) variant = (variant + 1) % 4;
				hitOk = true; // L74319: 保持攻击判定开启
				if( phase == 12 ) {
					// 滑行 12 tick 后解除攻击者免伤 (L74315-74381)
					for( i in 0...hitReg.length ) hitReg[i] = false;
					thrower = null;
				}
				var gp = gpAt(x, y);
				if( gp == StageMap.PIT ) { state = LIE; hitOk = false; return; } // 触坑即刻躺地 (L72962-72970)
				if( gp != StageMap.WALL ) {
					var gk = gp * 100;
					if( thrown && vz >= 0 && -z <= gk ) {
						// 空中挑空上抛后触地全停吸附 (L72962-72970)
						z = -gk;
						vx = vy = vz = ax = ay = az = 0;
						state = LIE;
						hitOk = false;
						thrown = false;
						return;
					}
					if( !thrown ) {
						if( gk + z <= -800 ) { // 崖缘: 新格地面低于武器 ≥8px → 转抛坠落 (L73322-27, 与 groundRoll 同式)
							thrown = true;
							az = 30;
							bounces = 0;
						} else {
							// 贴地滑行保持地面高度
							z = -gk;
							vz = az = 0;
							// 摩擦 (L74317-51): type10 无相位门 ×85%; 其余 phase>8 门 (type13 95%, 余 90%)
							if( wtype == 10 || phase > 8 ) {
								var dec = wtype == 10 ? 85 : (wtype == 13 ? 95 : 90);
								vx = Std.int(vx * dec / 100);
								var stop = wtype == 13 ? 10 : 50;
								if( vx <= stop && vx >= -stop ) { // type13 |vx|<10, 其余 <50 停转 (L74322-32)
									vx = 0;
									state = LIE;
									hitOk = false;
									thrown = false;
								}
							}
						}
					}
				}
				if( isFactoryBall ) {
					if( (vx > 0 && x > (battle.fieldWidth() + 20) * 100) || (vx < 0 && x < -2000) ) park();
				} else if( x < 0 || x > battle.fieldWidth() * 100 || y < 0 || y > battle.fieldDepth() * 100 ) {
					park();
				}
			case HOVER: // AID94 吸附悬浮 (sub_4967E4 case5 L74227-74264): 不跟 owner x/y — 原地垂直升起+bob
				var ow = holder;
				if( ow == null || (ow.actionId != kd.fighter.Aids.YAMADA_FLASH && ow.actionId != kd.fighter.Aids.YAMADA_STRIKE) ) {
					// owner 离态/离场 → mode2 自释放 (L74262): 原地失速坠落, +172 残留仍可空中被接
					state = FLY;
					lastState = FLY;
					phase = 0;
					roll = 255;    // +76=255
					az = 30;       // +152=30 恢复重力
					hitOk = false; // +168=0 无伤害
					bounces = 0;
				} else {
					// +156 相位基准: 顶层 L510 已 phase++ — case 内见 phase=1 即 C +156==0 首 tick
					if( phase == 1 ) roll = 25 + Rnd.n(10); // +76 = rand%10+25 升起时长
					thrown = true; // +172=1 (悬浮全程保持投出体属性)
					if( phase <= roll ) vz = -150;               // +156<+76: 升起 ~1.5px/t
					else if( phase == roll + 1 ) vz = -70;       // +156==+76: 到顶单次减速
					else az = (Std.int((phase - 1 - roll) / 30) % 2) != 0 ? -5 : 5; // +156>+76: 30t 周期 ±5 bob
					vz += az;
					z += vz;
					frame = heldFrame(wtype, 7); // +20 = 躺地姿势表 (无专门悬浮帧)
				}
			case RESPAWN:
				timer--;
				blink = false;
				if( timer <= 0 ) {
					var rolledType = rollType();
					if( rolledType < 0 ) {
						// C L74277/L74305-74310: 空抽恢复躺地场外槽，不删除也不落下。
						wtype = 0;
						park();
						return;
					}
					var cell = battle.randomGroundCell();
					wtype = rolledType;
					power = rollPower(wtype);
					x = cell.x; y = cell.y;
					z = -battle.groundZAt(x, y) - 24000;
					vx = vy = vz = 0; ax = ay = 0; az = 30;
					state = FLY;
					hitOk = false; // +168 不置 (L74281-74302) → 天降不参与命中/接击
					thrown = true; // +172=1: 落地走弹跳链, 与开局贴地躺地分流
					roll = 0; // 天降须清滚动位 — 残留 roll=1 会被 FLY→groundRoll 重路由当场贴地瞬移
					fuse = -1; // C L74284: 重生槽 +84=-1 未装 — 天降爆弾需投掷才武装
					blink = false;
				}
			case BOOM:
				timer++;
				blink = false;
				variant = 0;
				// 帧序列 (L74397 区): <8 → 153+(tick/2)%4; 8..9 → 155; 10..11 → 154
				frame = timer < 8 ? 153 + Std.int(timer / 2) % 4 : (timer < 10 ? 155 : 154);
				if( timer >= 12 ) {
					// 爆风终了 (L74383-74395): +20=0/+176=1/停场(−32000,−24000)/速度清/+16=0 —
					// 槽保持 active 计入 lost, 全灭时整批重生 (updateWeapons); 旧 active=false 永失
					park();
					frame = 0;
					blink = true;
				}
			default:
		}
		// 炸弹引信 / +71 (sub_4914CC L71290-71324; 绘制 sub_490D23 L71118 消费)
		if( wtype == 11 ) {
			if( state == LIE ) {
				if( fuse > 0 ) {
					if( fuse >= 60 ) {
						if( fuse >= 180 )
							variant = Std.int(fuse / 3) % 2;
						else
							variant = Std.int(fuse / 3) % 2 + 2;
					} else {
						variant = Std.int(fuse / 3) % 2 + 4;
					}
				} else {
					variant = 0;
				}
			}
		} else if( wtype == 13 ) {
			// +71 = 2*cond: 实心橙, 非加白 (L71311-71323)
			if( fuse > 0 && state != BOOM && state != RESPAWN ) {
				if( fuse >= 60 ) {
					var period = Std.int(fuse / 60) + 2;
					flashKind = (fuse % period) <= 1 ? 2 : 0;
				} else {
					flashKind = (fuse % 2) != 0 ? 2 : 0;
				}
			} else {
				flashKind = 0;
			}
		} else if( shootFlash && (state == FLY || state == RISE) ) {
			flashKind = 1; // +71=1: 绘制按全局 tick (frame>>1)%4 循环橙
		} else if( !(isFactoryBall && (state == FLY || state == ROLL)) ) {
			flashKind = 0;
		}
		updateDrawOmit(wasThrown || thrown);
	}

	inline function updateDrawOmit(allowSplash:Bool = false) {
		var prevOmit = drawOmit;
		if( state == HELD || state == BOOM || battle == null || battle.map == null ) {
			drawOmit = 0;
			return;
		}
		var xPx = Std.int(x / 100);
		var yPx = Std.int(y / 100);
		var cell = battle.map.cellOf(xPx, yPx);
		if( cell != null && (cell.terrainType == 11 || cell.terrainType == 12 || cell.drawOmit > 0) ) {
			var gz = gpAt(x, y);
			if( (cell.flags & 1) != 0 && !StageMap.isPitCell(cell) && !StageMap.isWallCell(cell) ) {
				gz = cell.height * 4;
			}
			if( gz != kd.stage.StageMap.WALL && gz != kd.stage.StageMap.PIT ) {
				var heightAbove = Std.int((-z - gz * 100) / 100);
				if( heightAbove < 0 ) heightAbove = 0;
				var baseOmit = cell.drawOmit > 0 ? cell.drawOmit : 8;
				var omit = baseOmit - heightAbove;
				drawOmit = omit > 0 ? omit : 0;
				if( allowSplash && prevOmit <= 0 && drawOmit > 0 && cell.terrainType == 11 ) {
					kd.res.SoundBank.playSe("SplashDown");
					battle.pushFx({ owner: null, type: 20, age: -1, x: xPx, y: battle.map.surfaceWorldY(xPx, yPx, gz), param: 0 });
				}
			} else {
				drawOmit = 0;
			}
		} else {
			drawOmit = 0;
		}
	}

	/** 原始地面高 (px, 相对舞台底面; StageMap.PIT/WALL 哨兵原样返回 — sub_486633 同构, 武器地形判定需区分墙/坑) */
	function gpAt(worldX:Int, worldY:Int):Int {
		return battle.map != null ? battle.map.groundPx(Std.int(worldX / 100), Std.int(worldY / 100)) : 0;
	}

	/** 格坡度码门 (sub_4868C1 → sub_425FD0 = 格 byte9; 墙/坑/界外为 0) */
	function slopeAt(worldX:Int, worldY:Int):Bool {
		var c = battle.map != null ? battle.map.cellOf(Std.int(worldX / 100), Std.int(worldY / 100)) : null;
		return c != null && c.slope > 0 && c.slope <= 6;
	}

	/**
	 * x 轴步进扫掠 (C sub_495368 L73000-73145, state2/3 共用; 原版只扫 x 轴, y 恒定)。
	 * 进支 (L73013-15) = 墙哨兵 || (!v24||+172) && 升>2px || v24&&!+172 && 升>8px (v24 = 当前或前扫格是坡)。
	 * 进支后 (L73017): v49 = (!+172 || !v24) → 1: 拉回最后可通过格 x=阻挡格近边∓1px + sub_494754 反弹
	 * (贴地另吸 z); v49=0 仅「+172=1 且前格是坡」= 飞行越坡 → 直通目的地, 落点纵向判别交调用方。
	 * 返回 true = 本 tick 已处理 (反弹), 调用方终止。
	 */
	function scanTerrainX(originX:Int):Bool {
		var dx = vx;
		if( dx == 0 ) return false;
		// C 8px 定步: 向上取整保证每步 ≤8px — 向下取整时 |dx|∈(8,16)px 单步跳过中间格穿墙
		var steps = Std.int(Math.ceil((dx > 0 ? dx : -dx) / 800));
		if( steps < 1 ) steps = 1;
		var stepX = Std.int(dx / steps);
		for( i in 1...steps + 1 ) {
			var sx = originX + stepX * i;
			// 图外 = 开阔 (C 侧武器可飞出场外 park, 边缘非墙 — StageMap.groundPx 对图外返回 WALL 哨兵
			// 是给斗士位移阻挡用的, 武器扫掠必须越过); 数据内真实墙格才进反弹支
			if( battle.map != null && battle.map.cellOf(Std.int(sx / 100), Std.int(y / 100)) == null ) continue;
			var gp = gpAt(sx, y);
			if( gp == StageMap.PIT ) continue; // 坑: 扫掠不触发 (离檐支 L73322 处理)
			var prevX = i == 1 ? originX : originX + stepX * (i - 1);
			var slope = slopeAt(prevX, y) || slopeAt(sx, y); // v24 = 当前或前扫格
			var rise = gp * 100 + z; // 地面 − 武器高度
			if( gp == StageMap.WALL || (!slope || thrown) && rise > 200 || slope && !thrown && rise > 800 ) {
				if( !thrown || !slope ) { // v49=1: 拉回阻挡格近边 ∓1px (L73086 v33=v37−v12, 格缘对齐防卡墙格内) + 反弹
					var b = Std.int(sx / 800) * 800; // 阻挡格左缘 (800 z-units = 8px 格宽)
					x = dx > 0 ? b - 100 : b + 900;
					if( !thrown ) {
						var g2 = gpAt(x, y);
						if( g2 != StageMap.PIT && g2 != StageMap.WALL ) z = -g2 * 100;
					}
					if( state == KNOCK ) vx = -vx; // sub_494754 state7 支 (L72504-08): +120 全反即返 — 无减半/钳幅/类型尾
					else knockBounce();
					return true;
				}
				return false; // v49=0: 越坡直通 (x 已在目的地)
			}
		}
		return false;
	}

	/**
	 * 贴地滚/摆/离檐坠落 (C state2/3 共用: sub_495368 每 tick + sub_4967E4 类型帧块 L73756-74197)。
	 * 结构 = x 扫掠 (scanTerrainX) → 离檐/坑坠落 (L73322: 高于新格地面 ≥800 && !+172 → +172=1/az30/+180=0;
	 * L73131-73139: 基准面下 32px → park) → 贴地吸附/空中积分触地 → 分型摩擦。
	 * 摩擦门 v57 = 格坡度码 (L73461) — 平地格门开; 仅 type2/13、type3、type12 受 v57 豁免,
	 * type8/9/10 只看 !+172 (坡上照常减速, 2026-09 核准); type0/1/4/5/6/7/11 无摩擦
	 * (但停止组不经持续滚动 — land() 弹3 直接躺地, 见 land)。
	 */
	function groundRoll() {
		// 引信走全局递减 (update 顶部) — 贴地滚不另扣 (−20 是 land 触地支)
		var originX = x;
		x += vx; y += vy;
		updateTypeFrame();
		if( scanTerrainX(originX) ) return;
		var gp = gpAt(x, y);
		if( !thrown && (gp == StageMap.PIT || gp * 100 + z <= -800) ) {
			// 离檐/滚入坑 → 转坠落 (L73322; 坑格地面 −1020 远超 800 必触发)
			thrown = true;
			az = 30;
			bounces = 0; // +180=0 (L73322)
		}
		if( thrown ) {
			// 空中段 (离檐坠落/越坡直通): z 积分不吸地; 基准面下 32px → 出场 (坑底, L73131-73139)
			vz += az;
			z += vz;
			if( z >= 3200 ) { park(); return; }
			// 触地 (向下穿越 L73142-73144 + L73099 穿透支): vx/2、vy 反向减半、az30 → 落地链吸 z
			if( gp != StageMap.PIT && gp != StageMap.WALL && vz >= 0 && gp * 100 + z >= 0 ) {
				vx = Std.int(vx / 2);
				vy = Std.int(-vy / 2);
				az = 30;
				land(gp * 100);
				return;
			}
		} else if( gp != StageMap.PIT && gp != StageMap.WALL ) {
			z = -gp * 100; // 贴地吸附 (坡面逐 tick 跟随 L73073-76 + 平地小坎 |Δz|≤800 L73338-41)
		}
		var cell = battle.map != null ? battle.map.cellOf(Std.int(x / 100), Std.int(y / 100)) : null;
		var slope0 = cell == null || cell.slope == 0; // v57==0 门 (平地); 坡格任其滚下坡
		if( slope0 ) switch( wtype ) {
			case 2, 13: // 滚 (+76==1) 相位>160 → ×95%; 停 → roll=2 (下 tick 2→3 起跳 → 触地全停) (L73772-73796)
				if( roll == 1 && phase > 160 ) {
					vx = Std.int(vx * 95 / 100);
					vy = Std.int(vy * 95 / 100);
					if( vx == 0 && vy == 0 && !thrown ) roll = 2;
				}
			case 3: // 轮胎: 相位>160 ×95% → 停转 roll=2(phase=160) 原地摆动 → 相位>212 躺地 (L73811-73851)
				if( roll == 1 && phase > 160 ) {
					vx = Std.int(vx * 95 / 100);
					vy = Std.int(vy * 95 / 100);
					if( vx == 0 && vy == 0 && !thrown ) {
						roll = 2; phase = 160;
					}
				}
				if( roll == 2 && phase > 212 ) {
					vx = vy = vz = az = 0;
					state = LIE; hitOk = false; thrown = false;
				}
			case 8, 9: // 木箱/ゴミ箱 贴地滑 ×95%/tick (!+172), |vx||vy|≤50 → 全停躺地 (L73897-73934)
				if( !thrown ) {
					vx = Std.int(vx * 95 / 100);
					vy = Std.int(vy * 95 / 100);
					if( vx <= 50 && vx >= -50 && vy <= 50 && vy >= -50 ) {
						vx = vy = 0; state = LIE; hitOk = false; thrown = false;
					}
				}
			case 10: // 岩 ×90% (L73976-74014)
				if( !thrown ) {
					vx = Std.int(vx * 90 / 100);
					vy = Std.int(vy * 90 / 100);
					if( vx <= 50 && vx >= -50 && vy <= 50 && vy >= -50 ) {
						vx = vy = 0; state = LIE; hitOk = false; thrown = false;
					}
				}
			case 12: // 球贴地滚 ×98%, 双 0 → 躺地 (L74161-74182)
				if( roll == 1 ) {
					vx = Std.int(vx * 98 / 100);
					vy = Std.int(vy * 98 / 100);
					if( isFactoryBall && Math.abs(vx) < 50 && !thrown ) {
						vx = vy = 0; state = LIE; hitOk = false; thrown = false;
						if( lostTimer == 0 ) lostTimer = 60;
					} else if( vx == 0 && vy == 0 && !thrown ) {
						vx = vy = 0; state = LIE; hitOk = false; thrown = false;
					}
				}
			default: // type0/1/4/5/6/7/11: 类型帧块无摩擦 — 滑行至撞墙/出场/坑 (弹3 已直接躺地, 见 land)
		}
		if( x < 0 || x > battle.fieldWidth() * 100 || y < 0 || y > battle.fieldDepth() * 100 ) park();
	}

	/**
	 * 反弹/打飞公共体 (sub_494754 L72492-72592): |vx||vy| 钳 500 → vx 反向减半、vy/vz 减半、ax=ay=0、
	 * +168=0、+180=0、(+172 则 az=30), 类型尾 roll 映射: type2 0→3/1→2、type3 0→4/1→3、type12 清引信位。
	 * type2/13 roll=2 与 type3 roll=3 会在下 tick 经 update() 顶部的 roll 状态机起跳 (vz=−300) → 触地链全停。
	 */
	public function knockBounce() {
		var cvx = vx > 500 ? 500 : (vx < -500 ? -500 : vx);
		var cvy = vy > 500 ? 500 : (vy < -500 ? -500 : vy);
		vx = -Std.int(cvx / 2);
		vy = Std.int(cvy / 2);
		vz = Std.int(vz / 2);
		ax = ay = 0;
		hitOk = false;
		bounces = 0;
		if( thrown ) az = 30;
		switch( wtype ) {
			case 2, 13: roll = roll == 1 ? 2 : 3;
			case 3: roll = roll == 1 ? 3 : 4;
			case 12: // 球: 清 +68/+71 后返回 (L72586-72590), roll 保持继续滚
			default:
		}
	}

	/**
	 * 被攻击打飞 (sub_494257 a2=1, L72323-72485; 攻击命中武器 k==1 支 sub_448750 L40501-40659 调用):
	 * state=7、伤害归属攻方、vx = 10×伤害 钳 [100,2000] (方向 = 攻方相 positions)、vy=0、
	 * +192 = 威力词/5 + 伤害; 挑空属性(5)改上抛 vz=−2vx/3/az30/vx÷5 (type10/13 再 ×2/3), 否则水平击飞。
	 * SE: type8→Hit06 / type9→Hit07 / type10·13→Down01 (dword_4B9ABC/4B9AC0/4B9A14, L72391-72406)。
	 */
	public function knocked(by:Fighter, dmgVal:Int, dirS:Int, lofted:Bool) {
		state = KNOCK;
		thrower = by;
		hitOk = true; // C +168=1: 激活对敌攻击判定 (L74319)
		thrown = lofted;
		blink = false;
		bounces = 0;
		phase = 0;
		dir = dirS;
		kType = 5; // C +195=5: 纵深容差
		hitType = 0; // C +194=0: 打飞滑行命中属性恒为 0 (普通轻受击, 不击飞)
		for( i in 0...hitReg.length ) hitReg[i] = false;
		var v = 10 * dmgVal;
		if( v < 100 ) v = 100;
		if( v > 2000 ) v = 2000;
		vx = v * dirS;
		vy = 0;
		dmg = Std.int(power / 5) + dmgVal;
		if( lofted ) {
			vz = -Std.int(v * 2 / 3);
			az = 30;
			vx = Std.int(vx / 5);
			if( wtype == 10 || wtype == 13 ) {
				vz = Std.int(vz * 2 / 3);
				vx = Std.int(vx * 2 / 3);
			}
		} else {
			vz = 0;
			az = 0; // 水平击飞
		}
		if( wtype == 10 ) variant = (variant + 1) % 4; // C L72377-72380: 躲避球被击旋转变体
		if( wtype == 13 ) {
			vx = Std.int(vx / 2); // C L72383: 大炸弹被打飞额外速度减半
			if( fuse > 0 ) { fuse -= 60; if( fuse < 0 ) fuse = 0; } // 引信 −60 钳 0 (L72384-72389)
		}
		// 爆弾二段引信支 (L72462-72479, KNOCK 提交后): 击者持 0x8A → +84=0 即炸; 否则再 −60 钳 0
		if( isBomb(wtype) ) {
			if( by.hasSkill(0x8A) ) fuse = 0;
			else if( fuse > 0 ) { fuse -= 60; if( fuse < 0 ) fuse = 0; }
			if( fuse == 0 ) { explode(); return; }
		}
		knockFrame();
		var se = switch( wtype ) {
			case 8: "Hit06";
			case 9: "Hit07";
			case 10, 13: "Down01";
			default: null;
		};
		if( se != null ) kd.res.SoundBank.playSe(se);
	}

	/** state7 帧 (case7 L74357-74377): 仅 type8/9/10/13 有专帧 (73/88/103/184), 其余类型帧保持 */
	function knockFrame() {
		switch( wtype ) {
			case 8: frame = 73; variant = 0;
			case 9: frame = 88; variant = 0;
			case 10: frame = 103; variant = 0;
			case 13: frame = 184; variant = 0;
			default:
		}
	}

	/**
	 * 躺地 state0 走 if 的 else 支 (L74460-74494) 每 tick 查姿势类 7 列 — 见 update() LIE case。
	 * type9/10 帧基固定、变体写 +22 (绘制帧 = +20+(s8)+22); 其余类型直写 +20 (+22 恒 0)。
	 * type12 按 +8 掷出变体的特例支 (173/184/185/0xBA/0xC1/0xC5/0xC6, L74030-74152) 近似取默认。
	 */
	function updateTypeFrame() {
		switch( wtype ) {
			case 0: // 木刀 翻滚 14/15 (L74190-74196)
				frame = Std.int((Std.int((phase - 1) / 4) % 8 + 1) / 2) % 2 + 14;
				if( (phase - 1) % 8 == 0 ) dir = dir == 1 ? 0 : 1;
				variant = 0;
			case 1: frame = 16; variant = 0; // メリケン (L73761)
			case 2: frame = 20; variant = 0; // まいぼうる (L73766)
			case 13: frame = 184; variant = 0; // 大爆弾 (L73769)
			case 3: // タイヤ 自旋 (L73801/73806-73809): dir 随 vx; +80 累加 |v|×1.5 ≥4000 归 0; +76=2 原地摆动 31..34
				dir = vx > 0 ? 1 : 0;
				if( roll == 2 ) { // 摆动: 步长 phase<184→6 / <200→4 / 其余→3 (L73831-73840)
					var step = phase < 184 ? 6 : (phase < 200 ? 4 : 3);
					var wi = Std.int(phase / step) % 4;
					frame = wi >= 3 ? 32 : wi + 31;
					variant = 0;
					return;
				}
				spin += Std.int((Math.abs(vx) + Math.abs(vy)) * 3 / 2);
				if( spin >= 4000 ) spin = 0;
				frame = Std.int(spin / 1000) + 27;
				variant = 0;
			case 4: frame = Std.int(phase / 2) % 8 + 40; variant = 0; // 鉄アレイ (L73871)
			case 5: frame = Std.int(phase / 4) % 3 + 54; variant = 0; // チェーン (L73881)
			case 6: // 鉄パイプ 63/64 (L73885-73891)
				frame = Std.int((Std.int((phase - 1) / 4) % 8 + 1) / 2) % 2 + 63;
				if( (phase - 1) % 8 == 0 ) dir = dir == 1 ? 0 : 1;
				variant = 0;
			case 7: frame = 68; variant = 0; // 石 (L73894)
			case 8: frame = Std.int(phase / 8) % 6 + 74; variant = 0; // 木箱 (L73899)
			case 9: frame = 92; variant = Std.int(phase / 10) % 4; // ゴミ箱 (L73937-73938, 40tick 一循环)
			case 10: frame = 107; variant = Std.int(phase / 4) % 4; // 岩 (L73977-73978, 16tick 一循环)
			case 11: frame = 6 * (Std.int(phase / 4) % 4) + 129; variant = 0; // 爆弾 点火闪烁 (L74017)
			case 12: // 球 (L74026/74154/74167-74170): dir 随 vx; 滚动(+76==1)自旋帧, 其余默认支
				dir = vx > 0 ? 1 : 0;
				if( isFactoryBall && specialShoot > 0 ) {
					switch( specialShoot ) {
						case 2: // 贯通球: 隔帧实心橙
							flashKind = (Std.int(phase / 4) % 2 == 1) ? 2 : 0;
							frame = 165 + (Std.int(phase / 4) % 3);
						case 3: // 坚果球
							flashKind = (Std.int(phase / 3) % 2 == 1) ? 2 : 0;
							frame = 165 + (Std.int(phase / 4) % 4);
						case 4: // 圆环波浪球
							flashKind = (Std.int(phase / 4) % 3 == 0) ? 2 : 0;
							frame = 165 + (Std.int(phase / 2) % 4);
						case 5: // 压缩球
							flashKind = (Std.int(phase / 2) % 2 == 1) ? 2 : 0;
							frame = 165 + (Std.int(phase / 4) % 4);
						default:
							flashKind = 0;
							frame = Std.int(phase / 4) % 8 + 165;
					}
				} else if( roll == 1 ) {
					spin += Std.int((Math.abs(vx) + Math.abs(vy)) * 3 / 2);
					if( spin >= 4000 ) spin = 0;
					frame = Std.int(spin / 500) + 165;
				} else {
					switch( variantAid ) {
						case 173: frame = 174;
						case 184:
							frame = phase < 2 ? 176 : (phase < 4 ? 177 : 175);
						case 185: frame = 178 + Std.int(phase / 5) % 2;
						case 186: frame = 178;
						case 193:
							var t193 = phase % 16;
							if( t193 < 2 ) frame = 165 + Std.int(phase / 4) % 8;
							else if( t193 < 4 || t193 >= 14 ) frame = 185;
							else frame = 175;
						case 197:
							frame = switch( Std.int(phase / 4) % 3 ) { case 0: 175; case 1: 165; default: 177; };
						case 198:
							if( phase % 3 == 2 ) {
								frame = switch( Rnd.n(6) ) {
									case 1: 174; case 2: 175; case 3: 176; case 4: 178; case 5: 185; default: 165;
								};
							} else if( frame < 165 ) frame = 165;
						default:
							frame = Std.int(phase / 4) % 8 + 165;
					}
				}
				variant = 0;
		}
	}

	/**
	 * 触地 (C sub_495368 L73146-73353 逐类型): 公共 = 弹跳音 + z 吸附 + ax=ay=0 + type11/13 引信 −20 (每次触地);
	 * 弹跳计数 +180 先比较后 ++。分类型:
	 *   0,1,4,5,6,11 停止组: 弹1 vx×75%/vy÷2/vz=−250/az30, 弹2 vz=−200 弧 (+172 仍 1), 弹3 直接躺地 (L73257-61);
	 *   7 石: 首触 count 跳 2 → −200 弧 (L73290-94), 第 2 次触地直接躺地;
	 *   2,3,13: 弹1 −250/弹2 −200/弹3 已有 +76 或 vx==0 → 躺地, 否则 +76=1 留 state2;
	 *   8,9: 弹1 vx×90%/vy×75%/vz=−250, 之后贴地滑 ×95% |v|≤50 停;  10 岩: 触地即滑 ×90%;
	 *   12 球: 每触 +168=0 + 矢量反射 (a2=0 恒等近似: |vz|≥0.3px → vz 取反×0.85/vx,vy×0.85, 否则转滚)。
	 */
	function land(g:Int) {
		z = -g;
		// 触地写 +8=83, シュート逐 tick 特效结束 (docs §14.3)
		if( variantAid >= 171 && variantAid <= 198 ) {
			variantAid = 83;
			snapAid = 83;
			shootFlash = false;
			splitOffY = 0;
		}
		kd.res.SoundBank.playSe(switch( wtype ) {
			case 0: "Bound01";
			case 1, 5, 7, 11: "Bound02";
			case 2, 4, 13: "Bound03";
			case 3: "Bound04";
			case 6: "Bound05";
			case 8, 9, 10: "Down01";
			default: "Bound02";
		});
		ax = ay = 0; // 触地清水平加速度 (L73195-73197)
		// 引信触地 (L73182-73193): 最后触者 (+56=thrower) 持 0x8A → +84=0 即炸; 否则 −20 钳 0
		if( isBomb(wtype) && fuse > 0 ) {
			if( thrower != null && thrower.hasSkill(0x8A) ) fuse = 0;
			else fuse -= 20;
			if( fuse < 0 ) fuse = 0;
			if( fuse == 0 ) { explode(); return; }
		}
		switch( wtype ) {
			case 0, 1, 4, 5, 6, 11:
				if( bounces == 0 ) {
					vx = Std.int(vx * 75 / 100);
					vy = Std.int(vy / 2);
					vz = -250; az = 30; // 弹1 (L73287-73319)
				} else if( bounces == 1 ) {
					vz = -200; az = 30; // 弹2 = −200 抛物弧 (+172 仍 1, L73309-16)
				} else {
					// 弹3: 停止组直接躺地, 不经持续 state2/3 滚动 (L73252 停组支 L73257-61: 速度/重力全清 +16=0)
					state = LIE;
					vx = vy = vz = ax = ay = az = 0;
					thrown = false;
					hitOk = false;
				}
			case 7: // 石: 首触 count 跳 2 → −200 弧 (L73290-94), 第 2 次触地直接躺地 (L73257-61)
				if( bounces == 0 ) {
					vz = -200; az = 30;
				} else {
					state = LIE;
					vx = vy = vz = ax = ay = az = 0;
					thrown = false;
					hitOk = false;
				}
			case 2, 3, 13: // 弹1/弹2 同通用式; 弹3: 已有 +76 或 vx==0 → 躺地, 否则 +76=1 留 state2 (L73263-78)
				if( bounces < 2 ) {
					vz = bounces == 0 ? -250 : -200;
					az = 30;
				} else if( roll != 0 || vx == 0 ) {
					// 掉落 type2/3 预置 +76=3/4, 或无水平速 → 不转持续滚
					state = LIE;
					vx = vy = vz = ax = ay = az = 0;
					thrown = false;
					hitOk = false;
				} else {
					// 留当前 state2, 切 ROLL 会清 phase → 160 tick 无摩擦长滚 (永滚根因)
					roll = 1;
					vz = az = 0;
					thrown = false;
				}
			case 8, 9: // 弹1 vx×90%/vy×75%/vz=−250; 之后保 vx 贴地滑 (L73280-73308)
				if( bounces == 0 ) {
					vx = Std.int(vx * 90 / 100);
					vy = Std.int(vy * 75 / 100);
					vz = -250; az = 30;
				} else {
					roll = 1;
					vz = az = 0;
					thrown = false;
				}
			case 10: // 岩: 永不弹跳, 触地即滑 (L73250/73282-73285)
				roll = 1;
				vz = az = 0;
				thrown = false;
			case 12: // 球矢量反射 (L73198-73249; a2=0 恒等反射近似): 反弹分量 ≥0.3px → 弹起, 否则转滚
				hitOk = false; // 每触 +168=0
				if( isFactoryBall && bounces >= 2 ) {
					lostTimer = 60;
					state = LIE;
					hitOk = false;
					thrown = false;
					vx = vy = vz = ax = ay = az = 0;
					bounces++;
					return;
				}
				var ivz = vz != 0 ? vz : Std.int(Math.abs(vx)); // vz==0 45° 兜底 (L73206-73213)
				if( Math.abs(ivz) >= 30 ) {
					vx = Std.int(vx * 85 / 100);
					vy = Std.int(vy * 85 / 100);
					vz = -Std.int(ivz * 85 / 100);
					az = 30;
					thrown = true;
				} else {
					roll = 1;
					vz = az = 0;
					thrown = false;
				}
		}
		bounces++;
	}

	/** 出场停场 (C L73131-73141: x=−32000,y=−24000 躺地, 计入丢失; 全槽丢失才整批重生 sub_49507B) */
	function park() {
		x = -32000; y = -24000; z = 0;
		vx = vy = vz = ax = ay = az = 0;
		state = LIE;
		thrown = false;
		hitOk = false;
		roll = 0;
		blink = false;
		flashKind = 0;
		shootFlash = false;
		splitOffY = 0;
		if( isFactoryBall ) {
			active = false;
			if( battle != null ) battle.weapons.remove(this);
		}
	}

	/** 爆炸 (state8 入口, sub_4967E4 case 8 74383-74455): 无专属范围 — 复用通用命中矩形管线,
	 * 伤害 = +192 直读 (不除防御), 倒地者免疫, 命中位图重置 (每人可再被炸一次), 12 tick 后消失。 */
	public function explode() {
		state = BOOM;
		timer = 0;
		phase = 0;
		flashKind = 0;
		variant = 0; // 爆炸动画帧 153..156, 重置引信变体防偏位至 157..160 躲避球
		if( holder != null ) { // 手中引爆 (C 提交支 L74498-74500: +12==1 && +56 → sub_41F6DE 脱手)
			holder.heldWeapon = null;
			holder.holdWeapon = false;
			holder = null;
		}
		thrower = null; // C L74400: 爆风首 tick +56=0 — 爆风无归属
		// +192 = (max(+80,300)−300)/10 + +190/8 (L74401-74403) — +80 是武装时快照 (fuseSnap), 非残量引信;
		// 残量打到 0 的爆弾仍按原始引信计伤; 爆风中 +84 每 tick 重写 -1 (L74419) → 下次投掷重新武装
		var base80 = fuseSnap > 300 ? fuseSnap : 300;
		dmg = Std.int((base80 - 300) / 10 + power / 8);
		fuse = -1;
		kType = (wtype == 13 ? 24 : 16); // 爆炸: type11=16, type13=16+8=24 (C L74404-74406)
		hitType = 3; // 爆炸: 抛物线击飞 (LAUNCH_ARC)
		hitOk = true;
		thrown = false;
		for( i in 0...hitReg.length ) hitReg[i] = false;
		kd.res.SoundBank.playSe(wtype == 11 ? "Explosion02" : "Explosion01");
	}

	public function toRespawn() {
		state = RESPAWN;
		timer = 50 + Rnd.n(30); // 约 0.8 ~ 1.3 秒后天降新武器
		vx = vy = vz = ax = ay = az = 0;
		blink = false;
		variant = 0;
		hazardTimer = 0;
		x = -32000; y = -24000;
	}
}
