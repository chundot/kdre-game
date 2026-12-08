package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/** 武器实体无渲染回归: 开局躺地生成 (sub_490BDC 落下支) / 类型帧式 (sub_4967E4 state2/3) / 拾取→投掷→落地链。 */
@:access(kd.fighter.Fighter)
@:access(kd.core.Battle)
class WeaponFlowTest {

	public static function run(?mapData:kd.parsers.Types.StageMapData):Dynamic {
		var spawnOk = testSpawnLie();
		var frameOk = testTypeFrames();
		var chainOk = testPickupThrowChain();
		var landOk = testThrowLands();
		var rollOk = testRollStop(mapData);
		var knockOk = testKnockChain(mapData);
		var throwHeightOk = testThrowReleaseFrameAndHeight();
		var bombOk = testBombEffects();
		var meleeOk = testWeaponMeleeAttackBox();
		var tireBounceOk = testTireElasticWall(mapData);
		var heavyKnockOk = testHeavyWeaponHitAndKnock(mapData);
		var throwRecoveryOk = testDodgeballSpeedAndWeaponThrowRecovery();
		var hitReactOk = testWeaponHitReactions();
		var clampOk = testThrowClampOrder();
		var defLandOk = testDefaultThrowLandsLie(mapData);
		var bounceOk = testFighterVsTerrainBounce();
		var catchWinOk = testCatchWindow();
		var catchArmOk = testCatchWindowArm();
		var shootOk = testShootSpecials();
		var dropOk = testDropBouncesThenLies(mapData);
		var ok = spawnOk && frameOk && chainOk && landOk && rollOk && knockOk && throwHeightOk && bombOk && meleeOk && tireBounceOk && heavyKnockOk && throwRecoveryOk && hitReactOk && clampOk && defLandOk && bounceOk && catchWinOk && catchArmOk && shootOk && dropOk;
		trace('[WEAPONFLOW] ==== ${ok ? "PASS ✓" : "FAIL ✗"} (spawn=$spawnOk frames=$frameOk chain=$chainOk land=$landOk roll=$rollOk knock=$knockOk throwHeight=$throwHeightOk bomb=$bombOk melee=$meleeOk tireBounce=$tireBounceOk heavyKnock=$heavyKnockOk throwRecovery=$throwRecoveryOk hitReact=$hitReactOk clamp=$clampOk defLand=$defLandOk bounce=$bounceOk catchWin=$catchWinOk catchArm=$catchArmOk shoot=$shootOk drop=$dropOk) ====');
		return { ok: ok, spawn: spawnOk, frames: frameOk, chain: chainOk, land: landOk, roll: rollOk, knock: knockOk, throwHeight: throwHeightOk, bomb: bombOk, melee: meleeOk, tireBounce: tireBounceOk, heavyKnock: heavyKnockOk, throwRecovery: throwRecoveryOk, hitReact: hitReactOk, clamp: clampOk, defLand: defLandOk, bounce: bounceOk, catchWin: catchWinOk, catchArm: catchArmOk, shoot: shootOk, drop: dropOk };
	}

	/** 反弹/打飞链必须收敛 (2026-09 报障「地面滚动永不停止」根因: 滚中被撞→state3 滑行无摩擦; 撞墙跳→落地重滚):
	 *  滚中轮胎 knockBounce → roll=3 → 起跳 → 触地链 → 躺地; knocked() 打飞 ×90% 衰减 → 躺地 */
	static function testKnockChain(?mapData:kd.parsers.Types.StageMapData):Bool {
		var ok = true;
		// ① 滚中轮胎被反弹 → 全停
		{
			var b = new Battle();
			if( mapData != null ) b.map = new kd.stage.StageMap(mapData, mapData.widthInTiles * 8);
			var f0 = new Fighter();
			f0.input = new kd.core.PlayerInput(-1);
			b.addFighter(f0, 0); // 占位: 防止 checkFinish 零队伍平局冻结模拟
			var w = new WeaponEnt(b);
			w.active = true; w.wtype = 3; w.state = WeaponEnt.FLY; w.roll = 1;
			w.thrown = false; w.hitOk = true; w.bounces = 3;
			w.x = 20000; w.y = 8800; w.z = -b.groundZAt(w.x, w.y);
			w.vx = 250; w.vy = 0; w.vz = 0; w.az = 0;
			w.phase = 200; // 越过 160 相位门, 排除摩擦路径干扰
			b.weapons.push(w);
			w.knockBounce(); // sub_494754: vx 反向减半 + 类型尾 1→3
			ok = ok && w.roll == 3 && w.hitOk == false && w.vx == -125;
			var lied = false;
			for( i in 0...900 ) {
				b.tickBattle();
				if( w.state == WeaponEnt.LIE ) { lied = true; break; }
			}
			ok = ok && lied && w.vx == 0;
			if( !lied ) trace('[WEAPONFLOW] knock① 调试: state=${w.state} roll=${w.roll} vx=${w.vx} z=${w.z}');
		}
		// ② 攻击打飞 (sub_494257): vx=10×伤害 钳 [100,2000], ×90%/tick 衰减 → 躺地
		{
			var b = new Battle();
			if( mapData != null ) b.map = new kd.stage.StageMap(mapData, mapData.widthInTiles * 8);
			var f1 = new Fighter();
			b.addFighter(f1, 0);
			var w = new WeaponEnt(b);
			w.active = true; w.wtype = 3;
			w.x = f1.wx + 500; w.y = f1.wy; w.z = f1.wz;
			b.weapons.push(w);
			w.knocked(f1, 30, 1, false);
			ok = ok && w.state == WeaponEnt.KNOCK && w.vx == 300 && w.vy == 0 && w.dmg == Std.int(w.power / 5) + 30;
			var lied2 = false;
			for( i in 0...900 ) {
				b.tickBattle();
				if( w.state == WeaponEnt.LIE ) { lied2 = true; break; }
			}
			ok = ok && lied2 && w.vx == 0;
			if( !lied2 ) trace('[WEAPONFLOW] knock② 调试: state=${w.state} vx=${w.vx} z=${w.z}');
		}
		// ③ 球定向投: 地面平投 vz=0 (瞄 targetZ−1500 = 出手高); 空中投 vz<0 俯冲且钳制 ≤0
		{
			var b = new Battle();
			var f1 = new Fighter();
			f1.input = new kd.core.PlayerInput(-1);
			b.addFighter(f1, 0);
			f1.wx = 20000; f1.facing = 1;
			var tgt = new Fighter();
			b.addFighter(tgt, 1);
			tgt.wx = 30000; tgt.wy = f1.wy; tgt.wz = 0;
			var w = new WeaponEnt(b);
			w.active = true; w.wtype = 12; w.power = 135;
			w.x = f1.wx; w.y = f1.wy; w.z = 0;
			b.weapons.push(w);
			b.pickupWeapon(f1, w, false);
			w.track = tgt;
			f1.throwWType = 12;
			w.throwFrom(f1, Aids.WEAPON_THROW);
			// 地面: 裸战士无手锚点 → 出手 z=−400 低于瞄点 (targetZ−1500=−1500) → 上升接近瞄点 (vz<0);
			// 实机手位 ≈15px ≈ 瞄点高度 → vz≈0 平飞。
			// 净速 = 160×max(|cosθ|,|sinθ|) 保号交换 (L72273-94, 2026-09 核准) — 近水平瞄准 ≈159 ≠ 旧近似 160
			ok = ok && w.vy == 0 && w.vz < 0 && w.vx >= 113 && w.vx <= 160;
			// 跳跃出手: 空中投掷为向下斜线 vz=+|vx|/2, az=0 (L72150-72157) 俯冲砸地
			w.state = WeaponEnt.HELD; w.holder = f1;
			f1.heldWeapon = w; f1.holdWeapon = true;
			f1.airborne = true; f1.wz = -3000; // 跳至 30px 高
			w.throwFrom(f1, Aids.WEAPON_THROW);
			ok = ok && w.vz > 0 && Math.abs(w.vz - Std.int(Math.abs(w.vx) / 2)) <= 2;
			f1.airborne = false; f1.wz = 0;
			return report('反弹/打飞链收敛 + 球定向投 vz 基准', ok);
		}
	}

	/** 贴地滚/滑必须停转 (2026-09 报障「地面滚动永不停止」): type3/8/10/12 投出后泵 tick 直到躺地, 输出轨迹采样 */
	static function testRollStop(?mapData:kd.parsers.Types.StageMapData):Bool {
		var ok = true;
		for( t in [3, 8, 10, 12] ) {
			var b = new Battle();
			if( mapData != null ) b.map = new kd.stage.StageMap(mapData, mapData.widthInTiles * 8);
			var f1 = new Fighter();
			f1.input = new kd.core.PlayerInput(-1);
			b.addFighter(f1, 0);
			f1.wx = 20000; f1.facing = 1;
			var w = new WeaponEnt(b);
			w.active = true;
			w.wtype = t;
			b.weapons.push(w);
			b.pickupWeapon(f1, w, false);
			f1.setState(Aids.WEAPON_THROW);
			for( i in 0...12 )
				if( w.state != WeaponEnt.FLY ) b.tickBattle();
			var stopped = false;
			var rollStart = -1;
			var rollTicks = 0;
			for( i in 0...3000 ) {
				b.tickBattle();
				if( rollStart >= 0 ) rollTicks++;
				if( w.roll == 1 && rollStart < 0 ) rollStart = i;
				if( w.state == WeaponEnt.LIE || !w.active ) {
					var parked = !w.active || w.x <= 0 || w.x >= b.fieldWidth() * 100;
					if( parked ) {
						trace('[WEAPONFLOW] roll type$t: 未在场内停转就出场/消失 state=${w.state} x=${Std.int(w.x / 100)} vx=${w.vx}');
						ok = false;
					} else {
						stopped = true;
						trace('[WEAPONFLOW] roll type$t: ${rollStart >= 0 ? "roll@t" + rollStart : "未滚"} → LIE 滚动 ${rollTicks} tick, 末 vx=${w.vx}');
					}
					break;
				}
				if( i % 300 == 0 )
					trace('[WEAPONFLOW] roll type$t t=$i: state=${w.state} roll=${w.roll} ph=${w.phase} vx=${w.vx} z=${Std.int(-w.z / 100)} x=${Std.int(w.x / 100)}');
			}
			if( !stopped ) {
				trace('[WEAPONFLOW] roll type$t: 3000 tick 未停! state=${w.state} roll=${w.roll} ph=${w.phase} vx=${w.vx} x=${Std.int(w.x / 100)}');
				ok = false;
			}
		}
		return report('贴地滚/滑停转 (type3/8/10/12)', ok);
	}

	/** 掉武器 (sub_494979): state3 +172=1 从手高下落, 落地弹跳后躺地; type3 预置 +76=4 弹后不转持续滚 */
	static function testDropBouncesThenLies(?mapData:kd.parsers.Types.StageMapData):Bool {
		var ok = true;
		for( t in [0, 3] ) {
			var b = new Battle();
			if( mapData != null ) b.map = new kd.stage.StageMap(mapData, mapData.widthInTiles * 8);
			var f = new Fighter();
			f.input = new kd.core.PlayerInput(-1);
			b.addFighter(f, 0);
			f.wx = 20000; f.wy = 8800; f.wz = 0; f.facing = 1;
			var w = new WeaponEnt(b);
			w.active = true;
			w.wtype = t;
			b.weapons.push(w);
			b.pickupWeapon(f, w, false);
			w.z = f.wz - 1800; // 手高约 18px, 模拟锚点
			b.dropWeapon(f);
			ok = ok && w.state == WeaponEnt.ROLL && w.thrown && w.az == 30 && w.vx == 0
				&& (t != 3 || w.roll == 4);
			var bounced = false;
			var lied = false;
			for( i in 0...400 ) {
				var z0 = w.z;
				b.tickBattle();
				if( w.vz < 0 ) bounced = true;
				if( w.z < z0 - 50 ) bounced = true;
				if( w.state == WeaponEnt.LIE && w.x > 0 && w.x < b.fieldWidth() * 100 ) {
					lied = true;
					break;
				}
			}
			if( !(lied && bounced && w.vx == 0 && !w.thrown) ) {
				trace('[WEAPONFLOW] drop type$t: lied=$lied bounced=$bounced state=${w.state} vx=${w.vx} z=${w.z} bounces=${w.bounces} roll=${w.roll}');
				ok = false;
			}
		}
		return report('掉落手高直落弹跳后躺地 (type0/3)', ok);
	}

	/** 开局生成: fall=1 直接躺地 (z=−ground, state0); 重生路径才 z=−24000 天降 +172=1 */
	static function testSpawnLie():Bool {
		var b = new Battle();
		b.initWeapons();
		var ok = b.weapons.length > 0;
		for( w in b.weapons )
			ok = ok && w.active && w.state == WeaponEnt.LIE && w.dir == 0
				&& w.z == -b.groundZAt(w.x, w.y) && w.az == 0 && !w.thrown && !w.hitOk
				&& w.frame == WeaponEnt.HELD_POSES[11 * w.wtype + 7]
				&& w.vx == 0 && w.vy == 0 && w.vz == 0;
		// 重生: 天降 (L74277-74302 重摇类型 + z=-24000 + FLY +172=1; 转移 tick 帧号保持「旧类型」躺地值)
		var r = b.weapons[0];
		r.toRespawn();
		ok = ok && r.state == WeaponEnt.RESPAWN;
		var t0 = r.wtype;
		r.timer = 1;
		r.update();
		ok = ok && r.state == WeaponEnt.FLY && r.z <= -24000 && r.az == 30 && r.thrown && !r.hitOk
			&& r.frame == WeaponEnt.HELD_POSES[11 * t0 + 7];
		return report('开局直接躺地 + 重生天降', ok);
	}

	/** 类型帧式抽样 (sub_4967E4 state2/3 共用块): 相位迁移清零后各式首 tick 值 */
	static function testTypeFrames():Bool {
		var b = new Battle();
		inline function mk(t:Int):WeaponEnt {
			var w = new WeaponEnt(b);
			w.active = true;
			w.wtype = t;
			w.state = WeaponEnt.FLY;
			w.z = -5000; // 悬空: 避免 vz=0/az=0 的平飞支立即触发落地判定
			return w;
		}
		var w0 = mk(0);
		var w1 = mk(1);
		var w4 = mk(4);
		var w9 = mk(9);
		var w12 = mk(12);
		var ok = true;
		// phase=1: type0 → ((0)/4%8+1)/2%2+14 = 14 (dir 首 tick 即翻转: (phase-1)%8==0, 不断言); type1 → 16
		w0.update(); w1.update(); w4.update(); w9.update(); w12.update();
		ok = ok && w0.frame == 14
			&& w1.frame == 16
			&& w4.frame == 40
			&& w9.frame == 92 && w9.variant == 0
			&& w12.frame == 165;
		// 推进到 phase=5: type0 → 15; type4 → 5/2=2 → 42; type9 → 92 (变体 5/10=0); type12 → 166
		for( i in 0...4 ) { w0.update(); w4.update(); w9.update(); w12.update(); }
		ok = ok && w0.frame == 15 && w4.frame == 42 && w9.frame == 92 && w9.variant == 0 && w12.frame == 166;
		// 再推进 5 tick 到 phase=10: type9 变体 = 1; type12 → 10/4=2 → 167
		for( i in 0...5 ) { w9.update(); w12.update(); }
		ok = ok && w9.frame == 92 && w9.variant == 1 && w12.frame == 167;
		return report('类型帧式 type0/1/4/9/12 抽样', ok);
	}

	/** 拾取 → 143 投出链: pickupWeapon 挂手清窗; tick9 throwFrom → FLY/thrown/hitOk/相位重置帧14 */
	static function testPickupThrowChain():Bool {
		var b = new Battle();
		var f1 = new Fighter();
		f1.input = new kd.core.PlayerInput(-1);
		b.addFighter(f1, 0);
		f1.wx = 20000; f1.facing = 1;
		var w = new WeaponEnt(b);
		w.active = true;
		w.wtype = 0;
		w.state = WeaponEnt.LIE;
		w.x = f1.wx; w.y = f1.wy; w.z = f1.wz;
		b.weapons.push(w);
		b.pickupWeapon(f1, w, false);
		var ok = f1.holdWeapon && f1.heldWeapon == w && w.state == WeaponEnt.HELD && f1.catchTimer == 0;
		f1.setState(Aids.WEAPON_THROW); // tick9 掷出 (非球)
		for( i in 0...12 )
			if( w.state != WeaponEnt.FLY ) b.tickBattle();
		if( !(w.state == WeaponEnt.FLY && w.thrown && w.hitOk && w.holder == null && w.frame == 14 && w.dmg > 0 && w.kType == 5) )
			trace('[WEAPONFLOW] chain 调试: state=${w.state} thrown=${w.thrown} hitOk=${w.hitOk} frame=${w.frame} dir=${w.dir} dmg=${w.dmg} f1aid=${f1.actionId} at=${f1.animTick} held=${f1.holdWeapon}');
		ok = f1.holdWeapon == false && w.state == WeaponEnt.FLY && w.thrown && w.hitOk && w.holder == null
			&& w.frame == 14 // 相位重置 (lastState 迁移) → 首帧 14 (dir 首 tick 翻转属 8tick 翻滚节拍, 不断言)
			&& w.dmg > 0 && w.kType == 5;
		return report('拾取→143→throwFrom 链', ok);
	}

	/** 投出后落地: type3 触地弹 2 次后留 state2 贴地滚 (+76=1 无摩擦, C L73263-73279); 接住清 thrown (hitReg 门) */
	static function testThrowLands():Bool {
		var b = new Battle();
		var f1 = new Fighter();
		f1.input = new kd.core.PlayerInput(-1);
		b.addFighter(f1, 0);
		f1.wx = 20000; f1.facing = 1;
		var w = new WeaponEnt(b);
		w.active = true;
		w.wtype = 3;
		b.weapons.push(w);
		b.pickupWeapon(f1, w, false);
		f1.setState(Aids.WEAPON_THROW);
		for( i in 0...12 )
			if( w.state != WeaponEnt.FLY ) b.tickBattle(); // 等待 tick9 掷出
		var landed = false;
		var usedTicks = 0;
		for( i in 0...400 ) {
			b.tickBattle();
			if( w.state != WeaponEnt.FLY || w.roll == 1 ) { landed = true; usedTicks = i; break; }
		}
		if( !(landed && (w.state == WeaponEnt.FLY || w.state == WeaponEnt.ROLL) && w.roll == 1 && !w.thrown && w.frame >= 27 && w.frame <= 30) )
			trace('[WEAPONFLOW] land 调试: landed=$landed state=${w.state} roll=${w.roll} frame=${w.frame} thrown=${w.thrown} z=${Std.int(w.z / 100)} x=${Std.int(w.x / 100)} vx=${w.vx} vz=${w.vz} bounces=${w.bounces} ticks=$usedTicks');
		var ok = landed && (w.state == WeaponEnt.FLY || w.state == WeaponEnt.ROLL) && w.roll == 1 && !w.thrown && w.frame >= 27 && w.frame <= 30;
		return report('type3 投掷落地 → state2 贴地滚 (+76=1, 帧 27..30)', ok);
	}

	/** 投掷出手采样释放帧 133/143 锚点 (消除高举过头帧 130 偏移) */
	static function testThrowReleaseFrameAndHeight():Bool {
		var b = new Battle();
		var f1 = new Fighter();
		f1.input = new kd.core.PlayerInput(-1);
		b.addFighter(f1, 0);
		f1.wx = 20000; f1.wz = 0; f1.facing = 1;
		var w = new WeaponEnt(b);
		w.active = true;
		w.wtype = 0; // 默认轻型武器
		b.weapons.push(w);
		b.pickupWeapon(f1, w, false);
		f1.setState(Aids.WEAPON_THROW);
		// 动作 143 段时长为 4, 4, 4, 10000.
		// tick 1..4: frame 129
		// tick 5..8: frame 130
		// tick 9: 掷出时进入段 2 (frame 133)
		for( i in 0...12 ) {
			if( w.state != WeaponEnt.FLY ) b.tickBattle();
		}
		// 校验其释放高度: 脚底 wz=0, hy=-14, 屏幕 z 应在 [-2200, -1400] 范围 (不再是原先误用头顶帧 130 算出的 -2800)
		var ok = w.state == WeaponEnt.FLY && w.thrown && (w.z >= -2200 && w.z <= -1400);
		return report('投掷出手采样释放帧 133/143 锚点高度正常', ok);
	}

	/** 大小炸弹引信效果: 小炸弹躺地按 3 阶段切换冒烟/火花帧, 大炸弹引信 +71=2 实心橙 */
	static function testBombEffects():Bool {
		var b = new Battle();
		// 小炸弹 type 11
		var w11 = new WeaponEnt(b);
		w11.active = true;
		w11.wtype = 11;
		w11.state = WeaponEnt.LIE;
		w11.fuse = 200; // 阶段 1: >= 180
		w11.update();
		var v1 = w11.variant; // 0..1
		w11.fuse = 100; // 阶段 2: 60..179
		w11.update();
		var v2 = w11.variant; // 2..3
		w11.fuse = 30; // 阶段 3: < 60
		w11.update();
		var v3 = w11.variant; // 4..5
		// 引爆小炸弹: variant 必须重置为 0, frame+variant 必在 153..156 爆炸区间, 绝不能偏入 157..160 躲避球
		w11.explode();
		w11.update();
		var boomFrame = w11.frame + w11.variant;
		var boomSmallOk = w11.variant == 0 && w11.kType == 16 && (boomFrame >= 153 && boomFrame <= 156);
		var smallOk = (v1 >= 0 && v1 <= 1) && (v2 >= 2 && v2 <= 3) && (v3 >= 4 && v3 <= 5) && boomSmallOk;

		// 大炸弹 type 13
		var w13 = new WeaponEnt(b);
		w13.active = true;
		w13.wtype = 13;
		w13.state = WeaponEnt.LIE;
		w13.fuse = 120; // fuse >= 60 慢闪烁
		var flashesSlow = false;
		for( i in 0...10 ) {
			w13.fuse--;
			w13.update();
			if( w13.flashKind == 2 ) flashesSlow = true;
		}
		w13.fuse = 30; // fuse < 60 快闪烁
		w13.update();
		var f1 = w13.flashKind;
		w13.fuse = 29;
		w13.update();
		var f2 = w13.flashKind;
		var fastOk = (f1 != f2);
		w13.explode();
		var resetOk = w13.flashKind == 0 && w13.variant == 0 && w13.kType == 24; // 大炸弹 kType=24

		// 被持: +71 驱动无状态门 (L71311); 仅 fuse>0 (投出后) 才闪; 开局 fuse=0 不闪
		var wHeld = new WeaponEnt(b);
		wHeld.active = true;
		wHeld.wtype = 13;
		wHeld.state = WeaponEnt.HELD;
		wHeld.fuse = 30; // update 头全局递减 → 29 奇数 → +71=2 (L73429-73433)
		wHeld.update();
		var heldOn = wHeld.flashKind == 2;
		wHeld.fuse = 0;
		wHeld.update();
		var heldOff = wHeld.flashKind == 0;
		var bigOk = flashesSlow && fastOk && resetOk && heldOn && heldOff;

		return report('大小炸弹引信冒烟变体与橙黄闪光及爆炸帧', smallOk && bigOk);
	}

	/** 持械近战攻击判定框必须包含手部锚点 (C sub_443B2A L38321-38330) */
	static function testWeaponMeleeAttackBox():Bool {
		var b = new Battle();
		var f1 = new Fighter();
		f1.input = new kd.core.PlayerInput(-1);
		b.addFighter(f1, 0);
		f1.wx = 20000; f1.wz = 0; f1.facing = 1;
		var w = new WeaponEnt(b);
		w.active = true; w.wtype = 0; // 木刀
		b.weapons.push(w);
		b.pickupWeapon(f1, w, false);
		// 动作 142 (持械挥击): tick10 到达段2 挥砍判定帧 131 (poseClass=10)
		f1.setState(142);
		for( i in 0...10 ) b.tickBattle();
		var f = f1.currentFrame();
		var box = f1.attackBox();
		var ok = false;
		if( f != null && box != null && kd.res.Assets.weaponCg != null ) {
			var wf = WeaponEnt.heldFrame(w.wtype, f.poseClass);
			if( wf > 0 && wf < kd.res.Assets.weaponCg.length ) {
				var whb = kd.res.Assets.weaponCg[wf].hitBox;
				var expectedL = f1.x - f.handX - whb.right;
				var expectedR = f1.x - f.handX - whb.left;
				ok = Math.abs(box.l - expectedL) < 0.01 && Math.abs(box.r - expectedR) < 0.01;
			}
		}
		return report('持械近战攻击判定包含手部锚点偏移', ok);
	}

	/** 轮胎撞墙走 sub_494754: vx 反向减半 + type3 roll 1→3 起跳, 触地链全停 (禁止弹性绳保速永滚) */
	static function testTireElasticWall(?mapData:kd.parsers.Types.StageMapData):Bool {
		if( mapData == null ) return true;
		var b = new Battle();
		b.map = new kd.stage.StageMap(mapData, mapData.widthInTiles * 8);
		var f0 = new Fighter();
		f0.input = new kd.core.PlayerInput(-1);
		b.addFighter(f0, 0);
		var w = new WeaponEnt(b);
		w.active = true; w.wtype = 3; w.state = WeaponEnt.FLY; w.roll = 1;
		w.thrown = false; w.hitOk = true;
		w.x = 8000; w.y = 4800; w.z = 0;
		w.vx = -300; w.vy = 0; w.vz = 0; w.az = 0;
		b.weapons.push(w);
		var bounced = false;
		for( i in 0...30 ) {
			b.tickBattle();
			if( w.vx > 0 ) { bounced = true; break; }
		}
		var lied = false;
		for( i in 0...400 ) {
			b.tickBattle();
			if( w.state == WeaponEnt.LIE ) { lied = true; break; }
		}
		var ok = bounced && lied && w.vx == 0;
		if( !ok )
			trace('[WEAPONFLOW] tireWall 调试: bounced=$bounced lied=$lied state=${w.state} roll=${w.roll} vx=${w.vx}');
		return report('轮胎撞墙 knockBounce 后停转躺地', ok);
	}

	/** 箱子垃圾桶等重型武器受击碰撞产生初速、攻击判定与击飞敌人 (sub_466BEC/sub_49530B/sub_494257) */
	static function testHeavyWeaponHitAndKnock(?mapData:kd.parsers.Types.StageMapData):Bool {
		var b = new Battle();
		if( mapData != null ) b.map = new kd.stage.StageMap(mapData, mapData.widthInTiles * 8);
		var f1 = new Fighter();
		f1.input = new kd.core.PlayerInput(-1);
		f1.hp = f1.maxHp = 240;
		f1.punch = f1.kick = 100;
		f1.attackDepth = 5;
		b.addFighter(f1, 0);
		f1.wx = 10000; f1.wy = 8000; f1.wz = 0; f1.facing = 1;

		var f2 = new Fighter();
		f2.input = new kd.core.PlayerInput(-1);
		f2.hp = f2.maxHp = 230;
		f2.defense = 100;
		b.addFighter(f2, 1);
		f2.wx = 14000; f2.wy = 8000; f2.wz = 0; f2.facing = -1;

		// 1. 木箱 (type 8): 躺地时 frame=72, damageBox 非零 ([-8, -13, 7, 0]), hitBox 为零
		var w8 = new WeaponEnt(b);
		w8.active = true; w8.wtype = 8; w8.state = WeaponEnt.LIE;
		w8.x = 11800; w8.y = 8000; w8.z = 0;
		w8.frame = WeaponEnt.heldFrame(8, 7); // 72
		b.weapons.push(w8);

		// f1 出踢 (动作 123, tick 6 到达判定帧 1)
		f1.setState(123);
		var knockedOk = false;
		for( i in 0...10 ) {
			b.tickBattle();
			if( w8.state == WeaponEnt.KNOCK ) {
				knockedOk = w8.vx > 0 && w8.hitOk && w8.frame == 73 && w8.kType == 5;
				break;
			}
		}

		// 2. 木箱滑行撞击敌人 f2
		var enemyHit = false;
		var startHp = f2.hp;
		for( i in 0...30 ) {
			b.tickBattle();
			if( f2.hp < startHp ) {
				enemyHit = true;
				break;
			}
		}

		// 3. 铁桶/垃圾桶 (type 9): 躺地时 frame=84, 被击中后转 KNOCK, frame 切换为 88
		var w9 = new WeaponEnt(b);
		w9.active = true; w9.wtype = 9; w9.state = WeaponEnt.LIE;
		w9.x = 11800; w9.y = 8000; w9.z = 0;
		w9.frame = WeaponEnt.heldFrame(9, 7); // 84
		b.weapons.push(w9);

		f1.setState(123);
		var trashCanOk = false;
		for( i in 0...10 ) {
			b.tickBattle();
			if( w9.state == WeaponEnt.KNOCK ) {
				trashCanOk = w9.vx > 0 && w9.hitOk && w9.frame == 88;
				break;
			}
		}

		return report('重型武器(木箱/垃圾桶)受击碰撞产生初速并击飞敌人', knockedOk && enemyHit && trashCanOk);
	}

	static function testDodgeballSpeedAndWeaponThrowRecovery():Bool {
		var b = new Battle();
		var f1 = new Fighter();
		f1.facing = 1;
		b.addFighter(f1, 0);

		// 1. 普通人投掷躲避球 (无 0x85 特技): 走原版高速平投 (Math.abs(vx) >= 440), track 为 null
		var wBall = new WeaponEnt(b);
		wBall.active = true; wBall.wtype = 12; wBall.state = WeaponEnt.HELD;
		b.weapons.push(wBall);
		f1.heldWeapon = wBall;
		f1.holdWeapon = true;
		f1.throwWType = 12;

		b.throwWeapon(f1);
		var ballSpeedOk = wBall.track == null && Math.abs(wBall.vx) >= 440;

		// 2. 武器投掷动作 (AID 143): 掷出武器后 (heldWeapon == null), 投掷者不会被提前打断, 维持后摇直到 tick 22 (球 25)
		var f2 = new Fighter();
		f2.facing = 1;
		b.addFighter(f2, 0);
		var wKnife = new WeaponEnt(b);
		wKnife.active = true; wKnife.wtype = 1; wKnife.state = WeaponEnt.HELD;
		b.weapons.push(wKnife);
		f2.heldWeapon = wKnife;
		f2.holdWeapon = true;

		f2.setStateHard(Aids.WEAPON_THROW);
		// 模拟 1..8 tick
		for( i in 1...9 ) {
			f2.animTick = i;
			f2.tickState();
		}
		var beforeThrowOk = f2.actionId == Aids.WEAPON_THROW && f2.heldWeapon != null;

		// tick 9 掷出
		f2.animTick = 9;
		f2.tickState();
		var throwTickOk = f2.actionId == Aids.WEAPON_THROW && f2.heldWeapon == null;

		// tick 10..21 后摇维持 (heldWeapon 已为 null 但不被打断)
		var recoveryHeldOk = true;
		for( i in 10...22 ) {
			f2.animTick = i;
			f2.tickState();
			if( f2.actionId != Aids.WEAPON_THROW ) {
				recoveryHeldOk = false;
				break;
			}
		}

		// tick 22 收招退出到 IDLE
		f2.animTick = 22;
		f2.tickState();
		f2.commitState();
		var exitOk = f2.actionId == Aids.IDLE;
		if( !(ballSpeedOk && beforeThrowOk && throwTickOk && recoveryHeldOk && exitOk) ) {
			trace('[WEAPONFLOW] throwRecovery 失败诊断: ballSpeed=$ballSpeedOk beforeThrow=$beforeThrowOk throwTick=$throwTickOk recoveryHeld=$recoveryHeldOk exitOk=$exitOk (actionId=${f2.actionId})');
		}

		return report('躲避球高速投掷与武器投掷 143 完整后摇不被瞬断', ballSpeedOk && beforeThrowOk && throwTickOk && recoveryHeldOk && exitOk);
	}

	/** 武器命中受击属性核验 (原版 +194 / 复刻 hitType):
	 *  常规投掷武器 hitType=0 (地面轻受击 14/15, 绝非高空击飞 35);
	 *  打飞滑行武器 (state 7 KNOCK) hitType=0 (普通轻受击);
	 *  定向投 / 爆炸 hitType=3 (抛物线击飞 LAUNCH_ARC 36)。 */
	static function testWeaponHitReactions():Bool {
		var b = new Battle();
		var fThrower = new Fighter();
		var fTarget = new Fighter();
		fThrower.input = new kd.core.PlayerInput(-1);
		fTarget.input = new kd.core.PlayerInput(-1);
		b.addFighter(fThrower, 0);
		b.addFighter(fTarget, 1);

		// 1. 常规投掷武器
		var w = new WeaponEnt(b);
		w.wtype = 0; // 木棒
		w.throwFrom(fThrower, Aids.WEAPON_THROW);
		var throwHitTypeOk = w.hitType == 0 && w.kType == 5;

		// 目标被击中
		fTarget.actionId = Aids.IDLE;
		fTarget.subActionId = Aids.IDLE;
		fTarget.airborne = false;
		fTarget.wz = 0;
		fTarget.velZ = 0;
		fTarget.comboMeter = 0;
		fTarget.hurt(10, fThrower, w.hitType);
		fTarget.commitState();

		// hitType=0 且 comboMeter<=12: 动作 14 (KNOCKBACK_L 滑退), 垂直速度为 0 (绝非 LAUNCH 35 的 -700!)
		var throwReactOk = (fTarget.actionId == Aids.KNOCKBACK_L || fTarget.actionId == Aids.HIT_BEND) && fTarget.velZ == 0;

		// 2. 打飞滑行武器 (state 7 KNOCK)
		var wKnock = new WeaponEnt(b);
		wKnock.wtype = 8; // 木箱
		wKnock.knocked(fThrower, 20, 1, false);
		var knockHitTypeOk = wKnock.hitType == 0 && wKnock.kType == 5;

		fTarget.actionId = Aids.IDLE;
		fTarget.subActionId = Aids.IDLE;
		fTarget.airborne = false;
		fTarget.wz = 0;
		fTarget.velZ = 0;
		fTarget.comboMeter = 0;
		fTarget.hurt(15, fThrower, wKnock.hitType);
		fTarget.commitState();

		var knockReactOk = (fTarget.actionId == Aids.KNOCKBACK_L || fTarget.actionId == Aids.HIT_BEND) && fTarget.velZ == 0;

		// 3. 爆炸武器 (BOOM)
		var wBomb = new WeaponEnt(b);
		wBomb.wtype = 11; // 小炸弹
		wBomb.explode();
		var bombHitTypeOk = wBomb.hitType == 3 && wBomb.kType == 16;

		fTarget.actionId = Aids.IDLE;
		fTarget.subActionId = Aids.IDLE;
		fTarget.airborne = false;
		fTarget.wz = 0;
		fTarget.velZ = 0;
		fTarget.comboMeter = 0;
		fTarget.hurt(20, fThrower, wBomb.hitType);
		fTarget.commitState();
		var bombReactOk = fTarget.actionId == Aids.LAUNCH_ARC;
		// 若误把 +195 kType=16 当反应码, 会进 ROLL2 而非 LAUNCH_ARC
		var notKType = fTarget.actionId != Aids.ROLL2;

		// 4. 定向投球 hitType=3 → LAUNCH_ARC (与 kType=5→LAUNCH 35 区分)
		var wAim = new WeaponEnt(b);
		wAim.active = true; wAim.wtype = 12; wAim.power = 135;
		b.weapons.push(wAim);
		fThrower.heldWeapon = wAim;
		fThrower.holdWeapon = true;
		fThrower.airborne = false;
		fThrower.actionId = Aids.WEAPON_THROW;
		fThrower.specials = [0x85];
		fThrower.facing = 1;
		fThrower.wx = 10000;
		fThrower.hp = fThrower.maxHp = 200;
		fTarget.hp = fTarget.maxHp = 200;
		fTarget.wx = 18000; fTarget.wy = fThrower.wy; fTarget.team = 1;
		b.throwWeapon(fThrower);
		var aimHitTypeOk = wAim.track == fTarget && wAim.hitType == 3 && wAim.vy == 0 && wAim.az == 0 && wAim.vz <= 0;

		fTarget.actionId = Aids.IDLE;
		fTarget.subActionId = Aids.IDLE;
		fTarget.airborne = false;
		fTarget.wz = 0;
		fTarget.velZ = 0;
		fTarget.comboMeter = 0;
		fTarget.hurt(10, fThrower, wAim.hitType);
		fTarget.commitState();
		var aimReactOk = fTarget.actionId == Aids.LAUNCH_ARC;
		// 空中投球不得走定向支
		var wAirBall = new WeaponEnt(b);
		wAirBall.active = true; wAirBall.wtype = 12;
		b.weapons.push(wAirBall);
		fThrower.heldWeapon = wAirBall;
		fThrower.holdWeapon = true;
		fThrower.airborne = true;
		fThrower.actionId = Aids.WEAPON_THROW;
		b.throwWeapon(fThrower);
		var airNoAimOk = wAirBall.track == null && wAirBall.hitType == 0
			&& wAirBall.vz > 0 && wAirBall.az == 0;

		return report('武器受击属性 (投掷/打飞=0轻受击不冲天, 定向投/爆炸=3击飞)',
			throwHitTypeOk && throwReactOk && knockHitTypeOk && knockReactOk
			&& bombHitTypeOk && bombReactOk && notKType && aimHitTypeOk && aimReactOk && airNoAimOk);
	}

	/** C L72129-72149: 低 wt 时 velX 加在 440 下限之后。经 Battle.throwWeapon 真实出手。 */
	static function testThrowClampOrder():Bool {
		var b = new Battle();
		var f = new Fighter();
		f.input = new kd.core.PlayerInput(-1);
		b.addFighter(f, 0);
		f.facing = 1;
		f.wt = 10; // 2*10+320=340 < 440
		f.actionId = Aids.WEAPON_THROW;
		f.airborne = false;
		inline function toss(velX:Int):WeaponEnt {
			var w = new WeaponEnt(b);
			w.active = true;
			w.wtype = 0;
			b.weapons.push(w);
			b.pickupWeapon(f, w, false);
			f.velX = velX;
			f.actionId = Aids.WEAPON_THROW;
			b.throwWeapon(f);
			return w;
		}
		var still = toss(0);
		var jog = toss(100);
		var ok = still.state == WeaponEnt.FLY
			&& Math.abs(still.vx) == 440 && still.vz == 0 && still.az == 0
			&& Math.abs(jog.vx) == Math.abs(still.vx) + 100
			&& jog.hitType == 0;
		if( !ok )
			trace('[WEAPONFLOW] clamp 调试: still.vx=${still.vx} jog.vx=${jog.vx} (旧公式 jog 会被钳成 440)');
		return report('默认投初速 clamp 顺序 (下限先于 velX)', ok);
	}

	/** 默认类型经拾取+投出后落地仍为可拾取场上物, 不在首落消失、不平地永滚。 */
	static function testDefaultThrowLandsLie(?mapData:kd.parsers.Types.StageMapData):Bool {
		var b = new Battle();
		if( mapData != null ) b.map = new kd.stage.StageMap(mapData, mapData.widthInTiles * 8);
		var f = new Fighter();
		f.input = new kd.core.PlayerInput(-1);
		b.addFighter(f, 0);
		f.wx = 20000; f.wy = 8800; f.facing = 1;
		f.wt = 10;
		f.airborne = true;
		f.wz = -2000; // 空中默认投: vz=+|vx|/2 斜线落地 (地面平射不触地, C L72161)
		var w = new WeaponEnt(b);
		w.active = true;
		w.wtype = 0;
		b.weapons.push(w);
		b.pickupWeapon(f, w, false);
		f.actionId = Aids.WEAPON_THROW;
		b.throwWeapon(f);
		var lied = false;
		var vanished = false;
		for( i in 0...400 ) {
			b.tickBattle();
			if( !w.active ) { vanished = true; break; }
			if( w.state == WeaponEnt.LIE && w.x > -10000 ) { lied = true; break; }
		}
		var gz = b.groundZAt(w.x, w.y);
		var onGround = gz < 0 || w.z == -gz;
		var pickable = w.active && w.state == WeaponEnt.LIE && w.holder == null && !w.thrown;
		var ok = !vanished && lied && onGround && pickable && w.vx == 0;
		if( !ok )
			trace('[WEAPONFLOW] defaultLand 调试: vanished=$vanished lied=$lied state=${w.state} active=${w.active} z=${w.z} gz=$gz vx=${w.vx} x=${w.x} thrown=${w.thrown}');
		return report('默认类型空中投 → 弹跳后躺地可拾 (不消失/不永滚)', ok);
	}

	/** 命中斗士净 vx×−1/4, 地形反弹 ×−1/2 (sub_494754 + 调用方续写)。经 throwFrom 出手后再反弹。 */
	static function testFighterVsTerrainBounce():Bool {
		var b = new Battle();
		var f = new Fighter();
		f.input = new kd.core.PlayerInput(-1);
		b.addFighter(f, 0);
		f.facing = 1;
		f.wt = 10;
		f.actionId = Aids.WEAPON_THROW;
		inline function primed():WeaponEnt {
			var w = new WeaponEnt(b);
			w.active = true;
			w.wtype = 0;
			b.weapons.push(w);
			b.pickupWeapon(f, w, false);
			f.actionId = Aids.WEAPON_THROW;
			b.throwWeapon(f);
			return w;
		}
		var terrain = primed();
		var tv0 = terrain.vx;
		terrain.knockBounce();
		var fighter = primed();
		var fv0 = fighter.vx;
		fighter.knockBounce();
		fighter.vx = Std.int(fighter.vx / 2);
		fighter.vy = Std.int(fighter.vy / 2);
		var ok = tv0 == fv0 && tv0 > 0
			&& terrain.vx == -Std.int((tv0 > 500 ? 500 : tv0) / 2)
			&& fighter.vx == Std.int(terrain.vx / 2)
			&& fighter.vx != terrain.vx;
		if( !ok )
			trace('[WEAPONFLOW] bounce 调试: tv0=$tv0 terrain.vx=${terrain.vx} fighter.vx=${fighter.vx}');
		return report('地形反弹 ×−1/2 与命中斗士净 ×−1/4 数值可分', ok);
	}

	/** 接击窗: A 键窗口 + 迎面 + 非爆炸 → 收编为持有, 接者不被击飞。 */
	static function testCatchWindow():Bool {
		if( kd.res.Assets.weaponCg == null || kd.res.Assets.weaponCg.length == 0
			|| kd.res.Assets.baseCg == null || kd.res.Assets.baseCg.length == 0 )
			return report('接击窗 (无 CG, 跳过)', true);
		var b = new Battle();
		var thrower = new Fighter();
		var catcher = new Fighter();
		thrower.input = new kd.core.PlayerInput(-1);
		catcher.input = new kd.core.PlayerInput(-1);
		b.addFighter(thrower, 0);
		b.addFighter(catcher, 1);
		thrower.wx = 12000; thrower.wy = 8000; thrower.wz = 0; thrower.facing = 1;
		thrower.wt = 10;
		thrower.type = 0;
		catcher.wx = 14000; catcher.wy = 8000; catcher.wz = 0; catcher.facing = -1;
		catcher.type = 0;
		catcher.hp = catcher.maxHp = 200;
		catcher.setStateHard(Aids.IDLE);
		catcher.resolveFrame();
		var w = new WeaponEnt(b);
		w.active = true; w.wtype = 0;
		b.weapons.push(w);
		b.pickupWeapon(thrower, w, false);
		thrower.actionId = Aids.WEAPON_THROW;
		b.throwWeapon(thrower);
		w.x = catcher.wx; w.y = catcher.wy; w.z = catcher.wz;
		w.frame = 14;
		catcher.catchTimer = 3;
		catcher.actionId = Aids.IDLE;
		var hp0 = catcher.hp;
		@:privateAccess b.weaponHits();
		var held = catcher.heldWeapon == w && w.state == WeaponEnt.HELD;
		var notLaunched = catcher.actionId != Aids.LAUNCH && catcher.actionId != Aids.LAUNCH_ARC
			&& catcher.actionId != Aids.LAUNCH_L;
		var noHpLoss = catcher.hp == hp0;
		var ok = held && notLaunched && noHpLoss;
		if( !ok )
			trace('[WEAPONFLOW] catch 调试: held=$held aid=${catcher.actionId} hp ${hp0}->${catcher.hp} wstate=${w.state} frame=${w.frame} vx=${w.vx}');
		return report('接击窗收编为持有且不击飞接者', ok);
	}

	/** +222 接击窗武装门 (sub_402C05 L10801-10811): 人类键计数新按窗 (按住 1..4 tick)
	 *  && AID∈{3..8} && 空手未持 → +222=3 (特技 0x85→6); 武装与攻击/拾取分派独立。
	 *  非新按 (按住超窗) / 非 3..8 态按键均不武装; CPU 虚拟键电平按住期间逐 tick 武装 (L10411-10412)。
	 *  回归点: 旧版把武装挂在 attack() → 任意出招/续招/奔跑攻击都武装, 等效按住永续接击。 */
	static function testCatchWindowArm():Bool {
		inline function mkf():Fighter {
			var b = new Battle();
			var f = new Fighter();
			f.input = new kd.core.PlayerInput(-1);
			b.addFighter(f, 0);
			f.type = 0; f.wt = 100; f.hp = f.maxHp = 200;
			f.setStateHard(Aids.IDLE);
			return f;
		}
		var ok = true;
		// ① 待机新按 A → 当 tick 武装 3 (同 tick 拳照常启动 — 武装与出招独立)
		{
			var f = mkf();
			f.input.applyRaw(false, false, false, false, true, false, false, false, false);
			f.tick();
			if( f.catchTimer != 3 ) { ok = false; trace('[WEAPONFLOW] arm① 新按武装: catchTimer=' + f.catchTimer); }
		}
		// ② 按住不永续: 持续按 30 tick — 仅按窗内武装; 出招中/回待机后仍按住 → 不再武装
		{
			var f = mkf();
			var rearmed = false;
			for( t in 0...30 ) {
				f.input.applyRaw(false, false, false, false, true, false, false, false, false);
				if( t > 0 ) f.catchTimer = 0; // 递减在 battle 层 — 归零只看本 tick 武装写点
				f.tick();
				f.commitState();
				if( t > 0 && f.catchTimer != 0 ) rearmed = true;
			}
			if( rearmed ) { ok = false; trace('[WEAPONFLOW] arm② 按住再武装'); }
		}
		// ③ 奔跑 (10) 中按 A → AID∉{3..8} 不武装
		{
			var f = mkf();
			f.setStateHard(Aids.RUN);
			f.input.applyRaw(false, false, false, false, true, false, false, false, false);
			f.tick();
			f.commitState();
			if( f.catchTimer != 0 ) { ok = false; trace('[WEAPONFLOW] arm③ 奔跑按键武装: ' + f.catchTimer); }
		}
		// ④ attack() 直调不武装 — 非输入路径出招 (旧版武装挂点)
		{
			var f = mkf();
			f.attack(Aids.GROUND_PUNCH);
			if( f.catchTimer != 0 ) { ok = false; trace('[WEAPONFLOW] arm④ attack() 武装: ' + f.catchTimer); }
		}
		// ⑤ 特技 0x85 ドッジテク → 武装 6
		{
			var f = mkf();
			f.specials = [0x85];
			f.input.applyRaw(false, false, false, false, true, false, false, false, false);
			f.tick();
			if( f.catchTimer != 6 ) { ok = false; trace('[WEAPONFLOW] arm⑤ 0x85: ' + f.catchTimer); }
		}
		// ⑥ 空中段 (AID 7) 按键仍武装 (∈{3..8})
		{
			var f = mkf();
			f.setStateHard(Aids.TAKEOFF);
			f.airborne = true;
			f.input.applyRaw(false, false, false, false, true, false, false, false, false);
			f.tick();
			if( f.catchTimer != 3 ) { ok = false; trace('[WEAPONFLOW] arm⑥ 空中按键: ' + f.catchTimer); }
		}
		// ⑦ CPU 虚拟键电平: 按住期间逐 tick 武装 (L10411-10412 例外 — 电平恒视为新按)
		{
			var f = mkf();
			f.brain = new _CatchArmStubBrain(f, 1);
			var persistent = true;
			for( t in 0...10 ) {
				f.catchTimer = 0;
				f.tick();
				f.commitState();
				if( f.catchTimer != 3 ) persistent = false;
			}
			if( !persistent ) { ok = false; trace('[WEAPONFLOW] arm⑦ CPU 电平武装中断'); }
		}
		return report('接击窗武装门 = 键计数新按窗×AID∈{3..8} (按住/出招不永续)', ok);
	}

	/** シュート 171..198: 真实 throwFrom + update 弹道/闪烁/球帧 (sub_4917E7 + sub_4967E4 +8)。 */
	static function testShootSpecials():Bool {
		var ok = true;
		{
			var b = new Battle();
			var f = new Fighter();
			f.battle = b;
			f.wx = 20000; f.wy = 8000; f.wz = 0; f.facing = 1;
			f.wt = 100;
			var w = new WeaponEnt(b);
			w.active = true; w.wtype = 12; w.power = 200;
			w.throwFrom(f, 184);
			ok = ok && w.hitType == 11 && w.shootFlash && w.state == WeaponEnt.FLY;
			w.z = -8000;
			w.update();
			ok = ok && w.frame == 176 && w.flashKind == 1;
			w.update(); w.update(); w.update();
			ok = ok && w.frame == 175;
		}
		{
			var b = new Battle();
			var f = new Fighter();
			f.battle = b;
			f.wx = 20000; f.wy = 8000; f.facing = 1;
			f.wt = 100; f.velX = 0;
			var w = new WeaponEnt(b);
			w.active = true; w.wtype = 1; w.power = 200;
			w.throwFrom(f, 185);
			w.z = -24000;
			w.vz = 0; w.az = 0;
			var v0 = w.vx;
			ok = ok && v0 != 0 && w.hitType == 3 && w.shootFlash;
			f.velX = 200;
			w.update();
			w.update();
			ok = ok && w.vx == v0 + 200;
		}
		{
			var b = new Battle();
			var atk = new Fighter();
			var tgt = new Fighter();
			b.addFighter(atk, 0); b.addFighter(tgt, 1);
			atk.battle = b; tgt.battle = b;
			atk.team = 0; tgt.team = 1;
			atk.wx = 10000; tgt.wx = 30000;
			atk.wy = tgt.wy = 8000; atk.wz = tgt.wz = 0;
			atk.hp = tgt.hp = 100; atk.maxHp = tgt.maxHp = 100;
			atk.facing = 1; atk.wt = 100;
			var w = new WeaponEnt(b);
			w.active = true; w.wtype = 7; w.power = 200;
			w.throwFrom(atk, 171);
			ok = ok && w.x == tgt.wx && w.y == tgt.wy && w.z == tgt.wz - 800 && w.az == 30 && w.vx == 0;
		}
		{
			var b = new Battle();
			var atk = new Fighter();
			var tgt = new Fighter();
			b.addFighter(atk, 0); b.addFighter(tgt, 1);
			atk.battle = b; tgt.battle = b;
			atk.team = 0; tgt.team = 1;
			atk.wx = 10000; tgt.wx = 25000;
			atk.wy = tgt.wy = 8000;
			atk.hp = tgt.hp = 100; atk.maxHp = tgt.maxHp = 100;
			atk.facing = 1; atk.wt = 100;
			var w = new WeaponEnt(b);
			w.active = true; w.wtype = 0; w.power = 200;
			w.throwFrom(atk, 172);
			ok = ok && w.state == WeaponEnt.RISE && w.track == tgt && w.vz == -1500;
			var t0 = w.timer;
			w.update();
			ok = ok && w.state == WeaponEnt.RISE && w.timer == t0 - 1 && w.z < 0;
			w.timer = 1;
			w.update();
			ok = ok && w.state == WeaponEnt.FLY && w.vz == 1500 && w.az == 30;
		}
		{
			var b = new Battle();
			var f = new Fighter();
			f.battle = b; f.facing = 1; f.wt = 100;
			var w = new WeaponEnt(b);
			w.active = true; w.wtype = 12; w.power = 200;
			w.throwFrom(f, 173);
			ok = ok && w.piercing && w.hitType == 3;
			w.update();
			ok = ok && w.frame == 174;
		}
		{
			var b = new Battle();
			var f = new Fighter();
			f.battle = b; f.facing = 1; f.wt = 100;
			var w = new WeaponEnt(b);
			w.active = true; w.wtype = 0; w.power = 200;
			w.throwFrom(f, 189);
			var d0 = w.dmg;
			ok = ok && w.vx == 0 && w.ax != 0 && w.dmgRamp >= 1;
			w.update();
			ok = ok && w.dmg == d0 + w.dmgRamp;
		}
		{
			var b = new Battle();
			var f = new Fighter();
			f.battle = b; f.facing = 1; f.wt = 100;
			var w = new WeaponEnt(b);
			w.active = true; w.wtype = 12; w.power = 200;
			w.throwFrom(f, 185);
			w.update();
			ok = ok && w.frame == 178;
		}
		return report('シュート变体弹道/闪烁/压缩球帧', ok);
	}

	static function report(name:String, ok:Bool):Bool {
		trace('[WEAPONFLOW] ' + (ok ? 'PASS ✓' : 'FAIL ✗') + ' — ' + name);
		return ok;
	}
}

/** 测试用脑: 只写 A 键虚拟电平 (CPU 无新按窗 — L10411-10412 按住期间恒视为新按) */
class _CatchArmStubBrain extends kd.fighter.CpuBrain {
	override public function tick() {
		var inp = fighter.input;
		if( inp != null ) { inp.aDown = true; inp.bDown = false; inp.cDown = false; }
	}
}
