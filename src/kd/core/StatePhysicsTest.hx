package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;
import kd.fighter.SeqTable;

/** 状态机、命中结算与穿面物理的最小无渲染回归。 */
@:access(kd.core.Battle)
class StatePhysicsTest {

	public static function run(map:kd.stage.StageMap):Dynamic {
		trace('[STATEPHYS] 启动状态/物理回归...');

		var seqOk = testSequences();
		var inputOk = testInputMapping();
		var damageOk = testDamageBase();
		var claimOk = testClaimHit();
		var guardOk = testGuardChip();
		var crossingOk = testGroundCrossing(map);
		var wallOk = testWallBounce();
		var shadowOk = testShadowVisibility();
		var ok = seqOk && inputOk && damageOk && claimOk && guardOk && crossingOk && wallOk && shadowOk;

		trace('[STATEPHYS] ==== ${ok ? "PASS ✓" : "FAIL ✗"} '
			+ '(seq=$seqOk input=$inputOk dmg=$damageOk claim=$claimOk '
			+ 'guard=$guardOk crossing=$crossingOk wall=$wallOk shadow=$shadowOk) ====');
		return {
			ok: ok,
			seq: seqOk,
			input: inputOk,
			damage: damageOk,
			claim: claimOk,
			guard: guardOk,
			crossing: crossingOk,
			wall: wallOk,
			shadow: shadowOk
		};
	}

	static function testSequences():Bool {
		var expected123 = [16, 16, 20, 24, 16];
		var expected124 = [17, 17, 20, 20, 16];
		var ok = true;
		for( ty in 0...5 ) {
			var t123 = SeqTable.transitionTick(123, ty);
			var t124 = SeqTable.transitionTick(124, ty);
			ok = ok
				&& t123 == expected123[ty] && t124 == expected124[ty]
				&& t123 < 9000 && t124 < 9000
				&& SeqTable.total(123, ty) < 9000 && SeqTable.total(124, ty) < 9000
				&& SeqTable.total(123, ty, true) >= 9000 && SeqTable.total(124, ty, true) >= 9000;
		}
		return report('SeqTable 123/124 TY0..4 有限退出且忽略 hold', ok);
	}

	static function testInputMapping():Bool {
		var ok = inputAid(Aids.IDLE, false, true) == 124
			&& inputAid(Aids.IDLE, false, false) == 123
			&& inputAid(Aids.RUN, false, true) == 126
			&& inputAid(Aids.RUN, false, false) == 125
			&& inputAid(Aids.TAKEOFF, true, true) == 128
			&& inputAid(Aids.TAKEOFF, true, false) == 127
			&& inputAid(Aids.DASH, true, true) == 130
			&& inputAid(Aids.DASH, true, false) == 129;
		return report('真实 tick 输入映射: 地面/RUN/AID7/AID8 的 A/B', ok);
	}

	static function inputAid(startAid:Int, airborne:Bool, pressA:Bool):Int {
		var f = new Fighter();
		var input = new PlayerInput(-1);
		f.input = input;
		f.airborne = airborne;
		f.facing = 1;
		f.setStateHard(startAid);
		if( startAid == Aids.RUN ) input.right = true;
		input.pressedA = pressA;
		input.aDown = pressA;
		input.pressedB = !pressA;
		input.bDown = !pressA;
		f.tick();
		return f.actionId;
	}

	static function testDamageBase():Bool {
		var f = new Fighter();
		f.punch = 11;
		f.kick = 22;
		f.thw = 33;
		f.weapon = 44;
		f.agl = 0;
		f.jmp = 0;
		var b = new Battle();
		var ok = true;
		// 招式攻击力 (sub_426990 系数): 站立/走り = 属性, 跳び = 1.5×, 武器 = +508
		for( aid in [123, 125, 129] ) {
			f.actionId = aid;
			ok = ok && b.attackPower(f) == 22;
		}
		for( aid in [124, 126, 130] ) {
			f.actionId = aid;
			ok = ok && b.attackPower(f) == 11;
		}
		f.actionId = 127;
		ok = ok && b.attackPower(f) == 33;
		f.actionId = 128;
		ok = ok && b.attackPower(f) == 16;
		f.actionId = 134;
		ok = ok && b.attackPower(f) == 44;
		// 防御值状态加成 (sub_417924)
		var t = new Fighter();
		t.defense = 40;
		t.actionId = 0;
		ok = ok && b.defenseStat(t) == 40;
		t.actionId = 33;
		ok = ok && b.defenseStat(t) == 60;   // 受击硬直 ×150%
		t.actionId = 45;
		ok = ok && b.defenseStat(t) == 70;   // 被抓 ×175%
		// 最终伤害 dmg = 4×atk/def, 下限 1 (异朝向 = 正面)
		t.actionId = 0;
		t.facing = -1;
		f.facing = 1;
		ok = ok && b.computeDamage(f, t, 44) == 4;
		ok = ok && b.computeDamage(f, t, 5) == 1;
		// 同朝向 = 背袭 → 防御 ×85/100 → 伤害升高
		t.facing = 1;
		ok = ok && b.computeDamage(f, t, 44) == Std.int(4 * 44 / Std.int(40 * 85 / 100));
		return report('attackPower/defenseStat/computeDamage 招式系数与防御管线', ok);
	}

	static function testClaimHit():Bool {
		var battle = new Battle();
		var atk = new Fighter();
		var tgt = new Fighter();
		battle.addFighter(atk, 0);
		battle.addFighter(tgt, 1);
		atk.setStateHard(124);
		var first = battle.claimHit(atk, tgt);
		var duplicate = battle.claimHit(atk, tgt);
		atk.setStateHard(124); // 同 AID 的新动作也必须获得新 serial
		var nextAction = battle.claimHit(atk, tgt);
		return report('claimHit 同 serial 拒绝、换动作 serial 后允许', first && !duplicate && nextAction);
	}

	static function testGuardChip():Bool {
		var defender = new Fighter();
		var attacker = new Fighter();
		defender.hp = 10;
		defender.maxHp = 10;
		defender.setStateHard(Aids.GUARD);
		defender.hurt(1, attacker, 0);
		var ok = defender.hp == 9 && defender.lastDamage == 1
			&& defender.guardHits == 1 && defender.actionId == Aids.GUARD
			&& defender.actionId != Aids.HIT_GUARD;
		return report('格挡 chip 至少 1 且保持 AID77、不进入 AID61', ok);
	}

	static function testGroundCrossing(map:kd.stage.StageMap):Bool {
		var p = findSolidGround(map);
		if( p == null ) return report('StageMap 穿面测试找到实体地面', false);

		var rising = new Fighter();
		rising.wx = p.x * 100;
		rising.wy = p.y * 100;
		rising.wz = -p.g * 100 + 100; // 地面下方 1px
		rising.velZ = -200;
		rising.gravity = 0;
		rising.airborne = true;
		rising.physics(map, _ -> {});
		var risingOk = rising.airborne && rising.wz == -p.g * 100 - 100;

		var falling = new Fighter();
		falling.wx = p.x * 100;
		falling.wy = p.y * 100;
		falling.wz = -p.g * 100 - 100; // 地面上方 1px
		falling.velZ = 200;
		falling.gravity = 0;
		falling.airborne = true;
		falling.physics(map, _ -> {});
		var fallingOk = !falling.airborne && falling.wz == -p.g * 100 && falling.velZ == 0;

		return report('上升穿面不吸附、向下穿面才落地', risingOk && fallingOk);
	}

	static function findSolidGround(map:kd.stage.StageMap):Null<{x:Int, y:Int, g:Int}> {
		var y = 0;
		while( y < map.depthPx() ) {
			var x = 8;
			while( x < map.stageW - 8 ) {
				var g = map.groundPx(x, y);
				if( g != kd.stage.StageMap.PIT && g != kd.stage.StageMap.WALL )
					return { x: x, y: y, g: g };
				x += 8;
			}
			y += 8;
		}
		return null;
	}

	static function testWallBounce():Bool {
		var f = new Fighter();
		f.setStateHard(Aids.RUN);
		f.wx = 700; // null-map 平面边界 minX=800
		f.physics(null, _ -> {});
		var ok = f.actionId == Aids.LAUNCH_L && f.actionId != Aids.AIR_DASH_KICK
			&& f.airborne && f.stateArg0 == 1;
		return report('RUN 撞墙进入 AID34，绝不复用 AID131', ok);
	}

	static function testShadowVisibility():Bool {
		var ok = !kd.stage.StageMap.shadowVisibleForFlags(0, true, 0, 0)       // mode 0
			&& kd.stage.StageMap.shadowVisibleForFlags(2, true, 0, 0)           // mode 1 空中
			&& !kd.stage.StageMap.shadowVisibleForFlags(2, false, 0, 0)         // mode 1 落地
			&& kd.stage.StageMap.shadowVisibleForFlags(10, false, 0, 0)         // mode 1 + force
			&& kd.stage.StageMap.shadowVisibleForFlags(4, true, 0, 0)           // mode 2 同奇偶
			&& !kd.stage.StageMap.shadowVisibleForFlags(4, true, 1, 0)          // mode 2 异奇偶
			&& kd.stage.StageMap.shadowVisibleForFlags(12, false, 1, 1)         // mode 2 + force
			&& !kd.stage.StageMap.shadowVisibleForFlags(6, true, 0, 0);         // mode 3 不画
		return report('地块 flags 控制空中/落地影子及 mode2 奇偶帧', ok);
	}

	static function report(name:String, ok:Bool):Bool {
		trace('[STATEPHYS] ${ok ? "PASS" : "FAIL"}: $name');
		return ok;
	}
}
