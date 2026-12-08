package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/**
 * 场上武器生成、拾取、投掷、悬浮弹射体与武器碰撞结算（从 Battle.hx 拆出）。
 */
class BattleWeapons {

	/** C L50778-50799: preheld weapons occupy slots; ground weapons fill the remainder. */
	public static function initWeapons(b:Battle) {
		b.weapons = [for( w in b.weapons ) if( w.state == WeaponEnt.HELD ) w];
		// C raises the runtime slot count after the replay header records the configured count.
		b.initialHeldWeaponCount = b.weapons.length;
		var n = b.weaponCount;
		for( i in b.weapons.length...n ) b.weapons.push(WeaponEnt.spawnInitial(b));
	}

	/** 武器索敌 (sub_464229 50562): 躺地 |dx|≤800/|dy|≤500/|dz|≤600; 飞行(2/5, 球含3) |dx|≤1600/|dz|≤2400; 取最近。
	 *  allowLie=false (斗士空中, sub_425D30 门 L50606) 时跳过躺地武器 */
	public static function findWeaponNear(b:Battle, f:Fighter, aerial:Bool, allowLie:Bool = true):WeaponEnt {
		var best:WeaponEnt = null, bd = 0x7fffffff;
		for( w in b.weapons ) {
			if( !w.active ) continue;
			if( w.state == WeaponEnt.LIE && !allowLie ) continue;
			var flying = w.state == WeaponEnt.FLY || w.state == WeaponEnt.HOVER || (w.wtype == 12 && w.state == WeaponEnt.ROLL);
			if( w.state != WeaponEnt.LIE && !flying ) continue;
			if( flying && !aerial && w.state != WeaponEnt.ROLL ) continue; // 飞行武器只有空中能接
			var lim = flying && w.state != WeaponEnt.ROLL;
			var dx = f.wx - w.x, dy = f.wy - w.y, dz = f.wz - w.z;
			if( Math.abs(dx) > (lim ? 1600 : 800) || Math.abs(dy) > 500 || Math.abs(dz) > (lim ? 2400 : 600) ) continue;
			var d = dx * dx + dy * dy + dz * dz;
			if( d < bd ) { bd = d; best = w; }
		}
		return best;
	}

	/** 拾取/接管 (L11017-11043 + sub_41F24C 21538): 地面 SA=28+WeaponGet; 空中接 Tsukami+吸动量;
	 *  末尾 sub_491639 (L71330-71348): state=1、+172/+168 清、三轴速度清 */
	public static function pickupWeapon(f:Fighter, w:WeaponEnt, aerial:Bool) {
		w.state = WeaponEnt.HELD;
		w.holder = f;
		w.thrown = false;
		w.hitOk = false;
		w.variant = 0; // +22 拾取清零 (L74523, type9/10 落地残量到此为止)
		w.vx = w.vy = w.vz = 0;
		w.ax = w.ay = w.az = 0;
		w.dir = f.facing > 0 ? 1 : 0;
		f.catchTimer = 0; // 接击窗口清零 (sub_41F24C L21543)
		f.heldWeapon = w;
		f.holdWeapon = true;
		f.pickups += f.hasSkill(0x88) ? 2 : 1; // +598 拾取计数 (sub_41E5C9 L21056; 特技0x88 双倍)
		// 接器动量 (L21551-21577): 逐轴非零门 — 空中 → velX+=wvx/velY+=wvy 且 velZ=0+gravity=30;
		// 地面 → bufX=wvx decX=-wvx/10 / bufY=wvy decY=-wvy/10 (接后滑行)
		if( aerial ) {
			if( w.vx != 0 ) { f.velX += w.vx; f.velZ = 0; f.gravity = 30; }
			if( w.vy != 0 ) { f.velY += w.vy; f.velZ = 0; f.gravity = 30; }
			kd.res.SoundBank.playSe("Tsukami");
		} else {
			if( w.vx != 0 ) { f.bufX = w.vx; f.decX = -Std.int(w.vx / 10); }
			if( w.vy != 0 ) { f.bufY = w.vy; f.decY = -Std.int(w.vy / 10); }
			f.setState(Aids.PICKUP_WEAPON);
			kd.res.SoundBank.playSe("WeaponGet");
		}
	}

	/** 勝抜き候补持武继承出场 (C 候补记录 +10/+11): 直接生成 HELD 武器挂到手上,
	 *  不经 pickupWeapon 的拾取动作与音效。power 为 +190 原始字节直写。 */
	public static function equipWeapon(b:Battle, f:Fighter, wtype:Int, power:Int):WeaponEnt {
		var w = new WeaponEnt(b);
		w.active = true;
		w.state = WeaponEnt.HELD;
		w.wtype = wtype;
		w.power = power;
		w.holder = f;
		w.x = f.wx; w.y = f.wy; w.z = f.wz;
		w.frame = WeaponEnt.heldFrame(wtype, 7);
		w.dir = f.facing > 0 ? 1 : 0;
		f.heldWeapon = w;
		f.holdWeapon = true;
		b.weapons.push(w);
		return w;
	}

	/** 掉武器 (sub_41F6DE 21705 + sub_494979 L72602-29): +12=+16=3, +172=1, +152=30, 清 vx/vy/vz, 不写 z —
	 *  从手高直落, 落地走同一弹跳链 (门只看 +172)。type2/13 预置 +76=3、type3 +76=4 → 弹后躺地不转持续滚。
	 *  +168=0 → 不参与命中 (接击 +172 窗仍可空中接住)。 */
	public static function dropWeapon(f:Fighter) {
		var w = f.heldWeapon;
		if( w == null ) return;
		f.heldWeapon = null;
		f.holdWeapon = false;
		w.holder = null;
		w.state = WeaponEnt.ROLL;
		w.roll = switch( w.wtype ) {
			case 2, 13: 3;
			case 3: 4;
			default: 0;
		};
		w.thrown = true;
		w.hitOk = false;
		w.bounces = 0;
		w.phase = 0;
		w.x = f.wx; w.y = f.wy; // +96/100 = 持有者 x/y 快照
		// 不写 z: 保持被持锚点高度 (C L72602-20 无 +104 写点)
		w.vx = 0;
		w.vy = 0;
		w.vz = 0;
		w.ax = 0;
		w.ay = 0;
		w.az = 30; // +152=30 (L72628)
	}

	/** やまだのじゅつ 悬浮弹射体驱动 (sub_464C06 L50868 遍历 +494D01 L72700):
	 *  mode0 (AID94 入场 tick1, L31494): 占用槽中「场内躺地」(+12==0 && +96/100>=0, 场外 park 负坐标滤掉)
	 *        → +56=f, +12=+16=5 HOVER, +156=0/+76=0/+128=0/+152=0, 非爆弾系 +80=0;
	 *  mode1 (AID176 入场 tick1, L31501): f 的悬浮武器 → +12=+16=2 FLY,
	 *        速度 = (目标坐标−弹体坐标−{0,0,800})/(rand%10+5) 即 5..14 tick 到位、瞄准点高目标 8px,
	 *        +144/148/152=0 无重力匀速直线, +192 = 武投(+510 getter 含 0x82/0x8C)×+190/100+50
	 *        (byte_4B999A≥4 再 ÷count>>2, 钳 0xFFFF), +194=0/+195=5, +172=1/+168=1, +76=0/+156=0/+180=0,
	 *        爆弾系 +84<0 时装引信 rand%300+300 并快照 +80, memset +181 且登己槽免疫;
	 *        无合格目标 → mode2;
	 *  mode2 (受害打断 L12327 / HOVER 自检 L74262): 悬浮武器 → +16=+12=2, +76=255, +152=30, +168=0,
	 *        原地失速坠落 (无伤害; +172 残留=1 坠落途中仍可被接)。 */
	public static function yamadaWave(b:Battle, f:Fighter, mode:Int) {
		for( w in b.weapons ) {
			if( !w.active ) continue; // unknown_libname_22 = +4 槽占用
			if( mode == 0 ) {
				if( w.state == WeaponEnt.LIE && w.x >= 0 && w.y >= 0 ) {
					w.holder = f;
					w.state = WeaponEnt.HOVER;
					w.phase = 0; w.roll = 0;
					w.vz = 0; w.az = 0;
					if( !WeaponEnt.isBomb(w.wtype) ) w.timer = 0;
				}
			} else if( mode == 1 ) {
				if( w.state == WeaponEnt.HOVER && w.holder == f ) {
					var t = randomTarget(b, f);
					if( t == null ) { releaseHoverWeapon(w); continue; }
					var div = Rnd.n(10) + 5;
					w.vx = Std.int((t.wx - w.x) / div);
					w.vy = Std.int((t.wy - w.y) / div);
					w.vz = Std.int((t.wz - w.z - 800) / div);
					w.ax = 0; w.ay = 0; w.az = 0; // 匀速直线 (无追踪无重力)
					w.state = WeaponEnt.FLY;
					var d7 = Std.int(f.wtVal() * w.power / 100) + 50;
					if( b.weapons.length >= 4 ) d7 = Std.int(d7 / (b.weapons.length >> 2));
					w.dmg = d7 > 0xFFFF ? 0xFFFF : d7;
					w.hitType = 0;
					w.kType = 5;
					w.phase = 0; w.bounces = 0;
					w.thrown = true; w.hitOk = true; w.roll = 0;
					if( WeaponEnt.isBomb(w.wtype) ) {
						if( w.fuse < 0 ) { w.fuse = 300 + Rnd.n(300); w.fuseSnap = w.fuse; }
					} else w.timer = 0;
					for( i in 0...w.hitReg.length ) w.hitReg[i] = false;
					var fi = b.fighters.indexOf(f);
					if( fi >= 0 && fi < w.hitReg.length ) w.hitReg[fi] = true; // +181[owner 槽]=1
					w.thrower = f;
					w.flashKind = 0; w.shootFlash = false; // +71=0
				}
			} else if( w.state == WeaponEnt.HOVER && w.holder == f ) {
				releaseHoverWeapon(w);
			}
		}
	}

	/** sub_464AC9 (L50827-50862): 随机合格目标 (非最近) — 排除自身/消滅链/+177 无敌;
	 *  みかたどうし(friendlyFire) ON 时队友也可中, 否则仅异队。无候选 → null。 */
	static function randomTarget(b:Battle, f:Fighter):Null<Fighter> {
		var cand:Array<Fighter> = [];
		for( t in b.fighters ) {
			if( t == f || t.gone() || t.invuln > 0 ) continue;
			if( !b.friendlyFire && t.team == f.team ) continue;
			cand.push(t);
		}
		return cand.length == 0 ? null : cand[Rnd.n(cand.length)];
	}

	/** mode2 释放 (sub_494D01 a3==2 支): 悬浮武器失速坠落成无害道具。 */
	static function releaseHoverWeapon(w:WeaponEnt) {
		w.state = WeaponEnt.FLY;
		w.phase = 0;
		w.roll = 255;
		w.az = 30;
		w.hitOk = false;
		w.bounces = 0;
	}

	/** 投出 (143/171..198 释放 tick → sub_4917E7 71392); WP12 定向投选面前最近敌人 */
	public static function throwWeapon(b:Battle, f:Fighter) {
		var w = f.heldWeapon;
		if( w == null ) return;
		f.heldWeapon = null;
		f.holdWeapon = false;
		w.track = null;
		if( !f.airborne && w.wtype == 12 && f.hasSkill(0x85) ) {
			var best:Fighter = null, bd = 0x7fffffff;
			for( t in b.fighters ) {
				if( t == f || t.gone() || t.team == f.team ) continue;
				// 面前前方 (L27773/27901)
				if( (f.facing > 0 && t.wx < f.wx) || (f.facing < 0 && t.wx > f.wx) ) continue;
				var d = Std.int(Math.abs(t.wx - f.wx)) + Std.int(Math.abs(t.wy - f.wy));
				if( d < bd ) { bd = d; best = t; }
			}
			w.track = best;
		}
		w.throwFrom(f, f.actionId);
	}

	/**
	 * 武器攻击框 (sub_491709 i=0: WeaponCG[+20+(s8)+22] 帧攻击矩形 = 文件第 1 矩形, 加载器入 +4 槽 L70919-70922)。
	 * 内存帧矩形按朝向双槽 (+32×facing), 素材朝左基准 → 朝右镜像 (同 Fighter.attackBox 规则); 世界位 = 武器 x/z 平移。
	 */
	static function weaponHitBox(w:WeaponEnt):Null<{ l:Float, t:Float, r:Float, b:Float }> {
		var fi = w.frame + w.variant;
		if( fi < 0 || fi >= kd.res.Assets.weaponCg.length ) return null;
		var hb = kd.res.Assets.weaponCg[fi].hitBox;
		if( hb.right - hb.left <= 0 || hb.bottom - hb.top <= 0 ) return null;
		var right = w.dir == 1;
		var l = right ? -hb.right : hb.left;
		var r = right ? -hb.left : hb.right;
		return { l: w.x / 100.0 + l, t: w.z / 100.0 + hb.top, r: w.x / 100.0 + r, b: w.z / 100.0 + hb.bottom };
	}

	/**
	 * 武器受击框 (sub_466BEC L51859 → sub_49530B → sub_47EE60: WeaponCG[+20+(s8)+22] 帧受击矩形 = 文件第 2 矩形,
	 * 加载器入 +68 槽 L70921-70922; 朝向镜像规则同攻击框)。场上仅偏大重型武器 (type8 木箱, type9 垃圾桶,
	 * type10 铁箱, type13 大炸弹) 在躺地/移动帧拥有非零受击框 (如帧 72/84/99/183)。
	 */
	static function weaponHurtBox(w:WeaponEnt):Null<{ l:Float, t:Float, r:Float, b:Float }> {
		var fi = w.frame + w.variant;
		if( fi < 0 || fi >= kd.res.Assets.weaponCg.length ) return null;
		var db = kd.res.Assets.weaponCg[fi].damageBox;
		if( db.right - db.left <= 0 || db.bottom - db.top <= 0 ) return null;
		var right = w.dir == 1;
		var l = right ? -db.right : db.left;
		var r = right ? -db.left : db.right;
		return { l: w.x / 100.0 + l, t: w.z / 100.0 + db.top, r: w.x / 100.0 + r, b: w.z / 100.0 + db.bottom };
	}

	static inline function boxHit(a:{ l:Float, t:Float, r:Float, b:Float }, b:{ l:Float, t:Float, r:Float, b:Float }):Bool {
		return a.l < b.r && b.l < a.r && a.t < b.b && b.t < a.b;
	}

	/**
	 * 武器→斗士扫描 (LABEL_203 40671-40761; sub_494209 武器门 L72310-72320):
	 * 活跃 + state∈{2,8}(7 未建模) + +168≠0 → 逐斗士: 命中位图 → 接击支(+222窗+空中+非爆+方向门+矩形) →
	 * 命中支(无敌+177门 + sub_464550 矩形 AABB + 深度门 |Δy|/100 ≤ +195)。伤害 = 4×+192/防 (背袭×85%, 爆炸直读)。
	 */
	public static function weaponHits(b:Battle) {
		for( w in b.weapons ) {
			if( !w.active ) continue;
			if( w.state != WeaponEnt.FLY && w.state != WeaponEnt.BOOM && w.state != WeaponEnt.KNOCK ) continue;
			if( !w.hitOk && w.state != WeaponEnt.KNOCK ) continue; // +168: 刚重生天降 (L74281 只置 +172) 不参与命中/接击
			var wb = weaponHitBox(w);
			for( i in 0...b.fighters.length ) {
				if( i >= w.hitReg.length ) break;
				var f = b.fighters[i];
				if( f.gone() || f == w.thrower || w.hitReg[i] || f.invuln > 0 ) continue;
				// 接击支 (L40681-40691): +222 A键窗口 + 武器空中(+172) + 非爆炸 + 方向门 → sub_4238DE 接住收编
				if( w.state == WeaponEnt.FLY && w.thrown && f.catchTimer > 0 ) {
					// 方向门 (L40683-40685 有符号 vx): vx==0 恒可接; 朝右要 vx≤0 / 朝左要 vx≥0 — 只接朝自己飞来的
					var toward = w.vx == 0 || (f.facing > 0 ? w.vx <= 0 : w.vx >= 0);
					var fb0 = f.hurtBox();
					if( toward && wb != null && fb0 != null && Math.abs(f.wy - w.y) <= w.kType * 100 && boxHit(wb, fb0) ) {
						w.hitReg[i] = true;
						pickupWeapon(f, w, true);
						continue;
					}
				}
				var fb = f.hurtBox();
				if( wb == null || fb == null ) continue;
				if( Math.abs(f.wy - w.y) > w.kType * 100 ) continue; // 深度门: +195 投出=5 爆炸=16 (sub_4264F0 L25177)
				if( !boxHit(wb, fb) ) continue; // sub_464550 x/z AABB (L50724-50727)
				// 爆炸: 倒地者免疫 (v67 != 8 门, L40690), 伤害 = +192 直读不除防御
				if( w.state == WeaponEnt.BOOM && f.actionId >= Aids.HELD_FRONT && f.actionId <= Aids.HELD_SIDE2 ) continue;
				w.hitReg[i] = true;
				var dmg:Int;
				if( w.state == WeaponEnt.BOOM ) {
					dmg = w.dmg;
				} else {
					var d = b.defenseStat(f);
					if( (w.vx > 0 ? 1 : -1) == f.facing ) d = Std.int(d * 85 / 100); // 背袭: 弹从背后追上
					if( d <= 0 ) d = 1;
					dmg = Std.int(4 * w.dmg / d);
					if( dmg <= 0 ) dmg = 1;
				}
				f.hitsTaken++; // C 40754: weapon collision calls only the target callback.
				f.hurt(dmg, w.thrower != null ? w.thrower : f, w.hitType);
				if( w.variantAid == 190 && w.upperHit == 0 ) {
					w.upperHit = 1;
					w.vx = Std.int(w.vx / 2);
					w.az = -60;
				}
				// 命中反弹 (L40760 sub_494257(·,0,0,1) → sub_494754 L72430-72433 + 调用方续写 vx/=2、vy/=2):
				// 净效果 vx=−vx/4、vy=/4、vz=/2、+168=0; 类型尾 roll 映射 → 滚中轮胎下 tick 起跳 → 触地链全停
				if( w.state == WeaponEnt.FLY ) {
					if( !w.piercing ) {
						w.knockBounce();
						w.vx = Std.int(w.vx / 2);
						w.vy = Std.int(w.vy / 2);
					}
				} else if( w.state == WeaponEnt.KNOCK ) {
					w.vx = Std.int(w.vx / 2);
					w.vy = Std.int(w.vy / 2);
					if( Math.abs(w.vx) >= 100 ) {
						w.vx = (w.vx > 0 ? 100 : -100);
						w.vz = -300;
						w.az = 30;
						w.state = WeaponEnt.FLY;
						w.thrown = true;
						w.bounces = 0;
					}
				}
			}
		}
	}

	/** 逐 tick 武器状态机 (sub_4914CC) + 全丢重生 (L40390-40401/74474-74486) */
	public static function updateWeapons(b:Battle) {
		var lost = 0;
		for( w in b.weapons ) {
			w.update();
			if( w.active && w.state == WeaponEnt.LIE && (w.x < 0 || w.y < 0 || b.groundZAt(w.x, w.y) < 0) ) lost++;
		}
		if( b.weapons.length > 0 && lost >= b.weapons.length )
			for( w in b.weapons )
				if( w.active && w.state == WeaponEnt.LIE ) w.toRespawn();
	}

	/**
	 * 攻击命中场上武器 (sub_448750 攻击结算 k==1 支 L40501-40659; 矩形 sub_466BEC = 攻方当前攻击帧矩形 ×
	 * 武器矩形 + 纵深 |Δwy|≤攻方判定深度): 方向按攻方/武器相对位置 (相等取朝向); 伤害 = 攻方 +240 攻击力
	 * (不除防御); 攻方侧仅 +461+槽 命中登记 (sub_407756 a4=1 L12403-12406) — 无硬直无 hitstop, 不影响
	 * 同招继续命中斗士; 武器侧 sub_494257 → state7 被打飞 (vx=10×伤害 钳 [100,2000], 挑空属性 5 → 上抛)。
	 */
	public static function detectWeaponHits(b:Battle) {
		for( ai in 0...b.fighters.length ) {
			var atk = b.fighters[ai];
			if( atk.gone() ) continue;
			var ab = atk.attackBox();
			if( ab == null ) continue;
			for( mi in 0...b.weapons.length ) {
				var w = b.weapons[mi];
				if( !w.active ) continue;
				if( w.state == WeaponEnt.HELD || w.state == WeaponEnt.RESPAWN || w.state == WeaponEnt.BOOM ) continue;
				var ckey = Battle.pairKey(ai, mi);
				if( b.weaponClaims.get(ckey) == true ) continue; // 本攻击已登记 (sub_4753F0 = +461+m)
				var wb = weaponHurtBox(w);
				if( wb == null ) continue;
				if( Math.abs(atk.wy - w.y) > atk.attackDepth * 100 ) continue;
				if( !Battle.intersect(ab, wb) ) continue;
				b.weaponClaims.set(ckey, true);
				atk.hitsGiven++; // C 40655: attacker callback also runs for weapon targets.
				var dirS = atk.wx < w.x ? 1 : (atk.wx > w.x ? -1 : atk.facing); // L40566-40580
				w.knocked(atk, b.attackPower(atk), dirS, b.hitType(atk) == 5); // 挑空技上抛 (sub_4753B0==5)
			}
		}
	}
}
