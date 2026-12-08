package kd.fighter;

/**
 * 角色受击结算、防御破防、伤害地板结算与 KO/复活状态流转（从 Fighter.hx 拆出）。
 */
class FighterDamage {

	/** damageType(1..10) → 受击 AID (sub_42455B:24166-24200): 1→38 2→17 3→22 4→23 5→18 6→24 7→20 8→25 9→21 10→19 */
	static final FLOOR_AID:Array<Int> = [Aids.S38, Aids.SPIN_DOWN, Aids.ROLL3, Aids.ROLL4, Aids.FALL,
		Aids.ROLL5, Aids.ROLL1, Aids.ROLL6, Aids.ROLL2, Aids.BLOWBACK];

	public static function hurtFromStage(ch:Fighter, dmg:Int, type:Int, dir:Int) {
		if( ch.gone() ) return;
		ch.hitThisTick = true;
		if( ch.armorHits > 0 || ch.armorDamage > 0 ) {
			ch.armorHits--;
			ch.armorDamage -= dmg;
			if( ch.armorHits <= 0 || ch.armorDamage <= 0 ) {
				ch.armorHits = 0;
				ch.armorDamage = 0;
			}
			if( dmg > 0 ) {
				ch.hp -= dmg;
				ch.recordDamage(dmg);
				if( ch.hp <= 0 ) { ch.hp = 0; ko(ch); }
				if( ch.battle != null ) ch.battle.onHurt(ch);
			}
			ch.hitStop = 7;
			ch.hitSlide = true;
			return;
		}
		if( ch.holding != null && ch.holding.heldBy == ch ) {
			var v = ch.holding;
			v.heldBy = null;
			v.conMask = 0; // 受击脱持: 清受害侧 dragTo 约束残留
			ch.holding = null;
			v.setStateHard(Aids.HOLD_WAIT);
		}
		if( ch.heldBy != null && ch.heldBy.holding == ch ) {
			var h = ch.heldBy;
			h.holding = null;
			ch.heldBy = null;
			ch.conMask = 0; // 自身被持受击脱链: 清自身约束残留
			h.setStateHard(Aids.IDLE_WINK);
		}
		ch.detachCarry(true);
		if( ch.actionId == Aids.COMBINE_WAIT || ch.actionId == Aids.COMBINE_ATTACK
			|| ch.actionId == Aids.COMBINE_FLY || ch.partnerTarget != null || ch.combineTarget != null ) {
			ch.abortCombine();
		}
		var lethal = false;
		if( dmg > 0 ) {
			ch.addKi(Std.int(dmg / 5) + 1);
			ch.hp -= dmg;
			ch.recordDamage(dmg); // 地形伤害无攻击方 (C a3=0 → 仅受害方 -d)
			ch.comboMeter += dmg >= 3 ? dmg : 3;
			if( ch.comboTimer == 0 ) ch.comboTimer = 180;
			var raTmp = reactionStateOf(ch, type);
			if( raTmp >= Aids.S33 && raTmp <= Aids.S40 && dmg > ch.maxHitDamage ) ch.maxHitDamage = dmg;
			lethal = ch.hp <= 0;
			if( lethal ) ch.hp = 0;
		}
		ch.getupTimer = 0;
		ch.getupArmed = 1;
		ch.frameOverride = -1;
		if( ch.holdWeapon && ch.battle != null ) ch.battle.dropWeapon(ch);
		var ra = reactionStateOf(ch, type);
		var skipSe = (ra >= Aids.SPIN_DOWN && ra <= Aids.ROLL6) || ra == Aids.S38;
		if( !skipSe ) kd.res.SoundBank.playSe(type == 1 ? "Hit02" : "Hit01");
		reactTo(ch, ra, type, dir, true);
		ch.airborne = true;
		if( lethal ) ko(ch);
		if( dmg > 0 && ch.battle != null ) ch.battle.onHurt(ch);
	}

	public static function scriptDamage(ch:Fighter, dmg:Int, from:Fighter, ?se:String) {
		ch.addKi(Std.int(dmg / 5) + 1);
		if( from != null && from != ch ) from.addKi(Std.int(dmg / 5) + 1);
		ch.hp -= dmg;
		ch.recordDamage(dmg, from);
		if( dmg > ch.maxHitDamage ) ch.maxHitDamage = dmg;
		ch.getupArmed = 1; // 受击时确保武装倒地装填器 (sub_409273 12766-12782)
		if( se != null ) kd.res.SoundBank.playSe(se);
		if( ch.hp <= 0 ) { ch.hp = 0; ko(ch); } // 只钳 0 不写状态 (16536-16554); 死亡前置按 AID 路由
		if( ch.battle != null ) ch.battle.onHurt(ch);
	}

	public static function hurt(ch:Fighter, dmg:Int, from:Fighter, type:Int) {
		if( ch.invuln > 0 || ch.gone() ) return;
		ch.hitThisTick = true; // +268 本 tick 被击 (L12097; 交换时攻方调用保滑动用)
		// 攻方 +255==0 (不可防御: 88 同伴弹/96 爆气) → 跳过防御块直落受击分派 (a3+20, L40639)
		if( ch.actionId == Aids.GUARD && (from == null || !from.noGuard) ) {
			var gdir = from != null ? (ch.wx >= from.wx ? 1 : -1) : -1;
			var cancel168 = ch.hasSkill(0x1A) && !ch.airborne && ch.animTick < 8
				&& from != null && from.actionId != 168;
			var breaking = false;
			if( !cancel168 && ch.guardHits != 255 ) {
				ch.guardHits++;
				var threshold = Std.int(ch.defVal() / 8) + 5 + (ch.hasSkill(0xA) ? 5 : 0);
				if( ch.guardHits > threshold ) {
					breaking = true;
					ch.hitStop = 6;
					ch.hitSlide = true;
				}
			}
			if( breaking ) {
				ch.guardHits = 0;
				hurtFull(ch, dmg, from, type);
				return;
			}
			kd.res.SoundBank.playSe("Guard01");
			ch.animTick = 8;
			var heavy = type == 1 || type == 3 || type == 5;
			if( ch.airborne ) {
				ch.velX = Std.int(ch.velX / 2) + 50 * gdir * (heavy ? 2 : 1);
				ch.velZ = -60;
			} else {
				ch.velX = 100 * gdir * (heavy ? 3 : 1);
				ch.decX = -Std.int(ch.velX / 5);
			}
			if( !ch.hasSkill(0xA) && !ch.hasSkill(0x1A) ) {
				var chip = Std.int(dmg / 4);
				if( chip < 1 ) chip = 1;
				ch.hp -= chip;
			}
			if( cancel168 ) { ch.setState(168); return; }
			if( kd.core.Config.hitStop ) {
				ch.hitStop = 6;
				ch.hitSlide = true;
			}
			if( ch.hp <= 0 ) ko(ch);
			return;
		}
		hurtFull(ch, dmg, from, type);
	}

	public static function hurtFull(ch:Fighter, dmg:Int, from:Fighter, type:Int, ?se:String) {
		// 气条 (sub_41261C L16543/16547): 受伤时攻守双方 +dmg/5+1
		ch.addKi(Std.int(dmg / 5) + 1);
		if( from != null && from != ch ) from.addKi(Std.int(dmg / 5) + 1);
		// 霸体 (+558/+560, 12000-12008): hitType 12 穿透霸体
		if( (ch.armorHits > 0 || ch.armorDamage > 0) && type != 12 ) {
			ch.armorHits--;
			ch.armorDamage -= dmg;
			if( ch.armorHits <= 0 || ch.armorDamage <= 0 ) {
				ch.armorHits = 0;
				ch.armorDamage = 0;
			}
			ch.hp -= dmg;
			ch.recordDamage(dmg, from);
			if( ch.hp <= 0 ) { ch.hp = 0; ko(ch); return; }
			ch.hitStop = ch.bossType == 1 ? (type == -1 ? 7 : 11) : 7;
			ch.hitSlide = true;
			if( ch.battle != null ) ch.battle.onHurt(ch);
			return;
		}
		// 持人链受击释放 (12100-12106/12373-12379)
		if( ch.holding != null && ch.holding.heldBy == ch ) {
			var v = ch.holding;
			v.heldBy = null;
			v.conMask = 0;
			ch.holding = null;
			v.setStateHard(Aids.HOLD_WAIT);
		}
		if( ch.heldBy != null && ch.heldBy.holding == ch && from != ch.heldBy ) {
			var h = ch.heldBy;
			h.holding = null;
			ch.heldBy = null;
			ch.conMask = 0;
			h.setStateHard(Aids.IDLE_WINK);
		}
		// 举人者/被举者被击与合体被打断时双向解绑清理
		ch.detachCarry(true);
		if( ch.actionId == Aids.COMBINE_WAIT || ch.actionId == Aids.COMBINE_ATTACK
			|| ch.actionId == Aids.COMBINE_FLY || ch.partnerTarget != null || ch.combineTarget != null ) {
			ch.abortCombine();
		}
		ch.hp -= dmg;
		ch.recordDamage(dmg, from);
		ch.guardHits = 0;
		// 连击计量 (12085-12095)
		ch.comboMeter += dmg >= 3 ? dmg : 3;
		if( ch.comboTimer == 0 ) ch.comboTimer = 180;
		var ra = reactionStateOf(ch, type);
		if( ra >= Aids.S33 && ra <= Aids.S40 && dmg > ch.maxHitDamage ) ch.maxHitDamage = dmg;
		// 受方结算音 (12340-12358)
		var hitSe = se != null ? se
			: (from != null && from.hitFx >= 0 ? kd.res.SoundBank.seName(from.hitFx)
				: (type == 1 ? "Hit02" : "Hit01"));
		if( hitSe != null ) kd.res.SoundBank.playSe(hitSe);
		var lethal = ch.hp <= 0;
		if( lethal ) ch.hp = 0;
		// +474 命中停顿 (12589-12629)
		if( ch.bossType == 1 ) {
			ch.hitStop = type == -1 ? 7 : 11;
			ch.hitSlide = true;
		} else if( from.bossType == 1 ) {
			ch.hitStop = 7;
			ch.hitSlide = true;
		} else if( kd.core.Config.hitStop && type != -1 ) {
			ch.hitStop = 6;
			ch.hitSlide = true;
		}
		var dir = ch.wx >= from.wx ? 1 : -1;
		if( from != null && from.actionId == Aids.CONVULSE && ch.facing == from.facing ) {
			dir = from.facing;
		}
		// 掉武器 (12324-12325)
		if( ch.holdWeapon && ra != Aids.KNOCKBACK_L && ch.battle != null ) ch.battle.dropWeapon(ch);
		// 山田之术悬浮武器受击释放 (L12326-12328)
		if( ch.actionId == Aids.YAMADA_FLASH && ch.battle != null ) ch.battle.yamadaWave(ch, 2);
		var wasDown = ch.actionId >= Aids.HELD_FRONT && ch.actionId <= Aids.HELD_SIDE2;
		reactTo(ch, ra, type, dir, false, from != null ? from.hitGrade : 0);
		// 倒地追打加时 (12277-12292)
		if( wasDown && from != null ) {
			if( from.actionId == Aids.POUND_KICK || from.actionId == Aids.POUND_PUNCH ) ch.lieExtend(18);
			else if( from.actionId == 148 ) ch.lieExtend(8);
		}
		if( lethal ) ko(ch);
		if( ch.battle != null ) ch.battle.onHurt(ch);
	}

	/**
	 * 受害者状态分派 (sub_407756 12145-12238): 击飞类型 a3+4 = 攻方 +248。
	 */
	public static function reactionStateOf(ch:Fighter, type:Int):Int {
		switch( type ) {
			case 1: return Aids.LAUNCH_HEAVY;
			case 2: return Aids.LAUNCH_L;
			case 3: return Aids.LAUNCH_ARC;
			case 4: return Aids.SPIN_DOWN;
			case 5: return Aids.LAUNCH;
			case 6: return Aids.FALL;
			case 7: return Aids.BLOWBACK;
			case 8: return Aids.ROLL1;
			case 9: return Aids.ROLL2;
			case 10: return Aids.ROLL3;
			case 11: return Aids.S39;
			case 12: return Aids.S30;
			case 13: return Aids.S33;
			case 14: return Aids.ROLL4;
			case 15: return Aids.ROLL1;
			case 16: return Aids.ROLL2;
			case 17: return Aids.S40;
			default:
				if( ch.comboMeter > 30 ) return Aids.LAUNCH_ARC;
				if( ch.airborne ) return ch.comboMeter <= 20 ? Aids.BLOWBACK_START : Aids.LAUNCH_L;
				if( ch.comboMeter > 26 || ch.actionId == Aids.CONVULSE || ch.actionId == Aids.CONVULSE2 ) return Aids.LAUNCH_L;
				if( ch.actionId == Aids.HIT_BEND ) return Aids.HIT_BEND;
				return ch.comboMeter <= 12 ? Aids.KNOCKBACK_L : Aids.HIT_BEND;
		}
	}

	/**
	 * 受害状态应用 (12239-12321)
	 */
	public static function reactTo(ch:Fighter, aid:Int, type:Int, dir:Int, forceState = false, attGrade:Int = 0) {
		if( !forceState ) {
			switch( ch.actionId ) {
				case 55, 61, 78, 79, 136, 137, 138:
					if( type != 12 ) return;
				default:
			}
		} else if( ch.gone() || ch.dead || ch.actionId == Aids.DEAD_GONE ) {
			return;
		}
		ch.frameOverride = -1;
		if( !forceState && attGrade != 3 ) {
			if( ch.actionId == Aids.HELD_FRONT || ch.actionId == Aids.HELD_BEHIND ) aid = Aids.HELD_BEHIND;
			else if( ch.actionId == Aids.HELD_SIDE || ch.actionId == Aids.HELD_SIDE2 ) aid = Aids.HELD_SIDE2;
		}
		if( !forceState && ch.actionId > 31 && ch.actionId < 43 &&
			((attGrade == 0 && ch.actionId >= aid) || (attGrade == 1 && ch.actionId > aid) || attGrade == 3) ) return;
		if( aid == Aids.S30 ) { // 类型 12 表里反转: 受害朝向与击退方向同时取反 (12181-12183)
			ch.facing = -ch.facing;
			dir = -dir;
		}
		var dir01 = dir > 0 ? 1 : 0;
		ch.stateArg0 = (aid == Aids.LAUNCH_HEAVY || aid == Aids.S40) ? 0 : dir01;
		ch.velX = 0; ch.decX = 0; ch.velZ = 0; ch.velY = 0; ch.decY = 0;
		switch( aid ) {
			case Aids.KNOCKBACK_L:
				ch.velX = dir01 == 1 ? 100 : -100;
				ch.decX = -Std.int(ch.velX / 5);
				ch.gravity = 0;
			case Aids.HIT_BEND:
				ch.gravity = 0;
			case Aids.BLOWBACK_START:
				ch.velX = dir01 == 1 ? 100 : -100;
				ch.velZ = -180;
				ch.gravity = 30;
				ch.airborne = true;
			case Aids.SPIN_DOWN, Aids.FALL, Aids.BLOWBACK, Aids.ROLL1, Aids.ROLL2, Aids.ROLL3, Aids.ROLL4, Aids.ROLL5, Aids.ROLL6:
				ch.velX = (aid == Aids.BLOWBACK ? 100 : 300) * dir;
				ch.velZ = aid == Aids.BLOWBACK ? -800 : -550;
				ch.gravity = 30;
				ch.airborne = true;
			case Aids.S30:
				ch.velX = 400 * dir;
				ch.velZ = -150;
				ch.gravity = 30;
				ch.airborne = true;
			case Aids.S33:
				ch.velX = 200 * dir;
				ch.velZ = -250;
				ch.gravity = 40;
				ch.airborne = true;
			case Aids.LAUNCH_L:
				ch.velX = dir01 == 1 ? 200 : -200;
				ch.velZ = -500;
				ch.gravity = 40;
				ch.airborne = true;
			case Aids.LAUNCH:
				ch.velX = dir01 == 1 ? 100 : -100;
				ch.velZ = -700;
				ch.gravity = 30;
				ch.airborne = true;
			case Aids.LAUNCH_ARC:
				ch.velX = 400 * dir;
				ch.velZ = -300;
				ch.gravity = 30;
				ch.airborne = true;
			case Aids.LAUNCH_HEAVY:
				ch.velX = 400 * dir;
				ch.velZ = -620;
				ch.gravity = 40;
				ch.airborne = true;
			case Aids.S39:
				ch.airborne = true;
			case Aids.S40:
				ch.gravity = 0;
				ch.airborne = true;
			default:
		}
		if( ch.subActionId == aid && ch.actionId == aid ) ch.animTick = 0;
		if( forceState ) ch.setStateHard(aid); else ch.setState(aid);
	}

	/**
	 * 伤害地面结算 (sub_42455B:24014-24230)
	 */
	public static function applyDamageFloor(ch:Fighter, def:kd.parsers.Types.DamageFloorEntry):Bool {
		if( ch.invuln > 0 || ch.actionId == Aids.READY || kd.core.Battle.inputLock || ch.gone() || ch.damageCooldown > 0 ) return false;
		ch.damageCooldown = 2;
		var dmg = (ch.battle != null ? ch.battle.terrainDamage : kd.core.Config.terrainDamage) ? def.damageBase : 0;
		if( dmg > 0 ) {
			ch.hp -= dmg;
			ch.recordDamage(dmg);
			if( ch.hp <= 0 ) {
				ch.hp = 0;
				ko(ch);
			}
		}
		var dirC = 1;
		if( ch.battle != null && ch.battle.map != null ) {
			dirC = Std.int(ch.wx / 100) * 2 < ch.battle.map.stageW ? 1 : -1;
		}
		var aid = 0;
		if( def.damageType > 0 ) {
			aid = def.damageType <= 10 ? FLOOR_AID[def.damageType - 1] : Aids.S38;
			if( ch.holdWeapon && ch.battle != null ) ch.battle.dropWeapon(ch);
			if( ch.holding != null ) ch.dropHeld();
			if( ch.heldBy != null ) {
				ch.heldBy.holding = null;
				ch.heldBy = null;
				ch.conMask = 0;
			}
			ch.detachCarry(true);
			if( ch.actionId == Aids.COMBINE_WAIT || ch.actionId == Aids.COMBINE_ATTACK
				|| ch.actionId == Aids.COMBINE_FLY || ch.partnerTarget != null || ch.combineTarget != null ) {
				ch.abortCombine();
			}
			ch.holdPending = null;
			ch.getupTimer = 0;
			ch.getupArmed = 1;
			ch.frameOverride = -1;
			reactTo(ch, aid, 0, dirC, true);
		}
		var vals = [def.vx, def.vy, def.vh, def.gx, def.gy, def.gh];
		for( i in 0...6 ) {
			var m = def.modes != null && i < def.modes.length ? def.modes[i] : 0;
			var op = m % 10;
			var dir = Std.int(m / 10);
			if( op == 0 || dir == 0 ) continue;
			var sign = 1;
			switch( dir ) {
				case 2:
					if( i == 0 ) sign = dirC;
					else if( i == 1 && ch.battle != null && ch.battle.map != null )
						sign = Std.int(ch.wy / 100) * 2 < ch.battle.map.depthPx() ? 1 : -1;
				case 3: sign = ch.facing > 0 ? 1 : -1;
				case 4:
					var cur = i == 0 ? ch.velX : i == 1 ? ch.velY : i == 2 ? ch.velZ : i == 3 ? ch.decX : i == 4 ? ch.decY : ch.gravity;
					sign = cur < 0 ? -1 : 1;
				default:
			}
			var v = sign * vals[i];
			switch( i ) {
				case 0: ch.velX = op == 1 ? v : op == 2 ? ch.velX + v : Std.int(ch.velX * v / 100);
				case 1: ch.velY = op == 1 ? v : op == 2 ? ch.velY + v : Std.int(ch.velY * v / 100);
				case 2: ch.velZ = op == 1 ? v : op == 2 ? ch.velZ + v : Std.int(ch.velZ * v / 100);
				case 3: ch.decX = op == 1 ? v : op == 2 ? ch.decX + v : Std.int(ch.decX * v / 100);
				case 4: ch.decY = op == 1 ? v : op == 2 ? ch.decY + v : Std.int(ch.decY * v / 100);
				default: ch.gravity = op == 1 ? v : op == 2 ? ch.gravity + v : Std.int(ch.gravity * v / 100);
			}
		}
		if( def.maxVx != 0 && Math.abs(ch.velX) > def.maxVx ) ch.velX = ch.velX > 0 ? def.maxVx : -def.maxVx;
		if( def.maxVy != 0 && Math.abs(ch.velY) > def.maxVy ) ch.velY = ch.velY > 0 ? def.maxVy : -def.maxVy;
		if( def.damageType > 0 ) {
			ch.airborne = true;
			if( def.seType == 1 ) {
				var sd = (ch.battle != null && ch.battle.stage != null) ? ch.battle.stage.objData : null;
				if( sd != null && sd.sounds != null ) {
					for( snd in sd.sounds ) if( snd.id == def.seNo ) { kd.res.SoundBank.playSe(snd.path); break; }
				}
			} else if( def.seType == 0 ) {
				kd.res.SoundBank.playSe(seNameFor(def.seNo));
			}
			ch.battle.onHurt(ch);
		}
		if( (def.flags & 0xC) != 0 && ch.battle != null && ch.battle.map != null ) {
			var strip = ch.battle.map.consumeSparkStrip(Std.int(ch.wx / 100), Std.int(ch.wy / 100));
			if( strip != null ) {
				ch.battle.startFloorFlash();
				if( ch.battle.stage != null && ch.battle.stage.vm != null )
					ch.battle.stage.vm.hideType1InStrip(strip.left, strip.right, strip.ty, ch.battle.map.anchorY());
			}
		}
		return true;
	}

	public static function seNameFor(seNo:Int):String {
		if( seNo >= 0 && seNo < Fighter.SE_TABLE.length ) return Fighter.SE_TABLE[seNo];
		return "Hit01";
	}

	/** 撞入阻挡格 (17228-17239): 该格伤害线触发掩码 bit1 → 结算 (电网围栏) */
	public static function bumpFloor(ch:Fighter, st:kd.stage.StageMap, xPx:Int, yPx = -1) {
		if( st == null || ch.damageCooldown > 0 ) return;
		var def = st.damageFloorAt(xPx, yPx >= 0 ? yPx : Std.int(ch.wy / 100));
		if( def != null && (def.flags & 2) != 0 ) applyDamageFloor(ch, def);
	}

	public static function ko(ch:Fighter) {
		ch.hp = 0;
		if( ch.koDone ) return;
		ch.koDone = true;
		ch.koTick = 0;
		ch.dropHeld();
		ch.detachCarry(true);
		if( ch.mountTarget != null ) ch.mountTarget = null;
		ch.abortCombine();
		if( ch.heldBy != null ) {
			ch.heldBy.holding = null;
			ch.heldBy = null;
			ch.conMask = 0;
		}
		if( ch.battle != null ) ch.battle.notifyKo(ch);
	}

	public static function revive(ch:Fighter, hp_:Int) {
		ch.dead = false;
		ch.koDone = false;
		ch.rankMarker = 0;
		ch.dashFlag = false;
		ch.runTimer = 0;
		ch.jumpType = 0;
		ch.hp = hp_;
		ch.koTick = 0;
		ch.airborne = false;
		ch.getupArmed = 1;
		ch.maxHitDamage = 0;
		ch.getupTimer = 0;
		ch.counterStock = 1;
		if( ch.brain != null ) ch.brain.clearCombineInvite();
		ch.isCombineLeader = false;
		ch.combineHidden = false;
		if( ch.combineTarget != null ) ch.combineTarget.combineTargetMark = false;
		ch.combineTarget = null;
		if( ch.carriedBy != null ) {
			if( ch.carriedBy.holdPartner == ch ) ch.carriedBy.holdPartner = null;
			ch.carriedBy = null;
		}
		ch.resetMotion();
		ch.hitStop = 0;
		ch.invuln = 121;
		ch.invulnBlink = false;
		ch.setStateHard(Aids.SPAWN_WAIT);
	}
}
