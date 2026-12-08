package kd.fighter;

/**
 * 角色帧索引解析、攻击/受击判定盒计算与图库切换（从 Fighter.hx 拆出）。
 */
class FighterAnim {

	/** 在状态机更新后调用, 计算实际渲染帧号 (animTick 1-based, 与原版帧索引器同语义) */
	public static function resolveFrame(ch:Fighter):Int {
		var aid = ch.actionId;
		var tick = ch.animTick;

		// 1 入场/复活待机 (16302-16322): +212=0, 帧 tick/8%3>1?70:3 (与 0 态普通支同表)
		if( aid == Aids.SPAWN_WAIT ) {
			ch.frameId = (Std.int(tick / 8) % 3 > 1) ? 70 : 3;
			ch.specialOverlay = false;
			return ch.frameId;
		}
		// 开战准备特化 (sub_408F50 16325-16375)
		if( aid == Aids.READY ) {
			if( ch.holdWeapon ) {
				ch.frameId = (Std.int(tick / 8) % 3 > 1) ? 156 : 0;
				ch.specialOverlay = false;
				return ch.frameId;
			}
			if( ch.bossType == 2 ) { // Double Dragon 1 (BO==2)
				ch.frameId = (Std.int(tick / 8) % 3 > 1) ? 117 : 116;
				ch.specialOverlay = true;
				return ch.frameId;
			}
			if( ch.bossType == 3 || ch.bossType == 4 ) { // Double Dragon 2 (BO==3/4)
				ch.frameId = (Std.int(tick / 8) % 3 > 1) ? 119 : 118;
				ch.specialOverlay = true;
				return ch.frameId;
			}
			if( ch.bossType == 1 ) { // Misuzu
				ch.frameId = 0;
				ch.specialOverlay = false;
				return ch.frameId;
			}
		}

		// 持械帧基址 (sub_4097FE case3/6 13116-13257): 重型{3,8,9,10,13}→135, WP12→215, 轻型沿用空手
		var heldDelta = 0;
		if( ch.holdWeapon && ch.heldWeapon != null && (aid == Aids.IDLE || aid == Aids.WALK) )
			heldDelta = kd.core.WeaponEnt.isHeavy(ch.heldWeapon.wtype) ? 135 : (ch.heldWeapon.wtype == 12 ? 215 : 0);

		// 持械帧覆盖全景 (2026-09 全 case 核实)
		if( ch.holdWeapon && ch.heldWeapon != null ) {
			var wpHeavy = kd.core.WeaponEnt.isHeavy(ch.heldWeapon.wtype);
			var wpBall = ch.heldWeapon.wtype == 12;
			var airAid = aid == Aids.TAKEOFF || aid == Aids.DASH || (aid == Aids.RUN && ch.airborne);
			var fallAid = aid == Aids.GRAB1 || aid == Aids.GRAB2; // 50/51 下落
			var th = fallAid && !airAid ? 6 : 8;
			if( aid == Aids.IDLE_WINK || aid == Aids.IDLE_LOOK ) {
				ch.frameId = wpHeavy ? 135 : (wpBall ? 215 : 0); // case4/5: 轻型强制 0 (13174-13177), 空手才走 4/5
				return ch.frameId;
			}
			if( wpHeavy && (airAid || fallAid) ) {
				ch.frameId = tick < th ? 6 : 139;
				return ch.frameId;
			}
			if( wpBall && (airAid || fallAid) ) {
				ch.frameId = tick < th ? 222 : 221;
				return ch.frameId;
			}
			if( wpHeavy && aid == Aids.RUN && !ch.airborne ) {
				ch.frameId = 3 * (Std.int(tick / 5) % 2) + 135;
				return ch.frameId;
			}
			if( wpBall && aid == Aids.RUN && !ch.airborne ) {
				ch.frameId = Std.int(tick / 5) % 3 + 218;
				return ch.frameId;
			}
			if( wpBall && (aid == Aids.PICKUP_ITEM || aid == Aids.PICKUP_WEAPON) ) {
				ch.frameId = 222; // case27/28 持球蹲下帧 (13417-13420)
				return ch.frameId;
			}
			if( aid == Aids.LAND ) {
				ch.frameId = wpBall ? 215 : 0; // case11 急停: 重型/轻型 0, 球 215 (13499-13507)
				return ch.frameId;
			}
		}

		// 132/133/139 空中下踢/跳砸/跳踩 (sub_426990 case 0x84/0x85/0x8B 27362-27435)
		if( aid == Aids.POUND_KICK || aid == Aids.POUND_PUNCH || aid == Aids.MOUNT_JUMP ) {
			ch.frameId = ch.velZ >= 0 ? ((aid == Aids.POUND_KICK || aid == Aids.MOUNT_JUMP) ? 55 : 54) : 25;
			return ch.frameId;
		}

		// 特技 0x2B / 43 旋回ジャンプアタック (sub_4097FE L13328-13394 case 8)
		if( aid == Aids.DASH && !ch.holdWeapon && (ch.hasSkill(0x2B) || ch.hasSkill(43)) ) {
			ch.frameId = Std.int(tick / 4) % 4 + 190;
			ch.specialOverlay = false;
			return ch.frameId;
		}

		// 26 緊急回避/前滚受身 (case 0x1A L15815-15846)
		if( aid == Aids.EVADE_ROLL ) {
			var dx = ch.stateArg0; // +436 方向
			var dy = ch.stateArg1; // +440 纵深方向
			var exiting = (tick >= 20 && dy == 0) || (tick >= 12 && dy != 0);
			if( exiting || dx == 0 ) ch.frameId = 24;
			else {
				var ph = Std.int(tick / 4) % 4;
				ch.frameId = ((ch.facing > 0) == (dx > 0)) ? (74 + ph) : (77 - ph);
			}
			return ch.frameId;
		}

		if( aid == Aids.IDLE && ch.overlayFrame > 0 ) {
			ch.frameId = ch.overlayFrame; // 待机叠 +608 躺姿 (L13133)
			return ch.frameId;
		}
		// 77 防御: 空中 F238 / 0xA F68 / 否则 F61 (case 77, §4.1)
		if( aid == Aids.GUARD ) {
			ch.frameId = ch.airborne ? 238 : (ch.hasSkill(0xA) ? 68 : 61);
			return ch.frameId;
		}

		// 无帧状态保留前一帧；受抓侧 (59/60) 变体按攻方流派 +324
		var lookupAid = aid;
		var variant = (aid == Aids.HELD_AIR || aid == Aids.HELD_GROUND) ? ch.stateArg1 : ch.type;
		if( (aid >= 171 && aid <= 173) || aid == 180 || (aid >= 183 && aid <= 186) || (aid >= 189 && aid <= 198) ) {
			lookupAid = Aids.WEAPON_THROW;
			variant = 100 + ch.weaponFrameKey();
		} else if( ch.holdWeapon && ch.heldWeapon != null ) {
			if( aid == Aids.WEAPON_PUNCH || aid == Aids.WEAPON_THROW ) variant = 100 + ch.weaponFrameKey();
			else if( aid == Aids.GRAB_STRIKE || aid == Aids.KICK_RUSH || aid == Aids.MACH_PUNCH ) variant = 100;
		}
		var pk = SeqTable.pick(lookupAid, tick, variant);
		if( pk != null && pk.frame >= 0 ) {
			var f = pk.frame;
			// 151/152 触地反弹帧 (+436==1, KD.exe.c L29716/29746): 触地反弹期间切 F6
			if( (aid == Aids.JUMP_GUILLOTINE || aid == Aids.JUMP_ELBOW) && ch.stateArg0 != 0 ) f = 6;
			// 61 反弹打击事件帧 (+436==1, 14932): 落地置位后 F28 自事件 tick 起持续
			if( aid == Aids.HIT_GUARD && ch.stateArg0 == 1 && tick >= 2 ) f = 28;
			// 受击方向帧组 (sub_4097FE 15085-15224): 朝向(+424)×水平速度(+372) 同号 → F26/F28, 否则 F16/F17
			if( f == 16 || f == 17 ) {
				var consistent = ch.facing > 0 ? ch.velX >= 0 : ch.velX <= 0;
				if( aid == Aids.LAUNCH_L || aid == Aids.LAUNCH || aid == Aids.LAUNCH_ARC || aid == Aids.S39 || aid == Aids.S33 ) {
					if( f == 16 ) f = consistent ? 26 : 16;
				} else if( aid == Aids.LAUNCH_HEAVY && consistent ) {
					f = f == 16 ? 26 : 28;
				}
			}
			ch.frameId = f + heldDelta;
		}
		// 脚本强帧 (骑乘 197-199/53-57 等, C 帧索引器内直写 +204 的等价): 压过 SeqDef
		if( ch.frameOverride >= 0 ) ch.frameId = ch.frameOverride;

		// +288 举人搬运帧覆盖 (sub_4097FE 基帧替换 13116-13300, 绝对帧)
		if( ch.holdPartner != null && ch.frameOverride < 0 ) {
			if( aid == Aids.IDLE || aid == Aids.IDLE_WINK || aid == Aids.IDLE_LOOK ) ch.frameId = 44;
			else if( aid == Aids.WALK ) {
				var wt = tick % 40;
				ch.frameId = wt < 10 ? 46 : (wt < 20 ? 45 : (wt < 30 ? 47 : 45));
			}
			else if( aid == Aids.LAND || aid == Aids.HIT1 || aid == Aids.HIT2 ) ch.frameId = 45;
			else if( aid == Aids.RUN ) ch.frameId = 2 * (Std.int(tick / 10) % 2) + 46;
			else if( aid == Aids.TAKEOFF || aid == Aids.DASH ) ch.frameId = ch.velZ >= 0 ? 53 : 52;
			else if( aid == Aids.GRAB1 || aid == Aids.GRAB2 ) ch.frameId = tick >= 6 ? 53 : 52;
		}

		// 55 被持·背后: 持人者举头顶(56)搬运时 tick/10%2 → F34/F35 交替 (15700-15730)
		if( aid == Aids.HELD_BACK2 && ch.heldBy != null && ch.heldBy.actionId == Aids.HOLD_CARRY )
			ch.frameId = 34 + Std.int(tick / 10) % 2;

		// 库选择 (sub_41C915 优先级 BO → SO → 通用): SO 按 tick 所在段
		ch.specialOverlay = ch.bossType == 0 && ((aid == Aids.VICTORY && ch.victorySO) || ((ch.frameOverride < 0 || (aid == Aids.RUN_KICK && ch.type == 3)) && pk != null && pk.spec > 0));
		if( aid == Aids.COMBINE_ATTACK && ch.animTick > 60 ) ch.specialOverlay = ch.isCombineLeader;
		if( (aid == Aids.JUMP_GUILLOTINE || aid == Aids.JUMP_ELBOW) && ch.stateArg0 != 0 ) ch.specialOverlay = false;

		// 57 TY1 落地后打拳闪光 (L13984)
		if( aid == Aids.GRAB_MOUNT && ch.type == 1 && ch.bossType == 0 && ch.stateArg0 == 1 && tick >= 20 && tick <= 31 && tick % 6 <= 2 ) {
			ch.frameId = 14;
			ch.specialOverlay = true;
		}
		// 57 TY2 携行落地后 (L14055-56)
		if( aid == Aids.GRAB_MOUNT && ch.type == 2 && ch.bossType == 0 && ch.stateArg0 != 0 && tick >= 8 ) {
			ch.frameId = 5;
			ch.specialOverlay = true;
		}

		// 162 オーラパンチ释放 (L30487-30555)
		if( aid == Aids.AURA_PUNCH_RELEASE ) {
			if( ch.type == 1 && ch.chargeLevel >= 3 ) {
				ch.frameId = tick < 4 ? 4 : tick < 8 ? 5 : tick < 10 ? 6 : tick < 21 ? 7 : 8;
				ch.specialOverlay = true;
			} else {
				ch.frameId = tick < 4 ? 100 : tick < 8 ? 166 : tick < 24 ? 167 : 103;
				ch.specialOverlay = false;
			}
		}

		// 154 BO2/3 (case 0x9A L29797-29812)
		if( aid == Aids.RYUBI_KICK && (ch.bossType == 2 || ch.bossType == 3) ) {
			ch.specialOverlay = true;
			return ch.frameId;
		}

		// Boss 重映射 (sub_41C915): bossType 1=美铃, 2=双截龙
		if( ch.bossType > 0 ) {
			var curRole = ch.frameId;
			var tab = ch.bossType == 1 ? kd.res.Assets.spGraphic1 : kd.res.Assets.spGraphic2;
			for( m in tab ) {
				if( m.actionId == aid ) {
					ch.frameId = m.frameId;
					break;
				}
			}
			if( ch.frameId == curRole && tab.length > 0 ) ch.frameId = tab[0].frameId;
			return ch.frameId;
		}
		return ch.frameId;
	}

	/**
	 * 攻击判定框 (sub_443B2A + sub_425B90): 帧记录 +16 攻击矩形槽。
	 */
	public static function attackBox(ch:Fighter):Null<{ l:Float, t:Float, r:Float, b:Float }> {
		if( (ch.actionId == Aids.JUMP_GUILLOTINE || ch.actionId == Aids.JUMP_ELBOW) && ch.stateArg0 != 0 ) return null;
		if( ch.actionId == Aids.COMBINE_ATTACK && !ch.isCombineLeader ) return null;
		if( ch.actionId == Aids.COMBINE_FLY ) {
			var cf = currentFrame(ch);
			if( cf != null && cf.hitBox != null && cf.hitBox.right - cf.hitBox.left > 0 ) {
				var hb = cf.hitBox;
				var l = ch.facing > 0 ? -hb.right : hb.left;
				var r = ch.facing > 0 ? -hb.left : hb.right;
				var zOff = -ch.zPx();
				return { l: ch.x + l, t: hb.top + zOff, r: ch.x + r, b: hb.bottom + zOff };
			}
			return { l: ch.x - 16, t: -ch.zPx() - 32, r: ch.x + 16, b: -ch.zPx() };
		}
		if( ch.actionId == Aids.DASH && !ch.holdWeapon && (ch.hasSkill(0x2B) || ch.hasSkill(43)) ) {
			return { l: ch.x - 16, t: -ch.zPx() - 32, r: ch.x + 16, b: -ch.zPx() };
		}
		if( (ch.actionId == Aids.CANNON_FLIGHT || ch.actionId == Aids.CANNON_FLIGHT2) && ch.airborne ) {
			return { l: ch.x - 16, t: -ch.zPx() - 32, r: ch.x + 16, b: -ch.zPx() };
		}
		if( ch.actionId == Aids.STUN_BURST ) return null;
		var f = currentFrame(ch);
		if( f == null ) return null;
		var hb = f.hitBox;
		if( hb.right - hb.left <= 0 ) {
			if( ch.holdWeapon && ch.heldWeapon != null ) {
				var pc = f.poseClass;
				if( pc == 0 ) return null;
				var wf = kd.core.WeaponEnt.heldFrame(ch.heldWeapon.wtype, pc);
				var wl = kd.res.Assets.weaponCg;
				if( wf <= 0 || wf >= wl.length ) return null;
				var whb = wl[wf].hitBox;
				if( whb.right - whb.left <= 0 ) return null;
				var fl = ch.facing > 0 ? -whb.right : whb.left;
				var fr = ch.facing > 0 ? -whb.left : whb.right;
				var hx = ch.facing > 0 ? -f.handX : f.handX;
				var hy = f.handY;
				return { l: ch.x + hx + fl, t: -ch.zPx() + hy + whb.top, r: ch.x + hx + fr, b: -ch.zPx() + hy + whb.bottom };
			}
			return null;
		}
		var l = ch.facing > 0 ? -hb.right : hb.left;
		var r = ch.facing > 0 ? -hb.left : hb.right;
		return { l: ch.x + l, t: -ch.zPx() + hb.top, r: ch.x + r, b: -ch.zPx() + hb.bottom };
	}

	/** 受击判定框 (帧记录 +80 受击矩形槽, 同 attackBox 镜像规则); 全零矩形 = 无受击框 → null (C 38304 直接不命中) */
	public static function hurtBox(ch:Fighter):Null<{ l:Float, t:Float, r:Float, b:Float }> {
		if( ch.actionId == Aids.THROWN_B || ch.actionId == Aids.CARRY_RELEASE ) return null;
		if( ch.actionId == Aids.TELEPORT && ch.animTick < 16 ) return null;
		var f = currentFrame(ch);
		if( f == null ) return null;
		var db = f.damageBox;
		if( db.right - db.left <= 0 ) return null;
		var l = ch.facing > 0 ? -db.right : db.left;
		var r = ch.facing > 0 ? -db.left : db.right;
		return { l: ch.x + l, t: -ch.zPx() + db.top, r: ch.x + r, b: -ch.zPx() + db.bottom };
	}

	public static function currentFrame(ch:Fighter):Null<kd.parsers.Types.CharGraphicFrame> {
		var lib = currentLib(ch);
		if( lib == null || ch.frameId < 0 || ch.frameId >= lib.length ) return null;
		return lib[ch.frameId];
	}

	public static function currentLib(ch:Fighter):Null<Array<kd.parsers.Types.CharGraphicFrame>> {
		var A = kd.res.Assets;
		if( ch.bossType == 1 ) return A.misuzuCg;
		if( ch.bossType == 2 ) return A.ddCg;
		if( ch.specialOverlay && A.specCg[ch.type] != null ) return A.specCg[ch.type];
		return A.baseCg;
	}

	/** 当前帧对应的切片模式表 (必须与 currentLib 同步切换, 否则 tpIndex 错位) */
	public static function currentPatterns(ch:Fighter):Array<kd.parsers.Types.TilePattern> {
		var A = kd.res.Assets;
		if( ch.bossType == 1 ) return A.misuzuTp != null && A.misuzuTp.length > 0 ? A.misuzuTp : A.baseTp;
		if( ch.bossType == 2 ) return A.ddTp != null && A.ddTp.length > 0 ? A.ddTp : A.baseTp;
		if( ch.specialOverlay && A.specTp[ch.type] != null && A.specTp[ch.type].length > 0 ) return A.specTp[ch.type];
		return A.baseTp;
	}
}
