package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/**
 * 战斗索敌、抓投/踩体目标检索与合体技调度（从 Battle.hx 拆出）。
 */
class BattleTargets {

	/**
	 * 站立抓索敌 (sub_447276 39617-39700): 射程按体型 BO1→3200/BO2→1200/BO3→2400/其余 1600;
	 * |Δwy|≤500, |Δwz|≤800, 目标须在面前 (39670); AID≥123 (攻击态) 与排除表不可抓 (39673-39698)。
	 */
	public static function findGrabTarget(b:Battle, f:Fighter):Fighter {
		var bt = f.bossType;
		var range = bt == 1 ? 3200 : bt == 2 ? 1200 : bt == 3 ? 2400 : 1600;
		var fdir = f.facing > 0 ? 1 : -1;
		for( t in b.fighters ) {
			if( t == f || t.gone() || t.team == f.team ) continue;
			if( t.invuln > 0 || t.heldBy != null || t.holding != null ) continue; // +304 正抓着人不可被抓 (39650); +288 背负/+292 冻结复刻未建模
			var aid = t.actionId;
			if( aid >= 123 ) continue;
			switch( aid ) {
				case 44, 45, 46, 47, 42, 14, 48, 52, 53, 54, 55, 56, 57, 58, 59, 60,
					62, 63, 64, 75, 78, 79, 26, 82, 85:
					continue;
				default:
			}
			var dx = t.wx - f.wx;
			if( dx * fdir <= 0 || Math.abs(dx) > range ) continue;
			if( Math.abs(t.wy - f.wy) > 500 || Math.abs(t.wz - f.wz) > 800 ) continue;
			return t;
		}
		return null;
	}

	/** 167 冲刺抓索敌 (sub_457731 L45580-45634): 排除自身/同队/无敌/死亡 78-80, |Δwy|≤500, 面前最近。无 AID/wz 过滤。 */
	public static function findDashGrabTarget(b:Battle, f:Fighter):Fighter {
		var fdir = f.facing > 0 ? 1 : -1;
		var best:Fighter = null;
		var bestD = 0x7fffffff;
		for( t in b.fighters ) {
			if( t == f || t.gone() || t.team == f.team || t.invuln > 0 ) continue;
			var dx = t.wx - f.wx;
			if( dx * fdir <= 0 ) continue;
			if( Math.abs(t.wy - f.wy) > 500 ) continue;
			var adx = dx < 0 ? -dx : dx;
			if( adx < bestD ) { bestD = adx; best = t; }
		}
		return best;
	}

	/** 站桩拦冲刺 (sub_446D6F L39471-39595 / 拳树 L11292): 攻方 AID∈{3,4,5,6} 且地面, 目标∈{10,125,126,135,89,188}, 对向, wz 相等, |Δwy|≤500, |Δwx'|≤流派射程。无队伍过滤。槽序首个。 */
	public static function findDashIntercept(b:Battle, f:Fighter):Fighter {
		if( f.airborne || f.holdPartner != null || f.carriedBy != null || f.holding != null ) return null;
		var fdir = f.facing > 0 ? 1 : -1;
		var range = switch( f.type ) { case 1: 1600; case 2: 1200; case 3: 3200; case 4: 3600; default: 2400; };
		for( t in b.fighters ) {
			if( t == f || t.gone() || t.invuln > 0 ) continue;
			if( t.holding != null || t.heldBy != null || t.holdPartner != null || t.carriedBy != null ) continue;
			if( (f.facing > 0) == (t.facing > 0) ) continue; // L39516 对向
			var aid = t.actionId;
			if( aid != Aids.RUN && aid != Aids.RUN_PUNCH && aid != Aids.RUN_KICK
				&& aid != Aids.CONVULSE && aid != Aids.CONVULSE2 && aid != 188 ) continue;
			if( t.wy - f.wy > 500 || f.wy - t.wy > 500 ) continue;
			if( t.wz != f.wz ) continue; // L39574 必须相等, 不是容差
			var tx = interceptAdjWx(t);
			var dx = tx - f.wx;
			if( dx * fdir <= 0 ) continue; // 面前, 等 x 不算
			if( dx < 0 ) dx = -dx;
			if( dx > range ) continue;
			return t;
		}
		return null;
	}

	/** 目标当前帧攻/受框朝向侧前伸加到 wx (L39522-39568); 无帧则不伸。 */
	static function interceptAdjWx(t:Fighter):Int {
		var ext = 0.0;
		function consider(box:Null<{ l:Float, t:Float, r:Float, b:Float }>) {
			if( box == null ) return;
			if( t.facing > 0 ) {
				var r = box.r - t.x;
				if( r > ext ) ext = r;
			} else {
				var l = box.l - t.x;
				if( l < ext ) ext = l;
			}
		}
		consider(t.hurtBox());
		consider(t.attackBox());
		return t.wx + Std.int(ext * 100);
	}

	/** 134 近身重击索敌 (sub_474032 56905-56951): 目标须 AID==15 弯腰态且不同队, |Δwx|<3200, |Δwz|≤1699, |Δwy|≤599 (原版按 /100 除法量化) */
	public static function findBendTarget(b:Battle, f:Fighter):Fighter {
		for( t in b.fighters ) {
			if( t == f || t.gone() || t.team == f.team ) continue;
			if( t.actionId != Aids.HIT_BEND ) continue;
			if( Math.abs(t.wx - f.wx) >= 3200 ) continue;
			if( Math.abs(t.wz - f.wz) > 1699 || Math.abs(t.wy - f.wy) > 599 ) continue; // /100≤16 → ≤1699, /100≤5 → ≤599 (56929-56933)
			return t;
		}
		return null;
	}

	/** 举起索敌 (sub_446814 39307-39361): 44/45 且 pending 同值, |dx|≤600 |dy|≤500 wz 相等, 存活非+177 非被举; 无队伍过滤 */
	public static function findLiftTarget(b:Battle, f:Fighter):Fighter {
		for( t in b.fighters ) {
			if( t == f || t.gone() || t.carriedBy != null ) continue;
			if( t.actionId != Aids.HELD_FRONT && t.actionId != Aids.HELD_SIDE ) continue;
			if( t.subActionId != t.actionId ) continue; // +428==+432 (39317 区)
			if( t.invuln > 0 ) continue; // +177
			if( Math.abs(t.wx - f.wx) > 600 || Math.abs(t.wy - f.wy) > 500 || t.wz != f.wz ) continue;
			return t;
		}
		return null;
	}

	/** 地面殴打索敌 (sub_446A62 39363-39440 a3=0): 44..47, |dx|≤1600 |dy|≤500, wz 相等, 存活异队 */
	public static function findPoundTarget(b:Battle, f:Fighter):Fighter {
		return findDownedStrikeTarget(b, f, false);
	}

	/** あんますぺしゃる索敌 (sub_446A62 a3=1 L39416-39426): 仅 44/45, 朝向配对, 身前 margin 800 (美铃 0) */
	public static function findAnmaTarget(b:Battle, f:Fighter):Fighter {
		return findDownedStrikeTarget(b, f, true);
	}

	public static function findDownedStrikeTarget(b:Battle, f:Fighter, anma:Bool):Fighter {
		for( t in b.fighters ) {
			if( t == f || t.team == f.team || t.gone() || t.invuln > 0 ) continue;
			if( t.actionId < Aids.HELD_FRONT || t.actionId > Aids.HELD_SIDE2 ) continue;
			if( t.carriedBy != null ) continue;
			if( Math.abs(t.wx - f.wx) > 1600 || Math.abs(t.wy - f.wy) > 500 || t.wz != f.wz ) continue;
			if( anma ) {
				if( t.actionId == Aids.HELD_BEHIND || t.actionId == Aids.HELD_SIDE2 ) continue; // 跳过 46/47
				var sameFace = (f.facing > 0) == (t.facing > 0);
				if( t.actionId == Aids.HELD_FRONT && sameFace ) continue; // 44 须对向
				if( t.actionId == Aids.HELD_SIDE && !sameFace ) continue; // 45 须同向
				var dx = t.wx - f.wx;
				var margin = t.bossType == 1 ? 0 : 800; // sub_425E70==1 → 0
				if( f.facing > 0 ) { if( dx < margin ) continue; }
				else { if( dx > -margin ) continue; }
			}
			return t;
		}
		return null;
	}

	/** 踩体索敌 (sub_444DE2 38651-38696, a3=44 再 45, a4=0, a5=6, a6=2):
	 *  仅倒地 44/45, |dz|≤16px, |dx|<6px, |dy|≤5px, 异队, 存活/无人踩/未被举, 取 |dx| 最近。 */
	public static function findClimbTarget(b:Battle, f:Fighter):Fighter {
		var best:Fighter = null, bd = 0x7fffffff;
		for( t in b.fighters ) {
			if( t == f || t.team == f.team ) continue;
			if( t.actionId != Aids.HELD_FRONT && t.actionId != Aids.HELD_SIDE ) continue;
			if( t.gone() || t.carriedBy != null || t.steppedBy != null || t.invuln > 0 ) continue;
			if( Math.abs(t.wz - f.wz) > 1600 ) continue;
			var dx = t.wx - f.wx; if( dx < 0 ) dx = -dx;
			if( dx >= 600 ) continue; // C v8 < 6px
			if( Math.abs(t.wy - f.wy) > 500 ) continue;
			if( dx < bd ) { bd = dx; best = t; }
		}
		return best;
	}

	/** 喘气搂抱索敌 (sub_444DE2 38635-38698 + sub_402C05 11498-11536):
	 *  target.actionId == Aids.HIT_BEND (15), |wz - f.wz| <= 1600, |wy - f.wy| <= 500,
	 *  前方扇区 (facing > 0 ? target.wx > f.wx : target.wx < f.wx),
	 *  水平距离 |target.wx - f.wx| < 1600, 异队, 存活, 未被抓 (heldBy == null), 无敌清 (+177=0)。
	 *  取 |dx| 最近者。
	 */
	public static function findPantingTarget(b:Battle, f:Fighter):Fighter {
		var best:Fighter = null, bd = 0x7fffffff;
		for( t in b.fighters ) {
			if( t == f || t.team == f.team || t.gone() || t.heldBy != null || t.invuln > 0 ) continue;
			var st = t.subActionId != t.actionId ? t.subActionId : t.actionId;
			if( st != Aids.HIT_BEND ) continue;
			if( Math.abs(t.wz - f.wz) > 1600 || Math.abs(t.wy - f.wy) > 500 ) continue;
			if( f.facing > 0 && t.wx <= f.wx ) continue;
			if( f.facing < 0 && t.wx >= f.wx ) continue;
			var dx = Math.abs(t.wx - f.wx);
			if( dx >= 1600 ) continue;
			if( dx < bd ) {
				bd = Std.int(dx);
				best = t;
			}
		}
		return best;
	}

	/**
	 * 同队合体技索敌 (sub_465E7E L51316-51403):
	 * 同队, 存活, 非自身, 均无武器 (!holdWeapon), 均非浮空/倒地 (!airborne, !dead, hp > 0),
	 * 未被举/持/踩 (heldBy==null, holding==null, holdPartner==null, carriedBy==null),
	 * 同伴在地面待机/行走 (3 IDLE, 4 WALK, 6 IDLE_WINK),
	 * 朝向相反 (f.facing != t.facing),
	 * 面向同伴移动 (dx > 0 && f.facing > 0 || dx < 0 && f.facing < 0),
	 * 距离: 800 <= |dx| <= 1600 (8px..16px), |dy| <= 500 (5px), |dz| <= 800 (8px).
	 */
	public static function findCombinePartner(b:Battle, f:Fighter):Null<Fighter> {
		if( !b.comboMove || b.mode == 4 || b.mode == 2 ) return null; // がったいわざのしよう (mode4 快速対戦/mode2 生存均强制关, C L41672/L41713)
		var best:Fighter = null, bd = 0x7fffffff;
		for( t in b.fighters ) {
			if( t == f || t.team != f.team || t.gone() || t.dead || t.hp <= 0 || t.bossType != 0 ) continue;
			if( t.holdWeapon || t.airborne || t.heldBy != null || t.holding != null || t.holdPartner != null || t.carriedBy != null ) continue;
			if( t.brain != null && t.brain.combineKind == 1 && t.brain.combineTimer > 0 ) continue;
			if( f.brain != null && f.brain.combineKind == 1 && f.brain.combineTimer > 0 ) continue;
			var st = t.subActionId != t.actionId ? t.subActionId : t.actionId;
			if( st != Aids.IDLE && st != Aids.WALK && st != Aids.IDLE_WINK ) continue;
			if( f.facing == t.facing ) continue;
			var dx = t.wx - f.wx;
			if( (dx > 0 && f.facing <= 0) || (dx < 0 && f.facing >= 0) ) continue;
			var adx = Math.abs(dx);
			if( adx < 800 || adx > 1600 ) continue;
			var ady = Math.abs(t.wy - f.wy);
			if( ady > 500 ) continue;
			var adz = Math.abs(t.wz - f.wz);
			if( adz > 800 ) continue;
			var totalDist = Std.int(adx + ady);
			if( totalDist < bd ) {
				bd = totalDist;
				best = t;
			}
		}
		return best;
	}

	/**
	 * Select+ABC 合体邀请 (sub_46622B L51444-51614):
	 * 不立即改 ActionID; 只对同队 CPU 写 AI mode 6/7 + 台词 128..133。
	 * a3=3 取消跟踪本发起者的 mode 6/7。
	 */
	public static function inviteCombine(b:Battle, inviter:Fighter, kind:Int):Null<Fighter> {
		if( inviter == null ) return null;
		if( kind == 3 ) {
			cancelCombineInvite(b, inviter);
			inviter.dissolveCombine();
			return null;
		}
		if( !b.comboMove || b.mode == 4 || b.mode == 2 ) return null;
		if( kind != 1 && kind != 2 ) return null;
		var cands:Array<{ f:Fighter, d:Int }> = [];
		for( t in b.fighters ) {
			if( t == inviter || t.team != inviter.team || t.gone() || t.dead || t.hp <= 0 ) continue;
			if( t.brain == null ) continue; // 只邀请 CPU (sub_41BEA6)
			var d = Std.int(Math.abs(t.wx - inviter.wx) + Math.abs(t.wy - inviter.wy));
			cands.push({ f: t, d: d });
		}
		if( cands.length == 0 ) return null;
		cands.sort(function(a, c) return a.d - c.d);
		var first = cands[0].f;
		for( cand in cands ) {
			var t = cand.f;
			var brain = t.brain;
			if( brain.isCombineBusy() ) continue;
			if( brain.combineTimer > 0 && brain.combineFocus == inviter
				&& ((kind == 1 && brain.mode == 6) || (kind == 2 && brain.mode == 7)) ) {
				t.taunt(132 + Rnd.n(2)); // あわてんな/わかってる
				return t;
			}
			if( brain.combineTimer > 0 && brain.combineFocus != null && brain.combineFocus != inviter
				&& (brain.mode == 6 || brain.mode == 7 || brain.mode == 8) ) {
				continue;
			}
			t.taunt(128 + Rnd.n(2)); // ＯＫ/りょうかい
			brain.setCombineInvite(inviter, kind);
			if( inviter.brain != null ) inviter.brain.setCombineIssuer(t, kind);
			return t;
		}
		first.taunt(130 + Rnd.n(2)); // ムリ/ヤダ
		return null;
	}

	/** Select+C: 清跟踪发起者的 AI 6/7/8, 并解散发起者已结成的举起/抱住 */
	public static function cancelCombineInvite(b:Battle, inviter:Fighter) {
		for( t in b.fighters ) {
			if( t == inviter || t.team != inviter.team || t.brain == null ) continue;
			var br = t.brain;
			if( br.combineFocus == inviter && (br.mode == 6 || br.mode == 7 || br.mode == 8) ) {
				br.clearCombineInvite();
				t.taunt(128 + Rnd.n(2));
			}
		}
		if( inviter.brain != null ) inviter.brain.clearCombineInvite();
	}

	/**
	 * 空中跳上站立角色头顶索敌 (sub_465B44 L51242-51298):
	 * 下落中脚底穿过站立者头顶高度区间 [3000, 3400] (同时容错单帧大速度防隧穿), |Δx|≤4px, |Δy|≤5px。
	 * 助跑跳(8)且持特技 0x2B (43) 仅可踩同队; 否则敌我皆可踩上头顶。
	 */
	public static function findHeadMountTarget(b:Battle, rider:Fighter, prevWz:Int):Null<Fighter> {
		if( rider.bossType != 0 || rider.holdWeapon ) return null;
		if( rider.holdPartner != null || rider.carriedBy != null || rider.holding != null || rider.heldBy != null ) return null;
		var sameTeamOnly = rider.hasSkill(0x2B) && rider.actionId == Aids.DASH;
		for( c in b.fighters ) {
			if( c == rider || c.gone() || c.dead || c.hp <= 0 || c.bossType != 0 ) continue;
			if( c.airborne || c.holdWeapon ) continue;
			if( c.holdPartner != null || c.carriedBy != null || c.holding != null || c.heldBy != null ) continue;
			if( c.actionId != Aids.IDLE && c.actionId != Aids.WALK && c.actionId != Aids.IDLE_WINK ) continue;
			if( sameTeamOnly && c.team != rider.team ) continue;
			if( Math.abs(rider.wx - c.wx) > 400 || Math.abs(rider.wy - c.wy) > 500 ) continue;
			var dzNow = c.wz - rider.wz;
			var dzPrev = c.wz - prevWz;
			if( dzNow <= 3400 && dzPrev >= 3000 && dzNow >= 2200 ) return c;
		}
		return null;
	}

	/**
	 * 落地踩上角色头顶并绑定搬运链 (sub_420EF3 L22505-22524):
	 * 同队且开启合体时生成气场 QTE 条; 异队可举起但无合体气场。
	 */
	public static function mountOnHead(b:Battle, carrier:Fighter, rider:Fighter):Bool {
		if( carrier == null || rider == null || carrier == rider ) return false;
		if( carrier.gone() || rider.gone() || carrier.hp <= 0 || rider.hp <= 0 ) return false;
		if( carrier.holdWeapon || rider.holdWeapon ) return false;
		if( carrier.holdPartner != null || rider.holdPartner != null ) return false;
		if( carrier.holding != null || rider.holding != null ) return false;
		if( carrier.carriedBy != null || rider.carriedBy != null ) return false;
		if( carrier.airborne || carrier.isDown() || Fighter.isStrikeState(carrier.actionId) ) return false;
		carrier.holdPartner = rider;
		rider.carriedBy = carrier;
		rider.airborne = false;
		rider.velX = rider.velY = rider.velZ = 0;
		rider.decX = rider.decY = 0;
		rider.gravity = 0;
		rider.wx = carrier.wx;
		rider.wy = carrier.wy;
		rider.wz = carrier.wz - 2400;
		rider.setState(Aids.IDLE);
		if( carrier.actionId == Aids.WALK ) carrier.setState(Aids.IDLE);
		if( carrier.team == rider.team && b.comboMove && b.mode != 4 && b.mode != 2 ) {
			carrier.partnerTarget = rider;
			rider.partnerTarget = carrier;
			carrier.isCombineLeader = true;
			rider.isCombineLeader = false;
			carrier.combineAura = 0;
			carrier.combineAuraDir = 1;
			carrier.combineAuraStep = 15 + 5 * Std.int(carrier.combineCount / 3);
		}
		if( rider.brain != null ) rider.brain.clearCombineInvite();
		if( carrier.brain != null ) carrier.brain.clearCombineInvite();
		return true;
	}

	/**
	 * 同队站立举起: 复用 +288/+292 头顶胶合 (sub_417780 z−2400), 非 64 举尸动画。
	 * 发起者搬运、同伴骑头顶, 水平同步后可走。
	 */
	public static function startCombineLift(b:Battle, carrier:Fighter, rider:Fighter):Bool {
		if( !b.comboMove || b.mode == 4 || b.mode == 2 ) return false;
		if( carrier == null || rider == null || carrier == rider ) return false;
		if( carrier.team != rider.team ) return false;
		if( carrier.airborne || rider.airborne || rider.isDown() || Fighter.isStrikeState(rider.actionId) ) return false;
		return mountOnHead(b, carrier, rider);
	}

	/**
	 * +453/+461 入场 memset (84 tick1 L28281-28282 / 85 领队 t61 L28408-28409):
	 * 合体选敌前清攻方全部命中槽 — 入场前刚被该攻方打过的敌人重新可被选/可被打。
	 * 复刻等价 = 删该攻方全部 lastHit 条目与 weaponClaims 键 (memset 0 = 无记录 = 重获资格)。
	 */
	public static function clearHitMarks(b:Battle, atk:Fighter) {
		var ai = b.fighters.indexOf(atk);
		var removeHits:Array<Int> = null;
		for( k in b.lastHit.keys() ) {
			if( b.lastHit.get(k).atkIdx == ai ) {
				if( removeHits == null ) removeHits = [];
				removeHits.push(k);
			}
		}
		if( removeHits != null ) for( k in removeHits ) b.lastHit.remove(k);
		var prefix = ai + 1;
		var removeWeapons:Array<Int> = null;
		for( k in b.weaponClaims.keys() ) {
			if( (k >> 8) == prefix ) {
				if( removeWeapons == null ) removeWeapons = [];
				removeWeapons.push(k);
			}
		}
		if( removeWeapons != null ) for( k in removeWeapons ) b.weaponClaims.remove(k);
	}

	// +453[槽] 命中标记等价物: lastHit 封锁条目即「已标不可重选」
	// — 数值冷却(until>tick)或动作域 255 封锁(未 armed)都算已标
	public static function combineHitMarked(b:Battle, atk:Fighter, tgt:Fighter):Bool {
		var e = b.lastHit.get(Battle.pairKey(b.fighters.indexOf(atk), b.fighters.indexOf(tgt)));
		return e != null && (e.until > b.tick || !e.armed);
	}

	/** 合体技目标选择 (sub_466127): 合格敌人中随机取一 — 存活(sub_41BE56:78/79/80,不查hp)/异队/非无敌(+177)/未被标(+312锁, +453命中冷却) */
	public static function pickCombineTarget(b:Battle, f:Fighter):Null<Fighter> {
		var pool:Array<Fighter> = [];
		for( t in b.fighters ) {
			if( t == f || t.gone() || t.dead ) continue; // C 不查 hp — 被击倒未死(44-47)仍可选可被打
			if( t.team == f.team ) continue;
			if( t.invuln > 0 ) continue;               // sub_4263D0 = +177
			if( combineHitMarked(b, f, t) ) continue;  // +453[槽] 命中冷却排除
			pool.push(t);
		}
		if( pool.length == 0 ) return null;
		return pool[Rnd.n(pool.length)];
	}

	/** 95 变身目标 (sub_46588C L51145-51171): 随机取存活槽 — 非自身、未消灭(78/79/80)、非 Boss(+188==0), 不限敌我 */
	public static function findMorphTarget(b:Battle, f:Fighter):Null<Fighter> {
		var pool:Array<Fighter> = [];
		for( t in b.fighters )
			if( t != f && !t.gone() && t.bossType == 0 ) pool.push(t);
		return pool.length == 0 ? null : pool[Rnd.n(pool.length)];
	}

	/** 查找最近的存活敌方斗士 */
	public static function findNearestEnemy(b:Battle, f:Fighter):Null<Fighter> {
		var best:Fighter = null;
		var bd = 1e9;
		for( t in b.fighters ) {
			if( t == f || t.gone() || t.dead || t.hp <= 0 ) continue;
			if( t.team == f.team ) continue;
			var dx = t.wx - f.wx;
			var dy = t.wy - f.wy;
			var d = dx * dx + dy * dy;
			if( d < bd ) {
				bd = d;
				best = t;
			}
		}
		return best;
	}
}
