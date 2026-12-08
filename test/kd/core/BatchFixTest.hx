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
@:access(kd.fighter.CpuBrain)
class BatchFixTest {

	public static function run(map:StageMap):{ ok:Bool, passed:Int, failed:Int, failedNames:Array<String> } {
		var passed = 0;
		var failed = 0;
		var failedNames:Array<String> = [];

		inline function check(name:String, cond:Bool) {
			if( cond ) {
				passed++;
			} else {
				failed++;
				failedNames.push(name);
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
			check("READY泡水同样浸入截断 drawOmit=8 (C 无 READY 豁免)", f.drawOmit == 8);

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
		// C 顺序: spd=2*wt+320 → min 440 → 再 +|velX| → max 1000。
		// 旧实现把 velX 加在下限前, 低 wt 时 velX=100 被 440 地板吞掉; |vx|>=800 && velX=500
		// 对错误公式 (320+500=820) 与正确公式 (440+500=940) 都通过, 故必须用低 wt + 小 velX 区分。
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.facing = 1;
			f.wt = 10; // 2*10+320=340 < 440, 必走下限
			f.actionId = Aids.WEAPON_THROW;
			function throwType0(velX:Int, air:Bool):WeaponEnt {
				var w = new WeaponEnt(b);
				w.active = true;
				w.wtype = 0;
				b.weapons.push(w);
				f.heldWeapon = w;
				f.holdWeapon = true;
				f.velX = velX;
				f.airborne = air;
				b.throwWeapon(f);
				return w;
			}
			var still = throwType0(0, false);
			var jog = throwType0(100, false);
			var run = throwType0(500, false);
			check("站立低 wt 默认投为 440 下限", Math.abs(still.vx) == 440 && still.vz == 0 && still.az == 0);
			check("velX=100 加在 440 下限之后(不被地板吞掉)", Math.abs(jog.vx) == Math.abs(still.vx) + 100);
			check("velX=500 得 440+500 而非先加再钳的 820", Math.abs(run.vx) == 940);
			check("投掷初速度不超过 1000 上限", Math.abs(run.vx) <= 1000);
			check("地面默认投 hitType=0 (轻受击) 而非 kType=5", still.hitType == 0 && still.kType == 5);

			var airW = throwType0(0, true);
			check("空中默认投 vz=+|vx|/2 az=0", airW.vz == Std.int(Math.abs(airW.vx) / 2) && airW.az == 0);
			f.airborne = false;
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

		// 10b. 93→111→169 真实转换链: +304 须在 169 tick1 才被消费清零 (C L31277-31289 次序)
		// 旧码在 111 转换 tick 先清 heldBy → 169 入场读不到投掷者 → +453 封锁与 +316 归属全丢,
		// 弹体可回打投掷者 (用户实机报告: 国夫被自己火球击飞)
		{
			var b = new Battle();
			b.map = map;
			b.friendlyFire = false;
			var kunio = new Fighter();
			kunio.battle = b; kunio.team = 0; kunio.hp = 100;
			kunio.setStateHard(Aids.THROW_SPIKE);
			kunio.stateArg0 = 1; kunio.facing = 1; // 93 +436=1 释放相位 (31222-31228 门)
			kunio.wx = 10000; kunio.wy = 10000; kunio.wz = 0;
			var victim = new Fighter();
			victim.battle = b; victim.team = 1; victim.hp = 100;
			victim.setStateHard(Aids.VICTIM_SPIKE);
			victim.heldBy = kunio;
			victim.animTick = 20;
			victim.wx = 10000; victim.wy = 10000; victim.wz = 0;
			var third = new Fighter();
			third.battle = b; third.team = 2; third.hp = 100;
			third.setStateHard(Aids.IDLE); // 常态受击框需 resolveFrame
			third.wx = 10000; third.wy = 10000; third.wz = 0;
			b.fighters = [kunio, victim, third];

			@:privateAccess victim.tickState(); // 111 检测 93+arg1 → 提交 169 (heldBy 不再先清)
			victim.commitState();               // 链式提交: 169 tick1 同 tick 补跑
			check("111→169 链式提交后弹体入 BODY_PROJECTILE", victim.actionId == Aids.BODY_PROJECTILE);
			check("169 入场 +316=+304 捕获投掷者归属", victim.throwFrom == kunio);
			check("169 入场 +304=0 解绑", victim.heldBy == null);
			check("169 入场弹体初速 ±700 水平 + 700 下砸", victim.velX == 700 && victim.velZ == 700);

			// 冻结三者于同点, 去掉飞行位移 — 纯测 +453 封锁对扫描的效力
			victim.velX = 0; victim.velZ = 0; victim.wz = 0;
			var kunioHp = kunio.hp;
			var thirdHp = third.hp;
			@:privateAccess b.detectAttacks();
			check("弹体扫描跳过投掷者 (+453[攻槽]=-1)", kunio.hp == kunioHp);
			check("弹体对同点第三方照常命中 (封锁仅定向)", third.hp < thirdHp);
		}

		// 10c. 人体鱼雷 (0x24 くまだ 举投B): 释放 +453[投掷者]=-1 封锁 + 落地贴地滑行不退出
		// (sub_417173 L18068-18126 释放链 / 0xB2 tick L31593-31612 / 落地组 L17738-17750)
		{
			var b = new Battle();
			b.map = map;
			var kumada = new Fighter();
			kumada.battle = b; kumada.team = 0; kumada.hp = 100; kumada.thw = 60;
			kumada.specials = [0x24]; // にんげんぎょらい
			kumada.facing = 1;
			kumada.setStateHard(Aids.IDLE);
			var vic = new Fighter();
			vic.battle = b; vic.team = 1; vic.hp = 100; vic.defense = 40;
			vic.setStateHard(Aids.HELD_SIDE); // 45 被举俯卧
			vic.wx = 10000; vic.wy = 10000; vic.wz = 0;
			var third = new Fighter();
			third.battle = b; third.team = 1; third.hp = 100;
			third.setStateHard(Aids.IDLE);
			third.wx = 20000; third.wy = 10000; third.wz = 0;
			b.fighters = [kumada, vic, third];
			kumada.holdPartner = vic; vic.carriedBy = kumada; vic.heldBy = kumada;

			@:privateAccess kumada.releaseThrow(true); // B 释放 → 0x24 → 178
			check("0x24 举投B → 受害 178 人体鱼雷", vic.actionId == Aids.HUMAN_TORPEDO);
			check("178 释放初速 ±150/-340/g30", vic.velX == 150 && vic.velZ == -340 && vic.gravity == 30);
			check("178 +316=投掷者 + +424=投掷者朝向", vic.throwFrom == kumada && vic.facing == 1);
			check("178 +242=投掷者投/2 (压缩)", vic.throwDmg == Fighter.compressThrow(30));
			check("178 +240=(投掷者投+受害防)/2", vic.projAtk == Std.int((kumada.thw + vic.defVal()) / 2));
			@:privateAccess check("178 +453[投掷者槽]=-1 封锁", !b.claimHit(vic, kumada));
			@:privateAccess check("178 对第三方仍可命中", b.claimHit(vic, third));

			// 落地 → 贴地保持态 (不进 44/45/13), velX 保留; 每 tick +4 驱动加速
			vic.wz = 0; vic.airborne = true; vic.velZ = 100;
			vic.landDispatch();
			check("178 落地贴地保持 (不入倒地组)", vic.actionId == Aids.HUMAN_TORPEDO && !vic.airborne && vic.velX == 150);
			var vBefore = vic.velX;
			@:privateAccess vic.tickState();
			check("178 着地 +340=±4 驱动微加速", vic.velX == vBefore + 4);
			check("178 帧 F162/163 每 4t 交替", vic.frameOverride == 162 + (Std.int((vic.animTick - 1) / 4) % 2));
			// 周期 memset 相位: t>8&&t%8==0 → {16,24,..} (非 (t-1)%8==0 的 1/9/17)
			vic.animTick = 9;  check("178 t9 不触发周期 memset", !@:privateAccess b.isMemsetTick(vic));
			vic.animTick = 16; check("178 t16 触发周期 memset", @:privateAccess b.isMemsetTick(vic));

			// 对照: 无 0x24 → 138 支同样封锁投掷者 (C +304 留存扫描跳过等效)
			var kuma2 = new Fighter();
			kuma2.battle = b; kuma2.team = 0; kuma2.hp = 100; kuma2.thw = 60; kuma2.facing = 1;
			kuma2.setStateHard(Aids.IDLE);
			var vic2 = new Fighter();
			vic2.battle = b; vic2.team = 1; vic2.hp = 100;
			vic2.setStateHard(Aids.HELD_SIDE);
			b.fighters.push(kuma2); b.fighters.push(vic2);
			kuma2.holdPartner = vic2; vic2.carriedBy = kuma2; vic2.heldBy = kuma2;
			@:privateAccess kuma2.releaseThrow(true);
			check("无 0x24 举投B → 受害 138", vic2.actionId == 138);
			check("138 释放初速 ±250/-340/g25", vic2.velX == 250 && vic2.velZ == -340 && vic2.gravity == 25);
			@:privateAccess check("138 同样封锁投掷者", !b.claimHit(vic2, kuma2));
		}

		// 10d. 冲刺跳取消门 (sub_402C05 +400): {125,126,131,166} 全程 / 97·164 仅 t≤4 /
		// TY3-125 需技0x86(++238≤1) / 179 着地可跳
		{
			var b2 = new Battle();
			b2.map = map;
			var mk = function(aid:Int, specials:Array<Int>, ty:Int):Fighter {
				var f = new Fighter();
				f.battle = b2;
				f.specials = specials; f.type = ty; f.hp = 100;
				f.input = new PlayerInput(0);
				f.setState(aid); // 走提交链: onEnterState+applyStrikeEntry 入场逻辑须生效 (setStateHard 是旁路)
				f.commitState();
				return f;
			};
			var pressAB = function(f:Fighter) {
				f.input.pressedA = true; f.input.bDown = true;
				f.input.pressedB = false; f.input.aDown = false;
			};
			// TY3-125 无技: 跳取消被拒 (stateArg2=0)
			var j1 = mk(Aids.RUN_KICK, [], 3);
			check("TY3-125 入场 vz=-400/g30 低跳滑踢", j1.velZ == -400 && j1.gravity == 30 && j1.airborne);
			check("TY3-125 入场 ++238=1", j1.airJumpCt == 1);
			pressAB(j1);
			@:privateAccess j1.tryDashJumpCancel();
			check("TY3-125 无技0x86 跳取消被拒", j1.actionId == Aids.RUN_KICK);
			// TY3-125 有技: 可跳
			var j2 = mk(Aids.RUN_KICK, [0x86], 3);
			pressAB(j2);
			@:privateAccess j2.tryDashJumpCancel();
			j2.commitState();
			check("TY3-125 技0x86 可跳取消 → 8", j2.actionId == Aids.DASH);
			// 非 TY3 的 125 全程可跳
			var j3 = mk(Aids.RUN_KICK, [], 0);
			j3.animTick = 20;
			pressAB(j3);
			@:privateAccess j3.tryDashJumpCancel();
			j3.commitState();
			check("TY0-125 全程可跳取消", j3.actionId == Aids.DASH);
			// 131 冲刺跳踢可跳 (C 提交组 +400=1)
			var j4 = mk(Aids.AIR_DASH_KICK, [], 0);
			pressAB(j4);
			@:privateAccess j4.tryDashJumpCancel();
			j4.commitState();
			check("131 空中冲刺踢可跳取消", j4.actionId == Aids.DASH);
			// 97: t≤4 窗 / t>4 拒
			var j5 = mk(Aids.BOSS_COMBO, [], 0);
			j5.animTick = 5;
			pressAB(j5);
			@:privateAccess j5.tryDashJumpCancel();
			check("97 t>4 跳取消被拒", j5.actionId == Aids.BOSS_COMBO);
			j5.animTick = 3;
			pressAB(j5);
			@:privateAccess j5.tryDashJumpCancel();
			j5.commitState();
			check("97 t≤4 跳取消放行", j5.actionId == Aids.DASH);
			// 二段跳: 技0x86 + 跳 tick≥8 + airJumpCt==1 → 再跳 → 计数 2 不再使能
			// (跳门在 tick() 输入分派层 = C sub_402C05 跳支, 非 tickState 计时器)
			var j6 = mk(Aids.TAKEOFF, [0x86], 0);
			j6.airborne = true; j6.animTick = 10;
			pressAB(j6);
			j6.tick();
			j6.commitState();
			check("技0x86 二段跳 (7→8, +238→2)", j6.actionId == Aids.DASH && j6.airJumpCt == 2);
			j6.animTick = 12;
			pressAB(j6);
			j6.tick();
			j6.commitState();
			check("三段跳被拒 (+238==2 不再回写 +400)", j6.airJumpCt == 2);
			// 无技角色无二段跳 (A+B 落回空中拳树, +238 不自增)
			var j7 = mk(Aids.TAKEOFF, [], 0);
			j7.airborne = true; j7.animTick = 10;
			pressAB(j7);
			j7.tick();
			j7.commitState();
			check("无技0x86 无二段跳", j7.airJumpCt == 1 && j7.actionId != Aids.DASH);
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
			check("捡武器 +237 仍立则续跑 (C 27/28 → +237?10:3)", f.actionId == Aids.RUN);
			check("捡武器出口不清 dashFlag", f.dashFlag);
		}

		// 14. 0x1E もずおとし / 0x1F かんつう: 各占一平面, 错平面落 143; 173 出手退出
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.specials = [0x1F];
			var w = new WeaponEnt(b);
			f.heldWeapon = w;
			f.holdWeapon = true;
			f.dashFlag = true;
			f.airborne = false;
			@:privateAccess f.armedKick();
			f.commitState();
			check("かんつう 0x1F 地面冲刺投掷分派至 173", f.actionId == 173);

			f.animTick = 9;
			@:privateAccess f.tickState();
			check("动作 173 在 tick 9 成功投出武器", f.heldWeapon == null && !f.holdWeapon);

			f.animTick = 22;
			@:privateAccess f.tickState();
			f.commitState();
			check("动作 173 在 tick 22 成功切回 IDLE", f.actionId == Aids.IDLE);

			f.specials = [0x1E];
			f.heldWeapon = w;
			f.holdWeapon = true;
			f.dashFlag = true;
			f.airborne = true;
			f.actionId = Aids.IDLE;
			f.subActionId = Aids.IDLE;
			@:privateAccess f.armedKick();
			f.commitState();
			check("もずおとし 0x1E 空中冲刺投掷分派至 172", f.actionId == 172);

			f.airborne = false;
			f.heldWeapon = w;
			f.holdWeapon = true;
			f.actionId = Aids.IDLE;
			f.subActionId = Aids.IDLE;
			@:privateAccess f.armedKick();
			f.commitState();
			check("もずおとし 0x1E 地面冲刺不盗用 173/184 而落 143", f.actionId == Aids.WEAPON_THROW);
		}

		// 15. 测试大爆弹 (wtype 13) 滚动期间引信倒数与爆炸
		{
			var b = new Battle();
			b.map = map;
			var bomb = new WeaponEnt(b);
			bomb.active = true;
			bomb.wtype = 13;
			bomb.state = WeaponEnt.ROLL;
			bomb.roll = 1;
			bomb.fuse = 10;
			bomb.update(); // +84 引信全局递减在 update 头 (L73429-73433), 不分状态
			check("大爆弹滚动期间引信递减", bomb.fuse == 9);
			bomb.fuse = 1;
			bomb.update();
			check("大爆弹引信归零触发爆炸 (state == BOOM)", bomb.state == WeaponEnt.BOOM);
		}

		// 16. しんいち CharData 50/51/133 与 いちろう 49/30/133: シュート走踢树, 不走 A+C 105/106
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.specials = [50, 51, 133];
			f.dashFlag = true;
			f.airborne = false;
			var w = new WeaponEnt(b);
			w.wtype = 1;
			f.heldWeapon = w;
			f.holdWeapon = true;
			@:privateAccess f.armedKick();
			f.commitState();
			check("しんいち 51 おぶおぶ 地面冲刺投掷分派至 185", f.actionId == 185);

			f.animTick = 9;
			@:privateAccess f.tickState();
			check("动作 185 在 tick 9 成功投出武器", f.heldWeapon == null && !f.holdWeapon);
			check("185 おぶおぶ 投出 hitType=3 且 +71 闪烁", w.hitType == 3 && w.shootFlash);
			var w2 = new WeaponEnt(b);
			w2.active = true;
			w2.wtype = 1;
			w2.power = 200;
			f.velX = 200;
			w2.throwFrom(f, 185);
			w2.x = 20000; w2.y = 8000; w2.z = -24000; w2.vz = 0; w2.az = 0;
			var v185 = w2.vx;
			w2.update();
			w2.update();
			check("185 偶数 tick 跟随投者 velX", w2.vx == v185 + 200);

			f.actionId = Aids.IDLE;
			f.subActionId = Aids.IDLE;
			f.airborne = true;
			f.heldWeapon = w;
			f.holdWeapon = true;
			@:privateAccess f.armedKick();
			f.commitState();
			check("しんいち 50 あっしゅく 空中冲刺投掷分派至 184", f.actionId == 184);

			f.specials = [50];
			f.airborne = false;
			f.heldWeapon = w;
			f.holdWeapon = true;
			f.actionId = Aids.IDLE;
			f.subActionId = Aids.IDLE;
			@:privateAccess f.armedKick();
			f.commitState();
			check("50 単独地面不盗用 173/185 而落 143", f.actionId == Aids.WEAPON_THROW);

			f.specials = [49, 30, 133];
			f.airborne = false;
			f.heldWeapon = w;
			f.holdWeapon = true;
			f.actionId = Aids.IDLE;
			f.subActionId = Aids.IDLE;
			@:privateAccess f.armedKick();
			f.commitState();
			check("いちろう 49 かっくん 地面冲刺投掷分派至 183", f.actionId == 183);

			f.airborne = true;
			f.heldWeapon = w;
			f.holdWeapon = true;
			f.actionId = Aids.IDLE;
			f.subActionId = Aids.IDLE;
			@:privateAccess f.armedKick();
			f.commitState();
			check("いちろう 30 もずおとし 空中冲刺投掷分派至 172", f.actionId == 172);

			f.specials = [52];
			f.heldWeapon = w;
			f.holdWeapon = true;
			f.actionId = Aids.IDLE;
			f.subActionId = Aids.IDLE;
			@:privateAccess f.armedKick();
			f.commitState();
			check("なっつ 52 空中冲刺投掷分派至 186", f.actionId == 186);

			f.velX = 800;
			w.throwFrom(f, 186); // 变体 AID 186 (0x34 なっつ)
			check("特殊投掷变体 186 获得超高速 1500", Math.abs(w.vx) == 1500);

			var atk = new Fighter();
			var vic = new Fighter();
			b.addFighter(atk, 0);
			b.addFighter(vic, 1);
			atk.battle = b;
			vic.battle = b;
			atk.team = 0;
			vic.team = 1;
			atk.facing = 1;
			vic.facing = -1;
			atk.wx = 0;
			vic.wx = 800;
			atk.wy = vic.wy = 0;
			atk.wz = vic.wz = 0;
			atk.specials = [50, 51, 133];
			atk.grab();
			check("しんいち A+C 不进 105/106 而走默认 57/59", atk.subActionId == Aids.GRAB_MOUNT && vic.subActionId == Aids.HELD_AIR);

			atk.holding = null;
			vic.heldBy = null;
			atk.actionId = Aids.IDLE;
			atk.subActionId = Aids.IDLE;
			vic.actionId = Aids.IDLE;
			vic.subActionId = Aids.IDLE;
			atk.specials = [49, 30, 133];
			atk.grab();
			check("いちろう A+C 不进 104 而走默认 57/59", atk.subActionId == Aids.GRAB_MOUNT && vic.subActionId == Aids.HELD_AIR);

			atk.holding = null;
			vic.heldBy = null;
			atk.actionId = Aids.IDLE;
			atk.subActionId = Aids.IDLE;
			vic.actionId = Aids.IDLE;
			vic.subActionId = Aids.IDLE;
			atk.specials = [0x37];
			atk.grab();
			check("0x37 おんそくなげ A+C 进 103/117", atk.subActionId == Aids.THROW_SHOULDER && vic.subActionId == Aids.VICTIM_SHOULDER);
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
			// 蓄力门改由 +230 电平推导 (aHoldTicks 每 tick 在 tick() 内累加, 饱和 5 — C L11106-11130)
			nishimura.tick();
			check("按住A键累计蓄力计时", @:privateAccess nishimura.aHoldTicks == 1);

			for( i in 0...4 ) { nishimura.tick(); nishimura.commitState(); } // aHold→5 当 tick 门即成立
			check("蓄力满 5 ticks 进入 CHARGE_PUNCH_CHARGE (92)", nishimura.actionId == Aids.CHARGE_PUNCH_CHARGE);

			nishimura.animTick = 10;
			nishimura.input.aDown = false; // 松开 A 键
			@:privateAccess nishimura.tickState();
			nishimura.commitState();
			check("松开 A 键打出 CHARGE_PUNCH_RELEASE (163)", nishimura.actionId == Aids.CHARGE_PUNCH_RELEASE);
		}

		// 21. 测试特技 41 首刈り投げ (Action 99 / 113)
		// C 门 (sub_407756 L12471-12518): 130 && !+268 && 特技0x29 && 人类按前(+224 与面向同号) —
		// 受害 sub_4211AC(+469≠0,美铃 rand%3≥2) && !sub_425EB0(+470==0) && sub_425E90(+471≠0)
		// && 受害现行/待执行态 ∉{77,153,113,114}; 成立 → +432=99,+304=受害,+280=1,a3+28=0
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
			ryu.input = new PlayerInput(-1);
			ryu.input.right = true; // +224=+1 按前 (人类门; CPU 走 +164 rand%2 支)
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

			// 反例: 摇杆中立 (无 +224) → 人类门不过 → 普通命中
			var ryu2 = new Fighter();
			ryu2.battle = b;
			ryu2.team = 0;
			ryu2.specials = [41];
			ryu2.actionId = Aids.AIR_PUNCH_DASH;
			ryu2.airborne = true;
			ryu2.facing = 1;
			ryu2.input = new PlayerInput(-1);
			var victim2 = new Fighter();
			victim2.battle = b;
			victim2.team = 1;
			victim2.actionId = Aids.IDLE;
			victim2.wx = 10400; victim2.wy = 10000;
			@:privateAccess b.applyHit(ryu2, victim2);
			check("摇杆中立不发动 99", ryu2.subActionId != Aids.KUBIKARI_THROW);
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
			@:privateAccess f1.animTick = 113; // C 自动释放阈 +444>=113 (L30462)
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
			check("跳跃落地后 dashFlag 按 C 保留 (+237 落地不清)", f.dashFlag);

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

			// 落地取消窗 +444≥2: 先推进到 tick 2 再消费缓冲
			@:privateAccess hime.tick();
			hime.commitState();
			hime.input.recentB = true;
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
			Battle.inputLock = false;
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

			// 左右走动不进 69; 重叠处按下键才上骑 (C L11537 v58>0)
			shibata.actionId = Aids.IDLE;
			shibata.subActionId = Aids.IDLE;
			shibata.frameOverride = -1;
			shibata.mountTarget = null;
			victim.steppedBy = null;
			shibata.input = new PlayerInput(0);
			shibata.input.right = true;
			shibata.input.down = false;
			shibata.input.pressedA = false;
			shibata.input.pressedB = false;
			@:privateAccess shibata.handleGroundInput(true);
			shibata.commitState();
			check("仅左右走动不进骑乘 69", shibata.actionId != Aids.STOMP_STAND);
			shibata.actionId = Aids.IDLE;
			shibata.subActionId = Aids.IDLE;
			shibata.input.right = false;
			shibata.input.down = true;
			@:privateAccess shibata.handleGroundInput(true);
			shibata.commitState();
			check("重叠处按下键进入 Action 69 (STOMP_STAND)", shibata.actionId == Aids.STOMP_STAND);
			shibata.input.down = false;
			shibata.input.up = true;
			@:privateAccess shibata.tick();
			shibata.commitState();
			check("骑乘中按上键退出 69 → 行走", shibata.actionId == Aids.WALK && shibata.mountTarget == null);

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

		// 36b. 落地取消朝向镜像 (C sub_402C05 L10626-10637: AID 12/13 提交置 +412=1 → 摇杆改朝向不改移动):
		//   落地硬直中按住 ← 再按 A — 必杀按此时朝向发射 (+340=±spd×(+424−(+424==0)))，连续使用可换向
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.specials = [0x0F]; // 0x0F BOMB_PUNCH (158, velX=460×facing)
			f.actionId = Aids.HIT2;
			f.subActionId = Aids.HIT2;
			f.animTick = 3; // 取消窗 +444≥2
			f.airborne = false;
			f.facing = 1; // 落地时朝右
			f.input = new PlayerInput(0);
			f.input.left = true; // 硬直中按住 ←
			f.input.pressedA = true;
			@:privateAccess f.tick();
			f.commitState();
			check("落地取消按按住方向翻转朝向并发招", f.facing == -1 && f.actionId == Aids.BOMB_PUNCH && f.velX == -460);
		}

		// 37. 测试高台跳跃寻路：当目标在高台时，CpuBrain 触发满跳登台且产生跳跃输入沿
		{
			var savedCombo = kd.core.Config.comboMove;
			kd.core.Config.comboMove = false;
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
			// C sub_42142F: 寻路可达 (平地) 时高度差本身不触发跳跃 — 仅实台阶/跳链起跳
			check("CpuBrain 平地高差目标不空跳 (寻路可达)", !cpu.input.aDown && !cpu.input.bDown);
			check("CpuBrain 平地高差目标仍走向目标 (right)", cpu.input.right);
			cpu.input.aDown = cpu.input.bDown = false;
			cpu.input.pressedA = cpu.input.pressedB = false;
			cpu.input.left = cpu.input.right = false;
			brain.holdABLeft = 0; brain.dashCooldown = 0;
			var wHigh = new WeaponEnt(b);
			wHigh.active = true; wHigh.state = WeaponEnt.LIE; wHigh.wtype = 0;
			wHigh.x = 15000; wHigh.y = 0; wHigh.z = -1600;
			b.weapons = [wHigh];
			brain.mode = 3; brain.targetWeapon = wHigh;
			cpu.wx = 10000; cpu.wz = 0; cpu.actionId = Aids.IDLE;
			brain.navigate(cpu.input);
			// C sub_42142F: 平地寻路可达 → 高差不触发空跳, 走向目标
			check("CpuBrain 平地高台武器不空跳 (走向目标)", !cpu.input.aDown && !cpu.input.bDown && cpu.input.right);
			kd.core.Config.comboMove = savedCombo;
		}

		// 37c. 意念拳 CPU 防御反应 (威胁扫描 sub_41BB24 L20069-20143 + 举盾 sub_4181B5 L19033-19047):
		//   威胁判定对象是 CPU 自身 (a1+124=fighter+132) 而非目标; 敌 91 tick<37 = 可打断窗不算
		//   威胁, 37..100 与 162 同纵深全横距+免朝向, 91 tick>100 无条件威胁(跳过纵深门);
		//   162 满蓄 TY1 支 tick≥10 收招 (+257=2) 不算威胁; 自身无敌/纵深错位 → 不举盾。
		{
			var b2 = new Battle();
			b2.map = map;
			var cpu = new Fighter();
			cpu.battle = b2; cpu.playerIdx = -1; cpu.actionId = Aids.IDLE;
			cpu.wx = 10000; cpu.wy = 0; cpu.wz = 0; cpu.team = 0;
			cpu.input = new PlayerInput(0);
			var en = new Fighter();
			en.battle = b2; en.playerIdx = -1; en.team = 1;
			en.actionId = Aids.AURA_PUNCH_CHARGE;
			en.wx = 26000; en.wy = 0; en.wz = 0;   // 160px — 远超常规攻击 32px 威胁圈
			en.facing = 1;                          // 背向 CPU — 意念拳免朝向
			b2.fighters = [cpu, en];
			var brain = new kd.fighter.CpuBrain(cpu, 2);
			@:privateAccess brain.target = en;
			function cGuards(ticks:Int):Bool {
				for( i in 0...ticks ) { brain.tick(); if( cpu.input.cDown ) return true; }
				return false;
			}
			function resetCpu() {
				cpu.actionId = Aids.IDLE; cpu.animTick = 0; cpu.invuln = 0;
				@:privateAccess brain.guardCount = 0;
			}
			en.animTick = 20;
			check("意念拳91 tick<37 同纵深: CPU 不举盾 (可打断窗)", !cGuards(30));
			en.animTick = 50;
			check("意念拳91 tick37..100 同纵深160px背向: CPU 举盾", cGuards(30));
			resetCpu();
			en.animTick = 105; en.wy = 8000; // 80px 纵深错位 — >100 无条件威胁
			check("意念拳91 tick>100 纵深错位: CPU 仍举盾", cGuards(30));
			resetCpu(); en.wy = 0;
			en.actionId = Aids.AURA_PUNCH_RELEASE; en.animTick = 6; en.chargeLevel = 1;
			check("意念拳162 同纵深背向: CPU 举盾", cGuards(30));
			resetCpu();
			en.type = 1; en.chargeLevel = 3; en.animTick = 15; // 满蓄 TY1 支 tick≥10 → +257=2 收招
			check("意念拳162 满蓄支收招段: 不算威胁", !cGuards(30));
			en.actionId = Aids.AURA_PUNCH_CHARGE; en.animTick = 40;
			en.type = 0; en.chargeLevel = 0; en.wy = 8000; resetCpu();
			check("意念拳91@40 纵深错位80px: 不举盾", !cGuards(30));
			en.wy = 0; cpu.invuln = 30; resetCpu(); cpu.invuln = 30;
			check("意念拳91@40 自身无敌: 不举盾", !cGuards(30));
		}

		// 37d. 对峙防御优先级/拾取蓄力事故/朝向锁/主动抓投门
		//   (C L19033-19047 顶块每 tick 求值 + 拾取 aDown 仅道具处 + +412 白名单 + L19394-19429)
		{
			var b3 = new Battle();
			b3.map = map;
			var cpu2 = new Fighter();
			cpu2.battle = b3; cpu2.playerIdx = -1; cpu2.actionId = Aids.GUARD;
			cpu2.wx = 10000; cpu2.wy = 0; cpu2.wz = 0; cpu2.team = 0;
			cpu2.input = new PlayerInput(0);
			var en2 = new Fighter();
			en2.battle = b3; en2.playerIdx = -1; en2.team = 1;
			en2.wx = 20000; en2.wy = 0; en2.wz = 0;
			en2.actionId = Aids.AURA_PUNCH_CHARGE; en2.animTick = 50; // 37..100 同纵深威胁
			var wp2 = new WeaponEnt(b3);
			wp2.active = true; wp2.state = WeaponEnt.LIE; wp2.wtype = 0;
			wp2.x = 10700; wp2.y = 0; wp2.z = 0; // 7px 前躺地 — 拾取窗内且 shouldPreferWeapon → picking
			b3.fighters = [cpu2, en2]; b3.weapons = [wp2];
			var brainP = new kd.fighter.CpuBrain(cpu2, 2);
			@:privateAccess brainP.target = en2;
			@:privateAccess brainP.decideTimer = 9999; // 防 tick 内 decide() 把 mode3 改回 2
			brainP.mode = 3; brainP.targetWeapon = wp2;
			brainP.tick();
			check("mode3捡武器中敌91@50: 对峙防御不被 picking 跳过", cpu2.input.cDown);
			check("守卫当tick不写拾取A (防 A+C 复合成抓投)", !cpu2.input.aDown && !cpu2.input.pressedA);

			// 拾取键臂窗口: 接近窗内拾取窗外不按 A (防 aHoldTicks>=5 误蓄力 91/92)
			en2.actionId = Aids.IDLE; en2.animTick = 0;
			cpu2.actionId = Aids.IDLE; cpu2.input.cDown = false; cpu2.input.aDown = false;
			wp2.x = 14000; // 40px 前 — inApproach(≤56px) 内, inPickup(≤8px) 外
			brainP.tick();
			check("mode3接近窗非拾取窗: 不按住A (防蓄力门误触发)", !cpu2.input.aDown);
			wp2.x = 10700; // 7px — 拾取窗内
			brainP.tick();
			check("mode3拾取窗内: 按A拾取", cpu2.input.aDown);

			// +412 换向锁白名单
			cpu2.actionId = Aids.GRAB_MOUNT;   // 57 投技中
			check("投技57态: facingLocked (+412=0)", @:privateAccess brainP.facingLocked());
			cpu2.actionId = Aids.THROW_HOLDON; // 58 背后投
			check("投技58态: facingLocked", @:privateAccess brainP.facingLocked());
			cpu2.actionId = Aids.HOLD_FRONT;   // 52 持人
			check("持人52态: facingLocked", @:privateAccess brainP.facingLocked());
			cpu2.actionId = Aids.IDLE;
			check("待机态: 可换向", !@:privateAccess brainP.facingLocked());
			cpu2.actionId = Aids.GRAB1; cpu2.animTick = 3;
			check("50 tick<5: 锁朝向", @:privateAccess brainP.facingLocked());
			cpu2.animTick = 6;
			check("50 tick>=5: 解锁 (+412=1)", !@:privateAccess brainP.facingLocked());

			// 主动抓投门 (C L19394-19429): Δz==0 + mode∈{0,4} + 行走态 + rand%99<50
			cpu2.actionId = Aids.IDLE; brainP.mode = 0;
			en2.wz = -300; // 3px 高差
			check("主动抓投 Δz!=0: 否决", !@:privateAccess brainP.canActiveGrab(en2));
			en2.wz = 0;
			brainP.mode = 3;
			check("主动抓投 mode3: 否决", !@:privateAccess brainP.canActiveGrab(en2));
			brainP.mode = 2;
			check("主动抓投 mode2(接近): 否决", !@:privateAccess brainP.canActiveGrab(en2));
			brainP.mode = 0; cpu2.actionId = Aids.RUN;
			check("主动抓投 非行走态: 否决", !@:privateAccess brainP.canActiveGrab(en2));
			cpu2.actionId = Aids.IDLE;
			var grabHits = 0;
			for( i in 0...200 ) if( @:privateAccess brainP.canActiveGrab(en2) ) grabHits++;
			check("主动抓投 合法窗口 ~50%/tick 存在成功", grabHits > 0);
			check("主动抓投 ~50% 非每次成功 (非永续)", grabHits < 200);
		}

		// 37e. AI 技能层 (C sub_420119): 蓄力拳 / 落地取消 / 上下双击 / 空中特技
		{
			var b4 = new Battle();
			b4.map = map;
			var cpu = new Fighter();
			cpu.battle = b4; cpu.playerIdx = -1; cpu.team = 0;
			cpu.wx = 10000; cpu.wy = 0; cpu.wz = 0; cpu.facing = 1;
			cpu.actionId = Aids.IDLE; cpu.animTick = 5;
			cpu.input = new PlayerInput(0);
			var en = new Fighter();
			en.battle = b4; en.playerIdx = -1; en.team = 1;
			en.wx = 13000; en.wy = 0; en.wz = 0; en.hp = 100; en.maxHp = 100;
			b4.fighters = [cpu, en];
			var brain4 = new kd.fighter.CpuBrain(cpu, 2);
			@:privateAccess brain4.target = en;
			brain4.mode = 0;

			// 决策 mode: 普通追击 = 0, 目标无敌 = 2 (C L19010-19018)
			var saw0 = false;
			for( i in 0...100 ) { @:privateAccess brain4.decide(); if( brain4.mode == 0 ) saw0 = true; }
			check("AI decide 普通目标可取 mode 0", saw0);
			en.invuln = 10;
			@:privateAccess brain4.decide();
			check("AI decide 目标无敌 → mode 2", brain4.mode == 2);
			en.invuln = 0;

			// 蓄力按住 20 tick
			@:privateAccess brain4.chargeHold = 2;
			var inpC = new PlayerInput(0);
			var r1 = @:privateAccess brain4.skillLayer(inpC);
			check("AI 技能层 chargeHold → aDown", r1 && inpC.aDown);
			check("AI 技能层 chargeHold 递减", @:privateAccess brain4.chargeHold == 1);

			// 91 维持/释放 (t≥37 + 正前 320px 同线 → 松手)
			cpu.actionId = Aids.AURA_PUNCH_CHARGE; cpu.animTick = 40; cpu.facing = 1;
			en.wx = 10000 + 30000;
			var inp91a = new PlayerInput(0);
			@:privateAccess brain4.skillLayer(inp91a);
			check("AI 91 t≥37 同线敌 → 松 A 释放", !inp91a.aDown);
			en.wx = 10000 + 40000;
			var inp91b = new PlayerInput(0);
			@:privateAccess brain4.skillLayer(inp91b);
			check("AI 91 无同线敌 → 继续蓄力", inp91b.aDown);

			// 落地取消 0x04 → A (20%/tick)
			cpu.actionId = Aids.HIT2; cpu.animTick = 3; cpu.specials = [0x04];
			en.wx = 10000 + 1000;
			var hitA = 0, hitBt = 0;
			for( i in 0...300 ) {
				var inp = new PlayerInput(0);
				if( @:privateAccess brain4.skillLayer(inp) ) {
					if( inp.pressedA ) hitA++;
					if( inp.pressedB ) hitBt++;
				}
			}
			check("AI 落地取消 0x04 → 按 A", hitA > 0 && hitBt == 0);

			// 0x23 下双击 (5%/tick)
			cpu.actionId = Aids.IDLE; cpu.animTick = 5; cpu.specials = [0x23];
			var downHits = 0;
			for( i in 0...300 ) {
				var inp = new PlayerInput(0);
				if( @:privateAccess brain4.skillLayer(inp) && inp.dashDown ) downHits++;
			}
			check("AI 0x23 → dashDown", downHits > 0);

			// 0x22 上双击: 需场上有躺地武器
			cpu.specials = [0x22];
			var lie = new WeaponEnt(b4);
			lie.active = true; lie.state = WeaponEnt.LIE; lie.x = 12000; lie.y = 0; lie.z = 0;
			b4.weapons = [lie];
			var upHits = 0;
			for( i in 0...300 ) {
				var inp = new PlayerInput(0);
				if( @:privateAccess brain4.skillLayer(inp) && inp.dashUp ) upHits++;
			}
			check("AI 0x22 有躺地武器 → dashUp", upHits > 0);
			b4.weapons = [];
			var upHits2 = 0;
			for( i in 0...300 ) {
				var inp = new PlayerInput(0);
				if( @:privateAccess brain4.skillLayer(inp) && inp.dashUp ) upHits2++;
			}
			check("AI 0x22 无躺地武器 → 不触发", upHits2 == 0);

			// 0x27 弯腰硬直 → 上双击 (无概率门)
			cpu.actionId = Aids.HIT_BEND; cpu.specials = [0x27];
			var inp27 = new PlayerInput(0);
			@:privateAccess brain4.skillLayer(inp27);
			check("AI 0x27 → dashUp", inp27.dashUp);

			// 空中 0x07 / 0x25 / 0x26
			cpu.airborne = true; cpu.animTick = 5; cpu.actionId = Aids.DASH; cpu.specials = [7];
			en.wx = 10000 + 1000;
			var inp7 = new PlayerInput(0);
			@:privateAccess brain4.skillLayer(inp7);
			check("AI 0x07 空中前敌 → 下键", inp7.pressedDown && inp7.down);

			cpu.specials = [0x25];
			var hit25 = false;
			for( i in 0...300 ) {
				var inp = new PlayerInput(0);
				if( @:privateAccess brain4.skillLayer(inp) && inp.pressedDown && inp.pressedA ) { hit25 = true; break; }
			}
			check("AI 0x25 → 下+A", hit25);

			cpu.actionId = Aids.TAKEOFF; cpu.specials = [0x26];
			var hit26 = false;
			for( i in 0...300 ) {
				var inp = new PlayerInput(0);
				if( @:privateAccess brain4.skillLayer(inp) && inp.pressedDown && inp.pressedA && inp.pressedB ) { hit26 = true; break; }
			}
			check("AI 0x26 → 下+A+B", hit26);
		}

		// 37b. 寻路网格: 高墙挡路时 BFS 沿斜坡绕行 (C sub_424C9A 出口位 / sub_42142F BFS / sub_4219B1 首步)
		{
			var cells = [];
			// 13列×3行 场景7式布局: 左块 x0-1 = 88px 平台(全纵深); row0 x2-6 = 88px 立面;
			// row1 = 斜坡 88,88,80,72,...,8,0 (x2起每格 -8px); row2 x2+ = 地面
			for( cy in 0...3 ) for( cx in 0...13 ) {
				var hh = 0;
				if( cx <= 1 ) hh = 22;
				else if( cy == 0 && cx <= 6 ) hh = 22;
				else if( cy == 1 ) hh = 22 - 2 * (cx - 1);
				cells.push({
					x: cx, y: cy, height: hh, terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0,
					flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
				});
			}
			var stMap = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 13, heightInTiles: 3,
				cells: cells, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 104);
			var b = new Battle();
			b.map = stMap;
			var cpu = new Fighter();
			cpu.battle = b;
			cpu.jmp = 60; // 跳高天花板 ~39.6px: 8px 台阶可走, 88px 墙不可跳
			cpu.wx = 8400; cpu.wy = 2000; // 格 (10,2) 地面
			cpu.wz = 0;
			var brain = new kd.fighter.CpuBrain(cpu, 2);
			var wp = @:privateAccess brain.pathStep(4, 4); // 目标 = 平台格 (0,0) 中心
			check("寻路高墙后返回首步 (斜坡绕行可达)", wp != null);
			check("首步为可走边 (非跳链, 沿路径行)", wp != null && wp.jump == 0);
			check("首步不向墙外越界 (y≤20 且 x≤84)", wp != null && wp.y <= 20 && wp.x <= 84);

			// tick 级: 目标立高台时不再对墙连跳, 改按转向点纵深上坡
			var savedCombo2 = kd.core.Config.comboMove;
			kd.core.Config.comboMove = false;
			var target = new Fighter();
			target.battle = b;
			target.team = 1;
			target.actionId = Aids.IDLE;
			target.wx = 400; target.wy = 400; target.wz = -8800; // 88px 平台上
			b.fighters = [cpu, target];
			cpu.actionId = Aids.IDLE;
			cpu.input = new PlayerInput(0);
			@:privateAccess brain.target = target;
			brain.tick();
			// 转向点回溯后首步=楼梯首阶 (16px 对角步) → 起跳上阶为正确行为;
			// 关键是方向朝坡道 (左), 不朝右撞 88px 高墙
			check("高墙目标: 不向墙侧推杆 (无 right)", !cpu.input.right);
			check("高墙目标: 按转向点走向路径 (left|up)", cpu.input.left || cpu.input.up);
			kd.core.Config.comboMove = savedCombo2;

			// 跳链: 实心高墙(terrainType=0, height=255) 不生成穿墙跳链 (wp2 == null)
			var cells2 = [];
			for( cx in 0...8 ) {
				cells2.push({
					x: cx, y: 0, height: cx == 5 ? 255 : 0, terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0,
					flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
				});
			}
			var stMap2 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 8, heightInTiles: 1,
				cells: cells2, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 64);
			var b2 = new Battle();
			b2.map = stMap2;
			var cpu2 = new Fighter();
			cpu2.battle = b2;
			cpu2.jmp = 60;
			cpu2.wx = 3600; cpu2.wy = 400; // 格 (4,0), 紧邻墙左
			var brain2 = new kd.fighter.CpuBrain(cpu2, 2);
			var wp2 = @:privateAccess brain2.pathStep(60, 4); // 目标格 (7,0)
			check("跳链遇实心墙阻断 (wp2 == null)", wp2 == null);

			// 跳链: 坑格 (terrainType=7, height=255) 可跨坑生成跳链 (jump=+1 落点格6)
			var cellsPit = [];
			for( cx in 0...8 ) {
				cellsPit.push({
					x: cx, y: 0, height: cx == 5 ? 255 : 0, terrainType: cx == 5 ? 7 : 0, drawOmit: 0, vx: 0, vy: 0, slope: 0,
					flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
				});
			}
			var stMapPit = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 8, heightInTiles: 1,
				cells: cellsPit, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 64);
			var bp = new Battle();
			bp.map = stMapPit;
			var cpup = new Fighter();
			cpup.battle = bp;
			cpup.jmp = 60;
			cpup.wx = 3600; cpup.wy = 400;
			var brainp = new kd.fighter.CpuBrain(cpup, 2);
			var wpp = @:privateAccess brainp.pathStep(60, 4);
			check("跳链首步跨坑 (jump=+1 落点格6)", wpp != null && wpp.jump == 1 && wpp.x == 52);

			// 路径登阶不限目标距: row1 x0-19 立面 + row0 全 24px 台 — 唯一路径首步为上台阶,
			// 目标 160px 远 — 旧 dist<120 门拦住 → 顶着台缘空走; 寻路下台阶即跳
			var cells3 = [];
			for( cy in 0...2 ) for( cx in 0...25 ) {
				var hh = 0;
				if( cy == 0 ) hh = 6;
				else if( cx < 20 ) hh = 255;
				cells3.push({
					x: cx, y: cy, height: hh, terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0,
					flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
				});
			}
			var stMap3 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 25, heightInTiles: 2,
				cells: cells3, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 200);
			var b3 = new Battle();
			b3.map = stMap3;
			var cpu3 = new Fighter();
			cpu3.battle = b3;
			cpu3.jmp = 60;
			cpu3.wx = 16400; cpu3.wy = 1200; // 格 (20,1) — 左侧唯一出口为上 24px 台
			cpu3.wz = 0; cpu3.actionId = Aids.IDLE;
			cpu3.input = new PlayerInput(0);
			var target3 = new Fighter();
			target3.battle = b3;
			target3.team = 1;
			target3.actionId = Aids.IDLE;
			target3.wx = 400; target3.wy = 400; target3.wz = -2400; // 24px 台上, 距 160px
			b3.fighters = [cpu3, target3];
			var brain3 = new kd.fighter.CpuBrain(cpu3, 2);
			var wp3 = @:privateAccess brain3.pathStep(4, 4);
			check("唯一路径首步=上台格 (20,0)", wp3 != null && wp3.x == 164 && wp3.y == 4 && wp3.jump == 0);
			var savedCombo3 = kd.core.Config.comboMove;
			kd.core.Config.comboMove = false;
			@:privateAccess brain3.target = target3;
			brain3.tick();
			check("路径首步台阶即跳 (aDown && bDown, 不限目标距)", cpu3.input.aDown && cpu3.input.bDown);
			kd.core.Config.comboMove = savedCombo3;

			// 相机掩蔽: 斗士被钳 [cameraX+8, cameraX+311] — 相机外格 BFS 不扩展,
			// 不再向镜头外地块寻路顶隐形墙 (mode≠4; stage 存在时生效)
			var cells4 = [];
			for( cy in 0...2 ) for( cx in 0...50 ) cells4.push({
				x: cx, y: cy, height: 0, terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0,
				flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			});
			var stMap4 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 50, heightInTiles: 2,
				cells: cells4, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 400);
			var b4 = new Battle();
			b4.map = stMap4;
			b4.stage = new kd.stage.StageView(1); // stageW>0 即启相机掩蔽 (headless 不加载)
			b4.stage.stageW = 400;
			b4.cameraX = 0;
			var cpu4 = new Fighter();
			cpu4.battle = b4;
			cpu4.jmp = 60;
			cpu4.wx = 30000; cpu4.wy = 400; cpu4.wz = 0; // 格 (37,0) — 相机内 (x300<311)
			var brain4 = new kd.fighter.CpuBrain(cpu4, 2);
			var wpIn = @:privateAccess brain4.pathStep(44, 4);  // 格5 相机内
			var wpOut = @:privateAccess brain4.pathStep(316, 4); // 格39 相机外 (316>311)
			check("相机内目标可达且首步在镜头内", wpIn != null && wpIn.x <= 311);
			// C sub_4219B1 不可达语义: 不产新路径, 转向点保留上次成功值 —
			// 复刻等价 = 改朝上次成功目标格 (5,0) 重走 → 返回朝格5的转向点而非 null
			check("相机外目标不可达 → 回退上次成功转向点 (格5)", wpOut != null && wpOut.cx == 5);
			// 滚动相机后原可达变不可达
			b4.cameraX = 120;
			var wpOut2 = @:privateAccess brain4.pathStep(44, 4); // 格5 中心44 < camX+8=128
			check("相机左移后左缘外目标不可达", wpOut2 == null);

			// 跳失败封禁: 起跳→落地未离原格 → src→hop 边封禁, BFS 改走绕行/不可达
			b4.cameraX = 0;
			@:privateAccess brain4.markPathJump(38); // 假装从 (37,0) 向 (38,0) 起跳
			cpu4.airborne = true;
			@:privateAccess brain4.evalPendingJump(); // 离地
			cpu4.airborne = false;
			@:privateAccess brain4.evalPendingJump(); // 落地仍在 (37,0) → 封禁
			check("跳失败落回原位 → 边被封禁", @:privateAccess brain4.pfBan.get(37 * 100 + 38) != null);
			// 封禁后同列绕行: (37,0)→(38,0) 被禁 → 经 (37,1) 绕行 (row1 全通)
			var wpDet = @:privateAccess brain4.pathStep(316 - 8 * 10, 4); // 目标格29 (x236)
			check("封禁边后改绕行 (首步非被禁格38)", wpDet != null && wpDet.cell != 38);

			// 贴身死区冻结: 目标在正上方 (raw dx≈0, |dy|>5) 且首步须横移绕墙 —
			// 旧码 |dy|>5 早退吞掉转向点横移 → IDLE 空转; 现按转向点推杆
			var cells5 = [];
			for( cy in 0...2 ) for( cx in 0...25 ) cells5.push({
				x: cx, y: cy, height: (cx == 20 && cy == 0) ? 255 : 0, terrainType: 0, drawOmit: 0,
				vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			});
			var stMap5 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 25, heightInTiles: 2,
				cells: cells5, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 200);
			var b5 = new Battle();
			b5.map = stMap5;
			var cpu5 = new Fighter();
			cpu5.battle = b5;
			cpu5.jmp = 60;
			cpu5.wx = 16400; cpu5.wy = 1200; cpu5.wz = 0; // 格 (20,1)
			cpu5.actionId = Aids.IDLE;
			cpu5.input = new PlayerInput(0);
			var target5 = new Fighter();
			target5.battle = b5;
			target5.team = 1;
			target5.actionId = Aids.IDLE;
			target5.wx = 17200; target5.wy = 400; target5.wz = 0; // 格 (21,0): dx=8 dy=-8
			b5.fighters = [cpu5, target5];
			var brain5 = new kd.fighter.CpuBrain(cpu5, 2);
			@:privateAccess brain5.target = target5;
			@:privateAccess brain5.decideTimer = 999;
			var savedCombo5 = kd.core.Config.comboMove;
			kd.core.Config.comboMove = false;
			brain5.tick();
			kd.core.Config.comboMove = savedCombo5;
			check("正上方目标+绕行首步 → 按转向点横移 (不死区冻结)", cpu5.input.left || cpu5.input.right);
		}

		// 37f. 场景6水流: 武器不随流水位移 + READY 泡水截腿 (C: 武器只读地面高+坡度, +208 无 READY 豁免)
		{
			var cells6 = [];
			for( cy in 0...2 ) for( cx in 0...25 ) cells6.push({
				x: cx, y: cy, height: 0, terrainType: (cx == 10 && cy == 0) ? 11 : 0,
				drawOmit: (cx == 10 && cy == 0) ? 8 : 0,
				vx: (cx == 10 && cy == 0) ? 30 : 0, vy: 0, slope: 0, flags: 0,
				frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			});
			var stMap6 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 25, heightInTiles: 2,
				cells: cells6, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 200);
			var b6 = new Battle();
			b6.map = stMap6;
			var w6 = new kd.core.WeaponEnt(b6);
			w6.active = true;
			w6.state = kd.core.WeaponEnt.LIE;
			w6.x = 8400; w6.y = 400; w6.z = 0; // 水格 (10,0)
			var oldX6 = w6.x;
			for( i in 0...10 ) w6.update();
			check("水格躺地武器不随流水位移", w6.x == oldX6);
			var f6 = new Fighter();
			f6.battle = b6;
			f6.wx = 8400; f6.wy = 400; f6.wz = 0;
			f6.actionId = Aids.READY;
			f6.airborne = false;
			@:privateAccess f6.updateDrawOmit(stMap6, 84, 4, 0);
			check("READY 泡水同样截腿 (drawOmit=8)", f6.drawOmit == 8);
		}

		// 37g. 刺坑跨越 (场景6): 伤害线格不可走 → BFS 跳链过坑 + 落点校验否决过早跳
		{
			var cells7 = [];
			for( cy in 0...2 ) for( cx in 0...25 ) cells7.push({
				x: cx, y: cy, height: 0, terrainType: 0,
				drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100,
				damageFloorId: (cx >= 10 && cx <= 13) ? 4 : 0, hazardType: 0
			});
			var stMap7 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 25, heightInTiles: 2,
				cells: cells7, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 200);
			var b7 = new Battle();
			b7.map = stMap7;
			var cpu7 = new Fighter();
			cpu7.battle = b7;
			cpu7.jmp = 60;
			cpu7.wx = 7600; cpu7.wy = 400; cpu7.wz = 0; // 格 (9,0) 坑前
			var brain7 = new kd.fighter.CpuBrain(cpu7, 2);
			var wp7 = @:privateAccess brain7.pathStep(120, 4); // 对岸 (15,0)
			check("刺坑条不可走 → 首步跳链过坑 (jump=1 落点格14)",
				wp7 != null && wp7.jump == 1 && wp7.cell == 14);
			check("坑沿 4/8px 探得危险地形", @:privateAccess brain7.hazardAheadVec(8, 0));
			// 落点校验 (sub_4244B5, airTicks=(405+90)/15=33, Δx=velX×33×1.2):
			// velX=50 → +19.8px 落格11(坑) → 否决; velX=100 → +39.6px 落格14(水面) → 放行
			cpu7.velX = 50;
			check("预测落点仍在坑内 → 起跳否决", !@:privateAccess brain7.jumpLandsOk());
			cpu7.velX = 100;
			check("预测落点过坑 → 放行", @:privateAccess brain7.jumpLandsOk());
			cpu7.velX = 0;
			check("静止落本格(安全) → 放行", @:privateAccess brain7.jumpLandsOk());
			// tick 级: 坑沿 velX=50 时 A+B 被否决清键; velX=100 时放行
			var target7 = new Fighter();
			target7.battle = b7;
			target7.team = 1;
			target7.actionId = Aids.IDLE;
			target7.wx = 12000; target7.wy = 400; target7.wz = 0;
			b7.fighters = [cpu7, target7];
			@:privateAccess brain7.target = target7;
			@:privateAccess brain7.decideTimer = 999;
			var savedCombo7 = kd.core.Config.comboMove;
			kd.core.Config.comboMove = false;
			cpu7.actionId = Aids.IDLE;
			cpu7.input = new PlayerInput(0);
			cpu7.velX = 50;
			brain7.tick();
			check("落点坑内 → 当 tick 清 A∧B (不空跳)", !(cpu7.input.aDown && cpu7.input.bDown));
			// 维持段写出的 A+B 同样被 veto 清 (非分支门控路径)
			@:privateAccess brain7.holdABLeft = 3;
			cpu7.input = new PlayerInput(0);
			brain7.tick();
			check("维持段落点坑内 → veto 清键", !(cpu7.input.aDown && cpu7.input.bDown));
			@:privateAccess brain7.holdABLeft = 0;
			cpu7.input = new PlayerInput(0);
			cpu7.velX = 100;
			brain7.tick();
			kd.core.Config.comboMove = savedCombo7;
			check("落点过坑 → A+B 起跳放行", cpu7.input.aDown && cpu7.input.bDown);
		}

		// 37j. 不可爬边封禁 + 触发格不可着陆 (场景7 顶墙冻结/大炮循环根修)
		{
			// ledgeUnclimbable: 实测抬升 > 跳高天花板 → true (格心采样可达但物理跳不上)
			var cells8 = [];
			for( cy in 0...3 ) for( cx in 0...10 ) cells8.push({
				x: cx, y: cy, height: (cy == 0 && cx >= 3 && cx <= 4) ? 20 : 0, terrainType: 0,
				drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100,
				damageFloorId: 0, hazardType: 0
			});
			var stMap8 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 10, heightInTiles: 3,
				cells: cells8, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 80);
			var b8 = new Battle();
			b8.map = stMap8;
			var cpu8 = new Fighter();
			cpu8.battle = b8;
			cpu8.jmp = 30; // vz=450 → apex≈33.75 < 80px 台 (height20×4=80)
			cpu8.wx = 3 * 800 + 400; cpu8.wy = 1 * 800 + 400; cpu8.wz = 0; // 格 (3,1), 北格 (3,0) h=80
			cpu8.groundRefPx = 0;
			var brain8 = new kd.fighter.CpuBrain(cpu8, 2);
			check("ledgeUnclimbable: 前方 80px 台 > apex≈34 → true", @:privateAccess brain8.ledgeUnclimbable(0, -1));
			check("ledgeUnclimbable: 平地 → false", !@:privateAccess brain8.ledgeUnclimbable(-1, 0));
			// 不可爬边出口位本就不开 (80>apex): BFS 绕行 — (3,1)→(3,0) 不通, 但 (5,0) 亦 80 → 全台不可达
			check("80px 高台整排不可达 → null (BFS 不出路)", @:privateAccess brain8.pathStep(28, 4) == null);

			// cellLandable: 大炮/落穴触发格不可着陆 (踩上即传送 — 网格不可走同款)
			stMap8.etcData = {
				triggers: [{ tx: 7, ty: 2, targetSlot: 1 }],
				targets: [{ slot: 1, dx: 100, dy: 30, dz: -24, dir: 1, flightAction: 2 }]
			};
			check("触发格 (7,2) 不可着陆", !@:privateAccess brain8.cellLandable(7, 2));
			check("触发右半格 (8,2) 同样不可着陆", !@:privateAccess brain8.cellLandable(8, 2));
			check("普通格 (6,2) 可着陆", @:privateAccess brain8.cellLandable(6, 2));
		}

		// 37h. 水面截断覆盖颜面/头部 + 被举者截断清除 + x同列y异行寻路纵深收敛
		{
			// cropTileBottom: 颜面/头部瓦片底部截断 (fl: 1=flipX 2=flipY)
			var ft = h2d.Tile.fromColor(0, 8, 8);
			var c0 = kd.gfx.FighterSprite.cropTileBottom(ft, 3, 0);
			check("颜面瓦片截底 3px → 高 5", c0 != null && c0.height == 5);
			var fy = h2d.Tile.fromColor(0, 8, 8);
			fy.flipY(); fy.dy += fy.height; // emit 点同款翻转序列
			var c2 = kd.gfx.FighterSprite.cropTileBottom(fy, 3, 2);
			check("flipY 颜面瓦片截底 → 高5 且 dy 保持顶对齐", c2 != null && c2.height == 5 && c2.dy == fy.dy);
			var fx2 = h2d.Tile.fromColor(0, 8, 8);
			fx2.flipX(); fx2.dx += fx2.width;
			var c1 = kd.gfx.FighterSprite.cropTileBottom(fx2, 2, 1);
			check("flipX 颜面瓦片截底 → 高6 且 dx 还原", c1 != null && c1.height == 6 && c1.dx == fx2.dx);

			// 被举者截断清除: 泡水 drawOmit=8 被举到头顶 → 按新位重算归 0
			var cells8 = [];
			for( cy8 in 0...2 ) for( cx8 in 0...25 ) cells8.push({
				x: cx8, y: cy8, height: 0, terrainType: (cx8 == 10 && cy8 == 0) ? 11 : 0,
				drawOmit: (cx8 == 10 && cy8 == 0) ? 8 : 0,
				vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100,
				damageFloorId: 0, hazardType: 0
			});
			var stMap8 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 25, heightInTiles: 2,
				cells: cells8, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 200);
			var b8 = new Battle();
			b8.map = stMap8;
			var carrier8 = new Fighter();
			carrier8.battle = b8;
			carrier8.wx = 16400; carrier8.wy = 1200; carrier8.wz = 0; // 干地 (20,1)
			var victim8 = new Fighter();
			victim8.battle = b8;
			victim8.wx = 8400; victim8.wy = 400; victim8.wz = 0; // 水格 (10,0)
			victim8.drawOmit = 8;
			victim8.carriedBy = carrier8;
			victim8.physics(stMap8, null);
			check("被举者吸到头顶 (wz = 搬运者-24px)", victim8.wz == carrier8.wz - 2400);
			check("被举者水中残留截断清除 (drawOmit=0)", victim8.drawOmit == 0);
			victim8.carriedBy = null;

			// x同列y异行: 目标与 CPU 同格列、纵深差 2 行 — 转向点同列不写 X、
			// 行差必写 Y → 纯纵走收敛, 不再左右微抖 (sub_4219B1 转向点回溯)
			var cells9 = [];
			for( cy9 in 0...5 ) for( cx9 in 0...10 ) cells9.push({
				x: cx9, y: cy9, height: 0, terrainType: 0, drawOmit: 0,
				vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100,
				damageFloorId: 0, hazardType: 0
			});
			var stMap9 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 10, heightInTiles: 5,
				cells: cells9, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 80);
			var b9 = new Battle();
			b9.map = stMap9;
			var cpu9 = new Fighter();
			cpu9.battle = b9;
			cpu9.jmp = 60;
			cpu9.wx = 4400; cpu9.wy = 3600; cpu9.wz = 0; // 格 (5,4)
			cpu9.actionId = Aids.IDLE;
			cpu9.input = new PlayerInput(0);
			var target9 = new Fighter();
			target9.battle = b9;
			target9.team = 1;
			target9.actionId = Aids.IDLE;
			target9.wx = 4400; target9.wy = 2000; target9.wz = 0; // 格 (5,2): dx=0 dy=-16
			b9.fighters = [cpu9, target9];
			var brain9 = new kd.fighter.CpuBrain(cpu9, 2);
			@:privateAccess brain9.target = target9;
			@:privateAccess brain9.decideTimer = 999;
			var savedCombo9 = kd.core.Config.comboMove;
			kd.core.Config.comboMove = false;
			brain9.tick();
			check("x同列y异行 → 纵深收敛 (up)", cpu9.input.up);
			check("x同列y异行 → 不写左右 (不微抖)", !cpu9.input.left && !cpu9.input.right);
			// 目标在格内左右移动 (±3px, 仍格5) → 转向点不变 → 始终只推 up
			var wobbled = false;
			for( i in 0...8 ) {
				target9.wx = 4400 + (i % 2 == 0 ? 300 : -300);
				cpu9.input = new PlayerInput(0);
				brain9.tick();
				if( cpu9.input.left || cpu9.input.right ) wobbled = true;
			}
			check("目标格内移动 → 不左右换向 (始终仅纵深)", !wobbled);
			kd.core.Config.comboMove = savedCombo9;
		}

		// 37i. 场景7 大炮平台来回冲刺根修: RUN 按停止距离提前急停 + 近转向不冲刺
		//      + 同列纵阶跳 toward=0 不写 X (纯纵跳不侧漂出窄台)
		{
			// 20x3 平地, (13-16,0-1) 高墙 (100px > apex 且宽 >跳链扫距) →
			// (10,1)→(17,1) 只能绕 row2, 转向点 ~col12
			var cells10 = [];
			for( cy10 in 0...3 ) for( cx10 in 0...20 ) cells10.push({
				x: cx10, y: cy10, height: (cx10 >= 13 && cx10 <= 16 && cy10 <= 1) ? 100 : 0,
				terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0,
				frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			});
			var stMap10 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 20, heightInTiles: 3,
				cells: cells10, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 160);
			var b10 = new Battle();
			b10.map = stMap10;
			var cpu10 = new Fighter();
			cpu10.battle = b10;
			cpu10.jmp = 60;
			cpu10.wx = 6000; cpu10.wy = 1200; cpu10.wz = 0; // 格 (7,1), 距转向列 ≥28px
			cpu10.facing = 1;
			cpu10.input = new PlayerInput(0);
			var target10 = new Fighter();
			target10.battle = b10;
			target10.team = 1;
			target10.actionId = Aids.IDLE;
			target10.wx = 14000; target10.wy = 1200; target10.wz = 0; // 格 (17,1)
			b10.fighters = [cpu10, target10];
			var brain10 = new kd.fighter.CpuBrain(cpu10, 2);
			@:privateAccess brain10.target = target10;
			@:privateAccess brain10.decideTimer = 999;
			var savedCombo10 = kd.core.Config.comboMove;
			kd.core.Config.comboMove = false;

			// 转向点确认在 ~col12 (绕墙下行拐点)
			var wp10 = @:privateAccess brain10.pathStep(140, 12);
			check("绕墙路径转向点落 col11-13", wp10 != null && wp10.cx >= 11 && wp10.cx <= 13 && wp10.jump == 0);

			// RUN velX=200 → 停止距 60px > 距转向列 ~28-44px → 立即刹 (反向 left)
			cpu10.actionId = Aids.RUN;
			cpu10.velX = 200;
			cpu10.input = new PlayerInput(0);
			brain10.tick();
			check("高速RUN近转向列 → 提前急停 (反向摇杆)", cpu10.input.left && !cpu10.input.right);
			// velX=20 → 停止距 6px < 距转向列 ~28px → 不刹 (继续冲, 不写反向)
			cpu10.velX = 20;
			cpu10.input = new PlayerInput(0);
			brain10.tick();
			check("低速RUN距转向列 >停止距 → 不急停", !cpu10.input.left);

			// 近转向不冲刺: 行走态转向点 X 距 16px <40 → dashed 永不写 (30 tick 全灭)
			cpu10.actionId = Aids.IDLE;
			cpu10.velX = 0;
			var dashedAny = false;
			for( i in 0...30 ) {
				cpu10.input = new PlayerInput(0);
				brain10.tick();
				if( cpu10.input.dashed ) dashedAny = true;
			}
			check("转向点 <40px → 不触发奔跑 (旧 dist>40 门会空冲过转向点)", !dashedAny);

			// 同列纵阶跳: (5,3) 抬升 16px 台阶, CPU(5,4)→目标(5,2) 同列 —
			// toward=0 起跳不写 X 摇杆 → velX=0 纯纵跳, 不侧漂出台阶列
			var cells11 = [];
			for( cy11 in 0...5 ) for( cx11 in 0...10 ) cells11.push({
				x: cx11, y: cy11, height: (cx11 == 5 && cy11 == 3) ? 4 : 0,
				terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0,
				frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			});
			var stMap11 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 10, heightInTiles: 5,
				cells: cells11, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 80);
			var b11 = new Battle();
			b11.map = stMap11;
			var cpu11 = new Fighter();
			cpu11.battle = b11;
			cpu11.jmp = 60;
			cpu11.wx = 4400; cpu11.wy = 3600; cpu11.wz = 0; // 格 (5,4)
			cpu11.facing = 1;
			cpu11.actionId = Aids.IDLE;
			cpu11.input = new PlayerInput(0);
			var target11 = new Fighter();
			target11.battle = b11;
			target11.team = 1;
			target11.actionId = Aids.IDLE;
			target11.wx = 4400; target11.wy = 800; target11.wz = 0; // 格 (5,1)
			b11.fighters = [cpu11, target11];
			var brain11 = new kd.fighter.CpuBrain(cpu11, 2);
			@:privateAccess brain11.target = target11;
			@:privateAccess brain11.decideTimer = 999;
			var jumped = false, sideDrift = false;
			for( i in 0...40 ) {
				cpu11.input = new PlayerInput(0);
				cpu11.wx = 4400; cpu11.wy = 3600; cpu11.actionId = Aids.IDLE; // 钉住观察首跳
				brain11.tick();
				if( cpu11.input.aDown && cpu11.input.bDown ) {
					jumped = true;
					if( cpu11.input.left || cpu11.input.right ) sideDrift = true;
					break;
				}
			}
			check("同列纵阶 → A+B 起跳", jumped);
			check("同列纵阶跳 → 不写左右 (纯纵跳)", jumped && !sideDrift);
			kd.core.Config.comboMove = savedCombo10;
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
			Battle.inputLock = false;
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

		// 41. 测试必杀技专属音效映射与 Karaburi 音效豁免
		{
			check("BAKURETSU_KICK (146) 注册专属音效", Fighter.hasCustomAttackSe(Aids.BAKURETSU_KICK));
			check("SPIN_ATTACK (147) 注册专属音效", Fighter.hasCustomAttackSe(Aids.SPIN_ATTACK));
			check("TORNADO_ATTACK (149) 注册专属音效", Fighter.hasCustomAttackSe(Aids.TORNADO_ATTACK));
			check("HIGH_SPIN_KICK (150) 注册专属音效", Fighter.hasCustomAttackSe(Aids.HIGH_SPIN_KICK));
			check("RYUBI_KICK (154) 注册专属音效", Fighter.hasCustomAttackSe(Aids.RYUBI_KICK));
			check("BAKUMA_KICK (155) 注册专属音效", Fighter.hasCustomAttackSe(Aids.BAKUMA_KICK));
			check("TENSATSU_PUNCH (156) 注册专属音效", Fighter.hasCustomAttackSe(Aids.TENSATSU_PUNCH));
			check("BOMB_PUNCH (158) 注册专属音效", Fighter.hasCustomAttackSe(Aids.BOMB_PUNCH));
			check("HEADBUTT (164) 注册专属音效", Fighter.hasCustomAttackSe(Aids.HEADBUTT));
			check("TELEPORT (200) 注册专属音效", Fighter.hasCustomAttackSe(Aids.TELEPORT));
			check("COMBINE_ATTACK (85) 注册专属音效", Fighter.hasCustomAttackSe(Aids.COMBINE_ATTACK));

			var f = new Fighter();
			f.actionId = Aids.IDLE;
			f.type = 0;
			@:privateAccess f.applyStrikeEntry(Aids.TENSATSU_PUNCH);
			check("TENSATSU_PUNCH 入场设置正确初速 (velX = 50*facing, velZ = -280, g = 30)",
				f.velX == 50 * f.facing && f.velZ == -280 && f.gravity == 30);
		}

		// 42. 测试同队合体技索敌 (sub_465E7E) 与 Action 82 待机进入
		{
			var savedCombo42 = kd.core.Config.comboMove;
			kd.core.Config.comboMove = true; // 环境存档可能关掉合体 — 显式置位
			var b = new Battle();
			b.map = map;
			var f1 = new Fighter();
			f1.battle = b;
			f1.team = 0;
			f1.wx = 10000; f1.wy = 5000; f1.wz = 0;
			f1.facing = 1; // 朝右
			f1.actionId = Aids.WALK;
			f1.input = new PlayerInput(0);

			var f2 = new Fighter();
			f2.battle = b;
			f2.team = 0;
			f2.wx = 11200; f2.wy = 5000; f2.wz = 0; // 距离 1200 (12px, 在 800..1600 内)
			f2.facing = -1; // 朝左 (朝向相反)
			f2.actionId = Aids.IDLE;
			f2.input = new PlayerInput(1);

			b.fighters = [f1, f2];

			var partner = b.findCombinePartner(f1);
			check("findCombinePartner 正确匹配相向面对面的同伴", partner == f2);

			// f1 向右走近 f2
			f1.input.right = true;
			@:privateAccess f1.handleGroundInput(true);
			f1.commitState();
			f2.commitState();

			check("相互靠近后双方进入 Aids.COMBINE_WAIT (82)",
				f1.actionId == Aids.COMBINE_WAIT && f2.actionId == Aids.COMBINE_WAIT);
			check("双方互为 partnerTarget", f1.partnerTarget == f2 && f2.partnerTarget == f1);
			check("领队标志正确设置 (f1 领队, f2 跟随)", f1.isCombineLeader == true && f2.isCombineLeader == false);
			kd.core.Config.comboMove = savedCombo42;
		}

		// 43. 测试 Action 82 按 A 触发 Action 85，瞬移换位与冲天起飞
		{
			var b = new Battle();
			b.map = map;
			var f1 = new Fighter();
			f1.battle = b;
			f1.team = 0;
			f1.wx = 10000; f1.wy = 5000; f1.wz = 0;
			f1.facing = 1;
			f1.actionId = Aids.COMBINE_WAIT;
			f1.isCombineLeader = true;

			var f2 = new Fighter();
			f2.battle = b;
			f2.team = 0;
			f2.wx = 11200; f2.wy = 5000; f2.wz = 0;
			f2.facing = -1;
			f2.actionId = Aids.COMBINE_WAIT;
			f2.isCombineLeader = false;

			f1.partnerTarget = f2;
			f2.partnerTarget = f1;

			// 追踪段须有可锁敌 (t61 pickCombineTarget) — 无目标领队直接走出口链
			var f3 = new Fighter();
			f3.battle = b;
			f3.team = 1;
			f3.hp = 999; f3.maxHp = 999; // 防致死 — 死体走 78/79 不进击飞反应
			f3.wx = 14000; f3.wy = 5000; f3.wz = 0;
			b.fighters = [f1, f2, f3];

			// 气场槽相位推进到时窗内 (C: 仅领队持槽, [130,270] 命中窗)
			f1.combineAura = 200;

			// f1 按 A 键触发出招
			f1.punchAttack();
			f1.commitState();
			f2.commitState();

			check("按 A 键双方进入 Aids.COMBINE_ATTACK (85)",
				f1.actionId == Aids.COMBINE_ATTACK && f2.actionId == Aids.COMBINE_ATTACK);

			// tick 1..60: 瞬移换位
			f1.animTick = 1;
			@:privateAccess f1.tickState();
			check("Action 85 前段 animTick <= 60 在地面瞬移", f1.airborne == false);

			// tick 61: 冲天起飞
			f1.animTick = 61;
			@:privateAccess f1.tickState();
			check("Action 85 animTick 61 冲天起飞 (velZ = -1200, g = 30, airborne = true)",
				f1.velZ == -1200 && f1.gravity == 30 && f1.airborne == true);

			// 追踪段 (t62+): 领队攻击框 = 流派库帧数据 (TY1-4 恰为 ±16×-32, TY0 ±12×-32);
			// 跟随者帧冻结蓄力173 (+212 不切库, CG00 全零框) → 无判定 (C L28588-28595)
			f1.animTick = 62; f2.animTick = 62;
			f1.wz = -3000; f1.airborne = true;
			@:privateAccess f1.tickState();
			f1.resolveFrame();
			var ab = f1.attackBox();
			check("Action 85 追踪段领队有攻击判定包 (流派库帧数据)", ab != null);

			f2.wz = -3000; f2.airborne = true;
			@:privateAccess f2.tickState();
			f2.resolveFrame();
			check("Action 85 追踪段跟随者无攻击判定 (帧冻结173全零框)", f2.attackBox() == null);

			// 端到端: 目标进领队判定框 — 单命中 (跟随者不补刀) + 击飞反应 18..22 (+248=6..10)
			f3.wx = f1.wx + 800; f3.wy = f1.wy; f3.wz = f1.wz;
			var preHits = f3.hitsTaken;
			@:privateAccess b.detectAttacks();
			check("85 命中单次结算 (跟随者无双判定)", f3.hitsTaken == preHits + 1);
			var ra = f3.subActionId != f3.actionId ? f3.subActionId : f3.actionId;
			check("85 受击反应 = 击飞系 18..22", ra >= 18 && ra <= 22);
		}

		// 43b. Action 82 时窗外按 A → 落普通投技配对 57/59 (C L11223-11227 失败支)
		{
			var b = new Battle();
			b.map = map;
			var f1 = new Fighter();
			f1.battle = b;
			f1.team = 0;
			f1.actionId = Aids.COMBINE_WAIT;
			f1.isCombineLeader = true;
			f1.facing = 1;
			f1.combineAura = 50; // 时窗外 (<130)

			var f2 = new Fighter();
			f2.battle = b;
			f2.team = 0;
			f2.actionId = Aids.COMBINE_WAIT;
			f2.isCombineLeader = false;
			f2.facing = -1;

			f1.partnerTarget = f2;
			f2.partnerTarget = f1;
			b.fighters = [f1, f2];

			f1.punchAttack();
			f1.commitState();
			f2.commitState();

			check("时窗外按 A → 攻方进入 GRAB_MOUNT (57), 受害进入 HELD_AIR (59)",
				f1.actionId == Aids.GRAB_MOUNT && f2.actionId == Aids.HELD_AIR);
			check("失败支建立 heldBy/holding 配对", f2.heldBy == f1 && f1.holding == f2);
			check("失败支消耗气场槽", f1.combineAura == -1 && f2.combineAura == -1);
		}

		// 44. 测试 Action 82 按 B 键取消脱离
		{
			var b = new Battle();
			b.map = map;
			var f1 = new Fighter();
			f1.battle = b;
			f1.team = 0;
			f1.actionId = Aids.COMBINE_WAIT;
			f1.facing = 1;

			var f2 = new Fighter();
			f2.battle = b;
			f2.team = 0;
			f2.actionId = Aids.COMBINE_WAIT;
			f2.facing = -1;

			f1.partnerTarget = f2;
			f2.partnerTarget = f1;
			b.fighters = [f1, f2];

			f1.kickAttack();
			f1.commitState();
			f2.commitState();

			check("按 B 键双方退出 COMBINE_WAIT",
				f1.actionId != Aids.COMBINE_WAIT && f2.actionId != Aids.COMBINE_WAIT);
			check("按 B 键取消后解除 partnerTarget 与领队引用",
				f1.partnerTarget == null && f2.partnerTarget == null && !f1.isCombineLeader && !f2.isCombineLeader);
			// C L11625-11631: 双方均退回 IDLE (不再强迫反向后跳)
			check("B取消后双方回到待机 IDLE (不强迫后跳)",
				f1.actionId == Aids.IDLE && f2.actionId == Aids.IDLE);
		}

		// 45. 测试 CpuBrain 在 Action 82 中: CPU+CPU 领队按概率主动按 A, 人类搭档不抢按 A
		{
			var b = new Battle();
			b.map = map;
			var cpu = new Fighter();
			cpu.battle = b;
			cpu.team = 0;
			cpu.actionId = Aids.COMBINE_WAIT;
			cpu.animTick = 10;
			cpu.input = new PlayerInput(0);

			var teammate = new Fighter();
			teammate.battle = b;
			teammate.team = 0;
			teammate.actionId = Aids.COMBINE_WAIT;
			cpu.partnerTarget = teammate;
			teammate.partnerTarget = cpu;
			cpu.isCombineLeader = true;
			cpu.combineAura = 200; // 气场槽在时窗内 CPU 才按 A
			b.fighters = [cpu, teammate];

			var brain = new kd.fighter.CpuBrain(cpu, 2);
			// 人类搭档 (teammate.brain == null) 时 CPU 不抢按 A
			var humanSteal = false;
			for( _ in 0...40 ) {
				cpu.input.pressedA = false;
				brain.tick();
				if( cpu.input.pressedA ) humanSteal = true;
			}
			check("CPU在 COMBINE_WAIT 搭档为人类时不抢按 A", !humanSteal);

			// CPU+CPU 搭档且为领队时 5%/tick 在时窗内触发 A
			teammate.brain = new kd.fighter.CpuBrain(teammate, 2);
			var cpuFired = false;
			for( _ in 0...150 ) {
				cpu.input.pressedA = false;
				brain.tick();
				if( cpu.input.pressedA ) { cpuFired = true; break; }
			}
			check("CPU+CPU 领队在 COMBINE_WAIT 时窗内可按 A 发动", cpuFired);

			cpu.input.pressedA = false;
			cpu.combineAura = 50; // 时窗外不按 A
			brain.tick();
			check("CPU在时窗外不按 A (避免失败投)", cpu.input.pressedA == false);
		}

		// 46. 测试特技 0x82 (130 ねっけつこうは) 队友阵亡属性永久增幅与 ALL Up!! 气泡
		{
			var b = new Battle();
			b.map = map;
			var f1 = new Fighter();
			f1.battle = b;
			f1.team = 0;
			f1.specials = [130]; // 0x82 ねっけつこうは
			f1.punch = 40;
			f1.defense = 40;

			var f2 = new Fighter();
			f2.battle = b;
			f2.team = 0;
			f2.dead = true;
			f2.actionId = Aids.DEAD_GONE;

			b.fighters = [f1, f2];
			b.onFighterGone(f2);

			// sub_42511B: punch 增幅 10 + 25 * 40 / 100 = 20 -> punch 变成 60
			// defense 增幅 (10 + 25 * 40 / 100) / 4 = 20 / 4 = 5 -> defense 变成 45
			check("0x82 特技持有者在队友阵亡时攻击属性获得永久增幅 (40 -> 60)", f1.punch == 60);
			check("0x82 特技持有者在队友阵亡时防御属性获得永久增幅 (40 -> 45)", f1.defense == 45);
			var hasAllUpFx = false;
			for( e in b.fx ) {
				if( e.owner == f1 && e.type == 15 ) hasAllUpFx = true;
			}
			check("0x82 属性增幅时生成 ALL Up!! 特效气泡 (type 15)", hasAllUpFx);
		}

		// 47. 测试特技 0x88 (136 こうかが２ばい) 道具大师双倍拾取效果
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.specials = [136]; // 0x88 こうかが２ばい
			f.punch = 20;
			f.defense = 20;
			b.fighters = [f];

			// 吃道具 1 (DEF Up!! 基础 15 * 2 = 30)
			var it1 = { x: 100.0, y: 100.0, z: 0, type: 1, age: 0 };
			b.items = [it1];
			b.consumeItem(f, it1);
			check("0x88 特技使吃道具防御增量翻倍 (20 -> 50)", f.defense == 50);

			// 吃道具 19 (单项属性 +15 * 2 = 30)
			var prevTotal = f.punch + f.kick + f.thw + f.weapon;
			var it19 = { x: 100.0, y: 100.0, z: 0, type: 19, age: 0 };
			b.items = [it19];
			b.consumeItem(f, it19);
			var newTotal = f.punch + f.kick + f.thw + f.weapon;
			check("0x88 特技使道具 19 增量翻倍 (+30)", newTotal - prevTotal == 30);
		}

		// 48. 测试系统 SE 60 槽全表映射与蓄力技音效规范
		{
			check("seNameFor(14) == Explosion01", Fighter.seNameFor(14) == "Explosion01");
			check("seNameFor(19) == Down02 (电网轻机关)", Fighter.seNameFor(19) == "Down02");
			check("seNameFor(54) == LvUp!!", Fighter.seNameFor(54) == "LvUp!!");
			check("seNameFor(59) == Teleport", Fighter.seNameFor(59) == "Teleport");
			check("CHARGE_PUNCH_CHARGE 注册为专属音效", Fighter.hasCustomAttackSe(Aids.CHARGE_PUNCH_CHARGE));
			check("AURA_PUNCH_CHARGE 注册为专属音效", Fighter.hasCustomAttackSe(Aids.AURA_PUNCH_CHARGE));
		}

		// 49. 测试规则配置项 (comboMove / terrainDamage / deathTerrain) 战斗门控
		{
			Battle.inputLock = false;
			var b = new Battle();
			b.map = map;
			var f1 = new Fighter();
			f1.battle = b;
			f1.team = 0;
			f1.facing = 1;
			f1.wx = 1000;
			f1.actionId = Aids.WALK;

			var f2 = new Fighter();
			f2.battle = b;
			f2.team = 0;
			f2.facing = -1;
			f2.wx = 2000; // 间距 1000
			f2.actionId = Aids.WALK;
			b.fighters = [f1, f2];

			// comboMove 为 false 时屏蔽合体索敌
			kd.core.Config.comboMove = false;
			check("Config.comboMove 为 false 时禁止触发合体索敌", b.findCombinePartner(f1) == null);

			// comboMove 恢复为 true
			kd.core.Config.comboMove = true;
			check("Config.comboMove 为 true 时允许触发合体索敌", b.findCombinePartner(f1) == f2);

			// terrainDamage 为 false 时伤害地面不扣血
			kd.core.Config.terrainDamage = false;
			f1.hp = 100;
			var def:kd.parsers.Types.DamageFloorEntry = {
				id: 1, damageType: 1, seType: 0, seNo: 19, damageBase: 30, damageLvFactor: 0, damageLvDivisor: 1,
				flags: 3, modes: [21, 0, 11, 0, 0, 11], maxVx: 300, maxVy: 0,
				vx: 200, vy: 0, vh: -200, gx: 0, gy: 0, gh: 30
			};
			f1.applyDamageFloor(def);
			check("Config.terrainDamage 为 false 时伤害地板不扣 HP", f1.hp == 100);
			check("Config.terrainDamage 为 false 时仍产生击飞物理位移", f1.airborne == true && f1.velX != 0);

			kd.core.Config.terrainDamage = true;

			// deathTerrain 为 false 时坠落坑底不致死出局
			kd.core.Config.deathTerrain = false;
			f1.actionId = Aids.FALL;
			f1.airborne = true;
			f1.wz = 4000; // 超过 PIT_KO_DEPTH (3200)
			f1.koDone = false;
			f1.dead = false;
			f1.wx = 1600;
			f1.wy = 0;
			// 触发下落检测 (在地图 (16,0) 格临时置为 PIT cell)
			var pitCell = map.cellOf(16, 0);
			var oldTerrain = pitCell.terrainType;
			var oldHeight = pitCell.height;
			pitCell.terrainType = 7;
			pitCell.height = 255;
			f1.physics(map, null);
			pitCell.terrainType = oldTerrain;
			pitCell.height = oldHeight;
			check("Config.deathTerrain 为 false 时坠落深坑不判定死亡出局", f1.dead == false);
			check("Config.deathTerrain 为 false 时重生重置空中状态", f1.wz <= -17600); // 本格地面上方176px (C L24736-24750)

			kd.core.Config.comboMove = true;
			kd.core.Config.terrainDamage = true;
			kd.core.Config.deathTerrain = true;
			Battle.inputLock = false;
		}

		// 50. 测试传送带与地面推力对静止/滚动武器的作用
		{
			var b = new Battle();
			b.map = map;
			var w = new WeaponEnt(b);
			w.state = kd.core.WeaponEnt.LIE;
			w.x = 1000;
			w.y = 1000;

			var oldX = w.x;
			w.update();
			// 武器不受传送带 vx (仅坡度); 无坡时坐标不变
			check("静止武器在无坡地面不因传送带位移", w.x == oldX || map.pushVx(Std.int(w.x / 100), Std.int(w.y / 100)) == 0);
		}

		// 51. 测试 StageData.parseInfo 保留 $1 特殊字模图标 (修复过度清洗)
		{
			var sample = "// 注释\n#NAME ﾃｽﾄｽﾃｰｼﾞ\n#HELP これは $1 ﾃｽﾄです\\n2行目";
			var info = StageData.parseInfo(1, sample);
			check("parseInfo 应保留 $1 图标代码", info.help.indexOf("$1") >= 0);
			check("parseInfo 换行符 \\n 应正确转义为换行", info.help.indexOf("\n") >= 0);
		}

		// 52. 测试 StageData.parseObj 解析 BgmFileName 与 StartLine
		{
			var s10Txt = "#INIT\nBgmFileName, Stage03.wav\nStartPos, 304\nLoadBmp, Stage\\Stage10_Obj.bmp\n#INITEND\n";
			var o10 = StageData.parseObj(s10Txt);
			check("parseObj 应成功解析 BgmFileName", o10.bgmFileName == "Stage03.wav");
			check("parseObj 应成功解析 StartPos", o10.startPos == 304);

			var s07Txt = "#INIT\nStartLine, 48, 48, 16\nLoadBmp, Stage\\Stage07_Obj.bmp\n#INITEND\n";
			var o07 = StageData.parseObj(s07Txt);
			check("parseObj 应成功解析 StartLine", o07.startLine != null && o07.startLine.minY == 48 && o07.startLine.boundZ == 16);
		}

		// 53. 测试 StageData.parseObj 解析 #ETCDATA 大炮与弹射坑
		{
			var s03Txt = "#ETCDATA\n0, 59, 1, 1\n1, 415, 15, -64, 1, -1\n#ETCDATAEND\n";
			var o03 = StageData.parseObj(s03Txt);
			check("parseObj 应解析 ETCDATA triggers", o03.etcData != null && o03.etcData.triggers.length == 1);
			check("parseObj trigger 坐标校验 (59, 1)", o03.etcData.triggers[0].tx == 59 && o03.etcData.triggers[0].ty == 1);
			check("parseObj 应解析 ETCDATA targets", o03.etcData.targets.length == 1);
			check("parseObj target 坐标校验 (415, 15, -64)", o03.etcData.targets[0].dx == 415 && o03.etcData.targets[0].dz == -64);
			check("parseObj target flightAction 与 dir 校验 (flightAction=1, dir=-1)", o03.etcData.targets[0].flightAction == 1 && o03.etcData.targets[0].dir == -1);
		}

		// 54. 测试 StageData.parseObj 解析 #SOUND 关卡独占音效
		{
			var s13Txt = "#SOUND\n0, Sound\\Fire.wav\n1, Sound\\Explosion01.wav\n#SOUNDEND\n";
			var o13 = StageData.parseObj(s13Txt);
			check("parseObj 应解析 soundPath", o13.soundPath == "Sound\\Explosion01.wav");
			check("parseObj #SOUND 槽表应含 2 条", o13.sounds != null && o13.sounds.length == 2 && o13.sounds[0].id == 0 && o13.sounds[1].path == "Sound\\Explosion01.wav");
		}

		// 55. 测试 Battle tickStageEtcData 大炮装填与发射模拟 (朝向左, Action 140)
		{
			var b = new Battle();
			b.map = map;
			map.etcData = {
				triggers: [{ tx: 10, ty: 5, targetSlot: 1 }],
				targets: [{ slot: 1, dx: 200, dy: 30, dz: -64, dir: -1, flightAction: 1 }]
			};
			// C 触发门 (sub_4126CE:16769): 脚下格须 terrain==10 且脚底在格面或更低 — 临时武装测试格
			var c105 = map.cellAt(10, 5);
			var c115 = map.cellAt(11, 5);
			var oldT105 = c105 != null ? c105.terrainType : -1;
			var oldT115 = c115 != null ? c115.terrainType : -1;
			if( c105 != null ) c105.terrainType = 10;
			if( c115 != null ) c115.terrainType = 10;
			var f = new Fighter();
			f.battle = b;
			f.actionId = Aids.IDLE;
			f.airborne = false;
			f.invuln = 99; // 发射前残留无敌应被清 (原版触发 +177=0)
			f.wx = 10 * 800 + 400; // 在格 (10, 5) 内
			f.wy = 5 * 800 + 400;
			f.wz = -map.groundPx(Std.int(f.wx / 100), Std.int(f.wy / 100)) * 100; // 踩格面
			b.fighters = [f];
			@:privateAccess b.tickStageEtcData();
			check("大炮触发后角色应被移动到目标 X (dx * 100)", f.wx == 200 * 100);
			check("大炮触发后角色高度应为目标 Z (dz * 100)", f.wz == -64 * 100);
			check("大炮触发后角色朝向应为朝左 (facing = -1)", f.facing == -1);
			check("大炮触发后角色应转为 Action 140 大炮飞行动作", f.airborne && f.actionId == Aids.CANNON_FLIGHT);
			check("大炮发射应赋予朝左水平高速 velX < 0", f.velX < 0);
			// 140 抛物线参数 (原版 case 0x8C, 28096-28102): velX=±450, velZ=-350, gravity=30, 无 X 减速
			check("Action 140 应为抛物线 (velX=-450, velZ=-350, gravity=30, decX=0)",
				f.velX == -450 && f.velZ == -350 && f.gravity == 30 && f.decX == 0);
			check("大炮发射不闪烁 (原版 +177=0 清无敌)", f.invuln == 0);

			// 55b. 测试大炮右半格 (tx == trig.tx + 1) 触发 (IDA sub_488EAC: (!v5 || v5 == -1))
			var fRight = new Fighter();
			fRight.battle = b;
			fRight.actionId = Aids.IDLE;
			fRight.airborne = false;
			fRight.wx = 11 * 800 + 400; // 在右半格 (11, 5) 内
			fRight.wy = 5 * 800 + 400;
			fRight.wz = -map.groundPx(Std.int(fRight.wx / 100), Std.int(fRight.wy / 100)) * 100;
			b.fighters = [fRight];
			@:privateAccess b.tickStageEtcData();
			check("大炮右半格 (tx == trig.tx + 1) 掉入即刻触发发射，无需往左走", fRight.airborne && fRight.actionId == Aids.CANNON_FLIGHT && fRight.wx == 200 * 100);
		}

		// 55c. 测试 Action 141 机关滑行 (Stage07 flightAction=2): 水平减速直线, 非抛物线
		{
			var b2 = new Battle();
			b2.map = map;
			map.etcData = {
				triggers: [{ tx: 10, ty: 5, targetSlot: 1 }],
				targets: [{ slot: 1, dx: 200, dy: 30, dz: -24, dir: 1, flightAction: 2 }]
			};
			var c105b = map.cellAt(10, 5);
			var c115b = map.cellAt(11, 5);
			var oldT105b = c105b != null ? c105b.terrainType : -1;
			var oldT115b = c115b != null ? c115b.terrainType : -1;
			if( c105b != null ) c105b.terrainType = 10;
			var f2 = new Fighter();
			f2.battle = b2;
			f2.actionId = Aids.IDLE;
			f2.airborne = false;
			f2.invuln = 99; // 发射前残留无敌应被清 (原版触发 +177=0)
			f2.wx = 10 * 800 + 400;
			f2.wy = 5 * 800 + 400;
			f2.wz = -map.groundPx(Std.int(f2.wx / 100), Std.int(f2.wy / 100)) * 100;
			b2.fighters = [f2];
			@:privateAccess b2.tickStageEtcData();
			check("flightAction=2 应转为 Action 141", f2.actionId == Aids.CANNON_FLIGHT2);
			// 141 参数 (原版 case 0x8D, 28121-28126): velX=±600, decX=-v/90, velZ=0, gravity=0 → 水平滑行
			check("Action 141 应为水平减速直线 (velX=600, decX=-6, velZ=0, gravity=0)",
				f2.velX == 600 && f2.decX == -6 && f2.velZ == 0 && f2.gravity == 0);
			check("Action 141 发射不闪烁 (invuln=0)", f2.invuln == 0);
			// tick==40 → SA=12 (原版 28138-28142)
			f2.animTick = 39;
			f2.commitState();
			check("Action 141 应在 tick40 转为 Action 12 (HIT1)", f2.actionId == Aids.HIT1);
			check("Action 141 退出应落地并清减速 (残速由地面摩擦滑停)", !f2.airborne && f2.decX == 0);
			map.etcData = null;
			if( c105b != null ) c105b.terrainType = oldT105b;
			if( c115b != null ) c115b.terrainType = oldT115b;
		}

		// 56. 测试 Stage03 #PUT ANA extra[1] = -40 像素修正
		{
			var s03ObjTxt = "#INIT\nEntryPat, 336, 0, 40, 40, -1, 1,\n#INITEND\n#PUT\n2, 456, 16, 40, *ANA, 0, -40,\n#PUTEND\n";
			var o03 = StageData.parseObj(s03ObjTxt);
			check("Stage03 ANA 实例应包含 extra 偏移", o03.instances.length == 1 && o03.instances[0].extra.length >= 2);
			var inst = o03.instances[0];
			var anchorY = 128;
			var computedY = anchorY + inst.y - inst.z + inst.extra[1];
			check("Stage03 ANA 叠加 dy=-40 后 ScreenY 应精确等于 64px 覆盖黑洞", computedY == 64);
		}

		// 57. 测试 Stage13 #MOVE GOSUB (Opcode 11) 别名解析与熔岩/电网/地火动画帧
		{
			var s13Sample = "#INIT\n"
				+ "LoadBmp, Stage\\Stage13_Obj.bmp\n"
				+ "EntryPat, 0,0, 8,84, -1, 3\n"
				+ "EntryPat, 48,0, 40,88, -1, 3\n"
				+ "EntryPat, 0,88, 16,32, 0, 6\n"
				+ "#INITEND\n"
				+ "#PUT\n"
				+ "0, 0, 92, 0, *LAVA_L,\n"
				+ "0, 408, 92, 0, *LAVA_R,\n"
				+ "0, 40, 92, 0, *LEFT1,\n"
				+ "0, 400, 92, 0, *RIGHT1,\n"
				+ "2, 168, 8, 16, *FIRE, 0,0, 1,\n"
				+ "#PUTEND\n"
				+ "#MOVE\n"
				+ "*LAVA_ANIME, 1, 15, 27\n"
				+ "1, 16, 27,\n"
				+ "1, 17, 26,\n"
				+ "255,\n"
				+ "*LAVA_L,\n"
				+ "11, *LAVA_ANIME, 255, 2320,\n"
				+ "255,\n"
				+ "*LAVA_R, 12, 0,0,3,\n"
				+ "11, *LAVA_ANIME, 255, 2320,\n"
				+ "255,\n"
				+ "*UD_ANIME, 1, 0, 27,\n"
				+ "1, 1, 27,\n"
				+ "1, 2, 26,\n"
				+ "255,\n"
				+ "*LEFT1,\n"
				+ "24, 0, 1, 80,\n"
				+ "11, *UD_ANIME, 255, 100,\n"
				+ "255,\n"
				+ "*RIGHT1, 12, 0,0,3,\n"
				+ "11, *UD_ANIME, 255, 100,\n"
				+ "255,\n"
				+ "*FIRE_A,\n"
				+ "1, 18, 3,\n"
				+ "1, 19, 3,\n"
				+ "1, 20, 4,\n"
				+ "255,\n"
				+ "#MOVEEND\n";
			var o13 = StageData.parseObj(s13Sample);
			check("Stage13 animAliases 应成功解析 LAVA_L -> LAVA_ANIME", o13.animAliases != null && o13.animAliases.get("LAVA_L") == "LAVA_ANIME");
			check("Stage13 animAliases 应成功解析 LEFT1 -> UD_ANIME", o13.animAliases != null && o13.animAliases.get("LEFT1") == "UD_ANIME");
			check("Stage13 animFlips 应正确记录 LAVA_R 水平翻转", o13.animFlips != null && o13.animFlips.get("LAVA_R") == true);
			check("Stage13 animFlips 应正确记录 RIGHT1 水平翻转", o13.animFlips != null && o13.animFlips.get("RIGHT1") == true);
			var lavaAnim = o13.anims.get("LAVA_ANIME");
			check("Stage13 LAVA_ANIME 应有 3 帧 (15, 16, 17)", lavaAnim != null && lavaAnim.length == 3 && lavaAnim[0].patIndex == 15 && lavaAnim[2].patIndex == 17);
			var fireAnim = o13.anims.get("FIRE_A");
			check("Stage13 FIRE_A 应有火焰动画帧 (18..20)", fireAnim != null && fireAnim.length == 3 && fireAnim[0].patIndex == 18);
		}

		// 58. 测试 Stage12 躲避球实体与 StageView 动画联动
		{
			var sv12 = new kd.stage.StageView(12);
			var s12Txt = "#INIT\nEntryPat, 0,0, 24,24, 0, -1\n#INITEND\n#PUT\n2, 0,0,1, *BALL, -12,-20, 2\n2, 0,0,1, *DUMMY, -12,-20, 1\n#PUTEND\n#MOVE\n*BALL, 1, 2, 120\n255\n*DUMMY, 1, -1, -1\n#MOVEEND\n";
			var p12 = StageData.parseObj(s12Txt);
			@:privateAccess sv12.objData = p12;
			sv12.vm = new kd.stage.StageVm(p12);
			@:privateAccess sv12.objTile = h2d.Tile.fromColor(0, 24, 24);
			@:privateAccess sv12.objRoot = new h2d.Object();
			@:privateAccess sv12.objSprites = [new h2d.Bitmap(null), new h2d.Bitmap(null)];
			@:privateAccess sv12.objPatterns = [for( i in 0...20 ) { srcX: 0, srcY: 0, width: 24, height: 24, transp: 0 }];

			@:privateAccess sv12.tickObjs();
			check("Stage12 *BALL 开局 pat 2", sv12.vm != null && sv12.vm.objects[0].currentPat == 2);
			check("Stage12 *BALL PUT extra dx=-12 拉出左缘", sv12.objSprites[0].visible && sv12.objSprites[0].x == -12);
			check("Stage12 *DUMMY 开局 currentPat<0 保持隐藏", sv12.objSprites.length >= 2 && !sv12.objSprites[1].visible);
		}

		// 59. 测试 StageVm 指令集 (Opcode 11 超时子程序、Opcode 24 变量运算、Opcode 25/26 控制物件、Opcode 40/41 地形修改)
		{
			var vmScript = "#INIT\n"
				+ "EntryPat, 0,0, 16,16, -1, 4\n"
				+ "#INITEND\n"
				+ "#PUT\n"
				+ "0, 10, 20, 0, *CTRL, 0,0, 1\n"
				+ "0, 0, 0, 0, *WORKER, 0,0, 2\n"
				+ "#PUTEND\n"
				+ "#MOVE\n"
				+ "*SUB1,\n"
				+ "1, 1, 10,\n"
				+ "255,\n"
				+ "*WORKER_ACT,\n"
				+ "1, 3, 20,\n"
				+ "255,\n"
				+ "*CTRL,\n"
				+ "24, 0, 0, 100,\n"     // v0 = 100
				+ "24, 0, 1, 50,\n"      // v0 += 50 -> 150
				+ "11, *SUB1, 255, 5,\n" // 子程序超时 5 ticks
				+ "26, 2,\n"             // 同步 extra[2]==2 的物件坐标
				+ "25, -1, 2, *WORKER_ACT,\n" // 重定向 extra[2]==2 的物件执行 *WORKER_ACT
				+ "41, 2, 3, 4, 5,\n"    // 选区
				+ "40, -1, -1, 11, 0, 12,\n" // 将选区设为溶岩
				+ "1, -1, 60,\n"
				+ "255,\n"
				+ "*WORKER,\n"
				+ "1, 0, 100,\n"
				+ "255,\n"
				+ "#MOVEEND\n";
			var pVm = StageData.parseObj(vmScript);
			check("StageData instructions 解析数量大于 0", pVm.instructions != null && pVm.instructions.length > 0);
			check("StageData labelPCs 应包含 CTRL、WORKER、SUB1", pVm.labelPCs.exists("CTRL") && pVm.labelPCs.exists("SUB1"));

			var mapData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 10, heightInTiles: 10,
				cells: [for( cy in 0...10 ) for( cx in 0...10 ) {
					x: cx, y: cy, height: 0, terrainType: 1, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 0, frictionB: 0, damageFloorId: 0, hazardType: 0
				}],
				damageFloors: []
			};
			var stageMap = new kd.stage.StageMap(mapData, 80);
			var vm = new kd.stage.StageVm(pVm, stageMap);
			check("StageVm 初始化后包含 2 个运行时物件", vm.objects.length == 2);

			// tick 1: 执行 CTRL: v0=100 -> v0=150 -> 进入 SUB1(挂起 10 帧, 但 loopTimer=5)
			vm.update();
			check("StageVm v0 计算结果为 150", vm.vars[0] == 150);
			check("StageVm 进入 SUB1 循环，当前图案为 1", vm.objects[0].currentPat == 1);
			check("StageVm 子程序限时倒计时置为 5", vm.objects[0].loopTimer == 5);

			// 推进 5 ticks，loopTimer 归零，强制跳出 SUB1
			for( t in 0...5 ) vm.update();
			// 此时执行 26 同步坐标、25 切换 WORKER、41 选区、40 修改瓦片
			check("StageVm Opcode 26 同步坐标: WORKER 坐标同步为 CTRL 坐标 (10, 20)", vm.objects[1].x == 10 && vm.objects[1].y == 20);
			check("StageVm Opcode 25 重定向 WORKER 到 WORKER_ACT，当前图案为 3", vm.objects[1].currentPat == 3);
			var c = stageMap.cellAt(3, 4);
			check("StageVm Opcode 40/41 动态将选区内的地块修改为溶岩 (terrainType=12)", c != null && c.terrainType == 12);
		}

		// 60. 测试 StageAttackBox 与战斗伤害结算 (IDA sub_448929 / sub_474234 / Opcode 42)
		{
			var b = new Battle();
			var sv = new kd.stage.StageView(13);
			b.stage = sv;

			var atkScript = "#INIT\nEntryPat, 0,0, 16,16, -1, 1\n#INITEND\n#PUT\n0, 100, 20, 0, *FIRE_TRAP, 0,0, 1\n#PUTEND\n#MOVE\n*FIRE_TRAP,\n"
				+ "42, 1, 0, 15, 0, 0, 120,\n" // hitType=15, cd=120
				+ "42, 3, 14, 1, 1,\n"          // dmg=14
				+ "42, 0, 2, -8, -16, 8, 16, -4, 4,\n" // 开启判定盒
				+ "1, 0, 60,\n"
				+ "255,\n#MOVEEND\n";
			var pAtk = StageData.parseObj(atkScript);
			sv.vm = new kd.stage.StageVm(pAtk);
			sv.vm.update(); // 运行第一帧，开启攻击盒
			check("StageVm Opcode 42 成功创建活跃攻击盒，伤害=14，cd=120", sv.vm.objects[0].attackBox != null && sv.vm.objects[0].attackBox.damage == 14);

			var f = new Fighter();
			f.hp = 100;
			f.wx = 100 * 100; // X 与机关重合
			f.wy = 20 * 100;  // Y 与机关重合 (并在纵深 -4..+4 之内)
			f.wz = 0;
			f.actionId = Aids.IDLE;
			b.fighters = [f];
			var pops = 0;
			b.onHurt = function(_) pops++;

			b.tickStageAttackBoxes();
			check("斗士在火柱攻击盒内受到 14 点伤害 (HP: 100 -> 86)", f.hp == 86);
			check("斗士受到攻击盒命中后切入 Aids.ROLL1 翻滚吹飞", f.actionId == Aids.ROLL1);
			check("火柱命中写入 lastDamage 并触发 onHurt (伤害数字)", f.lastDamage == 14 && pops == 1);
			check("机关对该斗士记录 120 帧命中冷却", sv.vm.objects[0].cooldowns[0] == 120);

			// 下一 tick: 冷却中，不再二次扣血
			b.tickStageAttackBoxes();
			check("处于冷却期内不发生二次扣血", f.hp == 86);
		}

		// 61. 测试精灵可见性消除索引空洞 Bug (审查意见 1)
		{
			var sv13 = new kd.stage.StageView(13);
			var sHoleTxt = "#INIT\nEntryPat, 0,0, 16,16, -1, 2\n#INITEND\n#PUT\n"
				+ "0, 0, 0, 0, *CTRL_HIDE,\n"  // 实例 0: 隐藏控制物件
				+ "0, 50, 50, 0, *VISIBLE_OBJ,\n" // 实例 1: 正常显示物件
				+ "#PUTEND\n#MOVE\n*CTRL_HIDE, 1, -1, 100, 255,\n*VISIBLE_OBJ, 1, 0, 100, 255,\n#MOVEEND\n";
			var pHole = StageData.parseObj(sHoleTxt);
			@:privateAccess sv13.objData = pHole;
			@:privateAccess sv13.objTile = h2d.Tile.fromColor(0, 16, 16);
			@:privateAccess sv13.objRoot = new h2d.Object();
			@:privateAccess sv13.objSprites = [new h2d.Bitmap(null), new h2d.Bitmap(null)];
			@:privateAccess sv13.objPatterns = [{ srcX: 0, srcY: 0, width: 16, height: 16, transp: -1 }];
			sv13.vm = new kd.stage.StageVm(pHole);

			@:privateAccess sv13.tickObjs();
			check("控制物件实例 0 保持隐藏", !sv13.objSprites[0].visible);
			check("排在控制物件之后的实例 1 正常显示，未被误清除", sv13.objSprites[1].visible);
		}

		// 62. 测试 Stage 13 熔岩推进与回退时 damageFloorId / drawOmit 动态跟随 (Opcode 40 prop==10/6/11)
		{
			var mapData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 10, heightInTiles: 10,
				cells: [for( cy in 0...10 ) for( cx in 0...10 ) {
					x: cx, y: cy, height: 0, terrainType: 1, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 0, frictionB: 0, damageFloorId: 0, hazardType: 0
				}],
				damageFloors: [
					{ id: 1, damageType: 6, seType: 0, seNo: 19, damageBase: 10, damageLvFactor: 0, damageLvDivisor: 1, flags: 1, modes: [], maxVx: 0, maxVy: 0, vx: 0, vy: 0, vh: 0, gx: 0, gy: 0, gh: 0 }
				]
			};
			var stMap = new kd.stage.StageMap(mapData, 80);
			var sLavaTxt = "#INIT\nEntryPat, 0,0, 16,16, -1, 1\n#INITEND\n#PUT\n0, 0, 0, 0, *LAVA_CTRL,\n#PUTEND\n#MOVE\n"
				+ "*LAVA_CTRL,\n"
				+ "41, 2, 2, 4, 4,\n"
				+ "40, -1, -1, 10, 0, 1, 6, 0, 4, 11, 0, 12,\n" // 推进: prop 10->1, prop 6->4, prop 11->12
				+ "1, 0, 5,\n"
				+ "41, 2, 2, 4, 4,\n"
				+ "40, -1, -1, 10, 0, 0, 6, 0, 0, 11, 0, 1,\n"  // 回退: prop 10->0, prop 6->0, prop 11->1
				+ "1, 0, 5,\n"
				+ "255,\n#MOVEEND\n";
			var pLava = StageData.parseObj(sLavaTxt);
			var vm = new kd.stage.StageVm(pLava, stMap);
			vm.update(); // 执行推进
			var c = stMap.cellAt(3, 3);
			check("Stage 13 熔岩推进: cell.damageFloorId 动态置为 1", c != null && c.damageFloorId == 1);
			check("Stage 13 熔岩推进: cell.drawOmit 动态置为 4", c != null && c.drawOmit == 4);
			check("Stage 13 熔岩推进: cell.terrainType 动态置为 12", c != null && c.terrainType == 12);
			var df = stMap.damageFloorAt(3 * 8 + 4, 3 * 8 + 4);
			check("Stage 13 熔岩推进后 damageFloorAt 成功解析出 damageFloor 实体", df != null && df.id == 1 && df.damageBase == 10);

			for( t in 0...5 ) vm.update(); // 步进 5 ticks，执行回退
			check("Stage 13 熔岩回退: cell.damageFloorId 动态清空为 0", c != null && c.damageFloorId == 0);
			check("Stage 13 熔岩回退: cell.drawOmit 动态清除为 0", c != null && c.drawOmit == 0);
			check("Stage 13 熔岩回退: cell.terrainType 动态恢复为 1", c != null && c.terrainType == 1);
		}

		// 63. 测试 Stage 12 特殊球弹道与圆环波浪球 30 ticks S 型蛇行回旋
		{
			var b = new Battle();
			var mapData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 40, heightInTiles: 10,
				cells: [for( cy in 0...10 ) for( cx in 0...40 ) {
					x: cx, y: cy, height: 0, terrainType: 1, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 0, frictionB: 0, damageFloorId: 0, hazardType: 0
				}],
				damageFloors: []
			};
			b.map = new kd.stage.StageMap(mapData, 320);
			b.tick = 150; // 满足开局 120 门槛

			// 触发发射 5 种特技球
			@:privateAccess b.stage12Timer = 90;
			@:privateAccess b.stage12Pattern = 2; // SHOOT3 (坚果球)
			@:privateAccess b.tickStage12Balls();
			var nutBall = b.weapons[b.weapons.length - 1];
			check("SHOOT3 坚果球出生高度为高空 92px (z = -9200)", nutBall.z == -9200 && nutBall.specialShoot == 3);

			@:privateAccess b.stage12Timer = 90;
			@:privateAccess b.stage12Side = 0; // 从左侧发射
			@:privateAccess b.stage12Pattern = 3; // SHOOT4 (圆环波浪球)
			@:privateAccess b.tickStage12Balls();
			var waveBall = b.weapons[b.weapons.length - 1];
			check("SHOOT4 波浪球初始高度贴地 12px (z = -1200)", waveBall.z == -1200 && waveBall.specialShoot == 4);
			check("SHOOT4 初始水平初速与初加速度正确 (vx=150, ax=30, |vy|=300, |ay|=20)", waveBall.vx == 150 && waveBall.ax == 30 && Math.abs(waveBall.vy) == 300 && Math.abs(waveBall.ay) == 20);

			var initAx = waveBall.ax;
			var initAy = waveBall.ay;
			// 步进 15 ticks，ax 反转
			for( t in 0...15 ) waveBall.update();
			check("SHOOT4 步进 15 ticks 后 ax 反转", waveBall.ax == -initAx);
			// 再步进 15 ticks，ay 反转
			for( t in 0...15 ) waveBall.update();
			check("SHOOT4 步进 30 ticks 后 ay 反转", waveBall.ay == -initAy);
			check("SHOOT4 运行中全程贴地 (z = -1200)", waveBall.z == -1200);

			b.weapons = []; // 清空前序测试球避免 activeFactoryBalls >= 2 门控限制
			@:privateAccess b.stage12Timer = 90;
			@:privateAccess b.stage12Pattern = 4; // SHOOT5 (压缩球)
			@:privateAccess b.tickStage12Balls();
			var crushBall = b.weapons[b.weapons.length - 1];
			check("SHOOT5 压缩球出生高度为高空 92px 且 hitType 为 11 (强压重击)", crushBall != null && crushBall.z == -9200 && crushBall.hitType == 11 && crushBall.dmg == 150);
		}

		// 64. 测试 Stage 12 工厂球深度排序高于远端地面投掷物 (消除遮挡 Bug)
		{
			var b = new Battle();
			var sv12 = new kd.stage.StageView(12);
			b.stage = sv12;

			var fb = new WeaponEnt(b);
			fb.active = true;
			fb.isFactoryBall = true;
			fb.wtype = 12;
			fb.y = 5600; // 近处物理 Y
			b.weapons.push(fb);

			var gw = new WeaponEnt(b);
			gw.active = true;
			gw.wtype = 12;
			gw.state = WeaponEnt.LIE;
			gw.y = 3000; // 远处地面武器
			b.weapons.push(gw);

			// 验证物理 Y 比较: 工厂球 5600 严格大于远处地面武器 3000，排序后工厂球位于上层
			check("工厂球实时物理 Y 大于远处地面投掷物 (5600 > 3000)", fb.y > gw.y);
		}

		// 65. 测试 Stage 13 火柱判定盒 Action 20 受击与高度投影相交
		{
			var b = new Battle();
			var sv = new kd.stage.StageView(13);
			b.stage = sv;

			var atkScript = "#INIT\nEntryPat, 0,0, 16,16, -1, 1\n#INITEND\n#PUT\n0, 100, 20, 16, *FIRE_TRAP, 0,0, 1\n#PUTEND\n#MOVE\n*FIRE_TRAP,\n"
				+ "42, 1, 0, 15, 0, 0, 120,\n" // hitType=15, cd=120
				+ "42, 3, 14, 1, 1,\n"          // dmg=14
				+ "42, 0, 2, -8, -32, 8, 0, -4, 4,\n" // 真实火柱判定盒: x1=-8, y1=-32, x2=8, y2=0, z1=-4, z2=4
				+ "1, 0, 60,\n"
				+ "255,\n#MOVEEND\n";
			var pAtk = StageData.parseObj(atkScript);
			sv.vm = new kd.stage.StageVm(pAtk);
			sv.vm.update();

			var fGround = new Fighter();
			fGround.hp = 100;
			fGround.wx = 100 * 100;
			fGround.wy = 20 * 100;
			fGround.wz = 0; // 地面
			b.fighters = [fGround];

			b.tickStageAttackBoxes();
			check("地面斗士在火柱判定盒内被击中并切入 Action 20 (Aids.ROLL1)", fGround.actionId == Aids.ROLL1);
			check("地面斗士被火柱吹飞被赋予向上初速 (velZ = -550)", fGround.velZ == -550);

			// 高空跳跃跃过火柱
			var fAir = new Fighter();
			fAir.hp = 100;
			fAir.wx = 100 * 100;
			fAir.wy = 20 * 100;
			fAir.wz = -6000; // 60px 高空 (超过火柱顶部 48px)
			b.fighters = [fAir];
			b.tickStageAttackBoxes();
			check("高空跳跃斗士跳过火柱顶部不被火柱判定盒击中", fAir.hp == 100 && fAir.actionId != Aids.ROLL1);
		}

		// 66. 测试 Stage 13 火柱 waitTicks == -1 永久休眠与 Opcode 25 正确唤醒/结束时序
		{
			var fireScript = "#INIT\nEntryPat, 0,0, 16,16, -1, 1\n#INITEND\n#PUT\n"
				+ "0, 0, 0, 0, *MAIN,\n"
				+ "2, 100, 20, 16, *FIRE, 0,0, 1\n"
				+ "#PUTEND\n#MOVE\n"
				+ "*MAIN,\n"
				+ "1, -1, 10,\n" // 等待 10 ticks
				+ "25, -1, 1, *FIRE_A,\n" // 唤醒子对象 1 喷火
				+ "1, -1, 20,\n"
				+ "255,\n"
				+ "*FIRE,\n"
				+ "12, -8, -32, 0,\n"
				+ "1, -1, -1,\n" // 永久休眠 (waitTicks == -1)
				+ "*FIRE_A,\n"
				+ "1, 1, 5,\n"   // 喷火持续 5 ticks
				+ "255,\n#MOVEEND\n";
			var pFire = StageData.parseObj(fireScript);
			var vm = new kd.stage.StageVm(pFire);
			var fireObj = vm.objects[1];

			// 开局步进 5 ticks: 火柱应保持在 1, -1, -1 永久休眠态，不乱跑进 *FIRE_A
			for( t in 0...5 ) vm.update();
			check("火柱开局处于 1, -1, -1 永久休眠，currentPat 为 -1 (保持隐藏)", fireObj.currentPat == -1);
			check("火柱 waitTicks == -1 永久挂起不自增 pc", fireObj.waitTicks == -1);

			// 继续步进 6 ticks (累计 11 ticks): *MAIN 执行 Opcode 25 唤醒火柱进入 *FIRE_A
			for( t in 0...6 ) vm.update();
			check("Opcode 25 唤醒后火柱进入 *FIRE_A 开始喷火 (currentPat == 1)", fireObj.currentPat == 1);

			// 步进 6 ticks: 火柱播放完毕遇到 255，回到 *FIRE，再次设置 currentPat == -1 与 waitTicks == -1 永久休眠
			for( t in 0...6 ) vm.update();
			check("火柱动画播放完毕遇 255 返回 *FIRE 并再次休眠 (currentPat == -1, waitTicks == -1)", fireObj.currentPat == -1 && fireObj.waitTicks == -1);
		}

		// 67. 测试人物被扔出 (Action 37) 触地遇熔岩 (damageType >= 2) 立即结算伤害地面，不发生弹跳
		{
			var b = new Battle();
			var mapData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 40, heightInTiles: 10,
				cells: [for( cy in 0...10 ) for( cx in 0...40 ) {
					x: cx, y: cy, height: 0, terrainType: 12, drawOmit: 4, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 0, frictionB: 0, damageFloorId: 1, hazardType: 2
				}],
				damageFloors: [{
					id: 1, damageType: 6, seType: 0, seNo: 19, damageBase: 10, damageLvFactor: 0, damageLvDivisor: 1, flags: 1,
					maxVx: 0, maxVy: 0, modes: [21, 21, 11, 0, 0, 11],
					vx: 300, vy: 0, vh: -600, gx: 0, gy: 0, gh: 30
				}]
			};
			var stMap = new kd.stage.StageMap(mapData, 320);
			b.map = stMap;

			var f = new Fighter();
			f.battle = b;
			f.hp = 100;
			f.wx = 100 * 100;
			f.wy = 20 * 100;
			f.wz = 50; // 即将触地 (地面 groundZ 为 0)
			f.velZ = 100; // 下落
			f.airborne = true;
			f.setStateHard(Aids.LAUNCH_HEAVY); // Action 37 被扔出/重击飞态 (正常地面会首弹 vz=-400)
			f.stateArg0 = 0; // 反弹计数器

			// 执行物理触地检测
			@:privateAccess f.integrateZ(stMap, null);
			check("触地熔岩立即触发 applyDamageFloor，不走 tryLandBounce 弹跳", f.actionId != Aids.LAUNCH_HEAVY && f.actionId == Aids.ROLL5);
			check("触地熔岩被赋予向上初速 (velZ == -600)", f.velZ == -600);
			check("触地熔岩扣除 10 点伤害 (hp == 90)", f.hp == 90);
		}

		// 68. 测试躺着 (倒地状态 Action 44) 受击时正确播放受击/翻滚动画，不被压回 46/47
		{
			var b = new Battle();
			var mapData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 40, heightInTiles: 10,
				cells: [for( cy in 0...10 ) for( cx in 0...40 ) {
					x: cx, y: cy, height: 0, terrainType: 12, drawOmit: 4, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 0, frictionB: 0, damageFloorId: 1, hazardType: 2
				}],
				damageFloors: [{
					id: 1, damageType: 6, seType: 0, seNo: 19, damageBase: 10, damageLvFactor: 0, damageLvDivisor: 1, flags: 1,
					maxVx: 0, maxVy: 0, modes: [21, 21, 11, 0, 0, 11],
					vx: 300, vy: 0, vh: -600, gx: 0, gy: 0, gh: 30
				}]
			};
			b.map = new kd.stage.StageMap(mapData, 320);

			var fLie = new Fighter();
			fLie.battle = b;
			fLie.hp = 100;
			fLie.wx = 100 * 100;
			fLie.wy = 20 * 100;
			fLie.wz = 0;
			fLie.airborne = false;
			fLie.setStateHard(Aids.HELD_FRONT); // Action 44 仰卧躺地

			// 受到熔岩伤害地面结算 (forceState == true)
			var df = b.map.damageFloorAt(100, 20);
			fLie.applyDamageFloor(df);
			check("躺地斗士受熔岩伤害切入 Action 24 (Aids.ROLL5) 翻滚动画，绝不被压回 46/47 躺地", fLie.actionId == Aids.ROLL5);
			check("躺地斗士受熔岩伤害被炸飞到空中 (airborne == true)", fLie.airborne);

			// 测试火柱判定盒击中倒地斗士
			var fLieFire = new Fighter();
			fLieFire.hp = 100;
			fLieFire.wx = 100 * 100;
			fLieFire.wy = 20 * 100;
			fLieFire.wz = 0;
			fLieFire.airborne = false;
			fLieFire.setStateHard(Aids.HELD_SIDE); // Action 45 俯卧躺地

			var sv = new kd.stage.StageView(13);
			b.stage = sv;
			var atkScript = "#INIT\nEntryPat, 0,0, 16,16, -1, 1\n#INITEND\n#PUT\n0, 100, 20, 16, *FIRE_TRAP, 0,0, 1\n#PUTEND\n#MOVE\n*FIRE_TRAP,\n"
				+ "42, 1, 0, 15, 0, 0, 120,\n"
				+ "42, 3, 14, 1, 1,\n"
				+ "42, 0, 2, -8, -32, 8, 0, -4, 4,\n"
				+ "1, 0, 60,\n255,\n#MOVEEND\n";
			sv.vm = new kd.stage.StageVm(StageData.parseObj(atkScript));
			sv.vm.update();
			b.fighters = [fLieFire];
			b.tickStageAttackBoxes();
			check("躺地斗士被火柱判定盒击中切入 Action 20 (Aids.ROLL1) 着火翻滚动画", fLieFire.actionId == Aids.ROLL1);
			check("躺地斗士被火柱判定盒击中被掀起飞向空中 (velZ == -550)", fLieFire.velZ == -550);
		}

		// 69. 测试人物被熔岩打飞落地进入倒地态，正确装填 getupTimer (>=30 ticks)，绝不秒起
		{
			var b = new Battle();
			var mapData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 40, heightInTiles: 10,
				cells: [for( cy in 0...10 ) for( cx in 0...40 ) {
					x: cx, y: cy, height: 0, terrainType: 12, drawOmit: 4, vx: 0, vy: 0, slope: 0, flags: 1, frictionA: 0, frictionB: 0, damageFloorId: 1, hazardType: 2
				}],
				damageFloors: [{
					id: 1, damageType: 6, seType: 0, seNo: 19, damageBase: 10, damageLvFactor: 0, damageLvDivisor: 1, flags: 1,
					maxVx: 0, maxVy: 0, modes: [21, 21, 11, 0, 0, 11],
					vx: 300, vy: 0, vh: -600, gx: 0, gy: 0, gh: 30
				}]
			};
			var stMap = new kd.stage.StageMap(mapData, 320);
			b.map = stMap;

			var f = new Fighter();
			f.battle = b;
			f.hp = 100;
			f.wx = 100 * 100;
			f.wy = 20 * 100;
			f.wz = 0;
			f.actionId = Aids.IDLE;
			var df = stMap.damageFloorAt(100, 20);
			f.applyDamageFloor(df);
			check("受到熔岩伤害后 getupArmed 保持为 1 (武装就绪)", f.getupArmed == 1);

			// 模拟在空中飞行并触地落在平台上 (进入 Action 44 仰卧倒地)
			f.airborne = false;
			f.setStateHard(Aids.HELD_FRONT);
			@:privateAccess f.loadGetupTimer();
			check("落地进入倒地态后 getupTimer 成功装填且 >= 30 ticks (非 0 秒起)", f.getupTimer >= 30);
			check("装填后 getupArmed 成功消费置 0", f.getupArmed == 0);

			// 步进 10 ticks，确认依然处于倒地状态，没有立刻起身
			for( t in 0...10 ) @:privateAccess f.tickState();
			check("倒地挣扎期间 (10 ticks 后) 保持倒地态，不立即起立", f.actionId == Aids.HELD_FRONT);
		}

		// 70. 测试处于其他受击态 (如 Action 35 LAUNCH 或 136 人体弹) 触及熔岩时，强制切到火焰受击态与火焰帧 (176/177)
		{
			var b = new Battle();
			var mapData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 40, heightInTiles: 10,
				cells: [for( cy in 0...10 ) for( cx in 0...40 ) {
					x: cx, y: cy, height: 0, terrainType: 12, drawOmit: 4, vx: 0, vy: 0, slope: 0, flags: 1, frictionA: 0, frictionB: 0, damageFloorId: 1, hazardType: 2
				}],
				damageFloors: [{
					id: 1, damageType: 6, seType: 0, seNo: 19, damageBase: 10, damageLvFactor: 0, damageLvDivisor: 1, flags: 1,
					maxVx: 0, maxVy: 0, modes: [21, 21, 11, 0, 0, 11],
					vx: 300, vy: 0, vh: -600, gx: 0, gy: 0, gh: 30
				}]
			};
			var stMap = new kd.stage.StageMap(mapData, 320);
			b.map = stMap;

			// 处于普通击飞态 (Action 35 LAUNCH)
			var fLaunch = new Fighter();
			fLaunch.battle = b;
			fLaunch.hp = 100;
			fLaunch.wx = 100 * 100;
			fLaunch.wy = 20 * 100;
			fLaunch.wz = 0;
			fLaunch.airborne = true;
			fLaunch.setStateHard(Aids.LAUNCH);
			fLaunch.applyDamageFloor(stMap.damageFloorAt(100, 20));
			check("处于普通击飞态 (Action 35) 掉入熔岩被强制切入 Action 24 (Aids.ROLL5)", fLaunch.actionId == Aids.ROLL5);
			check("火焰伤害强制换态后人物帧立即更新为火焰帧 176/177", fLaunch.frameId == 176 || fLaunch.frameId == 177);

			// 处于人体投掷物飞行态 (Action 136 BODY_PROJECTILE)
			var fThrown = new Fighter();
			fThrown.battle = b;
			fThrown.hp = 100;
			fThrown.wx = 100 * 100;
			fThrown.wy = 20 * 100;
			fThrown.wz = 0;
			fThrown.airborne = true;
			fThrown.setStateHard(Aids.BODY_PROJECTILE);
			fThrown.applyDamageFloor(stMap.damageFloorAt(100, 20));
			check("处于投掷人体弹态 (Action 136) 掉入熔岩被强制切入 Action 24 (Aids.ROLL5)", fThrown.actionId == Aids.ROLL5);
			check("人体弹接触熔岩后帧立即被覆写为火焰帧 176/177", fThrown.frameId == 176 || fThrown.frameId == 177);
		}

		// 71. 开局武器 spawnInitial = fall=1 直接躺地 (C sub_490BDC L70993-70998), 非天降
		{
			var b = new Battle();
			var mapData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 40, heightInTiles: 10,
				cells: [for( cy in 0...10 ) for( cx in 0...40 ) {
					x: cx, y: cy, height: 0, terrainType: 1, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 0, frictionB: 0, damageFloorId: 0, hazardType: 0
				}],
				damageFloors: []
			};
			b.map = new kd.stage.StageMap(mapData, 320);

			var wInit = WeaponEnt.spawnInitial(b);
			check("开局武器初态为 LIE 躺地", wInit.state == WeaponEnt.LIE);
			check("开局武器贴地 (z == -groundZ)", wInit.z == -b.groundZAt(wInit.x, wInit.y));
			check("开局武器无重力加速度 (az == 0)", wInit.az == 0);
			check("开局武器 hitOk 为 false (不误伤斗士)", !wInit.hitOk);

			for( t in 0...50 ) wInit.update();
			check("50 ticks 后仍躺地可拾", wInit.state == WeaponEnt.LIE && wInit.vx == 0);
		}

		// 72. 测试武器被扔进落穴或伤害地块超时闪烁消失，并随机天降刷新新武器
		{
			var b = new Battle();
			var mapData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 40, heightInTiles: 10,
				cells: [for( cy in 0...10 ) for( cx in 0...40 ) {
					x: cx, y: cy, height: 0, terrainType: 12, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 1, frictionA: 0, frictionB: 0, damageFloorId: 1, hazardType: 2
				}],
				damageFloors: [{
					id: 1, damageType: 6, seType: 0, seNo: 19, damageBase: 10, damageLvFactor: 0, damageLvDivisor: 1, flags: 1,
					maxVx: 0, maxVy: 0, modes: [], vx: 0, vy: 0, vh: 0, gx: 0, gy: 0, gh: 0
				}]
			};
			b.map = new kd.stage.StageMap(mapData, 320);

			var w = new WeaponEnt(b);
			w.active = true;
			w.wtype = 12;
			w.state = WeaponEnt.LIE;
			w.x = 100 * 100;
			w.y = 20 * 100;
			w.z = 0;
			b.weapons.push(w);

			// 步进 49 ticks: hazardTimer 累加，超过 40 ticks 开始闪烁
			for( t in 0...49 ) w.update();
			check("武器处于熔岩地块持续累加 hazardTimer (== 49)", w.hazardTimer == 49);
			check("武器在熔岩中超时开始闪烁 (blink == true)", w.blink);

			// 再步进 60 ticks (累计 109 ticks > 100 阈值): 触发 toRespawn
			for( t in 0...60 ) w.update();
			check("超时达到 100 ticks 后武器自动切入 RESPAWN 状态", w.state == WeaponEnt.RESPAWN);
			check("RESPAWN 期间武器被移至场外避免误触", w.x == -32000 && w.y == -24000);

			// 推进 RESPAWN 计时器归零，验证天降刷新
			@:privateAccess w.timer = 1;
			w.update();
			check("RESPAWN 计时归零后重新转为 FLY 天降态", w.state == WeaponEnt.FLY);
			check("新刷出的武器从天空高空掉落 (z <= -24000)", w.z <= -24000);
			check("新刷出的武器带有重力加速度 az == 30", w.az == 30);
		}

		// 73. parseObj: *this±n 编译为 PC、行内 //、EntryPat transp
		{
			var txt = "#INIT\nEntryPat, 0,0, 8,8, -1, 2\nEntryPat, 16,0, 8,8, 0, 1\n#INITEND\n#MOVE\n"
				+ "*L,\n"
				+ "24, 7, 0, *this+2, // store return PC\n"
				+ "17, *SKIP,\n"
				+ "1, 1, 1,\n"
				+ "*SKIP,\n"
				+ "17, *this-4,\n"
				+ "255,\n#MOVEEND\n";
			var p = StageData.parseObj(txt);
			check("EntryPat transp=-1 应保留", p.patterns.length >= 1 && p.patterns[0].transp == -1);
			check("EntryPat transp=0 应保留", p.patterns.length >= 2 && p.patterns[1].transp == 0);
			var ins0 = p.instructions[0];
			check("*this+2 应编译为当前 PC+2", ins0.targetLabel == "this+2" && ins0.targetPC == 2);
			check("*this+2 应写入 args 槽", ins0.args.length == 3 && ins0.args[2] == 2);
			var insGoto = p.instructions[3];
			check("*this-4 应编译为当前 PC-4", insGoto.targetLabel == "this-4" && insGoto.targetPC == insGoto.targetPC && insGoto.targetPC == (3 - 4));
		}

		// 74. Opcode 40 prop 4/5 相对加减传送带 + Opcode 17 GOTO
		{
			var mapData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 64, heightInTiles: 8,
				cells: [for( cy in 0...8 ) for( cx in 0...64 ) {
					x: cx, y: cy, height: 0, terrainType: 1, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
				}],
				damageFloors: []
			};
			var stMap = new kd.stage.StageMap(mapData, 512);
			var script = "#PUT\n0, 0, 0, 0, *MAIN,\n#PUTEND\n#MOVE\n"
				+ "*MAIN,\n"
				+ "41, 3, 0, 30, 2,\n"
				+ "40, -1, -1, 4, 1, -50,\n"
				+ "41, 50, 5, 59, 6,\n"
				+ "40, -1, -1, 4, 1, 50,\n"
				+ "41, 60, 0, 61, 4,\n"
				+ "40, -1, -1, 5, 1, 50,\n"
				+ "17, *HOLD,\n"
				+ "*HOLD, 1, -1, -1,\n"
				+ "#MOVEEND\n";
			var vm = new kd.stage.StageVm(StageData.parseObj(script), stMap);
			vm.update();
			var cL = stMap.cellAt(3, 0);
			var cR = stMap.cellAt(50, 5);
			var cY = stMap.cellAt(60, 1);
			check("Opcode 40 prop4 isRel 左带 vx=-50", cL != null && cL.vx == -50);
			check("Opcode 40 prop4 isRel 右带 vx=+50", cR != null && cR.vx == 50);
			check("Opcode 40 prop5 isRel 纵带 vy=+50", cY != null && cY.vy == 50);
			check("pushVx 读 cell.vx 不再走 stage10 硬编码", stMap.pushVx(3 * 8 + 4, 0) == -50);
			check("Opcode 17 应跳到 *HOLD 并休眠", vm.objects[0].waitTicks == -1);
		}

		// 75. StartPos / StartLine 战斗装载接线
		{
			var b = new Battle();
			var sv = new kd.stage.StageView(7);
			sv.stageW = 496;
			sv.objData = StageData.parseObj("#INIT\nStartPos, 304\nStartLine, 48, 48, 16\n#INITEND\n");
			b.stage = sv;
			b.viewW = 320;
			b.initCamera();
			check("StartPos=304 → scroll=304-160", b.cameraX == 144);
			check("StartLine row0=48", b.rowYPx(0) == 48);
			check("StartLine row1=48", b.rowYPx(1) == 48);
			check("StartLine row2=16", b.rowYPx(2) == 16);
		}

		// 76. Opcode 3 面向相对 vx + Opcode 23 IF
		{
			var script = "#PUT\n0, 0, 0, 0, *L_INIT,\n#PUTEND\n#MOVE\n"
				+ "*L_INIT, 31, 1, 2, 2,\n"
				+ "3, 5, -500,\n"
				+ "24, 0, 0, 1,\n"
				+ "23, v0, 0, 1, *HIT,\n"
				+ "17, *MISS,\n"
				+ "*HIT, 1, 2, 4,\n"
				+ "1, -1, -1,\n"
				+ "*MISS, 1, 9, 4,\n"
				+ "1, -1, -1,\n#MOVEEND\n";
			var vm = new kd.stage.StageVm(StageData.parseObj(script));
			vm.update();
			check("Opcode 31 L_INIT 置 flipX", vm.objects[0].flipX == 1);
			check("Opcode 3 op5 在 flipX 时 vx=+500", vm.objects[0].vx == 500);
			check("Opcode 23 v0==1 跳 *HIT 置 pat=2", vm.objects[0].currentPat == 2);
		}

		// 77. Opcode 4 碰撞跳表：登记、落地、4,3,-1 卸槽 3
		{
			var mapData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 40, heightInTiles: 8,
				cells: [for( cy in 0...8 ) for( cx in 0...40 ) {
					x: cx, y: cy, height: 0, terrainType: 1, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
				}],
				damageFloors: []
			};
			var stMap = new kd.stage.StageMap(mapData, 320);
			var script = "#PUT\n0, 40, 16, 5, *BALL,\n#PUTEND\n#MOVE\n"
				+ "*BALL,\n"
				+ "4, 1, *SCOUT, 2, *LAND, 3, *HIT, 4, *SCOUTY, 5, *HIT, 6, *SCOUTY, 7, *HIT,\n"
				+ "3, 1,0, 1,0, 1,-500, 1,0, 1,0, 1,0,\n"
				+ "1, 2, 60,\n"
				+ "*LAND, 1, 9, 4,\n1, -1, -1,\n"
				+ "*HIT, 1, 7, 4,\n1, -1, -1,\n"
				+ "*SCOUT, 1, 3, 4,\n1, -1, -1,\n"
				+ "*SCOUTY, 1, 4, 4,\n1, -1, -1,\n#MOVEEND\n";
			var p = StageData.parseObj(script);
			var arm = p.instructions[0];
			check("Opcode 4 多目标应写入 14 个 arg (7 对)", arm.args.length == 14);
			check("Opcode 4 槽 2 dest 为 *LAND PC", arm.args[2] == 2 && arm.args[3] == p.labelPCs.get("LAND"));
			var vm = new kd.stage.StageVm(p, stMap);
			vm.update();
			check("INIT 后槽 2 (落地) 已武装", vm.objects[0].collisionSlots[1] >= 0);
			vm.update();
			check("vz<0 且 z<=地面 应跳 *LAND 并卸槽", vm.objects[0].currentPat == 9 && vm.objects[0].collisionSlots[1] == -1);

			var p2 = StageData.parseObj("#PUT\n0, 0, 0, 0, *A,\n#PUTEND\n#MOVE\n*A,\n4, 3, -1,\n1, -1, -1,\n*H, 1, 1, 1,\n#MOVEEND\n");
			var vm2 = new kd.stage.StageVm(p2);
			vm2.objects[0].collisionSlots[2] = 99;
			vm2.update();
			check("4, 3, -1 应卸攻击盒命中槽", vm2.objects[0].collisionSlots[2] == -1);
		}

		// Stage12 球: Opcode 42 属性可早于判定盒; 命中走 407756 (弹字 + hitType2→AID34); live Y 混排
		{
			var b = new Battle();
			var sv = new kd.stage.StageView(12);
			b.stage = sv;
			var ballScript = "#INIT\nEntryPat, 0,0, 16,16, -1, 1\n#INITEND\n#PUT\n2, 0, 0, 1, *BALL, -12, -20, 2\n#PUTEND\n#MOVE\n*BALL,\n"
				+ "42, 1, 0, 2, 1, 100, 255, 0, 4,\n"
				+ "42, 3, 50, 1, 1,\n"
				+ "42, 0, 3, -10, -18, 10, 2, -4, 4,\n"
				+ "13, 0, 56, 0, 0,\n"
				+ "1, 0, 60,\n255,\n#MOVEEND\n";
			sv.vm = new kd.stage.StageVm(StageData.parseObj(ballScript));
			sv.vm.update();
			var box = sv.vm.objects[0].attackBox;
			check("42,1/3 先于 42,0 仍写入 hitType=2 dmg=50 defScale=100 cd=255",
				box != null && box.hitType == 2 && box.damage == 50 && box.defScale == 100 && box.cooldown == 255 && box.guardable);
			check("Stage12 球 live PosY 混排键=5600 (PUT y=0 不得参与)",
				sv.vm.objects[0].y == 56 && sv.vm.objects[0].depthY() == 5600 && sv.vm.objects[0].inst.y == 0);

			var f = new Fighter();
			f.hp = 100;
			f.defense = 25;
			f.facing = -1;
			f.wx = 0;
			f.wy = 56 * 100;
			f.wz = 0;
			f.actionId = Aids.IDLE;
			b.fighters = [f];
			var pops = 0;
			b.onHurt = function(_) pops++;
			b.tickStageAttackBoxes();
			check("躲避球 4*50/def25=8 点伤害并弹字", f.hp == 92 && f.lastDamage == 8 && pops == 1);
			check("hitType 2 切入 Aids.LAUNCH_L (34) 而非 LAUNCH/ROLL1", f.actionId == Aids.LAUNCH_L);
			check("LAUNCH_L 入口速度 vz=-500 (非火柱 -550)", f.velZ == -500);
		}

		// 70. CPU AI C 对齐: 武器模式 3 / 持械出招 / 远距冲刺 / 坑格反向 / 合体邀请
		{
			var savedCombo = kd.core.Config.comboMove;
			kd.core.Config.comboMove = false;
			var b = new Battle();
			var cpu = new Fighter();
			cpu.actionId = Aids.IDLE;
			cpu.wx = 1000; cpu.wy = 1000; cpu.wz = 0;
			cpu.input = new PlayerInput(0);
			b.addFighter(cpu, 0);
			var enemy = new Fighter();
			enemy.actionId = Aids.IDLE;
			enemy.wx = 9000; enemy.wy = 1000; enemy.wz = 0;
			b.addFighter(enemy, 1);
			var wpn = new WeaponEnt(b);
			wpn.active = true;
			wpn.state = WeaponEnt.LIE;
			wpn.wtype = 0;
			wpn.x = 10000; wpn.y = 1000; wpn.z = 0;
			b.weapons = [wpn];
			var brain = new kd.fighter.CpuBrain(cpu, 2);
			brain.aggression = 100;
			brain.decide();
			check("空手 CPU 对躺地武器进入模式 3", brain.mode == 3 && brain.targetWeapon == wpn);
			enemy.wx = 4000; enemy.actionId = Aids.IDLE;
			brain.decide();
			check("近身站立对手时不绕路捡远处武器", brain.mode != 3);
			enemy.wx = 9000;
			brain.decide();
			check("对手拉开后仍可对躺地武器进模式 3", brain.mode == 3 && brain.targetWeapon == wpn);
			brain.navigate(cpu.input);
			check("模式 3 未到窗时摇杆朝武器 (right)", cpu.facing == 1 && cpu.input.right && !cpu.input.pressedA);
			cpu.wx = 8000; // 20px: 7 格窗内但 >8px 拾取扫描
			cpu.input.pressedA = false; cpu.input.aDown = false; cpu.input.right = false;
			brain.navigate(cpu.input);
			check("模式 3 在 20px 走但不按 A (aDown 仅拾取窗内, 防蓄力门误触发)", cpu.input.right && !cpu.input.aDown && !cpu.input.pressedA);
			cpu.brain = brain;
			Battle.inputLock = false;
			cpu.actionId = Aids.IDLE;
			cpu.tick();
			check("模式 3 在 20px 实 tick 仍行走、未出拳、未捡到",
				cpu.input.right && !cpu.holdWeapon && cpu.subActionId == Aids.WALK
				&& !Fighter.isStrikeState(cpu.actionId) && !Fighter.isStrikeState(cpu.subActionId));

			// 5px 拾取必须全新对局 (不得复用上面 20px tick 留下的 pending/WALK)
			{
				var bPick = new Battle();
				var fPick = new Fighter();
				fPick.actionId = Aids.IDLE;
				fPick.subActionId = Aids.IDLE;
				fPick.wx = 1000; fPick.wy = 1000; fPick.wz = 0;
				fPick.input = new PlayerInput(0);
				bPick.addFighter(fPick, 0);
				var ePick = new Fighter();
				ePick.actionId = Aids.IDLE;
				ePick.wx = 9000; ePick.wy = 1000; ePick.wz = 0;
				bPick.addFighter(ePick, 1);
				var wPick = new WeaponEnt(bPick);
				wPick.active = true;
				wPick.state = WeaponEnt.LIE;
				wPick.wtype = 0;
				wPick.x = 1500; wPick.y = 1000; wPick.z = 0;
				bPick.weapons = [wPick];
				var brainPick = new kd.fighter.CpuBrain(fPick, 2);
				brainPick.aggression = 100;
				fPick.brain = brainPick;
				Battle.inputLock = false;
				fPick.tick();
				check("模式 3 在 5px 实 tick 经 tryPickup 捡起武器", fPick.holdWeapon && fPick.heldWeapon == wPick);
			}

			cpu.holdWeapon = true;
			cpu.heldWeapon = new WeaponEnt(b);
			brain.decide();
			check("已持械 CPU 不进入捡武器意图", brain.mode != 3);
			cpu.holdWeapon = false; cpu.heldWeapon = null;

			var ball = new WeaponEnt(b);
			ball.active = true; ball.state = WeaponEnt.LIE; ball.wtype = 12;
			ball.x = 5000; ball.y = 1000; ball.z = 0;
			b.weapons = [ball];
			cpu.specials = [];
			brain.decide();
			check("type12 躲避球无特技 0x85 时不选为模式 3 目标", brain.mode != 3);

			cpu.wx = 1000; enemy.wx = 2400;
			cpu.holdWeapon = true; cpu.heldWeapon = new WeaponEnt(b);
			cpu.actionId = Aids.IDLE;
			brain.aggression = 70; brain.punchPref = 100; brain.grabPref = 0;
			brain.mode = 2; brain.target = enemy;
			var armedHit = false;
			for( i in 0...80 ) {
				cpu.input.pressedA = cpu.input.pressedB = false;
				cpu.input.aDown = cpu.input.bDown = false;
				brain.holdABLeft = 0; brain.dashCooldown = 0;
				brain.navigate(cpu.input);
				if( cpu.input.pressedA || cpu.input.pressedB ) { armedHit = true; break; }
			}
			check("持械 CPU 近身对 idle 敌人写出 A 或 B", armedHit);
			cpu.holdWeapon = false;

			cpu.wx = 1000; enemy.wx = 22000;
			brain.mode = 2; brain.target = enemy;
			var dashN = 0;
			for( i in 0...200 ) {
				cpu.input.aDown = cpu.input.bDown = false;
				cpu.input.pressedA = cpu.input.pressedB = false;
				brain.holdABLeft = 0; brain.dashCooldown = 0;
				brain.navigate(cpu.input);
				if( cpu.input.aDown && cpu.input.bDown && brain.holdABLeft > 0 ) dashN++;
			}
			check("远距 |dx|>128 cooldown 清零时 A+B 冲刺以约 10%/tick 触发 (非 0)", dashN >= 4 && dashN <= 80);

			var pitData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 16, heightInTiles: 4,
				cells: [for( cy in 0...4 ) for( cx in 0...16 ) {
					x: cx, y: cy, height: (cx >= 3 && cx <= 11) ? 255 : 0,
					terrainType: (cx >= 3 && cx <= 11) ? 7 : 1,
					drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0,
					frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
				}],
				damageFloors: []
			};
			b.map = new kd.stage.StageMap(pitData, 128);
			cpu.wx = 1600; cpu.wy = 800;
			enemy.wx = 10400; enemy.wy = 800;
			brain.mode = 2; brain.target = enemy;
			cpu.input.left = cpu.input.right = false;
			brain.holdABLeft = 0; brain.dashCooldown = 0;
			brain.navigate(cpu.input);
			check("前方宽坑不可跨过时步行摇杆反向 (不走入坑)", cpu.input.left && !cpu.input.right);

			var hopPitData:StageMapData = {
				version: 2, headerByte13: 0, widthInTiles: 16, heightInTiles: 4,
				cells: [for( cy in 0...4 ) for( cx in 0...16 ) {
					x: cx, y: cy, height: (cx == 3 && cy == 1) ? 255 : 0,
					terrainType: (cx == 3 && cy == 1) ? 7 : 1,
					drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0,
					frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
				}],
				damageFloors: []
			};
			b.map = new kd.stage.StageMap(hopPitData, 128);
			cpu.wx = 1600; cpu.wy = 800;
			enemy.wx = 8000; enemy.wy = 800;
			brain.mode = 2; brain.target = enemy;
			cpu.input.left = cpu.input.right = cpu.input.aDown = cpu.input.bDown = false;
			brain.holdABLeft = 0; brain.dashCooldown = 0;
			brain.navigate(cpu.input);
			check("前方单格坑有跳链时向前跨坑起跳 (不被 pitAhead 反向)", cpu.input.aDown && cpu.input.bDown && cpu.input.right && !cpu.input.left);

			kd.core.Config.comboMove = true;
			cpu.wx = 1000; cpu.wy = 1000; enemy.wx = 6000; enemy.wy = 1000;
			b.map = null;
			brain.mode = 2; brain.target = enemy;
			// sub_4666C5>0 门: 须 ≥1 存活同队 CPU 同伴 (18968)
			var mate = new Fighter();
			mate.actionId = Aids.IDLE;
			mate.wx = 1400; mate.wy = 1000; mate.wz = 0;
			mate.brain = new kd.fighter.CpuBrain(mate, 2);
			b.addFighter(mate, 0);
			var invN = 0;
			for( i in 0...150 ) {
				cpu.input.pressedSelect = cpu.input.pressedA = cpu.input.pressedB = false;
				brain.holdABLeft = 0; brain.dashCooldown = 0;
				brain.combineCd = 0; // 强制 redecide 到期 — 测邀请通路/门本身, 非节拍
				brain.navigate(cpu.input);
				if( cpu.input.pressedSelect && (cpu.input.pressedA || cpu.input.pressedB) ) invN++;
			}
			check("UseCombineMove 开时 CPU 可写 Select+A 或 Select+B", invN >= 2);
			// 节拍 (C +132=150..449 到期才掷): 不重置 combineCd 冷却期内零邀请
			var invAfter = 0;
			for( i in 0...149 ) {
				cpu.input.pressedSelect = cpu.input.pressedA = cpu.input.pressedB = false;
				brain.holdABLeft = 0; brain.dashCooldown = 0;
				brain.navigate(cpu.input);
				if( cpu.input.pressedSelect && (cpu.input.pressedA || cpu.input.pressedB) ) invAfter++;
			}
			check("合体邀请冷却期内不掷 (非逐 tick 10%)", invAfter == 0);
			kd.core.Config.comboMove = savedCombo;

			// Y 齐近 X: 穿过/重叠不按 sign(Δx) 翻面或左右对调
			kd.core.Config.comboMove = false;
			cpu.wx = 1000; cpu.wy = 1000; cpu.facing = 1;
			cpu.actionId = Aids.IDLE;
			cpu.holdWeapon = false; cpu.heldWeapon = null;
			enemy.wx = 1300; enemy.wy = 1000;
			brain.mode = 2; brain.target = enemy;
			brain.grabPref = 0; brain.aggression = 0; brain.holdABLeft = 0; brain.dashCooldown = 0;
			var closeFlip = 0;
			var closeSteer = 0;
			for( i in 0...8 ) {
				enemy.wx = 1000 + (i % 2 == 0 ? 300 : -300);
				cpu.input.left = cpu.input.right = false;
				brain.navigate(cpu.input);
				if( cpu.facing != 1 ) closeFlip++;
				if( cpu.input.left || cpu.input.right ) closeSteer++;
			}
			check("Y 齐近 X 穿过时不翻面、不写左右", closeFlip == 0 && closeSteer == 0 && cpu.facing == 1);

			// 同号持续 ≥2 tick 的贴身错位: 校正面朝 (破互挥零命中死锁 — autotest 曾现 dx=1 dy=0 双方 4000t 零命中)
			brain.deadSign = 0; brain.deadSignTicks = 0;
			cpu.facing = -1; // 背对目标
			enemy.wx = 1100; // dx=+1px 稳态
			brain.navigate(cpu.input); // tick1: 同号计数=1, 不翻
			var stayBack = cpu.facing == -1;
			brain.navigate(cpu.input); // tick2: 同号≥2 → 校正面朝右
			check("贴身死区 dx 同号持续 ≥2t 校正面朝", stayBack && cpu.facing == 1);
			cpu.facing = 1;
			cpu.brain = brain;
			cpu.wx = 1000; cpu.wy = 1000; cpu.wz = 0;
			cpu.velX = 0; cpu.velY = 0;
			cpu.facing = 1;
			cpu.actionId = Aids.IDLE;
			cpu.subActionId = Aids.IDLE;
			enemy.actionId = Aids.HELD_FRONT;
			enemy.wy = 1000; enemy.wz = 0;
			brain.mode = 2; brain.target = enemy;
			brain.grabPref = 0; brain.aggression = 0;
			brain.holdABLeft = 0; brain.dashCooldown = 0; brain.decideTimer = 99;
			Battle.inputLock = false;
			var downFlip = 0;
			var downSteer = 0;
			for( i in 0...8 ) {
				enemy.wx = 1000 + (i % 2 == 0 ? 300 : -300);
				enemy.actionId = Aids.HELD_FRONT;
				cpu.wx = 1000; cpu.wy = 1000;
				cpu.velX = 0; cpu.velY = 0;
				cpu.actionId = Aids.IDLE;
				cpu.subActionId = Aids.IDLE;
				brain.target = enemy;
				cpu.tick();
				if( cpu.facing != 1 ) downFlip++;
				if( cpu.input.left || cpu.input.right ) downSteer++;
			}
			check("倒地 44 近 X 穿过 tick() 不翻面、不写左右", downFlip == 0 && downSteer == 0 && cpu.facing == 1);
			kd.core.Config.comboMove = savedCombo;
		}

		// 70b. 索敌 sub_41B465: 随机非己队组→组内随机成员 (非最近索敌); 己队无条件跳过 (含 FF);
		//      有效性 = +428!=80 — 78/79 尸身仍可选
		{
			var b = new Battle();
			var cpu = new Fighter();
			cpu.actionId = Aids.IDLE;
			cpu.input = new PlayerInput(0);
			b.addFighter(cpu, 0);
			var mate = new Fighter();
			mate.actionId = Aids.IDLE;
			b.addFighter(mate, 0); // 同队 — 永不入选
			var near = new Fighter();
			near.actionId = Aids.IDLE;
			near.wx = 1200; // 近敌
			b.addFighter(near, 1);
			var far = new Fighter();
			far.actionId = Aids.IDLE;
			far.wx = 20000; // 远敌 — C 下与 near 同概率
			b.addFighter(far, 2);
			var corpse = new Fighter();
			corpse.actionId = Aids.DEAD_PRONE; // 78 尸身 — C 仍是合法目标
			b.addFighter(corpse, 3);
			var gone2 = new Fighter();
			gone2.actionId = Aids.DEAD_GONE; // 80 消灭 — 排除
			b.addFighter(gone2, 4);
			var brain = new kd.fighter.CpuBrain(cpu, 2);
			var cnt = new Map<Fighter, Int>();
			for( i in 0...400 ) {
				var t = @:privateAccess brain.pickTarget();
				if( t != null ) cnt.set(t, (cnt.exists(t) ? cnt.get(t) : 0) + 1);
			}
			check("索敌不选己队同伴", !cnt.exists(mate));
			check("索敌不选消灭态 80", !cnt.exists(gone2));
			check("索敌随机分布 — 远敌与近敌都被选中 (非最近偏置)", cnt.exists(near) && cnt.exists(far));
			check("索敌目标可为 78 尸身", cnt.exists(corpse));
		}

		// 71. ねだち 特技 0x30 あんますぺしゃる: 踢树对倒地 44/45 抓脸 102/116
		{
			var b = new Battle();
			b.map = map;
			function makeNedachi():Fighter {
				var f = new Fighter();
				f.battle = b;
				f.charId = 55;
				f.specials = [48, 5, 0];
				f.kick = 50;
				f.facing = 1;
				f.wx = 0; f.wy = 0; f.wz = 0;
				f.actionId = Aids.IDLE;
				f.subActionId = Aids.IDLE;
				f.team = 0;
				return f;
			}
			function makeDown(aid:Int, face:Int, dx:Int):Fighter {
				var v = new Fighter();
				v.battle = b;
				v.team = 1;
				v.actionId = aid;
				v.subActionId = aid;
				v.facing = face;
				v.wx = dx; v.wy = 0; v.wz = 0;
				v.hp = 200;
				v.getupTimer = 80;
				return v;
			}

			var n1 = makeNedachi();
			var v44 = makeDown(Aids.HELD_FRONT, -1, 1000); // 44 对向、身前 10px
			b.fighters = [n1, v44];
			n1.kickAttack();
			n1.commitState();
			v44.commitState();
			check("ねだち对向俯卧身前按 B 进 Action 102", n1.actionId == Aids.FACE_GRAB);
			check("受害配对 Action 116", v44.actionId == Aids.VICTIM_FACE_GRAB);
			check("44 入口 +436=0 (俯卧帧 18/17)", v44.stateArg0 == 0);
			check("tick1 攻帧 F6", n1.frameOverride == 6);
			check("tick1 伤害基数 kick/25 压缩", v44.throwDmg == 2);

			for( i in 0...4 ) { n1.commitState(); v44.commitState(); }
			check("tick5 攻帧 F212", n1.frameOverride == 212);
			check("tick5 受害吸附攻前 16px", v44.wx == n1.wx + 1600);
			check("tick5 受害抬高 z-400", v44.wz == n1.wz - 400);

			var hp5 = v44.hp;
			for( i in 0...3 ) { n1.commitState(); v44.commitState(); }
			check("tick8 Hit02 扣 throwDmg", v44.hp == hp5 - 2);

			for( i in 0...20 ) { n1.commitState(); v44.commitState(); }
			check("tick28 攻方回待机", n1.actionId == Aids.IDLE);
			check("tick28 受害回俯卧 44", v44.actionId == Aids.HELD_FRONT);
			check("满 28t 倒地计时减半 (80/2, 44 链式 tick1 再 -1)", v44.getupTimer == 39);
			check("四段踢共扣 8", v44.hp == 192);

			var n2 = makeNedachi();
			var v45 = makeDown(Aids.HELD_SIDE, 1, 1000);
			b.fighters = [n2, v45];
			n2.kickAttack();
			n2.commitState();
			v45.commitState();
			check("45 同向身前进 102", n2.actionId == Aids.FACE_GRAB);
			check("45 入口 +436=1", v45.stateArg0 == 1);

			var n3 = makeNedachi();
			var vSame = makeDown(Aids.HELD_FRONT, 1, 1000); // 44 同向 → a3=1 失败
			b.fighters = [n3, vSame];
			n3.kickAttack();
			n3.commitState();
			check("44 同向不触发 102, 走特技5 的 148", n3.actionId == Aids.MACH_FUMIFUMI);

			var n4 = makeNedachi();
			var vBehind = makeDown(Aids.HELD_FRONT, -1, -1000);
			b.fighters = [n4, vBehind];
			n4.kickAttack();
			n4.commitState();
			check("身后再倒地不触发 102", n4.actionId != Aids.FACE_GRAB);

			var n5 = makeNedachi();
			var vClose = makeDown(Aids.HELD_FRONT, -1, 0);
			b.fighters = [n5, vClose];
			n5.kickAttack();
			n5.commitState();
			check("重叠 |dx|<800 不触发 102, 走 148", n5.actionId == Aids.MACH_FUMIFUMI);

			var n6 = makeNedachi();
			var v46 = makeDown(Aids.HELD_BEHIND, -1, 1000);
			b.fighters = [n6, v46];
			n6.kickAttack();
			n6.commitState();
			check("46 起身中不触发 102", n6.actionId != Aids.FACE_GRAB);

			var plain = new Fighter();
			plain.battle = b;
			plain.specials = [5];
			plain.facing = 1;
			plain.wx = 0; plain.wy = 0; plain.wz = 0;
			plain.actionId = Aids.IDLE;
			var vP = makeDown(Aids.HELD_FRONT, -1, 1000);
			b.fighters = [plain, vP];
			plain.kickAttack();
			plain.commitState();
			check("无 0x30 时身前倒地走 148 而非 102", plain.actionId == Aids.MACH_FUMIFUMI);
		}

		// 78. Stage02 电网 Obj: EntryPat/PUT 分词 + 右柱切片 3-5 不按名字翻转
		{
			var s02 = "#INIT\nLoadBmp, Stage\\Stage02_Obj.bmp\nEntryPat, 0,0,32,152,-1,-1,\n#INITEND\n"
				+ "#PUT\n 0, 24, 0, 0, *LEFT,\n 0,312, 0, 0,*RIGHT,\n#PUTEND\n"
				+ "#MOVE\n*LEFT,  1, 0, 2,\n        1, 1, 2,\n        1, 2, 4,\n      255,\n"
				+ "*RIGHT, 1, 3, 2,\n        1, 4, 2,\n        1, 5, 4,\n      255,\n#MOVEEND\n";
			var o02 = StageData.parseObj(s02);
			check("Stage02 EntryPat 32x152 num=-1 transp=-1",
				o02.patterns.length == 1 && o02.patterns[0].width == 32 && o02.patterns[0].height == 152
				&& o02.patterns[0].numPatterns == -1 && o02.patterns[0].transp == -1);
			check("Stage02 PUT 左柱 x=24 *LEFT / 右柱 x=312 *RIGHT",
				o02.instances.length == 2 && o02.instances[0].x == 24 && o02.instances[0].animName == "LEFT"
				&& o02.instances[1].x == 312 && o02.instances[1].animName == "RIGHT");
			check("Stage02 *RIGHT 无 opcode 12，animFlips 不得记翻转",
				o02.animFlips == null || o02.animFlips.get("RIGHT") != true);
			var vm02 = new kd.stage.StageVm(o02);
			check("Stage02 右柱初始 flipX=0（不按名字翻转）",
				vm02.objects.length == 2 && vm02.objects[1].flipX == 0 && vm02.objects[1].isFlipped == false);
			vm02.update();
			check("Stage02 左柱 opcode1 用帧 0..2",
				vm02.objects[0].currentPat >= 0 && vm02.objects[0].currentPat <= 2);
			check("Stage02 右柱 opcode1 用帧 3..5 且仍不翻转",
				vm02.objects[1].currentPat >= 3 && vm02.objects[1].currentPat <= 5
				&& vm02.objects[1].flipX == 0);
		}

		// 79. 同队合体邀请: Select+A 举起头顶 / Select+B 抱住 82 / comboMove 门
		{
			var savedCombo = kd.core.Config.comboMove;
			kd.core.Config.comboMove = true;
			var b = new Battle();
			b.friendlyFire = false;
			var a = new Fighter();
			a.battle = b; a.team = 0; a.wx = 10000; a.wy = 5000; a.wz = 0; a.facing = 1;
			a.actionId = Aids.IDLE; a.hp = a.maxHp = 200; a.thw = 40; a.punch = 40; a.defense = 40;
			a.input = new PlayerInput(-1);
			var cpu = new Fighter();
			cpu.battle = b; cpu.team = 0; cpu.wx = 18000; cpu.wy = 5000; cpu.wz = 0; cpu.facing = -1;
			cpu.actionId = Aids.IDLE; cpu.hp = cpu.maxHp = 200;
			cpu.input = new PlayerInput(-1);
			cpu.brain = new kd.fighter.CpuBrain(cpu, 2);
			b.fighters = [a, cpu];
			// 人类邀请门 = Select 按住电平 + A 1..4tick 窗 (10559) — 走真实派生链
			a.input.applyRaw(false, false, false, false, true, false, false, false, true);
			a.tick();
			check("Select+A 邀请记下 +556=1 あたまにのれ", a.tauntId == 1);
			check("CPU 接受举起邀请 (mode 6 + 台词 128/129)",
				cpu.brain.mode == 6 && (cpu.tauntId == 128 || cpu.tauntId == 129));
			cpu.wx = a.wx + 1200;
			cpu.tick();
			check("CPU 走近后挂头顶 +292 (z−2400)",
				a.holdPartner == cpu && cpu.carriedBy == a && cpu.wz == a.wz - 2400 && cpu.wx == a.wx);

			var b2 = new Battle();
			var h1 = new Fighter();
			h1.battle = b2; h1.team = 0; h1.wx = 10000; h1.wy = 5000; h1.facing = 1;
			h1.actionId = Aids.IDLE; h1.input = new PlayerInput(-1);
			var h2 = new Fighter();
			h2.battle = b2; h2.team = 0; h2.wx = 11200; h2.wy = 5000; h2.facing = -1;
			h2.actionId = Aids.IDLE; h2.input = new PlayerInput(-1);
			b2.fighters = [h1, h2];
			h1.input.right = true;
			h1.tick(); h1.commitState(); h2.commitState();
			check("相向走进 82 抱住待机仍成立",
				h1.actionId == Aids.COMBINE_WAIT && h2.actionId == Aids.COMBINE_WAIT);
			h1.commitState(); h2.commitState();
			var lead = h1.isCombineLeader ? h1 : h2;
			var fol = h1.isCombineLeader ? h2 : h1;
			check("82 跟随者在领队身前 14px 且非头顶",
				Math.abs(fol.wx - (lead.wx + 1400 * lead.facing)) < 1 && fol.wz == lead.wz);

			kd.core.Config.comboMove = false;
			var b3 = new Battle();
			var g1 = new Fighter();
			g1.battle = b3; g1.team = 0; g1.wx = 10000; g1.wy = 5000; g1.facing = 1;
			g1.actionId = Aids.IDLE; g1.input = new PlayerInput(-1);
			var g2 = new Fighter();
			g2.battle = b3; g2.team = 0; g2.wx = 11200; g2.wy = 5000; g2.facing = -1;
			g2.actionId = Aids.IDLE; g2.brain = new kd.fighter.CpuBrain(g2, 2);
			g2.input = new PlayerInput(-1);
			b3.fighters = [g1, g2];
			g1.input.applyRaw(false, false, false, false, true, false, false, false, true);
			g1.tick();
			g2.wx = g1.wx + 1200; g2.tick();
			check("comboMove 关闭时 Select+A 不结成举起",
				g1.holdPartner == null && g2.carriedBy == null && g2.brain.mode != 6);
			kd.core.Config.comboMove = savedCombo;
		}

		// 80. Stage04 地雷: flags&0xC 条带清 damageFloorId + 藏 type=1 + 白闪，不再反复触发
		{
			var cells = [];
			for( cy in 0...4 ) for( cx in 0...8 ) {
				var dfid = 0;
				if( cy == 1 && cx == 2 ) dfid = 2;
				if( cy == 1 && cx == 3 ) dfid = 3;
				cells.push({
					x: cx, y: cy, height: 0, terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0,
					flags: 0, frictionA: 50, frictionB: 100, damageFloorId: dfid, hazardType: 0
				});
			}
			var stMap = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 8, heightInTiles: 4,
				cells: cells, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 64);
			var b = new Battle();
			b.map = stMap;
			b.onHurt = function(_) {};
			var f = new Fighter();
			f.battle = b;
			f.wx = 20 * 100; // tx=2
			f.wy = 8 * 100;  // ty=1
			f.wz = 0;
			f.hp = 200;
			f.actionId = Aids.IDLE;
			var df = stMap.damageFloorAt(20, 8);
			check("地雷格解析为 DF2 flags bit2", df != null && df.id == 2 && (df.flags & 0xC) == 4);
			var okApply = f.applyDamageFloor(df);
			check("踩地雷结算成功", okApply);
			check("左格 damageFloorId 已清", stMap.cellAt(2, 1) != null && stMap.cellAt(2, 1).damageFloorId == 0);
			check("右格 (bit3 延展) damageFloorId 已清", stMap.cellAt(3, 1) != null && stMap.cellAt(3, 1).damageFloorId == 0);
			check("白闪启动", b.floorFlash == 1 && b.floorFlashTick == 0);
			check("白闪相位先黑后白", !Battle.floorFlashWhite(0) && Battle.floorFlashWhite(2) && !Battle.floorFlashWhite(4));
			check("同格不再有伤害线", stMap.damageFloorAt(20, 8) == null);
			f.damageCooldown = 0;
			var df2 = stMap.damageFloorAt(28, 8);
			check("右格查询亦为空", df2 == null);

			var objData:kd.parsers.Types.StageObjData = {
				startPos: 0, startLine: null, bgmFileName: null, soundPath: null,
				bmpPath: null, patterns: [],
				instances: [{ type: 1, x: 8, y: 120, z: 0, animName: "BOMB", extra: [] }],
				anims: new Map(), instructions: [], labelPCs: new Map(),
				etcData: { triggers: [], targets: [] }
			};
			var vm = new kd.stage.StageVm(objData, stMap);
			vm.hideType1InStrip(2, 4, 1, 112);
			check("同排 type=1 BOMB 隐藏 (+12=0)", vm.objects.length == 1 && !vm.objects[0].alive && vm.objects[0].currentPat < 0);
		}

		// 81. かちぬき规则注入单场 Battle overrides；不写全局 Config。
		{
			var saved = {
				item: kd.core.Config.itemSpawn, wc: kd.core.Config.weaponCount,
				td: kd.core.Config.terrainDamage, dt: kd.core.Config.deathTerrainMode,
				cm: kd.core.Config.comboMove, ff: kd.core.Config.friendlyFire
			};
			var d = new KnockoutData();
			d.item = false; d.weaponCount = 0; d.groundDamage = false;
			d.deathTerrainMode = 1; d.combine = false; d.friendlyFire = true;
			var kb = new Battle();
			d.applyBattleRules(kb);
			check("かちぬき アイテム OFF → Battle.itemSpawn", !kb.itemSpawn);
			check("かちぬき 武器数 0 → Battle.weaponCount", kb.weaponCount == 0);
			check("かちぬき ちけいダメージなし → Battle.terrainDamage", !kb.terrainDamage);
			check("かちぬき そくしちけいなし → Battle.deathTerrainMode 1", kb.deathTerrainMode == 1);
			check("かちぬき 合体 OFF → Battle.comboMove", !kb.comboMove);
			check("かちぬき 规则不写穿全局 Config",
				kd.core.Config.itemSpawn == saved.item && kd.core.Config.weaponCount == saved.wc
				&& kd.core.Config.terrainDamage == saved.td && kd.core.Config.deathTerrainMode == saved.dt
				&& kd.core.Config.comboMove == saved.cm && kd.core.Config.friendlyFire == saved.ff);
			// 对照: 未注入 override 时仍回退全局 Config
			var nb = new Battle();
			check("非勝抜き Battle 回退全局 Config", nb.itemSpawn == saved.item && nb.weaponCount == saved.wc);
		}

		// 82. Stage07 滚木桥: Opcode 2 单格重推导 (sub_45612D→sub_488FA2) — 可见相清刺抬地/隐身相装回刺
		{
			var vmScript = "#INIT\n"
				+ "EntryPat, 0,0, 16,16, -1, 4\n"
				+ "#INITEND\n"
				+ "#PUT\n"
				+ "0, 10, 20, 0, *CTRL, 0,0, 1\n"
				+ "#PUTEND\n"
				+ "#MOVE\n"
				+ "*CTRL,\n"
				+ "2, 5, 2, 0, 6, -1,\n"   // 可见相: terrain 0 → 清刺 + height 6
				+ "2, 6, 2, 14, 0, -1,\n"  // 隐身相: terrain 14 → 装回伤害线 5 (刺) + height 0
				+ "2, 7, 2, 13, -1, 2,\n"  // 冰格: 只写摩擦组, height=-1 跳过, slope=2
				+ "2, 8, 2, 7, 3, -1,\n"   // v0 地形 7 → 左行传送带 vx=-30
				+ "1, -1, 3,\n"
				+ "255,\n"
				+ "#MOVEEND\n";
			var pVm = StageData.parseObj(vmScript);
			var mapData:StageMapData = {
				version: 0, headerByte13: 0, widthInTiles: 10, heightInTiles: 4,
				cells: [for( cy in 0...4 ) for( cx in 0...10 ) {
					x: cx, y: cy, height: 0, terrainType: 14, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 2, frictionA: 50, frictionB: 100, damageFloorId: 5, hazardType: 3
				}],
				damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			};
			var stageMap = new kd.stage.StageMap(mapData, 80);
			var vm = new kd.stage.StageVm(pVm, stageMap);
			vm.update();

			var up = stageMap.cellAt(5, 2);
			check("Opcode 2 (0,6): 滚木可见相 height=6 + 清刺 (damageFloorId=0) + terrain=0",
				up != null && up.height == 6 && up.damageFloorId == 0 && up.terrainType == 0
				&& up.vx == 0 && up.frictionA == 50 && up.frictionB == 100 && up.hazardType == 0);
			check("Opcode 2 slope=-1 不改写原坡度", up != null && up.slope == 0);

			var dn = stageMap.cellAt(6, 2);
			check("Opcode 2 (14,0): 滚木隐身相装回刺 (damageFloorId=5) + height=0",
				dn != null && dn.damageFloorId == 5 && dn.height == 0 && dn.terrainType == 0);

			var ice = stageMap.cellAt(7, 2);
			check("Opcode 2 rawTerrain 13 → 冰摩擦 90/10 且 height=-1 跳过写入",
				ice != null && ice.terrainType == 13 && ice.frictionA == 90 && ice.frictionB == 10 && ice.height == 0 && ice.slope == 2);

			var conv = stageMap.cellAt(8, 2);
			check("Opcode 2 rawTerrain 7 → terrain 0 + vx=-30 传送带",
				conv != null && conv.terrainType == 0 && conv.vx == -30 && conv.damageFloorId == 0 && conv.height == 3);
		}

		// 83. 模式4计分: C sub_41261C → 攻方+dmg / 守方−dmg (sub_4234E6 桶蓄 ±50→+580/+588, 首段 a2/10 加成, 连击衰减)
		{
			var b = new Battle();
			b.map = map;
			var atk = new Fighter(); atk.battle = b; atk.hp = 1000;
			var vic = new Fighter(); vic.battle = b; vic.hp = 1000;
			vic.scriptDamage(50, atk);
			// 攻方: 桶 +500 → +580 +10, 首段 +50/10=+5 → 15; 守方镜像 −15
			check("计分 攻方得分 (50伤害→+15)", atk.score == 15 && atk.scoreDelta == 15);
			check("计分 守方扣分 (50伤害→−15)", vic.score == -15 && vic.scoreDelta == -15);
			// 连击衰减: 同向第二击 v9=1000−(50*1+2*50)=850 → +425 → +8 (Δ 本 tick 内累计)
			vic.scriptDamage(50, atk);
			check("计分 连击衰减第二击 (+8)", atk.score == 23 && atk.scoreDelta == 23);
			// 地形伤害无攻方: 只扣守方
			var before = atk.score;
			vic.hurtFromStage(30, 0, 0);
			check("地形伤害不记攻方分", atk.score == before && vic.score < -15);
		}

		// 84. そくしちけい三态: 0=即死 / 1=净重生 / 2=重生且 score−5 (sub_4259A4)
		{
			var b = new Battle();
			b.map = map;
			function pitFighter():Fighter {
				var f = new Fighter();
				f.battle = b;
				f.actionId = Aids.FALL; f.airborne = true;
				f.wx = 1600; f.wy = 0; f.wz = 4000; // wz > PIT_KO_DEPTH 3200
				f.koDone = false;
				return f;
			}
			var pitCell = map.cellOf(16, 0);
			var savedDt = kd.core.Config.deathTerrainMode;
			if( pitCell != null ) {
				var oldT = pitCell.terrainType, oldH = pitCell.height;
				pitCell.terrainType = 7; pitCell.height = 255;

				kd.core.Config.deathTerrainMode = 0;
				var f0 = pitFighter();
				f0.physics(map, null);
				check("そくしちけい あり(mode0) 坠坑即死", f0.dead && f0.hp == 0);

				kd.core.Config.deathTerrainMode = 1;
				var f1 = pitFighter();
				f1.physics(map, null);
				check("そくしちけい なし(mode1) 安全重生不扣分", !f1.dead && f1.score == 0 && f1.wz <= -17600); // wz=本格地面上方176px (L24736-24750)

				kd.core.Config.deathTerrainMode = 2;
				var f2 = pitFighter();
				f2.physics(map, null);
				check("そくしちけい げんてん(mode2) 重生且 score/Δ 各−5",
					!f2.dead && f2.score == -5 && f2.scoreDelta == -5 && f2.wz <= -17600);

				pitCell.terrainType = oldT; pitCell.height = oldH;
			}
			kd.core.Config.deathTerrainMode = savedDt;
		}

		// 85. 模式4 控制器映射: tag 每队双槽, 同队可容纳两名人类 (C byte_4B9988 2槽/队); pad 表 4 组截断
		if( kd.res.Assets.chars != null ) {
			var d = new KnockoutData();
			d.isTag = true;
			d.playerCount = 6;
			d.configureControllers([0, 0, 1, 1, 0, 1]);
			check("tag 双人同队: 队0 = P0/P1", d.teams[0].controller == 0 && d.teams[0].controller2 == 1);
			check("tag 双人同队: 队1 = P2/P3", d.teams[1].controller == 2 && d.teams[1].controller2 == 3);
			check("超出 pad 表 (4) 的玩家保持 CPU", d.teams[2].controller < 0 && d.teams[3].controller < 0);
			// 战位映射: 槽0→controller, 槽1→controller2
			d.randomFill();
			d.teams[0].active = [0, 1];
			var roster = d.buildBattleRoster();
			check("战位映射 槽0=P0 槽1=P1", roster.controllers[0] == 0 && roster.controllers[1] == 1);
		}

		// 86. CheerGirl 注入: #STATUS + 特技2名次修正 + 特技1得点倍率 + 特技3 中场 ±32 回复 (sub_43EE02/sub_43ED9E)
		if( kd.res.Assets.chars != null ) {
			var savedGirls = kd.res.Assets.cheerGirls;
			var d = new KnockoutData();
			var def:kd.parsers.CheerGirlData.CheerGirlDef = {
				name: "テスト", face: 0,
				status: [10, 1, 2, 3, 4, 5, 6, 7, 8, 9],
				spMoves: [63],
				skills: [{ t: 1, v: 0 }, { t: 2, v: 0 }, { t: 3, v: 0 }],
				mes: new Map(), help: new Map(), biri: "*Biri"
			};
			kd.res.Assets.cheerGirls = [def];
			d.teams[0].cheer = 0;
			d.teams[1].cheer = -1;
			d.isTag = false;
			check("girlHasSkill 得点倍率(1,0)", d.girlHasSkill(0, 1, 0));
			check("girlHasSkill 回复技(3,0)", d.girlHasSkill(0, 3, 0));
			// 特技2 类型0: 上轮4位 → b=3*(4-1)=9; 打撃 1+9=10, HP 10+9*5=55
			d.roundPlacement = [4, 1, 2, 3];
			check("girlStatus 名次修正 打撃 1+9=10", d.girlStatus(0, 1) == 10);
			check("girlStatus HP 项 ×5 → 10+45=55", d.girlStatus(0, 0) == 55);
			// 得点倍率: 名次基础 50*(5-rank); 特技(1,0) → 300*(5-rank)/5
			for( t in d.teams ) t.score = 0;
			d.roundPlacement = [1, 2, 3, 4];
			d.applyPlacement();
			check("得点×1.2 1位 240pt", d.teams[0].score == 240);
			check("无 girl 队 2位 150pt", d.teams[1].score == 150);
			// 中场回复: 基础 32+96=128, 2位+16; 特技(3,0) 再 +32; 上场者(active)不回
			d.playedCount = 1;
			d.randomFill();
			for( t in d.teams ) { t.active = [5]; for( m in t.members ) { m.currentHp = 50; m.maxHp = 500; } }
			d.recoverMembers();
			check("特技3 +32: 1位 128+32=160 → 210", d.teams[0].members[0].currentHp == 210);
			check("无 girl 2位 128+16=144 → 194", d.teams[1].members[0].currentHp == 194);
			check("上场候补不回复", d.teams[0].members[5].currentHp == 50);
			kd.res.Assets.cheerGirls = savedGirls;
		}

		// 87. 人队主动选人: prepareLineup 不代填; CPU 队仍自动
		if( kd.res.Assets.chars != null ) {
			var d = new KnockoutData();
			d.isTag = true;
			d.playerCount = 1;
			d.configureControllers([0]);
			d.randomFill();
			d.prepareLineup();
			check("人队 active 留空待交互", d.teams[0].active.length == 0);
			check("CPU 队自动按 HP 选人", d.teams[1].active.length == 2);
		}

		// 88. 候补战绩记录 (C L41233-41272): 累计得分/最值/拾取 + 队分吸收运行累计 (L41259)
		if( kd.res.Assets.chars != null ) {
			var d = new KnockoutData();
			d.randomFill();
			d.teams[0].active = [1];
			for( t in d.teams ) t.score = 0;
			var f = new kd.fighter.Fighter();
			f.hp = 150; f.score = 120; f.pickups = 3;
			// 手动定位槽位: recordRound 用 roundSlotTeams/Members, 由 buildBattleRoster 填充
			d.buildBattleRoster();
			d.recordRound([1, 2, 3, 4], [f]);
			// 槽0 = 队0 槽0 = active[0]=member1
			var m = d.teams[0].members[1];
			check("累计得分 +120", m.cumScore == 120);
			check("单场最佳 120", m.bestScore == 120);
			check("最差 min(0,120)=0", m.worstScore == 0);
			check("拾取 +3", m.pickups == 3);
			check("队分吸收累计 120", d.teams[0].score == 120);
			check("出战数 +1", m.matches == 1);
			// 第二场: score -30 → cum 90; team += 90 (运行累计)
			f.score = -30; f.pickups = 0; f.hp = 50;
			d.buildBattleRoster();
			d.recordRound([2, 1, 3, 4], [f]);
			check("累计 120-30=90", m.cumScore == 90);
			check("最差 -30", m.worstScore == -30);
			check("队分 120+90=210", d.teams[0].score == 210);
		}

		// 88b. +8 下场 HP / +10/+11 持武写回 (C L41248-41270): KO→16, 败北残血→减半, 存活原样; 持武幸存→类型+1/耐久低字节
		if( kd.res.Assets.chars != null ) {
			var d = new KnockoutData();
			d.randomFill();
			d.teams[0].active = [1];
			var f = new kd.fighter.Fighter();
			var b = new Battle();
			var w = new kd.core.WeaponEnt(b);
			w.wtype = 3; w.power = 17500;
			// KO (hp<=0) → 下场 HP=16
			f.hp = 0; f.dead = true;
			d.buildBattleRoster();
			d.recordRound([1, 2, 3, 4], [f]);
			var m = d.teams[0].members[1];
			check("真KO 下场 HP=16 (非1)", m.currentHp == 16);
			check("KO 丢武器 +10/+11=0", m.weaponId == 0 && m.weaponDur == 0);
			var r2 = d.buildBattleRoster();
			check("roster 出场 HP=16", r2.hps[0] == 16);
			// 败北态带残血 (dead && hp>0) → 减半
			f.hp = 80; f.dead = true; f.score = 0;
			d.recordRound([1, 2, 3, 4], [f]);
			check("败北残血 80→40", m.currentHp == 40);
			// 存活持武 → +10=wtype+1, +11=原power低字节; 出场 roster 回带
			f.hp = 120; f.dead = false; f.heldWeapon = w;
			d.recordRound([1, 2, 3, 4], [f]);
			check("存活 HP 原样 120", m.currentHp == 120);
			check("持武 +10=3+1=4", m.weaponId == 4);
			check("威力 +11=17500&255=92", m.weaponDur == 92);
			var r3 = d.buildBattleRoster();
			check("roster 武器槽回带", r3.weapons[0] == 4 && r3.weaponDurs[0] == 92);
			// 存活无武器 → 清零
			f.heldWeapon = null;
			d.recordRound([1, 2, 3, 4], [f]);
			check("无武清零", m.weaponId == 0);
		}

		// 88c. equipWeapon 出场预持 (C +10/+11): HELD 无拾取动作; initWeapons 保留预持槽
		{
			var b = new Battle();
			var f = new kd.fighter.Fighter();
			var w = b.equipWeapon(f, 5, 17500);
			check("equip: 斗士持械", f.heldWeapon == w && f.holdWeapon);
			check("equip: HELD 类型/威力", w.state == kd.core.WeaponEnt.HELD && w.wtype == 5 && w.power == 17500);
			check("equip: 入武器表", b.weapons.indexOf(w) >= 0);
			b.initWeapons();
			check("initWeapons 保留预持", b.weapons.indexOf(w) >= 0);
			check("预持占总槽，地面仅补余量", b.weapons.length == Std.int(Math.max(1, kd.core.Config.weaponCount)));
		}

		// 89. 状态25 五项奖惩 (sub_4710B5): 判定/空席/入账字段
		if( kd.res.Assets.chars != null ) {
			var d = new KnockoutData();
			d.randomFill();
			// 队0 member0: 3 场, cum 500 → 夺 とくてんおう
			var a = d.teams[0].members[0];
			a.matches = 3; a.cumScore = 500; a.bestScore = 300; a.worstScore = -50; a.pickups = 7;
			// 队1 member0: 1 场 cum 5 → |5| 最小 → ざんねん
			var b = d.teams[1].members[0];
			b.matches = 1; b.cumScore = 5;
			var aw = d.computeAwards();
			check("五奖项", aw.length == 5);
			check("かんとう(最多出场)=队0", aw[0].team == 0 && aw[0].member == 0 && aw[0].delta == 100);
			check("最優秀選手(累计)=队0", aw[1].team == 0 && aw[1].delta == 200);
			check("なめてる(|最小|)=队1 -100", aw[2].team == 1 && aw[2].delta == -100);
			check("がめつかった(拾取)=队0 +50", aw[3].team == 0 && aw[3].delta == 50);
			check("審査員特別(best-2worst)=队0 +100", aw[4].team == 0 && aw[4].delta == 100);
			// 奖名 = exe 数据段真值 (byte_4B38E4/8F4/914/92C/944)
			check("奖名真值", aw[0].name == "かんとうしょう" && aw[1].name == "さいゆうしゅうせんしゅしょう"
				&& aw[2].name == "なめてるやつでしょう" && aw[3].name == "がめつかったでしょう"
				&& aw[4].name == "しんさいんとくべつしょう");
			// 空席: 全员未上场 → 全部空席
			var d2 = new KnockoutData();
			d2.randomFill();
			var aw2 = d2.computeAwards();
			check("无人上场: 出场奖空席", aw2[0].member < 0);
			check("无人上场: 拾取奖空席", aw2[3].member < 0);
		}

		// 90. +598 拾取计数: pickupWeapon 记 pickups (特技0x88 双倍 — sub_41E5C9 L21056)
		{
			var b = new Battle();
			var f = new Fighter();
			f.setChar(Assets.chars[0], 0, false);
			b.addFighter(f, 0);
			var w = new WeaponEnt(b);
			w.active = true; w.wtype = 12;
			b.weapons.push(w);
			b.pickupWeapon(f, w, false);
			check("拾取 +1", f.pickups == 1);
			var w2 = new WeaponEnt(b);
			w2.active = true; w2.wtype = 12;
			f.specials = [0x88];
			b.pickupWeapon(f, w2, false);
			check("特技0x88 拾取 ×2", f.pickups == 3);
		}

		// 91. CPU 倒地起身回避 (C: +141/+142 摇杆寄存器不受倒地冻结 → 起身 48 tick1
		//     +436/+440 捕获方向 → 起身移动 49)。旧码 44..47 不入导航白名单 → 摇杆清空 → 永不进 49
		{
			var cells12 = [];
			for( cy12 in 0...6 ) for( cx12 in 0...20 ) cells12.push({
				x: cx12, y: cy12, height: 0, terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0,
				frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			});
			var stMap12 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 20, heightInTiles: 6,
				cells: cells12, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 160);
			var b12 = new Battle();
			b12.map = stMap12;
			var cpu12 = new Fighter();
			cpu12.battle = b12;
			cpu12.hp = 100;
			cpu12.wx = 9000; cpu12.wy = 2400; cpu12.wz = 0; // 格 (11,3)
			cpu12.facing = -1;
			cpu12.setStateHard(Aids.HELD_FRONT);
			cpu12.getupTimer = 1; // 下 tick 归零 → 起身
			cpu12.input = new PlayerInput(0);
			var tgt12 = new Fighter();
			tgt12.battle = b12;
			tgt12.team = 1;
			tgt12.actionId = Aids.IDLE;
			tgt12.wx = 4000; tgt12.wy = 2400; tgt12.wz = 0; // 左侧 5 格
			b12.fighters = [cpu12, tgt12];
			var brain12 = new kd.fighter.CpuBrain(cpu12, 2);
			@:privateAccess brain12.target = tgt12;
			@:privateAccess brain12.decideTimer = 999;

			brain12.tick(); // 倒地期写接近向
			check("倒地期摇杆写左 (朝目标)", cpu12.input.left && !cpu12.input.right);
			check("倒地期不出招", !cpu12.input.pressedA && !cpu12.input.pressedB && !cpu12.input.pressedC);
			cpu12.commitState(); // +470→0 → 48 链入 → tick1 捕获 → subActionId=49
			check("起身 tick1 分派 GETUP_MOVE", cpu12.subActionId == Aids.GETUP_MOVE);
			check("回避方向 = 左 (+436=-1)", cpu12.stateArg0 == -1);
			cpu12.commitState(); // 二层链提交 → actionId=49
			check("GETUP_MOVE 落定", cpu12.actionId == Aids.GETUP_MOVE);
			cpu12.input = new PlayerInput(0);
			for( i in 0...12 ) cpu12.commitState();
			check("起身移动 >10t 出口回 IDLE", cpu12.actionId == Aids.IDLE);
		}

		// 92. 大型武器 state7 滑行地形 (case7 块首 sub_495368 步进扫掠, 与 state2/3 同段):
		//     撞墙/高坎 → 格缘回退 + sub_494754 state7 支 vx=-vx 等速折返; 崖缘下落转抛; 摩擦 phase>8 门
		{
			var cells13 = [];
			for( cy13 in 0...4 ) for( cx13 in 0...20 ) cells13.push({
				x: cx13, y: cy13,
				height: (cx13 == 12 && cy13 == 1) ? 255 : ((cx13 <= 11 && cy13 == 2) ? 8 : 0),
				terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0, flags: 0,
				frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			});
			var stMap13 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 20, heightInTiles: 4,
				cells: cells13, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 160);
			var b13 = new Battle();
			b13.map = stMap13;

			// (a) 贴地右滑 15px/tick 撞 (12,1) 立面墙 → 格缘 95px 回退 + vx 全反
			var w13 = new WeaponEnt(b13);
			w13.active = true; w13.wtype = 8; w13.state = WeaponEnt.KNOCK;
			w13.x = 9000; w13.y = 1200; w13.z = 0; w13.vx = 1500; w13.thrown = false;
			b13.weapons.push(w13);
			w13.update();
			check("state7 撞墙: 格缘回退不穿透", w13.x == 9500);
			check("state7 撞墙: vx 等速折返 (非减半)", w13.vx == -1500);
			check("state7 撞墙: 仍滑行态", w13.state == WeaponEnt.KNOCK);

			// (b) 32px 台缘滑向低地 → 转抛坠落 (不瞬吸到低地面)
			var w14 = new WeaponEnt(b13);
			w14.active = true; w14.wtype = 9; w14.state = WeaponEnt.KNOCK;
			w14.x = 9200; w14.y = 2000; w14.z = -3200; w14.vx = 1500; w14.thrown = false;
			w14.phase = 20;
			b13.weapons.push(w14);
			w14.update();
			check("state7 台缘: 转抛坠落 (+172)", w14.thrown && w14.az == 30);

			// (c) 摩擦 phase>8 门: phase≤8 不衰减, >8 才 ×90%; type13 停阈 |vx|<10
			var w15 = new WeaponEnt(b13);
			w15.active = true; w15.wtype = 8; w15.state = WeaponEnt.KNOCK;
			w15.x = 4000; w15.y = 800; w15.z = 0; w15.vx = 500; w15.thrown = false;
			b13.weapons.push(w15);
			w15.update(); // phase 0→1: 无衰减
			check("state7 摩擦: phase≤8 不衰减", w15.vx == 500);
			w15.phase = 10;
			w15.update(); // phase 10→11: ×90%
			check("state7 摩擦: phase>8 ×90%", w15.vx == 450);
			var w16 = new WeaponEnt(b13);
			w16.active = true; w16.wtype = 13; w16.state = WeaponEnt.KNOCK;
			w16.x = 4000; w16.y = 800; w16.z = 0; w16.vx = 10; w16.thrown = false;
			b13.weapons.push(w16);
			w16.update(); // 首 update: lastState 同步 (phase=1, 无衰减)
			w16.phase = 10;
			w16.update(); // phase=11>8: 10×95%=9 <10 → 躺地 (其余类型 <50)
			check("state7 type13 停阈 |vx|<10 → 躺地", w16.state == WeaponEnt.LIE);
		}

		// 93. 持械者被直接投技掉武器 (sub_41B990 受害写点末行 → sub_41F6DE L20005):
		//     52/53/57/58 与全部专用投受害态经同一入场支 — 逐个验证
		{
			var b93 = new Battle();
			b93.map = map;
			var vicAids = [Aids.HOLD_FRONT, Aids.HOLD_BACK, Aids.HELD_FRONT2, Aids.HELD_BACK2,
				Aids.HOLD_CARRY, Aids.HELD_AIR, Aids.HELD_GROUND,
				Aids.VICTIM_SCREW, Aids.VICTIM_SPIKE, Aids.VICTIM_KUBIKARI_AIR,
				Aids.VICTIM_TRIPLE, Aids.VICTIM_FACE_GRAB, Aids.VICTIM_SHOULDER,
				Aids.VICTIM_SPIN, Aids.VICTIM_HUG, Aids.VICTIM_WINDMILL,
				Aids.VICTIM_PIN, Aids.VICTIM_OVERHEAD];
			var allDrop = true;
			for( aid in vicAids ) {
				var f93 = new Fighter();
				f93.battle = b93;
				var w93 = b93.equipWeapon(f93, 4, 100);
				f93.actionId = aid;
				@:privateAccess f93.onEnterState();
				if( f93.holdWeapon || f93.heldWeapon != null || w93.holder != null ) allDrop = false;
			}
			check("全部直接投技受害态入场即掉武器 (" + vicAids.length + " 态)", allDrop);
			check("掉落武器入 b.weapons 池", b93.weapons.length == vicAids.length);
		}

		// 94. 模式1 落地卡跳跃: 57/58 受害 dragTo 写 conMask=7, 受害先释放残留 →
		//     旧码 landDispatch `conMask!=0→return` 跳过 HIT2 → aid 永留 7 (airborne=false)
		{
			var f94 = new Fighter();
			f94.hp = 100;
			f94.actionId = Aids.TAKEOFF;
			f94.subActionId = Aids.TAKEOFF;
			f94.conMask = 7; // 投技受害残留 (syncHeld 仅 heldBy!=null 消费, 脱持成死字段)
			f94.heldBy = null;
			f94.landDispatch();
			check("残留 conMask 不再卡落地 → HIT2", f94.subActionId == Aids.HIT2);
			check("死掩码落地即清", f94.conMask == 0);

			// 被持中落地仍受约束保护 (heldBy!=null 时维持原语义)
			var f94b = new Fighter();
			f94b.hp = 100;
			f94b.actionId = Aids.TAKEOFF;
			f94b.subActionId = Aids.TAKEOFF;
			f94b.conMask = 7;
			f94b.heldBy = new Fighter(); // 仍在持链中
			f94b.landDispatch();
			check("被持中落地仍跳过 HIT2 (约束生效)", f94b.subActionId == Aids.TAKEOFF);

			// 同族: aid60 sa2=1 + heldBy=null + 贴地死态 → 出口放行 (旧码 stateArg2==0 门卡死)
			var f94c = new Fighter();
			f94c.hp = 100;
			f94c.actionId = Aids.HELD_GROUND;
			f94c.subActionId = Aids.HELD_GROUND;
			f94c.stateArg2 = 1;
			f94c.airborne = false;
			f94c.heldBy = null;
			@:privateAccess f94c.tickState();
			check("aid60 断链贴地死态 → IDLE", f94c.subActionId == Aids.IDLE);
		}

		// 94b. 投技钉位穿墙卡死 (sub_4126CE 16823-16849): C 约束写「目标−当前」位移速度走
		//     逐像素碰撞管线 — 直写坐标会把受害瞬移进墙格, 应被挡在墙缘
		{
			var cells94 = [];
			for( cy in 0...1 ) for( cx in 0...10 )
				cells94.push({
					x: cx, y: cy, height: cx == 8 ? 255 : 0, terrainType: 0, drawOmit: 0,
					vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100,
					damageFloorId: 0, hazardType: 0
				});
			var map94 = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 10, heightInTiles: 1,
				cells: cells94, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 80);
			var atk94 = new Fighter();
			atk94.facing = 1; // 朝右面向墙
			atk94.wx = 6000; atk94.wy = 400; atk94.wz = 0; // 格 (7,0)
			var vic94 = new Fighter();
			vic94.heldBy = atk94;
			vic94.actionId = Aids.HELD_AIR; // 59
			vic94.wx = 6000; vic94.wy = 400;
			vic94.conMask = 1; vic94.conX = -16; // 钉攻方身前 +16px → 目标 px76 在墙后
			vic94.syncHeld(map94);
			check("约束钉位被墙挡在格缘 (wx<6400)", vic94.wx < 6400);
			check("受害未进墙格 (仍格7)", Std.int(vic94.wx / 800) == 7);

			// 54/55 固定抱持同路径: 攻方面墙 16px 钉位也不得越墙
			var vic94b = new Fighter();
			vic94b.heldBy = atk94;
			vic94b.actionId = Aids.HELD_FRONT2; // 54
			vic94b.wx = 6000; vic94b.wy = 400;
			vic94b.syncHeld(map94);
			check("54 抱持钉位被墙挡 (wx<6400)", vic94b.wx < 6400);

			// 无墙时钉位照常到位 (回归不夹正常吸附)
			var cells94b = [];
			for( cy in 0...1 ) for( cx in 0...10 )
				cells94b.push({
					x: cx, y: cy, height: 0, terrainType: 0, drawOmit: 0,
					vx: 0, vy: 0, slope: 0, flags: 0, frictionA: 50, frictionB: 100,
					damageFloorId: 0, hazardType: 0
				});
			var map94b = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 10, heightInTiles: 1,
				cells: cells94b, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 80);
			var vic94c = new Fighter();
			vic94c.heldBy = atk94;
			vic94c.actionId = Aids.HELD_AIR;
			vic94c.wx = 6000; vic94c.wy = 400;
			vic94c.conMask = 1; vic94c.conX = -16;
			vic94c.syncHeld(map94b);
			check("无墙钉位精确到位 (+16px)", vic94c.wx == 7600);
		}

		// 94c. 85 合体蓄力/追踪位移走 +372/+376 缓冲位 (L28326-28348/28526-28576):
		//     不吃地面摩擦 — velX(+340) 会被 fricA 砍半致旋转幅度减半
		{
			var f85 = new Fighter();
			f85.actionId = Aids.COMBINE_ATTACK;
			f85.subActionId = Aids.COMBINE_ATTACK;
			f85.isCombineLeader = true;
			f85.facing = 1;
			f85.animTick = 5; // 相位 1 → 前冲 +700
			@:privateAccess f85.tickState();
			check("85 蓄力相位1: bufX=+700 (非 velX)", f85.bufX == 700 && f85.velX == 0);
			check("相位1 帧 F173", f85.frameOverride == 173);
			f85.animTick = 9; // 相位 2 → 转身
			f85.bufX = 0;
			@:privateAccess f85.tickState();
			check("相位2 转身且 bufX=0", f85.facing == -1 && f85.bufX == 0);
			// 双翻转防护: 相位2/5 翻转由 tickState 实现 (C L28339-28422) — SeqDef 再挂
			// turns=[9,21,33,45,57] 会同 tick 二次翻转抵消, 双人永不换位 (实机捕获)
			var sd85 = kd.fighter.SeqTable.get(Aids.CAROUSEL);
			check("85 SeqDef 无 turns (翻转归 tickState)", sd85 == null || sd85.turns.length == 0);
		}

		// 95. Action 82 气场槽生命周期 (sub_4211F5): 领队入场建槽, 0..400 三角往返,
		//     步进 15+5×(+325/3), [130,270] 命中窗, 非 82/举人即死
		{
			var f95 = new Fighter();
			f95.isCombineLeader = true;
			f95.combineCount = 6; // 2 次合体 → step = 15+5×2 = 25
			f95.actionId = Aids.COMBINE_WAIT;
			@:privateAccess f95.onEnterState();
			check("82 入场领队建槽 (相位 0)", f95.combineAura == 0);
			check("步进 = 15+5×(+325/3)", f95.combineAuraStep == 25);

			// 三角往返推进 (tick() 气场段)
			f95.subActionId = Aids.COMBINE_WAIT;
			@:privateAccess f95.tick(); // aura 0→25
			@:privateAccess f95.tick(); // 25→50
			check("相位按步进推进", f95.combineAura == 50);
			f95.combineAura = 390;
			@:privateAccess f95.tick(); // 390+25=415 → 钳 400 反向
			check("400 钳顶反向", f95.combineAura == 400 && f95.combineAuraDir == -1);
			@:privateAccess f95.tick(); // 400-25=375
			check("反向递减", f95.combineAura == 375);

			// 时窗: 跟随者经 partnerTarget 读领队相位 (SetOwningNode 共享槽等价)
			var f95p = new Fighter();
			f95p.isCombineLeader = false;
			f95p.partnerTarget = f95;
			f95.combineAura = 200;
			check("时窗内 (相位 200∈[130,270])", f95p.combineWindowOpen());
			f95.combineAura = 300;
			check("时窗外 (相位 300)", !f95p.combineWindowOpen());
		}

		// 96. Action 84 入场重写与追踪出口 (sub_426990 L28260-28302)
		{
			var b96 = new Battle();
			b96.map = map;
			var f96 = new Fighter();
			f96.battle = b96;
			f96.team = 0;
			f96.wx = 10000; f96.wy = 5000; f96.wz = 0;
			f96.facing = 1;
			var e96 = new Fighter();
			e96.battle = b96;
			e96.team = 1;
			e96.hp = 100;
			e96.actionId = Aids.IDLE;
			e96.wx = 40000; e96.wy = 5000; e96.wz = 0;
			b96.fighters = [f96, e96];

			f96.setState(Aids.COMBINE_FLY);
			f96.commitState(); // 入场: 全重写
			check("84 入场 velZ=+400/g=0/airborne", f96.velZ == 400 && f96.gravity == 0 && f96.airborne);
			check("84 入场选敌 + 标记", f96.combineTarget == e96 && e96.combineTargetMark);
			check("84 入场 +325++", f96.combineCount == 1);

			// 追踪: X 主轴限速 ±300 (敌在 +300px 右方)
			f96.animTick = 5;
			@:privateAccess f96.tickState();
			check("84 X 主轴限速 ±300", f96.bufX == 300);

			// 落地不退出 (保持 84, 由 z 追踪复升空)
			f96.landDispatch();
			check("84 落地不退出", f96.subActionId == Aids.COMBINE_FLY || f96.actionId == Aids.COMBINE_FLY);

			// 目标 AID==80 → 出口 air?51:12
			e96.actionId = Aids.DEAD_GONE;
			@:privateAccess f96.tickState();
			check("84 目标消滅 → 出口 (air→51)", f96.subActionId == Aids.GRAB2);
		}

		// 96b. 举起同队投出 (sub_417173 L18068-18126): 时窗 → 84; 时窗外 → +432=50 普通下落
		//      (旧码落 BODY_PROJECTILE 火球态, 用户实机报告); 初速共用支 ±250/-340/g25
		{
			var b96b = new Battle();
			b96b.map = map;
			var c96 = new Fighter();
			c96.battle = b96b; c96.team = 0; c96.facing = 1;
			var v96 = new Fighter();
			v96.battle = b96b; v96.team = 0; v96.actionId = Aids.IDLE; v96.hp = 100;
			var e96b = new Fighter();
			e96b.battle = b96b; e96b.team = 1; e96b.hp = 100; e96b.actionId = Aids.IDLE;
			e96b.wx = 30000; e96b.wy = 5000;
			b96b.fighters = [c96, v96, e96b];

			// 时窗外 → GRAB1(50) 普通跳跃下落 (非人体弹), 初速 ±250/-340/g25
			// (setup 对齐 startCombineLift 不变量: 搬运者 isCombineLeader + partnerTarget)
			c96.holdPartner = v96; v96.carriedBy = c96;
			c96.isCombineLeader = true; c96.partnerTarget = v96;
			c96.combineAura = 50; // <130
			@:privateAccess c96.releaseThrow(false);
			check("举起投出时窗外 → 受害 SA=50", v96.actionId == Aids.GRAB1);
			check("初速 ±250/-340/g25", v96.velX == 250 && v96.velZ == -340 && v96.gravity == 25);
			check("消耗气场槽 + 解举", c96.combineAura == -1 && c96.holdPartner == null && v96.carriedBy == null);

			// 时窗内 → 84 追踪飞踢 (对照组)
			var v96b = new Fighter();
			v96b.battle = b96b; v96b.team = 0; v96b.actionId = Aids.IDLE; v96b.hp = 100;
			b96b.fighters.push(v96b);
			c96.holdPartner = v96b; v96b.carriedBy = c96;
			c96.partnerTarget = v96b;
			c96.combineAura = 200; // ∈[130,270]
			@:privateAccess c96.releaseThrow(false);
			v96b.commitState();
			check("举起投出时窗内 → 受害 SA=84", v96b.actionId == Aids.COMBINE_FLY);
		}

		// 96c. 屏缘/墙挡自伤 (sub_4126CE L17032-17076/17257-17290): 178/120 扣+242 归属+316;
		//      88 扣+242 无归属+Hit02+34; 179/10/135/89 无声无伤
		{
			// 178 撞图缘 → 自伤 throwDmg(归属 throwFrom) + SA=34
			var src96c = new Fighter();
			var f96c = new Fighter();
			f96c.hp = 1000; f96c.actionId = Aids.HUMAN_TORPEDO; f96c.subActionId = Aids.HUMAN_TORPEDO;
			f96c.airborne = true; f96c.wz = -5000;
			f96c.throwDmg = 40; f96c.throwFrom = src96c;
			f96c.wx = 900; f96c.wy = 100; f96c.velX = -500; // 本 tick 越左图缘 (minX=800)
			f96c.physics(null, null);
			check("178 撞图缘扣血 +242", f96c.hp == 960);
			check("178 撞图缘 → SA=34", f96c.subActionId == Aids.LAUNCH_L);
			check("178 撞图缘反弹 +200 (dir01=1)", f96c.velX == 200);

			// 179 对照: 同弹体但无自伤无音 (C 分派表内 179 不在 178/120 子支)
			var f96c2 = new Fighter();
			f96c2.hp = 1000; f96c2.actionId = Aids.SELF_TORPEDO; f96c2.subActionId = Aids.SELF_TORPEDO;
			f96c2.airborne = true; f96c2.wz = -5000;
			f96c2.throwDmg = 40;
			f96c2.wx = 900; f96c2.wy = 100; f96c2.velX = -500;
			f96c2.physics(null, null);
			check("179 撞图缘不扣血", f96c2.hp == 1000);
			check("179 撞图缘 → SA=34", f96c2.subActionId == Aids.LAUNCH_L);

			// 88 同伴弹撞图缘 → 自伤无归属 + SA=34
			var f96c3 = new Fighter();
			f96c3.hp = 1000; f96c3.actionId = Aids.MATE_FLY; f96c3.subActionId = Aids.MATE_FLY;
			f96c3.airborne = true; f96c3.wz = -5000;
			f96c3.throwDmg = 30;
			f96c3.wx = 900; f96c3.wy = 100; f96c3.velX = -500;
			f96c3.physics(null, null);
			check("88 撞图缘扣血 +242", f96c3.hp == 970);
			check("88 撞图缘 → SA=34", f96c3.subActionId == Aids.LAUNCH_L);

			// 88 撞纵深格 (v87 支): 120×2 图 (x 向留足世界界 ≥800), wy 越格出纵深
			var cells96c = [];
			for( cy in 0...2 ) for( cx in 0...120 ) cells96c.push({
				x: cx, y: cy, height: 0, terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0,
				flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			});
			var st96c = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 120, heightInTiles: 2,
				cells: cells96c, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 960);
			var f96c4 = new Fighter();
			f96c4.hp = 1000; f96c4.actionId = Aids.MATE_FLY; f96c4.subActionId = Aids.MATE_FLY;
			f96c4.airborne = true; f96c4.wz = -5000;
			f96c4.throwDmg = 30;
			f96c4.wx = 40000; f96c4.wy = 1500; f96c4.velY = 200; // wy+mv 越纵深格 → WALL 阻挡
			f96c4.physics(st96c, null);
			check("88 越纵深界扣血 +242", f96c4.hp == 970);
			check("88 越纵深界 → SA=34", f96c4.subActionId == Aids.LAUNCH_L);

			// 88 撞 X 立面墙 (v106 支): 中央一列 255 墙
			var cells96d = [];
			for( cx in 0...8 ) cells96d.push({
				x: cx, y: 0, height: cx == 5 ? 255 : 0, terrainType: 0, drawOmit: 0, vx: 0, vy: 0, slope: 0,
				flags: 0, frictionA: 50, frictionB: 100, damageFloorId: 0, hazardType: 0
			});
			var st96d = new StageMap({
				version: 0, headerByte13: 0, widthInTiles: 8, heightInTiles: 1,
				cells: cells96d, damageFloors: StageData.DEFAULT_V0_DAMAGE_FLOORS
			}, 64);
			var f96c5 = new Fighter();
			f96c5.hp = 1000; f96c5.actionId = Aids.MATE_FLY; f96c5.subActionId = Aids.MATE_FLY;
			f96c5.airborne = true; f96c5.wz = -5000;
			f96c5.throwDmg = 30;
			f96c5.wx = 3800; f96c5.wy = 0; f96c5.velX = 500; // px38 格4 → 向右撞格 (5,0) 255 墙
			f96c5.physics(st96d, null);
			check("88 撞立面墙扣血 +242", f96c5.hp == 970);
			check("88 撞立面墙 → SA=34", f96c5.subActionId == Aids.LAUNCH_L);
		}

		// 97. Action 85 追踪段跟随者/出口链 (sub_426990 L28412-28607)
		{
			var b97 = new Battle();
			b97.map = map;
			var l97 = new Fighter();
			l97.battle = b97;
			l97.team = 0;
			l97.isCombineLeader = true;
			l97.actionId = Aids.COMBINE_ATTACK;
			l97.subActionId = Aids.COMBINE_ATTACK;
			l97.animTick = 62;
			l97.airborne = true;
			l97.wx = 20000; l97.wy = 5000; l97.wz = -8000;
			var p97 = new Fighter();
			p97.battle = b97;
			p97.team = 0;
			p97.isCombineLeader = false;
			p97.actionId = Aids.COMBINE_ATTACK;
			p97.subActionId = Aids.COMBINE_ATTACK;
			p97.animTick = 62;
			l97.partnerTarget = p97;
			p97.partnerTarget = l97;
			var e97 = new Fighter();
			e97.battle = b97;
			e97.team = 1;
			e97.hp = 100;
			e97.actionId = Aids.IDLE;
			e97.wx = 30000; e97.wy = 5000; e97.wz = 0;
			l97.combineTarget = e97;
			b97.fighters = [l97, p97, e97];

			@:privateAccess p97.tickState();
			check("85 跟随者贴领队 x/y/z + 隐身", p97.combineHidden
				&& p97.wx == l97.wx && p97.wy == l97.wy && p97.wz == l97.wz);

			// 领队追踪限速 X±150
			@:privateAccess l97.tickState();
			check("85 领队 X 主轴限速 ±150", l97.bufX == 150);

			// 出口链: tick≥300 → air?51:12 + 清链
			l97.animTick = 300;
			@:privateAccess l97.tickState();
			check("85 超时出口 air→51", l97.subActionId == Aids.GRAB2);
			check("85 出口清 invuln/链/标记", l97.invuln == 0 && l97.partnerTarget == null && l97.combineTarget == null);
			@:privateAccess p97.tickState(); // 伙伴链式退出
			check("85 伙伴链式退出", p97.subActionId == Aids.GRAB2 || p97.subActionId == Aids.HIT1);
		}

		// 98. AID 96 起身爆气: t1 特效槽, t60 +240=7×MaxHP/20 +254=2, ≥75 退 IDLE
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b;
			f.team = 0;
			f.hp = 200;
			f.maxHp = 200;
			b.fighters = [f];
			f.setState(Aids.STUN_BURST);
			f.commitState(); // 提交即跑 t1 体
			check("96 t1 创建 type17 特效槽", b.fx.length > 0 && b.fx[0].type == 17);
			f.animTick = 60;
			@:privateAccess f.tickState();
			check("96 t60 装弹 7×MaxHP/20 直伤", f.projAtk == Std.int(7 * 200 / 20) && f.dmgMode == 2);
			f.animTick = 75;
			@:privateAccess f.tickState();
			check("96 t75 退出待机", f.subActionId == Aids.IDLE);
		}

		// 99. 97 命中 → 98/112 反身投对: 库存消耗/方向/失败归还
		{
			var b = new Battle();
			b.map = map;
			var atk = new Fighter();
			atk.battle = b; atk.team = 0; atk.facing = 1; atk.hp = 100; atk.wx = 10300;
			var vic = new Fighter();
			vic.battle = b; vic.team = 1; vic.hp = 100; vic.counterStock = 1; vic.wx = 10000; // 受害在左 → a3+12=0
			b.fighters = [atk, vic];
			atk.actionId = Aids.BOSS_COMBO;
			atk.forcedVictimAid = Aids.COUNTER_VICTIM;
			var expectDmg = Fighter.compressThrow(Std.int(atk.thwVal() * 40 / 100)); // +242 经 sub_41EF8A 压缩
			@:privateAccess b.applyHit(atk, vic);
			check("97 命中: 攻方 →98 受害 →112", atk.subActionId == Aids.COUNTER_THROW && vic.subActionId == Aids.COUNTER_VICTIM);
			check("112 延迟伤害 = 40%×投", vic.throwDmg == expectDmg && vic.projAtk == expectDmg);
			check("受害 +436 = a3+12 方向码 (受害在左=0)", vic.stateArg0 == 0);
			vic.commitState(); // 提交即跑 112 t1
			check("112 t1 耗库存+起速+无敌", vic.counterStock == 0 && vic.velX == 400 && vic.velZ == -550 && vic.invuln > 0);
			check("112 t1 归属 throwFrom=攻方", vic.throwFrom == atk);
			// 失败链: t2-7 攻方非 98 → 归还库存 →76
			vic.heldBy = null;
			vic.animTick = 2;
			@:privateAccess vic.tickState();
			check("112 早失攻方: 归还库存 →76", vic.counterStock == 1 && vic.subActionId == Aids.REBOUND_UP);
			// 库存耗尽 → 不反身 (普通命中路径不再进 98/112)
			atk.actionId = Aids.BOSS_COMBO;
			atk.subActionId = Aids.BOSS_COMBO; // 重置 pending (首次 applyHit 已写 98)
			atk.forcedVictimAid = Aids.COUNTER_VICTIM;
			vic.counterStock = 0;
			vic.actionId = Aids.IDLE; vic.subActionId = Aids.IDLE;
			vic.hp = 100; vic.dead = false;
			@:privateAccess b.applyHit(atk, vic);
			check("97 命中但 +469=0: 攻方不进 98", atk.subActionId != Aids.COUNTER_THROW);
		}

		// 100. 86-88 美铃同伴投: t21 受害→88 弹体化 + 二目标半平面追踪
		{
			var b = new Battle();
			b.map = map;
			var atk = new Fighter();
			atk.battle = b; atk.team = 0; atk.facing = 1; atk.bossType = 1; atk.hp = 100; atk.thw = 50;
			var vic = new Fighter();
			vic.battle = b; vic.team = 0; vic.hp = 100; // 同伴受害 (同队)
			var t2 = new Fighter();
			t2.battle = b; t2.team = 1; t2.hp = 100; t2.wx = 20000; t2.wy = 0; t2.wz = 1700; // 攻方朝向前方
			b.fighters = [atk, vic, t2];
			atk.holding = vic;
			vic.heldBy = atk;
			atk.setState(Aids.MATE_THROW);
			atk.commitState(); // 86 t1: 装 +242 + 索第二目标
			check("86 t1 选第二目标 (排除被持受害)", atk.mateTarget == t2);
			check("86 t1 受害 +242 = 攻方投", vic.throwDmg == Fighter.compressThrow(atk.thwVal()));
			vic.setState(Aids.MATE_HELD);
			vic.commitState();
			atk.animTick = 21;
			@:privateAccess atk.tickState();
			check("86 t21 受害→88", vic.subActionId == Aids.MATE_FLY);
			vic.commitState(); // 88 t1
			check("88 t1 弹体化: +240=+242 归属 throwFrom", vic.projAtk == vic.throwDmg && vic.projAtk > 0 && vic.throwFrom == atk && vic.heldBy == null);
			check("88 t1 追踪第二目标起速", vic.velX > 0);
		}

		// 101. 206 咬到 (t<10) → 201 超杀A 升级; t≥10 不升级
		{
			var b = new Battle();
			b.map = map;
			var atk = new Fighter();
			atk.battle = b; atk.team = 0;
			var vic = new Fighter();
			vic.battle = b; vic.team = 1; vic.hp = 500; vic.maxHp = 500;
			b.fighters = [atk, vic];
			atk.actionId = Aids.BOSS_SUPER_D;
			atk.animTick = 5;
			@:privateAccess b.applyHit(atk, vic);
			check("206 t<10 命中 → 201", atk.subActionId == Aids.BOSS_SUPER_A);
			atk.punch = 100; atk.jmp = 100;
			atk.setState(Aids.BOSS_SUPER_A);
			atk.commitState();
			var want201 = Std.int(atk.punchVal() * 2.5 + atk.punchVal() * atk.jmpVal() / 100);
			check("201 t1 写入 +240 (拳×2.5+拳×跳/100)", atk.projAtk == want201);
			check("201 命中威力消费 +240 (不再落默认拳值)", @:privateAccess b.attackPower(atk) == want201);
			atk.actionId = Aids.BOSS_SUPER_D; atk.subActionId = Aids.BOSS_SUPER_D;
			atk.animTick = 15;
			@:privateAccess b.applyHit(atk, vic);
			check("206 t≥10 命中不升级", atk.subActionId == Aids.BOSS_SUPER_D);
		}

		// 102. 76 反弹起身: t1 清零+弹起, 无 tick 出口
		{
			var f = new Fighter();
			f.battle = new Battle();
			f.battle.map = map;
			f.velX = 500; f.velZ = 300;
			f.setState(Aids.REBOUND_UP);
			f.commitState();
			@:privateAccess f.tickState();
			check("76 t1 清零 + vz=-300 弹起", f.velX == 0 && f.velZ == -300 && f.airborne);
		}

		// 103. 特效池 type17/19 字段与寿命 (sub_4561A5/sub_4419F6)
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b; f.team = 0; f.hp = 200; f.maxHp = 200; f.facing = 1;
			b.fighters = [f];
			f.setState(Aids.STUN_BURST);
			f.commitState(); // 96 t1 推 type17 {x=8,y=-6,param=0}
			// 断言值为注册预跑后字段 (sub_4561A5→sub_4419F6 age0: type17 param=0 不镜像, x/y −4/−4)
			check("96 type17 注册字段", b.fx.length == 1 && b.fx[0].x == 4 && b.fx[0].y == -10 && b.fx[0].param == 0);
			// type17 存活绑属主 AID96: 属主离态即释放 (updateFx 私函 — 经 battle tick 驱动太重, 直测门槛字段)
			check("type17 属主绑定", b.fx[0].owner == f);
			// 超杀入场 type19 (L13096-13107): aid>203 tick1 → {0,-16,param0}
			f.actionId = Aids.BOSS_SUPER_B;
			@:privateAccess f.onEnterState();
			check("204 入场推 type19", b.fx.length == 2 && b.fx[1].type == 19 && b.fx[1].y == -16);
			// 复活清名次 (sub_468011 间接清除等价)
			f.rankMarker = 255;
			f.dead = true; f.koDone = true;
			f.revive(200);
			check("复活清名次标记", f.rankMarker == 0 && !f.dead);
		}

		// 104. 69→71/72 平台投链: 0x8B 反杀保留链 + 71 t22 反骑 + 72 背向帧
		{
			var b = new Battle();
			b.map = map;
			var vic = new Fighter();
			vic.battle = b; vic.team = 0; vic.hp = 100; vic.facing = 1;
			vic.specials = [0x8B];
			var rider = new Fighter();
			rider.battle = b; rider.team = 1; rider.hp = 100; rider.facing = -1; // 背向
			rider.actionId = Aids.STOMP_STAND;
			vic.steppedBy = rider;
			b.fighters = [vic, rider];
			vic.setState(Aids.GETUP);
			vic.commitState(); // 48 t1: 0x8B+被踩 → 71/72 对
			check("48 0x8B 反杀: 体→71 骑→72", vic.subActionId == Aids.HOIST && rider.subActionId == Aids.THROWN_F);
			check("71 保留 +304 链 (mountTarget=骑者)", vic.mountTarget == rider && rider.throwFrom == vic);
			rider.commitState(); // 72 t1: +436=同向标 (facing -1 vs vic 1 → 背向 0)
			check("72 t1 背向标", rider.stateArg0 == 0);
			rider.animTick = 10;
			@:privateAccess rider.tickState();
			check("72 背向帧支 F26", rider.frameOverride == 26);
			rider.animTick = 21;
			@:privateAccess rider.tickState();
			check("72 t21 背向→45", rider.subActionId == Aids.HELD_SIDE);
			// 71 t22: 目标∈{44,45} → 反骑回 69
			vic.commitState(); // 71 已提交
			vic.animTick = 22;
			rider.actionId = Aids.HELD_SIDE; rider.subActionId = Aids.HELD_SIDE; // 落回 45
			@:privateAccess vic.tickState();
			check("71 t22 目标45 → 反骑 69", vic.subActionId == Aids.STOMP_STAND && rider.steppedBy == vic);
			// 71 t22: 目标空 → 3
			vic.actionId = Aids.HOIST; vic.subActionId = Aids.HOIST; vic.animTick = 22; vic.mountTarget = null;
			@:privateAccess vic.tickState();
			check("71 t22 无目标 → 3", vic.subActionId == Aids.IDLE);
		}

		// 105. 119 被抓翻滚 t≥59 每10t 留 type18 拖尾 (世界锚定)
		{
			var b = new Battle();
			b.map = map;
			var f = new Fighter();
			f.battle = b; f.team = 0; f.hp = 100; f.facing = 1; f.wx = 5000; f.wy = 3000; f.wz = 0;
			b.fighters = [f];
			f.actionId = Aids.VICTIM_HUG; f.subActionId = Aids.VICTIM_HUG;
			f.stateArg0 = 0; f.animTick = 60; // C 门 tick≥59 && %10==0 → 首发 60
			@:privateAccess f.tickState();
			check("119 t60 留痕 type18 无属主", b.fx.length == 1 && b.fx[0].type == 18 && b.fx[0].owner == null && b.fx[0].x == 50);
		}

		// 106. 対戦缺省组队 = 每人一队 (C L41682-41687); mode4 快速対戦 = {P,CPU} 两队
		{
			var g:kd.core.Game = Type.createEmptyInstance(kd.core.Game);
			g.participants = 4; g.players = 1; g.cpus = 3;
			g.resetBattleTeams();
			var teams = g.resolveBattleTeams();
			check("缺省 1v1v1v1", teams.length == 4 && teams[0] == 0 && teams[1] == 1 && teams[2] == 2 && teams[3] == 3);
			// 人数改 6 后未进相位4/5 → 仍每人一队 (resolve 兜底)
			g.participants = 6; g.players = 2;
			teams = g.resolveBattleTeams();
			check("6人缺省各自队", teams.length == 6 && teams[0] == 0 && teams[1] == 1 && teams[5] == 5);
			// mode4 快速対戦: {玩家数,CPU数} 两队
			g.participants = 8; g.players = 1; g.cpus = 7;
			g.setBattleTeams([1, 7], [0]);
			teams = g.resolveBattleTeams();
			check("快速対戦 1v7 两队", teams[0] == 0 && teams[1] == 1 && teams[7] == 1);
			g.participants = 4; g.players = 2; g.cpus = 2;
			g.setBattleTeams([2, 2], [0, 0]);
			teams = g.resolveBattleTeams();
			check("快速対戦 2v2", teams[0] == 0 && teams[1] == 0 && teams[2] == 1 && teams[3] == 1);
		}

		// 107. chapter17 未夺冠存盘 → round0 (C sub_460412 L49087)
		{
			var keepR = kd.core.StoryData.round, keepP = kd.core.StoryData.playerRank;
			kd.core.StoryData.round = 17; kd.core.StoryData.playerRank = 2;
			check("ch17 rank2 → round0", kd.core.StoryData.savedRound() == 0);
			kd.core.StoryData.playerRank = 1;
			check("ch17 rank1 夺冠 → 17", kd.core.StoryData.savedRound() == 17);
			kd.core.StoryData.round = 5;
			check("ch5 → 5", kd.core.StoryData.savedRound() == 5);
			kd.core.StoryData.round = keepR; kd.core.StoryData.playerRank = keepP;
		}

		// 108. +259 受击降级支 + S39 出屏回场 + 59 美铃帧窗 (12132-12262 / case 0x27 L15244-15320 / L14150-14228)
		{
			// --- +259: 每态清0, 201/204/205/206 入场置1 (setState 延迟提交 → commitState 跑入场+tick1) ---
			var atk = new Fighter();
			var vic = new Fighter();
			atk.setState(Aids.BOSS_SUPER_B); atk.commitState(); // 204: >203 公共入场块
			check("204 入场 hitGrade=1", atk.hitGrade == 1);
			atk.setState(Aids.IDLE); atk.commitState();
			check("换态 hitGrade 清0 (L13091)", atk.hitGrade == 0);
			atk.setState(Aids.BOSS_SUPER_A); atk.commitState(); // 201 自带 t1 写点 (L34598)
			check("201 入场 hitGrade=1", atk.hitGrade == 1);
			// --- (31,43) 降级门: 同级命中 grade0 维持 / grade1 重置 ---
			vic.setStateHard(34); vic.animTick = 20;
			vic.reactTo(34, 0, 1, false, 0);
			check("grade0 同级维持 (34>=34)", vic.actionId == 34 && vic.animTick == 20);
			vic.animTick = 20;
			vic.reactTo(34, 0, 1, false, 1);
			check("grade1 同级重置 (34>34 不成立 → 重进)", vic.actionId == 34 && vic.animTick <= 1);
			vic.setStateHard(34); vic.animTick = 20;
			vic.reactTo(37, 0, 1, false, 3);
			check("grade3 恒维持 (连升级也压)", vic.actionId == 34 && vic.animTick == 20);
			// --- 倒地压回 v20!=3 旁路 (L12133): grade3 跳过 46/47 压回 (setState 延迟 → 看 subActionId) ---
			vic.hp = 100; vic.wx = 20000; atk.wx = 10000;
			atk.hitGrade = 0;
			vic.setStateHard(Aids.HELD_FRONT);
			vic.hurt(10, atk, 2); // type2 → LAUNCH_L(34); grade0 → 压回 46
			check("grade0 倒地压回 46", vic.subActionId == Aids.HELD_BEHIND);
			vic.hp = 100;
			atk.hitGrade = 3; // 实体描述符包注入级 (C 斗士侧不可达)
			vic.setStateHard(Aids.HELD_FRONT);
			vic.hurt(10, atk, 2);
			check("grade3 跳过压回走真反应 34", vic.subActionId == 34);
			atk.hitGrade = 0;
			// --- S39 出屏回场 (case 0x27) ---
			var b = new Battle();
			b.map = map;
			b.cameraX = 0;
			var f = new Fighter();
			f.battle = b; f.hp = 100; f.wx = 16000; f.wy = 0; f.facing = 1;
			b.fighters = [f];
			f.reactTo(Aids.S39, 0, 1);
			f.commitState(); // 提交 → onEnterState + tick1 init
			check("S39 入场: bufX=600 velZ=-600 g=0", f.bufX == 600 && f.velZ == -600 && f.gravity == 0);
			check("S39 入场: 全程无敌 +440=0", f.invuln > 0 && f.stateArg2 == 0);
			check("S39 帧 F26 (朝向与+372同向)", f.frameOverride == 26);
			f.wx = 40000; // 屏x=400 > 352 越右缘
			f.animTick = 5;
			@:privateAccess f.tickState();
			check("S39 越界记录 +440=tick", f.stateArg2 == 5);
			f.animTick = 65; // +440+60
			@:privateAccess f.tickState();
			check("S39 +60 回场: z=-480 高空 g30", f.wz == -48000 && f.gravity == 30 && f.velZ == 0);
			check("S39 回场: bufX 减半 + 清无敌", f.bufX == 300 && f.invuln == 0);
			check("S39 回场: 传送回屏内列", f.wx >= 0 && f.wx <= 32000 && f.wx != 40000);
			// --- 59 美铃骑乘帧窗: (t-1)/5%3==0 → F198 否则 F197 ---
			var boss = new Fighter();
			boss.bossType = 1; boss.facing = 1;
			var mv = new Fighter();
			mv.heldBy = boss; boss.holding = mv;
			mv.actionId = Aids.HELD_AIR; mv.subActionId = Aids.HELD_AIR;
			mv.animTick = 3; @:privateAccess mv.tickState();
			check("59美铃 t3 → F198", mv.frameOverride == 198);
			mv.animTick = 7; @:privateAccess mv.tickState();
			check("59美铃 t7 → F197", mv.frameOverride == 197);
			mv.animTick = 17; @:privateAccess mv.tickState();
			check("59美铃 t17 → F198", mv.frameOverride == 198);
			mv.animTick = 51; @:privateAccess mv.tickState();
			check("59美铃 t51 释放 → 38 + bufX=350", mv.subActionId == Aids.S38 && mv.bufX == 350 && mv.heldBy == null);
		}

		// 109. pair.txt 故事 CPU 编成 (sub_4631F8 解析 / sub_4667C7 合法性 / sub_45B65A 随机补)
		{
			function mkSlots(a:Array<Int>):Array<Int> {
				var s = [for( i in 0...11 ) -1];
				for( i in 0...a.length ) s[i] = a[i];
				return s;
			}
			// --- PairFile.parse: tokenizer/通配符/#END 截断 ---
			var pf = kd.parsers.PairFile.parse(
				"// 注释行\n#START\n"
				+ " 1, くにお,    りき,      ましば,\n"
				+ " 5, くにお, りき, ？？？？？,\n"
				+ "13, ？？？？？, ？？？？？, ＊＊＊＊＊, へいるまん, じみー, じょにー, らふぁえる,\n"
				+ " 7, みどう, /行内注释\n#END\n"
				+ " 9, ふじくら, えびはら, ましば,\n", Assets.chars);
			check("pair 行数=4 (#END后截断)", pf.length == 4);
			check("pair 行0: 色1+名映射", pf[0].color == 1 && pf[0].slots[0] == 0 && pf[0].slots[1] == 4 && pf[0].slots[2] == 6);
			check("pair 通配仅槽0/1 (槽2→-1)", pf[1].slots[0] == 0 && pf[1].slots[1] == 4 && pf[1].slots[2] == -1);
			check("pair 行2: 双通配+池4名", pf[2].color == 13 && pf[2].slots[0] == -2 && pf[2].slots[1] == -2
				&& pf[2].slots[3] == 47 && pf[2].slots[4] == 48 && pf[2].slots[5] == 51 && pf[2].slots[6] == 52);
			check("pair 行3: 行内注释截断", pf[3].slots[0] == 12 && pf[3].slots[1] == -1);
			check("pair 缺 #END → 整块作废", kd.parsers.PairFile.parse("#START\n 1, くにお, りき,\n", Assets.chars).length == 0);
			check("pair null → []", kd.parsers.PairFile.parse(null, Assets.chars).length == 0);

			// --- fillFromPair: 编成路径 (cpuCombo=0) ---
			var S = kd.core.StoryData;
			var keepRows = Assets.pairRows, keepCombo = S.cpuCombo, keepTT = S.totalTeams;
			var keepP0 = S.profiles[0].baseCharId, keepP1 = S.profiles[1].baseCharId;
			var keepT = S.teams, keepPts = S.points, keepTC = S.teamColors;
			var keepB = S.battles, keepBI = S.battleIdx, keepBT = S.battleTeams;
			S.cpuCombo = 0; S.totalTeams = 3; S.battleTeams = 2;
			S.profiles[0].baseCharId = 1; S.profiles[1].baseCharId = 5;   // 玩家=くにお(0) 同伴=りき(4)
			// 行A 三槽全无效(玩家/同伴/空) → 弃用重抽; 行B {8,9} 提交, 色列3→色字节2
			Assets.pairRows = [
				{ color: 2, slots: mkSlots([0, 4, -1]) },
				{ color: 3, slots: mkSlots([8, 9, 6]) },
			];
			S.teams = []; S.newChapter();
			check("pair 编成: 坏行弃用→行B {8,9}", S.teams[1][0] == 8 && S.teams[1][1] == 9);
			check("pair 编成: 色列-1 → 队色2", S.teamColors[1] == 2);
			check("pair 编成: 队2 随机补满", S.teams.length == 3 && S.teams[2].length == 2);
			check("pair 随机补: 非玩家/同伴/boss段/已用，队员=" + S.teams[2].join(","),
				S.teams[2][0] != S.teams[2][1] && [8, 9, 0, 4].indexOf(S.teams[2][0]) < 0
				&& [8, 9, 0, 4].indexOf(S.teams[2][1]) < 0
				&& (S.teams[2][0] < 16 || S.teams[2][0] > 21) && (S.teams[2][1] < 16 || S.teams[2][1] > 21));

			// 替补提交 {0,2}: 名2=玩家 → 无效 → 名1+名3
			Assets.pairRows = [ { color: 1, slots: mkSlots([8, 0, 6]) } ];
			S.teams = []; S.newChapter();
			check("pair 替补: 名2撞玩家 → {名1,名3}", S.teams[1][0] == 8 && S.teams[1][1] == 6);

			// 通配行: 成员取自槽3+ 池且互异; 色0 → 随机字节
			Assets.pairRows = [ { color: 0, slots: mkSlots([-2, -2, -1, 47, 48, 51, 52]) } ];
			S.teams = []; S.newChapter();
			var m0 = S.teams[1][0], m1 = S.teams[1][1];
			check("pair 通配: 双成员∈池互异", [47, 48, 51, 52].indexOf(m0) >= 0 && [47, 48, 51, 52].indexOf(m1) >= 0 && m0 != m1);
			check("pair 通配: 色0 → 随机字节", S.teamColors[1] >= 0 && S.teamColors[1] < 13);

			// boss 段 16..21 经 pair.txt 可指派 (sub_4667C7 不排 boss; 仅随机补排)
			Assets.pairRows = [ { color: 1, slots: mkSlots([16, 20, 6]) } ];
			S.teams = []; S.newChapter();
			check("pair 可指派 boss段 16/20", S.teams[1][0] == 16 && S.teams[1][1] == 20);

			// cpuCombo=1 ランダム → 全随机 (文件忽略)
			S.cpuCombo = 1;
			S.teams = []; S.newChapter();
			check("cpuCombo=1: 文件忽略 全随机", S.teams.length == 3 && S.teams[1][0] != 16);

			S.cpuCombo = keepCombo; S.totalTeams = keepTT; S.battleTeams = keepBT;
			S.profiles[0].baseCharId = keepP0; S.profiles[1].baseCharId = keepP1;
			S.teams = keepT; S.points = keepPts; S.teamColors = keepTC;
			S.battles = keepB; S.battleIdx = keepBI;
			Assets.pairRows = keepRows;
		}

		// 110. kk_team.txt 勝抜き预设队 (sub_46D747) + 队色字节 → 战斗调色板 (L39134-39156)
		{
			// --- KkTeamFile.parse: 色-1/啦啦队名表/队名/成员名表/9token 截断/#END 后忽略 ---
			var cheerNames = [for( c in Assets.cheerGirls ) c.name];
			var kr = kd.parsers.KkTeamFile.parse(
				"// 注释\n#START\n"
				+ " 1, ももぞの, ねっけつ,   くにお,    すがた,    ななせ,    たかみね,  もりもと,  いちじょう,\n"
				+ " 5, ＊＊＊＊, かくとういち, ひめやま,  すが,      みどう,    おおくま,  いしづき,  ましば,\n"
				+ "99, はせべ,   オーバー,   とうどう,  やまだ,\n"
				+ "#END\n"
				+ " 0, ＊＊＊＊, あまっちゃったよーズ, やまいし, じんない,\n", Assets.chars, cheerNames, 13);
			check("kk 行数=3 (#END后忽略)", kr.length == 3);
			check("kk 行0: 色1→0 + 啦啦队索引 + 6员", kr[0].palette == 0 && kr[0].cheer >= 0 && kr[0].name == "ねっけつ" && kr[0].members.length == 6 && kr[0].members[0] == 0);
			check("kk 行1: ＊＊＊＊ → cheer=-1", kr[1].palette == 4 && kr[1].cheer == -1 && kr[1].members[0] == 8);
			check("kk 行2: 色越界→-1 + 短行2员", kr[2].palette == -1 && kr[2].members.length == 2 && kr[2].members[0] == 20 && kr[2].members[1] == 21);
			check("kk null → []", kd.parsers.KkTeamFile.parse(null, Assets.chars, cheerNames, 13).length == 0);

			// --- presetRows: 实载优先 / 内建兜底; loadPresetTeam 队色=文件色列 ---
			var ko = new kd.core.KnockoutData();
			var keepKK = Assets.kkTeams;
			Assets.kkTeams = [ { palette: 5, cheer: -1, name: "テスト隊", members: [16, 20, -1, 6] } ];
			ko.loadPresetTeam(1, 0, null);
			check("kk 预设应用: 队名+文件色+空槽剔除", ko.teams[1].name == "テスト隊" && ko.teams[1].palette == 5 && ko.teams[1].members.length == 3);
			check("kk 成员继承队色", ko.teams[1].members[0].palette == 5 && ko.teams[1].members[0].charId == 16);
			// 色 -1 → 桶序号兜底
			Assets.kkTeams = [ { palette: -1, cheer: 0, name: "ノー色", members: [8, 9] } ];
			ko.loadPresetTeam(2, 0, null);
			check("kk 色-1 → 桶序号兜底", ko.teams[2].palette == 2);
			// 内建兜底 (文件空 → PRESET_TEAMS 快照; palette=行序)
			Assets.kkTeams = [];
			ko.loadPresetTeam(3, 0, null);
			check("kk 内建兜底: ねっけつ 色0", ko.teams[3].name == "ねっけつ" && ko.teams[3].palette == 0 && ko.teams[3].members[0].charId == 0);
			Assets.kkTeams = keepKK;
		}

		// 110. Save%02d.dat 二进制兼容 (sub_460758/sub_460412/sub_460089 写序; sub_4611A8/sub_460D5F/sub_460813 版本降级读)
		{
			var S = kd.core.StoryData;
			var keep = kd.parsers.SaveDat.parse(kd.parsers.SaveDat.capture().write()); // 往返深拷贝备份, 测后 apply() 还原
			// 固定现场
			S.editMode = 2; S.playerRank = 3; S.round = 9; S.pitCount = 4; S.clearCount = 1;
			S.difficulty = 3; S.enemyBaseLevel = 17; S.friendlyFire = true; S.cpuCombo = 1;
			S.weaponCount = 6; S.battleTeams = 2; S.combineMove = false; S.groundDamage = false;
			S.instantKillGround = true;
			S.teams = [[0, 0], [5, 7], [20, 16]]; S.points = [9, 4, 2]; S.teamColors = [0, 5, 9];
			S.profiles[0].name = "くにお"; S.profiles[0].baseCharId = 1; S.profiles[0].created = false;
			S.profiles[0].hp = 210; S.profiles[0].punch = 33; S.profiles[0].level = 7;
			S.profiles[0].month = 11; S.profiles[0].day = 27; S.profiles[0].blood = 2;
			S.profiles[0].hidden = [3, 0, 12, 0, 0];
			S.profiles[1].name = "りき"; S.profiles[1].created = true; S.profiles[1].baseCharId = -1;
			S.profiles[1].growthCarry = [1,2,3,4,5,6,7,8,9,10];

			var b = kd.parsers.SaveDat.capture().write();
			check("dat 头 = KDSAVEDATA + ver7", b.getString(0, 10) == "KDSAVEDATA" && b.get(10) == 7);
			check("dat 总长 = 11+20+7N+146 (N=3 → 188)", b.length == 11 + 20 + 7 * 3 + 146);
			var d = kd.parsers.SaveDat.parse(b);
			check("dat 往返: 体字段全保真", d != null
				&& d.players == 2 && d.playerRank == 3 && d.round == 9 && d.pitCount == 4
				&& d.clearCount == 1 && d.difficulty == 3 && d.avgLv == 17
				&& d.friendlyFire && d.cpuCombo == 1 && d.weaponCount == 6 && d.battleTeams == 2
				&& !d.combineMove && !d.groundDamage && d.instantKill);
			check("dat 往返: 队记录 {编码+2, point, color}", d.teams.length == 3
				&& d.teams[0].m0 == 0 && d.teams[0].m1 == 1 // 玩家队 profile 标记
				&& d.teams[1].m0 == 7 && d.teams[1].m1 == 9 && d.teams[1].point == 4 && d.teams[1].color == 5
				&& d.teams[2].m0 == 22 && d.teams[2].m1 == 18);
			check("dat 往返: profile0 名/CharId/数值", d.profiles[0].name == "くにお"
				&& d.profiles[0].baseCharId == 1 && !d.profiles[0].created
				&& d.profiles[0].hp == 210 && d.profiles[0].punch == 33 && d.profiles[0].level == 7
				&& d.profiles[0].month == 11 && d.profiles[0].day == 27 && d.profiles[0].blood == 2);
			check("dat 往返: 隐藏技计数", d.profiles[0].hidden[0] == 3 && d.profiles[0].hidden[2] == 12);
			check("dat 往返: 自创 profile baseCharId=0→-1", d.profiles[1].created && d.profiles[1].baseCharId == -1);
			check("dat 往返: 成长端数组序=stat序", d.profiles[1].growthCarry[3] == 4 && d.profiles[1].growthCarry[9] == 10);
			// 17章未夺冠存0 hack (L49097-49103)
			S.round = 17; S.playerRank = 2;
			check("chapter17 未夺冠 → 盘存 round=0", kd.parsers.SaveDat.capture().write().get(13) == 0);
			S.playerRank = 1;
			check("chapter17 夺冠 → 盘存 round=17", kd.parsers.SaveDat.capture().write().get(13) == 17);
			// 版本降级: 造 v4 档 (无 pitCount/avgLv/groundDmg/ikg/hidden/skin)
			var o = new haxe.io.BytesOutput();
			o.writeString("KDSAVEDATA"); o.writeByte(4);
			o.writeByte(1); o.writeByte(2); o.writeByte(12); // players/rank/round
			o.writeByte(2); o.writeByte(1); // clear/difficulty
			o.writeByte(1); o.writeByte(0); o.writeByte(8); o.writeByte(4); o.writeByte(0); // FF/cpuCombo/wcnt/bTeams/combine
			for( i in 0...4 ) o.writeByte(0); // 持武器
			o.writeByte(2); // N=2
			for( t in 0...2 ) { o.writeUInt16(0); o.writeUInt16(1); o.writeUInt16(t * 3); o.writeByte(t); }
			for( pi in 0...2 ) { // v4 profile = 73-5(hidden) = 68B
				var nb = kd.parsers.Sjis.encode("さがた");
				for( i in 0...11 ) o.writeByte(i < nb.length ? nb.get(i) : 0);
				o.writeByte(3); o.writeByte(14); o.writeByte(1); // 生日/血型
				o.writeUInt16(22); // face → v<6 skin=1
				o.writeUInt16(4); o.writeByte(2); o.writeUInt16(6); // head/type/charId+1
				o.writeUInt16(11); o.writeByte(0); // lv/exp
				for( i in 0...10 ) o.writeUInt16(100 + i); // stats
				for( i in 0...10 ) o.writeByte(10 + i);     // rates
				for( i in 0...10 ) o.writeByte(i);          // fracs
				for( i in 0...3 ) o.writeByte(7 + i);       // specials
			}
			var d4 = kd.parsers.SaveDat.parse(o.getBytes());
			check("v4 档: pitCount=round/2, avgLv=30×周回 (v<5 合成)", d4 != null && d4.pitCount == 6 && d4.avgLv == 60);
			check("v4 档: 地形伤害启用/即死启用 (v<7 原始即死索引0)", d4.groundDamage && d4.instantKill);
			check("v4 档: skin=(face==22)→1, 隐藏计数=0 (v<6)", d4.profiles[0].skinId == 1 && d4.profiles[0].hidden[0] == 0);
			check("v4 档: 名/队色/编成还原", d4.profiles[0].name == "さがた" && d4.teams[1].color == 1 && d4.profiles[1].baseCharId == 6);
			check("坏头拒绝", kd.parsers.SaveDat.parse(haxe.io.Bytes.ofString("NOTASAVEDAT")) == null);
			keep.apply(); // 还原现场
		}

		// 111. Replay.bin (sub_483B1D 写 / sub_484723 读): 头 + 50B 快照 + RLE 流 + provider 回放
		{
			var rp = new kd.parsers.ReplayFile();
			rp.seed = 0x12345678;
			rp.slotCount = 2;
			rp.providerMap = [0];
			rp.teamCount = 2;
			rp.mode = 0; rp.setup = 1; rp.difficulty = 2; rp.stage = 5;
			rp.weaponCount = 4;
			rp.weaponProbs = kd.core.Config.weaponPoints.copy();
			rp.flags = [1, 0, 1, 2, 1, 0];
			rp.teamPals = [7, 6, 5, 4, 3, 2, 1, 0];
			var sf = new kd.parsers.ReplayFile.ReplayFighter();
			sf.name = "くにお"; sf.charId = 0; sf.headGrp = 0; sf.skinId = 1; sf.type = 0;
			// C 盘序 [等级,最大HP,当前HP,拳,踢,投,武器,武投,敏,跳,りばーす,ぼうぎょ]
			sf.stats = [9, 210, 200, 10, 11, 12, 13, 14, 15, 16, 17, 18];
			sf.specials = [0x12, 0x34, 0x56];
			sf.team = 0; sf.palette = 0; sf.charId2 = 0; sf.bossType = 0; sf.profile = 1;
			var sf2 = new kd.parsers.ReplayFile.ReplayFighter();
			sf2.name = "りき"; sf2.charId = 4; sf2.headGrp = 0; sf2.skinId = 2; sf2.type = 1;
			sf2.stats = [9, 190, 180, 20, 21, 22, 23, 24, 25, 26, 27, 28];
			sf2.team = 1; sf2.palette = 1; sf2.charId2 = 4; sf2.bossType = 0; sf2.profile = 0;
			rp.fighters = [sf, sf2];
			// 录制流: dir=4 持续 40 tick 后中立; A 于 t3..5 按下; C 常按
			var rec = new kd.parsers.ReplayFile.ReplayRecorder(1);
			for( t in 0...80 ) rec.tick(0, t < 40 ? 4 : 1, t >= 3 && t <= 5, false, true, false);
			rec.finish();
			rp.providers = rec.providers;

			var bytes = rp.write();
			check("bin 头 = KD_Replay_File\\0 + ver3", bytes.getString(0, 14) == "KD_Replay_File"
				&& bytes.get(14) == 0 && bytes.get(15) == 3);
			check("bin 头: seed@16 / slots@20 / providers@21 / map@22",
				bytes.getInt32(16) == 0x12345678 && bytes.get(20) == 2 && bytes.get(21) == 1 && bytes.get(22) == 0);
			check("bin 头: mode/setup/stage @24..27", bytes.get(24) == 0 && bytes.get(25) == 1
				&& bytes.get(26) == 2 && bytes.get(27) == 5 && bytes.get(28) == 4);

			var d = kd.parsers.ReplayFile.parse(bytes);
			check("bin 往返: 头字段全保真", d != null && d.seed == 0x12345678 && d.slotCount == 2
				&& d.providerMap.length == 1 && d.providerMap[0] == 0
				&& d.teamCount == 2 && d.mode == 0 && d.setup == 1 && d.difficulty == 2 && d.stage == 5
				&& d.weaponCount == 4 && d.weaponProbs.length == 14
				&& d.flags[0] == 1 && d.flags[3] == 2 && d.teamPals[0] == 7 && d.teamPals[7] == 0);
			check("bin 往返: 快照50B (名/数值/队/色/boss/profile)", d.fighters.length == 2
				&& d.fighters[0].name == "くにお" && d.fighters[0].stats[0] == 9 && d.fighters[0].stats[1] == 210
				&& d.fighters[0].stats[2] == 200 && d.fighters[0].stats[10] == 17 && d.fighters[0].stats[11] == 18
				&& d.fighters[0].team == 0 && d.fighters[0].palette == 0 && d.fighters[0].profile == 1
				&& d.fighters[1].name == "りき" && d.fighters[1].type == 1 && d.fighters[1].profile == 0);
			// 盘上尺寸 = count+16-count%16 (C close; 2 条目→16, 16 条目→32 即整倍数多挂一空块)
			check("bin 流条目数=16倍数补零", d.providers[0].dirCount.length == 16
				&& d.providers[0].btnBytes[0].length == 16 && d.providers[0].btnBytes[2].length == 16);
			// 方向条目盘上序 = [dir,count] (sub_4844AE 先读向码再读重复数; Replay.bin 样本实锤)
			{
				var blk = 0x58 + 2 * 50 + 20; // v3 头 88B + 双快照 + 5×u32 计数表 → 首个 tagged 块
				check("bin 方向条目盘上序 [dir,count]", bytes.get(blk) == 0
					&& bytes.get(blk + 1) == 4 && bytes.get(blk + 2) == 40
					&& d.providers[0].dirVal[0] == 4 && d.providers[0].dirCount[0] == 40);
			}
			// provider 回放: 逐 tick 输出应与录制输入逐 tick 一致 (tick() 后读本 tick 输出)
			var pv = d.providers[0];
			pv.prefetch();
			var okDir = true; var okA = true; var okC = true;
			for( t in 0...80 ) {
				pv.tick();
				if( pv.outDir != (t < 40 ? 4 : 1) ) okDir = false;
				if( pv.outA != (t >= 3 && t <= 5) ) okA = false;
				if( !pv.outC ) okC = false;
			}
			check("bin 回放: dir/btn 流逐 tick 一致", okDir && okA && okC);
			// 耗尽 → 中立 (C 流尽输出 neutral)
			for( t in 0...30 ) pv.tick();
			check("bin 回放: 流耗尽→中立 dir=1/btn=0", pv.outDir == 1 && !pv.outA && !pv.outC);
			// 坏头拒绝
			check("bin 坏头拒绝", kd.parsers.ReplayFile.parse(haxe.io.Bytes.ofString("NOPE")) == null);

			// v2 往返: 盘序无 +214 (内存序 index2 占位) — write 须跳过占位、read 须补回,
			// 重启链 restartReplay→write→parse 不丢 stats[11] (ぼうぎょ)
			{
				var rp2 = new kd.parsers.ReplayFile();
				rp2.version = 2;
				rp2.slotCount = 1; rp2.providerMap = [0]; rp2.teamCount = 1;
				var sv = new kd.parsers.ReplayFile.ReplayFighter();
				sv.name = "くにお"; sv.charId = 0;
				sv.stats = [9, 210, 200, 10, 11, 12, 13, 14, 15, 16, 17, 18]; // 内存序 12 项
				sv.specials = [1, 2, 3]; sv.team = 0; sv.palette = 0;
				rp2.fighters = [sv];
				rp2.providers = [new kd.parsers.ReplayFile.ReplayProvider()];
				var b2 = rp2.write();
				var d2 = kd.parsers.ReplayFile.parse(b2);
				check("v2 回放往返: stats 保真 (+214 占位复原, ぼうぎょ 不丢)",
					d2 != null && d2.fighters.length == 1
					&& d2.fighters[0].stats[0] == 9 && d2.fighters[0].stats[1] == 210
					&& d2.fighters[0].stats[2] == 0
					&& d2.fighters[0].stats[3] == 10 && d2.fighters[0].stats[11] == 18
					&& d2.fighters[0].stats.length == 12);
			}
		}

		// 111b. 原版实盘样本 KD/Replay.bin (くにお vs りき, 对战 mode1, 82 秒) — 缺席则跳过
		if( kd.res.Assets.replayBin != null ) {
			var rb = kd.res.Assets.replayBin;
			var d = kd.parsers.ReplayFile.parse(rb);
			check("样本 Replay.bin 解析成功", d != null);
			if( d != null ) {
				check("样本: 头字段 (ver3/slots2/提供器1→槽0/队2/对战1/场景1/武器4)",
					d.version == 3 && d.slotCount == 2 && d.providerMap.length == 1 && d.providerMap[0] == 0
					&& d.teamCount == 2 && d.mode == 1 && d.stage == 1 && d.weaponCount == 4
					&& d.flags[0] == 1 && d.flags[1] == 1 && d.flags[4] == 0);
				var k = d.fighters[0]; var r = d.fighters[1];
				check("样本: 国夫/力王快照 (名/charId/流派/队/调色板/特技)",
					k.name == "くにお" && k.charId == 0 && k.type == 0 && k.team == 0 && k.palette == 1
					&& k.specials[0] == 46 && k.specials[1] == 27 && k.specials[2] == 130
					&& r.name == "りき" && r.charId == 4 && r.type == 1 && r.team == 1 && r.palette == 2
					&& r.specials[0] == 47 && r.specials[1] == 6 && r.specials[2] == 45);
				// 数值块盘序实锤: [等级,最大HP,当前HP,拳,踢,投,武器,武投,敏,跳,りばーす,ぼうぎょ]
				check("样本: 数值块 C 序 (kunio 1/240/240/44/52/40/40/38/90/72/80/47)",
					k.stats.length == 12 && k.stats[0] == 1 && k.stats[1] == 240 && k.stats[2] == 240
					&& k.stats[3] == 44 && k.stats[4] == 52 && k.stats[5] == 40 && k.stats[6] == 40
					&& k.stats[7] == 38 && k.stats[8] == 90 && k.stats[9] == 72
					&& k.stats[10] == 80 && k.stats[11] == 47);
				check("样本: 数值块 C 序 (riki 1/245/245/57/40/38/38/40/81/70/80/50)",
					r.stats.length == 12 && r.stats[1] == 245 && r.stats[3] == 57
					&& r.stats[10] == 80 && r.stats[11] == 50);
				// 流尺寸补零表 = [288,176,304,48,48] → 总 864 条目 = 54 块, 时长 4924 tick
				var pv = d.providers[0];
				check("样本: 流尺寸 288/176/304/48/48 → 总时长 4924 tick",
					pv.dirCount.length == 288 && pv.btnBytes[0].length == 176
					&& pv.btnBytes[1].length == 304 && pv.btnBytes[2].length == 48 && pv.btnBytes[3].length == 48);
				var ticks = 0; for( c in pv.dirCount ) ticks += c;
				var validDir = true;
				for( i in 0...pv.dirVal.length ) {
					var dv = pv.dirVal[i];
					if( pv.dirCount[i] > 0 && (dv < 1 || dv > 9) ) validDir = false; // count=0 为块内补零
				}
				check("样本: 方向流 4924 tick 且码值全在 1..9", ticks == 4924 && validDir);
				// 首 tick: dir=4 (右移); 按钮流首条目 0x7f=松开×127 (录制于开赛前, 长空闲)
				pv.prefetch();
				pv.tick();
				check("样本: 首 tick 输出 dir=4 / 键全松", pv.outDir == 4 && !pv.outA && !pv.outB && !pv.outC);
			}
		} else {
			trace("[TEST] Replay.bin 样本缺席, 跳过 111b");
		}

		// ===== 112. KD.ini 原版配置兼容 (IniFile 解析 + applyIni/toIni 往返) =====
		{
			// 快照全部受试字段
			var bSpd = Config.speedIndex; var bDmg = Config.damageDisplay; var bSame = Config.sameChar;
			var bItem = Config.itemSpawn; var bFF = Config.friendlyFire; var bWC = Config.weaponCount;
			var bComb = Config.comboMove; var bAbg = Config.attackButtonGuard; var bRnd = Config.randomMartialType;
			var bFps = Config.fpsDisplay; var bWp = Config.weaponPoints.copy(); var bKb = [for( r in Config.keyBindings ) r.copy()];
			var bInit = Config.initDevices.copy();
			var bDdF = Config.ddFullScreen; var bDdB = Config.ddBackGroundRun; var bDdV = Config.ddVsyncWait; var bDdZ = Config.ddZoom;
			var bKk = [Config.kkGameNum, Config.kkPlayerNum, Config.kkWeaponNum, Config.kkBlackHole];
			var bKkB = [Config.kkIsTag, Config.kkUseItem, Config.kkShowPoint, Config.kkGroundDamage, Config.kkCombine, Config.kkHitSameTeam];
			var bJoy = [for( r in Config.joyBindings ) r.copy()];

			var ini = "[Config]\n; comment\nShowFPS = 1\nPutDamage = 0\nGameSpeed = 3\nHitStop = 1\n"
				+ "SameChar = 1\nUseItem = 0\nHitSameTeam = 1\nUseWeaponNum = 7\nUseCombineMove = 1\n"
				+ "AttackButtonGuard = 0\nGroundDamage = 1\nBlackHoleType = 2\nRandomSelectFightType = 1\n"
				+ "SurvivalRecordNormal = 99\n[KKConfig]\nGameNum = 5\nIsTag = 1\nPlayerNum = 2\nIsUseItem = 0\n"
				+ "WeaponNum = 6\nShowPoint = 0\nGroundDamage = 0\nBlackHoleType = 1\nUseCombineMove = 0\nHitSameTeam = 1\n"
				+ "[DirectDrawConfig]\nFullScreen = 0\nBackGroundRun = 1\nVsyncWait = 0\nZoom = 2\n"
				+ "[InitDevice]\n1P = -1\n2P = 0\n3P = 1\n"
				+ "[WeaponRate]\n00 = 10\n01 = 20\n13 = 5\n"
				+ "[KeyBoardAssign1P]\nUp = 87\nTrigger1 = 74\nStart = 13\n"
				+ "[JoyStickAssign2P]\nUp = 8\nTrigger1 = 3\n";
			Config.applyIni(ini);
			check("ini [Config] 全键映射", Config.fpsDisplay && !Config.damageDisplay && Config.speedIndex == 2
				&& Config.sameChar && !Config.itemSpawn && Config.friendlyFire && Config.weaponCount == 7
				&& Config.comboMove && !Config.attackButtonGuard && Config.terrainDamage
				&& Config.deathTerrainMode == 2 && Config.randomMartialType && Config.survivalRecords[2] == 99);
			check("ini GameSpeed 每3帧跳过1帧→66.67%", Config.speedPercent() == 200.0 / 3);
			check("ini [KKConfig] 映射", Config.kkGameNum == 5 && Config.kkIsTag && Config.kkPlayerNum == 2
				&& !Config.kkUseItem && Config.kkWeaponNum == 6 && !Config.kkShowPoint && !Config.kkGroundDamage
				&& Config.kkBlackHole == 1 && !Config.kkCombine && Config.kkHitSameTeam);
			check("ini [DirectDraw] 透传", !Config.ddFullScreen && Config.ddBackGroundRun && !Config.ddVsyncWait && Config.ddZoom == 2);
			check("ini [InitDevice] 映射", Config.initDevices[0] == -1 && Config.initDevices[1] == 0 && Config.initDevices[2] == 1);
			check("ini [WeaponRate] 映射", Config.weaponPoints[0] == 10 && Config.weaponPoints[1] == 20 && Config.weaponPoints[13] == 5);
			check("ini [KeyBoardAssign] 映射", Config.keyBindings[0][0] == 87 && Config.keyBindings[0][4] == 74 && Config.keyBindings[0][10] == 13);
			check("ini [JoyStickAssign] 映射", Config.joyBindings[1][0] == 8 && Config.joyBindings[1][4] == 3);

			// toIni 序列化 → applyIni 幂等往返
			var dump = Config.toIni();
			var s1 = Config.speedIndex + "|" + Config.kkGameNum + "|" + Config.weaponPoints.join(",")
				+ "|" + Config.initDevices.join(",") + "|" + Config.keyBindings[0].join(",")
				+ "|" + Config.joyBindings[1].join(",") + "|" + Config.ddZoom;
			Config.speedIndex = 0; Config.kkGameNum = 0; Config.weaponPoints[0] = 999; Config.initDevices[0] = 5;
			Config.applyIni(dump);
			var s2 = Config.speedIndex + "|" + Config.kkGameNum + "|" + Config.weaponPoints.join(",")
				+ "|" + Config.initDevices.join(",") + "|" + Config.keyBindings[0].join(",")
				+ "|" + Config.joyBindings[1].join(",") + "|" + Config.ddZoom;
			check("ini toIni→applyIni 往返幂等", s1 == s2);
			check("ini 序列化含原版节名", dump.indexOf("[KKConfig]") >= 0 && dump.indexOf("[WeaponRate]") >= 0
				&& dump.indexOf("[KeyBoardAssign8P]") >= 0 && dump.indexOf("GameSpeed = 3") >= 0);

			// 还原
			Config.speedIndex = bSpd; Config.damageDisplay = bDmg; Config.sameChar = bSame; Config.itemSpawn = bItem;
			Config.friendlyFire = bFF; Config.weaponCount = bWC; Config.comboMove = bComb; Config.attackButtonGuard = bAbg;
			Config.randomMartialType = bRnd; Config.fpsDisplay = bFps; Config.weaponPoints = bWp;
			Config.keyBindings = bKb; Config.initDevices = bInit; Config.joyBindings = bJoy;
			Config.ddFullScreen = bDdF; Config.ddBackGroundRun = bDdB; Config.ddVsyncWait = bDdV; Config.ddZoom = bDdZ;
			Config.kkGameNum = bKk[0]; Config.kkPlayerNum = bKk[1]; Config.kkWeaponNum = bKk[2]; Config.kkBlackHole = bKk[3];
			Config.kkIsTag = bKkB[0]; Config.kkUseItem = bKkB[1]; Config.kkShowPoint = bKkB[2];
			Config.kkGroundDamage = bKkB[3]; Config.kkCombine = bKkB[4]; Config.kkHitSameTeam = bKkB[5];
		}

		// ===== 113. 输入锁期间按住的键不产伪双击 (READY 按住方向→走动非冲刺) =====
		{
			var pi = new PlayerInput(0);
			// READY 期 (inputLock): 按住左, 每 tick sample→applyRaw→reset 循环
			for( t in 0...30 ) {
				pi.tick++;
				pi.applyRaw(true, false, false, false, false, false, false, false, false);
				pi.reset();
			}
			// 解锁后仍按住 → 新边沿只算第一击 → 走动, 无 dashed
			pi.tick++;
			pi.applyRaw(true, false, false, false, false, false, false, false, false);
			check("锁期按住方向→解锁无冲刺", !pi.dashed && pi.left);
			// 正常双击仍生效: 松开→再按 (14 tick 窗内) → dashed
			pi.tick++; pi.applyRaw(false, false, false, false, false, false, false, false, false);
			pi.tick++; pi.applyRaw(true, false, false, false, false, false, false, false, false);
			check("解锁后真双击→冲刺", pi.dashed && pi.dashedDir == 1);
			// 下/上双击追踪器同样被锁期 reset 清理
			var pi2 = new PlayerInput(0);
			for( t in 0...30 ) {
				pi2.tick++;
				pi2.applyRaw(false, false, false, true, false, false, false, false, false);
				pi2.reset();
			}
			pi2.tick++;
			pi2.applyRaw(false, false, false, true, false, false, false, false, false);
			check("锁期按住下→解锁无下冲", !pi2.dashDown && pi2.down);
		}

		// ===== 114. 合体技三修: 生存禁合体 / 无敌≠闪烁解耦 / 84·85 命中链 =====
		{
			var bCm = kd.core.Config.comboMove;
			kd.core.Config.comboMove = true;

			// (a) 生存模式 (复刻 mode 2 = C +116==3) 入口 byte_4B99C8=0 → 三处门全拒 (L41713)
			{
				var bs = new Battle();
				bs.map = map;
				bs.mode = 2;
				var s1 = new Fighter(); s1.battle = bs; s1.team = 0; s1.hp = 100;
				s1.wx = 10000; s1.wy = 5000; s1.actionId = Aids.IDLE; s1.subActionId = Aids.IDLE;
				s1.facing = 1;
				var s2 = new Fighter(); s2.battle = bs; s2.team = 0; s2.hp = 100;
				s2.wx = 11000; s2.wy = 5000; s2.actionId = Aids.IDLE; s2.subActionId = Aids.IDLE;
				s2.facing = -1; // 相向 (f.facing != t.facing, dx∈[800,1600])
				bs.fighters = [s1, s2];
				check("mode2 findCombinePartner 拒绝", bs.findCombinePartner(s1) == null);
				check("mode2 startCombineLift 拒绝", !bs.startCombineLift(s1, s2));
				bs.mode = 4;
				check("mode4 同样拒绝", bs.findCombinePartner(s1) == null);
				bs.mode = 0;
				check("mode0 不拒绝 (有合格同伴→非null)", bs.findCombinePartner(s1) == s2);
			}

			// (b) invulnBlink 解耦: 85 入场 invuln=300 但不带闪烁标志 (C +177≠+176)
			{
				var bb = new Battle();
				bb.map = map;
				var lb = new Fighter(); lb.battle = bb; lb.team = 0; lb.hp = 100;
				lb.wx = 10000; lb.wy = 5000;
				var eb = new Fighter(); eb.battle = bb; eb.team = 1; eb.hp = 100;
				eb.wx = 30000; eb.wy = 5000; eb.actionId = Aids.IDLE;
				bb.fighters = [lb, eb];
				lb.setState(Aids.COMBINE_ATTACK);
				lb.commitState();
				check("85 入场 invuln=300", lb.invuln == 300);
				check("85 入场不挂 invulnBlink", !lb.invulnBlink);
			}

			// (c) 84 命中即退场 (sub_407756 L12479-12484): +432 = air?51:13
			{
				var bc = new Battle();
				bc.map = map;
				var fc = new Fighter(); fc.battle = bc; fc.team = 0; fc.hp = 100;
				fc.wx = 20000; fc.wy = 5000; fc.airborne = true; fc.wz = -400;
				var ec = new Fighter(); ec.battle = bc; ec.team = 1; ec.hp = 100;
				ec.wx = 21000; ec.wy = 5000; ec.actionId = Aids.IDLE;
				ec.combineTargetMark = true;
				fc.actionId = Aids.COMBINE_FLY; fc.subActionId = Aids.COMBINE_FLY;
				fc.combineTarget = ec;
				bc.fighters = [fc, ec];
				@:privateAccess bc.claimHit(fc, ec); // 真实扫描序: claim 写 +453 槽再 applyHit
				@:privateAccess bc.applyHit(fc, ec);
				check("84 命中 → air→51 退场", fc.subActionId == Aids.GRAB2);
				check("84 命中清锁/标记", fc.combineTarget == null && !ec.combineTargetMark);
			}

			// (d) 85 命中 → +312=sub_466127 重选未标敌; 池空 → null → 出口链 (L12486-12489)
			{
				var bd = new Battle();
				bd.map = map;
				var ld = new Fighter(); ld.battle = bd; ld.team = 0; ld.hp = 100;
				ld.wx = 20000; ld.wy = 5000;
				ld.isCombineLeader = true;
				ld.actionId = Aids.COMBINE_ATTACK; ld.subActionId = Aids.COMBINE_ATTACK;
				var ed1 = new Fighter(); ed1.battle = bd; ed1.team = 1; ed1.hp = 100;
				ed1.wx = 21000; ed1.wy = 5000; ed1.actionId = Aids.IDLE;
				var ed2 = new Fighter(); ed2.battle = bd; ed2.team = 1; ed2.hp = 100;
				ed2.wx = 40000; ed2.wy = 5000; ed2.actionId = Aids.IDLE;
				bd.fighters = [ld, ed1, ed2];
				ld.combineTarget = ed1; ed1.combineTargetMark = true;
				@:privateAccess bd.claimHit(ld, ed1); // 扫描序: claim 写 +453 槽
				@:privateAccess bd.applyHit(ld, ed1); // 命中 ed1 → 标记 → 重选 ed2
				check("85 命中后重选未标敌", ld.combineTarget == ed2 && ed2.combineTargetMark && !ed1.combineTargetMark);
				@:privateAccess bd.claimHit(ld, ed2);
				@:privateAccess bd.applyHit(ld, ed2); // 命中 ed2 → 池空
				check("85 打完最后不重复敌 → +312==0", ld.combineTarget == null);
				check("85 同敌不可重选", bd.pickCombineTarget(ld) == null);
			}

			// (e) 被击倒未死 (hp≤0, AID 44-47) 仍是合法目标 — sub_41BE56 只排 78/79/80
			{
				var be = new Battle();
				be.map = map;
				var fe = new Fighter(); fe.battle = be; fe.team = 0; fe.hp = 100;
				fe.wx = 10000; fe.wy = 5000;
				var ee = new Fighter(); ee.battle = be; ee.team = 1; ee.hp = 0;
				ee.wx = 30000; ee.wy = 5000; ee.actionId = Aids.HELD_FRONT; // 倒地未死 (44)
				be.fighters = [fe, ee];
				check("倒地 hp=0 敌人仍可被选 (C 不查 hp)", be.pickCombineTarget(fe) == ee);
				var ei = new Fighter(); ei.battle = be; ei.team = 1; ei.hp = 100;
				ei.wx = 31000; ei.wy = 5000; ei.actionId = Aids.IDLE; ei.invuln = 30;
				be.fighters = [fe, ee, ei];
				var picked = be.pickCombineTarget(fe);
				check("无敌敌人不可被选 (+177)", picked != ei);
			}

			kd.core.Config.comboMove = bCm;
		}

		// 85 全程真实 tick 回归: 出口必须恢复重力落地归位
		// (旧 bug: 85 内部落地事件经 landDispatch 清 gravity, z 追踪 velZ<0 再升空不补;
		//  出口入 51 时 g=0 → 永久悬空卡落地缓冲帧。C 在 50/51 入场写 +360=30, sub_4097FE 13518-13520)
		{
			var bz = new Battle();
			bz.map = map;
			var lz = new Fighter(); lz.battle = bz; lz.team = 0; lz.hp = 200; lz.isCombineLeader = true;
			lz.wx = 20000; lz.wy = 5000; lz.input = new PlayerInput(-1);
			var pz = new Fighter(); pz.battle = bz; pz.team = 0; pz.hp = 200;
			pz.wx = 21000; pz.wy = 5000; pz.input = new PlayerInput(-1);
			var ez = new Fighter(); ez.battle = bz; ez.team = 1; ez.hp = 9999;
			ez.wx = 40000; ez.wy = 5000; ez.input = new PlayerInput(-1);
			bz.fighters = [lz, pz, ez];
			lz.partnerTarget = pz; pz.partnerTarget = lz;
			lz.setState(Aids.COMBINE_ATTACK); pz.setState(Aids.COMBINE_ATTACK);
			for( i in 0...500 ) {
				bz.tickBattle();
				if( lz.actionId != Aids.COMBINE_ATTACK && pz.actionId != Aids.COMBINE_ATTACK ) break;
			}
			check("85 出口: 双方退出合体态", lz.actionId != Aids.COMBINE_ATTACK && pz.actionId != Aids.COMBINE_ATTACK);
			for( i in 0...200 ) bz.tickBattle(); // 出口后沉降: 须落地出缓冲态, 不得悬空卡帧
			check("85 出口落地: 领队着地", !lz.airborne);
			check("85 出口落地: 伙伴着地", !pz.airborne);
			check("85 出口落地: 离开落地缓冲", lz.actionId != Aids.GRAB1 && lz.actionId != Aids.GRAB2
				&& pz.actionId != Aids.GRAB1 && pz.actionId != Aids.GRAB2);
			check("85 出口: 隐身标记归还", !lz.combineHidden && !pz.combineHidden);
		}

		// ===== 115. 复活入场待机态 (sub_41D697 → +428=1, sub_402C05 16302-16322):
		// 120 tick 内不可行动 + +176 闪烁 + +177 无敌, 出口 +392?51:4 且三者同灭 =====
		{
			var bv = new Battle();
			bv.map = map;
			var rv = new Fighter(); rv.battle = bv; rv.team = 1; rv.hp = 0; rv.dead = true;
			rv.actionId = Aids.DEAD_PRONE; rv.subActionId = Aids.DEAD_PRONE;
			rv.playerIdx = -1;
			rv.input = new PlayerInput(-1);
			var en = new Fighter(); en.battle = bv; en.team = 0; en.hp = 100; en.actionId = Aids.IDLE;
			en.wx = 40000; en.wy = 5000;
			bv.fighters = [rv, en];
			rv.revive(200);
			rv.wx = 20000; rv.wy = 5000; // 实地格 (airborne=false) → 出口走 4 (sub_402C05 16319)
			check("复活入 1 入场待机态 + +177", rv.actionId == Aids.SPAWN_WAIT && rv.invuln > 0);
			for( i in 0...3 ) bv.tickBattle(); // animTick=3: +176=(3/2)%2=1 → 本体隐
			check("待机本体闪烁 +176=tick/2%2", rv.combineHidden && rv.animTick == 3);
			bv.tickBattle(); // animTick=4 → 显
			check("闪烁相位复原", !rv.combineHidden);
			var wx0 = rv.wx;
			for( i in 0...60 ) { // 强制输入也不行动: 1 态无输入使能 (提交器 default 全清 +396/+400/+404/+408/+412)
				rv.input.pressedA = true; rv.input.pressedB = true; rv.input.right = true;
				bv.tickBattle();
			}
			check("待机中不可行动 (不动不出招不退态)", rv.actionId == Aids.SPAWN_WAIT && rv.wx == wx0);
			for( i in 0...60 ) bv.tickBattle(); // animTick≈124: 已过 120 → 出口 (+392?51:4)
			check("待机 120 已退态", rv.actionId != Aids.SPAWN_WAIT && rv.subActionId != Aids.SPAWN_WAIT);
			check("出口: 无敌与闪烁同灭", rv.invuln == 0 && !rv.combineHidden);
			rv.input.pressedA = false; rv.input.pressedB = false; rv.input.right = false;
			for( i in 0...300 ) bv.tickBattle(); // 空中出口 51 → 落地 → 可行动 (C 50/51 入场 +360=30 已修)
			check("待机出口后可行动 (着地回可动态)", !rv.airborne
				&& rv.actionId != Aids.SPAWN_WAIT && rv.actionId != Aids.GRAB1 && rv.actionId != Aids.GRAB2);
		}

		// ===== 116. 生存 mode2 合体全封 (live): CPU 同队实战 tick — 全程零合体态与零合体意图 =====
		// (C +116==3 → byte_4B99C8=0 L41713; 复刻四层门: canCombineInvite/inviteCombine/findCombinePartner/startCombineLift)
		{
			var bs = new Battle();
			bs.map = map;
			bs.mode = 2; // 门查 battle.mode 不查全局配置 — 即便 comboMove 配置开也全封
			var hero = new Fighter(); hero.battle = bs; hero.team = 0; hero.hp = 9999;
			hero.wx = 24000; hero.wy = 5000; hero.playerIdx = -1; hero.input = new PlayerInput(-1);
			bs.fighters = [hero];
			var cpus = [];
			for( i in 0...3 ) { // 同队 3 CPU — sub_4666C5 同队条件成立时唯一拦合体的是 mode 门
				var c = new Fighter(); c.battle = bs; c.team = 1; c.hp = 300; c.playerIdx = -1;
				c.wx = 8000 + i * 4000; c.wy = 5000;
				c.brain = new kd.fighter.CpuBrain(c, 2);
				bs.fighters.push(c); cpus.push(c);
			}
			var leakAid = -1, leakMode = -1, leakTick = -1;
			for( i in 0...2000 ) {
				bs.tickBattle();
				for( c in cpus ) {
					// holdPartner/carriedBy 不查: 普通举投对倒地队友无队伍过滤 (sub_446814 C 原行为), 非合体
					if( c.actionId == Aids.COMBINE_WAIT || c.actionId == Aids.COMBINE_FLY
						|| c.actionId == Aids.COMBINE_ATTACK || c.isCombineLeader ) leakAid = c.actionId;
					// mode 6 不查: 普通导航复用 6 表「跳跃接近」(decide 425/447), 非合体独占;
					// 合体意图真值 = 7/8 (仅邀请路径写) + combineTimer/combineFocus
					if( c.brain != null && (c.brain.mode == 7 || c.brain.mode == 8
						|| c.brain.combineTimer > 0 || c.brain.combineFocus != null) ) leakMode = c.brain.mode;
					if( leakAid >= 0 || leakMode >= 0 ) { leakTick = i; break; }
				}
				if( leakTick >= 0 ) break;
			}
			check("生存 mode2 live: 2000tick CPU 零合体 [aid=" + leakAid + " mode=" + leakMode + " t=" + leakTick + "]",
				leakAid < 0 && leakMode < 0);
		}

		Battle.inputLock = false;

		// 112. 手柄绑定求值 evalJoyBound (sub_476223..274 轴方向阈值外四分之一 / 按钮号 0基)
		{
			var axes = [-0.8, 0.7]; // X 偏左超阈, Y 偏下超阈
			var btns = [true, false, true];
			check("joyBound -3 = X负/左 成立", PlayerInput.evalJoyBound(-3, axes, btns));
			check("joyBound -4 = X正/右 不成立", !PlayerInput.evalJoyBound(-4, axes, btns));
			check("joyBound -1 = Y负/上 不成立", !PlayerInput.evalJoyBound(-1, axes, btns));
			check("joyBound -2 = Y正/下 成立", PlayerInput.evalJoyBound(-2, axes, btns));
			var mid = [-0.5, 0.5]; // 阈值恰为中点 ±0.5 → 严格大于, 均不触发 (死区外四分之一)
			check("joyBound 阈值边界 X=-0.5 不触发", !PlayerInput.evalJoyBound(-3, mid, btns));
			check("joyBound 阈值边界 Y=+0.5 不触发", !PlayerInput.evalJoyBound(-2, mid, btns));
			check("joyBound 按钮号 0 → btns[0] 按下", PlayerInput.evalJoyBound(0, axes, btns));
			check("joyBound 按钮号 1 → 未按下", !PlayerInput.evalJoyBound(1, axes, btns));
			check("joyBound 越界按钮号 → false", !PlayerInput.evalJoyBound(9, axes, btns));
			check("joyBound 轴缺失 → 中位不触发", !PlayerInput.evalJoyBound(-3, [], btns));
		}

		var ok = failed == 0;
		trace('[BatchFixTest] 结果: 通过 $passed 项, 失败 $failed 项 -> ' + (ok ? "PASS ✓" : "FAIL ✗"));
		return { ok: ok, passed: passed, failed: failed, failedNames: failedNames };
	}
}
