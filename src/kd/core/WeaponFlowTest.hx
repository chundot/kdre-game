package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/** 武器实体无渲染回归: 开局躺地生成 (sub_490BDC 落下支) / 类型帧式 (sub_4967E4 state2/3) / 拾取→投掷→落地链。 */
class WeaponFlowTest {

	public static function run():Dynamic {
		var spawnOk = testSpawnLie();
		var frameOk = testTypeFrames();
		var chainOk = testPickupThrowChain();
		var landOk = testThrowLands();
		var ok = spawnOk && frameOk && chainOk && landOk;
		trace('[WEAPONFLOW] ==== ${ok ? "PASS ✓" : "FAIL ✗"} (spawn=$spawnOk frames=$frameOk chain=$chainOk land=$landOk) ====');
		return { ok: ok, spawn: spawnOk, frames: frameOk, chain: chainOk, land: landOk };
	}

	/** 开局生成: 直接躺地 (非天降) — state0/躺地帧=姿势类7列/速度零; 重生路径仍天降 (z=-24000, FLY, az=30) */
	static function testSpawnLie():Bool {
		var b = new Battle();
		b.initWeapons();
		var ok = b.weapons.length > 0;
		for( w in b.weapons )
			ok = ok && w.active && w.state == WeaponEnt.LIE && w.dir == 0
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
		ok = ok && r.state == WeaponEnt.FLY && r.z == -24000 && r.az == 30
			&& r.frame == WeaponEnt.HELD_POSES[11 * t0 + 7];
		return report('开局躺地生成 + 重生天降', ok);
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
		if( !(landed && w.state == WeaponEnt.FLY && w.roll == 1 && !w.thrown && w.frame >= 27 && w.frame <= 30) )
			trace('[WEAPONFLOW] land 调试: landed=$landed state=${w.state} roll=${w.roll} frame=${w.frame} thrown=${w.thrown} z=${Std.int(w.z / 100)} x=${Std.int(w.x / 100)} vx=${w.vx} vz=${w.vz} bounces=${w.bounces} ticks=$usedTicks');
		var ok = landed && w.state == WeaponEnt.FLY && w.roll == 1 && !w.thrown && w.frame >= 27 && w.frame <= 30;
		return report('type3 投掷落地 → state2 贴地滚 (+76=1, 帧 27..30)', ok);
	}

	static function report(name:String, ok:Bool):Bool {
		trace('[WEAPONFLOW] ' + (ok ? 'PASS ✓' : 'FAIL ✗') + ' — ' + name);
		return ok;
	}
}
