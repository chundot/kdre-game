package kd.fighter;

/**
 * 角色物理积分、地形/边界碰撞、落地弹跳与落地状态分派（从 Fighter.hx 拆出）。
 */
class FighterPhysics {

	static inline var STEP_TOL = 400;       // 步行自动上坎容差 (单位, =4px=1级)
	static inline var DROP_TOL = 800;       // C 17850-17852: 脚底离地 <800 (8px) 吸附, ≥800 转下落
	static inline var SLOPE_TOL = 1200;     // 坡道邻接吸附容差 (=12px)
	static inline var DEPTH_STEP_TOL = 800; // 纵深换行允许台阶 (8px)
	static inline var PIT_KO_DEPTH = 3200;  // 坠坑深度阈值 (=32px)

	public static function physics(ch:Fighter, st:kd.stage.StageMap, fell:Fighter->Void) {
		if( ch.carriedBy != null ) { ch.syncCarried(st); return; }
		if( ch.actionId == Aids.COMBINE_ATTACK && !ch.isCombineLeader && ch.animTick > 60 ) {
			if( ch.partnerTarget != null ) {
				ch.wx = ch.partnerTarget.wx;
				ch.wy = ch.partnerTarget.wy;
				ch.wz = ch.partnerTarget.wz;
				ch.airborne = ch.partnerTarget.airborne;
				ch.velX = ch.velY = ch.velZ = 0;
				ch.bufX = ch.bufY = 0;
			}
			return;
		}
		if( ch.heldBy != null && !ch.needsHeldPhysics() ) return;
		if( ch.hitStop > 0 ) {
			ch.dispX = 0;
			return;
		}

		// --- 速度合成: 减速场作用于持久速度, 越零即硬停 ---
		if( ch.actionId != Aids.RUN && ch.actionId != Aids.WALK ) {
			if( ch.decX != 0 ) {
				var nv = ch.velX + ch.decX;
				if( nv == 0 || (nv < 0) == (ch.decX < 0) ) { ch.velX = 0; ch.decX = 0; }
				else ch.velX = nv;
			}
			if( ch.decY != 0 ) {
				var nv = ch.velY + ch.decY;
				if( nv == 0 || (nv < 0) == (ch.decY < 0) ) { ch.velY = 0; ch.decY = 0; }
				else ch.velY = nv;
			}
		}
		// --- 地面摩擦 ---
		var fricA = 50;
		var fricB = 100;
		if( st != null ) {
			var cell = st.cellOf(Std.int(ch.wx / 100), Std.int(ch.wy / 100));
			if( cell != null ) ch.terrainType = cell.terrainType;
			fricA = st.fricAAt(Std.int(ch.wx / 100), Std.int(ch.wy / 100));
			fricB = st.fricBAt(Std.int(ch.wx / 100), Std.int(ch.wy / 100));
		}
		if( !ch.airborne && ch.decX == 0
			&& ch.actionId != Aids.WALK && ch.actionId != Aids.RUN
			&& ch.actionId != Aids.CONVULSE && ch.actionId != Aids.CONVULSE2
			&& ch.actionId != Aids.HUMAN_TORPEDO && ch.actionId != Aids.SELF_TORPEDO ) {
			if( ch.velX != 0 ) ch.velX = Std.int(ch.velX * fricA / 100);
			if( ch.velY != 0 ) ch.velY = Std.int(ch.velY * fricA / 100);
		}

		// --- 冰面注入率 ---
		var lagActive = !ch.airborne && fricB < 100 && (ch.actionId == Aids.WALK || ch.actionId == Aids.RUN);
		if( lagActive ) {
			ch.iceLagX += Std.int(ch.velX * fricB / 100);
			ch.iceLagY += Std.int(ch.velY * fricB / 100);
			if( ch.velX >= 0 && ch.iceLagX > ch.velX ) ch.iceLagX = ch.velX;
			if( ch.velX < 0 && ch.iceLagX < ch.velX ) ch.iceLagX = ch.velX;
			if( ch.velY >= 0 && ch.iceLagY > ch.velY ) ch.iceLagY = ch.velY;
			if( ch.velY < 0 && ch.iceLagY < ch.velY ) ch.iceLagY = ch.velY;
		} else if( ch.iceLagX != 0 || ch.iceLagY != 0 ) {
			if( ch.airborne || (ch.actionId != Aids.WALK && ch.actionId != Aids.RUN) ) { ch.velX = ch.iceLagX; ch.velY = ch.iceLagY; }
			ch.iceLagX = 0;
			ch.iceLagY = 0;
		}

		// 传送带推力
		if( st != null && ch.actionId != Aids.READY && !kd.core.Battle.inputLock && !ch.dead ) {
			var push = st.pushVx(Std.int(ch.wx / 100), Std.int(ch.wy / 100));
			if( push != ch.conveyorPrev ) {
				ch.bufX += (push != 0 && (push > 0) == (ch.conveyorPrev > 0)) ? ch.conveyorPrev - push : ch.conveyorPrev;
				ch.conveyorPrev = push;
			}
			if( !ch.airborne ) {
				ch.bufX += push;
				ch.bufY += st.pushVy(Std.int(ch.wx / 100), Std.int(ch.wy / 100));
			}
		}

		var mvx = (lagActive ? ch.iceLagX : ch.velX) + ch.bufX;
		var mvy = (lagActive ? ch.iceLagY : ch.velY) + ch.bufY;
		ch.bufX = 0;
		ch.bufY = 0;
		ch.tickMvx = mvx;
		var wxInt = Std.int(ch.wx / 100);

		// --- 屏幕缘推回 ---
		var screenClamp = false;
		if( ch.battle != null && ch.battle.stage != null && ch.battle.stage.stageW > 0 ) {
			var postPx = Std.int((ch.wx + mvx) / 100);
			var nearWorld = postPx < 8 || postPx >= ch.battle.stage.stageW - 8;
			if( ch.battle.mode != 2 || ch.brain == null || nearWorld ) {
				var sx = postPx - ch.battle.cameraX;
				var edge = 0;
				if( sx < 8 ) {
					mvx = (ch.battle.cameraX + 8) * 100 - Std.int(ch.wx);
					if( ch.velX < 0 && ch.decX > 0 ) ch.velX = 0;
					edge = -1;
				} else if( sx >= 312 ) {
					mvx = (ch.battle.cameraX + 311) * 100 - Std.int(ch.wx);
					if( ch.velX > 0 && ch.decX < 0 ) ch.velX = 0;
					edge = 1;
				}
				if( edge != 0 ) {
					screenClamp = true;
					mvx = edgeDispatch(ch, edge, mvx, true);
				}
			}
		}

		// --- X 方向逐像素推进 ---
		if( mvx != 0 ) moveAxisX(ch, st, mvx);

		// --- Y 方向纵深闸门 ---
		if( mvy != 0 ) moveAxisY(ch, st, mvy);

		// --- 世界边界 ---
		var minX = 800, maxX = (st != null ? st.stageW - 8 : 496) * 100;
		if( ch.wx < minX ) {
			ch.wx = minX;
			edgeDispatch(ch, -1, 0, false);
		}
		if( ch.wx > maxX ) {
			ch.wx = maxX;
			edgeDispatch(ch, 1, 0, false);
		}
		if( st != null ) {
			var maxWy = st.depthPx() * 100 - 1;
			if( ch.wy < 0 || ch.wy > maxWy ) {
				ch.wy = ch.wy < 0 ? 0 : maxWy;
				if( ch.actionId == Aids.MATE_FLY && ch.subActionId != Aids.LAUNCH_L ) {
					var sxNow = Std.int(ch.wx / 100) - (ch.battle != null ? ch.battle.cameraX : 0);
					mateFlyHit(ch, sxNow < 160 ? 1 : 0);
				}
			}
		}
		ch.dispX = Std.int(ch.wx / 100) - wxInt;
		if( screenClamp ) ch.dispX += Std.int(ch.velX / 100);

		// --- Z: 高度积分 / 落地 / 吸附 ---
		integrateZ(ch, st, fell);
	}

	/** 格阻挡分派 (sub_4126CE 17228-17311) */
	public static function tileBlockHit(ch:Fighter, st:kd.stage.StageMap, cx:Int, cy:Int, sign:Int) {
		ch.bumpFloor(st, cx, cy);
		var cell = st.cellOf(cx, cy);
		var ter = cell != null ? cell.terrainType : -1;
		if( ter == 1 ) {
			switch( ch.actionId ) {
				case Aids.RUN, 125, 126, 135, 89, 187:
					ch.facing = -ch.facing;
					ch.velX = -ch.velX;
					ch.decX = -ch.decX;
					ch.bounceStunTimer = 15;
					return;
				default:
			}
		}
		var hit34 = switch( ch.actionId ) {
			case 178, 179: true;
			case Aids.RUN, 135, 89, 120: !ch.airborne;
			default: false;
		}
		if( hit34 ) {
			switch( ch.actionId ) {
				case 178, 120:
					kd.res.SoundBank.playSe("Down02");
					ch.scriptDamage(ch.throwDmg, ch.throwFrom);
				default:
			}
			enterWallBounce(ch, sign);
			ch.dropHeld();
			if( ch.heldBy != null ) {
				ch.heldBy.holding = null;
				ch.heldBy = null;
				ch.conMask = 0;
			}
			ch.detachCarry(true);
			return;
		}
		if( ch.actionId == Aids.MATE_FLY ) {
			mateFlyHit(ch, sign < 0 ? 1 : 0);
			return;
		}
		switch( ch.actionId ) {
			case 147, 155, 158, 187, 104:
				ch.velX = -ch.velX;
				ch.decX = -ch.decX;
			default:
		}
	}

	/** 图缘/屏缘分派 (17004-17076 v52 支) */
	public static function edgeDispatch(ch:Fighter, sign:Int, mv:Int, screen:Bool):Int {
		if( !screen && ch.battle != null && ch.battle.stage != null && ch.battle.stage.stageId == 1 ) {
			switch( ch.actionId ) {
				case Aids.RUN, 125, 126, 135, 89, 187:
					ch.facing = -ch.facing;
					ch.velX = -ch.velX;
					ch.decX = -ch.decX;
					ch.bounceStunTimer = 15;
					return mv;
				default:
			}
		}
		var linked = ch.holding != null || ch.heldBy != null;
		switch( ch.actionId ) {
			case Aids.SPIN_ATTACK if( ch.stateArg0 == 0 ):
				ch.velX = -ch.velX;
				ch.decX = -ch.decX;
				mv = -mv;
			case Aids.RUN_ROLL_CRASH:
				ch.velX = -ch.velX;
				ch.decX = -ch.decX;
				mv = -mv;
			case Aids.THROW_SPIN if( linked ):
				ch.facing = -ch.facing;
				ch.velX = -ch.velX;
				ch.decX = -ch.decX;
				mv = -mv;
			case Aids.HUMAN_TORPEDO, Aids.SELF_TORPEDO:
				if( ch.actionId == Aids.HUMAN_TORPEDO ) {
					kd.res.SoundBank.playSe("Down02");
					ch.scriptDamage(ch.throwDmg, ch.throwFrom);
				}
				enterWallBounce(ch, sign, false);
			case Aids.VICTIM_WINDMILL if( !linked ):
				kd.res.SoundBank.playSe("Down02");
				ch.scriptDamage(ch.throwDmg, ch.throwFrom);
				enterWallBounce(ch, sign, false);
			case Aids.MATE_FLY:
				mateFlyHit(ch, sign < 0 ? 1 : 0);
			case Aids.HIT_GUARD:
				ch.stateArg0 = 1;
				ch.velX = Std.int(-ch.velX / 2);
				ch.velZ = -300;
				ch.gravity = 30;
			default:
		}
		return mv;
	}

	/** 88 同伴弹撞挡/越界反弹 */
	public static function mateFlyHit(ch:Fighter, dir01:Int):Void {
		ch.scriptDamage(ch.throwDmg, null);
		kd.res.SoundBank.playSe("Hit02");
		enterWallBounce(ch, dir01 == 1 ? -1 : 1, false);
	}

	/** 34 撞墙反弹入场 */
	public static function enterWallBounce(ch:Fighter, sign:Int, dropWeapon:Bool = true):Void {
		if( dropWeapon && ch.holdWeapon && ch.battle != null ) ch.battle.dropWeapon(ch);
		ch.stateArg0 = sign < 0 ? 1 : 0;
		ch.setState(Aids.LAUNCH_L);
		ch.facing = -sign;
		ch.velX = -sign * 200;
		ch.decX = 0;
		ch.iceLagX = 0;
		ch.airborne = true;
		ch.velZ = -500;
		ch.gravity = 40;
	}

	/** X 推进 (sub_4126CE 17079-17227) */
	public static function moveAxisX(ch:Fighter, st:kd.stage.StageMap, mv:Int) {
		var sign = mv > 0 ? 1 : -1;
		var remain = mv < 0 ? -mv : mv;
		var feetPx = -ch.wz;
		while( remain > 0 ) {
			var step = remain > 100 ? 100 : remain;
			var nx = ch.wx + sign * step;
			if( st == null ) {
				ch.wx = nx;
			} else {
				var cx = Std.int(nx / 100);
				var cy = Std.int(ch.wy / 100);
				var gNew = st.groundPx(cx, cy);
				var blocked = gNew == kd.stage.StageMap.WALL;
				if( !blocked && gNew != kd.stage.StageMap.PIT ) {
					var bd = gNew * 100 - feetPx;
					if( ch.airborne ) blocked = bd > 0;
					else {
						var nc = st.cellOf(Std.int(nx / 100), Std.int(ch.wy / 100));
						var slopeAdj = nc != null && nc.slope != 0;
						blocked = bd > (slopeAdj ? SLOPE_TOL : STEP_TOL);
					}
				}
				if( blocked ) {
					tileBlockHit(ch, st, cx, cy, sign);
					break;
				}
				if( gNew != kd.stage.StageMap.PIT && !ch.airborne ) {
					var diff = gNew * 100 - feetPx;
					if( diff < -DROP_TOL ) {
						startFreeFall(ch);
					} else {
						ch.wz = -gNew * 100;
						ch.velZ = 0;
						ch.gravity = 0;
						ch.groundRefPx = gNew;
						feetPx = gNew * 100;
					}
				}
				ch.wx = nx;
			}
			remain -= step;
		}
	}

	/** Y 纵深 (17090-17100) */
	public static function moveAxisY(ch:Fighter, st:kd.stage.StageMap, mv:Int) {
		if( st == null ) {
			ch.wy += mv;
			return;
		}
		var sign = mv > 0 ? 1 : -1;
		var remain = mv < 0 ? -mv : mv;
		while( remain > 0 ) {
			var step = remain > 100 ? 100 : remain;
			var ny = ch.wy + sign * step;
			var gNew = st.groundPx(Std.int(ch.wx / 100), Std.int(ny / 100));
			var blocked = false;
			if( gNew == kd.stage.StageMap.WALL ) {
				blocked = true;
			} else if( gNew == kd.stage.StageMap.PIT ) {
				if( !ch.airborne ) startFreeFall(ch);
			} else if( !ch.airborne ) {
				var curG = st.groundPx(Std.int(ch.wx / 100), Std.int(ch.wy / 100));
				var diff = gNew - curG;
				if( diff > 0 ) {
					blocked = diff * 100 >= DEPTH_STEP_TOL;
				}
			} else {
				if( -ch.wz < gNew * 100 ) blocked = true;
			}
			if( blocked ) {
				ch.bumpFloor(st, Std.int(ch.wx / 100), Std.int(ny / 100));
				if( ch.actionId == Aids.MATE_FLY ) mateFlyHit(ch, ch.tickMvx < 0 ? 1 : 0);
				break;
			}
			ch.wy = ny;
			remain -= step;
		}
	}

	/** 离地转入下落 (sub_4126CE LABEL_565 17850-17978) */
	public static function startFreeFall(ch:Fighter) {
		if( ch.airborne ) return;
		if( ch.heldBy != null ) {
			switch( ch.actionId ) {
				case Aids.VICTIM_SCREW, Aids.VICTIM_SPIKE, Aids.VICTIM_TRIPLE,
					Aids.VICTIM_SHOULDER, Aids.VICTIM_SPIN: return;
				default:
			}
		}
		ch.airborne = true;
		ch.velZ = 0;
		ch.gravity = 30;
		switch( ch.actionId ) {
			case Aids.HELD_FRONT, Aids.HELD_SIDE, Aids.HELD_BEHIND, Aids.HELD_SIDE2,
				Aids.DEAD_PRONE, Aids.DEAD_SUPINE,
				Aids.HELD_FRONT2, Aids.HELD_BACK2, Aids.HELD_AIR, Aids.HELD_GROUND,
				Aids.THROW_SPIN, Aids.VICTIM_SPIN,
				Aids.COMBINE_FLY, Aids.COMBINE_ATTACK:
				return;
			case Aids.VICTIM_WINDMILL if( ch.stateArg0 == 1 ):
				return;
			default:
		}
		ch.bufX = 0;
		ch.bufY = 0;
		ch.setState(Aids.GRAB1);
	}

	/** Z 积分 + 落地检测 + 站立硬吸附 */
	public static function integrateZ(ch:Fighter, st:kd.stage.StageMap, fell:Fighter->Void) {
		if( ch.actionId == Aids.CANNON_FLIGHT2 ) {
			ch.wz += ch.velZ;
			ch.velZ += ch.gravity;
			return;
		}
		if( st == null ) {
			if( ch.airborne ) {
				var prevWz = ch.wz;
				var usedVz = ch.velZ;
				ch.wz += usedVz;
				if( usedVz >= 0 && -prevWz >= 0 && -ch.wz < 0 ) {
					if( tryLandBounce(ch, 0) ) return;
					ch.wz = 0;
					ch.velZ = 0;
					ch.gravity = 0;
					ch.airborne = false;
					landDispatch(ch);
					return;
				}
				ch.velZ = usedVz + ch.gravity;
			} else {
				ch.wz = 0;
			}
			return;
		}

		var xPx = Std.int(ch.wx / 100);
		var yPx = Std.int(ch.wy / 100);

		if( !ch.airborne ) {
			var g = st.groundPx(xPx, yPx);
			if( g == kd.stage.StageMap.PIT ) {
				startFreeFall(ch);
			} else if( g != kd.stage.StageMap.WALL ) {
				var diff = (ch.groundRefPx - g) * 100;
				if( diff >= DROP_TOL ) {
					startFreeFall(ch);
				} else if( diff < -800 ) {
				} else {
					ch.wz = -g * 100;
					ch.groundRefPx = g;
				}
			}
			updateDrawOmit(ch, st, xPx, yPx, g);
			return;
		}

		var prevWz = ch.wz;
		var usedVz = ch.velZ;
		ch.wz += usedVz;

		// 空中下落跳上站立角色头顶 (sub_4126CE L17982-18002 → sub_465B44 + sub_420EF3)
		if( usedVz > 0 && ch.battle != null
			&& (ch.actionId == Aids.TAKEOFF || ch.actionId == Aids.DASH
				|| ch.actionId == Aids.GRAB1 || ch.actionId == Aids.GRAB2) ) {
			var carrier = kd.core.BattleTargets.findHeadMountTarget(ch.battle, ch, prevWz);
			if( carrier != null && kd.core.BattleTargets.mountOnHead(ch.battle, carrier, ch) ) {
				return;
			}
		}

		xPx = Std.int(ch.wx / 100);
		yPx = Std.int(ch.wy / 100);
		var g2 = st.groundPx(xPx, yPx);
		if( ch.airborne && g2 == kd.stage.StageMap.WALL ) {
			var dirIn = xPx * 2 < st.stageW ? 8 : -8;
			var sx = xPx;
			for( i in 0...16 ) {
				sx += dirIn;
				var gAlt = st.groundPx(sx, yPx);
				if( gAlt != kd.stage.StageMap.WALL && gAlt != kd.stage.StageMap.PIT ) {
					g2 = gAlt;
					break;
				}
			}
		}
		if( g2 == kd.stage.StageMap.PIT ) {
			ch.drawOmit = 0;
			if( ch.actionId == Aids.READY ) {
				ch.wz = -ch.groundRefPx * 100;
				ch.velZ = 0;
				ch.gravity = 0;
				ch.airborne = false;
				return;
			}
			if( ch.wz > PIT_KO_DEPTH && !ch.koDone ) {
				ch.koDone = true;
				ch.dropHeld();
				ch.detachCarry(true);
				ch.abortCombine();
				var dtm = ch.battle != null ? ch.battle.deathTerrainMode : kd.core.Config.deathTerrainMode;
				if( dtm != 0 ) {
					if( dtm == 2 ) {
						ch.score -= 5;
						ch.scoreDelta -= 5;
					}
					var rp = ch.battle != null ? ch.battle.pitRespawnCell() : { x: 160, y: 100, ground: 0 };
					ch.wx = rp.x * 100;
					ch.wy = rp.y * 100;
					ch.wz = -rp.ground * 100 - 17600;
					ch.koDone = false;
					if( fell != null ) fell(ch);
				} else {
					ch.dead = true;
					ch.hp = 0;
					ch.setState(Aids.DEAD_GONE);
					kd.res.SoundBank.playSe("Down02");
					if( ch.battle != null ) ch.battle.notifyKo(ch);
					if( fell != null ) fell(ch);
				}
			}
			ch.velZ = usedVz + ch.gravity;
			return;
		}
		var groundZ = g2 * 100;
		var crossedDown = usedVz >= 0 && -ch.wz <= groundZ;
		if( g2 != kd.stage.StageMap.WALL && crossedDown ) {
			var df = st.damageFloorAt(xPx, yPx);
			if( df != null && df.damageType >= 2 && ch.applyDamageFloor(df) ) return;
			if( tryLandBounce(ch, groundZ) ) {
				updateDrawOmit(ch, st, xPx, yPx, g2, true);
				return;
			}
			ch.wz = -g2 * 100;
			ch.velZ = 0;
			ch.gravity = 0;
			ch.airborne = false;
			ch.groundRefPx = g2;
			updateDrawOmit(ch, st, xPx, yPx, g2, true);
			landDispatch(ch);
			return;
		}
		updateDrawOmit(ch, st, xPx, yPx, g2, true);
		ch.velZ = usedVz + ch.gravity;
	}

	public static inline function updateDrawOmit(ch:Fighter, st:kd.stage.StageMap, xPx:Int, yPx:Int, g2:Int, allowSplash:Bool = false) {
		var prevOmit = ch.drawOmit;
		if( st != null ) {
			var cell = st.cellOf(xPx, yPx);
			if( cell != null && (cell.terrainType == 11 || cell.terrainType == 12 || cell.drawOmit > 0) ) {
				var gz = (g2 != kd.stage.StageMap.WALL && g2 != kd.stage.StageMap.PIT) ? g2 : ch.groundRefPx;
				if( (cell.flags & 1) != 0 && !kd.stage.StageMap.isPitCell(cell) && !kd.stage.StageMap.isWallCell(cell) ) {
					gz = cell.height * 4;
				}
				var heightAbove = Std.int((-ch.wz - gz * 100) / 100);
				if( heightAbove < 0 ) heightAbove = 0;
				var baseOmit = cell.drawOmit > 0 ? cell.drawOmit : 8;
				var omit = baseOmit - heightAbove;
				ch.drawOmit = omit > 0 ? omit : 0;
				if( allowSplash && prevOmit <= 0 && ch.drawOmit > 0 && cell.terrainType == 11 ) {
					kd.res.SoundBank.playSe("SplashDown");
					if( ch.battle != null )
						ch.battle.pushFx({ owner: null, type: 20, age: -1, x: xPx, y: st.surfaceWorldY(xPx, yPx, ch.groundRefPx), param: 0 });
				}
			} else {
				ch.drawOmit = 0;
			}
		} else {
			ch.drawOmit = 0;
		}
	}

	/** 反弹类首触 (sub_4126CE 17377-17535) */
	public static function tryLandBounce(ch:Fighter, groundZ:Int):Bool {
		switch( ch.actionId ) {
			case Aids.LAUNCH_HEAVY:
				ch.stateArg0++;
				if( ch.stateArg0 >= 2 ) return false;
				ch.wz = -groundZ - 1;
				ch.velZ = -400;
				ch.velX = Std.int(ch.velX / 2);
				ch.gravity = 30;
				kd.res.SoundBank.playSe("Down01");
				return true;
			case Aids.CONVULSE, Aids.CONVULSE2:
				return false;
			case 90, 110:
				kd.res.SoundBank.playSe(ch.stateArg0 >= 1 ? "Down01" : (ch.actionId == 110 ? "Hit02" : "Down01"));
				if( ch.stateArg0 >= 1 ) return false;
				ch.stateArg0 = 1;
				ch.wz = -groundZ - 1;
				if( ch.actionId == 110 ) {
					ch.invuln = 0;
					if( ch.heldBy != null ) ch.facing = ch.heldBy.facing > 0 ? 1 : -1;
					ch.velX = ch.facing > 0 ? 150 : -150;
					ch.gravity = 30;
					ch.scriptDamage(ch.throwDmg, ch.heldBy, null);
				} else {
					ch.velX = ch.facing > 0 ? -150 : 150;
				}
				ch.velZ = -300;
				return true;
			case Aids.BODY_PROJECTILE, Aids.VICTIM_HUG, Aids.MATE_FLY, Aids.COUNTER_VICTIM:
				if( ch.actionId == Aids.VICTIM_HUG && ch.stateArg0 == 5 ) return false;
				if( ch.stateArg0 != 0 ) return false;
				ch.stateArg0 = 1;
				ch.velX = Std.int(ch.velX / 2);
				if( ch.actionId != Aids.COUNTER_VICTIM ) {
					ch.velY = Std.int(ch.velY / 2);
					if( ch.velX != 0 ) ch.facing = ch.velX < 0 ? 1 : -1;
				}
				ch.velX = Std.int(ch.velX / 2);
				ch.velZ = -400;
				ch.gravity = 30;
				ch.wz = -groundZ - 1;
				kd.res.SoundBank.playSe("Down01");
				if( ch.throwDmg > 0 ) { ch.scriptDamage(ch.throwDmg, ch.throwFrom, "Hit03"); ch.throwDmg = 0; }
				return true;
			case 136, 137:
				if( ch.stateArg0 != 0 ) return false;
				ch.stateArg0 = 1;
				ch.wz = -groundZ - 1;
				ch.velX = Std.int(ch.velX / 2);
				ch.velZ = -300;
				if( ch.throwDmg > 0 ) { ch.scriptDamage(ch.throwDmg, ch.throwFrom); ch.throwDmg = 0; }
				kd.res.SoundBank.playSe("Down01");
				return true;
			case 138:
				if( ch.stateArg0 != 0 ) return false;
				ch.stateArg0 = 1;
				ch.wz = -groundZ - 1;
				ch.velX = Std.int(ch.velX / 2);
				ch.velZ = -340;
				if( ch.throwDmg > 0 ) { ch.scriptDamage(ch.throwDmg, ch.throwFrom); ch.throwDmg = 0; }
				kd.res.SoundBank.playSe("Down01");
				return true;
			case Aids.JUMP_GUILLOTINE, Aids.JUMP_ELBOW:
				if( ch.stateArg0 != 0 ) return false;
				ch.stateArg0 = 1;
				ch.wz = -groundZ - 1;
				ch.velZ = -250;
				kd.res.SoundBank.playSe("Down03");
				return true;
			case Aids.HELD_AIR:
				if( ch.stateArg2 == 2 && ch.stateArg0 == 0 ) {
					ch.stateArg0 = 1;
					ch.wz = -groundZ - 1;
					ch.velZ = -200;
					ch.velX = (ch.velX >= 0 ? 1 : -1) * 100;
					ch.gravity = 20;
					kd.res.SoundBank.playSe("Down01");
					return true;
				}
				return false;
			case Aids.GRAB_MOUNT:
				if( ch.type == 2 && ch.bossType != 1 && ch.stateArg0 == 0 ) {
					ch.stateArg0 = 1;
					ch.wz = -groundZ - 1;
					ch.velZ = -170;
					kd.res.SoundBank.playSe("Down01");
					return true;
				}
				return false;
			default:
				return false;
		}
	}

	/** 落地状态分派 (sub_4126CE 17436-17848) */
	public static function landDispatch(ch:Fighter) {
		ch.airJumpCt = 0;
		if( ch.battle != null ) ch.battle.onLand(ch);
		if( ch.battle != null && ch.battle.victoryPending ) {
			ch.velX = ch.velY = ch.velZ = 0;
			ch.decX = ch.decY = 0;
			ch.airborne = false;
			ch.gravity = 0;
			ch.dashFlag = false;
			if( ch.input != null ) ch.input.consumeDash();
			ch.setState(Aids.IDLE);
			return;
		}
		var faceRight = ch.facing > 0;
		var supine = (faceRight && ch.velX >= 0) || (!faceRight && ch.velX <= 0);
		switch( ch.actionId ) {
			case Aids.JUMP_GUILLOTINE:
				ch.velX = ch.velY = ch.velZ = 0;
				ch.decX = ch.decY = 0;
				ch.airborne = false;
				ch.setState(Aids.IDLE);
			case Aids.JUMP_ELBOW:
				ch.velX = ch.velY = ch.velZ = 0;
				ch.decX = ch.decY = 0;
				ch.airborne = false;
				ch.setState(Aids.HIT2);
			case Aids.HIGH_SPIN_KICK, Aids.TORNADO_ATTACK, Aids.BAKURETSU_KICK, Aids.SPIN_ATTACK,
				Aids.BAKUMA_KICK, Aids.TENSATSU_PUNCH, Aids.BOMB_PUNCH, Aids.DOUBLE_CHOP,
				Aids.BRAIN_CHOP, Aids.RUN_KICK, Aids.RYUBI_KICK,
				Aids.AIR_VOLLEY, Aids.BOSS_SUPER_B, Aids.BOSS_SUPER_C, Aids.BOSS_SUPER_D,
				Aids.CANNON_FLIGHT, Aids.CANNON_FLIGHT2:
				ch.velX = 0;
				ch.velY = 0;
				ch.decX = 0;
				ch.decY = 0;
				ch.velZ = 0;
				ch.gravity = 0;
				ch.airborne = false;
				ch.stateArg0 = 0;
				ch.frameOverride = -1;
				ch.dashFlag = false;
				if( ch.input != null ) ch.input.consumeDash();
				ch.setState(Aids.HIT2);
			case Aids.AIR_KICK, Aids.AIR_PUNCH, Aids.AIR_KICK_DASH, Aids.AIR_PUNCH_DASH:
				ch.decX = 0;
				ch.decY = 0;
				ch.velZ = 0;
				ch.gravity = 0;
				ch.airborne = false;
				ch.stateArg0 = 0;
				ch.frameOverride = -1;
				ch.setState(Aids.HIT2);
			case Aids.VICTIM_KUBIKARI_AIR:
				kd.res.SoundBank.playSe("Down01");
				ch.setState(Aids.VICTIM_KUBIKARI_LAND);
			case Aids.LAUNCH_HEAVY, Aids.LAUNCH_L, Aids.LAUNCH, Aids.LAUNCH_RECOVER, Aids.SPIN_DOWN, Aids.S38,
				Aids.BLOWBACK_START, Aids.FALL, Aids.BLOWBACK, Aids.ROLL1, Aids.ROLL2, Aids.ROLL3,
				Aids.ROLL4, Aids.ROLL5, Aids.ROLL6, Aids.S41, Aids.S33,
				Aids.VICTIM_SHOULDER, Aids.REBOUND_UP:
				kd.res.SoundBank.playSe("Down01");
				ch.setState(supine ? Aids.HELD_SIDE : Aids.HELD_FRONT);
			case Aids.LAUNCH_ARC, Aids.S39, Aids.S30:
				kd.res.SoundBank.playSe("Down01");
				ch.setState(Aids.ROLL_SLAM);
			case Aids.S40:
				ch.setState(ch.stateArg0 >= 1 ? Aids.HELD_BEHIND : Aids.HELD_FRONT);
			case 136:
				kd.res.SoundBank.playSe("Down01");
				ch.setState(Aids.HELD_FRONT);
			case 137:
				kd.res.SoundBank.playSe("Down01");
				ch.setState(Aids.HELD_SIDE);
			case 138:
				ch.setState(Aids.HELD_BEHIND);
			case Aids.BODY_PROJECTILE, Aids.VICTIM_HUG, Aids.MATE_FLY, Aids.COUNTER_VICTIM:
				if( ch.actionId == Aids.VICTIM_HUG && ch.stateArg0 == 5 ) {
					ch.decX = ch.decY = 0; ch.velZ = 0; ch.gravity = 0; ch.airborne = false;
					ch.setState(Aids.HIT2);
				} else {
					kd.res.SoundBank.playSe("Down01");
					ch.setState(supine ? Aids.HELD_SIDE : Aids.HELD_FRONT);
				}
			case Aids.THROW_SCREW:
				ch.dropHeld();
				ch.setState(Aids.HIT1);
			case Aids.VICTIM_SCREW:
				kd.res.SoundBank.playSe("Down01");
				ch.heldBy = null;
				ch.conMask = 0;
				ch.setState(Aids.HELD_FRONT);
			case Aids.THROW_SPIKE, Aids.VICTIM_SPIKE:
				ch.setState(Aids.HIT2);
			case Aids.THROW_SPIN, Aids.VICTIM_SPIN:
				ch.velZ = 0; ch.gravity = 0; ch.airborne = false;
				if( ch.holding == null && ch.heldBy == null ) {
					if( ch.actionId == Aids.THROW_SPIN ) ch.setState(Aids.HIT2);
					else { kd.res.SoundBank.playSe("Down01"); ch.setState(Aids.HELD_FRONT); }
				}
			case Aids.VICTIM_WINDMILL, Aids.HUMAN_TORPEDO, Aids.SELF_TORPEDO:
				ch.velZ = 0; ch.gravity = 0; ch.airborne = false;
				ch.decX = ch.decY = 0;
			case Aids.HELD_FRONT, Aids.HELD_SIDE, Aids.HELD_BEHIND, Aids.HELD_SIDE2, Aids.GUARD,
				Aids.GETUP, Aids.GETUP_MOVE, Aids.HOLD_WAIT, Aids.ROLL_SLAM,
				Aids.DEAD_PRONE, Aids.DEAD_SUPINE:
				ch.velZ = 0;
				ch.gravity = 0;
				ch.airborne = false;
				ch.velX = ch.velY = 0;
				ch.decX = ch.decY = 0;
			case Aids.HIT_GUARD:
				ch.airborne = false;
				ch.velZ = 0;
				ch.gravity = 0;
				ch.stateArg0 = 1;
				ch.animTick = 1;
			case Aids.COMBINE_ATTACK:
				ch.stateArg0 = 1;
			case Aids.COMBINE_FLY:
			case Aids.GRAB_MOUNT:
				if( ch.type == 2 && ch.bossType != 1 ) {
					ch.releaseSlam();
					ch.setState(Aids.HIT1);
				} else if( ch.type == 1 && ch.stateArg0 == 0 ) {
					ch.stateArg0 = 1;
					kd.res.SoundBank.playSe("Down01");
				}
			case Aids.THROW_HOLDON:
				if( ch.type == 2 ) {
					ch.releaseSlam();
					ch.setState(Aids.HIT1);
				}
			case Aids.HELD_AIR:
				if( ch.stateArg2 == 1 ) ch.setState(Aids.HELD_BEHIND);
				else if( ch.stateArg2 == 2 ) ch.setState(supine ? Aids.HELD_SIDE : Aids.HELD_FRONT);
			case Aids.GRAB2:
				ch.setState(Aids.HIT1);
			case Aids.MOUNT_JUMP:
				if( ch.mountTarget != null && ch.mountTarget.actionId >= Aids.HELD_FRONT && ch.mountTarget.actionId <= Aids.HELD_SIDE2 ) {
					ch.setState(Aids.STOMP_STAND);
				} else {
					ch.mountTarget = null;
					ch.setState(Aids.HIT1);
				}
			case Aids.POUND_KICK, Aids.POUND_PUNCH:
				ch.setState(Aids.HIT1);
			case Aids.RUN_ROLL_CRASH:
				ch.decX = 0;
				ch.decY = 0;
				ch.velZ = 0;
				ch.gravity = 0;
				ch.airborne = false;
				ch.setState(Aids.HIT2);
			case Aids.HELD_GROUND:
				if( ch.stateArg1 == 1 ) ch.heldBy = null;
				ch.setState(Aids.HELD_FRONT);
			default:
				if( ch.dead || ch.hp <= 0 ) {
					ch.velX = ch.velY = ch.velZ = 0;
					ch.decX = ch.decY = 0;
					ch.airborne = false;
					ch.gravity = 0;
					ch.setState(supine ? Aids.DEAD_SUPINE : Aids.DEAD_PRONE);
					return;
				}
				ch.decX = 0;
				ch.decY = 0;
				ch.velZ = 0;
				ch.gravity = 0;
				ch.airborne = false;
				ch.stateArg0 = 0;
				ch.frameOverride = -1;
				if( ch.conMask != 0 ) {
					if( ch.heldBy != null ) return;
					ch.conMask = 0;
				}
				ch.setState(Aids.HIT2);
		}
	}
}
