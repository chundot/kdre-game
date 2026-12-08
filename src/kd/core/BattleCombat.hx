package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/**
 * 战斗命中判定、伤害/防御公式、抱持待命结算与命中冷却槽管理（从 Battle.hx 拆出）。
 */
class BattleCombat {

	/**
	 * 攻击判定 (sub_448929 40489-40669 + sub_443B2A):
	 * 激活 = 攻击方当前帧攻击矩形非零 (无 tick 窗口表, 窗口由帧数据表达);
	 * 守方 = 队伍过滤 + 无敌 + 纵深容差 (攻方 +250, 出招默认 5px 逐招覆盖, sub_4264B0)
	 * + 矩形相交 + 命中冷却; 守方受击框全零 = 不命中 (C 38304)。
	 */
	public static function detectAttacks(b:Battle) {
		for( atk in b.fighters ) {
			if( atk.gone() ) continue;
			var allHit = atk.fieldHit(); // +249: 96 爆气 t60-74 全场必中 (sub_443B2A L38306 旁路)
			var ab = allHit ? null : atk.attackBox();
			if( ab == null && !allHit ) continue;
			for( tgt in b.fighters ) {
				if( tgt == atk || tgt.gone() ) continue;
				if( atk.heldBy == tgt || atk.holding == tgt ) continue; // 118/120 +453[攻槽]=-1 (33500/33859)
				if( atk.actionId == Aids.HIT_GUARD && tgt == atk.throwFrom ) continue; // C L14919: 61只豁免投掷者。
				// 弹体受害系 +453[投掷者槽]=-1 定向封锁: 态入口 blockHitPair (113/118/122/169/112) 或
				// 释放支写入 (136/137/138/178 — sub_417173/41745B); 仅豁免投掷者本人, 不豁免其队友。
				// 178 tick 入口不另写 (31592 块), 88 全程无豁免 (28650); 封锁随周期 memset (t16/24..) armed 解除。
				// 同队判定 (L40533-40547): 攻方 +253 → 0=常规(友伤开关控), 1=可击同队, 2=绝不击同队
				if( tgt.team == atk.team ) {
					if( atk.teamHit == 2 ) continue;
					if( atk.teamHit == 0 && !b.friendlyFire ) continue;
				}
				if( tgt.invuln > 0 ) continue;
				var hb = tgt.hurtBox(); // 守方受击框全零 = 不命中 (C 38304, +249 之前先行判定)
				if( hb == null ) continue;
				if( !allHit ) {
					// 2.5D 纵深容差: |Δwy|/100 ≤ 攻方 +250 (38308-38319; 出招公共段默认 5, 部分招 6..12)
					var dwy = Math.abs(atk.wy - tgt.wy);
					if( dwy > atk.attackDepth * 100 ) continue;
					if( !Battle.intersect(ab, hb) ) continue;
				}
				if( !claimHit(b, atk, tgt) ) continue;
				applyHit(b, atk, tgt);
			}
		}
	}

	public static function applyHit(b:Battle, atk:Fighter, tgt:Fighter) {
		// C sub_407756 双调用 (L40655 a2=0 攻方 / L40663 a2=1 受方) — 本实现合并两路:
		// 命中回调计数先于一切反应 (含防御/霸体/零伤/特殊投), 11992-11995 / 40655-40663
		atk.hitsGiven++;
		tgt.hitsTaken++;

		// ==== 命中请求包快照 (sub_4020B0 装包 L40615-40642) ====
		// a3+0 结算伤害 / a3+12 方向码 / a3+28 = 攻+256 停顿拷贝 / a3+48 = 攻+264 强制反应态 —
		// 攻方在本函数内改态, 之后所有判定必须走快照而非攻方现值
		var type = hitType(atk);                              // v27 = 攻方 +259 命中型 (-1=连打 255)
		var armored = tgt.armorHits > 0 || tgt.armorDamage > 0;
		// a3+12 方向码 v88 (L40560-40588): 受害相对方向 0/1 — 攻x<受x→1(右), >→0(左),
		// 同x→攻方+424 (C 0/1 布尔: 0=左 1=右 → 我方 facing>0?1:0)
		var reqDir01 = atk.wx < tgt.wx ? 1 : (atk.wx > tgt.wx ? 0 : (atk.facing > 0 ? 1 : 0));
		var reqAid = atk.forcedVictimAid != 0 ? atk.forcedVictimAid : 83; // a3+48 = 攻方 +264 (83=普通派发)
		var reqDmg = computeDamage(atk, tgt, attackPower(atk)); // a3+0 = v85 常规结算伤害
		var reqHitstop = 6;                                   // a3+28 = 攻方 +256 拷贝 (L12625, 默认 6)
		var dirIn = atk.input != null ? ((atk.input.right ? 1 : 0) - (atk.input.left ? 1 : 0)) : 0; // +224
		var vIn = atk.input != null ? ((atk.input.down ? 1 : 0) - (atk.input.up ? 1 : 0)) : 0;      // +225 (<0=上)
		var kubikari = false;
		if( atk.actionId == Aids.BOSS_COMBO ) {
			// L40643-40654 装包期 97 校验: 受害无反制资格 (sub_4211AC: +469==0
			// 或美铃受害 rand%3<2) → reqAid=83 中和 + 可防位; 合格 → a3+0=40%×投技威力
			if( tgt.counterStock != 0 && (tgt.bossType != 1 || Rnd.n(3) >= 2) ) {
				reqDmg = Std.int(atk.thwVal() * 40 / 100);
			} else {
				reqAid = 83;
			}
		}

		// ==== 攻方侧调用 (L12406-12565) ====
		// 135 冲刺体命中支 (L12419-12426): 撞到任何人当 tick 自身也离场 — 无 +268 门, 且与
		// 其余分支互斥 (else if); sub_41261C 直扣 rand%10+1 + +432=34 (+436=(a3+12==0) → 反向撞飞)
		if( atk.actionId == Aids.CONVULSE ) {
			atk.hp -= Rnd.n(10) + 1;
			if( atk.hp < 0 ) atk.hp = 0;
			if( atk.hp == 0 ) atk.ko();
			atk.reactTo(Aids.LAUNCH_L, 2, reqDir01 == 0 ? 1 : -1); // 34 入场 ±200/-500/g40
		} else if( !atk.hitThisTick ) {
			// 125 柔道跑踢命中翻越 (L12429-12434): +195==3 && +428==125 && !+436 →
			// +436=+444(命中时 animTick), +372/=-2 (复刻 velX 约定), +348=-300 — 无防御排除
			if( atk.type == 3 && atk.actionId == Aids.RUN_KICK && atk.stateArg0 == 0 ) {
				atk.stateArg0 = atk.animTick;
				atk.velX = Std.int(atk.velX / -2);
				atk.velZ = -300;
			}
			if( atk.actionId != Aids.BAKURETSU_KICK || atk.stateArg0 != 0 ) {
				if( atk.actionId != Aids.SPIN_ATTACK || atk.stateArg0 != 0 ) {
					// 129→149 (L12439-12468): 特技 6 トルネード派生;
					// 人类门 = +224≠0‖+225<0, CPU(+164)门 = rand%2==0 — 互斥两路
					if( atk.actionId == Aids.AIR_KICK_DASH && atk.hasSkill(6)
						&& (atk.brain == null ? (dirIn != 0 || vIn < 0) : Rnd.n(2) == 0) ) {
						atk.stateArg0 = 1;
						atk.setState(Aids.TORNADO_ATTACK); // +432=149
						atk.velX = 200 * atk.facing;       // +372=±200 面向 (复刻 velX 约定)
						atk.bufY = 0;                      // +376
						atk.gravity = 20;                  // +360
						if( dirIn != 0 && dirIn == atk.facing ) {
							atk.velZ = -400;               // 前按 → vz=-400 (L12459-12462 else 支)
						} else if( dirIn != 0 ) {
							atk.velX = -atk.velX;          // 后拉 → 反向 + vz=-400 (L12452-12457)
							atk.velZ = -400;
						}
						// 中立: vx 保 ±200 无 vz
						if( vIn < 0 ) {                    // +225<0 上: vx 再减半 + vz=-400 (L12463-12467)
							atk.velX = Std.int(atk.velX / 2);
							atk.velZ = -400;
						}
						atk.airborne = true;
					} else if( atk.actionId != Aids.BOSS_COMBO || reqAid == 83 ) {
						// 非 97 或已中和 → 130→99 判定 (L12471-12518)
						// 人类门 = 按前 (+224 与面向同号); CPU(+164)门 = rand%2==0; 需特技 0x29
						if( atk.actionId == Aids.AIR_PUNCH_DASH && atk.hasSkill(0x29)
							&& (atk.brain != null ? Rnd.n(2) == 0 : (dirIn != 0 && dirIn == atk.facing)) ) {
							// 受害谓词 (L12504-12511): 待执行/调度态 ∉{77,153,113,114}
							// && sub_4211AC(+469,美铃 rand%3) && !sub_425EB0(+470==0) && sub_425E90(+471≠0)
							var vicOk = tgt.subActionId != Aids.GUARD && tgt.subActionId != 153
								&& tgt.subActionId != Aids.VICTIM_KUBIKARI_AIR && tgt.subActionId != Aids.VICTIM_KUBIKARI_LAND
								&& tgt.actionId != Aids.GUARD && tgt.actionId != 153
								&& tgt.actionId != Aids.VICTIM_KUBIKARI_AIR && tgt.actionId != Aids.VICTIM_KUBIKARI_LAND;
							if( vicOk && tgt.counterStock != 0 && (tgt.bossType != 1 || Rnd.n(3) >= 2)
								&& tgt.getupTimer == 0 && tgt.getupArmed != 0 ) {
								atk.setState(Aids.KUBIKARI_THROW); // +432=99
								atk.holding = tgt;                 // +304 = 受害
								kubikari = true;                   // +280=1 → 配对走下行受害侧
								reqHitstop = 0;                    // a3+28=0 (L12517): 双方 +474=0 不冻结
							}
						}
					} else {
						// 97→98 (L12523-12528): a3+12 ≠ +424 → +424=(+424==0) 布尔翻面 (0↔1);
						// +432=98, +304=受害, +453 全槽=-1 — 我方 facing 为 ±1 号, 等价 = 反号
						if( (reqDir01 == 1) != (atk.facing > 0) ) atk.facing = atk.facing > 0 ? -1 : 1;
						atk.setState(Aids.COUNTER_THROW);
						atk.holding = tgt;
						for( f2 in b.fighters ) if( f2 != atk ) blockHitPair(b, atk, f2);
					}
				} else {
					// 147 落地取消命中变向 (L12533-12559): +436=1, +372/=2(持久动量→我方 velX),
					// +344=0(意图Y, 我方 velY 复刻 +376 动量故无对应写), +360=20;
					// +224 横电平: 后按(+224 反面向) → +372 反号; 前/后按均 +376=0(→velY), +348=-400;
					// +225<0 上按 → +372 再/=2, +376=0, +348=-500
					atk.stateArg0 = 1;
					atk.velX = Std.int(atk.velX / 2);
					atk.gravity = 20;
					if( dirIn != 0 ) {
						var fs = atk.facing > 0 ? 1 : -1;   // C +424 0=左→-1
						if( dirIn != fs ) atk.velX = -atk.velX;
						atk.velY = 0;                     // +376=0
						atk.velZ = -400;                  // +348
					}
					if( vIn < 0 ) {
						atk.velX = Std.int(atk.velX / 2);
						atk.velY = 0;
						atk.velZ = -500;
					}
				}
			} else {
				// 146 (L12561-12565): +436=1, +372/=2
				atk.stateArg0 = 1;
				atk.velX = Std.int(atk.velX / 2);
			}
			// 84 追踪飞踢命中即退场 (L12479-12484): +432 = +392?51:13 — 单体一击终结
			if( atk.actionId == Aids.COMBINE_FLY ) {
				if( atk.combineTarget != null ) atk.combineTarget.combineTargetMark = false;
				atk.combineTarget = null;
				atk.setState(atk.airborne ? Aids.GRAB2 : Aids.HIT2);
			}
			// 85 合体命中 → +312=sub_466127 重选未被标敌 (L12486-12489, +320 领队):
			// 池空 → +312==0 → tickState 出口链 combineExit85 (「打完最后不重复敌人即终」)
			if( atk.actionId == Aids.COMBINE_ATTACK && atk.isCombineLeader ) {
				if( atk.combineTarget != null ) atk.combineTarget.combineTargetMark = false;
				var nt = b.pickCombineTarget(atk);
				atk.combineTarget = nt;
				if( nt != null ) nt.combineTargetMark = true;
			}
			// 206 咬命中 → 201 超杀升级 (L12490-12492): tick<10 且命中成立 → +432=201
			if( atk.actionId == Aids.BOSS_SUPER_D && atk.animTick < 10 ) {
				atk.setState(Aids.BOSS_SUPER_A);
			}
		}

		// ==== 受害侧调用 (L12040-12637) ====
		// 强制反应态 (L12263-12271): reqAid≠83 → v22=reqAid; ==112 → +304=攻方 + +440=攻方槽。
		// 防御先行 (v24): 格挡成立 → 走防御支不派 112 (破防 v24=0 则正常落强制支)
		var forced = reqAid != 83;
		if( forced ) {
			var guarding = tgt.actionId == Aids.GUARD && !atk.noGuard;
			if( guarding ) {
				tgt.hurt(reqDmg, atk, type); // 防御支 (含 0x1A 取消/破防转 hurtFull)
				if( tgt.actionId == Aids.GUARD && tgt.subActionId == Aids.GUARD ) forced = false;
			}
		}
		if( forced ) {
			// L12078-12081: reqAid==112 → sub_41EF8A(reqDmg) 直扣 + sub_41F169(+242→+240)
			tgt.hitThisTick = true; // +268=1 (L12097)
			if( reqAid == Aids.COUNTER_VICTIM ) {
				tgt.scriptDamage(reqDmg, atk);
				tgt.throwDmg = Fighter.compressThrow(reqDmg); // +242 = 40%×投 (L40652)
				tgt.projAtk = tgt.throwDmg;
				tgt.heldBy = atk;                             // +304 = a3+32 攻方 (L12269)
				tgt.stateArg0 = reqDir01;                     // +436 = a3+12 方向码 (L12294)
			}
			tgt.setState(reqAid); // +432 = reqAid (L12275)
		} else {
			// 常规受害结算: 命中音/伤害/反应分派全在 hurt/hurtFull (C 仅 sub_407756 一处; 12351-12357)
			tgt.hurt(reqDmg, atk, type);
		}

		// 130→99 配对 (sub_41B990 L19988-20006, +280 标记经 L40982-40986 帧末 pass 驱动):
		// 受害先走常规结算 (a3+48=83 → v22 正常反应), 配对写点覆盖 → +432=113;
		// +304=攻方、+444=0、+340/+344/+352=0、+284/+280=0; aid==113 不清 +474/+475 (a3+28 已 0)
		if( kubikari ) {
			tgt.setState(Aids.VICTIM_KUBIKARI_AIR);
			tgt.throwFrom = atk;   // +304 = 攻方
			tgt.velX = 0; tgt.velY = 0; tgt.decX = 0; // +340/+344/+352
			tgt.animTick = 0;      // +444=0 (提交即 tick1)
			tgt.hitStop = 0; tgt.hitSlide = false;    // a3+28=0 → +474=0 (L12625)
			tgt.holdPending = null;
		}

		// ==== 攻方 +474 尾块 (L12600-12634, a2=0) ====
		// 受害霸体(v26) → 7 不受 ini 门控 (L12619); 其余 HitStop 开且非连打(255) → +474=a3+28;
		// +475 攻方侧: 本 tick 自身也被击中(交换)保留, 否则清 0 (L12632-12634)
		if( armored ) {
			atk.hitStop = 7;
			atk.hitSlide = atk.hitThisTick;
		} else if( Config.hitStop && type != -1 ) {
			atk.hitStop = reqHitstop;
			atk.hitSlide = atk.hitThisTick;
		}
		// 空手按前命中 (+248==0) → 抱持待命 (12405-12417): 徒手/地面/未持人/按前方向
		if( type == 0 && !atk.holdWeapon && !atk.airborne && atk.holding == null && atk.heldBy == null
			&& atk.holdPending == null && tgt.heldBy == null && atk.input != null
			&& dirIn != 0 && dirIn == atk.facing ) {
			atk.holdPending = tgt;
		}
		// 注: 169 人体弹命中第三方时**不改弹体任何字段** (2026-09 勘误)。
		// onHurt 由 Fighter 侧各实扣血路径触发 — 此处不再代发, 否则普通命中双触发 (2026-09 勘正)
	}

	/**
	 * 抱持待命结算 (战斗循环 40969-40976 + sub_41242D/sub_412502 16475-16533):
	 * 目标进入弯腰态 15 → 攻 52/53 (朝向相同=背后抱 53, 美铃体格强制正面 52), 受害 54/55。
	 */
	public static function resolveHolds(b:Battle) {
		for( f in b.fighters ) {
			var t = f.holdPending;
			if( t == null ) continue;
			// C +272 是同 tick 临时标志 (sub_402C05 入口 10371-10374 清零, 命中 12416 置位,
			// 战斗循环 40969-40976 同拍消费): 命中拍受害反应非 15 即放弃, 无等待窗 (旧 40 tick 建模偏差)
			if( f.gone() || t.gone() || t.heldBy != null || t.team == f.team || f.holding != null ) {
				f.holdPending = null;
				continue;
			}
			var st = t.subActionId != t.actionId ? t.subActionId : t.actionId;
			f.holdPending = null; // 一次性消费
			if( st != Aids.HIT_BEND ) continue; // 非弯腰反应 → 仅清 +304 (16480-16486)
			var front = f.facing != t.facing || f.bossType == 1;
			// C 直接写 +432 (sub_41242D/412502), 不经受击管线 — 必须立即落状态:
			// 受害者带 hitStop 时 pending 提交不了, 持人者配对检查 (52↔54) 会立刻超时解散
			f.setStateHard(front ? Aids.HOLD_FRONT : Aids.HOLD_BACK);
			t.setStateHard(front ? Aids.HELD_FRONT2 : Aids.HELD_BACK2);
			t.conMask = 0; t.conX = t.conY = t.conZ = 0; // 54/55 定位走固定抱持, 不吃 57/58 链遗留约束
			t.heldBy = f;
			f.holding = t;
			f.velX = f.velY = f.velZ = 0;
			f.bufX = f.bufY = 0;
			var fdir = f.facing > 0 ? 1 : -1;
			t.wx = f.wx + fdir * 1600;
			t.wy = f.wy;
			t.wz = f.wz;
			t.velX = t.velY = t.velZ = 0;
			t.bufX = t.bufY = 0;
			kd.res.SoundBank.playSe("Tsukami");
		}
	}

	/**
	 * 最终伤害 (sub_448929 L40595-40614):
	 *   dmg = 4×攻方攻击力(+240) / 守方防御值(sub_417924), 背袭(同朝向)防御×85/100, 下限 1。
	 */
	public static function computeDamage(atk:Fighter, tgt:Fighter, atkP:Int):Int {
		var d = defenseStat(tgt, atk.actionId);
		if( atk.facing == tgt.facing ) d = Std.int(d * 85 / 100); // 背袭
		if( atk.dmgMode == 1 ) d = Std.int(d / 2); // +254==1: 防御先/2 (L40605-40606)
		if( d <= 0 ) d = 1;
		if( atk.dmgMode == 2 ) return atkP <= 0 ? 1 : atkP; // +254==2: dmg=atk 不除防
		var dmg = Std.int(4 * atkP / d);
		return dmg <= 0 ? 1 : dmg;
	}

	/**
	 * 招式攻击力 = 动作 tick1 写入 +240 的值 (sub_426990 逐行核对, 无随机数)
	 */
	public static function attackPower(f:Fighter):Int {
		var air = f.airborne;
		return switch( f.actionId ) {
			case Aids.DASH: (f.hasSkill(0x2B) || f.hasSkill(43))
				? Std.int((f.defVal() + Std.int(f.jmpVal() / 2) + Std.int(f.aglVal() / 2)) / 3)
				: f.kickVal();
			case 123, 127: air ? f.kickVal() + Std.int(f.kickVal() * f.jmpVal() / 200) : f.kickVal();
			case 124, 128: air ? f.punchVal() + Std.int(f.punchVal() * f.jmpVal() / 200) : f.punchVal();
			case 129: f.kickVal() + Std.int(f.kickVal() * f.aglVal() * f.jmpVal() / 10000);
			case 130: f.punchVal() + Std.int(f.punchVal() * f.aglVal() * f.jmpVal() / 10000);
			case 125: f.kickVal() + Std.int(f.kickVal() * f.aglVal() / 200);  // 125 奔跑踢 tick1 (27009-27012), 无流派减半
			// 126 奔跑拳 tick1 (27163-27176): 攻方流派1(拳 TY1) 整式减半 — 减半条件是 +195 流派, 非 +188 体格
			case 126: f.type == 1 ? Std.int((f.punchVal() + Std.int(f.punchVal() * f.aglVal() / 200)) / 2)
				: f.punchVal() + Std.int(f.punchVal() * f.aglVal() / 200);
			// 134 近身: 徒手 1.5×拳或腿 (按 +436); 持械 (26558-26611): (拳×1.5×威力词/100+50)/2
			case 134: f.holdWeapon && f.heldWeapon != null
				? Std.int((Std.int(Std.int(f.punchVal() * 3 / 2) * f.heldWeapon.power / 100) + 50) / 2)
				: Std.int((f.stateArg0 == 1 ? f.kickVal() : f.punchVal()) * 3 / 2);
			case 144: air ? Std.int(f.kickVal() * f.jmpVal() / 200) + Std.int(f.kickVal() / 2) : Std.int(f.kickVal() / 2);
			// 145 持械 (29037-29058): 拳×威力词/200 (空中 + 拳×跳力/200); 徒手同型用拳
			case 145: f.holdWeapon && f.heldWeapon != null
				? (air ? Std.int(f.punchVal() * f.jmpVal() / 200) + Std.int(f.punchVal() * f.heldWeapon.power / 200)
					: Std.int(f.punchVal() * f.heldWeapon.power / 200))
				: (air ? Std.int(f.punchVal() * f.jmpVal() / 200) + Std.int(f.punchVal() / 2) : Std.int(f.punchVal() / 2));
			case 146: f.kickVal() + Std.int(f.kickVal() / 10);
			// 148 tick1 (case 0x94 L29578): +240 = sub_41F169(sub_41CCEA(1) 腿) — 腿值 clamp 0..65535
			case 148: Std.int(Math.min(65535, Math.max(0, f.kickVal())));
			// 188 tick1 (case 0xBC L33184-33186): +240 = sub_41F169((sub_417924(3,1)防 + sub_41CA5F(1)敏/2)/2)
			case 188: Std.int(Math.min(65535, Math.max(0, Std.int((f.defVal() + Std.int(f.aglVal() / 2)) / 2))));
			case 155: Std.int(f.kickVal() * 3 / 2) + Std.int(f.kickVal() * f.aglVal() / 200);
			case Aids.TENSATSU_PUNCH: Std.int(f.punchVal() * 3 / 2) + Std.int(f.punchVal() * f.jmpVal() / 200);
			case Aids.BOMB_PUNCH: f.punchVal() + Std.int(f.punchVal() * f.jmpVal() / 100) + Std.int(f.punchVal() / 5);
			case Aids.DOUBLE_CHOP: Std.int(f.punchVal() * 17 / 10) + Std.int(f.punchVal() * f.jmpVal() / 100) + Std.int(f.punchVal() * f.wtVal() / 100);
			case Aids.BRAIN_CHOP: Std.int(f.punchVal() * 3 / 2) + Std.int(f.punchVal() * f.jmpVal() / 100);
			case Aids.HEADBUTT: Std.int(3 * (f.punchVal() + f.kickVal() + f.wtVal()) / 5) + Std.int(f.punchVal() * f.jmpVal() / 200);
			// 178: +240 释放时装 = (投掷者投(sub_4175B4)+受害防(sub_417924))/2 (18077-18081) → projAtk 已载;
			// 179 自鱼雷 tick1 +240 = sub_417924(3,1) = 自身防 (31619-31620)
			case Aids.HUMAN_TORPEDO: f.projAtk > 0 ? f.projAtk : f.punchVal();
			case Aids.SELF_TORPEDO: f.defVal();
			case 165: air ? Std.int(f.punchVal() * f.jmpVal() / 100) + Std.int(f.punchVal() * 7 / 5)
				: Std.int(f.punchVal() * 7 / 5) + Std.int(f.punchVal() * f.aglVal() / 200);
			case 166: Std.int(f.punchVal() * f.aglVal() / 200) + Std.int(f.punchVal() / 3);
			// 57 骑乘/58 投技 tick1 伤害基数 ×投/100 (13809-13813/14444 区): TY0→28/38, 1→27/35, 2→26/30, 3→30/40
			case 57: Std.int((switch( f.type ) { case 1: 27; case 2: 26; case 3: 30; default: 28; }) * f.thwVal() / 100);
			case 58: Std.int((switch( f.type ) { case 1: 35; case 2: 30; case 3: 40; default: 38; }) * f.thwVal() / 100);
			// 150 ハイスピンキック (sub_426990:29628-29644): tick1..11 腿×跳/200+腿/2, tick12+ 腿×跳/200+9×腿/10
			case Aids.HIGH_SPIN_KICK:
				f.animTick >= 12
					? Std.int(f.kickVal() * f.jmpVal() / 200) + Std.int(f.kickVal() * 9 / 10)
					: Std.int(f.kickVal() * f.jmpVal() / 200) + Std.int(f.kickVal() / 2);
			case Aids.TORNADO_ATTACK:
				// 149 トルネードアタック (sub_426990:29596-29621): base = punch*jump/100 + punch; scale = (t-1)*1.3+75
				var scale = (f.animTick - 1) * 1.3 + 75;
				var base = Std.int(f.punchVal() * f.jmpVal() / 100) + f.punchVal();
				Std.int(scale * base / 100);
			// 151/152 (KD.exe.c L29696-29730): 151=腿+腿×跳/200; 152=1.2×拳+拳×跳/100
			case Aids.JUMP_GUILLOTINE: f.kickVal() + Std.int(f.kickVal() * f.jmpVal() / 200);
			case Aids.JUMP_ELBOW: Std.int(f.punchVal() * 6 / 5) + Std.int(f.punchVal() * f.jmpVal() / 100);
			// 97 J·スルー tick1 (case 0x61 L31757-31784): 空中 拳·敏·跳/10000+拳 (+248=2); 地面 拳·敏/200+拳 (+248=3)
			case 97: air
				? Std.int(f.punchVal() * f.aglVal() * f.jmpVal() / 10000) + f.punchVal()
				: Std.int(f.punchVal() * f.aglVal() / 200) + f.punchVal();
			case 160: Std.int(f.punchVal() / 3); // 0xA0 tick1 (L30304-30309): +240=拳/3, +244=-120
			// 187 冲刺翻滚撞墙 tick1 (0xBB L33135-33144): 1.5·拳 + 敏·拳·跳/10000 + (入招时奔跑tick+436)·拳/180
			case 187: Std.int(f.punchVal() * 3 / 2)
				+ Std.int(f.aglVal() * f.punchVal() * f.jmpVal() / 10000)
				+ Std.int(f.stateArg0 * f.punchVal() / 180);
			case 200: 0; // 0xC8 合体瞬移 (L34307-34333): 无 +240 — 伤害在后续 SA=50 合体链
			// 201 BO超杀A (case 0xC9 L34581-34665): t1 写 +240 = 拳×2.5 + 拳×跳力/100 (L34601-34604);
			// 命中结算读 +240 — 旧码漏 case 落 default 只算普通拳
			case Aids.BOSS_SUPER_A: f.projAtk > 0 ? f.projAtk : f.punchVal();
			// 85 合体绝招 tick61 (L28395-28620): 三属性取领队+伙伴均值; TY1→3×拳 TY2→3×腿 TY3→3×投
			// TY4/无流派 → 拳+腿+投之和 (无 ×3); +254=1 防御减半已走 dmgMode
			case Aids.COMBINE_ATTACK: {
				var p = f.partnerTarget != null ? f.partnerTarget : f;
				var pv = Std.int((f.punchVal() + p.punchVal()) / 2);
				var kv = Std.int((f.kickVal() + p.kickVal()) / 2);
				var tv = Std.int((f.thwVal() + p.thwVal()) / 2);
				switch( f.type ) {
					case 1: pv * 3;
					case 2: kv * 3;
					case 3: tv * 3;
					default: pv + kv + tv;
				}
			}
			// 84 追踪飞踢 tick1 +240 (L28277-28302): 飞行者自身属性, TY1→3×拳 TY2→3×腿 TY3→3×投
			// TY4/无流派 → 拳+腿+投之和
			case Aids.COMBINE_FLY: switch( f.type ) {
				case 1: f.punchVal() * 3;
				case 2: f.kickVal() * 3;
				case 3: f.thwVal() * 3;
				default: f.punchVal() + f.kickVal() + f.thwVal();
			}
			case Aids.RYUBI_KICK: f.kickVal() + Std.int(f.kickVal() * f.jmpVal() / 200);
			case Aids.ACTION_STOMP_RAPID: Std.int(f.kickVal() * 12 / 10) + Std.int(f.kickVal() * f.jmpVal() / 200);
			case Aids.CHARGE_PUNCH_RELEASE: Std.int(((6 * f.chargeLevel + 10) * f.punchVal()) / 10) + 2 * f.chargeLevel;
			// 162: +240 由蓄力档持续写入 (L30399-30416): 档1=拳 / 档2=2×拳 / 档3=2.5×拳 (__int64 截断)
			case Aids.AURA_PUNCH_RELEASE: f.chargeLevel >= 3 ? Std.int(f.punchVal() * 2.5) : f.chargeLevel == 2 ? 2 * f.punchVal() : f.punchVal();
			case 157: Std.int(f.kickVal() / 2) + Std.int(f.kickVal() * f.jmpVal() / 200); // 30030-30033
			case 177: f.kickVal();
			case 167: Std.int(Math.max(1, f.level + Std.int(f.aglVal() / 3) + 6 * (f.aglVal() - 80))); // L30970-30974
			case Aids.CANNON_FLIGHT, Aids.CANNON_FLIGHT2: 16; // +240=16 且 +254=2
			case 88: f.projAtk > 0 ? f.projAtk : (f.throwDmg > 0 ? f.throwDmg : f.punchVal());
			case Aids.COUNTER_VICTIM: f.projAtk > 0 ? f.projAtk : f.punchVal(); // 112 弹体: +240=tick1 装的 +242
			case Aids.HIT_GUARD: f.projAtk; // C L14912: 61飞行命中威力为延迟投伤害的两倍。
			case Aids.AIR_DASH_KICK: Std.int(f.punchVal() * 1.5);
			case 132, 139: Std.int(f.kickVal() * 12 / 10) + Std.int(f.kickVal() * f.jmpVal() / 200);
			case 133: Std.int(f.punchVal() * 12 / 10) + Std.int(f.punchVal() * f.jmpVal() / 200);
			// 181/182 连打: tick1 +240=stat×75% (空中 + stat×跳力/200), 收尾重击窗起 ×85% 覆写
			case 181: f.animTick >= [22, 25, 23, 25, 22][f.type] && !air ? Std.int(f.kickVal() * 85 / 100)
				: air ? Std.int(f.kickVal() * f.jmpVal() / 200) + Std.int(f.kickVal() * 3 / 4) : Std.int(f.kickVal() * 3 / 4);
			case 182: f.holdWeapon && f.heldWeapon != null
				? (f.animTick >= 17 ? Std.int(f.punchVal() * f.heldWeapon.power / 150)
					: (air ? Std.int(f.punchVal() * f.jmpVal() / 200) : 0) + Std.int(f.punchVal() * f.heldWeapon.power / 200))
				: f.animTick >= [20, 20, 23, 23, 20][f.type] ? Std.int(f.punchVal() * 85 / 100)
				: air ? Std.int(f.punchVal() * f.jmpVal() / 200) + Std.int(f.punchVal() * 3 / 4) : Std.int(f.punchVal() * 3 / 4);
			case Aids.STUN_BURST: f.projAtk;             // 96: t60 +240=7×maxHp/20 直写 (31741-31743)
			// 135 痉挛体撞人自带攻击数据 (28011-28016): +240=10, +248=2 (hitType 已映射); 89 无此块 → 4×0/def
			case 135: 10;
			case 89: 0;
			case Aids.SPIN_DOWN: 30; // 17 撞墙反弹 tick1 +240=30 直写 (+255=0 不可防走 noGuard)
			// 专用投本体 90/93/101 无 +240 (伤害走 sub_41261C 直扣/受害侧), 不经命中管线
			case 90, 93, 101, 103, 105, 107, 110, 111, 115, 117, 119, 121: 0;
			case 104, 106: 0;
			case 118, 120: f.projAtk > 0 ? f.projAtk : f.throwDmg;
			// 169 人体弹: 对第三方威力 = +240 (tick1=+242, 每 tick +1, 31263/31305; 落地自伤另用 +242)
			case 169: f.projAtk > 0 ? f.projAtk : f.punchVal();

			// 142 武器拳 (27438-27468): 基数 = type1?拳:+508 (+空中×跳/250), ×威力词/100+50, type1 ÷2
			case 142: weaponStrikePower(f);
			// 170/174/175 棒类技 tick1 (31312-31459): 基数恒 +508 (+冲刺+237→敏/250 +空中+392→跳/250),
			// ×威力词/100+50 后按招分档: 170÷2 / 174÷1 / 175÷3
			case 170, 174, 175: poleStrikePower(f);
			case 176: f.weaponVal() > 0 ? f.weaponVal() : f.punchVal();
			// 143/171..198 投掷变体前段 (27696-27701): +240 = 威力词×+508/100 (弹伤害在掷出时另算)
			case 143, 171, 172, 173, 180, 183, 184, 185, 186, 189, 190, 191, 192, 193, 194, 195, 196, 197, 198:
				f.heldWeapon != null ? Std.int(f.heldWeapon.power * f.weaponVal() / 100) : f.punchVal();
			default: f.punchVal();
		};
	}

	/**
	 * 守方防御值 (sub_417924 L18286-18362): 基础 +512, 按受击状态加成:
	 *   44..47 (被抓/抱持) ×175%; 31..43 (受击硬直) ×150%; 135/89 ×75%。
	 */
	public static function defenseStat(t:Fighter, atkAid:Int = 0):Int {
		var d = t.defVal(); // sub_417924: 0x83 低血 / 0x8C 水中
		var a = t.actionId;
		if( a >= 44 && a <= 47 ) {
			if( atkAid == 148 ) d = Std.int(d * 125 / 100);
			else if( atkAid == 177 ) d = d * 2;
			else d = Std.int(d * 175 / 100);
		}
		else if( a >= 31 && a <= 43 ) d = Std.int(d * 150 / 100);
		else if( a == 135 || a == 89 ) d = Std.int(d * 75 / 100);
		return d <= 0 ? 1 : d;
	}

	/**
	 * 段首 memset 扫描 (C +453..460 全清语义): 攻方机推进且当前处于清槽点 → 其全部命中条目重获资格。
	 * 清槽点 = 各攻击/受击撞人 case 的 tick1 memset + 连打系周期 memset (isMemsetTick)。
	 */
	public static function armMemsetClaims(b:Battle) {
		for( i in 0...b.fighters.length ) {
			var mf = b.fighters[i];
			if( mf.machineRan && isMemsetTick(mf) ) {
				for( e in b.lastHit )
					if( e.atkIdx == i ) e.armed = true;
				// +461..468 武器命中位图与 +453..460 同块 memset (L12403-12406 同一登记族)
				var prefix = i + 1;
				var removeWeapons:Array<Int> = null;
				for( k in b.weaponClaims.keys() ) {
					if( (k >> 8) == prefix ) {
						if( removeWeapons == null ) removeWeapons = [];
						removeWeapons.push(k);
					}
				}
				if( removeWeapons != null ) for( k in removeWeapons ) b.weaponClaims.remove(k);
			}
		}
	}

	/** +453[槽]=-1 定向永久封锁 (112 飞行体不命中投掷者): 写封锁条目, 攻方 memset tick 才解 */
	public static function blockHitPair(b:Battle, atk:Fighter, tgt:Fighter) {
		var ai = b.fighters.indexOf(atk);
		b.lastHit.set(Battle.pairKey(ai, b.fighters.indexOf(tgt)),
			{ serial: atk.actionSerial, until: 0, armed: false, atkIdx: ai });
	}

	public static function claimHit(b:Battle, atk:Fighter, tgt:Fighter):Bool {
		var ai = b.fighters.indexOf(atk);
		var key = Battle.pairKey(ai, b.fighters.indexOf(tgt));
		var e = b.lastHit.get(key);
		if( e != null ) {
			if( e.until > b.tick ) return false; // 真冷却 (+452 数值递减窗)
			// 动作域封锁 255: 即使换了动作也保持, 仅 memset tick (armed) 重发资格
			if( e.until <= 0 && !e.armed ) return false;
		}
		var cd = cooldownOf(atk);
		b.lastHit.set(key, { serial: atk.actionSerial, until: cd > 0 ? b.tick + cd : 0, armed: false, atkIdx: ai });
		return true;
	}

	/** 武器攻击基数 (sub_426990 case 0x8E 27438-27468):
	 *  基数 = type1?拳(+502):武器(+508), 空中 +跳×基数/250; ×武器威力词(+190)/100 + 50; type1 再 ÷2。 */
	static function weaponStrikePower(f:Fighter):Int {
		var w = f.heldWeapon;
		var t = w != null ? w.wtype : 0;
		var base = t == 1 ? f.punchVal() : f.weaponVal();
		if( f.dashFlag ) base += Std.int(f.aglVal() * base / 250); // +237 冲刺加成 (L27441; 170/174/175 同式 L31317 区)
		if( f.airborne ) base += Std.int(f.jmpVal() * base / 250);
		if( w == null ) return base;
		var d = Std.int(base * w.power / 100) + 50;
		return t == 1 ? Std.int(d / 2) : d;
	}

	/** 170/174/175 棒类武器技威力 (L31312-31459): 基数恒 +508 不分武器类型,
	 * +237 冲刺 +base×敏/250、+392 空中 +base×跳/250; ×威力词/100+50 后 170÷2/174÷1/175÷3。 */
	static function poleStrikePower(f:Fighter):Int {
		var w = f.heldWeapon;
		var base = f.weaponVal();
		if( f.dashFlag ) base += Std.int(f.aglVal() * base / 250);
		if( f.airborne ) base += Std.int(f.jmpVal() * base / 250);
		if( w == null ) return base;
		var d = Std.int(base * w.power / 100) + 50;
		return f.actionId == 170 ? Std.int(d / 2) : f.actionId == 175 ? Std.int(d / 3) : d;
	}

	/** 连打/多段系段首 memset 判定 (145 变体差近似取默认周期)。仅当本 tick 提交机推进过
	 * (冻结中段机停 L12652, memset 不执行); 置 armed 的时点在 tickBattle 统一扫, 命中时消耗。 */
	public static function isMemsetTick(atk:Fighter):Bool {
		var t = atk.animTick;
		var aid = atk.actionId;
		// tick1 memset 组 (各攻击 case 入口 25797/26169/26901/26959/27997 区 + 受击撞人 17-25/61
		// 15040/15051/15074/14914 + 特技支 13342): 全部近战招 123..205 与下列 <123 攻击者
		if( t == 1 && ((aid >= 123 && aid <= 206)
			|| (aid >= 17 && aid <= 25) || aid == 61 || aid == 85 || aid == 86 || aid == 88 || aid == 91 || aid == 96 || aid == 97
			|| aid == Aids.COUNTER_VICTIM // 112 t1 memset +453/+461 (L32016-32017)
			|| (aid == Aids.DASH && (atk.hasSkill(0x2B) || atk.hasSkill(43)))) )
			return true;
		// 连打系周期 memset
		return switch( aid ) {
			case Aids.DASH: (atk.hasSkill(0x2B) || atk.hasSkill(43)) && t % 6 == 0;
			case 144: t % 4 == 0;
			case 145: atk.holdWeapon ? (t - 4) % 6 == 0  // 持械支 L29434-29438: {4,10,16,22,28}
				: switch( atk.type ) { case 1: t == 4 || t == 11 || t == 18; case 4: t == 4 || t == 10 || t == 16; default: t % 4 == 0; }; // TY1 29091 TY4 29297 余 %4
			case 148: t % 8 == 0; // 0x94 29586-29590
			case 188: t % 10 == 0; // 0xBC L33190-33194
			case 157: (t - 1) % 3 == 0; // 0x9D 30070-30074
			case 160: (t - 1) % 4 == 0; // 0xA0 30329-30338
			case 168: (t - 1) % 4 == 0; // 0xA8 31057-31061
			case Aids.TORNADO_ATTACK: (t - 1) % 12 == 0; // sub_426990:29618
			// 147 无周期 memset: 0x93 memset 仅 tick1 块 (L29548-29551, 上方 123..206 组已盖);
			// 重击间隔走 +452=12 (cooldownOf)
			case 150: t == 12 || (t < 12 && t % 4 == 0);
			case 166: t == 2 || t == 8 || t == 16 || t == 22;
			case 126: atk.type == 1 && t == 10; // TY1 二段 memset L27268
			case 177: (t - 1) % 6 == 0; // 0xB1 31574-31578
			case 178, 179: t > 8 && t % 8 == 0; // 0xB2/0xB3 周期 memset: t>8 && %8==0 → {16,24,32..} (31609-31612/31640-31646)
			case 181: atk.type == 2 ? (t == 4 || t == 11 || t == 18) : t % 4 == 0;
			// 182 memset 实测 (34779/34864/34952/35039): TY0 {4,12,22}, TY1 {4,11,18}, TY2/3 {4,12,23}; 持械支 {4,10,17} (35127)
			case 182: atk.holdWeapon ? (t == 4 || t == 10 || t == 17)
				: switch( atk.type ) { case 0: t == 4 || t == 12 || t == 22; case 1: t == 4 || t == 11 || t == 18; default: t == 4 || t == 12 || t == 23; };
			default: false;
		};
	}

	public static function cooldownOf(atk:Fighter):Int {
		var bo23 = atk.bossType == 2 || atk.bossType == 3;
		return switch( atk.actionId ) {
			case 147: 12;
			case 204: 5;
			case 205: 8;
			case 154: bo23 ? 8 : 0;
			case 155: bo23 ? 5 : 0;
			case 156: bo23 ? 10 : 0;
			case 202: bo23 ? 8 : 0;
			case 57, 58: 0; // C 无 +452 冷却: tick1 预写受害+242, 受害侧 59/60 脚本按 TY 定时交付 (13810/14445)
			default: 0;
		};
	}

	/**
	 * 击飞类型 (a3+4 = 攻方 +248, 命中时随攻击数据传给受害者分派表; 逐招锚点见 docs/logic.md §3.6)。
	 */
	public static function hitType(atk:Fighter):Int {
		if( atk.actionId == Aids.DASH && (atk.hasSkill(0x2B) || atk.hasSkill(43)) ) return 0;
		return switch( atk.actionId ) {
			case 123, 124, 127, 128, 132, 133, 139, 142, 157, 174, 175, 176, 198, 200, 88: 0;
			case 162: atk.chargeLevel >= 3 ? 1 : atk.chargeLevel == 2 ? 3 : 2; // +248 蓄力档写入持续 (L30399-30415): 档1→2/档2→3/档3→1
			case 131, 134, 140, 141, 146, 147, 149, 150, 151, Aids.COMBINE_FLY, 167, 169: 1;
			case 163: atk.chargeLevel >= 5 ? 3 : 1;
			case 154: (atk.bossType == 2 || atk.bossType == 3) ? 12 : 1;
			case 129, 130, 135, 61, 89, 161, 187, 118, 120, Aids.STUN_BURST, Aids.COUNTER_VICTIM: 2; // 96/112 +248=2 (31745/32005)
			case 159: (atk.actionId == Aids.DASH || atk.subActionId == Aids.DASH || atk.type == 3) ? 3 : 2;
			case 97: atk.airborne ? 2 : 3;
			case 164: (atk.actionId == Aids.RUN || atk.subActionId == Aids.RUN || Math.abs(atk.velX) > 200) ? 3 : 2;
			case 125, 126, 155, 165: (atk.bossType == 2 || atk.bossType == 3) ? 0 : 3;
			case 158: 3;
			case 17: 4;
			case 23: 14;
			case 24: 15;
			case 25: 16;
			case 85: switch( atk.type ) { case 1: 10; case 2: 7; case 3: 8; case 4: 9; default: 6; }
			case 152: 17;
			case 156: 5;
			case 201: 7;
			case 204: atk.stateArg0 == 2 ? 3 : 2;
			case 206: 0;
			// 178/179 鱼雷 tick1 +248=-1 (31598/31622): 滑行体连打, 周期 memset 每 8t 重发资格
			case 144, 145, 148, 160, 168, 170, 177, 178, 179, 188: -1;
			// 武器投掷变体前段共享落合 case (L27672-27702): +248=0 统一 (143/171/172/173/180/183-186/189-198);
			// 弹伤害走武器对象 +195=5 另算
			case 143, 171, 172, 173, 180, 183, 184, 185, 186, 189, 190, 191, 192, 193, 194, 195, 196, 197: 0;
			case 166: atk.animTick >= 22 ? 2 : -1;
			// 连打: tick1 写 +248=255(连打) → 前段无停顿/轻击分级; 收尾重击相位起写 0
			case 181: atk.animTick >= [22, 25, 23, 25, 22][atk.type] ? 0 : -1;
			case 182: atk.holdWeapon ? (atk.animTick >= 17 ? 0 : -1)
				: atk.animTick >= [22, 20, 23, 23, 22][atk.type] ? 0 : -1;
			case 91: atk.animTick >= 113 ? 1 : atk.animTick >= 75 ? 3 : 2;
			default: 0;
		}
	}
}
