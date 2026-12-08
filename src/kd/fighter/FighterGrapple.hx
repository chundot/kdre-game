package kd.fighter;

import kd.core.Rnd;

/**
 * 角色抓投、抱持同步、合体投技协调与出招入场物理（从 Fighter.hx 拆出）。
 */
class FighterGrapple {

	public static function throwSkillReplace(ch:Fighter):Null<{atk:Int, vic:Int}> {
		if( ch.hasSkill(0x10) ) return {atk: Aids.THROW_SCREW, vic: Aids.VICTIM_SCREW};
		if( ch.hasSkill(0x1B) ) return {atk: Aids.THROW_SPIKE, vic: Aids.VICTIM_SPIKE};
		if( ch.hasSkill(0x2D) ) return {atk: Aids.THROW_TRIPLE, vic: Aids.VICTIM_TRIPLE};
		if( ch.hasSkill(0x37) ) return {atk: Aids.THROW_SHOULDER, vic: Aids.VICTIM_SHOULDER};
		if( ch.hasSkill(0x38) ) return {atk: Aids.THROW_SPIN, vic: Aids.VICTIM_SPIN};
		if( ch.hasSkill(0x39) ) return {atk: Aids.THROW_HUG, vic: Aids.VICTIM_HUG};
		if( ch.hasSkill(0x3A) ) return {atk: Aids.THROW_WINDMILL, vic: Aids.VICTIM_WINDMILL};
		if( ch.hasSkill(0x3B) ) return {atk: Aids.THROW_PIN, vic: Aids.VICTIM_PIN};
		if( ch.hasSkill(0x47) ) return {atk: Aids.THROW_OVERHEAD, vic: Aids.VICTIM_OVERHEAD};
		return null;
	}

	/** v12 落地/覆盖取消 (L11389-11404): (AID==13 && tick≥2) || +608>0 */
	public static function canSpecialCancel(ch:Fighter):Bool {
		return (ch.actionId == Aids.HIT2 && ch.animTick >= 2) || ch.overlayFrame > 0;
	}

	/** TY% 基数。TY4 无 case → 0 → 后续钳 1 (33232-33259)。usePunch=true 走拳 getter。 */
	public static function throwPct(ch:Fighter, usePunch:Bool, p0:Int, p1:Int, p2:Int, p3:Int):Int {
		var stat = usePunch ? ch.punchVal() : ch.thwVal();
		var pct = switch( ch.type ) { case 1: p1; case 2: p2; case 3: p3; case 0: p0; default: 0; };
		return Std.int(stat * pct / 100);
	}

	/** +258: 1→×12/10; 2→ style0=×80/100 (103) / style1=÷2 (104) / else ×75/100 (105-107)。 */
	public static function grabMod258(ch:Fighter, base:Int, style:Int):Int {
		var d = base;
		if( ch.grab258 == 1 ) d = Std.int(d * 12 / 10);
		else if( ch.grab258 == 2 ) d = switch( style ) {
			case 0: Std.int(d * 80 / 100);
			case 1: Std.int(d / 2);
			default: Std.int(d * 75 / 100);
		};
		return d > 0 ? d : 1;
	}

	/** sub_422B5C (23355-23366): 受害瞬移到攻方+偏移 (1/100px)。+424==1 时 ox 取反。 */
	public static function worldSnap(ch:Fighter, v:Fighter, ox:Int, oz:Int, faceSame:Bool, frame:Int) {
		var dx = ch.facing > 0 ? -ox : ox;
		v.wx = ch.wx + dx;
		v.wy = ch.wy;
		v.wz = ch.wz + oz;
		v.facing = faceSame ? (ch.facing > 0 ? 1 : -1) : (ch.facing > 0 ? -1 : 1);
		v.frameOverride = frame;
		v.airborne = true;
		v.velX = v.velY = 0;
		v.bufX = v.bufY = 0;
		v.decX = v.decY = 0;
	}

	/** sub_417C83 (18400-18436): 117/120/121/59/60/87 → 76, 否则 air?50:3。 */
	public static function grabFailDrop(ch:Fighter) {
		ch.heldBy = null;
		ch.conMask = 0;
		ch.velX = ch.velY = ch.velZ = 0;
		ch.decX = ch.decY = 0;
		ch.bufX = ch.bufY = 0;
		ch.gravity = 0;
		switch( ch.actionId ) {
			case Aids.HELD_AIR, Aids.HELD_GROUND, Aids.VICTIM_SHOULDER, Aids.VICTIM_WINDMILL, Aids.VICTIM_PIN, 87:
				ch.setState(76);
			default:
				ch.setState(ch.airborne ? Aids.GRAB1 : Aids.IDLE);
		}
	}

	public static function tryMorph(ch:Fighter):Bool {
		if( ch.input == null || !ch.airborne ) return false;
		if( !ch.input.down ) return false;
		var both = (ch.input.pressedA && (ch.input.bDown || ch.input.pressedB)) || (ch.input.pressedB && (ch.input.aDown || ch.input.pressedA));
		if( !both ) return false;
		if( !ch.hasSkill(0x26) && !ch.morphOn ) return false;
		ch.setState(Aids.MORPH);
		return true;
	}

	/** 合体气场时窗 (sub_43F0C8): 特效槽相位 ∈[130,270] 为命中窗口。优先查自身槽位 */
	public static function combineWindowOpen(ch:Fighter):Bool {
		var ph = ch.combineAura >= 0 ? ch.combineAura : (ch.partnerTarget != null ? ch.partnerTarget.combineAura : -1);
		return ph >= 130 && ph <= 270;
	}

	/** 86 同伴投第二目标索敌 (sub_464AC9 L35232/35356): 最近敌人, 排除被持受害 */
	public static function findMateTarget(ch:Fighter):Null<Fighter> {
		if( ch.battle == null ) return null;
		var best:Fighter = null;
		var bd = 1e9;
		for( t in ch.battle.fighters ) {
			if( t == ch || t == ch.holding || t.gone() || t.dead || t.hp <= 0 ) continue;
			if( t.team == ch.team ) continue;
			var dx = t.wx - ch.wx, dy = t.wy - ch.wy;
			var d = dx * dx + dy * dy;
			if( d < bd ) { bd = d; best = t; }
		}
		return best;
	}

	/** 82 按 A 但气场时窗外: 落到普通投技配对 (C L11223-11227) */
	public static function mountCombinePartner(ch:Fighter) {
		var p = ch.partnerTarget;
		if( p == null ) return;
		ch.partnerTarget = null;
		ch.isCombineLeader = false;
		ch.combineAura = -1;
		p.partnerTarget = null;
		p.isCombineLeader = false;
		p.combineAura = -1;
		if( ch.brain != null ) ch.brain.clearCombineInvite();
		if( p.brain != null ) p.brain.clearCombineInvite();
		ch.grab258 = 0; // +258=0 (L11224)
		var atkAid = Aids.GRAB_MOUNT;
		var vicAid = Aids.HELD_AIR;
		if( ch.bossType == 1 ) {
			atkAid = Rnd.n(2) == 0 ? Aids.MATE_THROW : Aids.GRAB_MOUNT;
			vicAid = atkAid == Aids.MATE_THROW ? Aids.MATE_HELD : Aids.HELD_AIR;
		} else if( ch.bossType == 2 || ch.bossType == 3 ) {
			atkAid = Aids.KUBIKARI_THROW;
			vicAid = Aids.VICTIM_KUBIKARI_AIR;
		}
		var rep = throwSkillReplace(ch);
		if( rep != null ) { atkAid = rep.atk; vicAid = rep.vic; }
		ch.setState(atkAid);
		p.setState(vicAid);
		p.stateArg1 = ch.type; // +324 攻方流派 → 受害侧帧/伤害变体
		p.stateArg0 = 0;
		p.stateArg2 = 0;
		p.conMask = 0;
		p.frameOverride = -1;
		if( atkAid == Aids.KUBIKARI_THROW ) {
			p.airborne = true;
			p.velX = ch.facing * 350;
			p.velZ = -300;
			p.gravity = 30;
			p.throwFrom = ch;
			p.throwDmg = Fighter.compressThrow(Std.int((ch.punchVal() + ch.thwVal()) * 3 / 2) + 20);
		} else {
			p.heldBy = ch;
			ch.holding = p;
		}
	}

	/** 双向解绑头顶搬运/被举链（受击/KO/机关/跌落/落坑共用），避免头顶软锁 */
	public static function detachCarry(ch:Fighter, dropRiderToAir:Bool = true) {
		if( ch.holdPartner != null ) {
			var c = ch.holdPartner;
			ch.holdPartner = null;
			if( c.carriedBy == ch ) c.carriedBy = null;
			if( ch.partnerTarget == c ) ch.partnerTarget = null;
			if( c.partnerTarget == ch ) c.partnerTarget = null;
			ch.isCombineLeader = false;
			ch.combineAura = -1;
			c.isCombineLeader = false;
			c.combineAura = -1;
			if( dropRiderToAir && !c.dead && !c.gone() ) {
				c.getupTimer = 0;
				c.getupArmed = 1;
				c.airborne = true;
				c.velZ = 0;
				c.gravity = 30;
				c.setStateHard(Aids.GRAB1);
			}
		}
		if( ch.carriedBy != null ) {
			var h = ch.carriedBy;
			ch.carriedBy = null;
			if( h.holdPartner == ch ) h.holdPartner = null;
			if( h.partnerTarget == ch ) h.partnerTarget = null;
			if( ch.partnerTarget == h ) ch.partnerTarget = null;
			h.isCombineLeader = false;
			h.combineAura = -1;
			ch.isCombineLeader = false;
			ch.combineAura = -1;
		}
	}

	/** 中止异常打断的合体状态：清理隐身/目标锁/气场与搭档引用 */
	public static function abortCombine(ch:Fighter) {
		ch.combineHidden = false;
		ch.isCombineLeader = false;
		ch.combineAura = -1;
		if( ch.combineTarget != null ) {
			ch.combineTarget.combineTargetMark = false;
			ch.combineTarget = null;
		}
		if( ch.partnerTarget != null ) {
			var p = ch.partnerTarget;
			ch.partnerTarget = null;
			if( p.partnerTarget == ch ) {
				p.partnerTarget = null;
				p.isCombineLeader = false;
				p.combineAura = -1;
				p.combineHidden = false;
				if( p.combineTarget != null ) {
					p.combineTarget.combineTargetMark = false;
					p.combineTarget = null;
				}
				if( p.actionId == Aids.COMBINE_WAIT ) p.setState(Aids.IDLE);
				else if( p.actionId == Aids.COMBINE_ATTACK ) combineExit85(p);
				if( p.brain != null ) p.brain.clearCombineInvite();
			}
		}
		if( ch.brain != null ) ch.brain.clearCombineInvite();
	}

	/** 85 出口链 (sub_426990 L28597-28607): +348=0、+176=0、+177=0、+304=0、+392?51:12。 */
	public static function combineExit85(ch:Fighter) {
		ch.invuln = 0;
		ch.combineHidden = false;
		ch.frameOverride = -1;
		ch.velZ = 0;
		ch.combineAura = -1;
		if( ch.combineTarget != null ) ch.combineTarget.combineTargetMark = false;
		ch.partnerTarget = null;
		ch.combineTarget = null;
		ch.isCombineLeader = false;
		ch.stateArg0 = 0;
		if( ch.brain != null ) ch.brain.clearCombineInvite();
		ch.setState(ch.airborne ? Aids.GRAB2 : Aids.HIT1);
	}

	public static function grab(ch:Fighter) {
		if( ch.holdWeapon ) { ch.punchAttack(); return; } // C 10778: +480==0 空手才可抓, 持械落普通拳树
		var target = ch.battle.findGrabTarget(ch);
		if( target == null ) {
			ch.punchAttack();
			return;
		}
		kd.res.SoundBank.playSe("Tsukami");
		ch.grab258 = 2; // +258=2 (11054)
		var atkAid = (target.facing == ch.facing) ? Aids.THROW_HOLDON : Aids.GRAB_MOUNT;
		var vicAid = (atkAid == Aids.THROW_HOLDON) ? Aids.HELD_GROUND : Aids.HELD_AIR;
		if( ch.bossType == 1 ) {
			atkAid = Rnd.n(2) == 0 ? Aids.MATE_THROW : Aids.GRAB_MOUNT;
			vicAid = atkAid == Aids.MATE_THROW ? Aids.MATE_HELD : Aids.HELD_AIR;
		} else if( ch.bossType == 2 || ch.bossType == 3 ) {
			atkAid = Aids.KUBIKARI_THROW;
			vicAid = Aids.VICTIM_KUBIKARI_AIR;
		}
		var rep = throwSkillReplace(ch);
		if( rep != null ) { atkAid = rep.atk; vicAid = rep.vic; }
		ch.setState(atkAid);
		target.setState(vicAid);
		target.stateArg1 = ch.type; // +324 攻方流派 → 受害侧帧/伤害变体
		target.stateArg0 = 0;
		target.stateArg2 = 0;
		target.conMask = 0;
		target.frameOverride = -1;
		if( atkAid == Aids.KUBIKARI_THROW ) {
			target.airborne = true;
			target.velX = ch.facing * 350;
			target.velZ = -300;
			target.gravity = 30;
			target.throwFrom = ch;
			target.throwDmg = Fighter.compressThrow(Std.int((ch.punchVal() + ch.thwVal()) * 3 / 2) + 20);
		} else {
			target.heldBy = ch;
			ch.holding = target;
		}
	}

	/** 持人态 (52/53/56) 按 A 出 57/58 时的受害配对转换 (54→59 / 55→60)。 */
	public static function holdTransition(ch:Fighter, victimAid:Int) {
		var v = ch.holding;
		if( v == null || v.heldBy != ch ) return;
		v.setState(victimAid);
		v.stateArg0 = 0;
		v.stateArg1 = ch.type;
		v.stateArg2 = 0;
		v.conMask = 0;
		v.frameOverride = -1;
		v.hitStop = 0;
		v.hitSlide = false;
		v.velX = 0;
		v.velY = 0;
		v.decX = 0;
	}

	/** 57/58 TY2 落地: 携行受害全额摔伤后释放 */
	public static function releaseSlam(ch:Fighter) {
		var v = ch.holding;
		ch.dropHeld();
		if( v == null ) return;
		v.scriptDamage(v.throwDmg, ch, "Hit03");
		if( v.dead ) return;
		v.stateArg2 = 1;
		v.airborne = true;
		if( v.actionId == Aids.HELD_AIR ) {
			v.stateArg2 = 2;
			v.stateArg0 = 0;
			v.velZ = -200;
			v.velX = (ch.facing > 0 ? 1 : -1) * 100;
			v.gravity = 20;
		} else {
			v.gravity = 30;
		}
	}

	/** 被举同步 (sub_417780 18243-18250): 坐标=搬运者位 (头顶 24px), 速度全清, +388 随搬运者, 跳过地形 */
	public static function syncCarried(ch:Fighter, st:kd.stage.StageMap) {
		var h = ch.carriedBy;
		ch.wx = h.wx;
		ch.wy = h.wy;
		ch.wz = h.wz - 2400;
		ch.velX = ch.velY = ch.velZ = ch.decX = ch.decY = 0;
		ch.gravity = 0;
		ch.airborne = false;
		ch.dispX = h.dispX;
		if( st != null ) {
			var cx = Std.int(ch.wx / 100), cy = Std.int(ch.wy / 100);
			var g2 = st.groundPx(cx, cy);
			ch.updateDrawOmit(st, cx, cy, g2);
		} else ch.drawOmit = 0;
	}

	/** 特技 0x30 あんますぺしゃる入口 (L11810-11815 / sub_41B6F5 L19920-19923): 攻 102 受害 116 */
	public static function startFaceGrab(ch:Fighter, t:Fighter) {
		var fromProne = t.actionId == Aids.HELD_FRONT; // 44
		ch.setState(Aids.FACE_GRAB);
		t.setState(Aids.VICTIM_FACE_GRAB);
		t.stateArg0 = fromProne ? 0 : 1; // L20003-20004
		t.heldBy = ch;
		ch.holding = t;
		ch.specialOverlay = false;
		t.specialOverlay = false;
	}

	/** 举起入口 (11359-11367/11806-11810): +432=64 + 记录目标; 挂接延迟到 64 tick>8 (sub_41714D) */
	public static function startLift(ch:Fighter, t:Fighter) {
		ch.liftTarget = t;
		ch.attack(Aids.LIFT_BODY);
	}

	/** 举人投出。A 键 (sub_41745B): 44→136 / 45→137; B 键 (sub_417173): 44/45→138 或 178。 */
	public static function releaseThrow(ch:Fighter, kick:Bool) {
		var v = ch.holdPartner;
		ch.holdPartner = null;
		if( v == null ) return;
		v.carriedBy = null;
		v.heldBy = null;
		v.conMask = 0;
		v.throwDmg = Fighter.compressThrow(Std.int(ch.thw / 10));
		var fdir = ch.facing > 0 ? 1 : -1;
		v.airborne = true;
		v.stateArg0 = 0;
		var downed = v.actionId == Aids.HELD_FRONT || v.actionId == Aids.HELD_SIDE
			|| v.actionId == Aids.HELD_BEHIND || v.actionId == Aids.HELD_SIDE2;
		if( !downed ) {
			if( v.team == ch.team && combineWindowOpen(ch) ) {
				v.partnerTarget = ch;
				v.isCombineLeader = false;
				v.combineAura = -1;
				v.setState(Aids.COMBINE_FLY);
				v.velX = 250 * fdir;
				v.velY = 0;
				v.velZ = -340;
				v.gravity = 25;
				v.facing = fdir;
				ch.combineCount++;
				ch.partnerTarget = null;
				ch.isCombineLeader = false;
				ch.combineAura = -1;
				ch.attack(ch.airborne ? (kick ? Aids.THROW_BODY_B_AIR : Aids.THROW_BODY_AIR) : (kick ? Aids.THROW_BODY_B : Aids.THROW_BODY_A));
				return;
			}
			ch.combineAura = -1;
			ch.isCombineLeader = false;
			ch.partnerTarget = null;
			v.combineAura = -1;
			v.isCombineLeader = false;
			v.partnerTarget = null;
			v.setStateHard(Aids.GRAB1);
			v.velX = 250 * fdir;
			v.velZ = -340;
			v.gravity = 25;
			ch.attack(ch.airborne ? (kick ? Aids.THROW_BODY_B_AIR : Aids.THROW_BODY_AIR) : (kick ? Aids.THROW_BODY_B : Aids.THROW_BODY_A));
			return;
		}
		v.throwFrom = ch;
		if( !kick ) {
			v.setStateHard(v.actionId == Aids.HELD_SIDE ? 137 : 136);
			v.projAtk = v.throwDmg;
			v.velX = 500 * fdir;
			v.velZ = 400;
			v.gravity = 30;
			if( ch.battle != null ) ch.battle.blockHitPair(v, ch);
		} else {
			if( ch.hasSkill(0x24) ) {
				v.setStateHard(Aids.HUMAN_TORPEDO);
				v.throwDmg = Fighter.compressThrow(Std.int(ch.thw / 2));
				v.projAtk = Std.int((ch.thw + v.defVal()) / 2);
				v.facing = fdir;
				v.velX = 150 * fdir;
				v.velZ = -340;
				v.gravity = 30;
				if( ch.battle != null ) {
					ch.battle.clearHitMarks(v);
					ch.battle.blockHitPair(v, ch);
				}
			} else {
				v.setStateHard(138);
				v.projAtk = v.throwDmg;
				v.velX = 250 * fdir;
				v.velZ = -340;
				v.gravity = 25;
				if( ch.battle != null ) ch.battle.blockHitPair(v, ch);
			}
		}
		ch.attack(ch.airborne ? (kick ? Aids.THROW_BODY_B_AIR : Aids.THROW_BODY_AIR) : (kick ? Aids.THROW_BODY_B : Aids.THROW_BODY_A));
	}

	/** Select+C / 被解散: 清 82 抱住或同队举起 +292；不解散进行中的 85 合体绝招 */
	public static function dissolveCombine(ch:Fighter) {
		if( ch.actionId == Aids.COMBINE_WAIT ) {
			var p = ch.partnerTarget;
			ch.partnerTarget = null;
			ch.isCombineLeader = false;
			ch.combineAura = -1;
			ch.combineHidden = false;
			if( ch.brain != null ) ch.brain.clearCombineInvite();
			if( p != null ) {
				p.partnerTarget = null;
				p.isCombineLeader = false;
				p.combineAura = -1;
				p.combineHidden = false;
				if( p.brain != null ) p.brain.clearCombineInvite();
				if( p.actionId == Aids.COMBINE_WAIT )
					p.setState(Aids.IDLE);
			}
			ch.setState(Aids.IDLE);
		}
		if( ch.holdPartner != null && ch.holdPartner.team == ch.team ) {
			var v = ch.holdPartner;
			ch.holdPartner = null;
			ch.partnerTarget = null;
			ch.isCombineLeader = false;
			ch.combineAura = -1;
			if( ch.brain != null ) ch.brain.clearCombineInvite();
			if( v.carriedBy == ch ) {
				v.carriedBy = null;
				v.partnerTarget = null;
				v.isCombineLeader = false;
				v.combineAura = -1;
				if( v.brain != null ) v.brain.clearCombineInvite();
				v.setState(Aids.IDLE);
			}
		}
		if( ch.carriedBy != null && ch.carriedBy.team == ch.team ) {
			var c = ch.carriedBy;
			if( c.holdPartner == ch ) c.holdPartner = null;
			c.partnerTarget = null;
			c.isCombineLeader = false;
			c.combineAura = -1;
			if( c.brain != null ) c.brain.clearCombineInvite();
			ch.carriedBy = null;
			ch.partnerTarget = null;
			ch.isCombineLeader = false;
			ch.combineAura = -1;
			if( ch.brain != null ) ch.brain.clearCombineInvite();
			ch.setState(Aids.IDLE);
		}
	}

	/** 出招态入场物理 (C 在分派点/AnimTick==1 写入 +340/+348) */
	public static function applyStrikeEntry(ch:Fighter, aid:Int) {
		switch( aid ) {
			case Aids.BAKURETSU_KICK:
				ch.velX = 500 * ch.facing;
				ch.velZ = -220;
				ch.gravity = 20;
				ch.airborne = true;
				ch.stateArg0 = 0;
				ch.decX = 0;
				kd.res.SoundBank.playSe("Sliding");
			case Aids.SPIN_ATTACK:
				ch.velX = 450 * ch.facing;
				ch.velZ = -300;
				ch.gravity = 20;
				ch.airborne = true;
				ch.stateArg0 = 0;
				ch.decX = 0;
				kd.res.SoundBank.playSe("Sliding");
			case Aids.BAKUMA_KICK:
				ch.velX = 350 * ch.facing;
				ch.velZ = -420;
				ch.gravity = 30;
				ch.airborne = true;
				kd.res.SoundBank.playSe("Special02");
			case Aids.TENSATSU_PUNCH:
				ch.bufX = 0; ch.bufY = 0; ch.velY = 0; ch.decX = 0;
				ch.velX = 50 * ch.facing - (ch.facing == 0 ? 50 : 0);
				ch.velZ = -280;
				ch.gravity = 30;
				ch.airborne = true;
				ch.projAtk = Std.int(ch.punchVal() * 1.5 + ch.punchVal() * ch.jmpVal() / 200);
				ch.specialOverlay = false;
				kd.res.SoundBank.playSe("Special03");
				if( ch.bossType == 2 || ch.bossType == 3 ) {
					ch.velZ = -500;
					ch.velX *= 4;
					ch.decX = -Std.int(ch.velX / 16);
					ch.specialOverlay = true;
					ch.addKi(5);
				}
			case Aids.BOMB_PUNCH:
				ch.velX = 460 * ch.facing;
				ch.velZ = -350;
				ch.gravity = 30;
				ch.airborne = true;
				kd.res.SoundBank.playSe("Special02");
			case Aids.DOUBLE_CHOP:
				ch.airborne = true;
				kd.res.SoundBank.playSe("Special02");
			case Aids.BRAIN_CHOP:
				ch.airborne = true;
				kd.res.SoundBank.playSe("Special02");
			case Aids.JUMP_GUILLOTINE, Aids.JUMP_ELBOW:
				ch.airborne = true;
			case Aids.AIR_VOLLEY:
				ch.velZ = -100;
				ch.gravity = 10;
				ch.airborne = true;
			case Aids.HEADBUTT:
				ch.velX = ch.bufX != 0 ? ch.bufX : (300 * ch.facing);
				ch.velZ = 0;
				ch.gravity = 0;
				ch.airborne = false;
			case Aids.HUMAN_TORPEDO:
				ch.velX = 150 * ch.facing;
				ch.velZ = -340;
				ch.gravity = 30;
				ch.airborne = true;
			case Aids.SELF_TORPEDO:
				ch.velX = 400 * ch.facing;
				ch.velZ = 100;
				ch.gravity = 10;
				ch.airborne = true;
			case Aids.YAMADA_FLASH:
				kd.res.SoundBank.playSe("Special14");
				if( ch.battle != null ) ch.battle.yamadaWave(ch, 0);
			case Aids.YAMADA_STRIKE:
				kd.res.SoundBank.playSe("Special15");
				if( ch.battle != null ) ch.battle.yamadaWave(ch, 1);
			case Aids.TELEPORT:
				ch.velX = 0; ch.velY = 0; ch.velZ = 0; ch.gravity = 0;
				ch.airborne = false;
				kd.res.SoundBank.playSe("Teleport");
			case Aids.DASH_GRAB:
				ch.airborne = false;
			case Aids.CHARGE_PUNCH_CHARGE:
				ch.velX = 0; ch.velY = 0; ch.decX = 0; ch.decY = 0;
				kd.res.SoundBank.playSe("Special06");
			case Aids.AURA_PUNCH_CHARGE:
				ch.velX = 0; ch.velY = 0; ch.decX = 0; ch.decY = 0;
				kd.res.SoundBank.playSe("Special05");
			case Aids.POUND_KICK, Aids.POUND_PUNCH, Aids.MOUNT_JUMP:
				ch.velX = 0; ch.velY = 0; ch.decX = 0; ch.decY = 0;
				ch.velZ = -420;
				ch.gravity = 30;
				ch.airborne = true;
				ch.stateArg0 = 0;
				kd.res.SoundBank.playSe("Jump");
			case Aids.HIGH_SPIN_KICK:
				ch.velZ -= 700;
				ch.gravity = 70;
				ch.airborne = true;
				ch.stateArg0 = 0;
				kd.res.SoundBank.playSe("Sliding");
			case Aids.TORNADO_ATTACK:
				ch.velZ = -400;
				ch.gravity = 20;
				ch.airborne = true;
				ch.stateArg0 = 0;
			case Aids.RUN_RUSH:
				kd.res.SoundBank.playSe("Special08");
			case Aids.UPDOWN_KICK:
				kd.res.SoundBank.playSe("Special16");
			case Aids.AIR_KICK, Aids.AIR_PUNCH, Aids.AIR_KICK_DASH, Aids.AIR_PUNCH_DASH:
				ch.airborne = true;
			case Aids.RUN_KICK:
				kd.res.SoundBank.playSe(ch.type == 3 ? "Karaburi" : "Sliding");
				if( ch.type == 3 ) {
					ch.velZ = -400;
					ch.gravity = 30;
					ch.airborne = true;
					ch.decX = 0;
					ch.decY = 0;
					++ch.airJumpCt;
					ch.stateArg2 = (ch.airJumpCt <= 1 && ch.hasSkill(0x86)) ? 1 : 0;
				}
			case Aids.RUN_ROLL_CRASH: {
				var vz = -500 - ch.stateArg0;
				var vx2 = ch.velX < 0 ? -2 * ch.velX : 2 * ch.velX;
				if( vx2 < -vz ) vz = -vx2;
				ch.velZ = vz;
				ch.gravity = 30;
				ch.decX = 0;
				ch.airborne = true;
				if( ch.battle != null ) ch.battle.clearHitMarks(ch);
			}
			case Aids.RYUBI_KICK:
				ch.velX = 0;
				ch.velY = 0;
				ch.decX = 0;
				ch.decY = 0;
				ch.velZ = -100;
				ch.gravity = 5;
				ch.airborne = true;
				kd.res.SoundBank.playSe("Special01");
			case Aids.COMBINE_WAIT:
				ch.velX = ch.velY = ch.velZ = 0;
				ch.decX = ch.decY = 0;
				ch.airborne = false;
				if( ch.isCombineLeader ) {
					ch.combineAura = 0;
					ch.combineAuraDir = 1;
					ch.combineAuraStep = 15 + 5 * Std.int(ch.combineCount / 3);
				}
			case Aids.COMBINE_FLY:
				ch.velX = ch.velY = ch.velZ = 0;
				ch.decX = ch.decY = 0;
				ch.bufX = ch.bufY = 0;
				ch.velZ = 400;
				ch.gravity = 0;
				ch.airborne = true;
				ch.stateArg0 = -1;
				ch.combineCount++;
				ch.noGuard = true;
				if( ch.battle != null ) ch.battle.clearHitMarks(ch);
				var tgt = ch.battle != null ? ch.battle.pickCombineTarget(ch) : null;
				ch.combineTarget = tgt;
				if( tgt != null ) tgt.combineTargetMark = true;
			case Aids.COMBINE_ATTACK:
				ch.velX = ch.velY = ch.velZ = 0;
				ch.decX = ch.decY = 0;
				ch.airborne = false;
				ch.invuln = 300;
				ch.invulnBlink = false;
				ch.combineHidden = false;
				ch.stateArg0 = 0;
				ch.combineCount++;
				if( ch.isCombineLeader ) kd.res.SoundBank.playSe("Sliding");
				ch.wx += 700 * ch.facing;
		}
	}

	/** 抓握方位置同步 (sub_4126CE 16823-16849 三轴强制) */
	public static function syncHeld(ch:Fighter, st:kd.stage.StageMap) {
		if( ch.heldBy == null ) return;
		if( ch.actionId == Aids.VICTIM_SCREW || ch.actionId == Aids.VICTIM_FACE_GRAB ) return; // 110/116 自管位移
		var h = ch.heldBy;
		ch.dispX = h.dispX;
		var fdir = h.facing > 0 ? 1 : -1;
		if( ch.actionId == Aids.HELD_AIR && h.bossType == 1 ) return;
		if( ch.actionId == Aids.HELD_FRONT2 || ch.actionId == Aids.HELD_BACK2 ) {
			ch.conMask = 0; ch.conX = ch.conY = ch.conZ = 0;
			var tx = h.wx + fdir * 1600;
			if( tx != ch.wx ) ch.moveAxisX(st, tx - ch.wx);
			if( ch.actionId == Aids.HELD_BACK2 ) ch.facing = fdir;
			if( ch.wy != h.wy ) ch.moveAxisY(st, h.wy - ch.wy);
			ch.wz = h.wz;
			ch.velX = ch.velY = ch.velZ = 0;
			ch.bufX = ch.bufY = 0;
			ch.decX = ch.decY = 0;
			return;
		}
		if( ch.conMask != 0 ) {
			var flip = h.facing < 0 ? 1 : -1;
			if( (ch.conMask & 1) != 0 ) {
				var tx = h.wx + flip * ch.conX * 100;
				if( tx != ch.wx ) ch.moveAxisX(st, tx - ch.wx);
			}
			if( (ch.conMask & 2) != 0 ) {
				var ty = h.wy + ch.conY * 100;
				if( ty != ch.wy ) ch.moveAxisY(st, ty - ch.wy);
			}
			if( (ch.conMask & 4) != 0 ) {
				ch.wz = h.wz + ch.conZ * 100;
				ch.velZ = 0; ch.gravity = 0;
			}
			ch.velX = ch.velY = 0;
			ch.bufX = ch.bufY = 0;
			ch.decX = ch.decY = 0;
			return;
		}
		if( ch.actionId == Aids.HELD_GROUND && ch.stateArg2 != 0 ) return;
		var tx2:Int;
		if( ch.actionId == Aids.HELD_GROUND ) {
			tx2 = h.wx - fdir * 1600;
			ch.facing = fdir;
		} else {
			tx2 = h.wx + fdir * 1600;
			if( ch.actionId == Aids.HELD_AIR || (ch.actionId == Aids.HELD_FRONT2 && h.bossType == 1) ) ch.facing = -fdir;
		}
		if( tx2 != ch.wx ) ch.moveAxisX(st, tx2 - ch.wx);
		if( ch.wy != h.wy ) ch.moveAxisY(st, h.wy - ch.wy);
		ch.wz = h.wz;
		ch.airborne = false;
		ch.velX = ch.velY = ch.velZ = 0;
		ch.bufX = ch.bufY = 0;
	}
}
