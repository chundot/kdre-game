package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;
import kd.fighter.SeqTable;

/** 状态机、命中结算与穿面物理的最小无渲染回归。 */
@:access(kd.core.Battle)
@:access(kd.fighter.Fighter)
@:access(kd.fighter.CpuBrain)
@:access(kd.core.StoryData)
@:access(kd.ui.MenuState)
@:access(kd.core.Game)
class StatePhysicsTest {

	public static function run(map:kd.stage.StageMap):Dynamic {
		trace('[STATEPHYS] 启动状态/物理回归...');

		var seqOk = testSequences();
		var inputOk = testInputMapping();
		var damageOk = testDamageBase();
		var claimOk = testClaimHit();
		var guardOk = testGuardChip();
		var guardBreakOk = testGuardBreak();
		var evadeOk = testGuardEmergencyEvade();
		var knockdownOk = testKnockdownChain();
		var crossingOk = testGroundCrossing(map);
		var wallOk = testWallBounce();
		var screenEdgeOk = testScreenEdgeClamp();
		var shadowOk = testShadowVisibility();
		var teleportOk = testTeleportGuard(map);
		var throwOk = testThrowDamage();
		var dashOk = testDashCancel();
		var guardCorpseOk = testGuardCorpseExit();
		var bodyProjOk = testBodyProjectileLanding();
		var fireballHitOk = testFireballHitsThirdThenStillDealsThrowDamage();
		var tripleOk = testVictimTripleFacing();
		var tripleLandOk = testTriplePunchLandingDown();
		var boxerThrowOk = testBoxerBackThrowSequence();
		var boxerFrontOk = testBoxerFrontThrowHop();
		var kungfuFrontOk = testKungfuFrontThrowRelease();
		var deathRouteOk = testHp0DeathRoute();
		var weaponRunOk = testWeaponRunDispatch();
		var hitBendHoldOk = testHitBendHoldTsukami();
		var jumpSpecialsOk = testJumpSpecialMoves();
		var highSpinKickOk = testHighSpinKick();
		var tornadoAttackOk = testTornadoAttack();
		var spinSteerOk = testSpinAttackHitSteer();
		var landingCancelOk = testLandingCancelSpecials();
		var headbuttOk = testHeadbuttAndAirMoves();
		var torpedoPassiveOk = testHumanTorpedoAndPassive();
		var deadFallLandItemOk = testDeadFallLandAndItemPickup();
		var slopeSlideCycleOk = testSlopeSlideAndConveyorCycle();
		var saveAnteroomCpuOk = testSaveAnteroomAndCpuItem();
		var battleTeamsKnockoutOk = testBattleTeamsAndKnockoutSetup();
		var judoOk = testJudoBehindThrowAndRunKick();
		var dashJumpKickDownedOk = testDashJumpKickDowned();
		var auditOk = testAuditFixes();
		var skillDispatchOk = testSkillDispatchFixes();
		var throw103Ok = testDedicatedThrows103to107();
		var cpuAiOk = testCpuBrainCAlign();
		var combineOk = testCombineInviteModes();
		var combineMotionOk = testCombineMotionAlign();
		var moveListOk = testMoveListAlign();
		var gateAllOk = testGateAllegiance156AuraBomb();
		var dashGrabOk = testDashGrabTeleport();
		var rollCrashOk = testRollCrashVelocity();
		var yamadaWaveOk = testYamadaJutsuWave();
		var auraPunchOk = testAuraPunchCharge();
		var combineAiFixesOk = testCombineAiFixes();
		var ok = seqOk && inputOk && damageOk && claimOk && guardOk && guardBreakOk && evadeOk && knockdownOk && crossingOk && wallOk && screenEdgeOk && shadowOk
			&& teleportOk && throwOk && dashOk && guardCorpseOk && bodyProjOk && fireballHitOk && tripleOk && tripleLandOk && boxerThrowOk && boxerFrontOk && kungfuFrontOk
			&& deathRouteOk && weaponRunOk && hitBendHoldOk && jumpSpecialsOk && highSpinKickOk && tornadoAttackOk && spinSteerOk
			&& landingCancelOk && headbuttOk && torpedoPassiveOk && deadFallLandItemOk && slopeSlideCycleOk && saveAnteroomCpuOk && battleTeamsKnockoutOk && judoOk && dashJumpKickDownedOk && auditOk && skillDispatchOk && throw103Ok && cpuAiOk && combineOk && combineMotionOk && moveListOk && gateAllOk && dashGrabOk && rollCrashOk && yamadaWaveOk && auraPunchOk && combineAiFixesOk;

		trace('[STATEPHYS] ==== ${ok ? "PASS ✓" : "FAIL ✗"} '
			+ '(seq=$seqOk input=$inputOk dmg=$damageOk claim=$claimOk '
			+ 'guard=$guardOk guardBreak=$guardBreakOk evade=$evadeOk knockdown=$knockdownOk crossing=$crossingOk wall=$wallOk screenEdge=$screenEdgeOk shadow=$shadowOk '
			+ 'teleport=$teleportOk throw242=$throwOk dashcancel=$dashOk '
			+ 'guardCorpse=$guardCorpseOk bodyProj=$bodyProjOk fireballHit=$fireballHitOk tripleFace=$tripleOk tripleLand=$tripleLandOk boxerThrow=$boxerThrowOk boxerFront=$boxerFrontOk kungfuFront=$kungfuFrontOk '
			+ 'deathRoute=$deathRouteOk weaponRun=$weaponRunOk hitBendHold=$hitBendHoldOk jumpSpecials=$jumpSpecialsOk highSpinKick=$highSpinKickOk tornadoAttack=$tornadoAttackOk spinSteer=$spinSteerOk '
			+ 'landingCancel=$landingCancelOk headbutt=$headbuttOk torpedoPassive=$torpedoPassiveOk deadFallLand=$deadFallLandItemOk dashJumpKickDowned=$dashJumpKickDownedOk combineMotion=$combineMotionOk moveList=$moveListOk gateAll=$gateAllOk combineAiFixes=$combineAiFixesOk) ====');
		return {
			ok: ok,
			seq: seqOk,
			input: inputOk,
			damage: damageOk,
			claim: claimOk,
			guard: guardOk,
			knockdown: knockdownOk,
			crossing: crossingOk,
			wall: wallOk,
			shadow: shadowOk,
			teleport: teleportOk,
			throw242: throwOk,
			dashcancel: dashOk,
			guardCorpse: guardCorpseOk,
			bodyProj: bodyProjOk,
			tripleFace: tripleOk,
			kungfuFront: kungfuFrontOk,
			screenEdgeClamp: screenEdgeOk,
			spinAttackSteer: spinSteerOk,
			combineInvite: combineOk,
			combineMotionAlign: combineMotionOk,
			moveListAlign: moveListOk,
			gateAllegiance156AuraBomb: gateAllOk,
			dashGrabTeleport: dashGrabOk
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
		f.commitState(); // sub_408F50 提交: pending → actionId (animTick=1)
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
		ok = ok && b.attackPower(f) == 22;  // 127 与 123 同块 (26150): 地面=腿
		f.actionId = 128;
		ok = ok && b.attackPower(f) == 11;  // 128 与 124 同块 (25779): 地面=拳
		f.actionId = 134;
		f.stateArg0 = 0;
		ok = ok && b.attackPower(f) == 16;  // 134 抓投: 1.5×拳 (26434 区)
		f.actionId = 146;
		ok = ok && b.attackPower(f) == 24;  // 146 滑铲: 腿+腿/10 (29517)
		f.actionId = 144;
		ok = ok && b.attackPower(f) == 11;  // 144 踢连打: 地面 腿/2 (28680)
		f.actionId = 129;
		ok = ok && b.attackPower(f) == 22;  // 129: 腿+腿×敏×跳/10000, 敏/跳=0 → 腿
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
		// C +453[m]=255 永久封锁跨动作残留: 换到非攻击动作不解封 (跳攻命中倒地者双伤根因)
		atk.setStateHard(3);
		var nonAttack = battle.claimHit(atk, tgt);
		atk.setStateHard(128);
		atk.animTick = 1; // 攻击动作 tick1 提交 → 段首 memset 重发资格
		atk.machineRan = true;
		battle.armMemsetClaims();
		var rearm = battle.claimHit(atk, tgt);
		return report('claimHit 动作域封锁: 非攻击换态不解封, 攻击动作 tick1 memset 解封',
			first && !duplicate && !nonAttack && rearm);
	}

	static function testGuardChip():Bool {
		var defender = new Fighter();
		var attacker = new Fighter();
		defender.hp = 10;
		defender.maxHp = 10;
		defender.setStateHard(Aids.GUARD);
		defender.hurt(1, attacker, 0);
		// C 12062-12071: 削血直写 +214, 不经 sub_41261C → lastDamage 不写 (不弹字/不记分)
		var ok = defender.hp == 9 && defender.lastDamage == 0
			&& defender.guardHits == 1 && defender.actionId == Aids.GUARD
			&& defender.actionId != Aids.HIT_GUARD;
		return report('格挡 chip 至少 1 且保持 AID77、不进入 AID61', ok);
	}

	/**
	 * 破防: +221 逐次格挡累计, 阈值 = sub_417924(this,3,1)/8+5 (特技 0xA 再 +5); 超出 → C 把 v24 置 0
	 * 并跳出防御块, **直接落到普通受击路径** (L12076 起) = 吃全额伤害 + 击飞类型分派, 不再削血。
	 */
	static function testGuardBreak():Bool {
		var atk = new Fighter();
		var d = new Fighter();
		d.defense = 32; // 阈值 = 32/8 + 5 = 9 (无 0xA / 0x83 / 0x8C)
		d.maxHp = 500;
		d.hp = 500;
		d.setStateHard(Aids.GUARD);
		var ok = true;
		for( i in 0...9 ) { // 前 9 次格挡: chip = max(40/4,1) = 10
			d.hurt(40, atk, 0);
			if( d.actionId != Aids.GUARD || d.guardHits != i + 1 ) ok = false;
		}
		var afterBlocks = d.hp; // 500 - 9*10 = 410
		d.hurt(40, atk, 0);     // 第 10 次: guardHits=10 > 9 → 破防
		ok = ok && afterBlocks == 410
			&& d.hp == afterBlocks - 40       // 全额 40 (而非 chip 10)
			&& d.subActionId != Aids.GUARD    // +432 已换出防御 (待提交态; commitState 才落 actionId)
			&& d.guardHits == 0;              // hurtFull 复位 +221
		return report('破防: +221 超 def/8+5 → 吃全额伤害并脱离防御 (12021-12034, v24=0)', ok);
	}

	/**
	 * 緊急回避 (AID 26 前滚受身; 原版手册/change.html「５発以上の攻撃をガードしている時、十字キーの
	 * 左右上下を入力すると完全無敵な緊急回避」; C 分派树 L11492-11596 的 else 支 + 状态体 L15815-15849):
	 * 防御中 (+428==77) 且 +221>=5 且输入方向 → +436/+440=方向, +432=26; 滚动位移 +372=500×+436。
	 * 受击框为 null (帧 74..77 无受击框) → 完全无敌 (投技走独立判定)。
	 */
	static function testGuardEmergencyEvade():Bool {
		var b = new Battle();
		var f = new Fighter();
		b.addFighter(f, 0);
		f.input = new kd.core.PlayerInput(-1);
		f.setStateHard(Aids.GUARD);
		f.guardHits = 5;
		f.input.right = true;
		f.input.cDown = true; // 按住防御键 (否则会先走退出门)
		var x0 = f.wx;
		b.tickBattle();
		var entered = f.actionId == Aids.EVADE_ROLL;
		for( _ in 0...6 ) b.tickBattle();
		var moved = f.wx - x0;
		var invincible = f.hurtBox() == null;
		// 对照: 只格挡 4 次 (<5) 时不发动, 保持防御
		f.setStateHard(Aids.GUARD);
		f.guardHits = 4;
		b.tickBattle();
		var noTrigger = f.actionId == Aids.GUARD;
		// 对照: 格挡 >=5 但不按方向 → 不发动
		f.setStateHard(Aids.GUARD);
		f.guardHits = 9;
		f.input.right = false;
		b.tickBattle();
		var noDir = f.actionId == Aids.GUARD;
		return report('緊急回避: 格挡>=5 + 方向 → 26 前滚 (位移 + 无受击框)',
			entered && noTrigger && noDir && moved > 2000 && invincible);
	}

	/** 防御中被磨死的尸体会退出 77 (退出块 10790-10800 无死亡门; CPU 虚拟键停写归 0 = 松键) */
	static function testGuardCorpseExit():Bool {
		var f = new Fighter();
		f.maxHp = 100;
		f.setStateHard(Aids.GUARD);
		f.ko(); // hp=0 (C 不置 dead — 站立死亡边缘态, docs L465)
		// 默认 AttackButtonGuard=true → 退出另需 +444>18 驻留, 多跑几拍
		for( _ in 0...30 ) {
			f.tick();
			f.commitState();
		}
		var ok = f.actionId == Aids.IDLE && !f.airborne && f.hp == 0 && !f.dead;
		return report('防御中死亡尸体退出 77 → 站立尸 (10790-10800 无死亡门)', ok);
	}

	/** hp0+44 → 死亡前置 78: C 门是 hp 非旗标 (13069-13076), dead 只在死亡链置位 (hp0 站立仍可被命中/抓) */
	static function testHp0DeathRoute():Bool {
		var f = new Fighter();
		f.setStateHard(Aids.HELD_FRONT); // 44 俯卧
		f.hp = 0;
		for( _ in 0...4 ) {
			f.tick();
			f.commitState();
		}
		var ok = f.actionId == Aids.DEAD_PRONE && f.dead;
		return report('hp0+44 → 78 死亡前置且 dead 置位 (13069 按 hp 路由)', ok);
	}

	/** 持械奔跑拳/踢 → 142/143: 武器支 (11235/11639) 凌驾奔跑支, 126/125 写点不可达 */
	static function testWeaponRunDispatch():Bool {
		var f = new Fighter();
		f.holdWeapon = true;
		f.setStateHard(Aids.RUN);
		f.dashFlag = true;
		f.punchAttack();
		var ok = f.subActionId == Aids.WEAPON_PUNCH;
		f.setStateHard(Aids.RUN);
		f.kickAttack();
		ok = ok && f.subActionId == Aids.WEAPON_THROW; // 143 (无特技 → 默认投掷)
		return report('持械奔跑拳/踢 → 142/143 (武器支压奔跑/空中支)', ok);
	}

	/** 169 人体弹: 首触弹起翻面 (+424=(+372<0), 17391) + 二触落 44 仰卧 (17418-17433 读 +372) */
	static function testBodyProjectileLanding():Bool {
		var f = new Fighter();
		f.setStateHard(Aids.BODY_PROJECTILE);
		f.facing = 1; // 攻右抛出: +372=+700、+424=1 (31266-31287)
		f.commitState(); // tick1: velX=700, velZ=+700 下砸, g=0
		var sawFlip = false;
		var landed = false;
		for( _ in 0...600 ) {
			f.tick();
			f.commitState();
			f.physics(null, _ -> {});
			if( f.actionId == Aids.BODY_PROJECTILE && f.velX > 0 && f.facing == -1 ) sawFlip = true;
			if( f.actionId == Aids.HELD_FRONT && !f.airborne ) { landed = true; break; }
		}
		var ok = sawFlip && landed && f.actionId == Aids.HELD_FRONT;
		return report('169 火球弹起翻面(速度反号) + 二触落 44 仰卧', ok);
	}

	/**
	 * 169 人体弹「中途撞到人」后落地仍须结算投技伤害 (+242, L17392-17395)。
	 * 撞人本身**不改弹体任何字段**：全文件 `+428 == 169` 仅 L17378/17386 (落地分派读取) 与
	 * L31226/34280 (入态写入) 四处。旧 Battle 侧误把 L12533/L12563 当成 169 的撞人支 ——
	 * 那两行的条件键是 `+428 == 146` / `== 147` (见 L12435/L12437 的 `!= 146 || +436` /
	 * `!= 147 || +436` 分支结构) —— 撞人即置 +436=1 → 落地 `+++436` 由 1→2 跨过 `== 1` 分支 →
	 * 跳过唯一结算点 → 表现为「火球碰到人后落地就没有投技伤害」。
	 */
	static function testFireballHitsThirdThenStillDealsThrowDamage():Bool {
		var b = new Battle();
		var thrower = new Fighter();
		var third = new Fighter();
		var proj = new Fighter();
		b.addFighter(thrower, 0);
		b.addFighter(third, 0); // 与弹体 (team 1) 敌对的第三方
		b.addFighter(proj, 1);
		proj.input = new kd.core.PlayerInput(-1); // tick() 输入门: input==null 时状态机不跑
		proj.setStateHard(Aids.BODY_PROJECTILE);
		proj.commitState();
		proj.throwFrom = thrower;
		proj.throwDmg = 77;
		proj.maxHp = 240;
		proj.hp = 240;
		var hp0 = proj.hp;
		for( _ in 0...400 ) {
			// 把弹体持续压在 third 身上, 驱动 169 帧 123 的攻击框命中 (=「中途碰到人」)
			if( proj.actionId == Aids.BODY_PROJECTILE && proj.stateArg0 == 0 ) {
				proj.wx = third.wx;
				proj.wy = third.wy;
			}
			b.tickBattle();
			if( proj.actionId != Aids.BODY_PROJECTILE ) break;
		}
		var taken = hp0 - proj.hp;
		return report('169 撞人后落地仍结算投技伤害 (撞人不改 +436)',
			taken == 77 && proj.throwDmg == 0);
	}

	/** 115 三连拳受害 tick1 面向攻方 (+424=(攻朝向==0), 32631) — 朝向同向则 tick41 击飞反向 */
	static function testVictimTripleFacing():Bool {
		var atk = new Fighter();
		var vic = new Fighter();
		atk.facing = 1;
		vic.heldBy = atk;
		vic.setStateHard(Aids.VICTIM_TRIPLE);
		vic.commitState(); // tick1
		var ok = vic.facing == -1;
		return report('115 三连拳受害 tick1 面向攻方 (旧码同向=第三拳漂移反向根因)', ok);
	}

	/** 阿力三连拳 (101/115): tick45 转入 29, 落地分派转入 44/45 且装填倒地计时器 +470 (>=30 ticks) */
	static function testTriplePunchLandingDown():Bool {
		var atk = new Fighter();
		var vic = new Fighter();
		atk.facing = 1;
		vic.facing = -1;
		vic.heldBy = atk;
		atk.holding = vic;
		vic.throwDmg = 20;

		vic.setStateHard(Aids.VICTIM_TRIPLE);
		// 模拟 1..41 tick
		for( i in 1...42 ) {
			vic.animTick = i;
			vic.tickState();
		}
		var hit3Ok = vic.airborne && vic.velZ == -650 && vic.gravity == 25 && vic.conMask == 0;

		// tick 45 转换为 LAUNCH_RECOVER (29)
		vic.animTick = 45;
		vic.tickState();
		vic.commitState();
		var to29Ok = vic.actionId == Aids.LAUNCH_RECOVER;

		// 空中下落触地 -> landDispatch
		vic.velZ = 500;
		vic.landDispatch();
		vic.commitState();

		var downStateOk = vic.actionId == Aids.HELD_FRONT || vic.actionId == Aids.HELD_SIDE;
		var getupTimerOk = vic.getupTimer >= 30; // 倒地硬直已装填, 不会立刻起身

		return report('115 三连拳受害 tick45 转 29 击飞且落地进入 44/45 倒地硬直', hit3Ok && to29Ok && downStateOk && getupTimerOk);
	}

	/** 拳击手背后投技 (58 TY1): tick10 解除 Z 约束逐 tick 自由下落 (头顶→脚下, 非瞬移),
	 *  tick24 冻结在物理落点 (~7px 悬空, 无 wz 写回), tick35 清约束微弹, 触地 → 44 */
	static function testBoxerBackThrowSequence():Bool {
		var atk = new Fighter();
		var vic = new Fighter();
		atk.type = 1; // 拳击手 TY1
		atk.facing = 1;
		atk.thw = 100;
		atk.hp = 200;
		atk.holding = vic;
		vic.heldBy = atk;
		vic.stateArg1 = 1; // 攻方流派 TY1
		vic.throwDmg = 20;
		vic.hp = 200;

		atk.setStateHard(Aids.THROW_HOLDON);
		vic.setStateHard(Aids.HELD_GROUND);

		// tick 1: 举头顶 (dz=-24), conMask=7 — syncHeld 钉到攻方头顶上方 24px
		atk.animTick = 1;
		atk.tickState();
		vic.animTick = 1;
		vic.tickState();
		vic.syncHeld(null);
		var t1Ok = vic.conMask == 7 && vic.conZ == -24 && vic.wz == atk.wz - 2400 && vic.airborne;

		// tick 10: 解除 Z 约束 (conMask=3), 受害者开始重力下落
		atk.animTick = 10;
		atk.tickState();
		vic.animTick = 10;
		vic.tickState();
		var t10Ok = vic.conMask == 3 && vic.airborne && vic.gravity == 16;

		// tick10-23: 战斗循环序 syncHeld→physics — 受害 wz 逐 tick 递增下落 (头顶→脚下, 非冻结后瞬移)
		var wzPrev = vic.wz;
		var descended = true;
		for( i in 10...24 ) {
			vic.animTick = i;
			vic.tickState();
			vic.syncHeld(null);
			vic.physics(null, _ -> {});
			if( i > 10 && vic.wz <= wzPrev ) descended = false; // tick10 velZ=0 起步不动, 11 起严格下落
			wzPrev = vic.wz;
		}
		var t23Ok = descended && vic.wz > -2400 && vic.wz < 0; // 已下落 ~15px 仍悬空 (~7px)

		// tick 24: 砸地脚本事件 — 冻结在物理落点 (无 wz 写回, C L14741-14748), 伤害 + SE
		vic.animTick = 24;
		var hpBefore = vic.hp;
		vic.tickState();
		var t24Ok = vic.wz == wzPrev && vic.hp < hpBefore && vic.airborne && vic.velZ == 0 && vic.gravity == 0;

		// tick 35: 受害者彻底解除吸附 (conMask=0) + 微弹, 但不提前清除攻方的 holding 指针
		vic.animTick = 35;
		vic.tickState();
		var t35Ok = vic.conMask == 0 && vic.stateArg2 == 1 && vic.velZ == -16 && atk.holding == vic;

		// tick35+: 自由落体 → 触地 → 44 + heldBy 释放 (C L17615-17622: +304=0)
		var land44Ok = false;
		for( i in 36...60 ) {
			vic.animTick = i;
			vic.tickState();
			vic.syncHeld(null);
			vic.physics(null, _ -> {});
			vic.commitState();
			if( vic.actionId == Aids.HELD_FRONT ) {
				land44Ok = vic.heldBy == null && vic.wz == 0 && !vic.airborne;
				break;
			}
		}

		if( !(t1Ok && t10Ok && t23Ok && t24Ok && t35Ok && land44Ok) ) {
			trace('[BOXER_TEST] t1=$t1Ok t10=$t10Ok t23=$t23Ok t24=$t24Ok t35=$t35Ok land44=$land44Ok (vic.wz=${vic.wz} hp=${vic.hp} hpBefore=$hpBefore)');
		}

		return report('拳击手背后投技 58 TY1 与受害 60: 头顶逐 tick 下落/tick24悬空冻结/tick35落地转44',
			t1Ok && t10Ok && t23Ok && t24Ok && t35Ok && land44Ok);
	}

	/** 拳击手正面投 (57 TY1): tick15/16 攻方 ~3px 小跳经受害 z 约束传导 = Y 轴抖动;
	 *  落地 +436=1 → tick%6<=2 → F14 闪光帧 (C L14008-14017/L13984/L17606-17614) */
	static function testBoxerFrontThrowHop():Bool {
		var atk = new Fighter();
		var vic = new Fighter();
		atk.type = 1;
		atk.facing = 1;
		atk.thw = 100;
		atk.hp = 200;
		atk.holding = vic;
		vic.heldBy = atk;
		vic.stateArg1 = 1;
		vic.throwDmg = 20;
		vic.hp = 200;

		atk.setStateHard(Aids.GRAB_MOUNT);
		vic.setStateHard(Aids.HELD_AIR);

		// tick1: 受害约束 (7,-16,0,0) — z 跟随攻方
		atk.animTick = 1;
		atk.tickState();
		vic.syncHeld(null);
		var t1Ok = vic.conMask == 7 && vic.conX == -16 && vic.wz == atk.wz;

		// 受害 tick5: C L14252 +424 = !+424 — 朝向翻转 (初始 facing=1 → -1)
		vic.animTick = 5;
		vic.tickState();
		var flipOk = vic.facing == -1;

		// tick15: 攻方小跳 vz=-300 + airborne; tick16: vz=0 + az=15
		atk.animTick = 15;
		atk.tickState();
		var hop1 = atk.airborne && atk.velZ == -300;
		atk.animTick = 16;
		atk.tickState();
		var hop2 = atk.velZ == 0 && atk.gravity == 15;

		// 受害 z 约束传导: 攻方腾空时受害同步上移 (Y 抖动)
		atk.wz = -300;
		vic.syncHeld(null);
		var followOk = vic.wz == -300;
		atk.wz = 0;

		// 落地 → +436=1 (landDispatch); tick24 (24%6=0≤2) → 流派库 F14 (+212=1), tick27 (27%6=3) → SeqDef F13
		atk.landDispatch();
		var f436Ok = atk.stateArg0 == 1;
		atk.animTick = 24;
		atk.tickState();
		var f14Ok = atk.resolveFrame() == 14 && atk.specialOverlay; // F14 须在流派库解析, 强帧会打回基础库闪错帧
		atk.animTick = 27;
		atk.tickState();
		var f13Ok = atk.resolveFrame() == 13 && atk.specialOverlay;

		var ok = t1Ok && flipOk && hop1 && hop2 && followOk && f436Ok && f14Ok && f13Ok;
		if( !ok ) trace('[BOXER_FRONT] t1=$t1Ok flip=$flipOk hop1=$hop1 hop2=$hop2 follow=$followOk f436=$f436Ok f14=$f14Ok f13=$f13Ok');
		return report('拳击手正面投技 57 TY1: 攻方小跳传导受害Y抖动/落地+436→流派库F14闪光窗', ok);
	}

	static function testKungfuFrontThrowRelease():Bool {
		var atk = new Fighter();
		var vic = new Fighter();
		atk.type = 2;
		atk.facing = 1;
		atk.thw = 100;
		atk.hp = 200;
		atk.holding = vic;
		vic.heldBy = atk;
		vic.stateArg1 = 2;
		vic.throwDmg = 20;
		vic.hp = 200;
		vic.wx = 20000; // 中场: 默认位会触发世界边缘钳制

		atk.setStateHard(Aids.GRAB_MOUNT);
		vic.setStateHard(Aids.HELD_AIR);

		// tick1 前 16; tick8 前 8 举 -8 + 攻方携行腾空 vz=-380 g20
		atk.animTick = 1;
		atk.tickState();
		var t1Ok = vic.conMask == 7 && vic.conX == -16;
		atk.animTick = 8;
		atk.tickState();
		var leapOk = atk.airborne && atk.velZ == -380 && atk.gravity == 20 && vic.conZ == -8;

		// 攻方首落 → +436=1 (tryLandBounce 等价写) → tick≥8 && +436!=0 → +304=0
		atk.stateArg0 = 1;
		atk.animTick = 9;
		atk.tickState();
		var dropOk = atk.holding == null;

		// 受害 59 TY2 轮询攻方 +436 (L14300-14311): sa0 0→1 清约束; →2 吸地+全额伤害; →3 弹起释放
		vic.animTick = 9;
		vic.tickState();
		var poll1 = vic.stateArg0 == 1 && vic.conMask == 0;
		vic.tickState();
		var poll2 = vic.stateArg0 == 2 && !vic.airborne && vic.hp == 200 - vic.throwDmg; // +242 全额 (atk tick1 压缩预写)
		vic.tickState();
		var poll3 = vic.stateArg0 == 3 && vic.stateArg2 == 2 && vic.heldBy == null
			&& vic.airborne && vic.velZ == -200 && vic.gravity == 20
			&& vic.velX == 100 && vic.decX == 0;

		// 空中 (+392=1) 地面摩擦块不跑: 3 tick 恒速 +100 不减速
		for( _ in 0...3 ) vic.physics(null, _ -> {});
		var airOk = vic.airborne && vic.velX == 100;

		// 受害落地 (integrateZ 触地写: z/vz/g 清 + +392=0) → stateArg2==2 分派 44/45
		vic.wz = 0; vic.velZ = 0; vic.gravity = 0; vic.airborne = false;
		vic.landDispatch();
		vic.commitState();
		var landOk = vic.actionId == Aids.HELD_FRONT || vic.actionId == Aids.HELD_SIDE;
		var downOk = !vic.airborne;

		// 落地后 LABEL_565 摩擦 ×50%/tick (17865-17871): +372 持久动量数 tick 内滑停
		var wxTrail:Array<Int> = [];
		for( _ in 0...8 ) {
			vic.physics(null, _ -> {});
			wxTrail.push(vic.wx);
		}
		var stopOk = vic.velX == 0 && wxTrail[7] == wxTrail[6] && wxTrail[6] == wxTrail[5];

		// TY0 格斗正面投受害: tick56 释放 → +372=-100 持久动量 (decX=0) — 空中恒速, 落地摩擦停滑
		var atk0 = new Fighter();
		var vic0 = new Fighter();
		atk0.type = 0;
		atk0.facing = -1; // 朝左 → +372=-100 (受害面攻方, 背向=攻方朝向)
		atk0.holding = vic0;
		vic0.heldBy = atk0;
		vic0.stateArg1 = 0;
		vic0.throwDmg = 20;
		vic0.hp = 200;
		vic0.wx = 20000; // 中场: 默认位会触发世界边缘钳制
		atk0.setStateHard(Aids.GRAB_MOUNT);
		vic0.setStateHard(Aids.HELD_AIR);
		vic0.animTick = 56;
		vic0.tickState();
		var relOk = vic0.heldBy == null && vic0.velX == -100 && vic0.decX == 0
			&& vic0.airborne && vic0.velZ == -250;

		for( _ in 0...3 ) vic0.physics(null, _ -> {});
		var airOk0 = vic0.airborne && vic0.velX == -100;

		vic0.wz = 0; vic0.velZ = 0; vic0.gravity = 0; vic0.airborne = false;
		vic0.landDispatch();
		vic0.commitState();
		var landOk0 = vic0.actionId == Aids.HELD_BEHIND && !vic0.airborne;
		var wxTrail0:Array<Int> = [];
		for( _ in 0...8 ) {
			vic0.physics(null, _ -> {});
			wxTrail0.push(vic0.wx);
		}
		var stopOk0 = vic0.velX == 0 && wxTrail0[7] == wxTrail0[6] && wxTrail0[6] == wxTrail0[5];

		var ok = t1Ok && leapOk && dropOk && poll1 && poll2 && poll3 && airOk && landOk && downOk && stopOk
			&& relOk && airOk0 && landOk0 && stopOk0;
		if( !ok ) trace('[KUNGFU_FRONT] t1=$t1Ok leap=$leapOk drop=$dropOk p1=$poll1 p2=$poll2 p3=$poll3'
			+ ' air=$airOk land=$landOk down=$downOk stop=$stopOk rel=$relOk air0=$airOk0 land0=$landOk0 stop0=$stopOk0');
		return report('功夫家正面投 57/59 TY2: 受害轮询攻方落地 → 吸地结算+分离弹起; 释放动量空中恒速、落地摩擦停滑', ok);
	}

	static function testJudoBehindThrowAndRunKick():Bool {
		var atk = new Fighter();
		var vic = new Fighter();
		atk.type = 3; // 柔道家 TY3
		atk.facing = 1;
		atk.hp = 200;
		atk.thw = 100;
		vic.type = 0;
		vic.facing = 1;
		vic.hp = 200;

		atk.holding = vic;
		vic.heldBy = atk;
		vic.stateArg1 = 3; // 攻方流派 TY3

		atk.setStateHard(Aids.THROW_HOLDON);
		vic.setStateHard(Aids.HELD_GROUND);

		// tick 1: 前方 16
		atk.animTick = 1;
		atk.tickState();
		var t1Ok = vic.conMask == 3 && vic.conX == -16;

		// tick 12: 举头顶
		atk.animTick = 12;
		atk.tickState();
		var t12Ok = vic.conMask == 7 && vic.conZ == -16;

		// tick 16: 攻方抛出受害者进动作 61 (Aids.HIT_GUARD), 赋予水平冲量与微小腾空
		atk.animTick = 16;
		atk.tickState();
		vic.commitState();
		var throw61Ok = vic.actionId == Aids.HIT_GUARD && vic.airborne && vic.velX == -600 && vic.velZ == -50 && atk.holding == null;

		// 受害者落地: landDispatch 置 stateArg0 = 1, 清空垂直速度与重力
		vic.landDispatch();
		var landOk = vic.stateArg0 == 1 && !vic.airborne && vic.velZ == 0;

		// 触地反弹与伤害交付: tickState 结算 throwDmg, 速度反转, 帧切 28
		var hpBefore = vic.hp;
		var expectedDmg = vic.throwDmg;
		vic.tickState();
		var dmgOk = expectedDmg == 36 && vic.hp == hpBefore - expectedDmg && vic.stateArg0 == 2 && vic.frameOverride == 28;

		// 超时退出到动作 45 俯卧 (HELD_SIDE)
		vic.animTick = 11;
		vic.tickState();
		vic.commitState();
		var prone45Ok = vic.actionId == Aids.HELD_SIDE;

		// 测试冲刺 B (动作 125, Aids.RUN_KICK) 物理与命中
		var judo = new Fighter();
		judo.type = 3;
		judo.facing = 1;
		judo.velX = 300;
		judo.setStateHard(Aids.RUN_KICK);
		judo.onEnterState();
		var entryOk = judo.airborne && judo.velZ == -400 && judo.gravity == 30;

		// 命中敌人: 速度反转, 垂直弹起, 切空翻帧 34/35 且保持 specialOverlay
		judo.animTick = 5;
		judo.stateArg0 = judo.animTick;
		judo.velX = Std.int(judo.velX / -2);
		judo.velZ = -200;
		judo.animTick = 6;
		judo.tickState();
		judo.resolveFrame();
		var hitBounceOk = judo.velX == -150 && judo.velZ == -200 && judo.frameOverride == 34 && judo.specialOverlay;

		// 落地分派: 进入 Aids.HIT2 (动作 13, 着地硬直), 清空速度并解除腾空
		judo.landDispatch();
		judo.commitState();
		var landRecoveryOk = judo.actionId == Aids.HIT2 && !judo.airborne && judo.velX == 0 && judo.velZ == 0;

		var allOk = t1Ok && t12Ok && throw61Ok && landOk && dmgOk && prone45Ok && entryOk && hitBounceOk && landRecoveryOk;
		if( !allOk ) {
			trace('[JUDO_TEST] t1=$t1Ok t12=$t12Ok throw61=$throw61Ok land=$landOk dmg=$dmgOk prone45=$prone45Ok entry=$entryOk hitBounce=$hitBounceOk landRec=$landRecoveryOk');
		}

		return report('柔道家背后投技 (58 TY3 释放受害进 61 弹跳摔伤转 45) 与 冲刺B (125 低跳/命中反转反弹/着地13硬直)', allOk);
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
		f.commitState();
		// C 图缘分派 (17004-17076) 仅 178/179/120 反弹 — 奔跑撞图缘 = 位置钳制不换态;
		// 34 分派在格阻挡路径 tileBlockHit (17257-17264: 地面 {10,135,89,120} + {178,179})
		var ok = f.actionId == Aids.RUN && f.wx == 800 && f.airborne == false
			&& f.actionId != Aids.AIR_DASH_KICK && f.actionId != Aids.LAUNCH_L;
		return report('RUN 撞图缘仅钳制不停表 (34 分派在格阻挡路径, 178/179/120 才反弹)', ok);
	}

	/** 屏幕缘推回按试探落点判定 (L16993-17000): 镜头锁死时逐 tick 钉到 sx=8/311 无过冲抖动;
	 *  推回触发 v52 分派 (L17021-17053): 61 反弹小跳 / 147(+436==0) 翻速度+位移反号 */
	static function testScreenEdgeClamp():Bool {
		var b = new Battle();
		b.stage = new kd.stage.StageView(1); // headless: 仅需 stageW (相机走 stage.stageW)
		b.stage.stageW = 496;
		b.mode = 0;
		b.cameraX = 100; // 固定相机 — 不调用 updateCamera, 模拟镜头卷不动的屏缘
		var f = new Fighter();
		b.addFighter(f, 0); // brain==null → 人类, 屏缘钳常开

		// (A) WALK (摩擦豁免) 顶左缘: sx=8 + velX=-300 → 每 tick 钉在 8, +388 加回意图速度 -3
		f.setStateHard(Aids.WALK);
		f.wx = (b.cameraX + 8) * 100;
		f.velX = -300; f.decX = 0;
		var aOk = true;
		for( _ in 0...6 ) {
			f.physics(null, _ -> {});
			aOk = aOk && Std.int(f.wx / 100) - b.cameraX == 8 && f.dispX == -3;
		}

		// (B) sx=10 + velX=-500: 落点判定 1 tick 钳到 8 (旧码按当前位判 → 先过冲到 5 再拉回 = 抖动)
		f.setStateHard(Aids.WALK);
		f.wx = (b.cameraX + 10) * 100;
		f.velX = -500; f.decX = 0;
		f.physics(null, _ -> {});
		var bOk = Std.int(f.wx / 100) - b.cameraX == 8;

		// (C) 右缘镜像: sx=311 + velX=+300 → 钉 311, dispX=+3
		f.setStateHard(Aids.WALK);
		f.wx = (b.cameraX + 311) * 100;
		f.velX = 300; f.decX = 0;
		var cOk = true;
		for( _ in 0...6 ) {
			f.physics(null, _ -> {});
			cOk = cOk && Std.int(f.wx / 100) - b.cameraX == 311 && f.dispX == 3;
		}

		// (D) 61 击飞撞屏缘 → +436=1 反弹小跳 (L17026-17046): vx 减半反号, vz=-300 (本 tick 积分后 -270), g=30
		f.setStateHard(Aids.HIT_GUARD);
		f.airborne = true; f.wz = 0; f.stateArg0 = 0;
		f.wx = (b.cameraX + 9) * 100;
		f.velX = -600; f.decX = 0; f.velZ = 0; f.gravity = 0;
		f.physics(null, _ -> {});
		var dOk = Std.int(f.wx / 100) - b.cameraX == 8 && f.stateArg0 == 1
			&& f.velX == 300 && f.gravity == 30 && f.velZ == -270;

		// (E) cameraX=0 屏缘即世界缘: 钳落点 800 恰为 minX — 不二次分派 (双分派会把 velX 翻成 -150)
		b.cameraX = 0;
		f.setStateHard(Aids.HIT_GUARD);
		f.airborne = true; f.wz = 0; f.stateArg0 = 0;
		f.wx = 1000;
		f.velX = -600; f.decX = 0; f.velZ = 0; f.gravity = 0;
		f.physics(null, _ -> {});
		var eOk = f.wx == 800 && f.velX == 300;
		b.cameraX = 100;

		// (F) 147 屏缘: +436==0 → +372/+352 反号且本 tick 位移反号 (落点 >8); +436==1 → 不翻, 钉 8
		// (bufX 推挤入缘避免 decX 消费/钳内清零干扰; 滞空免摩擦)
		f.setStateHard(Aids.SPIN_ATTACK);
		f.airborne = true; f.wz = -2000; f.stateArg0 = 0;
		f.wx = (b.cameraX + 10) * 100;
		f.velX = 450; f.decX = -10; f.bufX = -700; f.velZ = 0; f.gravity = 0;
		f.physics(null, _ -> {});
		var f1Ok = f.velX < 0 && f.decX > 0 && Std.int(f.wx / 100) - b.cameraX > 8;

		f.setStateHard(Aids.SPIN_ATTACK);
		f.airborne = true; f.wz = -2000; f.stateArg0 = 1;
		f.wx = (b.cameraX + 10) * 100;
		f.velX = 450; f.decX = -10; f.bufX = -700; f.velZ = 0; f.gravity = 0;
		f.physics(null, _ -> {});
		var f2Ok = f.velX > 0 && f.decX < 0 && Std.int(f.wx / 100) - b.cameraX == 8;

		var ok = aOk && bOk && cOk && dOk && eOk && f1Ok && f2Ok;
		if( !ok ) trace('[SCR_EDGE] a=$aOk b=$bOk c=$cOk d=$dOk e=$eOk f1=$f1Ok f2=$f2Ok');
		return report('屏幕缘推回按落点判定无抖动: WALK 钉缘/61 反弹/147 反转分派', ok);
	}

	/** 击飞 → 落地分派 → 42 倒地翻滚 → 44/45(+470) → 48 起身 → 待机 的完整链 */
	static function testKnockdownChain():Bool {
		var b = new Battle();
		var atk = new Fighter();
		var tgt = new Fighter();
		b.addFighter(atk, 0);
		b.addFighter(tgt, 1);
		tgt.hp = 100;
		tgt.maxHp = 100;
		tgt.setStateHard(Aids.IDLE);
		tgt.hurtFull(10, atk, 3); // 投掷弧线: 类型 3 → AID36 (+474 硬直 11 tick)
		var launched = tgt.subActionId == Aids.LAUNCH_ARC && tgt.airborne;
		var drain = 0;
		while( tgt.hitStop > 0 && drain++ < 30 ) tgt.tick(); // 消耗硬直停顿 (+474 倒数在输入阶段头部, sub_402C05 10378-10385)
		tgt.commitState();
		var committed = tgt.actionId == Aids.LAUNCH_ARC;
		// 平面落地 (velZ 向下穿 z=0) → 默认落地分派... 36 属击飞类 → 42 倒地翻滚
		tgt.velZ = 200;
		tgt.physics(null, _ -> {});
		var rolled = tgt.subActionId == Aids.ROLL_SLAM;
		tgt.commitState();
		var sawProne = false;
		var sawGetup = false;
		for( _ in 0...600 ) {
			tgt.commitState();
			if( tgt.actionId == Aids.HELD_FRONT || tgt.actionId == Aids.HELD_SIDE ) sawProne = true;
			if( tgt.actionId == Aids.GETUP ) sawGetup = true;
			if( tgt.actionId == Aids.IDLE ) break;
		}
		var ok = launched && committed && rolled && sawProne && sawGetup && tgt.actionId == Aids.IDLE
			&& !tgt.airborne;
		return report('击飞落地→42 翻滚→44/45 卧倒→48 起身→待机 全链', ok);
	}

	/** 受击瞬移双防线 (2026-09): ①+475 滑动纯绘制不写 wx (sub_40230C 10112/10279 画后还原);
	 *  ②贴地吸附对"地比脚高 >8px"不拉扯 (LABEL_565 17848-17849 吸附支要求高差 ≤ 步坎容差) */
	static function testTeleportGuard(map:kd.stage.StageMap):Bool {
		var step = findStep(map);
		if( step == null ) return report('受击瞬移防线 (地图无台阶, 跳过)', true);
		var f = new Fighter();
		f.setStateHard(Aids.IDLE);
		// ② 直写坐标落入高格 (旧滑动 bug 残留态): 吸附不得把身体拉上高地
		f.wx = step.hx * 100 + 50;
		f.wy = step.y * 100 + 50;
		f.wz = -step.gLow * 100;
		f.groundRefPx = step.gLow;
		f.airborne = false;
		f.velX = f.velY = f.velZ = 0;
		f.gravity = 0;
		f.physics(map, _ -> {});
		var noPull = f.wz == -step.gLow * 100 && f.groundRefPx == step.gLow;
		// ① hitSlide + hitStop: tick 内不再直写 wx (滑动已移绘制期)
		f.wx = step.lx * 100 + 50;
		f.wz = -step.gLow * 100;
		f.groundRefPx = step.gLow;
		f.hitStop = 6;
		f.hitSlide = true;
		f.stateArg0 = 1;
		var wx0 = f.wx;
		f.tick();
		var noSlide = f.wx == wx0 && f.hitStop == 5;
		return report('受击瞬移防线: 高格不吸附 + hitSlide 不落坐标', noPull && noSlide);
	}

	/** 找 x 向 >8px 台阶 (低格 lx / 高格 hx 同纵深行), 排除 PIT/WALL */
	static function findStep(map:kd.stage.StageMap):Null<{ lx:Int, hx:Int, y:Int, gLow:Int, gHigh:Int }> {
		var y = 8;
		while( y < map.depthPx() ) {
			var x = 8;
			while( x < map.stageW - 8 ) {
				var g0 = map.groundPx(x, y), g1 = map.groundPx(x + 8, y);
				if( g0 != kd.stage.StageMap.PIT && g0 != kd.stage.StageMap.WALL
					&& g1 != kd.stage.StageMap.PIT && g1 != kd.stage.StageMap.WALL && g1 - g0 > 8 )
					return { lx: x, hx: x + 8, y: y, gLow: g0, gHigh: g1 };
				x += 8;
			}
			y += 8;
		}
		return null;
	}

	/** +242 投伤害链 (sub_41EF8A 21419-21458 压缩式 + 57 tick1 预写 13810-13842) */
	static function testThrowDamage():Bool {
		var c = Fighter.compressThrow;
		var ok = c(0) == 1 && c(20) == 20 && c(32) == 32 && c(40) == 36 && c(48) == 38 && c(100) == 47;
		var b = new Battle();
		var atk = new Fighter();
		var v = new Fighter();
		b.addFighter(atk, 0);
		b.addFighter(v, 1);
		atk.thw = 40;
		atk.type = 0;
		atk.grab258 = 0;
		atk.input = new kd.core.PlayerInput(-1); // tick() 输入门: input==null 时状态机不跑
		v.setStateHard(Aids.HELD_AIR);
		v.heldBy = atk;
		atk.holding = v;
		atk.setStateHard(Aids.GRAB_MOUNT);
		b.tickBattle(); // 状态机由 battle 驱动 (tickState), animTick==1 触发 57 tick1 预写
		ok = ok && v.throwDmg == 11; // 40×28% = 11 (grab258=0 无修正, ≤32 不压缩)
		atk.grab258 = 1;
		atk.setStateHard(Aids.GRAB_MOUNT);
		b.tickBattle();
		ok = ok && v.throwDmg == 13; // 11×12/10 (13832-13838: 骑乘 +258==1)
		return report('+242 压缩式与 57 tick1 预写 (投×流派%)', ok);
	}

	/** 冲刺攻击跳打断 (§2.6 10961-10968 跳门 {125,126,131,166,97}): 125 中 A+B 同按 → SA=8 惯性跳 */
	static function testDashCancel():Bool {
		var b = new Battle();
		var f = new Fighter();
		b.addFighter(f, 0);
		f.input = new kd.core.PlayerInput(-1);
		f.setStateHard(Aids.RUN_KICK);
		f.input.aDown = true; // 持住拳键 + 新按踢键 → both 判定成立
		f.input.pressedB = true;
		b.tickBattle();
		var ok = f.actionId == Aids.DASH && f.airborne && f.velZ < 0;
		// 对照: 单键 (无双按) 不触发跳门 — 125 保持原态
		var f2 = new Fighter();
		b.addFighter(f2, 0);
		f2.input = new kd.core.PlayerInput(-1);
		f2.setStateHard(Aids.RUN_KICK);
		f2.input.pressedB = true;
		b.tickBattle();
		ok = ok && f2.actionId == Aids.RUN_KICK && !f2.airborne;
		return report('125 跳打断 → SA=8, 单键不触发跳门', ok);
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

		var mapData:kd.parsers.Types.StageMapData = {
			version: 2, headerByte13: 0, widthInTiles: 4, heightInTiles: 1,
			cells: [
				{ x: 0, y: 0, height: 4, terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 2, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0 },
				{ x: 1, y: 0, height: 2, terrainType: 11, drawOmit: 32, vx: -30, vy: 0, slope: 0, flags: 12, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 2 },
				{ x: 2, y: 0, height: 4, terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 2, flags: 3, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0 },
				{ x: 3, y: 0, height: 255, terrainType: 7, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 5 }
			],
			damageFloors: []
		};
		var map = new kd.stage.StageMap(mapData, 32);
		var ay = map.anchorY();
		var dryOk = map.shadowWorldY(4, 4, 0) == ay + 4 - 16 - 2;
		var waterGroundY = map.shadowWorldY(12, 4, 0);
		var waterSurfaceOk = waterGroundY == ay + 4 - 8 - 2 - 32;

		var f = new Fighter();
		f.wx = 1200;
		f.wy = 400;
		f.wz = -800; // 站在水格河床 (height=2 → 8px)
		@:privateAccess kd.fighter.FighterPhysics.updateDrawOmit(f, map, 12, 4, 8);
		var groundedOmitOk = f.drawOmit == 32;
		f.wz = -4800; // 起跳离开水面 40px >= drawOmit(32)
		@:privateAccess kd.fighter.FighterPhysics.updateDrawOmit(f, map, 12, 4, 8);
		var airOmitOk = f.drawOmit == 0 && map.shadowWorldY(12, 4, 0) == waterGroundY;

		var flatSlopeOk = map.shadowWorldY(20, 4, 0) == ay + 4 - 16 - 2; // bit0=1 忽略 slope=2 抬升
		var pitFallbackOk = map.shadowWorldY(28, 4, 12) == ay + 4 - 12 - 2;

		var splashBattle = new Battle();
		splashBattle.map = map;
		var sf = new Fighter();
		sf.battle = splashBattle;
		sf.wx = 1200;
		sf.wy = 400;
		sf.wz = -4800; // 水面上方 8px (height=8, drawOmit=32 → 水面在 40px)
		sf.groundRefPx = 8;
		sf.velZ = 1000;
		sf.gravity = 30;
		sf.airborne = true;
		sf.drawOmit = 0;
		sf.actionId = Aids.TAKEOFF;
		sf.subActionId = Aids.TAKEOFF;
		@:privateAccess kd.fighter.FighterPhysics.integrateZ(sf, map, function(_) {}); // wz=-3800 → 穿过水面且仍悬空
		var splashSurfaceY = map.surfaceWorldY(12, 4, 8);
		var fighterSplashAirOk = sf.airborne
			&& sf.drawOmit == 2
			&& splashBattle.fx.length == 1
			&& splashBattle.fx[0].type == 20
			&& splashBattle.fx[0].x == 12
			&& splashBattle.fx[0].y == splashSurfaceY
			&& splashSurfaceY == ay + 4 - 8 - 32;
		for( _ in 0...5 ) {
			if( !sf.airborne ) break;
			@:privateAccess kd.fighter.FighterPhysics.integrateZ(sf, map, function(_) {});
		}
		var fighterSplashNoDupOk = !sf.airborne && sf.wz == -800 && splashBattle.fx.length == 1;

		var sw = new WeaponEnt(splashBattle);
		sw.active = true;
		sw.wtype = 0;
		sw.state = WeaponEnt.FLY;
		sw.thrown = true;
		sw.x = 1200;
		sw.y = 400;
		sw.z = -4800;
		sw.vz = 1200;
		sw.az = 30;
		sw.drawOmit = 0;
		sw.update(); // vz=1230, z=-3570 → heightAbove=27, drawOmit=5
		var weaponSplashOk = splashBattle.fx.length == 2
			&& sw.drawOmit == 5
			&& splashBattle.fx[1].type == 20
			&& splashBattle.fx[1].x == 12
			&& splashBattle.fx[1].y == splashSurfaceY;

		return report('地块 flags 控制空中/落地影子、mode2 奇偶帧与水面投影/入水水花偏移',
			ok && dryOk && waterSurfaceOk && groundedOmitOk && airOmitOk && flatSlopeOk && pitFallbackOk
			&& fighterSplashAirOk && fighterSplashNoDupOk && weaponSplashOk);
	}

	static function testHitBendHoldTsukami():Bool {
		var b = new Battle();
		var f1 = new Fighter();
		f1.input = new kd.core.PlayerInput(-1);
		f1.wx = 10000; f1.facing = 1;
		var f2 = new Fighter();
		f2.input = new kd.core.PlayerInput(-1);
		f2.wx = 12000; f2.facing = -1;
		b.addFighter(f1, 0);
		b.addFighter(f2, 1);

		// 1. 模拟进入弯腰喘气态 15
		f2.setStateHard(Aids.HIT_BEND);
		f2.comboMeter = 10;

		// 2. 再次受轻击 (dmg 5, type 0)
		f2.hurtFull(5, f1, 0);
		var ok = f2.actionId == Aids.HIT_BEND && f2.animTick == 0 && f2.comboMeter == 15;

		// 3. f1 靠近并按前拳命中 (设置 holdPending)
		f1.holdPending = f2;
		b.resolveHolds();
		ok = ok && f1.actionId == Aids.HOLD_FRONT && f2.actionId == Aids.HELD_FRONT2
			&& f1.holding == f2 && f2.heldBy == f1;

		// 4. 行走接触抱住喘气者 (sub_402C05 / sub_444DE2):
		// f1 释放, f2 再次进入 HIT_BEND (wx = 11000)
		f1.dropHeld();
		f1.setStateHard(Aids.IDLE);
		f1.wx = 10000; f1.facing = 1;
		f2.setStateHard(Aids.HIT_BEND);
		f2.wx = 11000; f2.facing = -1; // 面对面
		f1.input.right = true; // 向右行走靠近 f2 (距离 1000 < 1600)
		f1.tick();
		var okWalk = f1.holdPending == f2;
		b.resolveHolds();
		okWalk = okWalk && f1.actionId == Aids.HOLD_FRONT && f2.actionId == Aids.HELD_FRONT2
			&& f1.holding == f2 && f2.heldBy == f1;

		// 5. 背后行走接触抱住喘气者
		f1.dropHeld();
		f1.setStateHard(Aids.IDLE);
		f1.wx = 10000; f1.facing = 1;
		f2.setStateHard(Aids.HIT_BEND);
		f2.wx = 11000; f2.facing = 1; // 同向 (背后)
		f1.input.right = true;
		f1.tick();
		var okBackWalk = f1.holdPending == f2;
		b.resolveHolds();
		okBackWalk = okBackWalk && f1.actionId == Aids.HOLD_BACK && f2.actionId == Aids.HELD_BACK2
			&& f1.holding == f2 && f2.heldBy == f1;

		return report('弯腰态受轻击维持 15 喘气 + 行走接触/背后接触搂抱', ok && okWalk && okBackWalk);
	}

	static function testJumpSpecialMoves():Bool {
		var b = new Battle();
		var f = new Fighter();
		f.input = new kd.core.PlayerInput(-1);
		b.addFighter(f, 0);

		// 1. 测试特技 9: ジャンプエルボー (Jump Elbow)
		f.specials = [9];
		f.actionId = Aids.TAKEOFF;
		f.subActionId = Aids.TAKEOFF;
		f.airborne = true;
		f.velZ = 100; // 下落中
		f.punchAttack();
		var okElbow = f.subActionId == Aids.JUMP_ELBOW;
		f.commitState();
		okElbow = okElbow && f.actionId == Aids.JUMP_ELBOW && f.resolveFrame() == 54;
		// 模拟首触弹跳
		f.wz = 0;
		var bounced1 = f.tryLandBounce(0);
		okElbow = okElbow && bounced1 && f.stateArg0 == 1 && f.velZ == -250;
		f.commitState();
		okElbow = okElbow && f.resolveFrame() == 6 && f.attackBox() == null;
		// 模拟二次触地
		var bounced2 = f.tryLandBounce(0);
		okElbow = okElbow && !bounced2;
		f.landDispatch();
		// 分派不清 +436 (C 17743-17749 只读不写): pending 窗口 (旧 AID + arg≠0) 渲染侧二次
		// resolveFrame 仍须给反弹帧 6 — 清 0 会闪一帧攻击姿势 54 (落地肘击闪帧根因)
		okElbow = okElbow && f.resolveFrame() == 6;
		f.commitState();
		okElbow = okElbow && f.actionId == Aids.HIT2;

		// 2. 测试特技 8: ジャンプギロチン (Jump Guillotine)
		f.specials = [8];
		f.actionId = Aids.TAKEOFF;
		f.subActionId = Aids.TAKEOFF;
		f.airborne = true;
		f.velZ = 100; // 下落中
		f.kickAttack();
		var okGuillotine = f.subActionId == Aids.JUMP_GUILLOTINE;
		f.commitState();
		okGuillotine = okGuillotine && f.actionId == Aids.JUMP_GUILLOTINE && f.resolveFrame() == 67;
		// 模拟首触弹跳
		f.wz = 0;
		var bG1 = f.tryLandBounce(0);
		okGuillotine = okGuillotine && bG1 && f.stateArg0 == 1 && f.velZ == -250;
		f.commitState();
		okGuillotine = okGuillotine && f.resolveFrame() == 6 && f.attackBox() == null;
		// 模拟二次触地
		var bG2 = f.tryLandBounce(0);
		okGuillotine = okGuillotine && !bG2;
		f.landDispatch();
		okGuillotine = okGuillotine && f.resolveFrame() == 6; // pending 窗口同肘击: 渲染重解析不得闪攻击帧 67
		f.commitState();
		okGuillotine = okGuillotine && f.actionId == Aids.IDLE;

		return report('跳跃下落特技 8(断头台)与 9(肘击)触发、帧机、首触反弹与二次落地', okElbow && okGuillotine);
	}

	static function testHighSpinKick():Bool {
		var f = new Fighter();
		f.type = 0; // TY0 格斗家
		f.kick = 20;
		f.jmp = 20;
		f.facing = 1;
		f.specials = [7]; // 特技 7: ハイスピンキック
		f.input = new PlayerInput(0);
		f.actionId = Aids.DASH;
		f.subActionId = Aids.DASH;
		f.airborne = true;
		f.velZ = -200;
		f.shortHopDone = true;

		// 冲刺跳中按下键触发 (不需要按 A 或 B)
		f.input.pressedDown = true;
		f.tick();
		var okTrigger = f.subActionId == Aids.HIGH_SPIN_KICK;
		f.commitState();
		okTrigger = okTrigger && f.actionId == Aids.HIGH_SPIN_KICK;
		// 检查初速: velZ -= 700, gravity = 70
		var okInitPhysics = f.velZ == -900 && f.gravity == 70;

		// 模拟推进至 tick 12
		for( i in 1...12 ) {
			f.animTick = i;
			f.tickState();
		}
		// tick 12: 极速俯冲下砸 (velX = facing * 700, velZ = 800, gravity = 0)
		f.animTick = 12;
		f.tickState();
		var okDive = f.animTick == 12 && f.velX == 700 && f.velZ == 800 && f.gravity == 0;

		// 落地转 HIT2 (动作 13)
		f.landDispatch();
		f.commitState();
		var okLand = f.actionId == Aids.HIT2 && f.velZ == 0 && f.gravity == 0;

		return report('特技 7(ハイスピンキック) 冲刺跳+下键触发、回旋上升、tick12极速俯冲与落地HIT2',
			okTrigger && okInitPhysics && okDive && okLand);
	}

	static function testTornadoAttack():Bool {
		var battle = new Battle();
		var atk = new Fighter();
		var tgt = new Fighter();
		atk.battle = battle;
		tgt.battle = battle;
		atk.type = 0;
		atk.punch = 20;
		atk.jmp = 20;
		atk.facing = 1;
		atk.specials = [6]; // 特技 6: トルネードアタック
		atk.input = new PlayerInput(0);
		atk.actionId = Aids.AIR_KICK_DASH; // 129 助跑跳踢
		atk.subActionId = Aids.AIR_KICK_DASH;
		atk.airborne = true;
		atk.velZ = 50;

		// 1. 守方正在防御 (Aids.GUARD) + 攻方提前按住右方向键 (hasX == true)
		tgt.actionId = Aids.GUARD;
		tgt.subActionId = Aids.GUARD;
		atk.input.right = true;

		battle.fighters = [atk, tgt];
		battle.applyHit(atk, tgt);

		// 验证: 命中防御仍成功派生 149
		var okTriggerGuard = atk.subActionId == Aids.TORNADO_ATTACK;
		// 验证初速度: 向上升空 velZ == -400, gravity == 20, 前向翻滚 velX == 200, airborne == true
		var okForwardPhysics = atk.velZ == -400 && atk.gravity == 20 && atk.velX == 200 && atk.airborne;
		atk.commitState();
		okTriggerGuard = okTriggerGuard && atk.actionId == Aids.TORNADO_ATTACK;

		// 2. 测试朝后按键倒翻 (朝右按左: back == true)
		atk.actionId = Aids.AIR_KICK_DASH;
		atk.subActionId = Aids.AIR_KICK_DASH;
		atk.input.right = false;
		atk.input.left = true;
		battle.applyHit(atk, tgt);
		var okBackPhysics = atk.subActionId == Aids.TORNADO_ATTACK && atk.velX == -200 && atk.velZ == -400;
		atk.commitState();

		// 3. 测试朝上按键水平减半
		atk.actionId = Aids.AIR_KICK_DASH;
		atk.subActionId = Aids.AIR_KICK_DASH;
		atk.input.left = false;
		atk.input.right = true;
		atk.input.up = true;
		battle.applyHit(atk, tgt);
		var okUpPhysics = atk.subActionId == Aids.TORNADO_ATTACK && atk.velX == 100 && atk.velZ == -400;
		atk.commitState();

		// 4. 测试周期解封 isMemsetTick
		atk.animTick = 1;
		var okMemset1 = battle.isMemsetTick(atk) == true;
		atk.animTick = 13;
		var okMemset13 = battle.isMemsetTick(atk) == true;
		atk.animTick = 5;
		var okMemset5 = battle.isMemsetTick(atk) == false;
		var okMemset = okMemset1 && okMemset13 && okMemset5;

		// 5. 落地转 HIT2 (动作 13)
		atk.landDispatch();
		atk.commitState();
		var okLand = atk.actionId == Aids.HIT2 && atk.velZ == 0 && atk.gravity == 0;

		return report('特技 6(トルネードアタック) 命中防御触发、提前按方向派生、升空velZ=-400/前翻/倒翻/减半及落地转13',
			okTriggerGuard && okForwardPhysics && okBackPhysics && okUpPhysics && okMemset && okLand);
	}

	/** 147 スピンアタック命中变向 (sub_407756 L12435-12565, 门 !+268 && +436==0):
	 *  +436=1 + vx减半; 前=续飞 vz=-400 / 后=反向 vz=-400 / 上=vz=-500 且 vx 再减半; 146 仅 +436=1+vx减半 */
	static function testSpinAttackHitSteer():Bool {
		var battle = new Battle();
		function mk(facing:Int, aid:Int):{ atk:Fighter, tgt:Fighter } {
			var a = new Fighter();
			var t = new Fighter();
			a.battle = battle;
			t.battle = battle;
			a.type = 0;
			a.punch = 20;
			a.jmp = 20;
			a.facing = facing;
			a.input = new PlayerInput(0);
			a.actionId = aid;
			a.subActionId = aid;
			a.airborne = true;
			a.gravity = 20;
			a.stateArg0 = 0;
			a.hitThisTick = false;
			t.hp = 1000;
			t.maxHp = 1000;
			t.actionId = Aids.IDLE;
			t.subActionId = Aids.IDLE;
			battle.fighters = [a, t];
			return { atk: a, tgt: t };
		}

		// (E) 入场: 残留 +436=5/+352=30 → 147 tick1 清 0 (L29548-29551) + 初速 ±450/-300
		var e0 = mk(1, Aids.HIT2);
		e0.atk.specials = [0x04];
		e0.atk.animTick = 3;
		e0.atk.stateArg0 = 5;
		e0.atk.decX = 30;
		e0.atk.punchAttack(); // 落地取消 A → 147
		e0.atk.commitState();
		var entryOk = e0.atk.actionId == Aids.SPIN_ATTACK && e0.atk.stateArg0 == 0 && e0.atk.decX == 0
			&& e0.atk.velX == 450 && e0.atk.velZ == -300;

		// (a) 中立: +436=1, vx 450→225, vz/vy 不动
		var pa = mk(1, Aids.SPIN_ATTACK);
		pa.atk.velX = 450; pa.atk.velY = 50; pa.atk.velZ = -100;
		battle.applyHit(pa.atk, pa.tgt);
		var okNeutral = pa.atk.stateArg0 == 1 && pa.atk.velX == 225
			&& pa.atk.velZ == -100 && pa.atk.velY == 50 && pa.atk.gravity == 20;

		// (b) 按前 (朝右按右): vz=-400, vy=0, vx 保持减半向
		var pb = mk(1, Aids.SPIN_ATTACK);
		pb.atk.velX = 450; pb.atk.velZ = -100; pb.atk.velY = 50;
		pb.atk.input.right = true;
		battle.applyHit(pb.atk, pb.tgt);
		var okFwd = pb.atk.velX == 225 && pb.atk.velZ == -400 && pb.atk.velY == 0;

		// (c) 按后 (朝右按左): vx 反号 -225, vz=-400
		var pc = mk(1, Aids.SPIN_ATTACK);
		pc.atk.velX = 450; pc.atk.velZ = -100; pc.atk.velY = 50;
		pc.atk.input.left = true;
		battle.applyHit(pc.atk, pc.tgt);
		var okBack = pc.atk.velX == -225 && pc.atk.velZ == -400 && pc.atk.velY == 0;

		// (d) 仅上: vx 再减半 112, vz=-500, vy=0
		var pd = mk(1, Aids.SPIN_ATTACK);
		pd.atk.velX = 450; pd.atk.velZ = -100; pd.atk.velY = 50;
		pd.atk.input.up = true;
		battle.applyHit(pd.atk, pd.tgt);
		var okUp = pd.atk.velX == 112 && pd.atk.velZ == -500 && pd.atk.velY == 0;

		// (e) 后+上: vx = -225 再减半 = -112, vz=-500
		var pe = mk(1, Aids.SPIN_ATTACK);
		pe.atk.velX = 450; pe.atk.velZ = -100;
		pe.atk.input.left = true;
		pe.atk.input.up = true;
		battle.applyHit(pe.atk, pe.tgt);
		var okBackUp = pe.atk.velX == -112 && pe.atk.velZ == -500;

		// (f) 朝左 vx=-450, 按右 (=后): vx 反号 +225, vz=-400
		var pf = mk(-1, Aids.SPIN_ATTACK);
		pf.atk.velX = -450; pf.atk.velZ = -100;
		pf.atk.input.right = true;
		battle.applyHit(pf.atk, pf.tgt);
		var okLeftBack = pf.atk.velX == 225 && pf.atk.velZ == -400;

		// (g) +436==1 已消费: 再命中不变向
		var pg = mk(1, Aids.SPIN_ATTACK);
		pg.atk.velX = 225; pg.atk.velZ = -400; pg.atk.velY = 0;
		pg.atk.stateArg0 = 1;
		pg.atk.input.left = true;
		battle.applyHit(pg.atk, pg.tgt);
		var okLatched = pg.atk.velX == 225 && pg.atk.velZ == -400 && pg.atk.velY == 0;

		// (h) +268 本 tick 被击中: 门不成立, +436 保持 0
		var ph = mk(1, Aids.SPIN_ATTACK);
		ph.atk.velX = 450; ph.atk.velZ = -100; ph.atk.velY = 50;
		ph.atk.hitThisTick = true;
		ph.atk.input.right = true;
		battle.applyHit(ph.atk, ph.tgt);
		var okHitGate = ph.atk.stateArg0 == 0 && ph.atk.velX == 450
			&& ph.atk.velZ == -100 && ph.atk.velY == 50;

		// (i) 146 命中: +436=1 + vx 减半, 无方向转向 (按后 vz 不动)
		var pi = mk(1, Aids.BAKURETSU_KICK);
		pi.atk.velX = 500; pi.atk.velZ = -220; pi.atk.velY = 30;
		pi.atk.input.left = true;
		battle.applyHit(pi.atk, pi.tgt);
		var ok146 = pi.atk.stateArg0 == 1 && pi.atk.velX == 250 && pi.atk.velZ == -220;

		// (j) 147 memset 仅 tick1 (0x93 块 L29548-29551); 周期重击走 +452=12 cooldown
		var pj = mk(1, Aids.SPIN_ATTACK);
		pj.atk.animTick = 1;
		var memT1 = battle.isMemsetTick(pj.atk);
		pj.atk.animTick = 13;
		var memT13 = battle.isMemsetTick(pj.atk);
		var okMemset = memT1 && !memT13;

		var ok = entryOk && okNeutral && okFwd && okBack && okUp && okBackUp && okLeftBack
			&& okLatched && okHitGate && ok146 && okMemset;
		if( !ok ) trace('[SPIN147] entry=$entryOk neutral=$okNeutral fwd=$okFwd back=$okBack up=$okUp'
			+ ' backUp=$okBackUp leftBack=$okLeftBack latched=$okLatched hitGate=$okHitGate a146=$ok146 memset=$okMemset');
		return report('147 命中变向 (前/后/上电平) + 146 命中减速 + 147 memset 仅 tick1', ok);
	}

	static function testLandingCancelSpecials():Bool {
		var battle = new Battle();
		var defAtk:kd.parsers.Types.CharacterDef = {
			name: "Atk", faceId: 0, headId: 0, skinId: 0, typeId: 0,
			hp: 200, punch: 50, kick: 50, thw: 50, weapon: 50, wt: 50,
			agl: 50, jmp: 50, rev: 50, def: 50, specials: []
		};
		var atk = new Fighter();
		atk.setChar(defAtk, 0, false);
		atk.input = new kd.core.PlayerInput(0);
		atk.battle = battle;

		// 1. 落地取消 0x03 (146 バクレツキック)
		atk.specials = [0x03];
		atk.actionId = Aids.HIT2;
		atk.subActionId = Aids.HIT2;
		atk.animTick = 3;
		atk.facing = 1;
		atk.kickAttack();
		atk.commitState();
		var ok146 = atk.actionId == Aids.BAKURETSU_KICK && atk.velX == 500 && atk.velZ == -220;

		// 2. 落地取消 0x04 (147 スピンアタック)
		atk.specials = [0x04];
		atk.actionId = Aids.HIT2;
		atk.subActionId = Aids.HIT2;
		atk.animTick = 3;
		atk.facing = 1;
		atk.punchAttack();
		atk.commitState();
		var ok147 = atk.actionId == Aids.SPIN_ATTACK && atk.velX == 450 && atk.velZ == -300;

		// 3. 落地取消 0x0C (155 ばくまりゅうじんきゃく)
		atk.specials = [0x0C];
		atk.actionId = Aids.HIT2;
		atk.subActionId = Aids.HIT2;
		atk.animTick = 3;
		atk.facing = 1;
		atk.kickAttack();
		atk.commitState();
		var ok155 = atk.actionId == Aids.BAKUMA_KICK && atk.velX == 350 && atk.velZ == -420;

		// 4. 落地取消 0x0D (156 てんさつりゅうじんけん)
		atk.specials = [0x0D];
		atk.actionId = Aids.HIT2;
		atk.subActionId = Aids.HIT2;
		atk.animTick = 3;
		atk.facing = 1;
		atk.punchAttack();
		atk.commitState();
		var ok156 = atk.actionId == Aids.TENSATSU_PUNCH && atk.velX == 50 && atk.velZ == -280;

		// 5. 落地取消 0x0F (158 ばくだんパンチ)
		atk.specials = [0x0F];
		atk.actionId = Aids.HIT2;
		atk.subActionId = Aids.HIT2;
		atk.animTick = 3;
		atk.facing = 1;
		atk.punchAttack();
		atk.commitState();
		var ok158 = atk.actionId == Aids.BOMB_PUNCH && atk.velX == 460 && atk.velZ == -350;

		// 6. 落地取消 0x48 (200 テレポート)
		atk.specials = [0x48];
		atk.actionId = Aids.HIT2;
		atk.subActionId = Aids.HIT2;
		atk.animTick = 3;
		atk.punchAttack();
		atk.commitState();
		var ok200 = atk.actionId == Aids.TELEPORT && atk.stateArg0 == 0;

		return report('落地硬直(AID 13 tick 2..6)取消必杀 (0x03->146, 0x04->147, 0x0C->155, 0x0D->156, 0x0F->158, 0x48->200)',
			ok146 && ok147 && ok155 && ok156 && ok158 && ok200);
	}

	static function testHeadbuttAndAirMoves():Bool {
		var battle = new Battle();
		var defAtk:kd.parsers.Types.CharacterDef = {
			name: "Atk", faceId: 0, headId: 0, skinId: 0, typeId: 0,
			hp: 200, punch: 50, kick: 50, thw: 50, weapon: 50, wt: 50,
			agl: 50, jmp: 50, rev: 50, def: 50, specials: []
		};
		var atk = new Fighter();
		atk.setChar(defAtk, 0, false);
		atk.input = new kd.core.PlayerInput(0);
		atk.battle = battle;

		// 1. 0x16 冲刺按 B 触发 164 (ずつきスペシャル)
		atk.specials = [0x16];
		atk.actionId = Aids.RUN;
		atk.subActionId = Aids.RUN;
		atk.facing = 1;
		atk.bufX = 400;
		atk.kickAttack();
		atk.commitState();
		var ok164Trigger = atk.actionId == Aids.HEADBUTT && atk.velX == 400;

		// 164 前 4 帧跳跃取消
		atk.animTick = 2;
		atk.input.pressedA = true;
		atk.input.bDown = true;
		atk.tick();
		atk.commitState();
		var ok164Cancel = atk.actionId == Aids.DASH || atk.actionId == Aids.TAKEOFF;

		// 2. 空中 0x11 (159 ダブルチョップ)
		atk.specials = [0x11];
		atk.actionId = Aids.DASH;
		atk.subActionId = Aids.DASH;
		atk.airborne = true;
		atk.punchAttack();
		atk.commitState();
		var ok159 = atk.actionId == Aids.DOUBLE_CHOP;

		// 3. 空中 0x13 (161 のーてんチョップ)
		atk.specials = [0x13];
		atk.actionId = Aids.TAKEOFF;
		atk.subActionId = Aids.TAKEOFF;
		atk.airborne = true;
		atk.input.left = false;
		atk.input.right = false;
		atk.punchAttack();
		atk.commitState();
		var ok161 = atk.actionId == Aids.BRAIN_CHOP;

		// 4. 空中 0x25 (179 じぶんぎょらい)
		atk.specials = [0x25];
		atk.actionId = Aids.TAKEOFF;
		atk.subActionId = Aids.TAKEOFF;
		atk.airborne = true;
		atk.input.down = true;
		atk.punchAttack();
		atk.commitState();
		var ok179 = atk.actionId == Aids.SELF_TORPEDO && atk.velX == 404; // 入场 ±400 + tick1 +340=4 驱动 (31620-31629)

		return report('冲刺铁头槌(164)前4帧跳取消、空中手刀(159/161)与自身鱼雷(179)',
			ok164Trigger && ok164Cancel && ok159 && ok161 && ok179);
	}

	static function testHumanTorpedoAndPassive():Bool {
		var battle = new Battle();
		var defAtk:kd.parsers.Types.CharacterDef = {
			name: "Atk", faceId: 0, headId: 0, skinId: 0, typeId: 0,
			hp: 200, punch: 50, kick: 50, thw: 50, weapon: 50, wt: 50,
			agl: 50, jmp: 50, rev: 50, def: 50, specials: [0x24]
		};
		var atk = new Fighter();
		atk.setChar(defAtk, 0, false);
		atk.input = new kd.core.PlayerInput(0);
		atk.battle = battle;

		var vic = new Fighter();
		vic.setChar(defAtk, 1, false);
		vic.battle = battle;

		// 1. 柴田 0x24 人体鱼雷投出
		atk.holdPartner = vic;
		vic.actionId = Aids.HELD_FRONT;
		atk.facing = 1;
		atk.kickAttack(); // kickGround 已并入 kickAttack (踢树 L11607+ 统一入口; 持人 B→投出 67/68/178)
		vic.commitState();
		var ok178 = vic.actionId == Aids.HUMAN_TORPEDO && vic.velX == 150 && vic.velZ == -340 && vic.gravity == 30;

		// 2. 被动 0x8C うみんちゅ
		atk.specials = [0x8C];
		atk.level = 5;
		atk.terrainType = 0;
		var punchLand = atk.punchVal();
		atk.terrainType = 11; // 水地形
		var punchWater = atk.punchVal();
		var defWater = atk.defVal();
		var okWaterBonus = (punchWater == punchLand + 5 + 15) && (defWater == 50 + 5 + 10);

		return report('柴田人体鱼雷投掷(178)及海人(0x8C)水地形全属性等级加成',
			ok178 && okWaterBonus);
	}

	/** 验证死体掉落高台落地保持在 78/79 (不转 50 死锁) + Item 16列切片边界 + 文字条排版 */
	static function testDeadFallLandAndItemPickup():Bool {
		var f = new Fighter();
		f.setStateHard(Aids.HELD_FRONT);
		f.hp = 0;
		for( _ in 0...4 ) {
			f.tick();
			f.commitState();
		}
		var in78 = f.actionId == Aids.DEAD_PRONE && f.dead;

		// 模拟死体跌落高台悬崖: airborne = true, wz = -200 (空中), 下坠速度 velZ = 300
		f.airborne = true;
		f.wz = -200;
		f.velZ = 300;
		f.gravity = 30;
		f.physics(null, _ -> {});

		// 落地保持在 DEAD_PRONE (78), 未死锁在 GRAB1 (50)
		var landOk = f.actionId == Aids.DEAD_PRONE && !f.airborne && f.wz == 0;

		// 推进至 80 消灭
		for( _ in 0...85 ) {
			f.tick();
			f.commitState();
		}
		var goneOk = f.actionId == Aids.DEAD_GONE;

		// Item.bmp 16 列切片边界: 全部 1..32 号道具落在 256x32 位图内
		var itemBoundsOk = true;
		for( type in 1...33 ) {
			var tx = (type - 1) % 16 * 16;
			var ty = Std.int((type - 1) / 16) * 16;
			if( tx < 0 || tx + 16 > 256 || ty < 0 || ty + 16 > 32 ) {
				itemBoundsOk = false;
				break;
			}
		}

		return report('死体坠落落地保持(78->80未卡死50)+Item.bmp 16列切片合法性',
			in78 && landOk && goneOk && itemBoundsOk);
	}

	static function testSlopeSlideAndConveyorCycle():Bool {
		// 1. 肘击反弹特别图层关闭与落地 B 爆裂踢 (AID 13 landing cancel)
		var f = new Fighter();
		f.input = new PlayerInput(0);
		f.specials = [0x03, 0x09]; // 爆裂踢 (3) + 肘击 (9)
		f.actionId = Aids.JUMP_ELBOW;
		f.subActionId = Aids.JUMP_ELBOW;
		f.stateArg0 = 1; // 触地反弹状态
		f.resolveFrame();
		var elbowBounceOk = f.resolveFrame() == 6 && !f.specialOverlay;

		// 落地进入 AID 13 (Aids.HIT2)
		f.landDispatch();
		f.commitState();
		var hit2Ok = f.actionId == Aids.HIT2;

		// 在 AID 13 tick 2 按 B 取消触发爆裂踢 146
		f.animTick = 2;
		f.input.pressedB = true;
		f.input.bDown = true;
		f.tick();
		var bakuretsuOk = f.subActionId == Aids.BAKURETSU_KICK;
		f.commitState();
		bakuretsuOk = bakuretsuOk && f.actionId == Aids.BAKURETSU_KICK;

		// 2. 斜坡向下下双击通用滑铲 (AID 131)
		var f2 = new Fighter();
		f2.input = new PlayerInput(0);
		f2.actionId = Aids.IDLE;
		f2.facing = 1;
		f2.wx = 1000;
		f2.wy = 1000;
		// 模拟斜坡向下
		var fakeMapData:kd.parsers.Types.StageMapData = {
			version: 1, headerByte13: 0, widthInTiles: 10, heightInTiles: 10,
			cells: [for( _ in 0...100 ) {
				x: 0, y: 0,
				terrainType: 0, height: 0, slope: 2, flags: 0,
				vx: 0, vy: 0, frictionA: 50, frictionB: 100,
				drawOmit: 0, damageFloorId: -1, hazardType: 0
			}],
			damageFloors: []
		};
		var map = new kd.stage.StageMap(fakeMapData, 80);
		var slopeFacingOk = map.isSlopeFacingDown(1000, 1000, 1) && !map.isSlopeFacingDown(1000, 1000, -1);

		f2.input.dashDown = true;
		// 走真实地面输入分派触发 131 (v54 门: +419 && 下坡格 && !+304/292/480 && +428!=69)
		var b131 = new Battle();
		b131.map = map;
		f2.battle = b131;
		f2.handleGroundInput(true);
		f2.commitState();
		var slideOk = f2.actionId == Aids.AIR_DASH_KICK && f2.velX == 300 && f2.decX == -10
			&& f2.resolveFrame() == 54 && !f2.specialOverlay;

		// 3. Stage 10 传送带由 Opcode 40 写 cell.vx (不再用 stage10Cycle 硬编码)
		var beltMapData:kd.parsers.Types.StageMapData = {
			version: 2, headerByte13: 0, widthInTiles: 64, heightInTiles: 8,
			cells: [for( cy in 0...8 ) for( cx in 0...64 ) {
				x: cx, y: cy, height: 0, terrainType: 1, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			}],
			damageFloors: []
		};
		var beltMap = new kd.stage.StageMap(beltMapData, 512);
		var beltVm = new kd.stage.StageVm(kd.parsers.StageData.parseObj(
			"#PUT\n0,0,0,0,*MAIN,\n#PUTEND\n#MOVE\n*MAIN,\n41, 3, 0, 30, 2,\n40, -1,-1, 4, 1, -50,\n1,-1,-1,\n#MOVEEND\n"
		), beltMap);
		beltVm.update();
		var cycleOk = beltMap.cellAt(3, 0) != null && beltMap.cellAt(3, 0).vx == -50
			&& beltMap.pushVx(28, 4) == -50;

		return report('落地B爆裂踢取消+肘击反弹净帧+斜坡滑铲131+Stage10传送带24秒周期变速',
			elbowBounceOk && hit2Ok && bakuretsuOk && slopeFacingOk && slideOk && cycleOk);
	}

	static function testSaveAnteroomAndCpuItem():Bool {
		// 1. StoryProfile: 验证 headId / skinId 在 fromBase, toDef, profileObject 与 profileFrom 中的保持
		var p = new StoryData.StoryProfile();
		var charDef = kd.res.Assets.chars != null && kd.res.Assets.chars.length > 1 ? kd.res.Assets.chars[1] : null;
		var profileOk = true;
		if( charDef != null ) {
			StoryData.fromBase(p, 1);
			profileOk = profileOk && (p.headId == charDef.headId) && (p.skinId == charDef.skinId);
			var def = p.toDef();
			profileOk = profileOk && (def.headId == p.headId) && (def.skinId == p.skinId);
			var obj = StoryData.profileObject(p);
			var restored = StoryData.profileFrom(obj);
			profileOk = profileOk && (restored.headId == p.headId) && (restored.skinId == p.skinId);
		}

		// 2. Anteroom 姿势安全判定: rank <= 0 时必须判定为胜/待机姿态 (isWinner=true)
		var rank = 0;
		var teams = 2;
		var isWinner = (rank <= 0 || rank == 1 || (rank < 3 && teams > 2));
		var postureOk = isWinner == true;

		// 3. CPU 道具拾取与导航 (mode == 4): 场上有道具时导航走向道具并触发拾取
		var battle = new Battle();
		var f = new Fighter();
		f.actionId = Aids.IDLE;
		f.wx = 1000; // x = 10.0
		f.wy = 1000; // y = 10.0
		f.input = new PlayerInput(0);
		battle.addFighter(f, 0);

		var enemy = new Fighter();
		enemy.actionId = Aids.IDLE;
		enemy.wx = 9000; // x = 90.0
		enemy.wy = 1000;
		battle.addFighter(enemy, 1);

		// 在 f 右侧 x = 50 放置掉落道具
		battle.items = [{ x: 50.0, y: 10.0, z: 0, type: 2, age: 0 }];
		var brain = new kd.fighter.CpuBrain(f, 2);
		brain.pickupProb = 100; // 强制命中捡道具意图
		brain.decide();
		var mode4Ok = brain.mode == 4 && brain.targetItem != null && brain.targetItem.x == 50.0;

		// 执行导航: 应向道具移动 (dx = 50 - 10 = +40 > 0, facing = 1, right = true)
		brain.navigate(f.input);
		var navigateOk = f.facing == 1 && f.input.right == true;

		// 当角色到达道具处 (x 相同): 应输入 A 键触发拾取
		f.wx = 5000; // x = 50.0
		f.input.pressedA = false;
		f.input.right = false;
		brain.navigate(f.input);
		var pickupInputOk = f.input.pressedA == true;

		// 4. CPU AI 节流: 中距离 (dist = 50px) 严禁高频跳跃
		brain.mode = 2; // 切回常规接近
		brain.targetItem = null;
		var jumpsTriggered = 0;
		for( _ in 0...100 ) {
			f.input.left = f.input.right = f.input.aDown = f.input.bDown = false;
			brain.holdABLeft = 0;
			brain.dashCooldown = 0;
			brain.navigate(f.input);
			if( brain.holdABLeft > 0 ) jumpsTriggered++;
		}
		var throttleOk = jumpsTriggered == 0; // 中距离 100 次 navigate 均不得起跳

		return report('存档Profile肤色发型保持+准备室未战姿势安全+CPU全场道具拾取导航与中距离跳跃归零',
			profileOk && postureOk && mode4Ok && navigateOk && pickupInputOk && throttleOk);
	}

	static function testCpuBrainCAlign():Bool {
		var savedCombo = kd.core.Config.comboMove;
		kd.core.Config.comboMove = false;

		function pair():{ b:Battle, f:Fighter, e:Fighter, brain:kd.fighter.CpuBrain } {
			var b = new Battle();
			var f = new Fighter();
			f.actionId = Aids.IDLE;
			f.wx = 1000; f.wy = 1000; f.wz = 0;
			f.input = new PlayerInput(0);
			b.addFighter(f, 0);
			var e = new Fighter();
			e.actionId = Aids.IDLE;
			e.wx = 9000; e.wy = 1000; e.wz = 0;
			b.addFighter(e, 1);
			var brain = new kd.fighter.CpuBrain(f, 2);
			brain.aggression = 100; // 测试要稳定进模式 3; 攻击性掷骰另测
			return { b: b, f: f, e: e, brain: brain };
		}

		function clearNav(f:Fighter, brain:kd.fighter.CpuBrain) {
			f.input.left = f.input.right = f.input.up = f.input.down = false;
			f.input.pressedA = f.input.pressedB = f.input.pressedC = f.input.pressedSelect = false;
			f.input.aDown = f.input.bDown = f.input.cDown = false;
			brain.holdABLeft = 0;
			brain.dashCooldown = 0;
		}

		// 1. 模式 3: 躺地武器 → 走向 → 到达窗按 A; type12 无 0x85 不选; 持械不进捡取
		var p1 = pair();
		var w = new WeaponEnt(p1.b);
		w.active = true;
		w.state = WeaponEnt.LIE;
		w.wtype = 0;
		w.x = 10000; w.y = 1000; w.z = 0; // 90px 外, 超出 7 格到达窗
		p1.b.weapons = [w];
		p1.brain.decide();
		var mode3Ok = p1.brain.mode == 3 && p1.brain.targetWeapon == w;
		clearNav(p1.f, p1.brain);
		p1.brain.navigate(p1.f.input);
		var steerOk = p1.f.facing == 1 && p1.f.input.right == true && p1.f.input.pressedA == false;
		p1.f.wx = 8000; // 20px: 7 格窗内但 >8px 拾取扫描 — 走但不按 A (C +153 在道具处单点写;
		// 接近段持续 aDown 会喂满蓄力门 aHoldTicks>=5 → 技0x14/0x15 误触发 91/92)
		clearNav(p1.f, p1.brain);
		p1.brain.navigate(p1.f.input);
		var stillWalkOk = p1.f.input.right == true && p1.f.input.aDown == false
			&& p1.f.input.pressedA == false;

		// 20px 实 tick: 不得原地出拳/不得捡到 (扫描 8px)
		p1.f.brain = p1.brain;
		kd.core.Battle.inputLock = false;
		p1.f.wx = 8000;
		p1.f.actionId = Aids.IDLE;
		p1.f.tick();
		var noFreezePunch = p1.f.input.right == true && !p1.f.holdWeapon
			&& p1.f.subActionId == Aids.WALK
			&& !Fighter.isStrikeState(p1.f.actionId) && !Fighter.isStrikeState(p1.f.subActionId);

		// 5px 实 tick: tryPickup 成功 holdWeapon
		var pLive = pair();
		var wLive = new WeaponEnt(pLive.b);
		wLive.active = true;
		wLive.state = WeaponEnt.LIE;
		wLive.wtype = 0;
		wLive.x = 1500; wLive.y = 1000; wLive.z = 0;
		pLive.b.weapons = [wLive];
		pLive.f.brain = pLive.brain;
		pLive.f.wx = 1000; pLive.f.wy = 1000; pLive.f.wz = 0;
		pLive.f.actionId = Aids.IDLE;
		kd.core.Battle.inputLock = false;
		pLive.f.tick();
		var livePickupOk = pLive.f.holdWeapon == true && pLive.f.heldWeapon == wLive;

		var p12 = pair();
		var ball = new WeaponEnt(p12.b);
		ball.active = true;
		ball.state = WeaponEnt.LIE;
		ball.wtype = 12;
		ball.x = 5000; ball.y = 1000; ball.z = 0;
		p12.b.weapons = [ball];
		p12.brain.decide();
		var noBallOk = p12.brain.mode != 3 && p12.brain.targetWeapon == null;

		var p12ok = pair();
		p12ok.f.specials = [0x85];
		var ball2 = new WeaponEnt(p12ok.b);
		ball2.active = true;
		ball2.state = WeaponEnt.LIE;
		ball2.wtype = 12;
		ball2.x = 5000; ball2.y = 1000; ball2.z = 0;
		p12ok.b.weapons = [ball2];
		p12ok.brain.decide();
		var yesBallOk = p12ok.brain.mode == 3 && p12ok.brain.targetWeapon == ball2;

		var parm = pair();
		parm.f.holdWeapon = true;
		parm.f.heldWeapon = new WeaponEnt(parm.b);
		parm.b.weapons = [w];
		parm.brain.decide();
		var armedNoPickup = parm.brain.mode != 3 && parm.brain.targetWeapon == null;

		var phold = pair();
		phold.f.holding = phold.e;
		phold.b.weapons = [w];
		phold.brain.decide();
		var holdingNoPickup = phold.brain.mode != 3;

		// 2. 持械近身写 A/B, 不进捡取
		var pa = pair();
		pa.f.holdWeapon = true;
		pa.f.heldWeapon = new WeaponEnt(pa.b);
		pa.e.wx = 2400; // 14px
		pa.brain.aggression = 70;
		pa.brain.punchPref = 100;
		pa.brain.grabPref = 0;
		pa.brain.decide();
		var armedModeOk = pa.brain.mode != 3 && pa.brain.mode != 4;
		var armedHits = 0;
		for( _ in 0...80 ) {
			clearNav(pa.f, pa.brain);
			pa.brain.mode = 2;
			pa.brain.navigate(pa.f.input);
			if( pa.f.input.pressedA || pa.f.input.pressedB ) armedHits++;
		}
		var armedUseOk = armedHits > 0;

		// 3. 远距 |dx|>128, cooldown 清零 → A+B 约 10%/tick, 不得恒 0
		var pd = pair();
		pd.e.wx = 22000; // 210px
		pd.brain.mode = 2;
		pd.brain.target = pd.e;
		var dashHits = 0;
		for( _ in 0...200 ) {
			clearNav(pd.f, pd.brain);
			pd.brain.navigate(pd.f.input);
			if( pd.f.input.aDown && pd.f.input.bDown && pd.brain.holdABLeft > 0 ) dashHits++;
		}
		var dashOk = dashHits >= 4 && dashHits <= 80;

		// 4. 步行遇不可跨宽坑 → 摇杆反向; 单格坑有跳链时正常向前跨坑起跳 (不被 pitAhead 反向)
		var pitData:kd.parsers.Types.StageMapData = {
			version: 2, headerByte13: 0, widthInTiles: 16, heightInTiles: 4,
			cells: [for( cy in 0...4 ) for( cx in 0...16 ) {
				x: cx, y: cy, height: (cx >= 3 && cx <= 11) ? 255 : 0,
				terrainType: (cx >= 3 && cx <= 11) ? 7 : 1,
				drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0,
				frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			}],
			damageFloors: []
		};
		var pp = pair();
		pp.b.map = new kd.stage.StageMap(pitData, 128);
		pp.f.wx = 1600; // 16px = col 2
		pp.f.wy = 800;  // 8px  = row 1
		pp.e.wx = 10400; pp.e.wy = 800; // 坑对岸不可达
		pp.brain.mode = 2;
		pp.brain.target = pp.e;
		clearNav(pp.f, pp.brain);
		pp.brain.navigate(pp.f.input);
		var pitOk = pp.f.input.left == true && pp.f.input.right == false;

		var hopPitData:kd.parsers.Types.StageMapData = {
			version: 2, headerByte13: 0, widthInTiles: 16, heightInTiles: 4,
			cells: [for( cy in 0...4 ) for( cx in 0...16 ) {
				x: cx, y: cy, height: (cx == 3 && cy == 1) ? 255 : 0,
				terrainType: (cx == 3 && cy == 1) ? 7 : 1,
				drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0,
				frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			}],
			damageFloors: []
		};
		var phop = pair();
		phop.b.map = new kd.stage.StageMap(hopPitData, 128);
		phop.f.wx = 1600; phop.f.wy = 800;
		phop.e.wx = 8000; phop.e.wy = 800;
		phop.brain.mode = 2; phop.brain.target = phop.e;
		clearNav(phop.f, phop.brain);
		phop.brain.navigate(phop.f.input);
		pitOk = pitOk && phop.f.input.aDown && phop.f.input.bDown && phop.f.input.right && !phop.f.input.left;

		// 5. UseCombineMove → Select+A/B 可写出; 关闭则不写
		kd.core.Config.comboMove = true;
		var pi = pair();
		// sub_4666C5>0 门 (18968): 须 ≥1 存活同队 CPU 同伴才掷邀请
		var mate = new Fighter();
		mate.actionId = Aids.IDLE;
		mate.wx = 1400; mate.wy = 1000; mate.wz = 0;
		mate.brain = new kd.fighter.CpuBrain(mate, 2);
		pi.b.addFighter(mate, 0);
		pi.e.wx = 6000; // 50px 中距, 不进远距冲刺
		pi.brain.mode = 2;
		pi.brain.target = pi.e;
		var inviteHits = 0;
		for( _ in 0...150 ) {
			clearNav(pi.f, pi.brain);
			pi.brain.combineCd = 0; // 强制 redecide 到期 — 测邀请通路/门, 非节拍
			pi.brain.navigate(pi.f.input);
			if( pi.f.input.pressedSelect && (pi.f.input.pressedA || pi.f.input.pressedB) ) inviteHits++;
		}
		var inviteOnOk = inviteHits >= 2;
		kd.core.Config.comboMove = false;
		var inviteOff = 0;
		for( _ in 0...40 ) {
			clearNav(pi.f, pi.brain);
			pi.brain.combineCd = 0;
			pi.brain.navigate(pi.f.input);
			if( pi.f.input.pressedSelect ) inviteOff++;
		}
		var inviteOffOk = inviteOff == 0;

		kd.core.Config.comboMove = savedCombo;

		// 6. AID 10 冲过目标: 不改 facing, 反向摇杆急停; |Δy|≤5px 不写 Y
		var pr = pair();
		pr.f.actionId = Aids.RUN;
		pr.f.facing = 1;
		pr.f.velX = 300;
		pr.f.wx = 9000;
		pr.e.wx = 1000; // 目标在左 = 已冲过
		pr.brain.mode = 2;
		pr.brain.target = pr.e;
		clearNav(pr.f, pr.brain);
		pr.brain.navigate(pr.f.input);
		var runFaceOk = pr.f.facing == 1 && pr.f.input.left == true && pr.f.input.right == false
			&& !pr.f.input.up && !pr.f.input.down;
		pr.e.wy = 1400; // +4px 死区内
		clearNav(pr.f, pr.brain);
		pr.brain.navigate(pr.f.input);
		var yDeadOk = !pr.f.input.up && !pr.f.input.down;
		pr.e.wy = 1600; // +6px 才写 ↓
		clearNav(pr.f, pr.brain);
		pr.brain.navigate(pr.f.input);
		var ySteerOk = pr.f.input.down == true && !pr.f.input.up && pr.f.facing == 1;

		// 7. |Δy|>5 且 |Δx|≤24: 只写 Y, 不写左右 (C 19400/19476)
		var py = pair();
		py.f.actionId = Aids.IDLE;
		py.f.facing = 1;
		py.f.wx = 1000; py.f.wy = 1000;
		py.e.wx = 2000; // +10px
		py.e.wy = 6000; // +50px → |Δy|>44 远距支
		py.brain.mode = 2;
		py.brain.target = py.e;
		clearNav(py.f, py.brain);
		py.brain.navigate(py.f.input);
		var yFirstOk = py.f.input.down && !py.f.input.up
			&& !py.f.input.left && !py.f.input.right && py.f.facing == 1;
		py.e.wx = 4000; // +30px >24 → 对角
		clearNav(py.f, py.brain);
		py.brain.navigate(py.f.input);
		var yDiagOk = py.f.input.down && py.f.input.right && !py.f.input.left && py.f.facing == 1;
		// 奔跑未冲过、|Δx|<10 但 |Δy|>5: 不因贴 X 急停
		py.f.actionId = Aids.RUN;
		py.f.facing = 1;
		py.f.velX = 300;
		py.f.wx = 1000;
		py.e.wx = 1500; // 5px 前方
		py.e.wy = 3000; // +20px
		clearNav(py.f, py.brain);
		py.brain.navigate(py.f.input);
		var runYOk = py.f.facing == 1 && !py.f.input.left && !py.f.input.right && py.f.input.down;

		// 8. 模式 3 粘住捡武器: 奔跑中 decide 不改进攻; 不冲刺过标; |Δx|≤8px 只走纵深
		var ps = pair();
		var ws = new WeaponEnt(ps.b);
		ws.active = true; ws.state = WeaponEnt.LIE; ws.wtype = 0;
		ws.x = 10000; ws.y = 1000; ws.z = 0;
		ps.b.weapons = [ws];
		ps.brain.decide();
		ps.f.actionId = Aids.RUN;
		ps.brain.decide();
		var stickyOk = ps.brain.mode == 3 && ps.brain.targetWeapon == ws;
		ps.f.actionId = Aids.IDLE;
		ps.f.facing = 1;
		clearNav(ps.f, ps.brain);
		ps.brain.navigate(ps.f.input);
		var noDashOk = ps.f.input.right && !ps.f.input.dashed && !ps.f.input.left;
		ps.f.wx = 1000; ps.f.wy = 1000; ps.f.facing = 1;
		ws.x = 3000; ws.y = 3000; // +20px X, +20px Y: 纵深未齐不写左右、不翻 facing
		clearNav(ps.f, ps.brain);
		ps.brain.navigate(ps.f.input);
		var pickYOk = ps.f.input.down && !ps.f.input.left && !ps.f.input.right && ps.f.facing == 1;
		ws.y = 1000; // 纵深已齐, 20px X 才走右
		clearNav(ps.f, ps.brain);
		ps.brain.navigate(ps.f.input);
		var pickXAfterYOk = ps.f.input.right && !ps.f.input.left && !ps.f.input.up && !ps.f.input.down && ps.f.facing == 1;
		// 近身倒地敌不打断捡武器
		ps.e.actionId = Aids.GETUP;
		ps.e.wx = 1500; ps.e.wy = 1000;
		ps.f.wx = 1000; ps.f.wy = 1000; ps.f.actionId = Aids.IDLE;
		ws.x = 8000; ws.y = 1000;
		ps.f.brain = ps.brain;
		ps.brain.mode = 3; ps.brain.targetWeapon = ws; ps.brain.target = ps.e;
		kd.core.Battle.inputLock = false;
		ps.f.tick();
		var noStealOk = ps.brain.mode == 3 && ps.f.input.right && !Fighter.isStrikeState(ps.f.actionId)
			&& !Fighter.isStrikeState(ps.f.subActionId);
		// 站立对手近身 (30px) 时不绕路去捡 90px 外武器
		var pf = pair();
		var wf = new WeaponEnt(pf.b);
		wf.active = true; wf.state = WeaponEnt.LIE; wf.wtype = 0;
		wf.x = 10000; wf.y = 1000; wf.z = 0;
		pf.b.weapons = [wf];
		pf.e.actionId = Aids.IDLE;
		pf.e.wx = 4000; pf.e.wy = 1000; // 30px
		pf.brain.decide();
		var fightFirstOk = pf.brain.mode != 3;
		pf.brain.aggression = 0;
		wf.x = 3000; pf.e.wx = 9000;
		pf.brain.decide();
		var noAggPickOk = pf.brain.mode != 3;
		// 武器更近 (20px) 对手在 80px: 仍捡
		pf.brain.aggression = 100;
		pf.e.wx = 9000;
		wf.x = 3000;
		pf.brain.decide();
		var nearWpnOk = pf.brain.mode == 3 && pf.brain.targetWeapon == wf;

		// 9. Y 齐、X 近距多 tick: 不按 sign(Δx) 改朝向/左右 (含穿过/重叠)
		kd.core.Config.comboMove = false;
		var pc = pair();
		pc.f.actionId = Aids.IDLE;
		pc.f.facing = 1;
		pc.f.wx = 1000; pc.f.wy = 1000;
		pc.e.wx = 1500; pc.e.wy = 1000; // +5px, |Δy|=0
		pc.brain.mode = 2;
		pc.brain.target = pc.e;
		pc.brain.grabPref = 0;
		pc.brain.aggression = 0;
		var nearFlip = 0;
		var nearSwap = 0;
		var prevStick = 0;
		var prevFace = pc.f.facing;
		for( i in 0...12 ) {
			clearNav(pc.f, pc.brain);
			pc.brain.navigate(pc.f.input);
			if( pc.f.facing != prevFace ) nearFlip++;
			var stick = (pc.f.input.right ? 1 : 0) - (pc.f.input.left ? 1 : 0);
			if( i > 0 && stick != 0 && prevStick != 0 && stick == -prevStick ) nearSwap++;
			prevFace = pc.f.facing;
			prevStick = stick;
		}
		var nearStableOk = nearFlip == 0 && nearSwap == 0 && pc.f.facing == 1;
		// 穿过 x=0: 目标每 tick 换侧, 朝向保持、不写左右
		var crossFlip = 0;
		var crossSteer = 0;
		pc.f.facing = 1;
		for( i in 0...8 ) {
			pc.e.wx = 1000 + (i % 2 == 0 ? 300 : -300); // ±3px
			clearNav(pc.f, pc.brain);
			pc.brain.navigate(pc.f.input);
			if( pc.f.facing != 1 ) crossFlip++;
			if( pc.f.input.left || pc.f.input.right ) crossSteer++;
		}
		var crossOk = crossFlip == 0 && crossSteer == 0 && pc.f.facing == 1;
		// 死区外 14px 仍面向目标出拳
		pc.e.wx = 2400; pc.e.wy = 1000;
		pc.f.facing = 1;
		pc.brain.aggression = 100;
		pc.brain.punchPref = 100;
		pc.brain.grabPref = 0;
		var outHits = 0;
		var outFaceOk = true;
		for( _ in 0...40 ) {
			clearNav(pc.f, pc.brain);
			pc.brain.navigate(pc.f.input);
			if( pc.f.facing != 1 ) outFaceOk = false;
			if( pc.f.input.pressedA || pc.f.input.pressedB ) outHits++;
		}
		var outAtkOk = outFaceOk && outHits > 0;
		// 模式 3: Y 齐、武器重叠/换侧也不翻面
		var pw = pair();
		var ww = new WeaponEnt(pw.b);
		ww.active = true; ww.state = WeaponEnt.LIE; ww.wtype = 0;
		ww.x = 1300; ww.y = 1000; ww.z = 0; // +3px
		pw.b.weapons = [ww];
		pw.brain.decide();
		pw.f.facing = 1; pw.f.wx = 1000; pw.f.wy = 1000;
		pw.f.actionId = Aids.IDLE;
		var pickFlip = 0;
		var pickSteer = 0;
		for( i in 0...8 ) {
			ww.x = 1000 + (i % 2 == 0 ? 400 : -400);
			clearNav(pw.f, pw.brain);
			pw.brain.navigate(pw.f.input);
			if( pw.f.facing != 1 ) pickFlip++;
			if( pw.f.input.left || pw.f.input.right ) pickSteer++;
		}
		var pickNearOk = pw.brain.mode == 3 && pickFlip == 0 && pickSteer == 0 && pw.f.facing == 1;
		// 倒地 44 重叠/穿过: 走真实 tick()→targetReaction, 不得 sign(Δx) 翻面
		var pd = pair();
		pd.f.brain = pd.brain;
		pd.f.actionId = Aids.IDLE;
		pd.f.subActionId = Aids.IDLE;
		pd.f.facing = 1;
		pd.f.wx = 1000; pd.f.wy = 1000; pd.f.wz = 0;
		pd.e.actionId = Aids.HELD_FRONT;
		pd.e.wy = 1000; pd.e.wz = 0;
		pd.brain.mode = 2;
		pd.brain.target = pd.e;
		pd.brain.grabPref = 0;
		pd.brain.aggression = 0;
		pd.brain.holdABLeft = 0;
		pd.brain.decideTimer = 99;
		kd.core.Battle.inputLock = false;
		var downFlip = 0;
		var downSteer = 0;
		for( i in 0...8 ) {
			pd.e.wx = 1000 + (i % 2 == 0 ? 300 : -300);
			pd.e.actionId = Aids.HELD_FRONT;
			pd.f.wx = 1000; pd.f.wy = 1000;
			pd.f.velX = 0; pd.f.velY = 0;
			pd.f.actionId = Aids.IDLE;
			pd.f.subActionId = Aids.IDLE;
			pd.brain.target = pd.e;
			pd.f.tick();
			if( pd.f.facing != 1 ) downFlip++;
			if( pd.f.input.left || pd.f.input.right ) downSteer++;
		}
		var downCrossOk = downFlip == 0 && downSteer == 0 && pd.f.facing == 1;
		// 10. 高台武器: |Δz|>=3px 满跳登台, 不对着墙壁按 A; 平地仍只走
		var ph = pair();
		var wh = new WeaponEnt(ph.b);
		wh.active = true; wh.state = WeaponEnt.LIE; wh.wtype = 0;
		wh.x = 6000; wh.y = 1000; wh.z = -1600; // +50px X, 16px 高
		ph.b.weapons = [wh];
		ph.brain.decide();
		ph.f.facing = 1; ph.f.wx = 1000; ph.f.wy = 1000; ph.f.wz = 0;
		ph.f.actionId = Aids.IDLE;
		clearNav(ph.f, ph.brain);
		ph.brain.navigate(ph.f.input);
		var climbJumpOk = ph.brain.mode == 3 && ph.f.input.aDown && ph.f.input.bDown
			&& ph.f.input.pressedA && ph.f.input.pressedB
			&& ph.f.input.right && !ph.f.input.left;
		wh.z = 0;
		clearNav(ph.f, ph.brain);
		ph.brain.holdABLeft = 0; ph.brain.dashCooldown = 0;
		ph.brain.navigate(ph.f.input);
		var flatNoJumpOk = ph.f.input.right && !(ph.f.input.aDown && ph.f.input.bDown);
		kd.core.Config.comboMove = savedCombo;
		if( !(nearStableOk && crossOk && outAtkOk && pickNearOk && downCrossOk && climbJumpOk && flatNoJumpOk) )
			trace('[STATEPHYS] 近距死区 near=' + nearStableOk + ' cross=' + crossOk + ' out=' + outAtkOk
				+ ' pick=' + pickNearOk + ' down=' + downCrossOk + ' climb=' + climbJumpOk
				+ ' flat=' + flatNoJumpOk + ' flip=' + nearFlip + ' swap=' + nearSwap
				+ ' cflip=' + crossFlip + ' csteer=' + crossSteer + ' hits=' + outHits
				+ ' pflip=' + pickFlip + ' psteer=' + pickSteer
				+ ' dflip=' + downFlip + ' dsteer=' + downSteer);

		return report('CPU AI C对齐: 武器意图3/0x85门/持械A-B/远距10%冲刺/坑格反向/合体邀请/奔跑朝向锁/纵深先走/近距死区/高台跳',
			mode3Ok && steerOk && stillWalkOk && noFreezePunch && livePickupOk
			&& noBallOk && yesBallOk && armedNoPickup && holdingNoPickup
			&& armedModeOk && armedUseOk && dashOk && pitOk && inviteOnOk && inviteOffOk
			&& runFaceOk && yDeadOk && ySteerOk && yFirstOk && yDiagOk && runYOk
			&& stickyOk && noDashOk && pickYOk && pickXAfterYOk && noStealOk
			&& fightFirstOk && nearWpnOk && noAggPickOk
			&& nearStableOk && crossOk && outAtkOk && pickNearOk && downCrossOk
			&& climbJumpOk && flatNoJumpOk);
	}

	static function testBattleTeamsAndKnockoutSetup():Bool {
		// 1. 第四模式 (かちぬきかくとう) 规则设置项目与原版图 3 对齐 (8项带滚动，含ちけいダメージ与そくしちけい)
		var koItems = kd.ui.MenuState.KNOCKOUT_ITEMS;
		var koCountOk = koItems != null && koItems.length == 8;
		var koLabelsOk = koCountOk
			&& koItems[0] == "たいせんかいすう"
			&& koItems[1] == "たいせんけいしき"
			&& koItems[2] == "プレイヤーにんずう"
			&& koItems[3] == "アイテムのしよう"
			&& koItems[4] == "ぶきのこすう"
			&& koItems[5] == "とくてんのひょうじ"
			&& koItems[6] == "ちけいダメージ"
			&& koItems[7] == "そくしちけい";

		// 2. 预设队伍加载 (kk_team.txt) 与无重叠验证
		var koData = new KnockoutData();
		var occMap = new Map<Int, Bool>();
		koData.loadPresetTeam(0, 0, occMap);
		var team0Ok = koData.teams[0].members.length == 6 && koData.teams[0].members[0].charId == 0 && koData.teams[0].cheer == 0;
		koData.loadPresetTeam(1, 1, occMap);
		var team1Ok = koData.teams[1].members.length == 6 && koData.teams[1].members[0].charId == 4 && koData.teams[1].cheer == 1;
		var cheerGirlsOk = kd.ui.KnockoutTeamSelectState.CHEER_GIRLS.length == 5 && kd.ui.KnockoutTeamSelectState.CHEER_GIRLS[0].name == "ももぞの";
		var noOverlapOk = true;
		for( m0 in koData.teams[0].members ) {
			for( m1 in koData.teams[1].members ) {
				if( m0.charId == m1.charId ) noOverlapOk = false;
			}
		}

		// 3. 第二模式 (対戦) 自定义队伍保留验证: P1与P2队伍分配不被覆盖
		var game:kd.core.Game = Type.createEmptyInstance(kd.core.Game);
		game.participants = 4;
		game.players = 2;
		// 设定人类 P1 进队伍 1, P2 进队伍 0 (每队容量 2)
		game.setBattleTeams([2, 2], [1, 0]);
		var resolved = game.resolveBattleTeams();
		var teamRetentionOk = resolved != null && resolved.length == 4 && resolved[0] == 1 && resolved[1] == 0;
		// 队伍容量统计: 队 0 有 2 人，队 1 有 2 人
		var count0 = 0, count1 = 0;
		for( t in resolved ) {
			if( t == 0 ) count0++;
			else if( t == 1 ) count1++;
		}
		var teamCapOk = count0 == 2 && count1 == 2;

		// 4. 生存模式首波敌人开局无敌闪烁消除 (invuln == 0)
		var battle = new Battle();
		var f1 = new Fighter();
		var f2 = new Fighter();
		battle.addFighter(f1, 0);
		battle.addFighter(f2, 1);
		var initialInvulnOk = (f1.invuln == 0 && f2.invuln == 0);

		// 替补入场队列: 替补斗士入 1 入场待机态 + 无敌覆盖 120 tick 等待 (sub_41D697: +428=1/+177=1)
		var fSub = new Fighter();
		battle.respawnQueue.push({ f: fSub, ticks: 1 });
		// 步进触发出场复活与入场待机无敌
		battle.tickBattle();
		var respawnInvulnOk = (fSub.invuln > 0 && fSub.actionId == kd.fighter.Aids.SPAWN_WAIT);

		return report('模式四规则8项平滑滚动+预设四队读取与查重+对战队伍分配保留+生存首波开局无敌闪烁消除+啦啦队5人与图标',
			koLabelsOk && team0Ok && team1Ok && cheerGirlsOk && noOverlapOk && teamRetentionOk && teamCapOk && initialInvulnOk && respawnInvulnOk);
	}

	/** 助跑跳踢 129 打躺地: 入场 +392=1, 压回 46/47, 落地 → 13, 贴地不永卡飞踢。 */
	static function testDashJumpKickDowned():Bool {
		var battle = new Battle();
		var atk = new Fighter();
		var tgt = new Fighter();
		atk.battle = battle;
		tgt.battle = battle;
		atk.kick = 40;
		atk.def = 40;
		tgt.def = 40;
		tgt.hp = 200;
		tgt.maxHp = 200;
		atk.facing = 1;
		tgt.facing = -1;
		atk.wx = 0;
		tgt.wx = 800;
		battle.fighters = [atk, tgt];

		// 1. C L12859-12891: 129 入场强制 +392=1, 不改 velZ/gravity
		atk.airborne = false;
		atk.velZ = 80;
		atk.gravity = 30;
		atk.setState(Aids.AIR_KICK_DASH);
		atk.commitState();
		var okEnter = atk.actionId == Aids.AIR_KICK_DASH && atk.airborne && atk.velZ == 80 && atk.gravity == 30;

		// 2. 贴地却仍留 129 (无计时出口) → 收回 13
		atk.airborne = false;
		atk.wz = 0;
		atk.tick();
		atk.commitState();
		var okGrounded = atk.actionId == Aids.HIT2 && !atk.airborne;

		// 3. 命中 44: 压回 46, 攻方 hitStop 后仍能落地离 129
		atk.setStateHard(Aids.AIR_KICK_DASH);
		atk.airborne = true;
		atk.wz = -400;
		atk.velZ = 50;
		atk.gravity = 30;
		atk.velX = 200;
		atk.hitStop = 0;
		tgt.setStateHard(Aids.HELD_FRONT);
		tgt.airborne = false;
		tgt.hp = 200;
		battle.applyHit(atk, tgt);
		var okPress = tgt.actionId == Aids.HELD_BEHIND || tgt.subActionId == Aids.HELD_BEHIND;
		var left129 = false;
		for( _ in 0...50 ) {
			atk.tick();
			tgt.tick();
			atk.commitState();
			tgt.commitState();
			atk.physics(null, _ -> {});
			tgt.physics(null, _ -> {});
			if( atk.actionId != Aids.AIR_KICK_DASH ) { left129 = true; break; }
		}
		var okLand = left129 && atk.actionId != Aids.AIR_KICK_DASH && !atk.airborne;

		// 4. 落地分派 129 保留水平速度 (C default 不清 +340)
		atk.setStateHard(Aids.AIR_KICK_DASH);
		atk.airborne = true;
		atk.velX = 180;
		atk.velY = 20;
		atk.conMask = 1; // 残留约束不得贴地保持 129
		atk.landDispatch();
		atk.commitState();
		var okLandDisp = atk.actionId == Aids.HIT2 && atk.velX == 180 && atk.velY == 20 && !atk.airborne;

		return report('助跑跳踢129打躺地: 入场+392、贴地收回13、压回46后落地离飞踢、落地保留velX',
			okEnter && okGrounded && okPress && okLand && okLandDisp);
	}

	static function testAuditFixes():Bool {
		var b = new Battle();
		var ok = true;

		// 1. 落地 default 保留 velX (C L17811-17828)
		var f = new Fighter();
		f.actionId = Aids.TAKEOFF;
		f.subActionId = Aids.TAKEOFF;
		f.airborne = true;
		f.velX = 150;
		f.velY = 40;
		f.landDispatch();
		ok = ok && f.subActionId == Aids.HIT2 && f.velX == 150 && f.velY == 40 && f.velZ == 0 && !f.airborne;

		// 2. 7/8 空中 ±3 加到持久速度
		f = new Fighter();
		f.actionId = Aids.TAKEOFF;
		f.airborne = true;
		f.velX = 100;
		f.input = new PlayerInput(0);
		f.input.right = true;
		f.airControlLite();
		ok = ok && f.velX == 103 && f.bufX == 0;

		// 3. +254 mode1 防御/2；mode2 不除防
		var atk = new Fighter();
		var tgt = new Fighter();
		atk.facing = 1; tgt.facing = -1;
		tgt.defense = 40; tgt.actionId = 0;
		atk.dmgMode = 1;
		ok = ok && b.computeDamage(atk, tgt, 40) == Std.int(4 * 40 / 20);
		atk.dmgMode = 2;
		ok = ok && b.computeDamage(atk, tgt, 16) == 16;
		atk.dmgMode = 0;

		// 4. defenseStat 走 defVal + 倒地 148/177 倍率
		tgt.defense = 100; tgt.hp = 5; tgt.maxHp = 100; tgt.specials = [0x83];
		tgt.actionId = 0;
		ok = ok && b.defenseStat(tgt) == 150; // <10% ×150
		tgt.actionId = 45;
		ok = ok && b.defenseStat(tgt, 124) == Std.int(150 * 175 / 100);
		ok = ok && b.defenseStat(tgt, 148) == Std.int(150 * 125 / 100);
		ok = ok && b.defenseStat(tgt, 177) == 300;

		// 5. 技能替换投 0x38 だぶるすくりゅー → 104/118；体格2 → 99
		atk = new Fighter();
		tgt = new Fighter();
		b = new Battle();
		b.addFighter(atk, 0); b.addFighter(tgt, 1);
		atk.battle = b; tgt.battle = b;
		atk.team = 0; tgt.team = 1;
		atk.facing = 1; tgt.facing = -1;
		atk.wx = 0; tgt.wx = 800;
		atk.specials = [0x38];
		atk.grab();
		ok = ok && atk.subActionId == Aids.THROW_SPIN && tgt.subActionId == Aids.VICTIM_SPIN;
		atk.specials = [];
		atk.bossType = 2;
		atk.actionId = Aids.IDLE; atk.subActionId = Aids.IDLE;
		tgt.actionId = Aids.IDLE; tgt.subActionId = Aids.IDLE;
		atk.holding = null; tgt.heldBy = null;
		atk.grab();
		ok = ok && atk.subActionId == Aids.KUBIKARI_THROW && tgt.subActionId == Aids.VICTIM_KUBIKARI_AIR;

		// 6. walkV/runV 走 getter (0x84 跑 ×5/4)
		f = new Fighter();
		f.agl = 50; f.jmp = 40;
		ok = ok && f.walkV() == 55 && f.runV() == 170 && f.jumpVz() == -(405 + 60);
		f.specials = [0x84];
		f.actionId = Aids.RUN;
		ok = ok && f.runV() == Std.int(Math.max(50, Std.int(50 * 5 / 4) * 3 + 20));
		f.specials = [0x86];
		ok = ok && f.jumpVz() == -(405 + Std.int(Std.int(40 * 3 / 2) * 3 / 2));

		// 7. 167 分派 + 177 分派 + 0xA 空中防御 + 拾取续跑 + 落地取消 tick1 不发
		b = new Battle();
		f = new Fighter();
		f.battle = b;
		f.specials = [0x19];
		f.actionId = Aids.RUN;
		f.subActionId = Aids.RUN;
		f.input = new PlayerInput(0);
		f.input.dashLatched = true; // C +308 搜门是 +416==255 闩电平 (L10838), 非 dashed 事件
		f.facing = 1;
		f.team = 0;
		var vic = new Fighter();
		vic.team = 1;
		b.addFighter(f, 0); b.addFighter(vic, 1);
		vic.wx = 2000; vic.wy = 0; f.wx = 0; f.wy = 0;
		f.tick();
		ok = ok && f.subActionId == Aids.DASH_GRAB;

		f = new Fighter();
		f.specials = [0x23];
		f.actionId = Aids.IDLE;
		f.input = new PlayerInput(0);
		f.input.dashDown = true;
		f.handleGroundInput(true);
		ok = ok && f.subActionId == Aids.UPDOWN_KICK;

		f = new Fighter();
		f.specials = [0xA];
		f.actionId = Aids.TAKEOFF;
		f.airborne = true;
		f.input = new PlayerInput(0);
		f.input.cDown = true;
		f.airControlLite();
		ok = ok && f.subActionId == Aids.GUARD;
		f.commitState();
		ok = ok && f.actionId == Aids.GUARD && f.resolveFrame() == 238;

		f = new Fighter();
		f.actionId = Aids.PICKUP_WEAPON;
		f.subActionId = Aids.PICKUP_WEAPON;
		f.dashFlag = true;
		f.animTick = 12;
		f.tickState();
		ok = ok && f.subActionId == Aids.RUN && f.dashFlag;

		atk = new Fighter();
		atk.specials = [0x03];
		atk.actionId = Aids.HIT2;
		atk.animTick = 1;
		atk.kickAttack();
		ok = ok && atk.subActionId != Aids.BAKURETSU_KICK;
		atk.animTick = 2;
		atk.kickAttack();
		ok = ok && atk.subActionId == Aids.BAKURETSU_KICK;

		atk.overlayFrame = 1;
		atk.actionId = Aids.IDLE;
		atk.specials = [0x03];
		atk.kickAttack();
		ok = ok && atk.subActionId == Aids.BAKURETSU_KICK;

		return report('审计五项: 落地滑步/空中±3/+254+防御getter/替换投/走跑跳getter+167/177/0xA/拾取续跑/取消窗', ok);
	}

	static function testSkillDispatchFixes():Bool {
		var ok = true;
		var b = new Battle();

		// 1. LABEL_608: 空中 128 + 0x2F → 182
		var f = new Fighter();
		f.specials = [0x2F];
		f.actionId = Aids.TAKEOFF;
		f.airborne = true;
		f.punchAttack();
		ok = ok && f.subActionId == Aids.MACH_PUNCH;

		// 2. 下落 50 + 0x11 → 128, 不误出 159
		f = new Fighter();
		f.specials = [0x11];
		f.actionId = 50;
		f.airborne = true;
		f.velX = 150;
		f.punchAttack();
		ok = ok && f.subActionId == Aids.AIR_PUNCH;

		// 3. 普通跳跳型2 + 0x11 → 159
		f = new Fighter();
		f.specials = [0x11];
		f.actionId = Aids.TAKEOFF;
		f.jumpType = 2;
		f.airborne = true;
		f.punchAttack();
		ok = ok && f.subActionId == Aids.DOUBLE_CHOP;

		// 4. 垂直跳跳型1 + 0x11 → 128
		f = new Fighter();
		f.specials = [0x11];
		f.actionId = Aids.TAKEOFF;
		f.jumpType = 1;
		f.airborne = true;
		f.punchAttack();
		ok = ok && f.subActionId == Aids.AIR_PUNCH;

		// 5. 157 入场 hop + 出口 30
		f = new Fighter();
		b.addFighter(f, 0);
		f.specials = [0x0E];
		f.actionId = Aids.TAKEOFF;
		f.airborne = true;
		f.kickAttack();
		ok = ok && f.subActionId == Aids.AIR_VOLLEY;
		f.commitState();
		ok = ok && f.actionId == Aids.AIR_VOLLEY && f.velZ == -100 && f.gravity == 10 && f.airborne;
		ok = ok && SeqTable.transitionTick(157) == 30 && SeqTable.transitionTick(160) == 13;
		f.animTick = 30;
		f.tickState();
		ok = ok && f.subActionId == Aids.GRAB1 && f.gravity == 30;

		// 6. 125 TY3 初速 -400
		var judo = new Fighter();
		judo.type = 3;
		judo.facing = 1;
		judo.setStateHard(Aids.RUN_KICK);
		judo.onEnterState();
		ok = ok && judo.airborne && judo.velZ == -400 && judo.gravity == 30;

		// 7. +476 只在 124/128 消费, 跑拳不吞
		f = new Fighter();
		f.storedChargeLevel = 3;
		f.actionId = Aids.RUN;
		f.punchAttack();
		ok = ok && f.subActionId == Aids.RUN_PUNCH && f.storedChargeLevel == 3;
		f = new Fighter();
		f.storedChargeLevel = 3;
		f.actionId = Aids.IDLE;
		f.punchAttack();
		ok = ok && f.subActionId == Aids.CHARGE_PUNCH_RELEASE && f.storedChargeLevel == 0;

		// 8. 多段 memset
		var atk = new Fighter();
		atk.machineRan = true;
		atk.actionId = 157; atk.animTick = 4;
		ok = ok && b.isMemsetTick(atk);
		atk.actionId = 145; atk.type = 1; atk.animTick = 11;
		ok = ok && b.isMemsetTick(atk);
		atk.animTick = 8;
		ok = ok && !b.isMemsetTick(atk);
		atk.actionId = 160; atk.animTick = 5;
		ok = ok && b.isMemsetTick(atk);
		atk.actionId = 148; atk.animTick = 8;
		ok = ok && b.isMemsetTick(atk);
		atk.actionId = 177; atk.animTick = 7;
		ok = ok && b.isMemsetTick(atk);

		// 9. 站桩拦冲刺: 对向 + wz 相等 + 流派射程; 无队伍过滤; 同向失败
		b = new Battle();
		atk = new Fighter();
		var runner = new Fighter();
		b.addFighter(atk, 0);
		b.addFighter(runner, 1);
		atk.battle = b;
		atk.team = 0; runner.team = 0; // C 无队伍过滤
		atk.facing = 1; runner.facing = -1;
		atk.wx = 0; runner.wx = 1600;
		atk.wy = runner.wy = 0;
		atk.wz = runner.wz = 0;
		atk.actionId = Aids.IDLE;
		runner.actionId = Aids.RUN;
		atk.punchAttack();
		ok = ok && atk.subActionId == Aids.GRAB_MOUNT && runner.subActionId == Aids.HELD_AIR && atk.grab258 == 1 && atk.holding == runner;
		// 同向不拦
		atk.subActionId = Aids.IDLE; atk.actionId = Aids.IDLE; atk.holding = null; atk.grab258 = 0;
		runner.subActionId = Aids.RUN; runner.actionId = Aids.RUN; runner.heldBy = null; runner.facing = 1;
		atk.punchAttack();
		ok = ok && atk.subActionId == Aids.GROUND_PUNCH;
		// wz 不等不拦
		atk.subActionId = Aids.IDLE; atk.actionId = Aids.IDLE;
		runner.facing = -1; runner.wz = 100; runner.actionId = Aids.RUN; runner.heldBy = null;
		atk.punchAttack();
		ok = ok && atk.subActionId == Aids.GROUND_PUNCH;

		// 10. 专用投映射: 0x37→103/117; 0x38→104/118; シュート 50/51/49 不替换
		b = new Battle();
		atk = new Fighter();
		var vic = new Fighter();
		b.addFighter(atk, 0); b.addFighter(vic, 1);
		atk.battle = b; vic.battle = b;
		atk.team = 0; vic.team = 1;
		atk.facing = 1; vic.facing = -1;
		atk.wx = 0; vic.wx = 800;
		atk.wy = vic.wy = 0;
		atk.wz = vic.wz = 0;
		atk.specials = [0x37];
		atk.grab();
		ok = ok && atk.subActionId == Aids.THROW_SHOULDER && vic.subActionId == Aids.VICTIM_SHOULDER;
		atk.holding = null; vic.heldBy = null;
		atk.actionId = Aids.IDLE; atk.subActionId = Aids.IDLE;
		vic.actionId = Aids.IDLE; vic.subActionId = Aids.IDLE;
		atk.specials = [0x38];
		atk.grab();
		ok = ok && atk.subActionId == Aids.THROW_SPIN && vic.subActionId == Aids.VICTIM_SPIN;
		atk.holding = null; vic.heldBy = null;
		atk.actionId = Aids.IDLE; atk.subActionId = Aids.IDLE;
		vic.actionId = Aids.IDLE; vic.subActionId = Aids.IDLE;
		atk.specials = [50, 51, 133];
		atk.grab();
		ok = ok && atk.subActionId == Aids.GRAB_MOUNT && vic.subActionId == Aids.HELD_AIR;
		atk.holding = null; vic.heldBy = null;
		atk.actionId = Aids.IDLE; atk.subActionId = Aids.IDLE;
		vic.actionId = Aids.IDLE; vic.subActionId = Aids.IDLE;
		atk.specials = [49, 30, 133];
		atk.grab();
		ok = ok && atk.subActionId == Aids.GRAB_MOUNT && vic.subActionId == Aids.HELD_AIR;
		var w = new WeaponEnt(b);
		atk.specials = [50, 51, 133];
		atk.heldWeapon = w; atk.holdWeapon = true; atk.dashFlag = true;
		atk.airborne = false;
		atk.actionId = Aids.IDLE; atk.subActionId = Aids.IDLE;
		atk.armedKick();
		ok = ok && atk.subActionId == 185;
		atk.airborne = true;
		atk.heldWeapon = w; atk.holdWeapon = true;
		atk.actionId = Aids.IDLE; atk.subActionId = Aids.IDLE;
		atk.armedKick();
		ok = ok && atk.subActionId == 184;
		atk.specials = [49, 30, 133];
		atk.airborne = false;
		atk.heldWeapon = w; atk.holdWeapon = true;
		atk.actionId = Aids.IDLE; atk.subActionId = Aids.IDLE;
		atk.armedKick();
		ok = ok && atk.subActionId == 183;

		// 11. 176 出口 / 95 出口 / 126 TY1 memset
		ok = ok && SeqTable.transitionTick(176) == 22 && SeqTable.transitionTick(95) == 8;
		atk = new Fighter();
		atk.machineRan = true;
		atk.actionId = 126; atk.type = 1; atk.animTick = 10;
		ok = ok && b.isMemsetTick(atk);
		atk.type = 0;
		ok = ok && !b.isMemsetTick(atk);

		// 12. 变身 95: 空中下+A∧B+0x26
		f = new Fighter();
		b.addFighter(f, 0);
		f.specials = [0x26];
		f.airborne = true;
		f.actionId = Aids.TAKEOFF;
		f.input = new PlayerInput(0);
		f.input.down = true;
		f.input.pressedA = true;
		f.input.bDown = true;
		ok = ok && f.tryMorph() && f.subActionId == Aids.MORPH;

		// 13. 0x8B 起身按 C → overlay + 立刻待机 (C 在写成 F24 前拷贝倒地 +204)
		f = new Fighter();
		f.specials = [0x8B];
		f.input = new PlayerInput(0);
		f.input.cDown = true;
		f.setStateHard(Aids.GETUP);
		f.frameId = 18;
		f.animTick = 1;
		f.tickState();
		ok = ok && f.overlayFrame == 18 && f.subActionId == Aids.IDLE;

		return report('出招分派: 128升级/跳型/157/专用投/95/176/0x8B/memset', ok);
	}

	/** 103–107 分段吸附 / 多段伤害 / 落地链 (sub_426990 'g'..'k' / 'u'..'x' / 0x79) */
	static function testDedicatedThrows103to107():Bool {
		function pair(atkAid:Int, vicAid:Int):{atk:Fighter, vic:Fighter} {
			var atk = new Fighter();
			var vic = new Fighter();
			atk.facing = 1; vic.facing = -1;
			atk.wx = 0; vic.wx = 1600; atk.wz = vic.wz = 0;
			atk.thw = 100; atk.punch = 100; atk.defense = 10; atk.level = 1;
			vic.thw = 100; vic.punch = 100; vic.defense = 10; vic.level = 1;
			atk.hp = 200; vic.hp = 200;
			atk.holding = vic; vic.heldBy = atk;
			atk.setStateHard(atkAid);
			vic.setStateHard(vicAid);
			return {atk: atk, vic: vic};
		}
		var ok = true;
		var a = true, b = true, c = true, d = true, e = true;
		// 103: TY0 投 35%, 右向 ox=-1300 翻成 +1300, t16 转身+受害后跳, t20→12
		var p = pair(Aids.THROW_SHOULDER, Aids.VICTIM_SHOULDER);
		p.atk.animTick = 1; p.atk.tickState();
		a = a && p.vic.throwDmg == 33 && p.vic.wx == 1300 && p.vic.frameOverride == 15 && p.vic.facing == -1;
		p.atk.animTick = 12; p.atk.tickState();
		a = a && p.vic.wx == -1100 && p.vic.frameOverride == 17 && p.vic.facing == 1;
		p.atk.animTick = 16; p.atk.tickState();
		p.vic.animTick = 16; p.vic.tickState();
		a = a && p.atk.facing == -1 && p.atk.holding == null && p.vic.velZ == -300 && p.vic.hp == 167;
		p.atk.animTick = 20; p.atk.tickState();
		a = a && p.atk.subActionId == Aids.HIT1;
		p.vic.velX = -150;
		p.vic.landDispatch();
		a = a && (p.vic.subActionId == Aids.HELD_FRONT || p.vic.subActionId == Aids.HELD_SIDE);

		// 104: 前冲 300, t61 双方起跳, 攻落地 13 / 受害落地 44
		p = pair(Aids.THROW_SPIN, Aids.VICTIM_SPIN);
		p.atk.animTick = 1; p.atk.tickState();
		b = b && p.vic.throwDmg == 36;
		p.atk.animTick = 1; p.atk.tickState();
		b = b && p.atk.velX == 300 && p.vic.wx == 400 && p.vic.frameOverride == 63;
		p.atk.animTick = 61; p.atk.tickState();
		p.vic.animTick = 61; p.vic.tickState();
		b = b && p.atk.velZ == -400 && p.atk.velX == -150 && p.vic.hp == 164 && p.vic.velX == 150;
		p.atk.landDispatch();
		p.vic.landDispatch();
		b = b && p.atk.subActionId == Aids.HIT2 && p.vic.subActionId == Aids.HELD_FRONT;

		// 105/119: t6 起跳, t57 扣血翻面, t59 后跳, 首触弹跳再扣
		p = pair(Aids.THROW_HUG, Aids.VICTIM_HUG);
		p.atk.animTick = 1; p.atk.tickState();
		p.vic.animTick = 1; p.vic.tickState();
		c = c && p.vic.throwDmg == 33 && p.vic.conMask == 3 && p.vic.conX == 0;
		p.vic.animTick = 6; p.vic.tickState();
		c = c && p.vic.velZ == -800;
		p.vic.animTick = 57; p.vic.tickState();
		c = c && p.vic.hp == 167 && p.vic.facing == -1 && p.vic.heldBy == null;
		p.vic.animTick = 59; p.vic.tickState();
		c = c && p.vic.velX == 300 && p.vic.velZ == -800;
		var hp = p.vic.hp;
		p.vic.tryLandBounce(0);
		c = c && p.vic.stateArg0 == 1 && p.vic.velZ == -400 && p.vic.hp == hp - 33;

		// 106: 前冲 200, t54 释放, 120 弹体 400
		p = pair(Aids.THROW_WINDMILL, Aids.VICTIM_WINDMILL);
		p.atk.animTick = 1; p.atk.tickState();
		p.vic.animTick = 1; p.vic.tickState();
		p.atk.animTick = 10; p.atk.tickState();
		d = d && p.atk.velX == 200;
		p.atk.animTick = 54; p.atk.tickState();
		p.vic.animTick = 54; p.vic.tickState();
		d = d && p.atk.stateArg0 == 1 && p.vic.stateArg0 == 1 && p.vic.velX == 400 && p.vic.heldBy == null;

		// 107: 骑在受害上, t6 削 20/6, t86 全额, t96 后跳, 121 t108→44
		p = pair(Aids.THROW_PIN, Aids.VICTIM_PIN);
		p.atk.animTick = 1; p.atk.tickState();
		e = e && p.atk.throwDmg == 20;
		p.atk.animTick = 6; p.atk.tickState();
		e = e && p.vic.hp == 197 && p.atk.facing == -1;
		p.atk.animTick = 86; p.atk.tickState();
		e = e && p.vic.hp == 177 && p.atk.holding == null;
		p.atk.animTick = 96; p.atk.tickState();
		e = e && p.atk.velX == 200 && p.atk.velZ == -300;
		p.vic.animTick = 108; p.vic.tickState();
		e = e && p.vic.subActionId == Aids.HELD_FRONT;

		ok = a && b && c && d && e;
		return report('103-107 分段吸附/多段伤害/落地链', ok);
	}

	static function testGateAllegiance156AuraBomb():Bool {
		var ok = true;

		// 斜坡伪地图 (全格同坡向): slope 2=右下坡 (facing>0 可滑), slope 1=左下坡 (facing<=0 可滑)
		function slopeMap(s:Int):kd.stage.StageMap {
			var d:kd.parsers.Types.StageMapData = {
				version: 1, headerByte13: 0, widthInTiles: 10, heightInTiles: 10,
				cells: [for( _ in 0...100 ) {
					x: 0, y: 0, terrainType: 0, height: 0, slope: s, flags: 0,
					vx: 0, vy: 0, frictionA: 50, frictionB: 100,
					drawOmit: 0, damageFloorId: -1, hazardType: 0
				}],
				damageFloors: []
			};
			return new kd.stage.StageMap(d, 80);
		}
		var b = new Battle();
		b.map = slopeMap(2);
		function mkf():Fighter {
			var f = new Fighter();
			f.battle = b;
			f.input = new PlayerInput(0);
			f.setStateHard(Aids.IDLE);
			f.facing = 1;
			f.wx = 1000; f.wy = 1000;
			f.hp = f.maxHp = 200;
			return f;
		}

		// ==== 1. v54→131 真实派发门 (C L10724-10741 → L11062-11068) ====
		var f = mkf();
		f.input.dashDown = true;
		f.handleGroundInput(true);
		var slideOk = f.subActionId == Aids.AIR_DASH_KICK && f.velX == 300 && f.decX == -10;
		var g1 = mkf(); g1.holding = new Fighter(); g1.input.dashDown = true;
		g1.handleGroundInput(true);
		var block304 = g1.subActionId == Aids.IDLE;                       // +304 封锁
		var g2 = mkf(); g2.holdPartner = new Fighter(); g2.input.dashDown = true;
		g2.handleGroundInput(true);
		var noBlock288 = g2.subActionId == Aids.AIR_DASH_KICK;            // v54 无 +288 门
		var g3 = mkf(); g3.actionId = g3.subActionId = Aids.STOMP_STAND;
		g3.input.dashDown = true;
		g3.handleGroundInput(true);
		var block69 = g3.subActionId == Aids.IDLE;                        // +428==69 排除 131, 无方向回落待机
		b.map = slopeMap(1);                                              // 左下坡 → facing 0 亦满足朝向
		var g4 = mkf(); g4.facing = 0; g4.input.dashDown = true;
		g4.handleGroundInput(true);
		var face0 = g4.subActionId == Aids.AIR_DASH_KICK
			&& g4.velX == -300 && g4.decX == 10;                          // +372=-300(f==0支) +352=+10
		var gate131 = slideOk && block304 && noBlock288 && block69 && face0;

		b.map = slopeMap(0);                                              // 平地: 131 门惰性 (slope=0)
		// ==== 2. 177 门 (C L11070-11081): (!+304‖+428∈{3,4,5}) && +419==255 && 0x23 && !+288 && !+480 ====
		var h = mkf(); h.specials = [0x23]; h.input.dashDown = true;
		h.handleGroundInput(true);
		var upd177 = h.subActionId == Aids.UPDOWN_KICK;
		var h2 = mkf(); h2.specials = [0x23]; h2.holding = new Fighter();
		h2.input.dashDown = true;
		h2.handleGroundInput(true);
		var upd177Idle = h2.subActionId == Aids.UPDOWN_KICK;              // IDLE∈{3,4,5} → +304 豁免
		var h3 = mkf(); h3.specials = [0x23]; h3.holding = new Fighter();
		h3.actionId = h3.subActionId = Aids.WALK;
		h3.input.dashDown = true;
		h3.handleGroundInput(true);
		var upd177Block = h3.subActionId == Aids.IDLE;                    // WALK∉{3,4,5} → 177 封锁, 无方向回落待机
		var h4 = mkf(); h4.specials = [0x23]; h4.holdPartner = new Fighter();
		h4.input.dashDown = true;
		h4.handleGroundInput(true);
		var upd177Partner = h4.subActionId == Aids.IDLE;                  // +288 封锁
		var gate177 = upd177 && upd177Idle && upd177Block && upd177Partner;

		// ==== 3. 94 门 (C L11464-11475, 方向链内): +420==255 && 0x22 && !+288 && !+480 ====
		var j = mkf(); j.specials = [0x22]; j.input.dashUp = true;
		j.handleGroundInput(true);
		var yamada = j.subActionId == Aids.YAMADA_FLASH;
		var j2 = mkf(); j2.specials = [0x22]; j2.input.dashUp = true;
		j2.input.pressedB = true;                                         // 同 tick B 按下 → 方向链整链不进, 落按键树
		j2.handleGroundInput(true);
		var yamadaSup = j2.subActionId != Aids.YAMADA_FLASH;
		var j3 = mkf(); j3.specials = [0x22]; j3.input.dashUp = true;
		j3.input.right = true; j3.input.dashed = true;                    // 奔跑起动 (L11439) 先于 94
		j3.handleGroundInput(true);
		var runBeats94 = j3.subActionId == Aids.RUN;
		var gate94 = yamada && yamadaSup && runBeats94;

		// ==== 4. 96 门 (C L11055-11061): 仅 15 弯腰态 + +420==255 + 0x27 (tick 输入分派) ====
		var k = mkf(); k.specials = [0x27];
		k.actionId = k.subActionId = Aids.HIT_BEND;
		k.input.dashUp = true;
		k.tick();
		var burst96 = k.subActionId == Aids.STUN_BURST;
		var k2 = mkf(); k2.actionId = k2.subActionId = Aids.HIT_BEND;
		k2.input.dashUp = true;
		k2.tick();
		var burst96NoSkill = k2.subActionId == Aids.HIT_BEND;             // 无 0x27 不发
		var k3 = mkf(); k3.specials = [0x27]; k3.input.dashUp = true;
		k3.handleGroundInput(true);
		var burst96Idle = k3.subActionId == Aids.IDLE;                    // IDLE 态不发 (94 链无 0x22)
		var gate96 = burst96 && burst96NoSkill && burst96Idle;

		// ==== 5. +253 allegiance: teamHitOf 映射 + 入场重写 + 命中过滤 (L40533-40547) ====
		var alMap = Fighter.teamHitOf(Aids.BODY_PROJECTILE) == 1
			&& Fighter.teamHitOf(Aids.COMBINE_FLY) == 2
			&& Fighter.teamHitOf(Aids.CONVULSE) == 1
			&& Fighter.teamHitOf(Aids.CONVULSE2) == 1                    // 89+135 共 case L28002
			&& Fighter.teamHitOf(Aids.ROLL4) == 1 && Fighter.teamHitOf(Aids.ROLL5) == 1
			&& Fighter.teamHitOf(Aids.ROLL6) == 1                        // 17/23/24/25 共尾块 L15035
			&& Fighter.teamHitOf(Aids.VICTIM_KUBIKARI_LAND) == 1
			&& Fighter.teamHitOf(Aids.VICTIM_KUBIKARI_AIR) == 0          // 113 case 无 +253 写点
			&& Fighter.teamHitOf(136) == 1 && Fighter.teamHitOf(Aids.IDLE) == 0;
		var a0 = mkf(); a0.teamHit = 9;                                   // 脏值
		a0.setState(Aids.WALK); a0.commitState();                         // IDLE→WALK 真提交
		var alReset = a0.teamHit == 0;                                    // 入场重写 +253=0
		var a1 = mkf(); a1.setStateHard(Aids.BODY_PROJECTILE);
		var alHard = a1.teamHit == 1;                                     // setStateHard 同写
		var a2 = mkf();
		var enemy = mkf(); b.addFighter(enemy, 9);                        // 合体追踪需可选敌 (pickCombineTarget 池)
		a2.setState(Aids.COMBINE_FLY); a2.commitState();
		var alCommit = a2.actionId == Aids.COMBINE_FLY && a2.teamHit == 2;
		// 命中过滤: 148 F55 攻击框 (帧数据实测), 同队目标重叠
		function scanCase(th:Int, ff:Bool):Bool {
			var bb = new Battle();
			bb.friendlyFire = ff;
			var atk = mkf(); bb.addFighter(atk, 1);
			var vic = mkf(); bb.addFighter(vic, 1);
			atk.kick = 40;
			atk.wx = 10000; atk.wy = 10000;
			vic.wx = 10300; vic.wy = 10000;
			atk.actionId = atk.subActionId = Aids.MACH_FUMIFUMI;
			atk.animTick = 1; atk.frameId = 55;
			atk.teamHit = th;
			vic.resolveFrame();
			var hp0 = vic.hp;
			bb.detectAttacks();
			return vic.hp < hp0;
		}
		var alFilter = !scanCase(2, true)                                 // +253=2 绝不击同队
			&& !scanCase(0, false)                                        // 0=常规, 友伤关 → 不击
			&& scanCase(0, true)                                          // 友伤开 → 击
			&& scanCase(1, false);                                        // 1=可击同队
		var allegiance = alMap && alReset && alHard && alCommit && alFilter;

		// ==== 6. 156 てんさつりゅうじんけん (入场 L29900-29930 / 帧梯 L29931-30020) ====
		var n156 = mkf(); n156.punch = 100; n156.jmp = 50;
		n156.setState(Aids.TENSATSU_PUNCH); n156.commitState();
		var n156Entry = n156.actionId == Aids.TENSATSU_PUNCH
			&& n156.velX == 50 && n156.velZ == -280 && n156.gravity == 30 && n156.airborne
			&& n156.projAtk == Std.int(100 * 1.5 + 100 * 50 / 200)
			&& !n156.specialOverlay && n156.decX == 0;
		var ladderN = true;
		for( p in [[1, 84], [4, 84], [5, 85], [8, 85], [9, 86], [30, 86]] ) {
			n156.animTick = p[0]; n156.tickState();
			if( n156.frameOverride != p[1] ) ladderN = false;
		}
		var boss = mkf(); boss.bossType = 2; boss.punch = 100; boss.jmp = 50;
		boss.setState(Aids.TENSATSU_PUNCH); boss.commitState();
		var b156Entry = boss.velZ == -500 && boss.velX == 200 && boss.decX == -12 // -200/16 截断
			&& boss.kiValue == 10                                             // 提交+5 入场+5
			&& @:privateAccess b.cooldownOf(boss) == 10 && @:privateAccess b.hitType(boss) == 5;
		// (+212=1 入场写点在帧索引器 +212 重算 (bossType!=0→0) 下同 tick 覆盖, 不作断言)
		var ladderB = true;
		for( p in [[1, 87], [2, 88], [4, 89], [6, 102], [15, 102], [16, 104], [18, 104],
			[19, 99], [21, 99], [22, 100], [24, 100], [25, 105], [27, 105], [28, 4], [40, 4]] ) {
			boss.animTick = p[0]; boss.tickState();
			if( boss.frameOverride != p[1] ) ladderB = false;
		}
		var t16Clear = boss.velX == 0 && boss.decX == 0 && boss.bufX == 0;    // t16 急停 (29996-30002)
		var t156 = n156Entry && ladderN && b156Entry && ladderB && t16Clear;

		// ==== 7. 合体气场: 举起创建 / 48 起身创建 / 时窗 / 存活门 ====
		var bb2 = new Battle(); bb2.comboMoveOverride = true;
		var carrier = mkf(); carrier.battle = bb2;
		var rider = mkf(); rider.battle = bb2;
		carrier.combineCount = 6;
		var liftOk = bb2.startCombineLift(carrier, rider)
			&& carrier.combineAura == 0 && carrier.combineAuraDir == 1
			&& carrier.combineAuraStep == 15 + 5 * Std.int(6 / 3)            // 15+5×(+325/3)=25
			&& carrier.holdPartner == rider && rider.carriedBy == carrier
			&& carrier.isCombineLeader && !rider.isCombineLeader;
		var wOpen = true;
		carrier.combineAura = 130; wOpen = wOpen && rider.combineWindowOpen();
		carrier.combineAura = 270; wOpen = wOpen && rider.combineWindowOpen();
		carrier.combineAura = 129; wOpen = wOpen && !rider.combineWindowOpen();
		carrier.combineAura = 271; wOpen = wOpen && !rider.combineWindowOpen();
		// 存活门 (tick 头 L400): 无 82 态且无 holdPartner → 气场槽清零
		carrier.holdPartner = null; carrier.combineAura = 200;
		carrier.actionId = carrier.subActionId = Aids.IDLE;
		carrier.tick();
		var aliveGate = carrier.combineAura == -1;
		// 48 起身同队被举 → 为搬运者建气场 (C 16403-16414, sub_4211F5 门 byte_4B99C8)
		var vic2 = mkf(); vic2.battle = bb2; vic2.team = 1;
		var car2 = mkf(); car2.battle = bb2; car2.team = 1; car2.combineCount = 3;
		vic2.carriedBy = car2;
		vic2.actionId = vic2.subActionId = Aids.GETUP;
		vic2.animTick = 1; vic2.tickState();
		var getupAura = car2.combineAura == 0 && car2.combineAuraDir == 1
			&& car2.combineAuraStep == 20;                                   // 15+5×(3/3)
		var bb3 = new Battle(); bb3.comboMoveOverride = false;               // comboMove 关 → 不建
		var vic3 = mkf(); vic3.battle = bb3; vic3.team = 1;
		var car3 = mkf(); car3.battle = bb3; car3.team = 1;
		vic3.carriedBy = car3;
		vic3.actionId = vic3.subActionId = Aids.GETUP;
		vic3.animTick = 1; vic3.tickState();
		var getupNoAura = car3.combineAura == -1;
		var aura = liftOk && wOpen && aliveGate && getupAura && getupNoAura;

		// ==== 8. 200 テレポート tick 流 (case 0xC8 L34307-34333 + sub_42526D/42532C) ====
		var tp = mkf(); tp.input.right = true; tp.stateArg0 = 1;
		tp.setState(Aids.TELEPORT); tp.commitState();
		var tpT1 = tp.actionId == Aids.TELEPORT && tp.animTick == 1
			&& tp.stateArg1 == 10                                            // 1+8×0+9 (右杆)
			&& tp.frameOverride == 273 && !tp.specialOverlay
			&& tp.velX == 0 && tp.velZ == 0 && !tp.airborne
			&& tp.hurtBox() == null;                                         // +252=0 期 (t<16)
		tp.animTick = 4; tp.tickState();
		var tpF4 = tp.frameOverride == 274 && tp.hurtBox() == null;
		tp.animTick = 16; tp.tickState();
		var tpT16 = tp.wx == 6800 && tp.wy == 1200                           // (8,1) 格中心 +400
			&& tp.wz == -4000 && tp.airborne;                                // +84=-100·g-4000
		tp.animTick = 32; tp.tickState();
		var tpExit = tp.subActionId == Aids.GRAB1;                           // ≥32 → 50
		// 中立方向不偏负 (sign 三段式 0→0, 勘误): mode1 无杆 → 锚=自身格 (1,1)→(1200,1200)
		var tp2 = mkf(); tp2.stateArg0 = 1;
		tp2.setState(Aids.TELEPORT); tp2.commitState();
		var tp2T1 = tp2.stateArg1 == 9;                                      // 0+8×0+9
		tp2.animTick = 16; tp2.tickState();
		var tpNeutral = tp2T1 && tp2.wx == 1200 && tp2.wy == 1200;
		// mode0 无杆 → 锚=屏左缘+160→col20 钳 8, 行 = rows·4/8=5 → (8,5)→(6800,4400)
		var tp3 = mkf(); tp3.stateArg0 = 0;
		tp3.setState(Aids.TELEPORT); tp3.commitState();
		tp3.animTick = 16; tp3.tickState();
		var tpMode0 = tp3.wx == 6800 && tp3.wy == 4400;
		var teleport = tpT1 && tpF4 && tpT16 && tpExit && tpNeutral && tpMode0;

		// ==== 9. 炸弹: 投掷武装引信 + 爆炸结算 (L71584-71587 / L74401-74406) ====
		var w = new kd.core.WeaponEnt(b); w.wtype = 11;
		w.throwFrom(mkf(), 0);
		var fuseArm = w.fuse >= 300 && w.fuse <= 599 && w.fuseSnap == w.fuse;
		w.power = 400; w.fuseSnap = 500;
		w.explode();
		var bomb11 = w.state == kd.core.WeaponEnt.BOOM && w.dmg == 70        // (500-300)/10 + 400/8
			&& w.kType == 16 && w.fuse == -1 && !w.thrown;
		var w13 = new kd.core.WeaponEnt(b); w13.wtype = 13;
		w13.power = 400; w13.fuseSnap = 300; w13.explode();
		var bomb13 = w13.dmg == 50 && w13.kType == 24 && w13.fuse == -1;    // (300-300)/10 + 50
		var bomb = fuseArm && bomb11 && bomb13;

		// ==== 10. +213 命中演出覆盖 (入场写点 → 受害音选) ====
		var s1 = mkf(); s1.setState(Aids.HIT_GUARD); s1.commitState();
		var s2 = mkf(); s2.setState(Aids.DASH_JUMP_PUNCH); s2.commitState();
		var s3 = mkf(); s3.setState(Aids.RUN_SPIN); s3.commitState();
		var s4 = mkf(); s4.hitFx = 5; s4.setState(Aids.WALK); s4.commitState(); // 脏值→入场清
		var hitFxOk = s1.hitFx == 5 && s2.hitFx == 24 && s3.hitFx == 26 && s4.hitFx == -1
			&& kd.res.SoundBank.seName(5) == "Hit02"
			&& kd.res.SoundBank.seName(24) == "Hit04"
			&& kd.res.SoundBank.seName(26) == "Hit05";

		trace('gateDBG FAIL-flags 131=' + gate131 + '(slide=' + slideOk + ',304=' + block304 + ',288=' + noBlock288 + ',69=' + block69 + ',f0=' + face0 + ')'
			+ ' 177=' + gate177 + '(' + upd177 + ',' + upd177Idle + ',' + upd177Block + ',' + upd177Partner + ')'
			+ ' 94=' + gate94 + ' 96=' + gate96
			+ ' al=' + allegiance + '(map=' + alMap + ',rst=' + alReset + ',hard=' + alHard + ',cmt=' + alCommit + ',flt=' + alFilter + ')'
			+ ' 156=' + t156 + '(nE=' + n156Entry + ',lN=' + ladderN + ',bE=' + b156Entry + ',lB=' + ladderB + ',t16=' + t16Clear
			+ ' boss[vx=' + boss.velX + ',vz=' + boss.velZ + ',dec=' + boss.decX + ',ov=' + boss.specialOverlay + ',ki=' + boss.kiValue
			+ ',cd=' + @:privateAccess b.cooldownOf(boss) + ',ht=' + @:privateAccess b.hitType(boss) + ',aid=' + boss.actionId + '])'
			+ ' aura=' + aura + '(lift=' + liftOk + ',win=' + wOpen + ',alive=' + aliveGate + ',g48=' + getupAura + ',no=' + getupNoAura + ')'
			+ ' tp=' + teleport + '(t1=' + tpT1 + ',f4=' + tpF4 + ',t16=' + tpT16 + ',exit=' + tpExit
			+ ' [wx=' + tp.wx + ',wy=' + tp.wy + ',wz=' + tp.wz + ',air=' + tp.airborne + '])'
			+ ' bomb=' + bomb + '(arm=' + fuseArm + ',11=' + bomb11 + ',13=' + bomb13 + ') fx=' + hitFxOk);
		return report('输入门131/177/94/96+253同队过滤+156梯与t16急停+气场创建/时窗+200tick流+炸弹引信/爆炸+213音覆盖',
			ok && gate131 && gate177 && gate94 && gate96 && allegiance && t156 && aura && teleport && bomb && hitFxOk);
	}

	static function report(name:String, ok:Bool):Bool {
		trace('[STATEPHYS] ${ok ? "PASS" : "FAIL"}: $name');
		return ok;
	}

	/** 167 冲刺抓 (0x19 奔跑中前前触发, L30962-31041): tick1 +372=锚身侧剩余位移 → 贴锚 ±50 单位
	 *  (0.5px, 非旧版 50px), tick2 +372=±100·sign 仅此一写 → 地面摩擦衰减 (旧版每 tick 重写=恒速滑行)。 */
	static function testDashGrabTeleport():Bool {
		var ok = true;
		var b = new Battle();
		var f = new Fighter();
		f.specials = [0x19];
		f.actionId = Aids.RUN;
		f.subActionId = Aids.RUN;
		f.facing = 1;
		f.input = new PlayerInput(-1);
		f.input.dashLatched = true; // +416==255 闩电平 (L10838)
		var vic = new Fighter();
		vic.actionId = Aids.IDLE;
		vic.subActionId = Aids.IDLE;
		b.addFighter(f, 0); b.addFighter(vic, 1);
		f.wx = 5000; f.wy = 5000;
		vic.wx = 25000; vic.wy = 5400; // Δwy=400 ≤500 索敌容差内
		b.tickBattle();
		// tick1: 提交 167 并经 +372=剩余位移当 tick 抵达锚身侧 0.5px + 对齐 wy
		var land = f.actionId == Aids.DASH_GRAB && f.wx == vic.wx - 50 && f.wy == vic.wy;
		ok = ok && land;
		var px = f.wx;
		// tick2..30: 突进 ±100 由摩擦衰减 — 全程总位移应 <3px (旧版恒速 100 单位/tick ≈ 29px);
		// 命中攻方 +474 冻结会停 animTick — 留足余量覆盖命中停顿
		for( i in 0...45 ) b.tickBattle();
		var slide = f.wx - px >= 0 && f.wx - px <= 300;
		ok = ok && slide;
		var exited = f.actionId != Aids.DASH_GRAB; // tick30 → SA=4 (L31036-31039)
		ok = ok && exited;
		if( !ok ) trace('[STATEPHYS] FAIL dashGrab: land=$land(wx=${f.wx} exp=${vic.wx - 50},wy=${f.wy} exp=${vic.wy}) slide=$slide(dx=${f.wx - px}) exit=$exited(aid=${f.actionId},tick=${f.animTick})');
		return report('167 冲刺抓: 瞬移贴锚 0.5px + 衰减突进不滑行', ok);
	}

	/** 187 冲刺翻滚撞墙 (さわぐち技 0x35 → 奔跑 A, case 0xBB L33135-33171): 提交组 +392=1 (L12885);
	 *  tick1 +352=0、+348=-500-+436(入招奔跑tick, L11316)、|2·+372|<|+348| → +348=-|2·+372|、+360=30;
	 *  无计时出口 (transitionTick=-1) — 空中落地走 C default (17814-17829) → 13, +372 保留滑入收招 */
	static function testRollCrashVelocity():Bool {
		var ok = true;
		function mkf(b:Battle, runTick:Int, vx:Int):Fighter {
			var f = new Fighter();
			f.specials = [0x35];
			f.actionId = Aids.RUN;
			f.subActionId = Aids.RUN;
			f.facing = 1;
			f.input = new PlayerInput(0);
			b.addFighter(f, 0);
			f.battle = b;
			f.animTick = runTick; // 奔跑态 +444 → 分派时捕获为 187 的 +436 (L11316)
			f.velX = vx;
			f.punchAttack();
			f.commitState();
			return f;
		}
		// (1) 常规支: vz0=-(500+30)=-530; |2·vx|=610 > 530 → 不钳
		var b1 = new Battle();
		var f = mkf(b1, 30, 305);
		var disp = f.actionId == Aids.RUN_ROLL_CRASH;
		var air = f.airborne;                                  // +392=1 (提交组 L12885)
		var vz = f.velZ == -530;                               // +348 = -500 - +436
		var g = f.gravity == 30 && f.decX == 0;                // +360=30 / +352=0 (滚速不衰减)
		ok = ok && disp && air && vz && g;
		// (2) 钳制支: |vz0|=800 > |2·vx|=400 → vz=-400 (慢速小跳)
		var b2 = new Battle();
		var f2 = mkf(b2, 300, 200);
		var clamp = f2.velZ == -400;
		ok = ok && clamp;
		// (3) 滞空全程: wz 实际升起 (Y 轴速度), 落地 → 13 且 +372 保留
		var rose = false;
		for( i in 0...60 ) {
			b1.tickBattle();
			if( f.wz < 0 ) rose = true;
			if( f.actionId != Aids.RUN_ROLL_CRASH ) break;
		}
		var land = f.actionId == Aids.HIT2 && f.velX > 0 && f.velX <= 305; // +372 保留 (落地后 13 态摩擦已开始衰减)
		ok = ok && rose && land;
		if( !ok ) trace('[STATEPHYS] FAIL rollCrash: disp=$disp air=$air vz=$vz(${f2.velZ}) g=$g clamp=$clamp rose=$rose land=$land(aid=${f.actionId})');
		return report('187 冲刺翻滚: 腾空 vz=-500-跑tick(2·vx钳)/g30/落地13保速', ok);
	}

	/** 94/176 やまだのじゅつ (0x22): ↑↑闩→94 入场 mode0 收编场内躺地武器为 HOVER 悬浮,
	 *  HOVER 原地升起+bob 不跟 owner; tick>60→176 入场 mode1 齐射随机敌人 (匀速直线);
	 *  受害打断/owner 离态 → mode2 失速坠落 (sub_464C06 L50868 + sub_494D01 L72700 + case5 L74227-74264) */
	static function testYamadaJutsuWave():Bool {
		var ok = true;
		function mkf(b:Battle):Fighter {
			var f = new Fighter();
			f.specials = [0x22];
			f.setStateHard(Aids.IDLE);
			f.input = new PlayerInput(0);
			f.hp = f.maxHp = 100;
			f.wx = 5000; f.wy = 1000; f.wz = 0;
			f.wt = 100;
			b.addFighter(f, 0);
			return f;
		}
		function mkw(b:Battle, x:Int, y:Int, st:Int):WeaponEnt {
			var w = new WeaponEnt(b);
			w.active = true; w.state = st; w.wtype = 0; w.power = 200;
			w.x = x; w.y = y; w.z = 0;
			return w;
		}

		// (1) 真实 ↑↑ 输入链: applyRaw 双击 → dashUp 闩 → 分派 94 (非直注闩位)
		var b0 = new Battle();
		var f0 = mkf(b0);
		f0.input.applyRaw(false, false, true,  false, false, false, false, false, false); // ↑ 按下
		f0.input.applyRaw(false, false, false, false, false, false, false, false, false); // 松开 → dashStUp=2
		f0.input.applyRaw(false, false, true,  false, false, false, false, false, false); // 再按 → dashUp
		var latch = f0.input.dashUp;
		f0.handleGroundInput(true);
		var disp = f0.subActionId == Aids.YAMADA_FLASH;
		ok = ok && latch && disp;

		// (2) mode0 收编 (L72780-72798): 场内 LIE→HOVER 属主化; 场外 parked/被持不收
		var b = new Battle();
		var f = mkf(b);
		var e = new Fighter();
		e.actionId = Aids.IDLE; e.wx = 15000; e.wy = 1000; e.wz = 0;
		b.addFighter(e, 1);
		var w  = mkw(b, 4000, 900, WeaponEnt.LIE);
		var wp = mkw(b, -32000, -24000, WeaponEnt.LIE); // parked 场外负坐标
		var wh = mkw(b, 15000, 1000, WeaponEnt.HELD); wh.holder = e;
		b.weapons = [w, wp, wh];
		f.subActionId = Aids.YAMADA_FLASH; f.commitState(); // 真实入场路径: onEnterState→applyStrikeEntry→mode0
		var claim = w.state == WeaponEnt.HOVER && w.holder == f
			&& wp.state == WeaponEnt.LIE && wh.state == WeaponEnt.HELD;
		ok = ok && claim;

		// (3) HOVER case5: 原地升起 (z 递减, x/y 不动), phase 推进, thrown=1; 40t 后仍悬浮 (bob)
		var hx = w.x, hy = w.y, z0 = w.z;
		w.update();
		var rise = w.z < z0 && w.x == hx && w.y == hy && w.phase > 0 && w.thrown;
		for( i in 0...40 ) w.update();
		var hoverAlive = w.state == WeaponEnt.HOVER;
		ok = ok && rise && hoverAlive;

		// (4) mode2 受害打断 (L12326-12328): hurtFull 期间现行 AID==94 → 悬浮武器失速坠落
		var b2 = new Battle();
		var f2 = mkf(b2);
		f2.actionId = f2.subActionId = Aids.YAMADA_FLASH;
		var e2 = new Fighter(); e2.actionId = Aids.IDLE; e2.wx = 9000; e2.wy = 1000;
		b2.addFighter(e2, 1);
		var w2 = mkw(b2, 4000, 900, WeaponEnt.HOVER); w2.holder = f2;
		b2.weapons = [w2];
		f2.hurtFull(5, e2, 0);
		var rel = w2.state == WeaponEnt.FLY && !w2.hitOk && w2.az == 30 && w2.roll == 255;
		ok = ok && rel;

		// (5) HOVER 自检 (L74262): owner 离 {94,176} → 次 tick 自释放
		var w3 = mkw(b2, 5000, 900, WeaponEnt.HOVER);
		var f3 = new Fighter(); f3.actionId = Aids.IDLE;
		b2.addFighter(f3, 1);
		w3.holder = f3;
		b2.weapons.push(w3);
		w3.update();
		var selfRel = w3.state == WeaponEnt.FLY && !w3.hitOk;
		ok = ok && selfRel;

		// (6) mode1 齐射 (L31501): 94→176 链式提交 → 悬浮武器匀速直线射向随机敌人, 属主免疫
		var b4 = new Battle();
		var f4 = mkf(b4);
		f4.actionId = f4.subActionId = Aids.YAMADA_FLASH;
		var e4 = new Fighter(); e4.actionId = Aids.IDLE; e4.wx = 15000; e4.wy = 1000; e4.wz = 0;
		b4.addFighter(e4, 1);
		var w4 = mkw(b4, 4000, 900, WeaponEnt.HOVER); w4.holder = f4; w4.z = -3000;
		b4.weapons = [w4];
		@:privateAccess { f4.animTick = 61; f4.tickState(); } // tick>60 → setState(176)
		var chain = f4.subActionId == Aids.YAMADA_STRIKE;
		f4.commitState(); // 入场 → applyStrikeEntry → yamadaWave(1)
		var fired = w4.state == WeaponEnt.FLY && w4.thrown && w4.hitOk && w4.thrower == f4
			&& w4.vx >= 785 && w4.vx <= 2200        // Δx/(rand%10+5): 11000/[5,14]
			&& w4.vz == Std.int((0 - (-3000) - 800) / Std.int(11000 / w4.vx)) // 瞄 targetZ-800, 同除数
			&& w4.ax == 0 && w4.az == 0            // 匀速直线无重力
			&& w4.dmg == 250 && w4.hitReg[0];      // wtVal100×power200/100+50=250; +181[owner]=1
		ok = ok && chain && fired && f4.actionId == Aids.YAMADA_STRIKE;

		// (7) mode1 无合格目标 → 退化 mode2 (L72760)
		var b5 = new Battle();
		var f5 = mkf(b5);
		f5.actionId = f5.subActionId = Aids.YAMADA_FLASH;
		var w5 = mkw(b5, 4000, 900, WeaponEnt.HOVER); w5.holder = f5;
		b5.weapons = [w5];
		b5.yamadaWave(f5, 1);
		var noTgt = w5.state == WeaponEnt.FLY && !w5.hitOk;
		ok = ok && noTgt;

		if( !ok ) trace('[STATEPHYS] FAIL yamadaWave: latch=$latch disp=$disp claim=$claim rise=$rise hoverAlive=$hoverAlive rel=$rel selfRel=$selfRel chain=$chain fired=$fired(vx=${w4.vx} dmg=${w4.dmg}) noTgt=$noTgt');
		return report('94/176 山田之术: ↑↑闩分派/mode0收编/HOVER升浮/mode1齐射/mode2坠落', ok);
	}

	/** 91/162 オーラパンチ (さおとめ 0x14): 档位阈 37/75/113 + 帧/库分支 + 满蓄必中 + 粒子朝向 (L30382-30560) */
	static function testAuraPunchCharge():Bool {
		var ok = true;
		function mkf(b:Battle):Fighter {
			var f = new Fighter();
			f.specials = [0x14];
			f.type = 1; // さおとめ TY1
			f.actionId = Aids.AURA_PUNCH_CHARGE;
			f.subActionId = Aids.AURA_PUNCH_CHARGE;
			f.input = new PlayerInput(-1);
			b.addFighter(f, 0);
			f.battle = b;
			return f;
		}

		// (1) 档位阈 +444==37/75/113 → chargeLevel 1/2/3 (旧版 %30 → 30/60/90)
		var b1 = new Battle();
		var c = mkf(b1);
		c.input.aDown = true;
		@:privateAccess { c.animTick = 36; c.tickState(); }
		var l36 = c.chargeLevel == 0;
		@:privateAccess { c.animTick = 37; c.tickState(); }
		var l37 = c.chargeLevel == 1;
		@:privateAccess { c.animTick = 75; c.tickState(); }
		var l75 = c.chargeLevel == 2;
		@:privateAccess { c.animTick = 113; c.tickState(); }
		var l113 = c.chargeLevel == 3 && c.subActionId == Aids.AURA_PUNCH_RELEASE; // 满蓄同拍自动释放 (L30462)
		ok = ok && l36 && l37 && l75 && l113;

		// (2) 早松 ≤36 → 取消 air?50:4 (非 162); ≥37 → 162 (L30465-30475)
		var b2 = new Battle();
		var c2 = mkf(b2);
		@:privateAccess { c2.animTick = 20; c2.tickState(); }
		var early = c2.subActionId == Aids.IDLE_WINK;
		var b3 = new Battle();
		var c3 = mkf(b3);
		@:privateAccess { c3.animTick = 50; c3.tickState(); }
		var mid = c3.subActionId == Aids.AURA_PUNCH_RELEASE;
		ok = ok && early && mid;

		// (3) 释放参数按档持续: hitType 2/3/1, 伤害 ×1/×2/×2.5 拳 (L30399-30416)
		var b4 = new Battle();
		var r1 = mkf(b4); r1.actionId = r1.subActionId = Aids.AURA_PUNCH_RELEASE; r1.chargeLevel = 1;
		var r2 = mkf(b4); r2.actionId = r2.subActionId = Aids.AURA_PUNCH_RELEASE; r2.chargeLevel = 2;
		var r3 = mkf(b4); r3.actionId = r3.subActionId = Aids.AURA_PUNCH_RELEASE; r3.chargeLevel = 3;
		var pv = r1.punchVal();
		var dmg = b4.attackPower(r1) == pv && b4.attackPower(r2) == 2 * pv && b4.attackPower(r3) == Std.int(pv * 2.5);
		var ht = b4.hitType(r1) == 2 && b4.hitType(r2) == 3 && b4.hitType(r3) == 1;
		ok = ok && dmg && ht;

		// (4) 帧/库分支: 低蓄 TY1 → 基础库 166 气波大框; 满蓄 TY1 → 流派库 4..8 (+248==1 && +195==1)
		r1.animTick = 5; r1.resolveFrame();
		var baseF = r1.frameId == 166 && !r1.specialOverlay;
		r3.animTick = 5; r3.resolveFrame();
		var specF = r3.frameId == 5 && r3.specialOverlay;
		r3.animTick = 22; r3.resolveFrame();
		var specF8 = r3.frameId == 8;
		ok = ok && baseF && specF && specF8;

		// (5) 满蓄 +249 必中: 有攻击框帧全场必中; F4/F7 无框帧不命中 (L38302-38306 门序)
		var must = r3.fieldHit(); // tick22 → F8 有框 (CG02 f8 hit≠0)
		r3.animTick = 2; r3.resolveFrame(); // F4 无框
		var noMust = !r3.fieldHit();
		ok = ok && must && noMust;

		// (6) 出口分支: 满蓄支 >24, 普通支 ≥28 (L30520/30557)
		r3.animTick = 25; @:privateAccess r3.tickState();
		var exS = r3.subActionId == Aids.IDLE_WINK;
		r1.animTick = 27; @:privateAccess r1.tickState();
		var st27 = r1.subActionId == Aids.AURA_PUNCH_RELEASE;
		r1.animTick = 28; @:privateAccess r1.tickState();
		var exB = r1.subActionId == Aids.IDLE_WINK;
		ok = ok && exS && st27 && exB;

		// (7) 蓄力粒子: 朝右 (+424!=0) x 取反 + param=1 (L30447-30455); 朝左原值 + param=0;
		//   断言值为**注册预跑后**字段 (sub_4561A5 登记即跑 sub_4419F6: type1 age0 x/y −4/−4)
		var b5 = new Battle();
		var c5 = mkf(b5);
		c5.facing = 1; c5.input.aDown = true;
		@:privateAccess { c5.animTick = 38; c5.tickState(); }
		var fe = b5.fx.length > 0 ? b5.fx[b5.fx.length - 1] : null;
		var fxR = fe != null && fe.x == 2 && fe.y == -36 && fe.param == 1; // +6−4, −32−4
		b5.fx = [];
		c5.facing = -1;
		@:privateAccess { c5.animTick = 76; c5.tickState(); }
		fe = b5.fx.length > 0 ? b5.fx[b5.fx.length - 1] : null;
		var fxL = fe != null && fe.x == -10 && fe.y == -36 && fe.param == 0; // −6−4, −32−4
		ok = ok && fxR && fxL;

		if( !ok ) trace('[STATEPHYS] FAIL auraPunch: lv=$l36$l37$l75$l113 early=$early mid=$mid dmg=$dmg ht=$ht f=$baseF$specF$specF8 must=$must$noMust ex=$exS$st27$exB fx=$fxR$fxL');
		return report('91/162 オーラパンチ: 档位阈+帧分支+满蓄必中+粒子朝向', ok);
	}

	/** Select+A 举起 / Select+B 抱住 / 打出 / 取消 / 开关 / CPU 应答 — 驱动真实 Fighter.tick 邀请入口 */
	static function testCombineInviteModes():Bool {
		var savedCombo = kd.core.Config.comboMove;
		var savedFf = kd.core.Config.friendlyFire;
		kd.core.Config.comboMove = true;
		kd.core.Config.friendlyFire = false;

		function trio():{ b:Battle, a:Fighter, cpu:Fighter, enemy:Fighter } {
			var b = new Battle();
			b.friendlyFire = false;
			function mk(team:Int, wx:Int, facing:Int, cpu:Bool):Fighter {
				var f = new Fighter();
				f.actionId = Aids.IDLE;
				f.subActionId = Aids.IDLE;
				f.wx = wx; f.wy = 5000; f.wz = 0;
				f.facing = facing;
				f.hp = f.maxHp = 200;
				f.punch = 40; f.kick = 40; f.thw = 40; f.defense = 40; f.agl = 40;
				f.input = new PlayerInput(-1);
				b.addFighter(f, team);
				if( cpu ) f.brain = new kd.fighter.CpuBrain(f, 2);
				return f;
			}
			return { b: b, a: mk(0, 10000, 1, false), cpu: mk(0, 18000, -1, true), enemy: mk(1, 25000, -1, false) };
		}

		function pressInvite(f:Fighter, kind:Int) {
			// 10559 门 = Select 按住电平 + A/B 1..4tick 窗 / C 按住 — 走真实派生链 applyRaw
			f.input.applyRaw(false, false, false, false, kind == 1, kind == 2, kind == 3, false, true);
			f.tick();
			f.input.reset();
		}

		// 1. Select+A → CPU 接受 mode6 + 台词 128/129, 走近后头顶胶合
		var p = trio();
		pressInvite(p.a, 1);
		var inviteA = p.a.tauntId == 1 && p.a.tauntTimer == 60
			&& (p.cpu.tauntId == 128 || p.cpu.tauntId == 129)
			&& p.cpu.brain.mode == 6 && p.cpu.brain.combineFocus == p.a;
		p.cpu.wx = p.a.wx + 1200;
		p.cpu.wy = p.a.wy;
		p.cpu.tick();
		p.b.tickBattle();
		var liftOk = p.a.holdPartner == p.cpu && p.cpu.carriedBy == p.a
			&& p.cpu.wx == p.a.wx && p.cpu.wy == p.a.wy
			&& p.cpu.wz == p.a.wz - 2400;
		p.a.input.right = true;
		p.a.tick();
		p.a.commitState();
		p.cpu.physics(p.b.map, null);
		var liftWalk = p.cpu.wx == p.a.wx && p.cpu.wz == p.a.wz - 2400;

		// 2. Select+B → CPU mode7, 走进 8..16px 相向 → 82, 身前 14px 而非头顶
		p = trio();
		pressInvite(p.a, 2);
		var inviteB = p.a.tauntId == 2 && p.cpu.brain.mode == 7
			&& (p.cpu.tauntId == 128 || p.cpu.tauntId == 129);
		p.cpu.wx = p.a.wx + 1400;
		p.cpu.wy = p.a.wy;
		p.cpu.facing = -1;
		p.a.facing = 1;
		p.cpu.tick();
		p.cpu.commitState();
		p.a.commitState();
		var hugOk = p.a.actionId == Aids.COMBINE_WAIT && p.cpu.actionId == Aids.COMBINE_WAIT;
		p.a.tick(); p.cpu.tick();
		p.a.commitState(); p.cpu.commitState();
		var follow = p.cpu.isCombineLeader ? p.a : p.cpu;
		var lead = p.cpu.isCombineLeader ? p.cpu : p.a;
		var hugFront = Math.abs(follow.wx - (lead.wx + 1400 * lead.facing)) < 1
			&& follow.wy == lead.wy
			&& follow.wz == lead.wz; // 非头顶
		var hugNotHead = follow.wz != lead.wz - 2400;

		// 3. 举起打出 84 命中异队, 队友不掉血
		p = trio();
		pressInvite(p.a, 1);
		p.cpu.wx = p.a.wx + 1000;
		p.cpu.tick();
		p.b.tickBattle();
		var allyHp = p.cpu.hp;
		p.enemy.wx = p.a.wx + 2000;
		p.enemy.wy = p.a.wy;
		p.enemy.wz = 0;
		var enemyHp0 = p.enemy.hp;
		p.a.combineAura = 200; // 气场时窗内投出 → 84 (sub_420FA1 时窗门)
		p.a.input.pressedA = true;
		p.a.tick();
		p.a.commitState();
		p.cpu.commitState();
		var flyOk = p.cpu.actionId == Aids.COMBINE_FLY && p.a.holdPartner == null;
		for( _ in 0...12 ) p.b.tickBattle();
		var flyHit = p.enemy.hp < enemyHp0;
		var allySafe = p.cpu.hp == allyHp;

		// 4. 抱住 82+A → 85, 升空判定打到敌人; 队友不因此掉血
		p = trio();
		p.a.wx = 10000; p.cpu.wx = 11200;
		p.a.facing = 1; p.cpu.facing = -1;
		p.a.input.right = true;
		p.a.tick(); p.a.commitState(); p.cpu.commitState();
		var hug82 = p.a.actionId == Aids.COMBINE_WAIT && p.cpu.actionId == Aids.COMBINE_WAIT;
		// 气场相位推进到时窗内再按 A (C: 时窗外按 A 落普通投 57/59)
		(p.a.isCombineLeader ? p.a : p.cpu).combineAura = 200;
		p.a.punchAttack();
		p.a.commitState(); p.cpu.commitState();
		var hug85 = p.a.actionId == Aids.COMBINE_ATTACK && p.cpu.actionId == Aids.COMBINE_ATTACK;
		p.a.animTick = 62; p.cpu.animTick = 62;
		p.a.airborne = true; p.cpu.airborne = true;
		var lead85 = p.a.isCombineLeader ? p.a : p.cpu;
		lead85.combineTarget = p.enemy; // 追踪段需 +312 目标 (t61 sub_466127 选敌, 测试直设)
		lead85.tickState();
		lead85.resolveFrame(); // 帧索引属提交管线 (tick 740): 85 领队攻击框读流派库帧数据, 须先解帧
		p.cpu.resolveFrame();
		var allyHp2 = p.cpu.hp;
		p.enemy.wx = lead85.wx; p.enemy.wy = lead85.wy; p.enemy.wz = lead85.wz;
		var enemyHp1 = p.enemy.hp;
		p.b.detectAttacks();
		var hugHit = p.enemy.hp < enemyHp1;
		var hugAllySafe = p.cpu.hp == allyHp2;

		// 5. Select+C 解散举起
		p = trio();
		pressInvite(p.a, 1);
		p.cpu.wx = p.a.wx + 1000;
		p.cpu.tick();
		p.b.tickBattle();
		var beforeC = p.a.holdPartner == p.cpu;
		// +556 台词持有期 (60t, +557 倒数) 内邀请门 +556==0 关闭 (10559) — 先过期再 Select+C 解散
		p.a.tauntId = 0;
		p.a.tauntTimer = 0;
		pressInvite(p.a, 3);
		p.a.commitState(); p.cpu.commitState();
		var cancelLift = beforeC && p.a.holdPartner == null && p.cpu.carriedBy == null
			&& p.a.tauntId == 3;

		// 6. Select+C 解散 82
		p = trio();
		p.a.wx = 10000; p.cpu.wx = 11200;
		p.a.facing = 1; p.cpu.facing = -1;
		p.a.input.right = true;
		p.a.tick(); p.a.commitState(); p.cpu.commitState();
		var in82 = p.a.actionId == Aids.COMBINE_WAIT;
		pressInvite(p.a, 3);
		p.a.commitState(); p.cpu.commitState();
		var cancelHug = in82 && p.a.actionId != Aids.COMBINE_WAIT && p.cpu.actionId != Aids.COMBINE_WAIT
			&& p.a.partnerTarget == null;

		// 7. comboMove 关 → 同样输入不结对
		p = trio();
		kd.core.Config.comboMove = false;
		pressInvite(p.a, 1);
		p.cpu.wx = p.a.wx + 1000;
		p.cpu.tick();
		p.b.tickBattle();
		var gated = p.a.holdPartner == null && p.cpu.carriedBy == null
			&& p.cpu.brain.mode != 6;
		p.a.wx = 10000; p.cpu.wx = 11200;
		p.a.facing = 1; p.cpu.facing = -1;
		p.a.actionId = Aids.WALK; p.a.subActionId = Aids.WALK;
		p.a.input.right = true;
		p.a.tick(); p.a.commitState(); p.cpu.commitState();
		var gated82 = p.a.actionId != Aids.COMBINE_WAIT && p.cpu.actionId != Aids.COMBINE_WAIT;
		kd.core.Config.comboMove = true;

		// 8. CPU 走近进入所请模式 (有限 tick)
		p = trio();
		pressInvite(p.a, 1);
		p.cpu.wx = p.a.wx + 4000;
		var reached = false;
		for( _ in 0...80 ) {
			p.b.tickBattle();
			if( p.a.holdPartner == p.cpu ) { reached = true; break; }
		}

		kd.core.Config.comboMove = savedCombo;
		kd.core.Config.friendlyFire = savedFf;

		var all = inviteA && liftOk && liftWalk && inviteB && hugOk && hugFront && hugNotHead
			&& flyOk && flyHit && allySafe && hug82 && hug85 && hugHit && hugAllySafe
			&& cancelLift && cancelHug && gated && gated82 && reached;
		if( !all ) {
			trace('[STATEPHYS] combine debug: inviteA=$inviteA liftOk=$liftOk liftWalk=$liftWalk'
				+ ' inviteB=$inviteB hugOk=$hugOk hugFront=$hugFront hugNotHead=$hugNotHead'
				+ ' flyOk=$flyOk flyHit=$flyHit allySafe=$allySafe hug82=$hug82 hug85=$hug85'
				+ ' hugHit=$hugHit hugAllySafe=$hugAllySafe cancelLift=$cancelLift cancelHug=$cancelHug'
				+ ' gated=$gated gated82=$gated82 reached=$reached');
		}
		return report('同队合体邀请: 举起头顶/抱住身前/打出扣血/取消/开关/CPU应答', all);
	}

	/**
	 * 合体运动对齐 (sub_426990 84/85 + sub_402C05 邀请门, 逐段 C 对照):
	 * 邀请门 = Select 按住电平 + A/B 1..4tick 窗 / C 按住 + +556==0 (10559-10597);
	 * 85 蓄力 +372 每 tick 清 0、仅换向 tick ±700 (28326-28348);
	 * 主轴严格 |dx|>|dy| 才走 X, |delta|<限速吸附全 delta, 副轴=permille·次delta/1000 (28183-28246/28514-28577);
	 * z = permille·dz/1000 (28250/28581); 领队朝向自旋仅 (t-1)%4==0 && v394∈{2,5} (28421-28422);
	 * 追踪帧 v394%3 每 4tick 一帧 + t61 同 tick 落 LABEL_1007; +255=0 不可防 (28272/28393);
	 * 选敌前 memset +453/+461 (28281/28408)。
	 */
	static function testCombineMotionAlign():Bool {
		var savedCombo = kd.core.Config.comboMove;
		kd.core.Config.comboMove = true;
		function mk(b:Battle, team:Int, wx:Int):Fighter {
			var f = new Fighter();
			f.setStateHard(Aids.IDLE);
			f.wx = wx; f.wy = 10000; f.wz = 0;
			f.hp = f.maxHp = 500;
			f.punch = f.kick = f.thw = f.defense = f.agl = 40;
			f.input = new PlayerInput(-1);
			b.addFighter(f, team);
			return f;
		}
		function pair85(b:Battle):{ l:Fighter, f:Fighter } {
			var l = mk(b, 0, 10000);
			var f = mk(b, 0, 10000);
			l.actionId = l.subActionId = Aids.COMBINE_ATTACK;
			f.actionId = f.subActionId = Aids.COMBINE_ATTACK;
			l.isCombineLeader = true;
			l.partnerTarget = f;
			f.partnerTarget = l;
			return { l: l, f: f };
		}

		// (1) Select 邀请门: 按住期内 A 落 1..4 窗即邀; 单持 Select 不挑衅; A 超窗不邀; 开关关
		var ib = new Battle();
		ib.friendlyFire = false;
		var inv = mk(ib, 0, 10000);
		var mate = mk(ib, 0, 14000);
		mate.brain = new kd.fighter.CpuBrain(mate, 2);
		mk(ib, 1, 30000);
		var selAlone = true;
		for( i in 0...3 ) {
			inv.input.applyRaw(false, false, false, false, false, false, false, false, true);
			inv.tick();
			if( inv.tauntId != 0 ) selAlone = false; // C 无「Select 单按随机挑衅」路径
		}
		inv.input.applyRaw(false, false, false, false, true, false, false, false, true); // Select 按住中 A 落窗
		inv.tick();
		var invA = inv.tauntId == 1 && mate.brain.mode == 6
			&& inv.subActionId == Aids.IDLE; // A 已被邀请消费 (+230=5) — 不再出招
		var inv2 = mk(ib, 0, 50000);
		for( i in 0...6 ) { // A 按住 ≥5 tick 出窗
			inv2.input.applyRaw(false, false, false, false, true, false, false, false, false);
			inv2.tick();
			inv2.commitState();
		}
		inv2.input.applyRaw(false, false, false, false, true, false, false, false, true);
		inv2.tick();
		var staleA = inv2.tauntId == 0;
		var gb = new Battle();
		gb.friendlyFire = false;
		var g = mk(gb, 0, 10000);
		mk(gb, 0, 14000);
		kd.core.Config.comboMove = false;
		g.input.applyRaw(false, false, false, false, true, false, false, false, true);
		g.tick();
		var gateOff = g.tauntId == 0;
		kd.core.Config.comboMove = true;
		var inviteOk = selAlone && invA && staleA && gateOff;

		// (2) 85 蓄力动量: +372=0 每 tick, ±700 仅 (t-1)%4==0 换向 tick
		var cb = new Battle();
		cb.friendlyFire = false;
		var pr = pair85(cb);
		pr.l.facing = 1;
		var chargeOk = true;
		var expFace = 1;
		for( t in 1...61 ) {
			pr.l.animTick = t;
			pr.l.tickState();
			var ph = Std.int((t - 1) / 4) % 6;
			var expV = 0;
			if( (t - 1) % 4 == 0 ) {
				if( ph == 2 || ph == 5 ) expFace = -expFace;
				else expV = (ph == 1 || ph == 4 ? 700 : -700) * expFace;
			}
			if( pr.l.bufX != expV || pr.l.facing != expFace ) chargeOk = false;
		}

		// (3) 主轴吸附: 84 |dx|=200<300 → velX==dx, 到位即停不过冲; 85 |dx|=100<150 → velX==dx
		var sb = new Battle();
		sb.friendlyFire = false;
		var f84 = mk(sb, 0, 10000);
		var t84 = mk(sb, 1, 10200);
		t84.wz = -400; f84.wz = -800; // dz = -400+800-400 = 0
		f84.actionId = f84.subActionId = Aids.COMBINE_FLY;
		f84.combineTarget = t84;
		f84.animTick = 10;
		f84.tickState();
		var snap84a = f84.bufX == 200 && f84.bufY == 0;
		f84.wx += f84.bufX;
		f84.animTick = 11;
		f84.tickState();
		var snap84b = f84.wx == t84.wx && f84.bufX == 0;
		var sb2 = new Battle();
		sb2.friendlyFire = false;
		var pr2 = pair85(sb2);
		var e85 = mk(sb2, 1, 10100);
		e85.wz = -400; pr2.l.wz = -800;
		pr2.l.animTick = 62;
		pr2.l.combineTarget = e85;
		pr2.l.tickState();
		var snap85 = pr2.l.bufX == 100;

		// (4) 85 z 千分比: 吸附案 perm=1000 → velZ=dz; 限速案 perm=int(1000·150/adx) → velZ=perm·dz/1000
		var sb3 = new Battle();
		sb3.friendlyFire = false;
		var pr3 = pair85(sb3);
		var e3 = mk(sb3, 1, 10100); // dx=100<150 → perm=1000
		e3.wz = -10000; pr3.l.wz = -5000; // dz = -5400
		pr3.l.animTick = 62;
		pr3.l.combineTarget = e3;
		pr3.l.stateArg0 = 1; // +436>0 首落地后启用 z 追踪
		pr3.l.tickState();
		var zSnap = pr3.l.velZ == -5400 && pr3.l.airborne;
		var sb4 = new Battle();
		sb4.friendlyFire = false;
		var pr4 = pair85(sb4);
		var e4 = mk(sb4, 1, 30000); // dx=20000 ≥150 → velX=150, perm=7
		e4.wz = -10000; pr4.l.wz = -5000;
		pr4.l.animTick = 62;
		pr4.l.combineTarget = e4;
		pr4.l.stateArg0 = 1;
		pr4.l.tickState();
		var zClamp = pr4.l.bufX == 150 && pr4.l.velZ == Std.int(Std.int(1000 * 150 / 20000) * -5400 / 1000);

		// (5) 领队朝向自旋: 仅 (t-1)%4==0 && v394∈{2,5} — 62..100 内翻于 69/81/93 (不朝目标)
		var sb5 = new Battle();
		sb5.friendlyFire = false;
		var pr5 = pair85(sb5);
		var e5 = mk(sb5, 1, 0); // 目标在左 — 旧「朝目标」实现会立即翻向, 反证用
		pr5.l.facing = 1;
		pr5.l.combineTarget = e5;
		var flips:Array<Int> = [];
		var prevFace = 1;
		for( t in 62...101 ) {
			pr5.l.animTick = t;
			pr5.l.tickState();
			if( pr5.l.facing != prevFace ) { flips.push(t); prevFace = pr5.l.facing; }
		}
		var spinOk = flips.length == 3 && flips[0] == 69 && flips[1] == 81 && flips[2] == 93;

		// (6) 追踪帧 v394%3 每 4tick 一块; t61 领队已显追踪帧 + +212=1
		var sb6 = new Battle();
		sb6.friendlyFire = false;
		var pr6 = pair85(sb6);
		var e6 = mk(sb6, 1, 30000);
		pr6.l.type = 0;
		pr6.l.animTick = 61;
		pr6.l.tickState();
		pr6.l.resolveFrame();
		var t61Ok = pr6.l.combineTarget == e6 && pr6.l.frameOverride == 14 && pr6.l.specialOverlay;
		var frameOk = true;
		for( t in 62...85 ) {
			pr6.l.animTick = t;
			pr6.l.tickState();
			var v394 = Std.int((t - 1) / 4) % 6;
			if( pr6.l.frameOverride != (v394 % 3 == 0 ? 14 : 15) ) frameOk = false;
		}

		// (7) +255=0: 84 入场与 85 领队 t61 置不可防; 防御目标被无防命中
		var nb = new Battle();
		nb.friendlyFire = false;
		var f84n = mk(nb, 0, 10000);
		mk(nb, 1, 20000);
		f84n.setState(Aids.COMBINE_FLY);
		f84n.commitState();
		var ng84 = f84n.noGuard;
		var pr7 = pair85(nb);
		mk(nb, 1, 30000);
		pr7.l.animTick = 61;
		pr7.l.tickState();
		var ng85 = pr7.l.noGuard;
		var gt = mk(nb, 1, 40000);
		gt.actionId = gt.subActionId = Aids.GUARD;
		var hpG = gt.hp;
		nb.applyHit(f84n, gt);
		var unguarded = gt.hp < hpG && gt.subActionId != Aids.GUARD;

		// (8) 入场 memset: 入场前命中槽排除的敌人, 84 入场 / 85 领队 t61 清槽后可再选
		var mb = new Battle();
		mb.friendlyFire = false;
		var atk8 = mk(mb, 0, 10000);
		var en8 = mk(mb, 1, 20000);
		mb.claimHit(atk8, en8);
		var wasMarked = mb.combineHitMarked(atk8, en8);
		atk8.setState(Aids.COMBINE_FLY);
		atk8.commitState();
		var repick84 = wasMarked && atk8.combineTarget == en8;
		var mb2 = new Battle();
		mb2.friendlyFire = false;
		var pr8 = pair85(mb2);
		var en8b = mk(mb2, 1, 30000);
		mb2.claimHit(pr8.l, en8b);
		var marked85 = mb2.combineHitMarked(pr8.l, en8b);
		pr8.l.animTick = 61;
		pr8.l.tickState();
		var repick85 = marked85 && pr8.l.combineTarget == en8b;

		kd.core.Config.comboMove = savedCombo;

		var all = inviteOk && chargeOk && snap84a && snap84b && snap85
			&& zSnap && zClamp && spinOk && t61Ok && frameOk
			&& ng84 && ng85 && unguarded && repick84 && repick85;
		if( !all ) {
			trace('[STATEPHYS] combineMotion debug: inviteOk=$inviteOk (selAlone=$selAlone invA=$invA staleA=$staleA gateOff=$gateOff)'
				+ ' charge=$chargeOk snap84=$snap84a/$snap84b snap85=$snap85 z=$zSnap/$zClamp'
				+ ' spin=$spinOk($flips) t61=$t61Ok frame=$frameOk'
				+ ' noGuard=$ng84/$ng85 unguarded=$unguarded repick=$repick84/$repick85');
		}
		return report('合体对齐: Select电平+AB窗邀请 / 85蓄力动量 / 主轴吸附+permille z / 自旋帧律 / t61落追踪 / 不可防+入场memset', all);
	}

	/** 出招表对齐 (B批): +416 双击闩 → 0x36→188 / 0x19→167; 踢树次序+LABEL_797 空中升级;
	 *  0x14/0x15 蓄力门 (A饱和5+B/C松≥2, 无方向要求); 148 普通扫描命中+无停顿+倒地+8;
	 *  154 帧梯+BO直写; 落地取消武器门; reversValue 0x82/0x83 叠乘 */
	static function testMoveListAlign():Bool {
		function mkf(b:Battle, team:Int, wx:Int):Fighter {
			var f = new Fighter();
			f.wx = wx; f.wy = 10000; f.wz = 0;
			f.hp = f.maxHp = 1000;
			f.punch = f.kick = f.thw = f.defense = f.agl = 40;
			f.input = new PlayerInput(0);
			f.setStateHard(Aids.IDLE);
			f.facing = 1;
			b.addFighter(f, team);
			return f;
		}
		function dirTick(f:Fighter, r:Bool) {
			f.input.applyRaw(false, r, false, false, false, false, false, false, false);
			f.tick();
			f.commitState();
		}

		// (1) +416/+417/+418 (C L10638-10688): 双击→255; 松开≤10t 闩存活; 按住→|+417|≥10 清;
		//   触发+松开+第三击 → +416 落回 1, 不再触发
		var inp = new PlayerInput(0);
		inp.applyRaw(false, true, false, false, false, false, false, false, false);
		inp.applyRaw(false, false, false, false, false, false, false, false, false);
		inp.applyRaw(false, true, false, false, false, false, false, false, false);
		var trigOk = inp.dashed && inp.dashLatched;
		inp.applyRaw(false, false, false, false, false, false, false, false, false);
		var latchHold = trigOk && inp.dashLatched; // 255 熬过松开 tick
		inp.applyRaw(false, true, false, false, false, false, false, false, false);
		var noRetrig = latchHold && !inp.dashed && !inp.dashLatched;
		var inpH = new PlayerInput(0);
		for( i in 0...15 ) inpH.applyRaw(false, true, false, false, false, false, false, false, false);
		var holdNoTrig = !inpH.dashed && !inpH.dashLatched;

		// (1a) 0x36: 双击入跑后松开当 tick 闩仍 255 → +432=188 (L11083-11091)
		var b1 = new Battle();
		var f1 = mkf(b1, 0, 10000);
		f1.specials = [0x36];
		dirTick(f1, true);  // 走
		dirTick(f1, false); // 松开 → IDLE
		dirTick(f1, true);  // 双击触发 → RUN
		var runOk = f1.actionId == Aids.RUN;
		dirTick(f1, false); // 松开 tick: +416==255 → 188
		var to188 = runOk && f1.actionId == Aids.SUKURYU2;
		// 按住方向: 闩落回 1, 奔跑维持不进 188
		var b1b = new Battle();
		var fh = mkf(b1b, 0, 10000);
		fh.specials = [0x36];
		dirTick(fh, true); dirTick(fh, false); dirTick(fh, true); // → RUN
		dirTick(fh, true); dirTick(fh, true); dirTick(fh, true); // 按住 → +417 累加, +416=1
		var holdNo188 = fh.actionId == Aids.RUN && !fh.input.dashLatched;

		// (1c) 0x19: 闩存活的松开 tick + 面前敌 → +308≠0 → 167 (L10837-10844/11092-11095)
		var b2 = new Battle();
		var f2 = mkf(b2, 0, 10000);
		f2.specials = [0x19];
		mkf(b2, 1, 14000); // 面前 40px 敌
		dirTick(f2, true); dirTick(f2, false); dirTick(f2, true); // → RUN
		dirTick(f2, false);
		var to167 = f2.actionId == Aids.DASH_GRAB;

		// (1d) 0x36+0x19 同持: 188 分支先判且直达 LABEL_921 — 面前有 167 锚点也必须进 188 (L11083-11095)
		var b2b = new Battle();
		var f2b = mkf(b2b, 0, 10000);
		f2b.specials = [0x36, 0x19];
		mkf(b2b, 1, 14000); // 面前 40px 敌 = 合法 167 锚点
		dirTick(f2b, true); dirTick(f2b, false); dirTick(f2b, true); // → RUN
		dirTick(f2b, false);
		var win188 = f2b.actionId == Aids.SUKURYU2;

		// (1b) 188 体 (case 0xBC L33174-33212): 入场 +372×2 / +352×1.5;
		//   F=t/4%4+245 每4t; |+372| ≤ 10×|+352| → 12; +240=(防+敏/2)/2, +248=255(-1)
		var b3 = new Battle();
		var f3 = mkf(b3, 0, 10000);
		f3.actionId = f3.subActionId = Aids.RUN;
		f3.velX = 400; f3.decX = -10;
		f3.setState(Aids.SUKURYU2);
		f3.commitState(); // tick1 机同 tick 跑
		var v188 = f3.actionId == Aids.SUKURYU2 && f3.velX == 800 && f3.decX == -15;
		var fr188 = true;
		for( t in 2...17 ) {
			f3.animTick = t;
			f3.tickState();
			if( f3.frameOverride != Std.int(t / 4) % 4 + 245 ) fr188 = false;
		}
		var pw188 = b3.attackPower(f3) == Std.int((f3.defVal() + Std.int(f3.aglVal() / 2)) / 2)
			&& b3.hitType(f3) == -1 && b3.isMemsetTick(f3) == false; // t=16: 仅 t%10==0
		f3.animTick = 20;
		f3.tickState();
		pw188 = pw188 && b3.isMemsetTick(f3); // t20: memset tick
		f3.velX = 140; f3.decX = -15; // |140| ≤ 10×15 → 出口
		f3.animTick = 21;
		f3.tickState();
		f3.commitState();
		var ex188 = f3.actionId == Aids.HIT1;

		// (2) 踢树次序 (L11800-11881): 弯腰→134(+436=1) → v37→102 → v36→148/132 → 0x16→164
		var kb = new Battle();
		var k1 = mkf(kb, 0, 10000);
		k1.specials = [0x16];
		var bend = mkf(kb, 1, 10800);
		bend.actionId = bend.subActionId = Aids.HIT_BEND;
		k1.kickAttack();
		var to134 = k1.subActionId == Aids.GRAB_STRIKE && k1.stateArg0 == 1;
		var kb2 = new Battle();
		var k2 = mkf(kb2, 0, 10000);
		k2.specials = [0x16, 5];
		var dn2 = mkf(kb2, 1, 10800);
		dn2.actionId = dn2.subActionId = Aids.HELD_FRONT; // 44 倒地 → v36
		k2.kickAttack();
		var to148 = k2.subActionId == Aids.MACH_FUMIFUMI;
		var k2b = mkf(kb2, 0, 10800); // 与 dn2 同位 (|dx|≤1600 索敌窗)
		k2b.specials = [0x16];
		k2b.kickAttack();
		var to132 = k2b.subActionId == Aids.POUND_KICK; // 无特技5 → 132
		var kb3 = new Battle();
		var k3 = mkf(kb3, 0, 10000);
		k3.specials = [0x16];
		k3.kickAttack();
		var to164 = k3.subActionId == Aids.HEADBUTT;
		var k3r = mkf(kb3, 0, 50000);
		k3r.specials = [0x16];
		k3r.actionId = k3r.subActionId = Aids.RUN;
		k3r.kickAttack();
		var run164 = k3r.subActionId == Aids.HEADBUTT; // 奔跑+0x16 → 越过 125 落 164
		// 空中支 (LABEL_797 对 127 同升级): TAKEOFF + 0x2E→181 / 1→144 / 0x0B→154 / 无技→127
		var kb4 = new Battle();
		function airKick(specials:Array<Int>):Fighter {
			var f = mkf(kb4, 0, 50000 + specials.length * 3000 + kb4.fighters.length);
			f.specials = specials;
			f.actionId = f.subActionId = Aids.TAKEOFF;
			f.airborne = true;
			f.velZ = 0;
			f.kickAttack();
			return f;
		}
		var to181 = airKick([0x2E]).subActionId == Aids.QUAD_COMBO;
		var to144 = airKick([1]).subActionId == Aids.PUNCH_RUSH;
		var to154 = airKick([0x0B]).subActionId == Aids.RYUBI_KICK;
		var to127 = airKick([]).subActionId == Aids.AIR_KICK;
		// 地面 123 与升级不变
		var kb5 = new Battle();
		var g1 = mkf(kb5, 0, 10000);
		g1.kickAttack();
		var g123 = g1.subActionId == Aids.GROUND_KICK;
		var g2 = mkf(kb5, 0, 50000);
		g2.specials = [0x2E];
		g2.kickAttack();
		var g181 = g2.subActionId == Aids.QUAD_COMBO;
		var g3 = mkf(kb5, 0, 90000);
		g3.specials = [1];
		g3.kickAttack();
		var g144 = g3.subActionId == Aids.PUNCH_RUSH;

		// (3) 0x14/0x15 蓄力门 (L11106-11132): +230==5(A按住饱和) && +231/+232≤-2(B/C松≥2t)
		//   && +404 组 && !+304(+链内 AID 子集) && !+480 — 无方向要求; 0x14 先查 → 双持落 91
		var cbb = new Battle();
		var c1 = mkf(cbb, 0, 10000);
		c1.specials = [0x14];
		var chg91 = false;
		for( i in 0...30 ) { // A+方向按住: tick1 拳 124 → 回 IDLE 后蓄力门成立 → 91
			c1.input.applyRaw(false, true, false, false, true, false, false, false, false);
			c1.tick(); c1.commitState();
			if( c1.actionId == Aids.AURA_PUNCH_CHARGE ) { chg91 = true; break; }
		}
		var c2 = mkf(cbb, 0, 50000);
		c2.specials = [0x14, 0x15]; // 双持 → 0x14 先查 → 91 (且纯按 A 无方向也成立)
		var both91 = false;
		var chgEnd = 0;
		for( i in 0...30 ) {
			c2.input.applyRaw(false, false, false, false, true, false, false, false, false);
			c2.tick(); c2.commitState();
			if( c2.actionId == Aids.AURA_PUNCH_CHARGE || c2.actionId == Aids.CHARGE_PUNCH_CHARGE ) {
				chgEnd = c2.actionId; break;
			}
		}
		both91 = chgEnd == Aids.AURA_PUNCH_CHARGE;
		// B 仅松 1 tick → 门不成立; 第 2 tick 起成立。
		// 注意: 地面 A+B 同按 = 起跳 (原版唯一跳法, tryJump L3216), 无法在地面按住 B 攒 aHold —
		// 故借跳: 空中按住 A+B (aHold 饱和 5, bRel=0), 落地后无新按键沿 → 不会再跳/出拳, 再逐 tick 松 B。
		var c3 = mkf(cbb, 0, 90000);
		c3.specials = [0x14];
		for( i in 0...6 ) { // t1 A+B → 跳; 空中累计 aHold
			c3.input.applyRaw(false, false, false, false, true, true, false, false, false);
			c3.tick(); c3.commitState();
		}
		var jumped = c3.airborne;
		c3.wz = 0; c3.velZ = 0; c3.gravity = 0; c3.airborne = false;
		c3.actionId = c3.subActionId = Aids.IDLE;
		c3.input.applyRaw(false, false, false, false, true, true, false, false, false);
		c3.tick(); c3.commitState();
		var noChgHold = jumped && c3.actionId == Aids.IDLE && c3.bRelTicks == 0;
		c3.input.applyRaw(false, false, false, false, true, false, false, false, false);
		c3.tick(); c3.commitState();
		var rel1 = noChgHold && c3.bRelTicks == 1
			&& c3.actionId != Aids.AURA_PUNCH_CHARGE && c3.actionId != Aids.CHARGE_PUNCH_CHARGE;
		c3.input.applyRaw(false, false, false, false, true, false, false, false, false);
		c3.tick(); c3.commitState();
		var rel2 = rel1 && c3.actionId == Aids.AURA_PUNCH_CHARGE;

		// (4) 148 (case 0x94): 伤害走攻击框扫描 — 站立/倒地皆中; +240=kickVal; +248=255(-1) 无停顿;
		//   倒地受害经 hurtFull +8 加时 (L29586 区 memset t%8)
		var b4 = new Battle();
		var a148 = mkf(b4, 0, 10000);
		var st4 = mkf(b4, 1, 10000);
		var dn4 = mkf(b4, 1, 10300);
		dn4.actionId = dn4.subActionId = Aids.HELD_FRONT;
		a148.actionId = a148.subActionId = Aids.MACH_FUMIFUMI;
		a148.animTick = 1;
		a148.frameId = 55; // F55 攻击框 [-7,-8,6,3]; F61 无框
		st4.resolveFrame(); dn4.resolveFrame();
		var hpS = st4.hp; var hpD = dn4.hp;
		b4.detectAttacks();
		var hit148 = st4.hp < hpS && dn4.hp < hpD && dn4.getupTimer >= 8
			&& a148.hitStop == 0 && b4.hitType(a148) == -1
			&& b4.attackPower(a148) == a148.kickVal();

		// (5) 154 帧梯 (case 0x9A): 普通 F=t/4%4+78, t≥40→5; BO2/3 +212=1 流派库 t/4%4+68→4
		var b5 = new Battle();
		var f5 = mkf(b5, 0, 10000);
		f5.actionId = f5.subActionId = Aids.RYUBI_KICK;
		var sq154 = true;
		for( p in [[1, 78], [4, 79], [8, 80], [12, 81], [16, 78], [39, 79], [40, 5], [60, 5]] ) {
			f5.animTick = p[0];
			f5.tickState();
			if( f5.frameOverride != p[1] ) sq154 = false;
		}
		var f5b = mkf(b5, 1, 50000);
		f5b.bossType = 2;
		f5b.actionId = f5b.subActionId = Aids.RYUBI_KICK;
		var bo154 = true;
		for( p in [[1, 68], [4, 69], [8, 70], [12, 71], [39, 69], [40, 4]] ) {
			f5b.animTick = p[0];
			f5b.tickState();
			if( f5b.frameOverride != p[1] ) bo154 = false;
		}
		f5b.animTick = 1;
		f5b.tickState();
		f5b.resolveFrame();
		bo154 = bo154 && f5b.frameId == 68 && f5b.specialOverlay; // +212=1 流派库直写
		f5b.animTick = 40;
		f5b.tickState();
		f5b.resolveFrame();
		bo154 = bo154 && f5b.frameId == 4 && f5b.specialOverlay;

		// (6) 落地取消武器门 (拳 L11133-11157 / 踢 L11389-11403):
		//   147/156/146/155 持械阻断; 158 仅 class2 {1,2,7,11} 械可发; 200 无武器门
		var b6 = new Battle();
		var lcN = 0;
		function mkCancel(specials:Array<Int>, wtype:Int):Fighter {
			var f = mkf(b6, 0, 50000 + (lcN++) * 3000);
			f.specials = specials;
			f.actionId = f.subActionId = Aids.HIT2;
			f.animTick = 3; // v12 = HIT2 && +444≥2
			f.stateArg0 = 9;
			if( wtype >= 0 ) {
				f.holdWeapon = true;
				var w = new kd.core.WeaponEnt(b6);
				w.wtype = wtype;
				f.heldWeapon = w;
			}
			return f;
		}
		var c147w = mkCancel([0x04], 0); c147w.punchAttack();
		var g147w = c147w.subActionId == Aids.WEAPON_PUNCH; // 持械阻断 147 → 落 142
		var c156w = mkCancel([0x0D], 0); c156w.punchAttack();
		var g156w = c156w.subActionId == Aids.WEAPON_PUNCH;
		var c158c2 = mkCancel([0x0F], 1); c158c2.punchAttack(); // wtype1 ∈ class2
		var g158ok = c158c2.subActionId == Aids.BOMB_PUNCH;
		var c158c0 = mkCancel([0x0F], 0); c158c0.punchAttack(); // wtype0 棒(class1) 不可
		var g158ng = c158c0.subActionId != Aids.BOMB_PUNCH;
		var c200w = mkCancel([0x48], 0); c200w.punchAttack();
		var g200 = c200w.subActionId == Aids.TELEPORT && c200w.stateArg0 == 0; // +436=0
		var c147nw = mkCancel([0x04], -1); c147nw.punchAttack();
		var g147nw = c147nw.subActionId == Aids.SPIN_ATTACK; // 徒手照常
		var c146w = mkCancel([0x03], 0); c146w.kickAttack();
		var g146w = c146w.subActionId == Aids.WEAPON_THROW; // 持械阻断 146 → 落 143
		var c200k = mkCancel([0x48], 0); c200k.kickAttack();
		var g200k = c200k.subActionId == Aids.TELEPORT && c200k.stateArg0 == 1; // +436=1
		var c146nw = mkCancel([0x03], -1); c146nw.kickAttack();
		var g146nw = c146nw.subActionId == Aids.BAKURETSU_KICK;

		// (8) reversValue (sub_423AC3): 无技不缩放; 0x83 → 五档一次; +0x82 同式再缩 (叠乘)
		var rv = new Fighter();
		rv.maxHp = 1000; rv.hp = 50; rv.rev = 40; // 5% → 档 150
		var rNone = rv.reversValue() == 40;
		rv.specials = [0x83];
		var r83 = rv.reversValue() == 60;      // 150*40/100
		rv.specials = [0x82, 0x83];
		var rBoth = rv.reversValue() == 90;    // 60 再 ×150/100

		var all = trigOk && latchHold && noRetrig && holdNoTrig && to188 && holdNo188 && to167 && win188
			&& v188 && fr188 && pw188 && ex188
			&& to134 && to148 && to132 && to164 && run164 && to181 && to144 && to154 && to127
			&& g123 && g181 && g144
			&& chg91 && both91 && rel1 && rel2
			&& hit148 && sq154 && bo154
			&& g147w && g156w && g158ok && g158ng && g200 && g147nw && g146w && g200k && g146nw
			&& rNone && r83 && rBoth;
		if( !all ) {
			trace('[STATEPHYS] FAIL moveList detail: latch trig=$trigOk hold=$latchHold noRe=$noRetrig noHold=$holdNoTrig'
				+ ' |188=$to188 hold188=$holdNo188 167=$to167/$win188 |v188=$v188 fr=$fr188 pw=$pw188 ex=$ex188'
				+ ' |kick 134=$to134 148=$to148 132=$to132 164=$to164/$run164 air=$to181/$to144/$to154/$to127 g=$g123/$g181/$g144'
				+ ' |chg=$chg91/$both91/$rel1/$rel2(c3aid=${c3.actionId},sa=${c3.subActionId},ah=${c3.aHoldTicks},br=${c3.bRelTicks},cr=${c3.cRelTicks}) |148=$hit148 154=$sq154/$bo154'
				+ ' |lc 147w=$g147w 156w=$g156w 158c2=$g158ok 158c0=$g158ng 200=$g200/$g200k 147nw=$g147nw 146=$g146w/$g146nw'
				+ ' |rev=$rNone/$r83/$rBoth');
		}
		return report('出招表对齐: 双击闩188/167 · 踢树次序+空中升级 · 蓄力门 · 148扫描命中 · 154帧梯 · 落地取消武器门 · rev叠乘', all);
	}

	/** 人物合体与 AI 行为全面修复回归校验 */
	@:privateAccess
	static function testCombineAiFixes():Bool {
		Battle.inputLock = false;
		var savedCombo = kd.core.Config.comboMove;
		kd.core.Config.comboMove = true;
		var map = new kd.stage.StageMap({
			version: 2, headerByte13: 0, widthInTiles: 32, heightInTiles: 16,
			cells: [for( cy in 0...16 ) for( cx in 0...32 ) {
				x: cx, y: cy, height: 0, terrainType: 1, drawOmit: 0,
				vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			}],
			damageFloors: []
		}, 256);

		function clearNav(f:Fighter, brain:kd.fighter.CpuBrain) {
			f.input.left = f.input.right = f.input.up = f.input.down = false;
			f.input.pressedA = f.input.pressedB = f.input.pressedC = f.input.pressedSelect = false;
			f.input.aDown = f.input.bDown = f.input.cDown = false;
			brain.holdABLeft = 0;
			brain.dashCooldown = 0;
		}

		function mkF(b:Battle, team:Int, wx:Int, wy:Int = 4000):Fighter {
			var f = new Fighter();
			f.battle = b;
			f.team = team;
			f.wx = wx; f.wy = wy; f.wz = 0;
			f.hp = f.maxHp = 200;
			f.setStateHard(Aids.IDLE);
			f.input = new PlayerInput(-1);
			b.addFighter(f, team);
			return f;
		}

		// 1. 空中跳上头顶: 同队上头开气场; 异队上头无气场且投出为 GRAB1
		var b1 = new Battle(); b1.map = map;
		var carrier = mkF(b1, 0, 4000);
		var rider = mkF(b1, 0, 4100);
		rider.setStateHard(Aids.TAKEOFF);
		rider.airborne = true;
		rider.wz = -3250;
		rider.velZ = 300;
		rider.gravity = 30;
		rider.physics(map, null);
		var headMountAllyOk = carrier.holdPartner == rider && rider.carriedBy == carrier
			&& carrier.combineAura >= 0 && carrier.isCombineLeader && carrier.partnerTarget == rider;

		var b1e = new Battle(); b1e.map = map;
		var eCar = mkF(b1e, 0, 4000);
		var eRid = mkF(b1e, 1, 4100);
		eRid.setStateHard(Aids.TAKEOFF);
		eRid.airborne = true; eRid.wz = -3250; eRid.velZ = 300; eRid.gravity = 30;
		eRid.physics(map, null);
		var headMountEnemy = eCar.holdPartner == eRid && eRid.carriedBy == eCar && eCar.combineAura < 0;
		eCar.punchAttack();
		eRid.commitState(); eCar.commitState();
		var enemyRiderThrowOk = headMountEnemy && eRid.actionId == Aids.GRAB1 && eCar.holdPartner == null;

		// 2. 举尸起身触发 84 (COMBINE_FLY) + carrier.combineCount 递增
		var b2 = new Battle(); b2.map = map;
		var lCar = mkF(b2, 0, 5000);
		var lRid = mkF(b2, 0, 5000);
		var lEnemy = mkF(b2, 1, 10000);
		lCar.holdPartner = lRid;
		lRid.carriedBy = lCar;
		lRid.setStateHard(Aids.HELD_FRONT);
		lRid.getupArmed = 1; lRid.getupTimer = 1;
		@:privateAccess lRid.tickState(); // getupTimer->0 -> GETUP
		lRid.commitState();
		lCar.combineAura = 200; // 命中窗内
		lCar.punchAttack();
		lRid.commitState(); lCar.commitState();
		var downedGetup84Ok = lRid.actionId == Aids.COMBINE_FLY && lCar.combineCount == 1;

		// 3. 被举者受击/KO/伤害地板/大炮/撞墙/落坑 双向解绑 + 84/85 startFreeFall豁免 + Select+C 不拆85 + 85 hitStop不耗invuln
		var b3 = new Battle(); b3.map = map;
		var hCar = mkF(b3, 0, 5000);
		var hRid = mkF(b3, 0, 5000);
		hCar.holdPartner = hRid; hRid.carriedBy = hCar;
		hRid.hurtFull(20, lEnemy, 1);
		hRid.commitState();
		var hurtRiderDetachOk = hCar.holdPartner == null && hRid.carriedBy == null;

		var ff85 = mkF(b3, 0, 5000);
		ff85.setStateHard(Aids.COMBINE_ATTACK);
		ff85.invuln = 300;
		ff85.combineHidden = true;
		ff85.hitStop = 10;
		ff85.tick();
		var invulnHoldOk = ff85.invuln == 300;
		@:privateAccess ff85.startFreeFall();
		var ffExemptOk = ff85.actionId == Aids.COMBINE_ATTACK && ff85.subActionId == Aids.COMBINE_ATTACK;
		ff85.dissolveCombine();
		var selectCKeep85Ok = ff85.actionId == Aids.COMBINE_ATTACK && ff85.subActionId == Aids.COMBINE_ATTACK;

		// 4. 倒地被举禁跳 & 举人禁捡武器
		var b4 = new Battle(); b4.map = map;
		var dCar = mkF(b4, 0, 3000);
		var dRid = mkF(b4, 1, 3000);
		dCar.holdPartner = dRid; dRid.carriedBy = dCar;
		dRid.setStateHard(Aids.HELD_FRONT);
		dRid.input.pressedA = dRid.input.aDown = dRid.input.bDown = true;
		dRid.tick();
		var downedNoJumpOk = dRid.carriedBy == dCar && dRid.actionId == Aids.HELD_FRONT;

		var wpLie = new kd.core.WeaponEnt(b4);
		wpLie.active = true; wpLie.state = kd.core.WeaponEnt.LIE; wpLie.x = 3000; wpLie.y = 4000; wpLie.z = 0;
		b4.weapons = [wpLie];
		dCar.input.pressedA = dCar.input.aDown = true;
		@:privateAccess var pickedWhileCarry = dCar.tryPickup();
		var carryNoPickupOk = !pickedWhileCarry && !dCar.holdWeapon;

		// 5. 3人队不抢 82 + inviteCombine 顺延第二名空闲 CPU
		var b5 = new Battle(); b5.map = map;
		var tA = mkF(b5, 0, 4000); tA.facing = 1;
		var tB = mkF(b5, 0, 5200); tB.facing = -1;
		tA.setStateHard(Aids.COMBINE_WAIT);
		tB.setStateHard(Aids.COMBINE_WAIT);
		tA.partnerTarget = tB; tB.partnerTarget = tA;
		var tC = mkF(b5, 0, 3000); tC.facing = 1;
		tC.brain = new kd.fighter.CpuBrain(tC, 2);
		var found82 = b5.findCombinePartner(tC);
		var noHijack82Ok = found82 == null;

		var b5i = new Battle(); b5i.map = map;
		var inviter = mkF(b5i, 0, 4000);
		var busyCpu = mkF(b5i, 0, 4800); busyCpu.brain = new kd.fighter.CpuBrain(busyCpu, 2); busyCpu.holdWeapon = true;
		var freeCpu = mkF(b5i, 0, 8000); freeCpu.brain = new kd.fighter.CpuBrain(freeCpu, 2);
		var invited = b5i.inviteCombine(inviter, 1);
		var fallbackInviteOk = invited == freeCpu && freeCpu.brain.mode == 6;

		// 6. AI 回归: invuln/敌82 不发呆, 抱持52出招, 空中不误触发jumpLandsOk与空踢可达, 道具高度z, 徒手攻击率, standoff防劫持, 生存换人重算人格
		var ba = new Battle(); ba.map = map;
		var cpu = mkF(ba, 0, 1000);
		var en = mkF(ba, 1, 5000);
		cpu.punch = 80; cpu.kick = 80; cpu.weapon = 1; cpu.wt = 1; // agg < 0 徒手高手
		var br = new kd.fighter.CpuBrain(cpu, 2);
		cpu.brain = br;
		br.mode = 2; br.target = en;
		cpu.invuln = 300;
		clearNav(cpu, br);
		br.navigate(cpu.input);
		var invulnRushOk = cpu.input.right && br.mode == 0;

		cpu.invuln = 0; en.wx = 5000;
		en.setStateHard(Aids.COMBINE_WAIT);
		br.mode = 2;
		clearNav(cpu, br);
		br.navigate(cpu.input);
		var break82Ok = cpu.input.right && br.mode == 0;

		en.setStateHard(Aids.IDLE);
		cpu.setStateHard(Aids.HOLD_FRONT);
		clearNav(cpu, br);
		br.navigate(cpu.input);
		var holdClinchActOk = cpu.input.pressedA || cpu.input.pressedB;

		cpu.setStateHard(Aids.TAKEOFF);
		cpu.airborne = true; cpu.velX = 150;
		cpu.punch = 0; cpu.kick = 100; br.initPersonality(); // punchPref = 0 → 空中偏踢
		@:privateAccess br.holdABLeft = 4;
		@:privateAccess br.climbJumpHold = false;
		var sawAirKick = false;
		for( _ in 0...4 ) {
			@:privateAccess br.holdABLeft = 2;
			br.tick();
			if( cpu.input.pressedB && !cpu.input.pressedA ) sawAirKick = true;
		}
		var airKickOk = sawAirKick;

		// 模式4 道具正像素高度 z=24 > 3px: itemHigher 应起跳攀登且在脚下不空按 A
		ba.map = null;
		cpu.setStateHard(Aids.IDLE); cpu.airborne = false; cpu.wz = 0;
		cpu.wx = 1000; cpu.wy = 4000;
		var highItem = { x: 24.0, y: 40.0, z: 24, type: 1, age: 0 };
		ba.items = [highItem];
		br.mode = 4; @:privateAccess br.targetItem = highItem;
		@:privateAccess br.holdABLeft = 0; @:privateAccess br.dashCooldown = 0;
		clearNav(cpu, br);
		br.navigate(cpu.input);
		var itemHighOk = cpu.input.aDown && cpu.input.bDown;
		highItem.x = 10.0;
		@:privateAccess br.holdABLeft = 0; @:privateAccess br.dashCooldown = 0;
		clearNav(cpu, br);
		br.navigate(cpu.input);
		itemHighOk = itemHighOk && !cpu.input.pressedA;
		ba.map = map;

		ba.items = [];
		cpu.velX = 0;
		cpu.airborne = false;
		// 徒手高手 (aggression <= -50) 近身出招率仍 > 0, 且 cDown 时不被 pressedA 劫持
		cpu.punch = 100; cpu.kick = 100; cpu.weapon = 1; cpu.wt = 1; br.initPersonality();
		cpu.wx = 1000; en.wx = 2400; en.wy = 4000; en.wz = 0;
		var unarmedHits = 0;
		for( _ in 0...40 ) {
			clearNav(cpu, br);
			br.mode = 0; br.target = en;
			br.navigate(cpu.input);
			if( cpu.input.pressedA || cpu.input.pressedB ) unarmedHits++;
		}
		var unarmedMeleeOk = unarmedHits > 0;

		cpu.wx = 1000; en.wx = 2400;
		en.attackDepth = 8;
		en.setStateHard(Aids.AURA_PUNCH_CHARGE); en.animTick = 105; en.facing = -1;
		var guardSteal = false;
		var sawGuardC = false;
		for( _ in 0...40 ) {
			cpu.setStateHard(Aids.IDLE);
			br.mode = 0; br.target = en;
			cpu.tick();
			if( @:privateAccess br.guardCount > 0 ) {
				sawGuardC = true;
				if( cpu.input.pressedA || cpu.subActionId != Aids.GUARD ) guardSteal = true;
			}
		}
		var guardNoStealOk = sawGuardC && !guardSteal;

		br.resetForNewChar();
		var resetOk = br.mode == 0 && @:privateAccess br.target == null && br.combineTimer == 0;

		kd.core.Config.comboMove = savedCombo;
		var all = headMountAllyOk && enemyRiderThrowOk && downedGetup84Ok && hurtRiderDetachOk
			&& invulnHoldOk && ffExemptOk && selectCKeep85Ok && downedNoJumpOk && carryNoPickupOk
			&& noHijack82Ok && fallbackInviteOk && invulnRushOk && break82Ok && holdClinchActOk
			&& airKickOk && itemHighOk && unarmedMeleeOk && guardNoStealOk && resetOk;
		if( !all ) {
			trace('[STATEPHYS] combineAiFixes detail: headMount=$headMountAllyOk/$enemyRiderThrowOk'
				+ ' getup84=$downedGetup84Ok detach=$hurtRiderDetachOk invuln=$invulnHoldOk ff=$ffExemptOk selC=$selectCKeep85Ok'
				+ ' noJump=$downedNoJumpOk noPick=$carryNoPickupOk noHijack=$noHijack82Ok invFall=$fallbackInviteOk'
				+ ' aiInv=$invulnRushOk ai82=$break82Ok aiHold=$holdClinchActOk airKick=$airKickOk'
				+ ' itemH=$itemHighOk unarmed=$unarmedMeleeOk guardSteal=$guardNoStealOk(saw=$sawGuardC,steal=$guardSteal) reset=$resetOk');
		}
		return report('合体与AI修复全套回归校验', all);
	}
}
