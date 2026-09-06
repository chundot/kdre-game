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
	public var phase:Int = 0;                // +156 相位 tick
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

	/** 从天而降生成 (sub_4654DA 51032 随机合法格 + L50793-50799 z=-24000 落下) */
	public static function spawnSky(b:Battle):WeaponEnt {
		var w = new WeaponEnt(b);
		var cell = b.randomGroundCell();
		w.active = true;
		w.state = FLY;
		w.wtype = rollType();
		w.power = rollPower(w.wtype);
		w.x = cell.x; w.y = cell.y; w.z = -24000;
		w.vz = 0; w.az = 30; // TODO(sub_490BDC): 下落初速/重力待细节核对
		w.dir = Std.random(2);
		w.frame = lieFrame(w.wtype);
		return w;
	}

	/** 躺地主帧: 槽复位默认 +20=0 = WeaponCG 帧 0 (L72688; 重型双手落地帧亦 0, docs L450) */
	public static function lieFrame(t:Int):Int {
		return 0;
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
			// 定向投: 速 160 追踪 (L72233-72305, 散布略)
			var dx = track.x - x, dy = track.y - y;
			var d = Math.sqrt(dx * dx + dy * dy);
			if( d < 1 ) d = 1;
			vx = Std.int(dx / d * 160);
			vy = Std.int(dy / d * 160);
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
				if( variantAid == 180 ) vz = -Std.int(vx * 3 / 4);
				if( f.airborne ) vz = -Std.int(vx / 2);
		}
		x = f.wx; y = f.wy; z = f.wz - 400; // 手部高度 (C: +104 −= 400, L71577 近似 — 手部锚点未精核)
	}

	/** 逐 tick 物理/状态机 (sub_49507B switch(+12) 73438; 战斗循环在角色命中扫描后调用) */
	public function update() {
		if( !active ) return;
		phase++;
		switch( state ) {
			case LIE:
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
				vx += ax; vy += ay; vz += az;
				x += vx; y += vy; z += vz;
				if( isBall(wtype) ) { variant = Std.int(phase / 4) % 8; frame = 165 + variant; } // 球飞行自旋 tick/4%8+165 (L74022 区)
				if( thrown && isBomb(wtype) && fuse > 0 ) {
					fuse--;
					if( fuse <= 0 ) { explode(); return; }
				}
				var g = battle.groundZAt(x, y);
				// 落地 = 向下穿越地面平面 (高度 -z 降到 ≤ g; 平射弹 vz=0/az=0 永不触发)
				if( g >= 0 && vz >= 0 && -z <= g ) land(g);
				if( x < 0 || x > battle.fieldWidth() * 100 || y < 0 || y > battle.fieldDepth() * 100 ) {
					// 出场 → 重生 (C 计入 byte_4B997C 丢失, 简化为直接重生)
					toRespawn();
				}
			case ROLL:
				x += vx; y += vy;
				vx = Std.int(vx * 85 / 100);
				vy = Std.int(vy * 85 / 100);
				if( isBall(wtype) || wtype == 13 ) roll++; // 滚转相位 (L73764-73868)
				if( wtype == 8 ) frame = 73; // 滚动帧特例 (L74362-74374)
				else if( wtype == 9 ) frame = 88;
				else if( wtype == 10 ) frame = 103;
				var g2 = battle.groundZAt(x, y);
				if( g2 < 0 ) { toRespawn(); return; } // 滚入坑/场外
				z = -g2;
				if( Math.abs(vx) < 50 && Math.abs(vy) < 50 ) {
					vx = vy = 0;
					state = LIE;
					hitOk = false;
					thrown = false;
				}
			case HOVER: // AID94 吸附悬浮 (sub_494D01 mode0), bob 动画
			case RESPAWN:
				timer--;
				blink = timer < 30 && timer % 4 < 2;
				if( timer <= 0 ) {
					var cell = battle.randomGroundCell();
					wtype = rollType();
					power = rollPower(wtype);
					x = cell.x; y = cell.y; z = -24000;
					vx = vy = vz = 0; az = 30;
					state = FLY;
					hitOk = false;
					thrown = false;
					blink = false;
					frame = lieFrame(wtype);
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

	/** 落地 (L73764-74198): type2/13 转滚动, type3 自旋滚, type8/9/10 减速滚, 其余直接躺地; 弹跳音按类型 (L73157-73235) */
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
		if( thrown ) {
			// 投掷落地: 可再拾 (state0) 或滚转; 命中登记清零由再拾后的 throwFrom 重置
			if( wtype == 2 || wtype == 13 || wtype == 3 || wtype == 8 || wtype == 9 || wtype == 10 ) {
				state = ROLL;
				vx = Std.int(vx / 2);
				roll = 0;
				return;
			}
			thrown = false;
			hitOk = false;
		} else {
			// 开局从天而降
			state = LIE;
			vx = vy = vz = 0;
			az = 0;
		}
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
