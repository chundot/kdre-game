package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/**
 * 关卡专属机关与攻击盒结算（从 Battle.hx 拆出）。
 * 包含场景 12 躲避球工厂、#ETCDATA 炮台/传送门、以及 Opcode 42 机关攻击判定盒。
 */
class BattleStageHazards {

	/**
	 * 场景 12 躲避球工厂刷球机制 (Stage12_Obj.txt + sub_48CD23 L69199-69354):
	 * 开战 120 tick 后启动, 左右端交替发射, 具有 5 种模式 (*SHOOT1..5):
	 * 0 (SHOOT1): 普通球 vx=500, dmg=50, SE53
	 * 1 (SHOOT2): 贯通球 vx=650, dmg=50, 高穿透, 闪烁, SE29+51
	 * 2 (SHOOT3): 坚果球 vx=750, z=-8000, vz=-400, az=30, dmg=75, 高跳抛射, SE2+29+51
	 * 3 (SHOOT4): 圆环曲球 vx=150, z=-1200, dmg=50, 波浪轨迹, SE29
	 * 4 (SHOOT5): 压缩球 vx=500, z=-8000, vz=-400, az=30, dmg=150, 重压击倒, SE2+29+51
	 */
	public static function tickStage12Balls(b:Battle) {
		if( b.tick < 120 ) return;
		b.stage12Timer++;
		var activeFactoryBalls = 0;
		for( w in b.weapons ) {
			if( w.active && w.isFactoryBall && (w.state == WeaponEnt.FLY || w.state == WeaponEnt.ROLL || w.lostTimer > 0) ) {
				activeFactoryBalls++;
			}
		}
		if( activeFactoryBalls >= 2 ) return;
		if( b.stage12Timer < 90 ) return;
		b.stage12Timer = 0;

		var w = new WeaponEnt(b);
		w.active = true;
		w.wtype = 12;
		w.frame = 165;
		w.variant = 0;
		w.power = 200;
		w.isFactoryBall = true;
		w.state = WeaponEnt.FLY;
		w.thrown = true;
		w.hitOk = true;
		w.kType = 5;
		w.hitType = 0;
		w.thrower = null;

		var leftSide = (b.stage12Side == 0);
		b.stage12Side = (b.stage12Side + 1) % 2;
		var dirS = leftSide ? 1 : -1;
		w.dir = leftSide ? 1 : 0;
		w.x = leftSide ? -1200 : (b.fieldWidth() + 12) * 100;
		w.z = -1200;

		var pat = b.stage12Pattern;
		b.stage12Pattern = (b.stage12Pattern + 1) % 5;
		w.specialShoot = pat + 1; // 1..5

		switch( pat ) {
			case 0: // SHOOT1: 普通球
				w.y = (24 + Rnd.n(Std.int(56))) * 100;
				w.vx = 500 * dirS;
				w.vy = 0; w.vz = 0; w.az = 0;
				w.dmg = 50;
				kd.res.SoundBank.playSe("Special04");
			case 1: // SHOOT2: 贯通球
				w.y = (24 + Rnd.n(Std.int(56))) * 100;
				w.vx = 650 * dirS;
				w.vy = 0; w.vz = 0; w.az = 0;
				w.dmg = 50;
				w.piercing = true;
				kd.res.SoundBank.playSe("Dash");
			case 2: // SHOOT3: 坚果球 (高空重力下砸)
				w.y = (24 + Rnd.n(Std.int(56))) * 100;
				w.z = -9200;
				w.vx = 750 * dirS;
				w.vy = Rnd.n(Std.int(100)) - 50;
				w.vz = -(Rnd.n(Std.int(10)) + 1) * 30;
				w.az = 30;
				w.dmg = 75;
				kd.res.SoundBank.playSe("Jump");
			case 3: // SHOOT4: 圆环波浪球 (地面 X-Y 水平二维正弦回旋)
				w.y = 5600;
				w.z = -1200;
				w.vx = 150 * dirS;
				w.ax = 30 * dirS;
				var up = (Rnd.n(2) == 0);
				w.vy = (up ? 300 : -300);
				w.ay = (up ? -20 : 20);
				w.vz = 0; w.az = 0;
				w.dmg = 50;
				w.piercing = true;
				kd.res.SoundBank.playSe("Dash");
			default: // SHOOT5: 压缩球 (高空超高速重击压杀)
				w.y = (24 + Rnd.n(Std.int(56))) * 100;
				w.z = -9200;
				w.vx = 500 * dirS;
				w.vy = Rnd.n(Std.int(100)) - 50;
				w.vz = -(Rnd.n(Std.int(10)) + 1) * 30;
				w.az = 30;
				w.dmg = 150;
				w.hitType = 11; // 强压重击
				kd.res.SoundBank.playSe("Jump");
		}
		b.weapons.push(w);
	}

	/** 关卡机关大炮与弹射陷阱 (sub_4126CE:16769 检测 → sub_41D3D7:20661 执行 → sub_488EAC:67317 查表)。
	 *  踩上 terrain-10 格 (wz 已到该格面或更低, 落地那拍亦可触发) 先释放持人 (+304 链 L20667-20688),
	 *  再按 {trigX,trigX+1}×trigY 命中触发项查 16B 目标记录; 显式槽越界 → 不传送;
	 *  exitSel: 0→rand%2+1, 1→SA140, 2→SA141, ≥3→仅传送不改动作。 */
	public static function tickStageEtcData(b:Battle) {
		if( b.map == null || b.map.etcData == null || b.map.etcData.triggers == null || b.map.etcData.triggers.length == 0 ) return;
		for( f in b.fighters ) {
			if( f.gone() || f.actionId == Aids.DEAD_GONE || f.actionId == Aids.READY || f.actionId == Aids.VICTORY ) continue;
			var tx = Std.int(Math.floor(f.wx / 800.0));
			var ty = Std.int(Math.floor(f.wy / 800.0));
			// C v105==10 门: 脚下格须为 terrain-10, 且脚底在格面或更低 (-v100<=+336)
			var cell = b.map.cellAt(tx, ty);
			if( cell == null || cell.terrainType != 10 ) continue;
			var gpx = b.map.groundPx(Std.int(f.wx / 100), Std.int(f.wy / 100));
			if( gpx == kd.stage.StageMap.PIT || gpx == kd.stage.StageMap.WALL || f.wz < -gpx * 100 ) continue;
			f.dropHeld(); // 踩 terrain-10 即解除抱持 (sub_41D3D7 查表前 +304 释放链, 无表亦生效)
			f.detachCarry(true);
			if( f.actionId == Aids.COMBINE_WAIT || f.actionId == Aids.COMBINE_ATTACK
				|| f.actionId == Aids.COMBINE_FLY || f.partnerTarget != null || f.combineTarget != null ) {
				f.abortCombine();
			}
			for( trig in b.map.etcData.triggers ) {
				var v5 = trig.tx - tx;
				if( (v5 == 0 || v5 == -1) && ty == trig.ty ) {
					var targets = b.map.etcData.targets;
					if( targets == null || targets.length == 0 ) break;
					var slot = trig.targetSlot;
					if( slot == 0 ) slot = Rnd.n(targets.length) + 1;
					else if( slot > targets.length ) break; // C sub_488EAC: 显式槽越界 → 返 0 不传送
					var tgt = targets[slot - 1];
					// sub_41D3D7 L20698-20720: +328/+332/+336=100*目标xyz; +424=(b12==1);
					// +176=0/+177=0 (不闪不无敌), +178=1; +340..+384 全清零
					f.wx = tgt.dx * 100;
					f.wy = tgt.dy * 100;
					f.wz = tgt.dz * 100;
					f.facing = (tgt.dir == 1) ? 1 : -1;
					f.resetMotion();
					f.invuln = 0;
					var sel = tgt.flightAction; // exitSel (目标记录 +13)
					if( sel == 0 ) sel = Rnd.n(2) + 1;
					if( sel == 1 || sel == 140 ) {
						f.airborne = true;
						f.setStateHard(Aids.CANNON_FLIGHT);
						// 140 人体炮弹 (sub_426990 case 0x8C, 28096-28102): 抛物线
						f.velX = f.facing * 450;
						f.velZ = -350;
						f.gravity = 30;
						kd.res.SoundBank.playSe("Taihou");
					} else if( sel == 2 || sel == 141 ) {
						f.airborne = true;
						f.setStateHard(Aids.CANNON_FLIGHT2);
						// 141 机关滑行 (case 0x8D, 28121-28126): 水平直线, +352=-v/90 线性减速,
						// 无重力无竖直位移, 落地判定整段跳过 (LABEL_654, 17321) — 与 140 抛物线轨迹完全不同
						f.velX = f.facing * 600;
						f.decX = -Std.int(f.velX / 90);
						kd.res.SoundBank.playSe("Taihou");
					}
					// exitSel ≥3: 仅传送, 不改动作 (C 不写 +432)
					break;
				}
			}
		}
	}

	/** Opcode 42 伤害: a4(+344)==0 直读 +284；否则 4*atk/(def*a4/100)，背袭防御×85% (L40434-40453) */
	public static function stageBoxDamage(b:Battle, f:Fighter, box:kd.parsers.Types.StageAttackBox, dir:Int):Int {
		if( box.defScale == 0 ) return box.damage;
		var d = b.defenseStat(f);
		if( dir == f.facing ) d = Std.int(d * 85 / 100);
		if( d <= 0 ) d = 1;
		var scaled = Std.int(d * box.defScale / 100);
		if( scaled <= 0 ) scaled = 1;
		var dmg = Std.int(4 * box.damage / scaled);
		return dmg <= 0 ? 1 : dmg;
	}

	/** 关卡机关攻击判定盒检测 (IDA sub_448929 / sub_474234 / Opcode 42) */
	public static function tickStageAttackBoxes(b:Battle) {
		if( b.stage == null || b.stage.vm == null ) return;
		var vm = b.stage.vm;
		for( obj in vm.objects ) {
			var box = obj.attackBox;
			if( box == null || !box.active ) continue;

			var ox = obj.x * 100;
			var oy = obj.y * 100;

			var minX = ox + box.x1 * 100;
			var maxX = ox + box.x2 * 100;
			if( minX > maxX ) { var t = minX; minX = maxX; maxX = t; }

			for( fi in 0...b.fighters.length ) {
				var f = b.fighters[fi];
				if( f.gone() || f.dead || f.actionId == Aids.DEAD_GONE || f.actionId == Aids.READY || f.actionId == Aids.VICTORY ) continue;
				if( f.invuln > 0 ) continue;
				if( fi < obj.cooldowns.length && obj.cooldowns[fi] > 0 ) continue;

				// 1. 物理纵深检查 (z1, z2 代表地面物理 Y 轴容差)
				var depthOk = (f.wy >= oy + box.z1 * 100 && f.wy <= oy + box.z2 * 100);
				if( !depthOk ) continue;

				// 2. 2D 投影面 AABB 相交检查
				var fMinX = f.wx - 1600;
				var fMaxX = f.wx + 1600;

				// 机关高度盒: 以 obj.z 为基准叠加 (y1, y2) 垂直高度偏移
				var bMinY = -(obj.z * 100) + box.y1 * 100;
				var bMaxY = -(obj.z * 100) + box.y2 * 100;
				if( bMinY > bMaxY ) { var t = bMinY; bMinY = bMaxY; bMaxY = t; }

				// 斗士受击高度: 脚底 wz (向上为负), 头顶 wz - 4800
				var fMinY = f.wz - 4800;
				var fMaxY = f.wz;
				if( fMinY > fMaxY ) { var t = fMinY; fMinY = fMaxY; fMaxY = t; }

				var overlapX = !(fMaxX < minX || fMinX > maxX);
				var overlapY = !(fMaxY < bMinY || fMinY > bMaxY);

				if( overlapX && overlapY ) {
					f.hitsTaken++; // C 40480: stage collision has no attacker callback.
					var dir = (f.wx < ox) ? -1 : 1;
					var dmg = stageBoxDamage(b, f, box, dir);
					if( !b.terrainDamage ) dmg = 0;
					if( f.battle == null ) f.battle = b;
					if( box.guardable && f.actionId == Aids.GUARD ) {
						// 可格挡 (SHOOT1 a3=1): 走 407756 防御块 — 成功无弹字
						f.hurt(dmg, f, box.hitType);
					} else {
						// 机关命中: sub_448929 L40480 → 407756, 倒地须 forceState 击飞
						f.hurtFromStage(dmg, box.hitType, dir);
					}
					if( fi < obj.cooldowns.length ) {
						obj.cooldowns[fi] = (box.cooldown > 0) ? box.cooldown : 120;
					}
					if( f.hp <= 0 && b.onKo != null ) b.onKo(f);
					// Opcode 4 槽 3 = 攻击盒命中跳表 (sub_48DC76)；dest<0 为贯通不跳
					if( obj.collisionSlots != null && obj.collisionSlots.length > 2 && obj.collisionSlots[2] >= 0 ) {
						vm.fireCollision(obj, 2);
					}
				}
			}
		}
	}
}
