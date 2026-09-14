package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/** 武器实体无渲染回归: 开局躺地生成 (sub_490BDC 落下支) / 类型帧式 (sub_4967E4 state2/3) / 拾取→投掷→落地链。 */
@:access(kd.fighter.Fighter)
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
		var ok = spawnOk && frameOk && chainOk && landOk && rollOk && knockOk && throwHeightOk && bombOk && meleeOk && tireBounceOk && heavyKnockOk && throwRecoveryOk && hitReactOk;
		trace('[WEAPONFLOW] ==== ${ok ? "PASS ✓" : "FAIL ✗"} (spawn=$spawnOk frames=$frameOk chain=$chainOk land=$landOk roll=$rollOk knock=$knockOk throwHeight=$throwHeightOk bomb=$bombOk melee=$meleeOk tireBounce=$tireBounceOk heavyKnock=$heavyKnockOk throwRecovery=$throwRecoveryOk hitReact=$hitReactOk) ====');
		return { ok: ok, spawn: spawnOk, frames: frameOk, chain: chainOk, land: landOk, roll: rollOk, knock: knockOk, throwHeight: throwHeightOk, bomb: bombOk, melee: meleeOk, tireBounce: tireBounceOk, heavyKnock: heavyKnockOk, throwRecovery: throwRecoveryOk, hitReact: hitReactOk };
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
					stopped = true;
					var how = w.x <= 0 || w.x >= b.fieldWidth() * 100 ? "出场" : "停转";
					trace('[WEAPONFLOW] roll type$t: ${rollStart >= 0 ? "roll@t" + rollStart : "未滚"} → ${w.state == WeaponEnt.LIE ? "LIE(" + how + ")" : "active=false"} 滚动 ${rollTicks} tick, 末 vx=${w.vx}');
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

	/** 开局生成: 准备阶段高空天降 (state=FLY, z<=-24000, az=30) 并在下落触地后平稳躺地; 重生路径亦天降 */
	static function testSpawnLie():Bool {
		var b = new Battle();
		b.initWeapons();
		var ok = b.weapons.length > 0;
		for( w in b.weapons )
			ok = ok && w.active && (w.state == WeaponEnt.FLY || w.state == WeaponEnt.LIE) && w.dir == 0;
		// 步进下落触地进入躺地态
		for( t in 0...60 ) for( w in b.weapons ) w.update();
		for( w in b.weapons )
			ok = ok && w.active && w.state == WeaponEnt.LIE
				&& w.frame == WeaponEnt.HELD_POSES[11 * w.wtype + 7]
				&& w.vx == 0 && w.vy == 0 && w.vz == 0 && w.az == 0
				&& w.z == -b.groundZAt(w.x, w.y);
		// 重生: 天降 (L74277-74302 重摇类型 + z=-24000 + FLY; 转移 tick 帧号保持「旧类型」躺地值, 下 tick 才走类型帧)
		var r = b.weapons[0];
		r.toRespawn();
		ok = ok && r.state == WeaponEnt.RESPAWN;
		var t0 = r.wtype;
		r.timer = 1;
		r.update();
		ok = ok && r.state == WeaponEnt.FLY && r.z <= -24000 && r.az == 30
			&& r.frame == WeaponEnt.HELD_POSES[11 * t0 + 7];
		return report('开局准备天降生成 + 重生天降', ok);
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

	/** 大小炸弹引信效果: 小炸弹躺地按 3 阶段切换冒烟/火花帧, 大炸弹引信期间白光闪烁 */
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
			if( w13.flashWhite ) flashesSlow = true;
		}
		w13.fuse = 30; // fuse < 60 快闪烁
		w13.update();
		var f1 = w13.flashWhite;
		w13.fuse = 29;
		w13.update();
		var f2 = w13.flashWhite;
		var fastOk = (f1 != f2);
		w13.explode();
		var resetOk = !w13.flashWhite && w13.variant == 0 && w13.kType == 24; // 大炸弹 kType=24
		var bigOk = flashesSlow && fastOk && resetOk;

		return report('大小炸弹引信冒烟变体与白色闪光及爆炸帧', smallOk && bigOk);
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

	/** 轮胎碰到 stage1 弹性围绳反向弹回并继续滚动 (同格斗家冲刺撞绳) */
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
		// 放置在擂台内 (x = 8000 = 80px, y = 4800 = 48px), 向左滚动撞击 x=8 (64px) 的弹性绳
		w.x = 8000; w.y = 4800; w.z = 0;
		w.vx = -300; w.vy = 0; w.vz = 0; w.az = 0;
		b.weapons.push(w);
		var bounced = false;
		for( i in 0...10 ) {
			b.tickBattle();
			if( w.vx > 0 && w.dir == 1 && w.roll == 1 && w.state == WeaponEnt.FLY ) {
				bounced = true;
				break;
			}
		}
		var keptRolling = false;
		if( bounced ) {
			for( i in 0...20 ) {
				b.tickBattle();
				if( w.vx > 0 && w.roll == 1 ) keptRolling = true;
			}
		}
		return report('轮胎碰到 stage1 弹性墙反向弹回并继续滚动', bounced && keptRolling);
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
		var bombHitTypeOk = wBomb.hitType == 3;

		return report('武器受击属性 (投掷/打飞=0轻受击不冲天, 爆炸=3击飞)',
			throwHitTypeOk && throwReactOk && knockHitTypeOk && knockReactOk && bombHitTypeOk);
	}

	static function report(name:String, ok:Bool):Bool {
		trace('[WEAPONFLOW] ' + (ok ? 'PASS ✓' : 'FAIL ✗') + ' — ' + name);
		return ok;
	}
}
