package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/**
 * 场上武器/投掷物实体 (对应 KD.exe manager+7524 数组, 每槽 196B; 2026-09 逆向
 * sub_4914CC 战斗循环每 tick / sub_49507B 状态机 / sub_4917E7 投掷生成 / sub_4950AF 威力词)。
 *
 * 状态机 (+12): 0=躺地待拾 1=被持 2=飞行 3=滚动 5=悬浮(AID94 吸附) 6=重生过渡 8=爆炸(12 tick 后消失)。
 * 无耐久/损坏; type11(爆弾)/13(大爆弾) 引信 +84 到 0 → 爆炸。全部消失 → 全槽重生 (rand 100..159 tick)。
 * 坐标 ×100 定点, z 负值向上 (与 Fighter.wx/wy/wz 同系)。绘制由 BattleScene 按 WeaponCG/WeaponTP 合成。
 */
class WeaponEnt {
	public static inline var LIE = 0;
	public static inline var HELD = 1;
	public static inline var FLY = 2;
	public static inline var ROLL = 3;
	public static inline var HOVER = 5;
	public static inline var RESPAWN = 6;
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
	public var fuse:Int = 0;                 // +84 引信 (type11/13)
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
	public var power:Int = 200;              // +190 威力词 (sub_4950AF 按类型随机, ×100)
	public var dmg:Int = 0;                  // +192 当前伤害 (投掷/爆炸时算好)
	public var kType:Int = 5;                // +195 击飞类型 (投出=5 爆炸=16)
	public var variantAid:Int = 0;           // 投掷变体 AID (143/171..198; 伤害/弹道修正)
	public var thrower:Null<Fighter> = null; // 伤害归属 (C 走 +56; 投出后仍持有)

	public function new(b:Battle) {
		battle = b;
	}

	// ---- 类型分类 (sub_494AA9 = sub_4771C5, L58846) ----
	public static inline function isHeavy(t:Int):Bool return t == 3 || t == 8 || t == 9 || t == 10 || t == 13;
	public static inline function isStaff(t:Int):Bool return t == 0 || t == 6;
	public static inline function isBomb(t:Int):Bool return t == 11 || t == 13;
	public static inline function isBall(t:Int):Bool return t == 12;

	/** 威力词随机 (sub_4950AF 72812-72889; 值域即 ×100 倍率) */
	public static function rollPower(t:Int):Int {
		inline function rr(a:Int, b:Int):Int return a + Std.random(b - a + 1);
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

	/** 加权类型抽取 (sub_477148 58830: rand()%140 对累计权重; 全 0 → 0 不生成) */
	public static function rollType():Int {
		var acc = 0;
		var r = Std.random(140);
		for( i in 0...14 ) {
			acc += kd.core.Config.weaponPoints[i];
			if( r < acc ) return i;
		}
		return 0;
	}

	/**
	 * 战斗开始布武器 (sub_4647F2 尾循环 50793-50799 → sub_464194 → sub_490BDC 落下支 L70993-70999):
	 * 随机合法格 + fall=1 → z=−100×地面高、+12=+16=0 **直接躺地** (非天降)。
	 * +20 由 state0 else 支 (L74471) 在首个 tick 写为持械姿势表姿势类 7 列 = 各类型专属躺地图
	 * (2026-09 勘正: 旧记「+20 冻结帧 0」系漏看 else 支); +164 出生不写 (首战清零内存 → 0=原值盒)。
	 */
	public static function spawnInitial(b:Battle):WeaponEnt {
		var w = new WeaponEnt(b);
		var cell = b.randomGroundCell();
		w.active = true;
		w.state = LIE;
		w.wtype = rollType();
		w.power = rollPower(w.wtype);
		w.x = cell.x; w.y = cell.y;
		w.z = -b.groundZAt(w.x, w.y);
		w.vx = w.vy = w.vz = w.ax = w.ay = w.az = 0;
		w.frame = HELD_POSES[11 * w.wtype + 7];
		w.variant = 0;
		w.dir = 0;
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
	 * 初速: 默认 vx=clamp(2×+510+320±持有者vx, 440..1000) 前向 (空中 vz=-vx/2 上抛, 否则 0);
	 * type2 ±150/-860/az30; type3 ±250/-300; type8/9/10/13 ±300/-180; 变体 189 平射 ax=±10000 等。
	 */
	public function throwFrom(f:Fighter, variantAid:Int) {
		this.variantAid = variantAid;
		var base = f.wtVal();
		if( f.hasSkill(0x87) && Std.random(2) == 0 ) base += 50; // ぶきなげかくせい: 50% 概率基准+50 (L71519)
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
			case 198: dmg = Std.int(dmg * (5 + Std.random(16)) / 10);
			default:
		}
		kType = 5;
		state = FLY;
		thrown = true;
		hitOk = true;
		blink = false;
		roll = 0; // 重掷清滚动位 (球滚中再拾再掷不得延续贴地滑)
		bounces = 0;
		if( isBomb(wtype) ) fuse = 300 + Std.random(300); // 引信 300..599 tick (L71579-71581)
		dir = f.facing > 0 ? 1 : 0;
		var dirS = dir == 0 ? -1 : 1; // +164 是 0/1 朝向码, 速度须用带符号朝向
		snapAid = f.actionId;
		thrower = f;
		holder = null;
		for( i in 0...hitReg.length ) hitReg[i] = false;
		// 初速 (L71626-72231)
		vx = 0; vy = 0; vz = 0; ax = 0; ay = 0; az = 0;
		if( isBall(wtype) && track != null ) {
			// 定向投: 速 160 追踪 (L72233-72305, 散布略); 瞄准支仰角 vz = sin(Δ)×|v| (L72167-72190)
			var dx = track.wx - x, dy = track.wy - y, dz = track.wz - z;
			var d = Math.sqrt(dx * dx + dy * dy);
			if( d < 1 ) d = 1;
			vx = Std.int(dx / d * 160);
			vy = Std.int(dy / d * 160);
			vz = Std.int(dz / d * 160);
			az = 0;
		} else switch( wtype ) {
			case 2: vx = 150 * dirS; vz = -860; az = 30;
			case 3: vx = 250 * dirS; vz = -300; az = 30;
			case 8, 9, 10, 13: vx = 300 * dirS; vz = -180; az = 30;
			default:
				var spd = 2 * base + 320 + Std.int(f.velX / 100 * dirS);
				if( spd < 440 ) spd = 440;
				if( spd > 1000 ) spd = 1000;
				if( variantAid == 185 ) spd = Std.int(spd / 4);
				if( variantAid == 193 ) spd = Std.int(spd / 2);
				if( variantAid == 191 || variantAid == 192 || variantAid == 194 || variantAid == 196 ) {
					spd = 2 * base + 150;
					if( spd < 200 ) spd = 200;
					if( spd > 800 ) spd = 800;
				}
				if( variantAid == 198 ) spd = Std.random(2) == 0 ? 10 : -10;
				vx = spd * dirS;
				if( variantAid == 189 ) { vx = 0; ax = 10000 * dirS; }
				// default 支 (LABEL_259, L72124-72190) 无重力项:
				// holder 动作 180 特例 = 上抛 vz=-3|vx|/4 + 微重力 az=−vz/30 (L71671-71673);
				// 空中投掷 = 向下斜线 vz=+|vx|/2, az=0 (L72156-72157); 地面 = 水平直线 vz=0, az=0 (L72161-72162)
				if( variantAid == 180 ) {
					vz = -Std.int(Math.abs(vx) * 3 / 4);
					az = Std.int(-vz / 30);
				} else if( f.airborne ) {
					vz = Std.int(Math.abs(vx) / 2);
					az = 0;
				} else {
					vz = 0; az = 0;
				}
		}
		// 出手位置 = 被持武器每 tick 重算的手部锚点 (sub_4967E4 case1 L73440-73448) + 掷出公共 z−400 (L71569):
		// +96 = 100×手x(朝右取镜像 −手x) + 持有者x; +104 = 100×手y + 持有者z − 400 (手y 恒用索引 0 不随朝向翻转)
		var hx = 0;
		var hy = 0;
		var cf = f.sprite != null ? f.sprite.frame() : null;
		if( cf != null ) {
			hx = cf.handX;
			hy = cf.handY;
		}
		x = f.wx + (dir == 1 ? -hx : hx) * 100;
		y = f.wy;
		z = f.wz + hy * 100 - 400;
		if( wtype == 2 ) x = f.wx + vx; // type2 前置偏移: +96 = vx + 持有者x (L72195-72196)
	}

	/** 逐 tick 物理/状态机 (sub_4914CC 状态搬运 + sub_4967E4 switch(+12) 73438; 战斗循环在角色命中扫描后调用) */
	public function update() {
		if( !active ) return;
		if( state != lastState ) {
			// 状态迁移: +156 清 0 后重入 (sub_4914CC L71284-71288) — 首个 tick 相位=1
			phase = 0;
			lastState = state;
		}
		phase++;
		switch( state ) {
			case LIE:
				// state0 else 支 (L74460-74472): 每 tick 清全部速度/加速度/+168, +20 重写为姿势表姿势类 7 列 (躺地图按类型);
				// +22 不清 (type9/10 投掷落地的变体残量保留, 再拾时 L74523 清 0)
				vx = vy = vz = ax = ay = az = 0;
				frame = heldFrame(wtype, 7);
				if( isBomb(wtype) && fuse > 0 ) {
					fuse--;
					if( fuse <= 0 ) explode();
				}
			case HELD:
				// 持弹引信递减 (ぼんばーまん 0x8A 冻结, L72466/73184); 坐标渲染侧跟随手部锚点
				if( isBomb(wtype) && fuse > 0 && holder != null ) {
					if( !holder.hasSkill(0x8A) ) fuse--;
					if( fuse <= 0 ) explode();
				}
			case FLY:
				if( roll == 1 || roll == 2 ) {
					// 贴地滚/摆 (C state2 +76=1/2; 摩擦与停转在 sub_4967E4 类型帧块 L73756-74182, 非全程无摩擦)
					x += vx; y += vy;
					updateTypeFrame();
					var gr = battle.groundZAt(x, y);
					if( gr < 0 ) { state = LIE; return; } // 滚入坑 → 躺坑底 (L72962-72970) 计入丢失
					z = -gr;
					if( roll == 1 ) {
						var gn = battle.groundZAt(x + vx, y + vy);
						if( gn >= 0 && gn - gr > 800 ) {
							if( wtype == 3 ) {
								// 轮胎撞墙 (sub_494754 L73089 调用点 + L73856-73867): +76 1→3→4 垂直跳 → 触地全停
								roll = 4;
								vx = Std.int(vx / 2); vy = 0;
								vz = -300; az = 30;
								thrown = false;
								hitOk = false;
								return;
							}
							vx = -Std.int(vx / 2); // 撞骤升地形折半反向
						} else if( gn >= 0 ) z = -gn;
					}
					// 贴地摩擦/停转 (门 = 格属性字节 0, L73461 — 复刻以 terrainType==0 近似)
					var cell = battle.map != null ? battle.map.cellOf(Std.int(x / 100), Std.int(y / 100)) : null;
					if( cell == null || cell.terrainType == 0 ) {
						switch( wtype ) {
							case 2, 13: // +76==1 相位>160 → ×95%; 停 → +76=3 跳起 → 触地全停 (L73772-73796)
								if( phase > 160 ) {
									vx = Std.int(vx * 95 / 100);
									vy = Std.int(vy * 95 / 100);
									if( vx == 0 && vy == 0 ) {
										roll = 3; vz = -300; az = 30; thrown = false;
									}
								}
							case 3: // 轮胎: 相位>160 ×95% → 停转 +76=2(phase=160) 原地摆动 → 相位>212 躺地 (L73811-73851)
								if( roll == 1 ) {
									if( phase > 160 ) {
										vx = Std.int(vx * 95 / 100);
										vy = Std.int(vy * 95 / 100);
										if( vx == 0 && vy == 0 ) {
											roll = 2; phase = 160;
										}
									}
								} else if( roll == 2 && phase > 212 ) {
									roll = 0; vx = vy = 0;
									state = LIE; hitOk = false; thrown = false;
								}
							case 8, 9: // 木箱/ゴミ箱 贴地滑 ×95%/tick, |vx||vy|≤50 → 全停躺地 (L73897-73934)
								vx = Std.int(vx * 95 / 100);
								vy = Std.int(vy * 95 / 100);
								if( vx <= 50 && vx >= -50 && vy <= 50 && vy >= -50 ) {
									vx = vy = 0; state = LIE; hitOk = false; thrown = false;
								}
							case 10: // 岩 ×90% (L73976-74014)
								vx = Std.int(vx * 90 / 100);
								vy = Std.int(vy * 90 / 100);
								if( vx <= 50 && vx >= -50 && vy <= 50 && vy >= -50 ) {
									vx = vy = 0; state = LIE; hitOk = false; thrown = false;
								}
							case 12: // 球贴地滚 ×98%, 双 0 → 躺地 (L74161-74182)
								vx = Std.int(vx * 98 / 100);
								vy = Std.int(vy * 98 / 100);
								if( vx == 0 && vy == 0 ) {
									vx = vy = 0; state = LIE; hitOk = false; thrown = false;
								}
							default:
						}
					}
					if( x < 0 || x > battle.fieldWidth() * 100 || y < 0 || y > battle.fieldDepth() * 100 ) park();
					return;
				}
				vx += ax; vy += ay; vz += az;
				x += vx; y += vy; z += vz;
				updateTypeFrame();
				if( thrown && isBomb(wtype) && fuse > 0 ) {
					fuse--;
					if( fuse <= 0 ) { explode(); return; }
				}
				var g = battle.groundZAt(x, y);
				// 撞墙 (前方格地面骤升越过弹道, C sub_495368 步进扫地形 L73005-73078 → sub_494754):
				// |vx| 钳 500、速度折半反向、转滚动
				var gn2 = battle.groundZAt(x + vx, y + vy);
				if( gn2 >= 0 && g >= 0 && -z <= gn2 && gn2 - g > 800 ) {
					var wvx = vx > 500 ? 500 : (vx < -500 ? -500 : vx);
					vx = -Std.int(wvx / 2);
					vy = Std.int(vy / 2);
					vz = Std.int(vz / 2);
					ax = ay = 0;
					state = ROLL;
					hitOk = false;
					thrown = false;
					bounces = 0;
					phase = 0;
					return;
				}
				// 落地 = 向下穿越地面平面 (高度 -z 降到 ≤ g; 平射弹 vz=0/az=0 永不触发)
				if( g >= 0 && vz >= 0 && -z <= g ) land(g);
				if( x < 0 || x > battle.fieldWidth() * 100 || y < 0 || y > battle.fieldDepth() * 100 ) {
					// 出场 → 停场 (C L73131-73141: x=−32000 躺地计入丢失; 全槽丢失才整批重生)
					park();
				}
			case ROLL:
				x += vx; y += vy;
				if( roll != 1 ) { // 滚动摩擦 (state3); 贴地滑 (roll==1) 无摩擦
					vx = Std.int(vx * 85 / 100);
					vy = Std.int(vy * 85 / 100);
				}
				updateTypeFrame(); // state2/3 共用类型帧块 (L73457-73459 → L73756-74197)
				var g2 = battle.groundZAt(x, y);
				if( g2 < 0 ) { state = LIE; return; } // 滚入坑/场外 → 躺坑底 (L72962-72970)
				z = -g2;
				var gn3 = battle.groundZAt(x + vx, y + vy);
				if( gn3 >= 0 && gn3 - g2 > 800 ) { vx = -Std.int(vx / 2); vy = Std.int(vy / 2); }
				if( roll != 1 && Math.abs(vx) < 50 && Math.abs(vy) < 50 ) {
					vx = vy = 0;
					state = LIE;
					hitOk = false;
					thrown = false;
				}
				if( x < 0 || x > battle.fieldWidth() * 100 || y < 0 || y > battle.fieldDepth() * 100 ) park();
			case HOVER: // AID94 吸附悬浮 (sub_494D01 mode0), bob 动画
			case RESPAWN:
				timer--;
				blink = timer < 30 && timer % 4 < 2;
				if( timer <= 0 ) {
					var cell = battle.randomGroundCell();
					wtype = rollType();
					power = rollPower(wtype);
					x = cell.x; y = cell.y; z = -24000;
					vx = vy = vz = 0; ax = ay = 0; az = 30;
					state = FLY;
					hitOk = false;
					thrown = false;
					blink = false;
					// +20 不写 (C L74277-74302 只重摇类型/z/+16=2) — 天降由类型帧块逐 tick 重写
				}
			case BOOM:
				timer++;
				blink = false;
				// 帧序列 (L74397 区): <8 → 153+(tick/2)%4; 8..9 → 155; 10..11 → 154
				frame = timer < 8 ? 153 + Std.int(timer / 2) % 4 : (timer < 10 ? 155 : 154);
				if( timer >= 12 ) active = false; // 12 tick 后消失 (L74383-74396)
			default:
		}
	}

	/**
	 * 飞行/滚动类型帧 (sub_4967E4 if(+12) 真=state2/3 共用块; 相位 +156 在 L73462 先 ++ 再进 switch)。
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
				if( roll == 2 ) { // 摆动 (相位步长 6/4/3 分段近似取 6, L73827-73842)
					frame = Std.int(phase / 6) % 4 + 31;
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
				if( roll == 1 ) {
					spin += Std.int((Math.abs(vx) + Math.abs(vy)) * 3 / 2);
					if( spin >= 4000 ) spin = 0;
					frame = Std.int(spin / 500) + 165;
				} else {
					frame = Std.int(phase / 4) % 8 + 165;
				}
				variant = 0;
		}
	}

	/**
	 * 触地 (C sub_495368 L73146-73353 逐类型): 公共 = 弹跳音 + z 吸附 + ax=ay=0 + type11/13 引信 −20 (每次触地);
	 * 弹跳计数 +180 先比较后 ++。分类型:
	 *   0,1,4,5,6,11 停止组: 弹1 vx×75%/vy÷2/vz=−250/az30, 弹2 vz=−200 转滚 (弹3 停被滚动接管);
	 *   7 石: 触地即转滚;  2,3,13: 弹1 −250/弹2 −200/弹3 贴地滚 (vx==0 停);
	 *   8,9: 弹1 vx×90%/vy×75%/vz=−250, 之后贴地滑 (保 vx);  10 岩: 触地即滑;
	 *   12 球: 每触 +168=0 + 矢量反射 (a2=0 恒等近似: |vz|≥0.3px → vz 取反×0.85/vx,vy×0.85, 否则转滚)。
	 */
	function land(g:Int) {
		z = -g;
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
		if( isBomb(wtype) && fuse > 0 ) {
			fuse -= 20; // 引信触地 −20 (每次, L73182-73193)
			if( fuse <= 0 ) { explode(); return; }
		}
		if( !thrown ) { // 开局从天而降 (+172=0: 直接躺地)
			state = LIE;
			vx = vy = vz = 0;
			az = 0;
			return;
		}
		switch( wtype ) {
			case 0, 1, 4, 5, 6, 11:
				if( bounces == 0 ) {
					vx = Std.int(vx * 75 / 100);
					vy = Std.int(vy / 2);
					vz = -250; az = 30; // 50×1−300 (L73287-73319)
				} else { // 弹2: vz=−200 + 转滚 — 复刻取滚动落点
					state = ROLL;
					vz = az = 0;
					thrown = false;
					phase = 0;
				}
			case 7: // 石: ++ 跳变 → 触地即转滚 (L73289-73319)
				state = ROLL;
				vz = az = 0;
				thrown = false;
				phase = 0;
			case 2, 3, 13: // 弹1/弹2 同通用式; 弹3 贴地滚 (+76=1 无摩擦, L73263-73279)
				if( bounces < 2 ) {
					vz = bounces == 0 ? -250 : -200;
					az = 30;
				} else if( vx == 0 ) {
					state = LIE;
					vz = az = 0;
					thrown = false;
				} else {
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
	}

	/** 爆炸 (state8 入口, sub_4967E4 case 8 74383-74455): 无专属范围 — 复用通用命中矩形管线,
	 * 伤害 = +192 直读 (不除防御), 倒地者免疫, 命中位图重置 (每人可再被炸一次), 12 tick 后消失。 */
	public function explode() {
		state = BOOM;
		timer = 0;
		phase = 0;
		if( holder != null ) { // 手中引爆
			holder.heldWeapon = null;
			holder.holdWeapon = false;
			holder = null;
		}
		// +192 = (+80−300)/10 + +190/8 (L74403 区; +80 引信/威力基数近似取引信剩余与 300 的较大值)
		var base80 = fuse > 300 ? fuse : 300;
		dmg = Std.int((base80 - 300) / 10 + power / 8);
		kType = 16; // 爆炸 (type13 → 24 未分档)
		hitOk = true;
		thrown = false;
		for( i in 0...hitReg.length ) hitReg[i] = false;
		kd.res.SoundBank.playSe(wtype == 11 ? "Explosion02" : "Explosion01");
	}

	public function toRespawn() {
		state = RESPAWN;
		timer = 100 + Std.random(60); // rand(100..159) tick (L74277-74311)
		vx = vy = vz = ax = ay = az = 0;
		blink = false;
	}
}
