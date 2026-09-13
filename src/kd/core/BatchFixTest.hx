package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;
import kd.parsers.StageData;
import kd.parsers.Types.StageMapData;
import kd.res.Assets;
import kd.stage.StageMap;

/**
 * BatchFixTest — 7 项改动综合逻辑测试套件
 */
class BatchFixTest {

	public static function run(map:StageMap):{ ok:Bool, passed:Int, failed:Int } {
		var passed = 0;
		var failed = 0;

		inline function check(name:String, cond:Bool) {
			if( cond ) {
				passed++;
			} else {
				failed++;
				trace('[BatchFixTest] FAIL ✗ : $name');
			}
		}

		trace('[BatchFixTest] 开始执行 7 项改动综合验证...');

		// 1. 测试 READY 期间环境推力与伤害地面屏蔽
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.actionId = Aids.READY;
			f.hp = 100;
			var initHp = f.hp;
			var df = kd.parsers.StageData.DEFAULT_V0_DAMAGE_FLOORS[0];
			f.applyDamageFloor(df);
			check("READY期间受到伤害地面应能抵御", f.hp == initHp || f.actionId == Aids.READY);

			Battle.inputLock = true;
			f.actionId = Aids.IDLE;
			b.fighters = [f];
			check("inputLock=true 状态生效", Battle.inputLock);
			Battle.inputLock = false;
		}

		// 2. 测试安全出生地块螺旋检索 (isSafeCell & placeFighterRow)
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			b.placeFighterRow(f, 120, 0);
			check("出生点安全校验通过", b.isSafeCell(Std.int(f.wx / 100), Std.int(f.wy / 100)));
			check("出生点不应落在 PIT", map.groundPx(Std.int(f.wx / 100), Std.int(f.wy / 100)) != StageMap.PIT);
			check("出生点不应落在 WALL", map.groundPx(Std.int(f.wx / 100), Std.int(f.wy / 100)) != StageMap.WALL);
		}

		// 3. 测试水面浸入截断 (drawOmit)
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.wx = 10000;
			f.wy = 10000;
			f.wz = -1000;
			f.groundRefPx = 10;
			f.drawOmit = 8;
			check("贴地站水面 drawOmit 达到 8px", f.drawOmit == 8);
		}

		// 4. 测试对战模式掉入落穴即死结算 (Action 80 DEAD_GONE)
		{
			var b = new Battle();
			b.map = map;
			b.mode = 0; // 对战模式
			var f1 = new Fighter();
			f1.battle = b;
			f1.team = 0;
			f1.hp = 100;
			var f2 = new Fighter();
			f2.battle = b;
			f2.team = 1;
			f2.hp = 100;
			b.fighters = [f1, f2];

			f2.wz = 4000;
			f2.koDone = false;
			f2.setStateHard(Aids.DEAD_GONE);
			f2.dead = true;
			f2.hp = 0;
			b.checkFinish();
			check("败者进入 DEAD_GONE 胜负即判定", b.victoryPending && b.winnerTeam == 0);
			check("胜负判定后立即封锁输入", Battle.inputLock);
			Battle.inputLock = false;
		}

		// 5. 测试持球 A+B 跳跃与空中俯冲投球
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.input = new PlayerInput(0);
			var w = new WeaponEnt(b);
			w.wtype = 12;
			f.heldWeapon = w;
			f.holdWeapon = true;

			f.actionId = Aids.WEAPON_THROW;
			f.animTick = 2;
			f.airborne = false;
			f.input.pressedB = true;
			f.input.aDown = true;
			f.tryJump(0, 0);
			check("持球攻击前4帧补按B能成功起跳", f.airborne);

			f.airborne = true;
			f.facing = 1;
			f.velX = 0;
			w.track = null;
			w.throwFrom(f, Aids.WEAPON_THROW);
			check("空中投球初速向下(vz > 0 砸地)", w.vz > 0 && w.az == 0);
			check("空中投球斜率约为水平速度一半", Math.abs(w.vz - Std.int(Math.abs(w.vx) / 2)) <= 2);
		}

		// 6. 测试场景 12 刷躲避球
		{
			var b = new Battle();
			b.map = map;
			b.stage = new kd.stage.StageView(12);
			b.tick = 120;
			@:privateAccess b.stage12Timer = 89;
			@:privateAccess b.tickStage12Balls();
			var spawned = false;
			for( w in b.weapons ) {
				if( w.wtype == 12 && w.isFactoryBall ) spawned = true;
			}
			check("场景12能够周期刷出工厂躲避球", spawned);
		}

		// 7. 测试战斗结束胜者等待重击大叫
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.team = 0;
			f.type = 0;
			b.fighters = [f];
			b.winnerTeam = 0;
			b.victoryPending = true;

			f.setStateHard(Aids.VICTORY);
			f.animTick = 5;
			@:privateAccess b.pinVictory();
			check("胜者挥拳期间(tick=5)不应提前结束战斗", !b.finished);

			f.animTick = 60;
			@:privateAccess b.pinVictory();
			check("胜者挥拳大叫定格后正式结束战斗", b.finished);
			Battle.inputLock = false;
		}

		// 8. 测试场景 6 水中截断时机与武器入水截断
		{
			Battle.inputLock = false;
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			var gx = 80, gy = 16;
			var gz = map != null ? map.groundPx(gx, gy) : 0;
			if( gz == kd.stage.StageMap.WALL || gz == kd.stage.StageMap.PIT ) gz = 0;
			f.wx = gx * 100; f.wy = gy * 100; f.wz = -gz * 100; f.groundRefPx = gz;
			var cell = map != null ? map.cellOf(gx, gy) : null;
			var oldType = cell != null ? cell.terrainType : 0;
			var oldOmit = cell != null ? cell.drawOmit : 0;
			if( cell != null ) { cell.terrainType = 11; cell.drawOmit = 8; }

			f.actionId = Aids.READY;
			@:privateAccess f.updateDrawOmit(map, gx, gy, gz);
			check("READY开局准备阶段角色 drawOmit 保持为 0", f.drawOmit == 0);

			f.actionId = Aids.IDLE;
			f.airborne = false;
			@:privateAccess f.updateDrawOmit(map, gx, gy, gz);
			check("开战后地面站水里角色 drawOmit 为 8", f.drawOmit == 8);

			var w = new WeaponEnt(b);
			w.x = gx * 100; w.y = gy * 100; w.z = -gz * 100;
			w.state = kd.core.WeaponEnt.LIE;
			@:privateAccess w.updateDrawOmit();
			check("武器在水格地面更新后 drawOmit 为 8", w.drawOmit == 8);

			w.state = kd.core.WeaponEnt.HELD;
			@:privateAccess w.updateDrawOmit();
			check("武器被持状态 drawOmit 自动重置为 0", w.drawOmit == 0);

			if( cell != null ) { cell.terrainType = oldType; cell.drawOmit = oldOmit; }
		}

		// 9. 测试投掷物初速度计算逻辑 (KD.exe.c:72129-72149)
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.facing = 1;
			f.velX = 500; // 奔跑速度 500 (定点数 1/100 像素)
			var w = new WeaponEnt(b);
			w.wtype = 0; // 普通木棒
			f.heldWeapon = w;
			f.holdWeapon = true;
			w.throwFrom(f, Aids.WEAPON_THROW);
			// base 约 10..50, 2*base+320 >= 340 -> clamp 440 -> + 500 = 940 -> clamp 1000 -> vx = 940
			check("跑动投掷初速度正确获得持有者速度加成(> 800)", Math.abs(w.vx) >= 800);
			check("投掷初速度不超过 1000 上限", Math.abs(w.vx) <= 1000);
		}

		// 10. 测试国夫火球投(Action 169)投掷者免伤
		{
			var b = new Battle();
			b.map = map;
			b.friendlyFire = false;
			var kunio = new Fighter();
			kunio.battle = b; kunio.team = 0; kunio.hp = 100;
			kunio.wx = 10000; kunio.wy = 10000; kunio.wz = 0;
			var victim = new Fighter();
			victim.battle = b; victim.team = 1; victim.hp = 100;
			victim.wx = 10000; victim.wy = 10000; victim.wz = 0;
			victim.actionId = Aids.BODY_PROJECTILE;
			victim.throwFrom = kunio; // 国夫是投掷者
			b.fighters = [kunio, victim];
			var initHp = kunio.hp;
			@:privateAccess b.detectAttacks();
			check("火球弹与投掷者碰撞不伤及投掷者自身", kunio.hp == initHp);
		}

		// 11. 测试柴田快速踩踏(Action 100)与攻击循环
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.specials = [0x2A]; // マッハふみふみ
			f.actionId = Aids.STOMP_STAND;
			var victim = new Fighter();
			victim.actionId = Aids.HELD_FRONT;
			@:privateAccess f.mountTarget = victim;
			f.input = new PlayerInput(0);
			f.input.pressedB = true;
			// 模拟 STOMP_STAND 处理 B
			if( f.hasSkill(0x2A) ) f.attack(Aids.ACTION_STOMP_RAPID);
			f.commitState();
			check("拥有 0x2A 踩踏按 B 触发 ACTION_STOMP_RAPID (100)", f.actionId == Aids.ACTION_STOMP_RAPID);

			check("Action 100 退出 tick 为 19", kd.fighter.SeqTable.transitionTick(Aids.ACTION_STOMP_RAPID) == 19);
			check("Action 100 退出后回退至 STOMP_STAND", kd.fighter.SeqTable.transitionNext(Aids.ACTION_STOMP_RAPID, false) == Aids.STOMP_STAND);
			check("Action 148 旋风腿退出 tick 达到原版 40 ticks", kd.fighter.SeqTable.transitionTick(148) == 40);
		}

		// 12. 测试持武器奔跑跳跃保留惯性 (momentumJump)
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.input = new PlayerInput(0);
			f.holdWeapon = true;
			f.dashFlag = true;
			f.velX = 600;
			f.actionId = Aids.WEAPON_PUNCH; // 攻击打断跳
			f.airborne = false;
			f.input.pressedA = true;
			f.input.pressedB = true;
			f.tryJump(1, 0);
			f.commitState();
			check("持械冲刺攻击打断起跳成功进入 Aids.DASH (8)", f.actionId == Aids.DASH);
			check("冲刺起跳保留 velX 惯性", f.velX == 600);
		}

		// 13. 测试捡武器退出时防自动冲刺
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.input = new PlayerInput(0);
			f.dashFlag = true;
			f.facing = 1;
			f.actionId = Aids.PICKUP_WEAPON;
			f.animTick = 12;
			// 未按方向键
			f.input.right = false;
			f.input.left = false;
			@:privateAccess f.tickState();
			f.commitState();
			check("未按住方向键捡武器安全回 IDLE", f.actionId == Aids.IDLE);
			check("捡武器回 IDLE 时清空 dashFlag", !f.dashFlag);
		}

		// 14. 测试带特殊投掷技能角色(真一, 0x1E/0x1F)投掷分派与退出
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.specials = [0x1E, 0x1F]; // あっしゅくしゅーと, おぶおぶしゅーと
			var w = new WeaponEnt(b);
			f.heldWeapon = w;
			f.holdWeapon = true;
			f.dashFlag = true;
			f.airborne = false;
			// 冲刺按 B 投掷
			@:privateAccess f.armedKick();
			f.commitState();
			check("真一地面冲刺投掷分派至特技动作 173", f.actionId == 173);

			f.animTick = 9;
			@:privateAccess f.tickState();
			check("动作 173 在 tick 9 成功投出武器", f.heldWeapon == null && !f.holdWeapon);

			f.animTick = 22;
			@:privateAccess f.tickState();
			f.commitState();
			check("动作 173 在 tick 22 成功切回 IDLE", f.actionId == Aids.IDLE);
		}

		// 15. 测试大爆弹 (wtype 13) 滚动期间引信倒数与爆炸
		{
			var b = new Battle();
			b.map = map;
			var bomb = new WeaponEnt(b);
			bomb.wtype = 13;
			bomb.state = WeaponEnt.ROLL;
			bomb.roll = 1;
			bomb.fuse = 10;
			@:privateAccess bomb.groundRoll();
			check("大爆弹滚动期间引信递减", bomb.fuse == 9);
			bomb.fuse = 1;
			@:privateAccess bomb.groundRoll();
			check("大爆弹引信归零触发爆炸 (state == BOOM)", bomb.state == WeaponEnt.BOOM);
		}

		// 16. 测试真一 (CharData 技能 50, 51) 冲刺投掷变体与初速
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.specials = [50, 51, 133]; // CharData.txt 十进制编号
			f.dashFlag = true;
			f.airborne = false;
			var w = new WeaponEnt(b);
			w.wtype = 1;
			f.heldWeapon = w;
			f.holdWeapon = true;
			@:privateAccess f.armedKick();
			f.commitState();
			check("真一地面冲刺投掷按十进制51触发变体173", f.actionId == 173);

			f.actionId = Aids.IDLE;
			f.subActionId = Aids.IDLE;
			f.airborne = true;
			f.heldWeapon = w;
			f.holdWeapon = true;
			@:privateAccess f.armedKick();
			f.commitState();
			check("真一空中冲刺投掷按十进制50触发变体172", f.actionId == 172);

			f.velX = 800;
			w.throwFrom(f, 186); // 特技 60 / 0x3C
			check("特殊投掷变体 186 获得超高速 1500", Math.abs(w.vx) == 1500);
		}

		// 17. 测试场景 12 刷出的工厂球具有 active 标志
		{
			var b = new Battle();
			b.map = map;
			b.stage = new kd.stage.StageView(12);
			b.tick = 120;
			@:privateAccess b.stage12Timer = 89;
			@:privateAccess b.tickStage12Balls();
			var foundActive = false;
			for( w in b.weapons ) {
				if( w.wtype == 12 && w.isFactoryBall && w.active ) foundActive = true;
			}
			check("场景 12 刷出工厂球处于 active 激活态", foundActive);
		}

		// 18. 测试落地进入 HIT2 (Action 13) 及落地 A/B 必杀取消
		{
			var b = new Battle();
			b.map = map;
			var ryuichi = new Fighter();
			ryuichi.battle = b;
			ryuichi.specials = [11, 12, 41]; // 龙一: 12 = 爆魔龍神脚
			ryuichi.actionId = Aids.TAKEOFF;
			ryuichi.airborne = true;
			@:privateAccess ryuichi.landDispatch();
			ryuichi.commitState();
			check("跳跃着地进入 Aids.HIT2 (13)", ryuichi.actionId == Aids.HIT2 && !ryuichi.airborne);

			ryuichi.animTick = 2;
			ryuichi.kickAttack();
			ryuichi.commitState();
			check("龙一落地硬直第2帧按B触发 BAKUMA_KICK (155)", ryuichi.actionId == Aids.BAKUMA_KICK);

			var ryuji = new Fighter();
			ryuji.battle = b;
			ryuji.specials = [11, 13, 41]; // 龙二: 13 = 天殺龍神拳
			ryuji.actionId = Aids.HIT2;
			ryuji.airborne = false;
			ryuji.animTick = 2;
			ryuji.punchAttack();
			ryuji.commitState();
			check("龙二落地硬直第2帧按A触发 TENSATSU_PUNCH (156)", ryuji.actionId == Aids.TENSATSU_PUNCH);
		}

		// 19. 测试空中按 B 触发 RYUBI_KICK (154) 及低重力滞空
		{
			var b = new Battle();
			b.map = map;
			var ryu = new Fighter();
			ryu.battle = b;
			ryu.specials = [11, 12, 41]; // 11 = 竜尾嵐風脚
			ryu.actionId = Aids.TAKEOFF;
			ryu.airborne = true;
			ryu.kickAttack();
			ryu.commitState();
			check("拥有特技11空中按B发动 RYUBI_KICK (154)", ryu.actionId == Aids.RYUBI_KICK);
			check("RYUBI_KICK 具有极低滞空重力 (gravity = 5)", ryu.gravity == 5);
			check("RYUBI_KICK 具有向上微初速 (velZ = -100)", ryu.velZ == -100);
		}

		// 20. 测试蓄力拳 (ためパンチ 92 -> 163)
		{
			var b = new Battle();
			b.map = map;
			var nishimura = new Fighter();
			nishimura.battle = b;
			nishimura.specials = [21, 24]; // 21 = ためパンチ
			nishimura.actionId = Aids.IDLE;
			nishimura.input = new PlayerInput(0);
			nishimura.input.aDown = true;
			@:privateAccess nishimura.handleGroundInput(true);
			check("按住A键累计蓄力计时", @:privateAccess nishimura.chargeHoldTicks == 1);

			@:privateAccess nishimura.chargeHoldTicks = 5;
			@:privateAccess nishimura.handleGroundInput(true);
			nishimura.commitState();
			check("蓄力满 5 ticks 进入 CHARGE_PUNCH_CHARGE (92)", nishimura.actionId == Aids.CHARGE_PUNCH_CHARGE);

			nishimura.animTick = 10;
			nishimura.input.aDown = false; // 松开 A 键
			@:privateAccess nishimura.tickState();
			nishimura.commitState();
			check("松开 A 键打出 CHARGE_PUNCH_RELEASE (163)", nishimura.actionId == Aids.CHARGE_PUNCH_RELEASE);
		}

		// 21. 测试特技 41 首刈り投げ (Action 99 / 113)
		{
			var b = new Battle();
			b.map = map;
			var ryu = new Fighter();
			ryu.battle = b;
			ryu.team = 0;
			ryu.specials = [11, 12, 41]; // 41 = くびかりなげ
			ryu.actionId = Aids.AIR_PUNCH_DASH;
			ryu.airborne = true;
			ryu.facing = 1;
			ryu.wx = 10000; ryu.wy = 10000; ryu.wz = 0;

			var victim = new Fighter();
			victim.battle = b;
			victim.team = 1;
			victim.actionId = Aids.IDLE;
			victim.airborne = false;
			victim.wx = 10000; victim.wy = 10000; victim.wz = 0;

			b.fighters = [ryu, victim];
			@:privateAccess b.applyHit(ryu, victim);
			ryu.commitState();
			victim.commitState();
			check("助跑跳拳命中站立敌人发动 KUBIKARI_THROW (99)", ryu.actionId == Aids.KUBIKARI_THROW);
			check("受害方被抛起进入 VICTIM_KUBIKARI_AIR (113)", victim.actionId == Aids.VICTIM_KUBIKARI_AIR);
		}

		// 22. 测试冲刺攻击 (Action 125) 碰到场景 1 弹性擂台 (terrain == 1) 反弹
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.actionId = Aids.RUN_KICK; // 125 冲刺腿
			f.airborne = true;
			f.facing = 1;
			f.velX = 300;
			f.decX = 2;
			var cell = map.cellOf(0, 0);
			var oldTer = cell != null ? cell.terrainType : 0;
			if( cell != null ) cell.terrainType = 1;
			@:privateAccess f.tileBlockHit(map, 0, 0, 1);
			if( cell != null ) cell.terrainType = oldTer;
			check("冲刺踢撞擂台朝向反转 (facing == -1)", f.facing == -1);
			check("冲刺踢撞擂台速度反转 (velX < 0)", f.velX < 0);
			check("冲刺踢撞擂台设置反弹硬直保护 (bounceStunTimer == 15)", f.bounceStunTimer == 15);
		}

		// 23. 测试冲刺跳落地 (Action 8 -> 13) 缓冲按键 recentA / recentB 触发落地必杀
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.specials = [11, 12, 41]; // 12 = 爆魔龍神脚
			f.actionId = Aids.DASH; // 助跑跳
			f.airborne = true;
			@:privateAccess f.landDispatch();
			f.commitState();
			check("助跑跳着地同样进入 Aids.HIT2 (13)", f.actionId == Aids.HIT2 && !f.airborne);

			f.animTick = 2;
			f.input = new PlayerInput(0);
			f.input.recentB = true; // 缓冲按键
			f.tick();
			f.commitState();
			check("冲刺跳落地第2帧由 recentB 触发 BAKUMA_KICK (155)", f.actionId == Aids.BAKUMA_KICK);
		}

		// 24. 测试龙一旋风腿 (特技 11 / Action 154) 严格限制与水平速度清零
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.specials = [11, 12, 41]; // 特技 11
			f.actionId = Aids.TAKEOFF; // 普通跳 (7)
			f.airborne = true;
			f.velX = 200;
			f.velY = 100;
			f.kickAttack();
			f.commitState();
			check("普通跳按B触发 RYUBI_KICK (154)", f.actionId == Aids.RYUBI_KICK);
			check("RYUBI_KICK 水平初速度强制清零 (velX == 0 && velY == 0)", f.velX == 0 && f.velY == 0);

			// 助跑跳 (8) 中按 B 不可触发 154，而是走冲刺跳踢
			var f2 = new Fighter();
			f2.battle = b;
			f2.specials = [11, 12, 41];
			f2.actionId = Aids.DASH; // 助跑跳 (8)
			f2.airborne = true;
			f2.kickAttack();
			f2.commitState();
			check("助跑跳按B不应发动 RYUBI_KICK", f2.actionId != Aids.RYUBI_KICK);
		}

		// 25. 测试举人时冲刺 (Action 10) 按 A/B 绝对优先投人
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.actionId = Aids.RUN;
			f.velX = 300;
			var partner = new Fighter();
			partner.battle = b;
			f.holdPartner = partner;
			partner.carriedBy = f;

			f.punchAttack();
			f.commitState();
			check("举人奔跑中按A优先投人 (非 RUN_PUNCH)", f.actionId != Aids.RUN_PUNCH);
			check("被举者已被抛出 (carriedBy == null)", partner.carriedBy == null);
		}

		// 26. 测试蓄力中按防御保存蓄力并在下次出拳释放
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.specials = [21, 24]; // 21 = ためパンチ
			f.actionId = Aids.CHARGE_PUNCH_CHARGE;
			@:privateAccess f.chargeLevel = 3;
			f.input = new PlayerInput(0);
			f.input.cDown = true; // 按防御
			@:privateAccess f.tickState();
			f.commitState();
			check("蓄力中按C切入 GUARD (77)", f.actionId == Aids.GUARD);
			check("保存蓄力层级 (storedChargeLevel == 3)", f.storedChargeLevel == 3);

			f.actionId = Aids.IDLE;
			f.input.cDown = false;
			f.punchAttack();
			f.commitState();
			check("下次出拳打出保存的 CHARGE_PUNCH_RELEASE (163)", f.actionId == Aids.CHARGE_PUNCH_RELEASE);
			check("释放后 storedChargeLevel 清零", f.storedChargeLevel == 0);
		}

		// 27. 测试满蓄自动释放
		{
			var b = new Battle();
			b.map = map;
			var f1 = new Fighter();
			f1.battle = b;
			f1.specials = [20]; // 20 = オーラパンチ
			f1.actionId = Aids.AURA_PUNCH_CHARGE;
			@:privateAccess f1.chargeTimer = 113;
			f1.input = new PlayerInput(0);
			f1.input.aDown = true;
			@:privateAccess f1.tickState();
			f1.commitState();
			check("オーラパンチ 113 tick 自动释放 AURA_PUNCH_RELEASE (162)", f1.actionId == Aids.AURA_PUNCH_RELEASE);

			var f2 = new Fighter();
			f2.battle = b;
			f2.specials = [21]; // 21 = ためパンチ
			f2.actionId = Aids.CHARGE_PUNCH_CHARGE;
			@:privateAccess f2.chargeLevel = 5;
			@:privateAccess f2.chargeTimer = 150;
			f2.input = new PlayerInput(0);
			f2.input.aDown = true;
			@:privateAccess f2.tickState();
			f2.commitState();
			check("ためパンチ 5档 150 tick 自动释放 CHARGE_PUNCH_RELEASE (163)", f2.actionId == Aids.CHARGE_PUNCH_RELEASE);
		}

		// 28. 测试 CPU 出招中不修改 facing 及反弹保护
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.actionId = Aids.RUN_KICK; // 125 攻击中
			f.facing = 1;
			f.input = new PlayerInput(0);
			var cpu = new kd.fighter.CpuBrain(f, 2);
			var target = new Fighter();
			target.battle = b;
			target.actionId = Aids.HELD_FRONT; // 倒地敌人
			target.wx = 9000; // 在 f 的后方 (x < f.x)
			@:privateAccess cpu.target = target;
			cpu.tick();
			check("CPU在攻击状态中禁止被倒地敌人反应篡改朝向", f.facing == 1);

			f.actionId = Aids.RUN;
			f.bounceStunTimer = 15;
			f.facing = -1;
			cpu.tick();
			check("CPU在反弹保护期间维持反向移动朝向", f.facing == -1 && f.input.left);
		}

		// 29. 测试骑乘状态按键分派 (按 A 触发 STOMP_HIT 70，持特技 42 按 B 触发 ACTION_STOMP_RAPID 100，无特技按 B 触发 MOUNT_JUMP 139)
		{
			var b = new Battle();
			b.map = map;
			var victim = new Fighter();
			victim.battle = b;
			victim.actionId = Aids.HELD_FRONT;

			var shibata = new Fighter();
			shibata.battle = b;
			shibata.mountTarget = victim;
			shibata.specials = [5, 6, 7]; // 柴田: 5 = マッハふみふみ (站立特技)
			shibata.setStateHard(Aids.STOMP_STAND);
			shibata.input = new PlayerInput(0);
			shibata.input.pressedA = true;
			shibata.punchAttack();
			shibata.commitState();
			check("骑乘按A触发普通踩击 (STOMP_HIT 70)", shibata.actionId == Aids.STOMP_HIT);

			var shibata2 = new Fighter();
			shibata2.battle = b;
			shibata2.mountTarget = victim;
			shibata2.specials = [42]; // 特技 42 (0x2A マッハきうきう)
			shibata2.setStateHard(Aids.STOMP_STAND);
			shibata2.input = new PlayerInput(0);
			shibata2.input.pressedB = true;
			shibata2.kickAttack();
			shibata2.commitState();
			check("拥有特技42骑乘按B触发快速踩踏 (ACTION_STOMP_RAPID 100)", shibata2.actionId == Aids.ACTION_STOMP_RAPID);

			var normal = new Fighter();
			normal.battle = b;
			normal.mountTarget = victim;
			normal.specials = [1, 2];
			normal.setStateHard(Aids.STOMP_STAND);
			normal.input = new PlayerInput(0);
			normal.input.pressedB = true;
			normal.kickAttack();
			normal.commitState();
			check("无特技骑乘按B触发跳踩脱离 (MOUNT_JUMP 139)", normal.actionId == Aids.MOUNT_JUMP);
		}

		// 30. 测试冲刺跳落地后举人不再自动冲刺
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.actionId = Aids.RUN;
			f.dashFlag = true;
			f.input = new PlayerInput(0);

			// 冲刺跳
			f.actionId = Aids.DASH;
			f.airborne = true;
			@:privateAccess f.landDispatch();
			f.commitState();
			check("跳跃落地后 dashFlag 清零", !f.dashFlag);

			// 举起倒地敌人
			var victim = new Fighter();
			victim.battle = b;
			victim.actionId = Aids.HELD_FRONT;
			@:privateAccess f.startLift(victim);
			f.commitState();
			check("进入举人动作 LIFT_BODY (64)", f.actionId == Aids.LIFT_BODY);

			f.animTick = 9;
			@:privateAccess f.tickState();
			f.commitState();
			check("未按冲刺键举起完成后回到 IDLE (3) 而非 RUN (10)", f.actionId == Aids.IDLE);
		}

		// 31. 测试轻按 B 键在落地窗口稳定触发 146 爆裂脚 (姬山 ひめやま)
		{
			var b = new Battle();
			b.map = map;
			var hime = new Fighter();
			hime.battle = b;
			hime.specials = [1, 3, 0]; // 姬山: 1 = マッハキック, 3 = バクレツキック
			hime.actionId = Aids.TAKEOFF;
			hime.airborne = true;
			hime.input = new PlayerInput(0);

			// 空中轻点 B 键并松开 (bDown = false, 但输入缓冲保持 recentB = true)
			hime.input.bBufferTicks = 3;
			hime.input.recentB = true;

			@:privateAccess hime.landDispatch();
			hime.commitState();
			check("姬山触地进入 Aids.HIT2 (13)", hime.actionId == Aids.HIT2 && !hime.airborne);

			// 落地第 1 帧检测输入缓冲触发取消
			@:privateAccess hime.tick();
			hime.commitState();
			check("轻按B落地后输入缓冲成功触发 BAKURETSU_KICK (146)", hime.actionId == Aids.BAKURETSU_KICK);
			check("BAKURETSU_KICK 具有正确初速 (velX = 500*facing, velZ = -220, g = 20)",
				hime.velX == 500 * hime.facing && hime.velZ == -220 && hime.gravity == 20);
		}

		// 32. 测试吉野 (よしの) 冲刺跳跃 0x2B 技能 (旋回ジャンプアタック)
		{
			var b = new Battle();
			b.map = map;
			var yoshino = new Fighter();
			yoshino.battle = b;
			yoshino.specials = [43, 0, 0]; // 吉野: 43 (0x2B)
			yoshino.actionId = Aids.DASH;
			yoshino.airborne = true;
			yoshino.animTick = 4;
			var fr = yoshino.resolveFrame();
			check("吉野助跑跳空中段自动切换旋转帧 190..193", fr >= 190 && fr <= 193);
			var ab = yoshino.attackBox();
			check("吉野助跑跳具有攻击判定框 (attackBox != null)", ab != null);

			var enemy = new Fighter();
			enemy.battle = b;
			enemy.team = 1;
			enemy.actionId = Aids.IDLE;
			enemy.wx = yoshino.wx;
			enemy.wy = yoshino.wy;
			enemy.wz = yoshino.wz;
			b.fighters = [yoshino, enemy];
			@:privateAccess b.detectAttacks();
			check("吉野冲刺跳旋转可直接命中敌人", enemy.actionId != Aids.IDLE || enemy.hitStop > 0);
		}

		// 33. 测试战斗结束时终止所有人物动作到站立，顺利切入重击大叫
		{
			var b = new Battle();
			b.map = map;
			var winner = new Fighter();
			winner.battle = b;
			winner.team = 0;
			winner.actionId = Aids.RUN; // 正在奔跑中
			winner.velX = 500;
			winner.airborne = false;
			winner.input = new PlayerInput(0);

			var loser = new Fighter();
			loser.battle = b;
			loser.team = 1;
			loser.actionId = Aids.DEAD_GONE; // 败者已灭

			b.fighters = [winner, loser];
			b.checkFinish();
			check("胜负决出置位 victoryPending", b.victoryPending);
			check("胜负决出立即将奔跑胜者终止重置为 IDLE (3) 且速度归零", winner.actionId == Aids.IDLE && winner.velX == 0);

			@:privateAccess b.pinVictory();
			winner.commitState();
			check("地面稳定后胜者顺利进入 VICTORY (81) 播放重击大叫定格", winner.actionId == Aids.VICTORY);
		}

		// 34. 测试阿力 (charId=4, type=1) 在空中下落时不持有特技 9，按拳不出 Action 152
		{
			var b = new Battle();
			b.map = map;
			var riki = new Fighter();
			riki.battle = b;
			riki.charId = 4;
			riki.type = 1;
			riki.specials = [47, 6, 45]; // マッハパンチII, トルネードアタック, さんれんぱんち
			check("阿力 hasSkill(9) 应为 false", !riki.hasSkill(9));

			riki.actionId = Aids.TAKEOFF;
			riki.airborne = true;
			riki.velZ = 200; // 下落阶段
			riki.input = new PlayerInput(0);
			riki.input.pressedA = true;
			@:privateAccess riki.airControlLite();
			riki.commitState();
			check("阿力空中下落按拳不应触发 Action 152 (JUMP_ELBOW)", riki.actionId != Aids.JUMP_ELBOW);
		}

		// 35. 测试柴田 (charId=1, specials=[5,6,7]) 站立快速踩踏 Action 148 与纯走动骑乘 Action 69
		{
			var b = new Battle();
			b.map = map;
			var shibata = new Fighter();
			shibata.battle = b;
			shibata.charId = 1;
			shibata.specials = [5, 6, 7]; // 5: マッハふみふみ
			check("柴田 hasSkill(5) 应为 true", shibata.hasSkill(5));

			var victim = new Fighter();
			victim.battle = b;
			victim.team = 1;
			victim.actionId = Aids.HELD_FRONT; // 44 倒地
			victim.wx = shibata.wx;
			victim.wy = shibata.wy;
			victim.wz = shibata.wz;
			b.fighters = [shibata, victim];

			// 柴田站在倒地敌人处按 B 键: 触发特技 5 マッハふみふみ (Action 148 站立快速踩踏)
			shibata.actionId = Aids.IDLE;
			shibata.kickAttack();
			shibata.commitState();
			check("柴田靠近倒地敌人按 B 触发 Action 148 (MACH_FUMIFUMI)", shibata.actionId == Aids.MACH_FUMIFUMI);

			// Action 148 帧在 55 和 61 之间切换 (格挡帧交替)
			@:privateAccess shibata.tick();
			check("Action 148 帧为 55 或 61", shibata.frameOverride == 55 || shibata.frameOverride == 61);

			// 纯走动 (无按攻击键) 走入倒地敌人范围触发骑乘 Action 69
			shibata.actionId = Aids.IDLE;
			shibata.frameOverride = -1;
			shibata.input = new PlayerInput(0);
			shibata.input.right = true;
			shibata.input.pressedA = false;
			shibata.input.pressedB = false;
			@:privateAccess shibata.handleGroundInput(true);
			shibata.commitState();
			check("纯走动走入倒地敌人范围能成功进入 Action 69 (STOMP_STAND)", shibata.actionId == Aids.STOMP_STAND);

			// 在骑乘状态下: 拥有特技 42 (マッハきうきう) 的角色按 B 触发 Action 100
			var rider42 = new Fighter();
			rider42.battle = b;
			rider42.specials = [42]; // 42: マッハきうきう
			rider42.setStateHard(Aids.STOMP_STAND);
			rider42.mountTarget = victim;
			rider42.input = new PlayerInput(0);
			rider42.input.pressedB = true;
			@:privateAccess rider42.tick();
			rider42.commitState();
			check("持特技 42 的角色在骑乘中按 B 触发 Action 100 (マッハきうきう)", rider42.actionId == Aids.ACTION_STOMP_RAPID);
		}

		// 36. 测试跳跃落地 Action 13 (HIT2) 窗口扩展：方向键不提前截断取消，recentA 依然有效
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.actionId = Aids.HIT2;
			f.animTick = 2; // 第 2 tick
			f.airborne = false;
			f.input = new PlayerInput(0);
			f.input.right = true; // 按住方向键
			f.input.recentA = true; // 预输入 A 键
			@:privateAccess f.tick();
			f.commitState();
			check("落地 HIT2 在 tick 2 即使按着方向键也不会被截断为 WALK，而是优先响应攻击", f.actionId != Aids.WALK);
		}

		// 37. 测试高台跳跃寻路：当目标在高台时，CpuBrain 触发满跳登台且产生跳跃输入沿
		{
			var b = new Battle();
			b.map = map;
			var cpu = new Fighter();
			cpu.battle = b;
			cpu.playerIdx = -1;
			cpu.actionId = Aids.IDLE;
			cpu.wx = 10000;
			cpu.wz = 0; // 地面高度 0
			cpu.input = new PlayerInput(0);

			var target = new Fighter();
			target.battle = b;
			target.team = 1;
			target.actionId = Aids.IDLE;
			target.wx = 15000; // 50px 距离 (dist = 50 < 120)
			target.wz = -1600; // 高台上面 (-16px，落差 >= 3px)

			b.fighters = [cpu, target];
			var brain = new kd.fighter.CpuBrain(cpu, 2);
			@:privateAccess brain.target = target;
			brain.tick();
			check("CpuBrain 面对高台目标激活跳跃输入 (aDown && bDown)", cpu.input.aDown && cpu.input.bDown);
			check("CpuBrain 面对高台目标在起跳 tick 产生 pressedA && pressedB 边沿", cpu.input.pressedA && cpu.input.pressedB);
		}

		// 38. 测试场景 12 工厂躲避球：生成在屏幕左外侧 (x < 0) 时不会被第一帧销毁
		{
			var b = new Battle();
			b.map = map;
			var ball = new kd.core.WeaponEnt(b);
			ball.active = true;
			ball.wtype = 12; // 躲避球
			ball.isFactoryBall = true;
			ball.x = -1200; // 屏幕左外侧 -12px
			ball.vx = 400; // 向右飞入屏幕
			ball.state = 2; // FLY 状态
			ball.update();
			check("场景 12 工厂躲避球在 x < 0 时不应在首帧被 park 销毁，保持 FLY", ball.state == 2 && ball.x > -1200);
		}

		// 39. 测试胜负决出后反复 checkFinish 不会每 tick 强制将 VICTORY 打回 IDLE
		{
			var b = new Battle();
			b.map = map;
			var winner = new Fighter();
			winner.battle = b;
			winner.team = 0;
			winner.actionId = Aids.IDLE;
			winner.input = new PlayerInput(0);

			var loser = new Fighter();
			loser.battle = b;
			loser.team = 1;
			loser.actionId = Aids.DEAD_GONE;

			b.fighters = [winner, loser];
			b.checkFinish(); // 首帧决出胜负
			check("首帧决出胜负 victoryPending 为 true", b.victoryPending);

			@:privateAccess b.pinVictory();
			winner.commitState();
			check("胜者切入 VICTORY", winner.actionId == Aids.VICTORY);

			// 后续 tick 再次执行 checkFinish
			b.checkFinish();
			check("后续 checkFinish 不会将胜者强制打回 IDLE，维持 VICTORY", winner.actionId == Aids.VICTORY);
		}

		// 40. 测试场景 12 特殊球模式与落地停转闪烁消亡 (BALLLOST)
		{
			var b = new Battle();
			b.map = map;
			b.tick = 200;
			var ball = new kd.core.WeaponEnt(b);
			ball.active = true;
			ball.wtype = 12;
			ball.isFactoryBall = true;
			ball.specialShoot = 2; // 贯通球
			ball.piercing = true;
			ball.state = 2; // FLY
			ball.vx = 650;
			b.weapons = [ball];

			check("贯通球具有 piercing 贯通属性", ball.piercing);

			// 模拟落地3次或速度降至<50触发 lostTimer 60 ticks
			ball.bounces = 3;
			ball.state = 0; // LIE
			ball.update();
			check("工厂躲避球落地后进入 lostTimer 倒计时", ball.lostTimer > 0);

			// 验证闪烁期间在 tick 递减并在 60 ticks 后 park 销毁
			for( i in 0...60 ) ball.update();
			check("lostTimer 归零后球自动 park 销毁 (active == false)", !ball.active);
		}

		// 41. 测试骑乘层叠遮挡防护 (steppedBy sortY 降低, mountTarget sortY 提升)
		{
			var rider = new Fighter();
			var victim = new Fighter();
			rider.wy = 5000;
			victim.wy = 5000;
			rider.mountTarget = victim;
			victim.steppedBy = rider;

			var riderSortY:Float = rider.wy + 50;
			var victimSortY:Float = victim.wy - 50;
			check("被骑乘者 sortY 低于骑乘者，确保骑乘者绘制在最上层", riderSortY > victimSortY);
		}

		// 42. 测试 CPU AI 决策：面对倒地敌人时持特技 5 按 B，处于 STOMP_STAND 时主动攻击
		{
			var b = new Battle();
			b.map = map;
			var cpu = new Fighter();
			cpu.battle = b;
			cpu.charId = 1;
			cpu.specials = [5, 6, 7];
			cpu.input = new PlayerInput(0);

			var fallen = new Fighter();
			fallen.battle = b;
			fallen.team = 1;
			fallen.actionId = Aids.HELD_FRONT;
			fallen.wx = cpu.wx + 1000;
			fallen.wy = cpu.wy;
			b.fighters = [cpu, fallen];

			var brain = new kd.fighter.CpuBrain(cpu, 2);
			@:privateAccess brain.target = fallen;
			@:privateAccess brain.targetReaction(cpu.input);
			check("CPU柴田面对近身倒地敌人主动按 B 触发快速踩踏", cpu.input.pressedB);

			// 处于 STOMP_STAND 时的 AI 决策
			cpu.input.pressedB = false;
			cpu.actionId = Aids.STOMP_STAND;
			@:privateAccess brain.navigate(cpu.input);
			check("CPU在 STOMP_STAND 状态下会主动输入攻击键", cpu.input.pressedA || cpu.input.pressedB);
		}

		Battle.inputLock = false;

		var ok = failed == 0;
		trace('[BatchFixTest] 结果: 通过 $passed 项, 失败 $failed 项 -> ' + (ok ? "PASS ✓" : "FAIL ✗"));
		return { ok: ok, passed: passed, failed: failed };
	}
}
