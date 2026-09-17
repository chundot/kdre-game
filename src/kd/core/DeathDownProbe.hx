package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;
import kd.parsers.StageData;
import kd.res.Assets;
import kd.res.Kd;

/**
 * DeathDownProbe — 死亡链 + 倒地体交互自检 (URL ?downprobe=1, headless 纯逻辑)。
 * 验证 (2026-09 逆向 sub_4097FE/426990/41745B/417173/444DE2/446814/446A62):
 *   1. KO 链: 重击致死 → 34 飞行 → 44 落地 → 78 死亡受身 → 80 消滅 → 掉落 + 终局;
 *   2. 站立死亡边缘态 (轻击致死保持站立, 再击倒仍可入链);
 *   3. 踩体 69 (上下骑上) / 70 (A 踩踏: 直扣 拳/15 + 44→46 翻身);
 *   4. 举起 64 → 头顶搬运 → A 投 65 (受害 136 砸地) / B 投 67 (受害 138 上抛);
 *   5. 跳砸 132 (踢版, 拳版 133 同链) 落地 12, 命中倒地体 +470 加时。
 */
class DeathDownProbe {

	static var fails = 0;
	static var checks = 0;

	public static function run() {
		trace('[DOWNPROBE] 启动死亡链/倒地交互自检...');
		Kd.load("Stage/Stage01.dat", b -> StageData.parseMap(b), mapData -> {
			if( mapData == null ) {
				trace('[DOWNPROBE] 地图加载失败!');
				return;
			}
			Assets.loadAll();
			waitForCg(() -> run2(mapData));
		});
	}

	static function waitForCg(ready:Void->Void, tries:Int = 0) {
		if( Assets.baseCg.length > 0 && Assets.specCg.length >= 5 && Assets.specCg[0] != null ) {
			ready();
			return;
		}
		if( tries > 400 ) {
			trace('[DOWNPROBE] CG 资源加载超时 (判定框将缺失)');
			ready();
			return;
		}
		haxe.Timer.delay(() -> waitForCg(ready, tries + 1), 25);
	}

	static function check(ok:Bool, name:String) {
		checks++;
		if( !ok ) fails++;
		trace('[DOWNPROBE] ' + (ok ? 'PASS: ' : 'FAIL: ') + name);
	}

	static function makeF(charId:Int, idx:Int):Fighter {
		var f = new Fighter();
		f.playerIdx = -1; // 手动控制: tickBattle 不采样不驱动, input 字段直接注入
		f.input = new kd.core.PlayerInput(idx);
		f.setChar(Assets.chars[charId], charId);
		return f;
	}

	static function ready(b:Battle, f1:Fighter, f2:Fighter, w:Int) {
		b.map = new kd.stage.StageMap(mapDataRef, w);
		b.addFighter(f1, 0);
		b.addFighter(f2, 1);
		b.placeFighter(f1, 120);
		b.placeFighter(f2, w - 120);
		f1.facing = 1;
		f2.facing = -1;
		for( t in 0...140 ) b.tickBattle(); // READY 120 → IDLE
	}

	static var mapDataRef:kd.parsers.Types.StageMapData;

	static function run2(mapData:kd.parsers.Types.StageMapData) {
		mapDataRef = mapData;
		var w = mapData.widthInTiles * 8;
		kd.core.Config.itemSpawn = true;

		// ---- 1. KO 死亡链 ----
		var b = new Battle();
		var f1 = makeF(0, 0), f2 = makeF(1, 1);
		ready(b, f1, f2, w);
		f2.hurtFull(99999, f1, 1); // 类型 1 重击飞 + 致死 (sub_41261C 只钳 0, 反应照常分派)
		var seq:Array<Int> = [f2.actionId];
		var okChain = false;
		while( b.tick < 800 ) {
			b.tickBattle();
			if( seq[seq.length - 1] != f2.actionId ) seq.push(f2.actionId);
			if( f2.actionId == Aids.DEAD_GONE && b.items.length > 0 ) { okChain = true; break; }
		}
		check(okChain, 'KO 链到 80 + 掉落 (序列 ${seq.join("→")}, items=${b.items.length})');
		check(f2.gone() && f2.dead, 'gone()==true (78/79/80 判定)');
		check(b.finished && b.winnerTeam == 0, '终局触发 winnerTeam=0');

		// ---- 2. 站立死亡边缘态 ----
		var b2 = new Battle();
		var f3 = makeF(0, 0), f4 = makeF(2, 1);
		ready(b2, f3, f4, w);
		f3.hp = 3;
		f3.hurtFull(3, f4, 0); // 类型 0 轻击: 站立反应, 致死无强制倒地路由
		var standing = f3.hp == 0 && !f3.gone() && !f3.airborne;
		f3.hurtFull(5, f4, 1); // 死体仍可被击倒 (hurt 无 dead 门)
		var chain2 = false;
		while( b2.tick < 800 ) {
			b2.tickBattle();
			if( f3.actionId == Aids.DEAD_GONE ) { chain2 = true; break; }
		}
		check(standing, '站立死亡: hp0 未强制倒地未置 dead (aid=${f3.actionId})');
		check(chain2, '死体再受击倒 → 链到 80');

		// ---- 3. 踩体 69/70 ----
		var b3 = new Battle();
		var f5 = makeF(0, 0), f6 = makeF(1, 1);
		ready(b3, f5, f6, w);
		f6.setStateHard(Aids.HELD_FRONT); // 44 倒地
		f6.getupTimer = 150; f6.getupArmed = 1; // setStateHard 不走 onEnterState: 手动模拟已装填 +470
		f6.wx = f5.wx + 300; f6.wy = f5.wy; f6.wz = f5.wz;
		var t0 = f6.getupTimer;
		f5.input.down = true;
		b3.tickBattle();
		f5.input.down = false;
		b3.tickBattle();
		var climbOk = f5.actionId == Aids.STOMP_STAND && f5.mountTarget == f6 && f6.steppedBy == f5
			&& f6.getupTimer > t0 - 3 && f5.wx == f6.wx; // 加时闩 + 吸附
		check(climbOk, '重叠处按下键骑上倒地体 → 69 (吸附 + +470 加时)');
		f5.input.pressedA = true;
		b3.tickBattle();
		f5.input.pressedA = false;
		var stompHit = false;
		var hp0 = f6.hp;
		for( t in 0...30 ) {
			b3.tickBattle();
			if( f5.animTick >= 9 ) { stompHit = f6.hp < hp0 && f6.actionId == Aids.HELD_BEHIND; break; }
		}
		check(stompHit, '70 踩踏: 直扣伤害 + 44→46 翻身 (hp ${hp0}→${f6.hp})');
		var back69 = false;
		for( t in 0...40 ) {
			b3.tickBattle();
			if( f5.actionId == Aids.STOMP_STAND ) { back69 = true; break; }
		}
		check(back69, '70 tick≥20 → 回 69');
		f6.setStateHard(Aids.IDLE); // 体起身 → 骑者退 12
		b3.tickBattle();
		b3.tickBattle();
		check(f5.actionId == Aids.HIT1, '体消失 → 骑者退 12 (实际 ${f5.actionId})');

		// ---- 4. 举起 64 + 投出 ----
		var b4 = new Battle();
		var f7 = makeF(0, 0), f8 = makeF(1, 1);
		ready(b4, f7, f8, w);
		f8.setStateHard(Aids.HELD_FRONT);
		f8.getupTimer = 150; f8.getupArmed = 1;
		f8.wx = f7.wx + 200; f8.wy = f7.wy; f8.wz = f7.wz;
		f7.input.pressedA = true;
		b4.tickBattle();
		f7.input.pressedA = false;
		var liftEnter = f7.actionId == Aids.LIFT_BODY;
		for( t in 0...12 ) b4.tickBattle();
		var carried = f7.holdPartner == f8 && f8.carriedBy == f7 && f8.wz == f7.wz - 2400;
		check(liftEnter && carried, 'A 举起 → 64 → 头顶 24px 搬运 (wz=${f8.wz}/${f7.wz - 2400})');
		var hp1 = f8.hp;
		f7.input.right = true;
		b4.tickBattle();
		var moveTogether = f8.wx == f7.wx;
		f7.input.right = false;
		f7.input.pressedA = true;
		b4.tickBattle();
		f7.input.pressedA = false;
		var thrownA = f7.actionId == Aids.THROW_BODY_A && f8.actionId == 136 && f8.airborne
			&& f8.throwDmg == Std.int(f7.thw / 10) && f8.velX == (f7.facing > 0 ? 500 : -500)
			&& f8.velZ >= 400 && f8.velZ <= 430; // 物理同 tick 已积分 +30
		var landed = false;
		while( b4.tick < 400 ) {
			b4.tickBattle();
			if( f8.actionId == Aids.HELD_FRONT && !f8.airborne ) { landed = true; break; }
		}
		check(moveTogether, '搬运中同步移动');
		check(thrownA, 'A 投出 → 65 + 受害 136 (±500/+400, +242=投/10)');
		check(landed && f8.hp < hp1, '136 首触扣 +242 → 二触 44 (hp ${hp1}→${f8.hp})');
		// B 投
		f8.setStateHard(Aids.HELD_SIDE);
		f8.wx = f7.wx + 200; f8.wy = f7.wy; f8.wz = f7.wz;
		f8.getupTimer = 150; f8.getupArmed = 1;
		f7.input.pressedA = true;
		b4.tickBattle();
		f7.input.pressedA = false;
		for( t in 0...12 ) b4.tickBattle();
		var hp2 = f8.hp;
		f7.input.pressedB = true;
		b4.tickBattle();
		f7.input.pressedB = false;
		var thrownB = f7.actionId == Aids.THROW_BODY_B && f8.actionId == 138
			&& f8.velZ <= -315 && f8.velZ >= -340; // 物理同 tick 已积分 +25
		var bounced = false;
		while( b4.tick < 400 ) {
			b4.tickBattle();
			if( f8.actionId == Aids.HELD_BEHIND && !f8.airborne ) { bounced = true; break; }
		}
		check(thrownB, 'B 投出 → 67 + 受害 138 上抛 (-340)');
		check(bounced && f8.hp < hp2, '138 首触撞击扣血 → 二触 46 (hp ${hp2}→${f8.hp})');

		// ---- 5. 跳砸 132/133 ----
		var b5 = new Battle();
		var f9 = makeF(0, 0), f10 = makeF(1, 1);
		ready(b5, f9, f10, w);
		f10.setStateHard(Aids.HELD_FRONT);
		f10.getupTimer = 150; f10.getupArmed = 1;
		f10.wx = f9.wx + 800; f10.wy = f9.wy; f10.wz = f9.wz;
		var hp3 = f10.hp;
		var g0 = f10.getupTimer;
		f9.input.pressedB = true;
		b5.tickBattle();
		f9.input.pressedB = false;
		var poundEnter = f9.actionId == Aids.POUND_KICK && f9.airborne && f9.velZ >= -420 && f9.velZ <= -390;
		var pinOk = false;
		for( t in 0...60 ) {
			b5.tickBattle();
			if( f10.actionId == Aids.HELD_BEHIND ) pinOk = true; // 44 被砸压回 46/47
		}
		var poundEnd = (f9.actionId == Aids.HIT1 || f9.actionId == Aids.IDLE) && !f9.airborne;
		var bodyHit = f10.hp < hp3 && pinOk; // 伤害 + 压回 46 (+470+=18 在 46→44 回卧后仍在衰减, 不做精确断言)
		check(poundEnter, '踢近倒地体 → 132 跳砸 (+348=-420)');
		check(poundEnd, '132 落地 → 12');
		check(bodyHit, '132 命中倒地体: 伤害 + 压回 47 + +470+=18 (hp ${hp3}→${f10.hp}, g ${g0}→${f10.getupTimer})');

		// ---- 6. 相机跟手 (边缘带 + 平均位移驱动, sub_448929) ----
		var b6 = new Battle();
		b6.viewW = 320;
		b6.stage = new kd.stage.StageView(1); // headless: 相机需要 stage.stageW/scrollX
		b6.stage.stageW = w;
		var f11 = makeF(0, 0), f12 = makeF(1, 1);
		ready(b6, f11, f12, w);
		f12.wx = 20000; // 对手放左侧 200px (避开 sx≤8 左旗带), 让玩家向右空旷跑动
		f11.input.dashed = true;
		f11.input.right = true;
		var maxSx = 0;
		var maxCam = 0;
		for( t in 0...400 ) {
			b6.tickBattle();
			if( t > 30 && t < 330 && f11.actionId == Aids.RUN ) {
				var sx = Std.int(f11.x) - b6.cameraX;
				if( sx > maxSx ) maxSx = sx;
				if( b6.cameraX > maxCam ) maxCam = b6.cameraX;
			}
		}
		f11.input.right = false;
		f11.input.dashed = false;
		check(maxSx > 0 && maxSx <= 319, '奔跑跟手: RUN 期玩家屏幕X max=$maxSx (镜头 maxCam=$maxCam)');
		var maxSxW = 0;
		f11.input.left = true; // 反向输入急停奔跑 (11415-11420)
		for( t in 0...20 ) b6.tickBattle();
		f11.input.left = false;
		f11.input.right = true;
		for( t in 0...240 ) {
			b6.tickBattle();
			if( t > 10 && f11.actionId == Aids.WALK ) {
				var sx = Std.int(f11.x) - b6.cameraX;
				if( sx > maxSxW ) maxSxW = sx;
			}
		}
		f11.input.right = false;
		check(maxSxW > 0 && maxSxW <= 319, '行走跟手: WALK 期玩家屏幕X max=$maxSxW');

		// ---- 7. 混战跟手压力: 4 人 (3 CPU 开脑) 玩家反复横跳, 全程不出屏 ----
		var b7 = new Battle();
		b7.viewW = 320;
		b7.stage = new kd.stage.StageView(1);
		b7.stage.stageW = w;
		var fp = makeF(0, 0);
		b7.addFighter(fp, 0);
		b7.placeFighter(fp, 240);
		var cpus:Array<Fighter> = [];
		for( i in 0...3 ) {
			var c = makeF(1 + i, 1 + i);
			c.playerIdx = -1;
			c.input = new kd.core.PlayerInput(1 + i);
			c.brain = new kd.fighter.CpuBrain(c, 2);
			b7.addFighter(c, 1);
			b7.placeFighter(c, 100 + 60 * i);
			cpus.push(c);
		}
		var badTick = -1;
		var badSx = 0;
		var dir = 1;
		for( t in 0...1200 ) {
			if( t % 90 == 0 ) dir = -dir; // 周期折返
			fp.input.dashed = t % 180 < 90;
			fp.input.right = dir > 0;
			fp.input.left = dir < 0;
			b7.tickBattle();
			if( fp.dead || fp.actionId == Aids.DEAD_GONE ) continue; // 被打死不测
			var sx = Std.int(fp.x) - b7.cameraX;
			if( sx < -4 || sx > 323 ) { badTick = t; badSx = sx; break; }
		}
		if( badTick >= 0 ) {
			var who = [];
			for( c in cpus ) who.push('x=${Std.int(c.x)}(sx=${Std.int(c.x) - b7.cameraX},aid=${c.actionId})');
			trace('[DOWNPROBE]   混战出屏 t=$badTick sx=$badSx cam=${b7.cameraX} px=${Std.int(fp.x)} aid=${fp.actionId} | ${who.join(" ")}');
		}
		check(badTick < 0, '混战跟手: 玩家全程在屏内 (出屏 t=$badTick sx=$badSx)');

		// ---- 8. 国夫投技 169 人体弹落地链 (17377-17433): 首触自伤+反弹, 二触 44/45 ----
		var b8 = new Battle();
		var f13 = makeF(0, 0), f14 = makeF(1, 1);
		ready(b8, f13, f14, w);
		f14.setStateHard(Aids.BODY_PROJECTILE); // 顶点释放等价态 (93 tick36 → 111 → 169)
		f14.facing = 1;
		f14.wx = f13.wx + 3000; f14.wy = f13.wy; f14.wz = -8000; // 离人 30px 空中, 模拟吸附跳顶点
		f14.airborne = true;
		f14.velX = 700; f14.velZ = 700; f14.gravity = 0;
		f14.throwDmg = 20; f14.projAtk = 20;
		f14.stateArg0 = 0;
		var hp6 = f14.hp;
		var bounced169 = false;
		while( b8.tick < 600 ) {
			b8.tickBattle();
			if( f14.actionId == Aids.BODY_PROJECTILE && f14.velZ == -400 ) { bounced169 = true; break; }
		}
		check(bounced169 && f14.hp < hp6, '169 首触: Hit03 自伤 ${hp6}→${f14.hp} + 反弹 vz=-400');
		var layFlat = false;
		while( b8.tick < 900 ) {
			b8.tickBattle();
			if( !f14.airborne && (f14.actionId == Aids.HELD_FRONT || f14.actionId == Aids.HELD_SIDE) ) { layFlat = true; break; }
		}
		check(layFlat, '169 二触 → 44/45 平躺 (aid=${f14.actionId}, 原 13 已勘误)');

		// ---- 9. 骑乘按 B → 139 跳踩, 落地体仍倒地 → 回 69 (11632-11637/17537-17563) ----
		var b9 = new Battle();
		var f15 = makeF(0, 0), f16 = makeF(1, 1);
		ready(b9, f15, f16, w);
		f16.setStateHard(Aids.HELD_FRONT);
		f16.getupTimer = 150; f16.getupArmed = 1; // setStateHard 不走提交装填, 手动等价
		f16.wx = f15.wx + 100; f16.wy = f15.wy; f16.wz = f15.wz;
		f15.mountTarget = f16;
		f15.setStateHard(Aids.STOMP_STAND);
		f15.input.pressedB = true;
		b9.tickBattle();
		f15.input.pressedB = false;
		var jumpOk = f15.actionId == Aids.MOUNT_JUMP && f15.airborne && f15.velZ >= -420 && f15.velZ <= -390;
		var hp7 = f16.hp;
		var remount = false;
		for( t in 0...90 ) {
			b9.tickBattle();
			if( f15.actionId == Aids.STOMP_STAND && !f15.airborne ) { remount = true; break; }
		}
		check(jumpOk, '69+B → 139 跳踩 (+348=-420)');
		check(f16.hp < hp7 || f16.actionId == Aids.HELD_BEHIND, '139 踩击命中身下体 (hp ${hp7}→${f16.hp}, aid=${f16.actionId})');
		check(remount && f15.mountTarget == f16, '139 落地体仍倒地 → 回 69 重骑');

		// ---- 10. マッハパンチII 182 (拳树出口 0x2F 无条件升级 11196; 真实块 sub_426990 34737-35217) ----
		var machF = -1;
		for( i in 0...Assets.chars.length )
			if( Assets.chars[i].specials.indexOf(0x2F) >= 0 ) { machF = i; break; }
		var b10 = new Battle();
		var f17 = makeF(machF, 0), f18 = makeF(0, 1);
		ready(b10, f17, f18, w);
		f18.wx = f17.wx + 600; f18.wy = f17.wy; f18.wz = f17.wz;
		f17.input.pressedA = true;
		b10.tickBattle();
		f17.input.pressedA = false;
		var machOk = f17.actionId == Aids.MACH_PUNCH;
		var hp8 = f18.hp;
		var hitCnt = 0;
		var machEnd = false;
		for( t in 0...60 ) {
			b10.tickBattle();
			if( f18.hitThisTick ) hitCnt++;
			if( t > 12 && (f17.actionId == Aids.IDLE_WINK || f17.actionId == Aids.IDLE) && !f17.airborne ) { machEnd = true; break; }
		}
		check(machF >= 0 && machOk, 'りき(charId=$machF) 按 A → 182 マッハパンチII');
		check(hitCnt > 0 && f18.hp < hp8, '182 段击命中 ${hitCnt} 次 (hp ${hp8}→${f18.hp})');
		check(machEnd, '182 ≤37 tick 正常退出 (TY 阈值 36/33/36/36)');

		// ---- 10b. 182 持械变体 (35127-35219: 0x2F+武器类型1 → 182, SO0 轻拳 194..196 + 重击 208..211, 退≥32→3) ----
		var b10b = new Battle();
		var f17b = makeF(machF, 0), f18b = makeF(0, 1);
		ready(b10b, f17b, f18b, w);
		var kn = new WeaponEnt(b10b);
		kn.active = true; kn.wtype = 1; kn.power = 200; kn.x = f17b.wx; kn.y = f17b.wy;
		b10b.pickupWeapon(f17b, kn, false);
		for( t in 0...16 ) b10b.tickBattle(); // SA=28 拾取 12t → 回 IDLE
		f18b.wx = f17b.wx + 600; f18b.wy = f17b.wy; f18b.wz = f17b.wz;
		f17b.input.pressedA = true;
		b10b.tickBattle();
		f17b.input.pressedA = false;
		var armedOk = f17b.holdWeapon && f17b.actionId == Aids.MACH_PUNCH;
		var frMap = new Map<Int, Int>();
		var hp8b = f18b.hp;
		var hitCntB = 0;
		var armedEnd = false;
		for( t in 0...90 ) {
			b10b.tickBattle();
			if( !frMap.exists(f17b.animTick) ) frMap.set(f17b.animTick, f17b.frameId);
			if( f18b.hitThisTick ) hitCntB++;
			if( f17b.actionId == Aids.IDLE && !f17b.airborne ) { armedEnd = true; break; }
		}
		check(armedOk, 'りき持拳扣 按 A → 182 持械变体 (非 142)');
		check(frMap.get(2) == 195 && frMap.get(3) == 195 && frMap.get(5) == 196 && frMap.get(8) == 195
			&& frMap.get(11) == 196 && frMap.get(14) == 208 && frMap.get(18) == 209 && frMap.get(21) == 210
			&& frMap.get(25) == 211
			&& kd.fighter.SeqTable.pickOf(kd.fighter.SeqTable.defOf(182, 100), 1).frame == 194,
			'182 持械帧梯 194/195/196×2+208..211 (got ${frMap.get(2)}/${frMap.get(3)}/${frMap.get(5)}/${frMap.get(8)}/${frMap.get(11)}/${frMap.get(14)}/${frMap.get(18)}/${frMap.get(21)}/${frMap.get(25)})');
		check(hitCntB > 0 && f18b.hp < hp8b, '182 持械段击命中 ${hitCntB} 次 (hp ${hp8b}→${f18b.hp})');
		check(armedEnd, '182 持械 tick≥32 退出 → SA=3');

		// ---- 11. 格挡削血不弹字 (12062-12071 直写 +214, 不经 sub_41261C) ----
		var b11 = new Battle();
		var f19 = makeF(0, 0), f20 = makeF(1, 1);
		ready(b11, f19, f20, w);
		var pops = 0;
		b11.onHurt = function(_) pops++;
		f20.setStateHard(Aids.GUARD);
		f20.input.cDown = true;
		f20.wx = f19.wx + 300; f20.wy = f19.wy; f20.wz = f19.wz;
		f20.facing = -1;
		for( t in 0...5 ) b11.tickBattle();
		var ghp = f20.hp;
		f19.input.pressedA = true;
		b11.tickBattle();
		f19.input.pressedA = false;
		for( t in 0...45 ) b11.tickBattle(); // 攻方吃 6 tick 命中停顿, 等拳完整收招
		check(f20.actionId == Aids.GUARD && f20.hp < ghp && pops == 0, '格挡削血 hp ${ghp}→${f20.hp} 且无弹字 (onHurt=${pops})');
		f20.setStateHard(Aids.IDLE);
		f20.input.cDown = false;
		f20.wx = f19.wx + 300; f20.wy = f19.wy; f20.wz = f19.wz; // 格挡击退已滑出拳程, 重新贴脸
		var hp9 = f20.hp;
		f19.input.pressedA = true;
		b11.tickBattle();
		f19.input.pressedA = false;
		for( t in 0...45 ) b11.tickBattle();
		check(f20.hp < hp9 && pops == 1, '普通命中弹字对照 (hp ${hp9}→${f20.hp}, onHurt=${pops})');

		// ---- 12. 武器: 生成→拾取→持械攻击→投掷→弹命中 (sub_4914CC/4917E7/10814-11043) ----
		var b12 = new Battle();
		var f21 = makeF(0, 0), f22 = makeF(1, 1);
		ready(b12, f21, f22, w);
		b12.initWeapons();
		check(b12.weapons.length == kd.core.Config.weaponCount && b12.weapons[0].active,
			'initWeapons 布槽 (${b12.weapons.length}=${kd.core.Config.weaponCount})');
		var wd = b12.weapons[0];
		var fell = false;
		for( t in 0...300 ) {
			b12.tickBattle();
			if( wd.state == WeaponEnt.LIE ) { fell = true; break; }
		}
		check(fell, '开局武器直接躺地 (state=${wd.state}, type=${wd.wtype}, power=${wd.power})');
		wd.wtype = 11; // 布槽类型随机 — type12 球按 A 本就转 143 投掷 (原版行为), 固定 11 使本节假设成立
		// 拾取: 行走按住 A, 武器放脚边 (人类拾取门 = 按压窗 recentA/pressedA; 直接注入需自带边沿)
		wd.x = f21.wx; wd.y = f21.wy; wd.z = 0;
		f21.input.right = true;
		f21.input.aDown = true;
		f21.input.pressedA = true;
		var picked = false;
		for( t in 0...30 ) {
			b12.tickBattle();
			if( f21.holdWeapon && f21.heldWeapon == wd ) { picked = true; break; }
		}
		f21.input.right = false;
		f21.input.aDown = false;
		check(picked && wd.state == WeaponEnt.HELD && f21.actionId == Aids.PICKUP_WEAPON, '行走按住 A → SA=28 拾取挂手');
		for( t in 0...20 ) b12.tickBattle(); // 等捡武器动画结束
		// 持械拳 (char0/1 均无武器特技 → 默认 142)
		var hp10 = f22.hp;
		f21.input.pressedA = true;
		b12.tickBattle();
		f21.input.pressedA = false;
		check(Fighter.isStrikeState(f21.actionId) && f21.holdWeapon, '持械拳 → 攻击态 (${f21.actionId})');
		for( t in 0...40 ) b12.tickBattle(); // 收招
		// 投掷: 按 B → 143, tick9 掷出
		f21.input.pressedB = true;
		b12.tickBattle();
		f21.input.pressedB = false;
		check(f21.actionId == Aids.WEAPON_THROW && f21.heldWeapon == wd, '按 B → 143 投掷起手');
		var released = false;
		for( t in 0...20 ) {
			b12.tickBattle();
			if( f21.heldWeapon == null ) { released = true; break; }
		}
		check(released && wd.state == WeaponEnt.FLY && wd.thrown && wd.dmg > 0,
			'tick9 掷出 → 飞行弹 (dmg=${wd.dmg}, vx=${wd.vx})');
		// 命中: 弹瞬移到目标身前
		var hp11 = f22.hp;
		wd.x = f22.wx - wd.vx * 3;
		wd.y = f22.wy; wd.z = f22.wz - 600;
		var hitOk = false;
		for( t in 0...40 ) {
			b12.tickBattle();
			if( f22.hp < hp11 ) { hitOk = true; break; }
		}
		check(hitOk, '投掷弹命中 → 扣血 (hp ${hp11}→${f22.hp})');

		// ---- 13. 133 跳砸帧相 (docs §4.1: 上升帧 25, 过最高点下落才切 54 肘击; 132→55) ----
		var b13 = new Battle();
		var f23 = makeF(0, 0), f24 = makeF(1, 1);
		ready(b13, f23, f24, w);
		f24.setStateHard(Aids.HELD_SIDE); // 附近倒地体 → A 出 133 (11365-11368)
		f24.getupTimer = 120; // setStateHard 不走装填链, 手动续倒地计时防秒起
		f24.wx = f23.wx + 1000; f24.wy = f23.wy; f24.wz = f23.wz; // 600<dx≤1600: 举人窗之外, 跳砸窗之内
		f23.input.pressedA = true;
		b13.tickBattle();
		f23.input.pressedA = false;
		var aidPress = f23.actionId;
		var poundOk = aidPress == Aids.POUND_PUNCH;
		f23.resolveFrame();
		var riseFrame = f23.frameId;
		var fallFrame = -1;
		for( t in 0...90 ) {
			b13.tickBattle();
			if( f23.velZ >= 0 && f23.actionId == Aids.POUND_PUNCH ) {
				f23.resolveFrame();
				fallFrame = f23.frameId;
				break;
			}
		}
		check(poundOk, '倒地体旁按 A → 133 跳砸 (按下当拍 aid=$aidPress, f24=${f24.actionId})');
		check(riseFrame == 25, '133 上升段帧 25 (got $riseFrame)');
		check(fallFrame == 54, '133 下落段帧 54 肘击 (got $fallFrame)');

		// ---- 14. KO 掉落 (AID 80 tick==1 → onFighterGone, sub_456A74 45180-45193) ----
		var b14 = new Battle();
		var f27 = makeF(0, 0), f28 = makeF(1, 1);
		ready(b14, f27, f28, w);
		{ // 额外敌队成员: f28 死亡不触发终局 (胜利姿势钉位会锁死拾取者, 81 无输入)
			var f29 = makeF(2, 2);
			b14.addFighter(f29, 1);
			b14.placeFighter(f29, 60);
			f29.facing = -1;
		}
		f28.setStateHard(Aids.HELD_SIDE); // 45 仰卧
		f28.scriptDamage(9999, f27, null); // 致死 → ko() → 死亡前置 78/79
		var gone14 = false;
		for( t in 0...200 ) {
			b14.tickBattle();
			if( f28.actionId == Aids.DEAD_GONE ) { gone14 = true; break; }
		}
		check(gone14, '死亡链 45→78/79→80 消滅 (tick${f28.animTick})');
		check(b14.items.length > 0, '80 tick==1 随机掉落 (items=${b14.items.length})');
		// 拾取: 按压窗语义下「按住 A 走过去」会先出拳错过窗口 — 直接置于道具上, tick1 命中近距搜索
		if( b14.items.length > 0 ) {
			var it14 = b14.items[0];
			f27.wx = Std.int(it14.x * 100);
			f27.wy = Std.int(it14.y * 100);
			f27.input.aDown = true;
			f27.input.pressedA = true; // 直接注入的按住需配边沿 (按压窗语义, L10814-10821)
			var picked14 = false;
			for( t in 0...60 ) {
				b14.tickBattle();
				if( b14.items.length == 0 ) { picked14 = true; break; }
			}
			f27.input.right = false;
			f27.input.aDown = false;
			check(picked14, '行走按住 A → 拾取道具移除 (SA=27)');
		}

		trace('[DOWNPROBE] ==== ' + (fails == 0 ? 'PASS ✓' : 'FAIL ✗ ($fails 失败)') + ' ($checks 项) ====');
		#if js
		js.Syntax.code("window.__kdProbe = {0}", { ok: fails == 0, checks: checks, fails: fails });
		#end
	}
}
