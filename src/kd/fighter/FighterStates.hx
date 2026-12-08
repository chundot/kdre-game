package kd.fighter;

import kd.fighter.Aids;
import kd.fighter.SeqTable;
import kd.core.Rnd;

/**
 * Fighter 状态机 tick、出招收尾与状态入口逻辑。
 * 从 Fighter.hx 拆出，状态迁移规则与字段读写语义与 Fighter 一致。
 */
class FighterStates {
	/** 状态计时器/退出 (sub_4097FE 各 case 的 tick 逻辑) */
	public static function tickState(ch:Fighter) {
		// 死亡前置 (13069-13076): 44..47 且 hp==0 → 78/79 (写 +432 下 tick 提交, 跳过本态处理)。
		// C 门是 hp 非旗标; dead 在此置位 = 死亡链入场 (+177 同效), hp0 站立/其它反应态不路由
		if( ch.hp <= 0 ) {
			switch( ch.actionId ) {
				case Aids.HELD_FRONT, Aids.HELD_BEHIND: ch.dead = true; ch.setState(Aids.DEAD_PRONE); return;
				case Aids.HELD_SIDE, Aids.HELD_SIDE2: ch.dead = true; ch.setState(Aids.DEAD_SUPINE); return;
				default:
			}
		}
		switch( ch.actionId ) {
			case Aids.READY:
				// 0 开战准备待机 (16325-16375): 120 tick 倒计时, tick>=120 → SA=4 (IDLE_WINK)
				if( ch.animTick >= 120 ) ch.setState(Aids.IDLE_WINK);
			case Aids.SPAWN_WAIT:
				// 1 入场/复活待机 (16302-16322): +176=tick/2%2 本体闪烁 (影子常显), 无输入使能不可行动;
				// tick>=120 → SA=+392?51:4 且 +178=1/+177=0/+176=0 — 可行动当帧无敌与闪烁同灭
				ch.combineHidden = (Std.int(ch.animTick / 2) % 2) == 1;
				if( ch.animTick >= 120 ) {
					ch.combineHidden = false;
					ch.invuln = 0;
					ch.setState(ch.airborne ? Aids.GRAB2 : Aids.IDLE_WINK);
				}
			case Aids.IDLE, Aids.IDLE_WINK, Aids.IDLE_LOOK, Aids.WALK:
				ch.dashFlag = false; // case3 L13141 / case4/5 L13161 每 tick 清 +237
				if( ch.actionId != Aids.WALK ) ch.runTimer = 0; // +448 清零点仅 3/4/5 (13136/13162), 走 6 保留增益
				// 4/5 眨眼/转头: tick>60 → SA=3 (状态表 465/466 行); 投技(58 TY1/TY3)/连打(144/145)/持人打断出口皆入 4, 无此出口则永卡喘气态
				if( ch.actionId != Aids.IDLE && ch.actionId != Aids.WALK && ch.animTick > 60 ) ch.setState(Aids.IDLE);
				if( ch.animTick > 240 ) ch.animTick = 0;
			case Aids.LAND: // 11 急停: tick≥30 → 3 (13509-13516)
				ch.dashFlag = false;
				ch.runTimer = 0; // +448 清零 (L13489)
				if( ch.animTick >= 30 ) ch.setState(Aids.IDLE);
			case Aids.HIT1, Aids.HIT2: // 12/13: tick>6 → 3；+237 落地不清 (C 仅 3/4/5/急停/重置清)
				if( ch.actionId == Aids.HIT2 ) ch.runTimer = 0; // +448 仅 13 清 (L13398), 12 不清
				if( ch.animTick >= 7 ) ch.setState(Aids.IDLE);
			case Aids.KNOCKBACK_L: // 14 腹击预备: tick>15 → 3
				if( ch.animTick >= 16 ) ch.setState(Aids.IDLE);
			case Aids.HIT_BEND: // 15 腹击弯腰: tick>120 → 3
				if( ch.animTick >= 120 ) ch.setState(Aids.IDLE);
			case Aids.HIT_GUARD: // 61 被抓反弹 (14905-14944): 事件驱动
				// +436==0 飞行中 (F49); +436==1 (落地置位) → 打击事件: F28+音+反受伤 (14932); +436==2 && tick>10 → 45 俯卧 (14939-14943)
				if( ch.stateArg0 == 0 ) {
					ch.frameOverride = 49;
				} else if( ch.stateArg0 == 1 ) {
					ch.stateArg0 = 2;
					ch.animTick = 2;
					ch.velX = -Std.int(ch.velX / 2);
					ch.frameOverride = 28;
					var src = ch.throwFrom != null ? ch.throwFrom : (ch.battle != null && ch.stateArg1 >= 0 && ch.stateArg1 < ch.battle.fighters.length ? ch.battle.fighters[ch.stateArg1] : null);
					if( ch.throwDmg > 0 ) {
						ch.scriptDamage(ch.throwDmg, src, "Hit03");
						ch.throwDmg = 0;
					} else {
						kd.res.SoundBank.playSe("Hit03");
					}
					if( ch.airborne ) {
						ch.heldBy = null;
						ch.setState(Aids.LAUNCH_RECOVER); // C L14933-14936: 空中撞击继续击飞，地面等待转俯卧。
					}
				} else if( ch.stateArg0 == 2 ) {
					ch.frameOverride = 28;
					if( ch.animTick > 10 ) {
						ch.frameOverride = -1;
						ch.stateArg0 = 0;
						ch.setState(Aids.HELD_SIDE); // 45 俯卧
					}
				}
			case Aids.SHOCK1, Aids.SHOCK2:
				// 62/63 触电/摇耍共用 (13755-13811): tick1 强制受害 135/89 痉挛并释放; tick≥30 → 4
				if( ch.animTick == 1 && ch.holding != null ) {
					var t = ch.holding;
					if( ch.actionId == Aids.SHOCK1 ) ch.facing = -ch.facing; // 62 自身转身
					t.heldBy = null;
					t.conMask = 0;
					ch.holding = null;
					t.setState(ch.actionId == Aids.SHOCK1 ? Aids.CONVULSE : Aids.CONVULSE2); // 135/89: 走动方向=受害者自身朝向 (tickState 每 tick 重写)
				}
				if( ch.animTick >= 30 ) ch.setState(Aids.IDLE_WINK);
			case Aids.HOLD_FRONT, Aids.HOLD_BACK:
				// 52/53 持人 (15642-15671): 配对破坏 (目标非 54/55) → 强制下帧超时; >120 → 4+释放
				if( ch.holding == null || ch.holding.heldBy != ch
					|| (ch.actionId == Aids.HOLD_FRONT ? ch.holding.actionId != Aids.HELD_FRONT2 : ch.holding.actionId != Aids.HELD_BACK2) )
					ch.animTick = 121;
				if( ch.animTick > 120 ) {
					ch.dropHeld();
					ch.setState(Aids.IDLE); // C SA=3 (15666-15671)
				}
			case Aids.HOLD_CARRY:
				// 56 举头顶 (13258-13283): 目标动作≠55 或脱离 → 释放+SA=6(行走)
				if( ch.holding == null || ch.holding.heldBy != ch || ch.holding.actionId != Aids.HELD_BACK2 ) {
					ch.dropHeld();
					ch.setState(Aids.WALK);
				}
			case Aids.HELD_FRONT2, Aids.HELD_BACK2:
				// 54/55 被持 (15673-15730): 无挣脱输入; 持人者释放/超时 >120 → 75 (55 超时清自身约束 15718-15721)
				if( ch.heldBy == null || ch.heldBy.holding != ch || ch.animTick > 120 ) {
					if( ch.heldBy != null ) ch.heldBy.holding = null;
					ch.heldBy = null;
					ch.conMask = 0;
					ch.setState(Aids.HOLD_WAIT);
				}
			case Aids.CONVULSE, Aids.CONVULSE2:
				// 135/89 痉挛 (27990-28043): 每 tick 恒写位移 = 自身朝向 ±180 (L28006, 恒速踉跄无摩擦衰减 —
				// 旧实现仅 tick1 写一次+减速度 → 半途停住"原地跑"); 帧 36/37(135)·36/38(89) 每 10 tick 交替 (SeqTable);
				// 135 tick1 清命中冷却+攻击数据 +240=10/+248=2 (28011-28016, 89 无此块 → attackPower/hitType 查表);
				// 出口 tick>240(135) / >120(89) → 42 倒地翻滚 (+436=朝向, onEnterState 按 velX 推导同向)
				ch.velX = ch.facing > 0 ? 180 : -180;
				ch.decX = 0;
				if( ch.animTick == 1 ) {
					ch.gravity = 0;
					ch.airborne = false;
				}
				if( ch.animTick > (ch.actionId == Aids.CONVULSE ? 240 : 120) ) ch.setState(Aids.ROLL_SLAM);
			case Aids.THROW_SCREW: // 90 スクリューＰＰ (30116-30190): tick1 伤害基数→受害+242, 腾空 vz=-1200;
				// 受害脱链 → SA=50; 帧 90..94 循环; 弹开段(stateArg0≠0) F25 + 已由落地链释放
				if( ch.animTick == 1 ) {
					if( ch.holding != null ) {
						var d = Std.int(ch.thw * (switch( ch.type ) { case 1: 40; case 2: 35; case 3: 50; case 4: 55; default: 45; }) / 100) + 10;
						if( ch.grab258 == 1 ) d = Std.int(d * 12 / 10) else if( ch.grab258 == 2 ) d = Std.int(d / 2);
						ch.holding.throwDmg = Fighter.compressThrow(d); // sub_41EF8A 压缩 (30156-30157)
					}
					ch.velX = 0; ch.velY = 0; ch.decX = 0; ch.decY = 0; ch.bufX = 0; ch.bufY = 0;
					ch.velZ = -1200; ch.gravity = 30; ch.airborne = true;
					ch.stateArg0 = 0;
					kd.res.SoundBank.playSe("Special04");
				} else if( ch.holding != null && ch.holding.actionId != Aids.VICTIM_SCREW ) {
					ch.dropHeld(); // 受害脱链 (30183-30188) → SA=50
					ch.setState(Aids.GRAB1);
				}
				if( ch.stateArg0 != 0 ) {
					ch.frameOverride = 25; // +436≠0 → F25 (30171-30175)
					// +304=0 释放 (30171-30175): C 只清攻方侧 — 受害保留回引直至自身二落 → 44
					if( ch.animTick >= 2 && ch.holding != null ) ch.holding = null;
				}
			case Aids.THROW_SPIKE: // 93 ひのたまスパイク (31070-31201): tick1 拳/3+10→受害+242;
				// tick16 跳起 vz=-700; tick36 +436=1 释放受害(Special11); <36 失链 → 50/4; 落地 default → 13
				if( ch.animTick == 1 ) {
					if( ch.holding != null ) {
						var d = Std.int(ch.punch / 3) + 10; // TY 段被 L31103 无条件覆盖 = 死代码
						if( ch.grab258 == 1 ) d = Std.int(d * 12 / 10) else if( ch.grab258 == 2 ) d = Std.int(d / 2);
						ch.holding.throwDmg = Fighter.compressThrow(d);
					}
					ch.velX = 0; ch.velY = 0; ch.decX = 0; ch.decY = 0; ch.bufX = 0; ch.bufY = 0;
					ch.stateArg0 = 0;
				} else if( ch.holding != null && ch.holding.actionId != Aids.VICTIM_SPIKE ) {
					ch.holding.heldBy = null; // 攻侧 +304=0 (31117-31122); 受害保持 111 翻滚
					ch.holding.conMask = 0;
					ch.holding = null;
				}
				if( ch.animTick == 16 ) {
					ch.velZ = -700; ch.gravity = 30; ch.airborne = true;
					kd.res.SoundBank.playSe("Jump");
				}
				if( ch.animTick == 36 && ch.stateArg0 == 0 ) {
					ch.stateArg0 = 1; // +436=1: 受害侧检测 → 169
					ch.holding = null; // +304=0 释放 (31186-31191); 受害 heldBy 保留至其 tick 检测
					kd.res.SoundBank.playSe("Special11");
				}
				if( ch.animTick > 1 && ch.animTick < 36 && ch.holding == null )
					ch.setState(ch.airborne ? Aids.GRAB1 : Aids.IDLE_WINK); // +392?50:4 (31193-31200)
			case Aids.FACE_GRAB: // 102 あんますぺしゃる (0x66 33056-33088): 特技 0x30 踢树抓脸
				ch.specialOverlay = false;
				if( ch.animTick == 1 && ch.holding != null )
					ch.holding.throwDmg = Fighter.compressThrow(Std.int(ch.kickVal() / 25)); // sub_41CCEA(1)/25 → +242
				if( ch.animTick >= 5 ) {
					var ph = Std.int((ch.animTick - 5) / 3) % 2;
					ch.frameOverride = ph + 212;
					if( (ch.animTick - 5) % 6 == 3 && ch.holding != null )
						ch.holding.scriptDamage(ch.holding.throwDmg, ch, "Hit02"); // dword_4B9A10
				} else ch.frameOverride = 6;
				if( ch.animTick >= 28 || ch.holding == null
					|| (ch.animTick >= 2 && ch.holding.actionId != Aids.VICTIM_FACE_GRAB
						&& ch.holding.subActionId != Aids.VICTIM_FACE_GRAB) ) {
					ch.holding = null; // +304=0 (33085-33086); 受害自行解链
					ch.setState(Aids.IDLE);
				}
			case Aids.THROW_TRIPLE: // 101 さんれんぱんち (32525-32620): tick1 拳×12/100→+242, tick40 重基数拳×18/100;
				// 无速度/无 SE (打击音在受害侧); tick41 释放, tick61 → 3
				if( ch.animTick == 1 && ch.holding != null ) {
					var d = Std.int(12 * ch.punch / 100);
					if( ch.grab258 == 1 ) d = Std.int(d * 12 / 10) else if( ch.grab258 == 2 ) d = Std.int(d / 2);
					ch.holding.throwDmg = Fighter.compressThrow(d);
				}
				if( ch.animTick == 40 && ch.holding != null ) {
					var d = Std.int(18 * ch.punch / 100);
					if( ch.grab258 == 1 ) d = Std.int(d * 12 / 10) else if( ch.grab258 == 2 ) d = Std.int(d / 2);
					ch.holding.throwDmg = Fighter.compressThrow(d);
				}
				if( ch.animTick >= 2 && ch.animTick <= 41 && ch.holding != null && ch.holding.actionId != Aids.VICTIM_TRIPLE ) {
					ch.dropHeld(); // 窗口期受害脱链 → SA=3 (32541-32545)
					ch.setState(Aids.IDLE);
				}
				if( ch.animTick == 41 && ch.holding != null ) ch.holding = null; // +304=0 (32602-32605), 受害 tick41 自击飞
				if( ch.animTick >= 61 ) { ch.dropHeld(); ch.setState(Aids.IDLE); } // (32606-32611)
			case Aids.THROW_SHOULDER: // 103 おんそくなげ (case 'g' 33217-33350)
				if( ch.animTick == 1 ) {
					ch.velX = ch.velY = 0; ch.decX = ch.decY = 0; ch.bufX = ch.bufY = 0;
					ch.stateArg0 = 0;
					if( ch.holding != null )
						ch.holding.throwDmg = Fighter.compressThrow(ch.grabMod258(ch.throwPct(false, 35, 32, 31, 40), 0));
				}
				if( ch.animTick > 1 && ch.animTick < 16 && (ch.holding == null || ch.holding.actionId != Aids.VICTIM_SHOULDER) ) {
					ch.holding = null;
					ch.setState(Aids.IDLE); // SA=3 (33328-33334)
				} else if( ch.holding != null && ch.holding.actionId == Aids.VICTIM_SHOULDER ) {
					if( ch.animTick < 6 ) ch.worldSnap(ch.holding, -1300, -800, false, 15);
					else if( ch.animTick < 12 ) ch.worldSnap(ch.holding, -1400, -900, false, 15);
					else if( ch.animTick < 16 ) ch.worldSnap(ch.holding, 1100, -1200, true, 17);
				}
				if( ch.animTick == 12 ) kd.res.SoundBank.playSe("Karaburi");
				if( ch.animTick == 16 ) {
					ch.facing = -ch.facing;
					ch.holding = null; // +304=0, 受害 heldBy 留到其 t16
				}
				if( ch.animTick >= 20 ) ch.setState(Aids.HIT1);
			case Aids.THROW_SPIN: // 104 だぶるすくりゅー (case 'h' 33374-33492)
				if( ch.animTick == 1 ) {
					kd.res.SoundBank.playSe("Special01");
					if( ch.holding != null ) {
						ch.holding.throwDmg = Fighter.compressThrow(ch.grabMod258(ch.throwPct(false, 40, 37, 36, 50), 1));
						ch.holding.projAtk = 2 * ch.defVal() + ch.level + ch.holding.level; // +240 (33420-33426)
					}
				}
				if( ch.animTick > 2 && ch.animTick < 61 && (ch.holding == null || ch.holding.actionId != Aids.VICTIM_SPIN) ) {
					ch.holding = null;
					ch.setState(ch.airborne ? Aids.GRAB1 : Aids.HIT1);
				} else if( ch.animTick < 61 && ch.holding != null && ch.holding.actionId == Aids.VICTIM_SPIN ) {
					var ph = Std.int(ch.animTick / 5) % 4;
					ch.velX = ch.fwdVel(300);
					ch.bufX = ch.velX;
					ch.frameOverride = ph + 253;
					var ox = (ph == 1 || ph == 2) ? 400 : -400;
					var oz = ph >= 2 ? -800 : 0;
					ch.worldSnap(ch.holding, ox, oz, true, ph + 63);
				} else if( ch.animTick == 61 ) {
					kd.res.SoundBank.playSe("Hit02");
					ch.holding = null;
					ch.velX = ch.backVel(150);
					ch.bufX = 0; ch.decX = 0;
					ch.velZ = -400; ch.gravity = 30; ch.airborne = true;
					ch.frameOverride = 6;
				} else if( ch.animTick == 65 ) ch.frameOverride = 25;
			case Aids.THROW_HUG: // 105 ごーじゃすぱんち (case 'i' 33536-33633)
				if( ch.animTick == 1 && ch.holding != null )
					ch.holding.throwDmg = Fighter.compressThrow(ch.grabMod258(ch.throwPct(true, 35, 32, 31, 40), 2));
				if( ch.animTick > 2 && ch.animTick < 58 && (ch.holding == null || ch.holding.actionId != Aids.VICTIM_HUG) ) {
					ch.holding = null;
					ch.setState(Aids.IDLE_WINK);
				}
				if( ch.animTick == 6 ) kd.res.SoundBank.playSe("Tsukitobasi");
				if( ch.animTick == 58 ) ch.holding = null;
				if( ch.animTick >= 90 ) ch.setState(Aids.IDLE_WINK);
			case Aids.THROW_WINDMILL: // 106 ころころどん (case 'j' 33740-33841)
				if( ch.animTick == 1 ) {
					ch.stateArg0 = 0;
					ch.velX = ch.velY = ch.velZ = 0; ch.decX = ch.decY = 0; ch.bufX = ch.bufY = 0; ch.gravity = 0;
					kd.res.SoundBank.playSe("Sliding");
					if( ch.holding != null ) {
						ch.holding.throwDmg = Fighter.compressThrow(ch.grabMod258(ch.throwPct(false, 35, 35, 30, 45), 2));
						ch.holding.projAtk = ch.thwVal() + ch.defVal() + ch.holding.level;
					}
				}
				if( ch.animTick > 1 && ch.stateArg0 == 0 && (ch.holding == null || ch.holding.actionId != Aids.VICTIM_WINDMILL) ) {
					ch.holding = null;
					ch.setState(Aids.IDLE_WINK);
				}
				if( ch.animTick < 50 ) {
					ch.velX = ch.fwdVel(200);
					ch.bufX = ch.velX;
				}
				if( ch.animTick == 50 ) kd.res.SoundBank.playSe("Tsukitobasi");
				if( ch.animTick == 54 ) {
					ch.stateArg0 = 1;
					kd.res.SoundBank.playSe("Special01");
					ch.holding = null;
				}
				if( ch.animTick >= 88 ) { ch.holding = null; ch.setState(Aids.IDLE_WINK); }
			case Aids.THROW_PIN: // 107 すーぱーげんこつ (case 'k' 33901-34028)
				if( ch.animTick == 1 ) {
					ch.stateArg0 = 0;
					ch.airborne = true;
					ch.throwDmg = Fighter.compressThrow(ch.grabMod258(ch.throwPct(true, 20, 25, 15, 17), 2));
					if( ch.holding != null ) ch.holding.throwDmg = ch.throwDmg;
				}
				if( ch.animTick > 1 && ch.animTick < 86 && (ch.holding == null || ch.holding.actionId != Aids.VICTIM_PIN) ) {
					ch.holding = null;
					ch.velX = ch.backVel(200);
					ch.velZ = -300; ch.gravity = 30; ch.airborne = true;
					ch.setState(Aids.GRAB1);
				} else if( ch.animTick < 86 && ch.holding != null && ch.holding.actionId == Aids.VICTIM_PIN ) {
					ch.wx = ch.holding.wx;
					ch.wy = ch.holding.wy;
					ch.wz = ch.holding.wz - 2000; // (1,0,1,0,1,-20)
					ch.velX = ch.velY = ch.velZ = 0; ch.gravity = 0; ch.airborne = true;
					if( ch.animTick == 6 ) ch.facing = ch.holding.facing > 0 ? 1 : -1;
					if( ch.animTick >= 6 && ch.animTick < 66 && (ch.animTick - 6) % 10 == 0 ) {
						var chip = Std.int(ch.throwDmg / 6);
						if( chip < 1 ) chip = 1;
						ch.holding.scriptDamage(chip, ch, "Hit08");
					}
				}
				if( ch.animTick == 86 && ch.holding != null ) {
					kd.res.SoundBank.playSe("Hit02");
					ch.holding.scriptDamage(ch.throwDmg, ch, null);
					ch.holding = null;
					ch.gravity = 0;
				}
				if( ch.animTick == 96 ) {
					ch.velX = ch.backVel(200);
					ch.velZ = -300; ch.gravity = 30; ch.airborne = true;
				}
			case Aids.THROW_OVERHEAD: // 108 同 93 链: tick16 跳, tick36 释放 → 122 → 169
				if( ch.animTick == 1 ) {
					if( ch.holding != null ) {
						var d = Std.int(ch.punchVal() / 3) + 10;
						if( ch.grab258 == 1 ) d = Std.int(d * 12 / 10) else if( ch.grab258 == 2 ) d = Std.int(d / 2);
						ch.holding.throwDmg = d > 0 ? d : 1;
					}
					ch.stateArg0 = 0;
				} else if( ch.holding != null && ch.holding.actionId != Aids.VICTIM_OVERHEAD ) {
					ch.holding.heldBy = null;
					ch.holding.conMask = 0;
					ch.holding = null;
				}
				if( ch.animTick == 16 ) { ch.velZ = -700; ch.gravity = 30; ch.airborne = true; kd.res.SoundBank.playSe("Jump"); }
				if( ch.animTick == 36 && ch.stateArg0 == 0 ) {
					ch.stateArg0 = 1;
					ch.holding = null;
					kd.res.SoundBank.playSe("Special11");
				}
				if( ch.animTick > 1 && ch.animTick < 36 && ch.holding == null )
					ch.setState(ch.airborne ? Aids.GRAB1 : Aids.IDLE_WINK);
			case Aids.VICTIM_SCREW: // 110 (30191-30264): 无约束, 自写 +372 环绕攻体; 首落扣血弹开 (落地链)
				if( ch.animTick == 1 ) {
					ch.velX = 0; ch.velY = 0; ch.decX = 0; ch.decY = 0; ch.bufX = 0; ch.bufY = 0;
					ch.velZ = -1200; ch.gravity = 30; ch.airborne = true;
					ch.stateArg0 = 0;
					ch.conMask = 0; // 清约束, 不走吸附 (30207)
				}
				if( ch.heldBy != null ) {
					if( ch.stateArg0 != 0 ) {
						ch.frameOverride = 17; // +436≠0 → F17 (30211-30214)
					} else {
						var atk = ch.heldBy;
						var phase = Std.int(ch.animTick / 4) % 5;
						ch.facing = atk.facing; // +424 跟随攻朝向 (30225-30239)
						// 每 tick +372 = 目标x − 我x (30254-30255): 相位0 攻后 8px, 相位3 攻前 8px
						if( phase == 0 ) ch.velX = (atk.wx - (atk.facing > 0 ? 800 : -800)) - ch.wx;
						else if( phase == 3 ) ch.velX = (atk.wx + (atk.facing > 0 ? 800 : -800)) - ch.wx;
						else ch.velX = 0;
					}
				} else {
					// 无 +304: 清约束+速度 → 50/3 (30258-30263)
					ch.conMask = 0;
					ch.velX = 0; ch.decX = 0; ch.velY = 0; ch.decY = 0;
					ch.setState(ch.airborne ? Aids.GRAB1 : Aids.IDLE);
				}
			case Aids.VICTIM_SPIKE: // 111 (31202-31252): 约束(1,-16,1,0,0,0) 吸附攻前, tick6 自行起跳 vz=-700;
				// 攻 93 tick36(+436=1) → 169; 攻≠93 → 清约束保持翻滚; 落地 default → 13
				// (C tick1 的 +392=1 是"免离地转下落"豁免 — 复刻地表吸附无此路径, 置空中会立即误判落地)
				if( ch.animTick == 1 ) {
					ch.velX = 0; ch.velY = 0; ch.decX = 0; ch.decY = 0; ch.bufX = 0; ch.bufY = 0;
					ch.conMask = 1 | 2; ch.conX = -16; ch.conY = 0; // x 吸附攻前 16px, y 同高, z 自由 (31215)
				}
				if( ch.animTick == 6 ) { ch.velZ = -700; ch.gravity = 30; ch.airborne = true; } // 比攻早 10 tick 起跳 (31245-31251)
				if( ch.heldBy != null ) {
					if( ch.heldBy.actionId == Aids.THROW_SPIKE && ch.heldBy.stateArg0 == 1 ) {
						ch.facing = ch.heldBy.facing; // 攻朝向 → 169 飞行方向 (C 经 +316 攻参照 31278-31288)
						ch.conMask = 0;
						// heldBy 保留 — C 的 +304 存活至 169 tick1 才清 (31289): memset→+316=+304→+453[攻槽]=-1→+304=0
						// 原写法此处先清 heldBy → 169 tick1 读不到投掷者, 封锁与归属全丢 → 火球回打国夫
						ch.setState(Aids.BODY_PROJECTILE); // → 169 人体弹 (31222-31228)
					} else if( ch.heldBy.actionId != Aids.THROW_SPIKE ) {
						ch.conMask = 0; // 清约束 +304=0, 保持 111 翻滚 (31229-31234)
						ch.heldBy = null;
					}
				} else ch.conMask = 0;
			case Aids.VICTIM_TRIPLE: // 115 (32621-32711): 约束吸附攻前冻结; tick9/25 Hit01, tick41 重拳+自身击飞;
				// tick45 → 29 空中受身; 窗口失链 → SA=76
			if( ch.animTick == 1 ) {
				// +424=(攻朝向==0) (32631): 面向攻方 — tick41 击飞 +340=70×((+424==0)−(+424))
				// 背向自身朝向 = 远离攻方; 旧码写成与攻同向 → 第三拳漂移冲向攻方 (2026-09 勘误)
				if( ch.heldBy != null ) ch.facing = ch.heldBy.facing > 0 ? -1 : 1;
					ch.velX = 0; ch.velY = 0; ch.decX = 0; ch.decY = 0; ch.bufX = 0; ch.bufY = 0;
					ch.conMask = 1 | 2; ch.conX = -16; ch.conY = 0; // (1,-16,1,0,0,0) (32641)
				}
				if( ch.animTick > 1 && ch.animTick < 33 ) {
					ch.velX = 0; ch.velY = 0; ch.velZ = 0; ch.decX = 0; ch.decY = 0; ch.gravity = 0; ch.airborne = false; // 冻结 (32652-32659)
				}
				if( ch.heldBy == null && ch.animTick < 41 ) {
					ch.conMask = 0;
					ch.velX = 0; ch.velY = 0; ch.velZ = 0; ch.decX = 0; ch.decY = 0; ch.gravity = 0;
					ch.setState(76); // SA=76 窗口失败 (32697-32710)
				}
				if( (ch.animTick - 1) % 16 == 8 && ch.animTick < 41 && ch.heldBy != null )
					ch.scriptDamage(ch.throwDmg, ch.heldBy, "Hit01"); // tick9/25 (32673-32677)
				if( ch.animTick == 41 && ch.heldBy != null ) {
					// 第三拳 (tick40 新基数) + 自身击飞: +340=±70(按自身朝向后方的反向), +348=-650, +360=25 (32680-32689)
					ch.scriptDamage(ch.throwDmg, ch.heldBy, "Hit02");
					ch.airborne = true;
					ch.velX = ch.facing > 0 ? -70 : 70;
					ch.velZ = -650;
					ch.gravity = 25;
					ch.heldBy = null;
					ch.conMask = 0;
				}
				if( ch.animTick >= 45 ) ch.setState(Aids.LAUNCH_RECOVER); // SA=29 空中受身 (32691-32695)
			case Aids.VICTIM_FACE_GRAB: // 116 (0x74 33089-33133): 身前 16px、tick≥5 抬 z−4px
				ch.specialOverlay = false;
				if( ch.heldBy != null ) {
					var hx = ch.heldBy.wx + (ch.heldBy.facing > 0 ? 1600 : -1600);
					ch.wx = hx;
					ch.wy = ch.heldBy.wy;
					if( ch.animTick >= 5 ) {
						ch.wz = ch.heldBy.wz - 400;
						ch.airborne = true;
						ch.velZ = 0;
						ch.gravity = 0;
						var ph = Std.int((ch.animTick - 5) / 3) % 2;
						ch.frameOverride = ch.stateArg0 != 0 ? ph + 27 : 18 - ph;
					}
				}
				if( ch.animTick >= 28 || ch.heldBy == null
					|| (ch.animTick >= 2 && ch.heldBy.actionId != Aids.FACE_GRAB
						&& ch.heldBy.subActionId != Aids.FACE_GRAB) ) {
					ch.heldBy = null;
					ch.conMask = 0;
					if( ch.animTick >= 28 ) ch.getupTimer = Std.int(ch.getupTimer / 2); // +470/=2 仅满 28t
					ch.airborne = false;
					ch.velX = ch.velY = ch.velZ = 0;
					ch.gravity = 0;
					ch.setState(ch.stateArg0 != 0 ? Aids.HELD_SIDE : Aids.HELD_FRONT);
				}
			case Aids.VICTIM_SHOULDER: // 117 (case 'u' 33351-33373)
				if( ch.animTick == 1 ) { ch.conMask = 0; ch.airborne = true; }
				if( ch.animTick == 16 && ch.heldBy != null ) {
					ch.scriptDamage(ch.throwDmg, ch.heldBy, "Hit02");
					ch.heldBy = null;
					ch.conMask = 0;
					ch.velX = ch.backVel(150);
					ch.velZ = -300; ch.gravity = 30; ch.airborne = true;
				}
				if( ch.animTick > 1 && ch.animTick < 16 && (ch.heldBy == null || ch.heldBy.actionId != Aids.THROW_SHOULDER) )
					ch.grabFailDrop();
			case Aids.VICTIM_SPIN: // 118 (case 'v' 33493-33535)
				if( ch.animTick == 1 ) {
					ch.airborne = true;
					ch.conMask = 0;
					// +453[+304]=-1 定向封锁 (L33501): 弹体化后不再命中投掷者本人 (队友照打, +253=1)
					if( ch.battle != null && ch.heldBy != null ) ch.battle.blockHitPair(ch, ch.heldBy);
				}
				if( ch.animTick > 2 && ch.animTick < 61 && (ch.heldBy == null || ch.heldBy.actionId != Aids.THROW_SPIN) )
					ch.grabFailDrop();
				if( ch.animTick == 61 ) {
					if( ch.heldBy != null ) ch.scriptDamage(ch.throwDmg, ch.heldBy, null);
					ch.heldBy = null;
					ch.conMask = 0;
					ch.velX = ch.fwdVel(150);
					ch.velZ = -400; ch.gravity = 30; ch.airborne = true;
					ch.frameOverride = 17;
				}
			case Aids.VICTIM_HUG: // 119 (case 'w' 33634-33739)
				if( ch.animTick == 1 ) {
					ch.stateArg0 = 0;
					ch.velX = ch.velY = ch.velZ = 0; ch.decX = ch.decY = 0; ch.bufX = ch.bufY = 0; ch.gravity = 0;
					ch.dragTo(3, 0, 0, 0); // (1,0,1,0,0,0) xy 钉攻方, z 自由
				}
				if( ch.animTick > 2 && ch.animTick < 58 && (ch.heldBy == null || ch.heldBy.actionId != Aids.THROW_HUG) ) {
					ch.stateArg0 = 5;
					ch.heldBy = null;
					ch.bufX = ch.bufY = 0;
					ch.conMask = 0;
				}
				if( ch.animTick == 6 && ch.stateArg0 != 5 ) {
					ch.airborne = true;
					ch.velZ = -800; ch.gravity = 30;
				}
				if( ch.animTick == 57 && ch.heldBy != null && ch.stateArg0 == 0 ) {
					ch.scriptDamage(ch.throwDmg, ch.heldBy, "Hit02");
					ch.facing = ch.heldBy.facing > 0 ? -1 : 1;
					ch.throwFrom = ch.heldBy;
					ch.heldBy = null;
					ch.conMask = 0;
					ch.velZ = 0; ch.gravity = 0;
				}
				if( ch.animTick == 59 && ch.stateArg0 == 0 ) {
					kd.res.SoundBank.playSe("Cheer");
					ch.velX = ch.backVel(300);
					ch.velZ = -800; ch.gravity = 30; ch.airborne = true;
				}
				// 翻滚拖尾 type18 (L33723-33737): tick≥59 每 10t 原地留痕 (owner=0 世界锚定), +436==0 成功支
				if( ch.animTick >= 59 && ch.animTick % 10 == 0 && ch.stateArg0 == 0 && ch.battle != null ) {
					var ay = ch.battle.map != null ? ch.battle.map.anchorY() : 32;
					ch.battle.pushFx({ owner: null, type: 18, age: -1,
						x: Std.int(ch.wx / 100), y: Std.int(ay + (ch.wy + ch.wz) / 100), param: ch.facing > 0 ? 0 : 1 });
				}
			case Aids.VICTIM_WINDMILL: // 120 (case 'x' 33842-33900)
				if( ch.animTick == 1 ) {
					ch.stateArg0 = 0;
					ch.velX = ch.velY = ch.velZ = 0; ch.decX = ch.decY = 0; ch.bufX = ch.bufY = 0; ch.gravity = 0;
					if( ch.heldBy != null ) ch.facing = ch.heldBy.facing > 0 ? 1 : -1;
					ch.dragTo(3, -16, 0, 0);
				}
				if( ch.animTick > 1 && ch.stateArg0 == 0 && (ch.heldBy == null || ch.heldBy.actionId != Aids.THROW_WINDMILL) )
					ch.grabFailDrop();
				if( ch.animTick > 1 && ch.heldBy != null && ch.heldBy.actionId == Aids.THROW_WINDMILL && ch.heldBy.stateArg0 == 1 ) {
					ch.throwFrom = ch.heldBy;
					ch.heldBy = null;
					ch.conMask = 0;
					ch.stateArg0 = 1;
				}
				if( ch.stateArg0 == 1 ) {
					ch.velX = ch.fwdVel(400);
					ch.bufX = ch.velX;
					ch.frameOverride = Std.int((ch.animTick - 1) / 3) % 4 + 234;
				}
			case Aids.VICTIM_PIN: // 121 (case 0x79 34033-34113)
				if( ch.animTick == 1 ) {
					ch.velX = ch.velY = ch.velZ = 0; ch.decX = ch.decY = 0; ch.bufX = ch.bufY = 0; ch.gravity = 0;
					ch.conMask = 0;
				}
				if( ch.animTick > 1 && ch.animTick < 86 && (ch.heldBy == null || ch.heldBy.actionId != Aids.THROW_PIN) )
					ch.grabFailDrop();
				if( ch.animTick >= 108 ) {
					ch.heldBy = null;
					ch.conMask = 0;
					ch.setState(Aids.HELD_FRONT);
				}
			case Aids.VICTIM_OVERHEAD:
				if( ch.animTick == 1 && ch.heldBy != null ) { ch.dragTo(3, -16, 0, 0);
					// +453[+304]=-1 定向封锁 (L33859): 同 118 — 弹体不命中投掷者本人
					if( ch.battle != null ) ch.battle.blockHitPair(ch, ch.heldBy); }
				if( ch.animTick == 6 ) { ch.velZ = -700; ch.gravity = 30; ch.airborne = true; }
				if( ch.heldBy != null && ch.heldBy.actionId == Aids.THROW_OVERHEAD && ch.heldBy.stateArg0 == 1 ) {
					ch.setState(Aids.BODY_PROJECTILE);
				} else if( ch.heldBy != null && ch.heldBy.actionId != Aids.THROW_OVERHEAD ) {
					ch.heldBy = null;
					ch.conMask = 0;
				}
			case Aids.BODY_PROJECTILE: // 169 人体弹 (31253-31308): +240=+242 弹体攻击力, 每 3 tick 威力增长;
				// +372=∓700 水平 + +348=+700 匀速下砸 (gravity=0); 命中过(+436=dir) → F17; 落地 → 13
				if( ch.animTick == 1 ) {
					var dir = ch.heldBy != null ? ch.heldBy.facing : ch.facing;
					ch.facing = dir;
					ch.velX = dir > 0 ? 700 : -700; // 攻朝向匹配取反 (31278-31288)
					ch.velZ = 700;
					ch.gravity = 0;
					ch.airborne = true;
					if( ch.battle != null ) ch.battle.clearHitMarks(ch); // memset +453/+461 (31256-31257): 弹体先清受害者旧标
					ch.projAtk = ch.throwDmg; // +240=+242 (31263): 第三方弹体攻击力基数
					ch.throwFrom = ch.heldBy; // +316=+304 无条件 (31277): 落地自伤记功给投者; 无持者则清旧值
					// +453[+304槽]=-1 / +304=0 (31278-31289): 仅豁免投掷者本人, 不豁免其队友
					if( ch.heldBy != null ) {
						if( ch.battle != null ) ch.battle.blockHitPair(ch, ch.heldBy);
						ch.heldBy = null;
					}
					ch.conMask = 0;
					ch.stateArg0 = 0;
				}
				if( ch.stateArg0 == 0 ) {
					if( ch.animTick % 3 == 0 ) ch.throwDmg++; // ++(+242) 每 3 tick (31303-31304)
					ch.projAtk++; // +240 每 tick +1 (31305): 对第三方威力比落地自伤涨得快
					ch.frameOverride = 123;
				} else ch.frameOverride = 17;
			case Aids.DEAD_PRONE, Aids.DEAD_SUPINE: // 78/79 死亡受身 (15853-15872): tick==3 GoodBy 音+177(不可选中); ≥80 → 80 消滅
				if( ch.animTick == 3 ) kd.res.SoundBank.playSe("GoodBy");
				if( ch.animTick >= 80 ) ch.setState(Aids.DEAD_GONE);
			case Aids.DEAD_GONE: // 80 消滅 (16246-16301): 无出口永留; 掉落在 onEnterState
				{}
			case Aids.LIFT_BODY: // 64 (15727-15761): F6; tick>8 挂接检查 sub_41714D (18048-18054)
				if( ch.animTick > 8 ) {
					if( ch.liftTarget != null && (ch.liftTarget.actionId == Aids.HELD_FRONT || ch.liftTarget.actionId == Aids.HELD_SIDE)
						&& ch.liftTarget.carriedBy == null && ch.liftTarget.subActionId == ch.liftTarget.actionId ) {
						ch.holdPartner = ch.liftTarget; // 举起成立: +288/+304 (下一 tick 起 sub_417780 吸到头顶)
						ch.liftTarget.carriedBy = ch;
					} // else 举起落空: 体已起身/被搬 (+288=0/+304=0, 15748-15756)
						ch.liftTarget = null;
						ch.setState(ch.dashFlag && (ch.input != null && ch.input.dashDown) ? Aids.RUN : Aids.IDLE); // SA=+237?10:3 (L15734)
				}
			case Aids.THROWN_B: // 73 被举者挣脱 (case 'I' L15511-15582): tick1 +292=0/+392=1 + 约束吸附搬运者;
			// F6→F259→F258, tick12 Hit02; ≥20 或 配对破裂 → 清吸附 → 50 下落 (+360=30)
			if( ch.animTick == 1 ) {
				ch.carriedBy = null; // +292=0 (L15518): syncCarried 停止, 改用 glueTo 吸附
				ch.airborne = true;  // +392=1 (L15519)
				ch.velX = ch.velY = ch.velZ = 0;
				ch.gravity = 0;
			}
			if( ch.glueTo != null ) { // 约束 (1,0,1,0,1,-20) 等价: x/y 随搬运者, z = 搬运者 z−20px
				ch.wx = ch.glueTo.wx;
				ch.wy = ch.glueTo.wy;
				ch.wz = ch.glueTo.wz - 2000;
			}
			ch.frameOverride = ch.animTick < 4 ? 6 : (ch.animTick < 12 ? 259 : 258);
			if( ch.animTick == 12 ) kd.res.SoundBank.playSe("Hit02"); // dword_4B9A10
			if( ch.animTick >= 20 || (ch.animTick > 1 && (ch.glueTo == null || ch.glueTo.actionId != Aids.CARRY_RELEASE)) ) {
				var cv = ch.glueTo;
				ch.glueTo = null;
				if( cv != null && cv.holdPartner == ch ) cv.holdPartner = null; // +288 收尾
				ch.gravity = 30; // +360=30
				ch.setState(Aids.GRAB1); // +432=50 下落 (L15579)
			}
		case Aids.CARRY_RELEASE: // 74 搬运者承接 (case 'J' L15534-15582): tick1 空中清八速; F14→F13;
			// 出口 tick≥20 或 配对破裂 → Down02 音 + 40 强制下坠 (落地 46 起身 = 被挣脱踉跄, 非击倒受击态)
			if( ch.animTick == 1 && ch.airborne ) ch.velX = ch.velY = ch.velZ = 0;
			ch.frameOverride = ch.animTick < 12 ? 14 : 13;
			if( ch.animTick >= 20 || (ch.animTick > 1 && (ch.holdPartner == null || ch.holdPartner.actionId != Aids.THROWN_B)) ) {
				var rv = ch.holdPartner;
				ch.holdPartner = null; // +304=0 (L15581)
				if( rv != null && rv.carriedBy == ch ) rv.carriedBy = null;
				if( rv != null && rv.glueTo == ch ) rv.glueTo = null;
				kd.res.SoundBank.playSe("Down02"); // dword_4B9A48
				ch.airborne = true; // C 落地分派触发=下落触地: 平地承接也须经 40 下坠→落地(46/13) 链, 否则 velZ=800 无落地事件卡 40
				ch.setState(Aids.S40); // +432=40 (L15580)
			}
		case Aids.THROW_BODY_A, Aids.THROW_BODY_B: // 65/67 地面投出 (15762-15790): F29 恒, tick1 Karaburi, tick>20→4
				if( ch.animTick == 1 ) kd.res.SoundBank.playSe("Karaburi"); // dword_4B9A08=SE3
				if( ch.animTick > 20 ) ch.setState(Aids.IDLE_WINK);
			case Aids.THROW_BODY_AIR, Aids.THROW_BODY_B_AIR: // 66/68 空中投出: 无 tick 出口, 落地走 default 分派
				if( ch.animTick == 1 ) kd.res.SoundBank.playSe("Karaburi");
			case Aids.STOMP_STAND: // 69 (13559-13585): 恒 F56, 每 tick 吸附体位置 (sub_417780 18250-18259); 体 ∉44..47 → 12
				ch.frameOverride = 56;
				// 目标==71 (0x8B 反杀举投) → 骑者被摔 72 (L13565-13568)
				if( ch.mountTarget != null && ch.mountTarget.actionId == Aids.HOIST ) {
					ch.throwFrom = ch.mountTarget;
					ch.mountTarget = null;
					ch.setState(Aids.THROWN_F);
					return;
				}
				if( ch.mountTarget == null || ch.mountTarget.actionId < Aids.HELD_FRONT || ch.mountTarget.actionId > Aids.HELD_SIDE2 ) {
					ch.mountTarget = null;
					ch.setState(Aids.HIT1); // C SA=12 (13573-13579)
					return;
				}
				ch.wx = ch.mountTarget.wx; ch.wy = ch.mountTarget.wy; ch.wz = ch.mountTarget.wz;
			case Aids.STOMP_HIT: // 70 (13586-13630): <8 F57 / 8..9 F58; tick8 直扣 拳/15 + 体 44→46/45→47 (sub_417C15); ≥20 → 69
				ch.frameOverride = ch.animTick < 8 ? 57 : 58;
				if( ch.mountTarget != null && ch.mountTarget.actionId == Aids.HOIST ) {
					ch.throwFrom = ch.mountTarget;
					ch.mountTarget = null;
					ch.setState(Aids.THROWN_F);
					return;
				}
				if( ch.mountTarget == null || ch.mountTarget.actionId < Aids.HELD_FRONT || ch.mountTarget.actionId > Aids.HELD_SIDE2 ) {
					ch.mountTarget = null;
					ch.setState(Aids.HIT1);
					return;
				}
				if( ch.animTick == 8 ) {
					ch.mountTarget.scriptDamage(Std.int(ch.punch / 15), ch, "Hit01"); // dword_4B9A0C=SE4 (13598-13604)
					if( !ch.mountTarget.dead ) // 44→46 / 45→47 翻身 (18383-18399)
						ch.mountTarget.setStateHard(ch.mountTarget.actionId == Aids.HELD_FRONT ? Aids.HELD_BEHIND : Aids.HELD_SIDE2);
				}
				if( ch.animTick >= 20 ) ch.setState(Aids.STOMP_STAND);
			case Aids.HOIST: // 71 平台举投 (L13631-13689): 帧走 SeqTable (24/249/250/251/252)
				if( ch.animTick == 1 ) kd.res.SoundBank.playSe("Tsukami");  // dword_4B9A1C
				if( ch.animTick == 13 ) kd.res.SoundBank.playSe("Down01");  // dword_4B9A14
				if( ch.animTick >= 22 ) {
					ch.facing = -ch.facing; // t22 转身 (L13671)
					// +304 目标∈{44,45} → 反骑回去: 目标重新被踩标记 + 起身计时增益 (sub_417BBB)
					if( ch.mountTarget != null && (ch.mountTarget.actionId == Aids.HELD_FRONT || ch.mountTarget.actionId == Aids.HELD_SIDE) ) {
						ch.mountTarget.steppedBy = ch;
						ch.mountTarget.lieExtend(ch.reversValue() + 60);
						ch.setState(Aids.STOMP_STAND);
					} else {
						ch.mountTarget = null;
						ch.setState(Aids.IDLE);
					}
					return;
				}
			case Aids.THROWN_F: // 72 平台被投 (L13690-13754): t1 +436=同向标/+223=127; +304 每 tick 守卫; t21 → 44/45
				if( ch.throwFrom == null ) { // +304==0 → SA=3 每 tick (13691/13750-13752)
					ch.setState(Aids.IDLE);
					return;
				}
				if( ch.animTick == 1 )
					ch.stateArg0 = (ch.facing == ch.throwFrom.facing) ? 1 : 0;
				if( ch.stateArg0 == 0 ) // 背向帧支 (L13724-13741): <9→13 / 9-12→26 / 13-16→28 / ≥17→27
					ch.frameOverride = ch.animTick < 9 ? 13 : ch.animTick < 13 ? 26 : ch.animTick < 17 ? 28 : 27;
				if( ch.animTick >= 21 ) {
					ch.setState(ch.stateArg0 == 1 ? Aids.HELD_FRONT : Aids.HELD_SIDE);
					return;
				}
			case Aids.ACTION_STOMP_RAPID: // 100 マッハきうきう (32482-32524): 3 轮每轮 6t, tick 1/7/13 扣血, tick 6/12/18 压制翻滚 (特技 0x2A)
				if( ch.mountTarget == null || ch.mountTarget.actionId < Aids.HELD_FRONT || ch.mountTarget.actionId > Aids.HELD_SIDE2 ) {
					ch.mountTarget = null;
					ch.setState(Aids.HIT1);
					return;
				}
				ch.wx = ch.mountTarget.wx; ch.wy = ch.mountTarget.wy; ch.wz = ch.mountTarget.wz;
				if( (ch.animTick - 1) % 6 == 0 ) {
					var dmg = Std.int(Math.max(1, ch.punch / 60));
					ch.mountTarget.scriptDamage(dmg, ch, "Hit01");
				}
				if( (ch.animTick - 1) % 6 == 5 ) {
					if( ch.mountTarget.actionId == Aids.HELD_BEHIND ) ch.mountTarget.setStateHard(Aids.HELD_FRONT);
					else if( ch.mountTarget.actionId == Aids.HELD_SIDE2 ) ch.mountTarget.setStateHard(Aids.HELD_SIDE);
				}
				if( ch.animTick >= 19 ) ch.setState(Aids.STOMP_STAND);
			case Aids.MACH_FUMIFUMI: // 148 マッハふみふみ (case 0x94 L29564-29591): 特技 5 站立快速踩踏
				//   tick1: +436=0, +340/+344/+348/+352/+360 清 (仅 tick1), memset, +240=kick,
				//   +248=255 连打 (无 hitstop, hitType=-1), +212=0; 每 tick F=6*(t/4%2)+55;
				//   每 8t memset + +424 翻转 (memset 由 isMemsetTick(148)=t%8==0 承);
				//   伤害走普通攻击框扫描 (F55 有框 [-7,-8,6,3], F61 无框 → 该段不打), 站立/倒地皆吃
				if( ch.animTick == 1 ) ch.velX = ch.velY = ch.velZ = ch.decX = ch.decY = ch.gravity = 0;
				ch.frameOverride = 6 * (Std.int(ch.animTick / 4) % 2) + 55;
				if( ch.animTick % 8 == 0 ) ch.facing = -ch.facing;
				if( ch.animTick >= 40 ) ch.setState(Aids.IDLE);
			case Aids.HELD_FRONT, Aids.HELD_SIDE: // 44/45 仰/俯卧 (2026-09 像素勘误): +470 每 tick -1, 归零 → 48 (15438-15461)
				if( ch.getupTimer > 0 ) ch.getupTimer--;
				// C 原版无 carriedBy 门 (15438-15461 无 +292 读点): 被举中照常起身,
				// 48 tick1 再按队伍分派挣脱对 73/74 或同队粘头 (16403-16414)
				if( ch.getupTimer <= 0 ) ch.setState(Aids.GETUP);
			case Aids.HELD_BEHIND, Aids.HELD_SIDE2: // 46/47 起身中: 归零→48; 未归零且 >12 → 回卧 (15462-15505)
				if( ch.getupTimer > 0 ) ch.getupTimer--;
				if( ch.getupTimer <= 0 ) ch.setState(Aids.GETUP);
				else if( ch.animTick > 12 ) ch.setState(ch.actionId == Aids.HELD_BEHIND ? Aids.HELD_FRONT : Aids.HELD_SIDE);
			case Aids.HELD_GROUND: // 60 被抓·背后 (58/182 配对, sub_4097FE 14711-14904): 变体 = stateArg1 (+324 攻方流派快照)
				if( ch.heldBy == null && ch.airborne && ch.gravity == 0 && ch.velZ == 0 ) ch.gravity = 16; // 攻方中断 (死亡/松手) 悬空冻结兜底: 恢复重力 → 触地分派
				if( ch.heldBy == null && ch.subActionId != Aids.HIT_GUARD && (ch.stateArg2 == 0 || !ch.airborne) ) {
					// sa2=1 弹开中 heldBy 断链: 空中继续飞 (落地→46); 贴地死态也放行回 3
					ch.conMask = 0;
					ch.setState(Aids.IDLE);
				} else if( ch.stateArg1 == 3 && ch.animTick >= 16 ) {
					// TY3: tick16 释放 → 61 被抓反弹 (14846-14855): +340=+600 仅攻朝右取负 = 甩向攻方身后
					var h = ch.heldBy != null ? ch.heldBy : ch.throwFrom;
					var fdir = (h != null && h.facing > 0) ? 1 : -1;
					if( h != null ) {
						ch.throwFrom = h;
						h.holding = null;
					}
					ch.conMask = 0;
					ch.setState(Aids.HIT_GUARD);
					ch.velX = -600 * fdir; // 攻方朝向反向 (旧码 +600×fdir 朝前 = 方向反)
					ch.decX = 10 * fdir;
					ch.velZ = -50;
					ch.gravity = 10;
					ch.airborne = true;
					ch.stateArg0 = 0; // 0 = 飞行中
				} else if( ch.heldBy != null ) {
					var h = ch.heldBy;
					// 摔击 (14745/14887): TY1 tick24 → Hit02, TY0 tick24 → Hit03; 全额 = tick1 预写 +242; TY2 由攻方落地事件结算
					if( ch.stateArg1 == 1 ) {
						ch.airborne = true; // C L14730-14732 每 tick +392=1: 举顶/下落/悬空冻结全段滞空
						if( ch.animTick == 10 ) {
							ch.velZ = 0;
							ch.gravity = 16; // Z 约束已解 (攻方 L14498): 纯自由落体, 无 wz 写死轨迹
						} else if( ch.animTick == 24 ) {
							// C L14741-14748: vz/az 冻结在物理落点 (平地 ~7px 悬空), 不写 wz — 砸地是脚本事件
							ch.velZ = 0;
							ch.gravity = 0;
							ch.scriptDamage(ch.throwDmg, h, "Hit02");
							kd.res.SoundBank.playSe("Down01");
						} else if( ch.animTick >= 35 && ch.stateArg2 == 0 ) {
							// C L14751-14756: 清全约束 + 微弹 → 自由落体, 触地分派 → 44 (17615-17622)
							ch.conMask = 0;
							ch.stateArg2 = 1;
							ch.velZ = -16;
							ch.gravity = 16;
						}
					} else {
						if( ch.animTick == 24 && ch.stateArg1 != 2 && ch.stateArg1 != 3 )
							ch.scriptDamage(ch.throwDmg, h, "Hit03");
						// TY2 (功夫): 攻方未落地 (+436==0) 且 ≥20 → 受害转向背对攻方 (14776 区 +223 翻转)
						if( ch.stateArg1 == 2 && ch.animTick >= 20 && h.airborne ) ch.facing = h.facing > 0 ? -1 : 1;
						if( (ch.stateArg1 == 2 && ch.animTick > 34) || (ch.stateArg1 == 0 && ch.animTick >= 54) ) {
							h.holding = null;
							ch.heldBy = null;
							ch.conMask = 0; // 自释放清 dragTo 残留约束 (防落地卡态)
							ch.setState(Aids.HELD_FRONT);
						}
					}
				}
			case Aids.HELD_AIR: // 59 被抓·正面 (57 配对, 14150-14443): 骑乘 (+188==1) 自同步 / 其余按 +324 变体
				if( ch.heldBy == null && ch.stateArg2 == 0 ) {
					ch.conMask = 0;
					ch.setState(Aids.HELD_FRONT);
				} else if( ch.heldBy != null && ch.heldBy.bossType == 1 ) {
					// 美铃骑乘 (攻 +188==1, 14163-14227): 每 tick 自同步 (syncHeld 豁免) —
					// 侧上方 12px/13px; tick1-45 帧梯 (tick-1)%5==0→198 否则 197, 46-49→199, 50→197+换侧
					var h = ch.heldBy;
					var fdir = h.facing > 0 ? 1 : -1;
					ch.airborne = true;
					ch.gravity = 0;
					ch.facing = -fdir; // tick1 +424=(攻+424==0): 面向攻方 (每 tick 重写同值等价持久)
					var tx = h.wx + fdir * 1200;
					// 帧 (14195 区): (tick-1)/5 %3==0 → F198 (tick 1-5/16-20/31-35), 其余 F197
					ch.frameOverride = Std.int((ch.animTick - 1) / 5) % 3 == 0 ? 198 : 197;
					if( ch.animTick >= 46 && ch.animTick <= 49 ) {
						tx = h.wx + fdir * 200;
						ch.frameOverride = 199;
						ch.facing = fdir; // 46-49: +223=攻朝向+1
					} else if( ch.animTick == 50 ) {
						tx = h.wx - fdir * 1200;
						ch.frameOverride = 197;
						ch.facing = -fdir; // tick50 +424 取反
					}
					ch.wx = tx;
					ch.wy = h.wy;
					ch.wz = h.wz - 1300; // z = 攻 z − 1300 (骑在上方 13px)
					ch.velX = ch.velY = ch.velZ = 0;
					ch.bufX = ch.bufY = 0;
					// 骑乘周期伤害: (tick-1)%15==5 → 3×(+242)/4 (14204-14205; 无上限门,
					// tick51 当 tick 先结算再释放 — 全程 6/21/36/51 四次; scriptDamage 已记 credit)
					if( (ch.animTick - 1) % 15 == 5 )
						ch.scriptDamage(Std.int(ch.throwDmg * 3 / 4), h);
					if( ch.animTick == 51 ) {
						// 释放 → 38 (14215-14227): +372=±350, +348=-500, +360=30 → 落地分派 44/45
						h.holding = null;
						ch.heldBy = null;
						ch.conMask = 0;
						ch.frameOverride = -1;
						ch.bufX = fdir * 350; // +372=±350 (持久层; 非 +340 意图速)
						ch.velZ = -500;
						ch.gravity = 30;
						ch.setState(Aids.S38);
					}
				} else if( ch.heldBy != null ) {
					var h = ch.heldBy;
					var dmg = ch.throwDmg; // +242 (57 tick1 预写): TY1 tick5/24 分段、TY3/TY0 摔击全额均取此值
					switch( ch.stateArg1 ) {
						case 1: // TY1 拳击 (14233-14270): tick5 +424取反+转身 +242/3, tick24 2×+242/3 (Hit02); tick28 → 44
							if( ch.animTick == 5 ) ch.facing = -ch.facing; // L14252: +424 = (+424==0) 朝向翻转
							if( ch.animTick == 5 || ch.animTick == 24 )
								ch.scriptDamage(ch.animTick == 5 ? Std.int(dmg / 3) : Std.int(dmg * 2 / 3), h, "Hit02");
							if( ch.animTick >= 28 ) {
								h.holding = null;
								ch.heldBy = null;
								ch.conMask = 0;
								ch.setState(Aids.HELD_FRONT); // C 无 dead 门: 死亡路由交给死亡前置 (13073-13080)
							}
						case 3: // TY3 柔道 (14321-14363): tick16 摔伤 (音效 4B9A10); ≥40 → 44
							if( ch.animTick == 16 ) ch.scriptDamage(dmg, h, "Hit03");
							if( ch.animTick >= 40 ) {
								h.holding = null;
								ch.heldBy = null;
								ch.conMask = 0;
								ch.setState(Aids.HELD_FRONT); // C 无 dead 门: 死亡路由交给死亡前置 (13073-13080)
							}
						case 2: // TY2 功夫 (14271-14320): 无固定 tick — 受害每 tick 轮询攻方 +436 (sub_426010)
							// 攻方首落置 +436=1 → 受害清约束 (+436=1); 次 tick 吸自己脚下地面+全额伤害 (+436=2);
							// 再次 tick 弹起释放 (+436=3): vz=-200, az=20, +372=±100 攻方朝向前向; 落地 → 44/45
							if( ch.stateArg0 == 0 ) {
								ch.facing = h.facing; // +424=攻+424 每 tick 拷贝 (L14307)
								if( h.stateArg0 != 0 ) { ch.conMask = 0; ch.stateArg0 = 1; }
							} else if( ch.stateArg0 == 1 ) {
								ch.stateArg0 = 2;
								ch.airborne = false; // +392=0
								if( ch.battle != null && ch.battle.map != null ) {
									var g2 = ch.battle.map.groundPx(Std.int(ch.wx / 100), Std.int(ch.wy / 100));
									if( g2 != kd.stage.StageMap.WALL && g2 != kd.stage.StageMap.PIT )
										ch.wz = -g2 * 100; // +336=−100×地面(我x,我y)
								}
								ch.scriptDamage(dmg, h, "Hit03"); // sub_41261C(+242 全额)
							} else if( ch.stateArg0 == 2 ) {
								ch.stateArg0 = 3;
								ch.stateArg2 = 2; // 弹起释放链 → 落地分派 44/45
								h.holding = null;
								ch.heldBy = null;
								ch.frameOverride = 18; // +436==2→3 过渡写 +204=18 (L14295)
								ch.velZ = -200;
								ch.gravity = 20;
								ch.velX = (h.facing > 0 ? 1 : -1) * 100; // +372=±100 持久动量: 空中(+392=1)无摩擦恒速; 落地提交 44/45 走 sub_409273 default 支 +392=0 (L12976-12984) → LABEL_565 摩擦 ×50%/tick (L17865-17871) 倒地即停
								ch.decX = 0;
								ch.airborne = true;
							}
						default: // TY0 格斗 (14368-14439): tick49 摔伤 (4B9A20); tick56 弹开; >100 → 3
							if( ch.animTick == 49 ) ch.scriptDamage(dmg, h, "Hit03");
							if( ch.animTick >= 56 && ch.heldBy != null ) {
								h.holding = null;
								ch.heldBy = null;
								ch.conMask = 0;
								ch.stateArg2 = 1; // 弹开释放 → 落地分派 46 (17591-17604 未约束支)
								ch.velX = (h.facing > 0 ? 1 : -1) * 100; // +372=±100 持久动量: 空中(+392=1)无摩擦恒速; 落地提交 46 走 sub_409273 default 支 +392=0 (L12976-12984) → LABEL_565 摩擦 ×50%/tick (L17865-17871) 倒地即停
								ch.decX = 0;
								ch.velZ = -250;
								ch.gravity = 30;
								ch.airborne = true;
							}
							if( ch.animTick > 100 && ch.heldBy == null ) ch.setState(Aids.IDLE);
					}
				}
			case Aids.GRAB_MOUNT: // 57 骑乘压制 (13809-14149)
				if( ch.animTick == 1 && ch.holding != null && ch.holding.heldBy == ch ) {
					// 57 tick1 预写受害 +242 (13810-13842): 投×TY% (28/27/26/30) ×(+258: 1→×12/10, 2→×7/10), 经压缩
					var pct = switch( ch.type ) { case 1: 27; case 2: 26; case 3: 30; default: 28; };
					var b = Std.int(ch.thwVal() * pct / 100);
					if( ch.grab258 == 1 ) b = Std.int(b * 12 / 10) else if( ch.grab258 == 2 ) b = Std.int(b * 7 / 10);
					ch.holding.throwDmg = Fighter.compressThrow(b);
				}
				if( ch.bossType == 1 ) {
					// 美铃真骑乘 (13848-13879): tick1 清受害约束 (位置改受害自同步);
					// 帧 53/54/55 循环 → ≥46:56 → ≥50:57; tick51 释放 (+304=0); tick68 退出翻面向 3
					if( ch.holding != null && ch.holding.heldBy == ch ) {
						if( ch.animTick == 1 ) ch.holding.dragTo(0, 0, 0, 0);
						if( ch.animTick >= 50 ) ch.frameOverride = 57;
						else if( ch.animTick >= 46 ) ch.frameOverride = 56;
						else ch.frameOverride = Std.int((ch.animTick - 1) / 5) % 3 + 53;
						if( ch.animTick == 51 ) ch.dropHeld();
					}
					// 配对破坏/释放后: 仅 tick<51 退出 (C: tick<51 且 +304==0); 之后脚本照走到 68
					if( (ch.holding == null || ch.holding.heldBy != ch) && ch.animTick < 51 ) {
						ch.facing = -ch.facing; // +424 取反
						ch.setState(Aids.IDLE);
					} else if( ch.animTick >= 68 ) {
						ch.facing = -ch.facing;
						ch.frameOverride = -1;
						ch.setState(Aids.IDLE);
					}
				} else if( ch.type == 2 ) {
					// TY2 功夫 (14024-14068): tick1 前 16; tick8 前 8 + 携受害腾空 vz=-380 g20;
					// 首落 +436=1 (tryLandBounce) → tick≥8 && +436!=0 → +204=5 + +304=0 (L14055-56, 落地后首个脚本 tick 解配);
					// 受害伤害/分离由受害 59 脚本轮询 +436 自结算; 二次落地 → 12 (17719-17731 组)
					if( ch.holding != null && ch.animTick == 1 ) ch.holding.dragTo(7, -16, 0, 0);
					if( ch.animTick == 8 ) {
						if( ch.holding != null ) ch.holding.dragTo(7, -8, 0, -8);
						ch.velZ = -380;
						ch.gravity = 20;
						ch.airborne = true;
					}
					if( ch.animTick >= 8 && ch.stateArg0 != 0 ) ch.holding = null; // +304=0 (F5 落地帧在 resolveFrame)
				} else {
					// 分 TY 拖挂写点 (13883-14147): 受害被"焊"在攻方相对偏移处逐 tick 跟随;
					// 受害提前弹开/死亡不打断攻方脚本 (TY0 无 +304 检查, C 13950-13954 纯计时退出)
					if( ch.holding != null ) {
						if( ch.type == 0 ) {
							// TY0 格斗: tick1 前16 → 5 前8举4 → 9 后8举8 → 41 前10举16 → 49 前16
							if( ch.animTick == 1 ) ch.holding.dragTo(7, -16, 0, 0);
							if( ch.animTick == 5 ) ch.holding.dragTo(7, -8, 0, -4);
							if( ch.animTick == 9 ) ch.holding.dragTo(7, 8, 0, -8);
							if( ch.animTick == 41 ) ch.holding.dragTo(7, -10, 0, -16);
							if( ch.animTick == 49 ) ch.holding.dragTo(7, -16, 0, 0);
						} else if( ch.type == 3 ) {
							// TY3 柔道: tick1 后 16 (无 z 跟随, +424 已取反) → 8/12/14 逐段过肩换位
							if( ch.animTick == 1 ) ch.holding.dragTo(3, 16, 0, 0);
							if( ch.animTick == 8 ) ch.holding.dragTo(7, -4, 0, -16);
							if( ch.animTick == 12 ) ch.holding.dragTo(7, -14, 0, -8);
							if( ch.animTick == 14 ) ch.holding.dragTo(7, -16, 0, -4);
						} else if( ch.type == 1 && ch.animTick == 1 ) {
							ch.holding.dragTo(7, -16, 0, 0); // TY1 拳击: 全程前 16
						}
					}
					if( ch.type == 1 ) {
						// C L14008-14017: tick15 vz=-300+airborne, tick16 vz=0+az=15 — ~3px 小跳
						// 经受害 z 约束 (conMask=7) 传导 = 正面投小 Y 轴抖动; 落地置 +436 (17606-17614)
						if( ch.animTick == 15 ) { ch.velZ = -300; ch.airborne = true; }
						if( ch.animTick == 16 ) { ch.velZ = 0; ch.gravity = 15; }
						// F14 打拳闪光在 resolveFrame 内联 (L13984) — 强帧会把 +212 打回基础库闪错帧
					}
					// TY0 ≥81→3 / TY1 >60→4 / TY3 ≥40→4 (13883-14147 各自退出)
					var t57 = switch( ch.type ) { case 0: 81; case 1: 60; case 3: 40; default: 81; };
					if( ch.animTick >= t57 ) {
						ch.dropHeld();
						ch.setState(ch.type == 1 || ch.type == 3 ? Aids.IDLE_WINK : Aids.IDLE);
					}
				}
			case Aids.HOLD_WAIT: // 75 被持释放待机: >120 → 3 (15790-15798)
				if( ch.animTick > 120 ) ch.setState(Aids.IDLE);
			case Aids.ROLL_SLAM: // 42 倒地翻滚: +436 方向 vx=±120; >32 → 45/44 (15420-15437)
				ch.velX = (ch.stateArg0 != 0 ? 1 : -1) * 120;
				if( ch.animTick > 32 ) {
					var consistent = (ch.stateArg0 != 0) == (ch.facing > 0); // 翻滚方向与朝向一致 → 45 俯卧
					ch.setState(consistent ? Aids.HELD_SIDE : Aids.HELD_FRONT);
				}
			case Aids.GETUP: // 48 起身: tick1 方向输入 → 49; >10 → 3 (16426-16445); tick1 清连击计量 (16389-16394)
				if( ch.animTick == 1 ) {
					ch.comboMeter = 0;
					ch.comboTimer = 1; // 下一 tick 归零 → 装填霸体 (C +220=1)
					ch.getupArmed = 1; // tick1 重挂 +471 装填武装 (L16394) — 立即再倒地时能重新装填, 否则秒起
					// 0x8B ねたふり反杀 (L16395-16401): 起身 tick1 被骑 (+296) → 体 71, 骑者弹飞 72
					if( ch.hasSkill(0x8B) && ch.input != null && ch.input.cDown )
						ch.overlayFrame = ch.frameId > 0 ? ch.frameId : 18; // +608=+204 躺姿帧, 写在 F24 前
					if( ch.hasSkill(0x8B) && ch.steppedBy != null ) {
						var rider = ch.steppedBy;
						ch.steppedBy = null;
						ch.mountTarget = rider;      // 71 t22 反骑判定用 (C +304)
						rider.mountTarget = null;
						rider.throwFrom = ch;   // 72 +304=举者 (背向帧支/出口参照)
						ch.setState(Aids.HOIST);
						rider.setStateHard(Aids.THROWN_F);
						// C 72 无速度写点 (L13690-13754): 原地后倒 21t → 44/45 — 反骑闭环依赖骑者留在原地
						return;
					}
					ch.steppedBy = null; ch.stompLatch = 0; // 普通起身清踩体链 (sub_417EAD L16402); 0x8B 支自清
					// 被举中起身 (16403-16414): 异队 → 自身 73 挣脱 + 搬运者 74 承接 (sub_426050 直写);
					// 同队 +292&&+304 → sub_4211F5(+304) 为搬运者建气场特效槽 (L16412, byte_4B99C8 门);
					// 起身照常 (syncCarried 不查 AID, 站起后仍粘头顶直到投出/被击/自行跳离)
					if( ch.carriedBy != null ) {
						if( ch.carriedBy.team != ch.team ) {
							ch.glueTo = ch.carriedBy; // +304 保留为 73 吸附引用 (+292 在 73 tick1 清)
							ch.setState(Aids.THROWN_B);
							ch.carriedBy.setStateHard(Aids.CARRY_RELEASE);
							return;
						}
						if( ch.battle != null && ch.battle.comboMove && ch.battle.mode != 4 && ch.battle.mode != 2 ) {
							ch.carriedBy.partnerTarget = ch;
							ch.partnerTarget = ch.carriedBy;
							ch.carriedBy.isCombineLeader = true;
							ch.isCombineLeader = false;
							ch.carriedBy.combineAura = 0;
							ch.carriedBy.combineAuraDir = 1;
							ch.carriedBy.combineAuraStep = 15 + 5 * Std.int(ch.carriedBy.combineCount / 3); // 15+5×(+325/3)
						}
					}
					if( ch.overlayFrame > 0 ) { // L16446: +608>0 → 立刻 SA=3 跳过起身
						ch.setState(Aids.IDLE);
						return;
					}
				}
				if( ch.animTick == 1 && ch.input != null ) {
					var dx = (ch.input.right ? 1 : 0) - (ch.input.left ? 1 : 0);
					var dy = (ch.input.down ? 1 : 0) - (ch.input.up ? 1 : 0);
					if( dx != 0 || dy != 0 ) {
						ch.stateArg0 = dx;
						ch.stateArg1 = dy;
						ch.setState(Aids.GETUP_MOVE);
					}
				}
				if( ch.animTick > 10 ) {
					ch.getupArmed = 1;
					ch.setState(Aids.IDLE);
				}
			case Aids.GETUP_MOVE: // 49: +340=350×+436, +344=180×+440; >10 → 3 (15583-15600); 结束清连击 (15592-15598)
				ch.velX = 350 * ch.stateArg0;
				ch.velY = 180 * ch.stateArg1;
				if( ch.animTick > 10 ) {
					ch.getupArmed = 1;
					ch.stateArg1 = 0;
					ch.comboMeter = 0;
					ch.setState(Aids.IDLE);
				}
			case Aids.THROW_HOLDON: // 58 投技/背后抓 (sub_4097FE 14444-14710): 分 TY 拖挂写入 + 计时退出;
				// TY3 tick16 释放后攻方脚本继续到 ≥44 (C 无 +304 配对破坏退出)
				if( ch.holding != null && ch.holding.heldBy == ch ) {
					var t = ch.holding;
					if( ch.animTick == 1 ) {
						// 58 tick1 预写受害 +242 (14445-14477): 投×TY% (38/35/30/40) ×(+258 修正), 经压缩
						var pct = switch( ch.type ) { case 1: 35; case 2: 30; case 3: 40; default: 38; };
						var b = Std.int(ch.thwVal() * pct / 100);
						if( ch.grab258 == 1 ) b = Std.int(b * 12 / 10) else if( ch.grab258 == 2 ) b = Std.int(b * 7 / 10);
						t.throwDmg = Fighter.compressThrow(b);
					}
					switch( ch.type ) {
						case 1: // TY1 拳击 (14489-14530): tick1 举头顶 (dz=-24), tick10 解除 Z 约束自由下落
							if( ch.animTick == 1 ) t.dragTo(7, 0, 0, -24);
							if( ch.animTick == 10 ) t.dragTo(3, 0, 0, 0); // L14498: enableZ=0, conMask=3
						case 2: // TY2 功夫 (14531-14568): tick1 举头顶+携受害腾空 vz=-350 g20, tick20 放下砸下 vz=+300;
								// 无脚本出口 — 落地分派 → 12, 受害 60 TY2 由落地事件结算 (14786-14802)
							if( ch.animTick == 1 ) {
								t.dragTo(7, 0, 0, -24);
								ch.velZ = -350;
								ch.gravity = 20;
								ch.airborne = true;
							}
							if( ch.animTick == 20 ) {
								t.dragTo(7, 0, 0, 0);
								ch.velZ = 300;
							}
						case 3: // TY3 柔道 (14569-14641): tick1 前方 16 (无 z 跟随), tick12 前方+举 16; tick16 释放
							if( ch.animTick == 1 ) t.dragTo(3, -16, 0, 0);
							if( ch.animTick == 12 ) t.dragTo(7, 0, 0, -16);
							if( ch.animTick == 16 ) {
								kd.res.SoundBank.playSe("Sliding");
								var v = ch.holding;
								ch.holding = null;
								if( v != null ) {
									v.heldBy = null;
									v.conMask = 0;
									var fdir = ch.facing > 0 ? 1 : -1;
									v.throwFrom = ch;
									v.setState(Aids.HIT_GUARD);
									v.velX = -600 * fdir; // +340=+600 仅攻朝右取负 = 甩向攻方身后
									v.decX = 10 * fdir;
									v.velZ = -50;
									v.gravity = 10;
									v.airborne = true;
									v.stateArg0 = 0; // 飞行中
								}
							}
						default: // TY0 格斗 (14644-14709): tick1 前 16 → tick12 举 12 → tick24 后 20 放下
							if( ch.animTick == 1 ) t.dragTo(7, -16, 0, 0);
							if( ch.animTick == 12 ) t.dragTo(7, 4, 0, -12);
							if( ch.animTick == 24 ) t.dragTo(7, 20, 0, 0);
					}
				}
				// 退出: TY0 ≥64→3; TY1 ≥56→4; TY3 ≥44→4 (TY2 无 — 14708 区无 tick 写点);
				// 在持握判断外 — TY3 tick16 已释放, 攻方动画照走到退出
				var t58 = switch( ch.type ) { case 0: 64; case 1: 56; case 3: 44; default: 0; };
				if( t58 > 0 && ch.animTick >= t58 ) {
					if( ch.holding != null ) ch.dropHeld();
					ch.setState(ch.type == 0 ? Aids.IDLE : Aids.IDLE_WINK);
				}
			// 182 マッハパンチII: 真实实现在 sub_426990 哨兵块 34737-35217 (2026-09 再勘 — sub_4097FE 无 case 0xB6
			// 仅指招中无输入处理, 非软锁; 退出/伤害/帧全在此块)。SE Karaburi 于出拳 tick
			// (徒手 TY0 4/12/20, TY1 4/11/20, TY2/3 4/12/23 — L34836/34921/35009/35096, 与命中无关;
			// 持械支 35127-35219: 音效 2/8/14 (35202 (t-2)%6), 退≥32 → air?50:3)。
			case Aids.GRAB_STRIKE:
				if( ch.holdWeapon && ch.heldWeapon != null ) {
					if( ch.animTick >= 28 ) ch.setState(Aids.IDLE); // 持械支退 ≥28→SA=3 (26610-26611)
				} else {
					var end = SeqTable.transitionTick(ch.actionId, ch.type, ch.bossType);
					if( end > 0 && ch.animTick >= end )
						ch.setState(SeqTable.transitionNext(ch.actionId, ch.airborne, ch.bossType));
				}
			case Aids.MACH_PUNCH:
				if( ch.holdWeapon && ch.heldWeapon != null ) {
					if( ch.animTick == 2 || ch.animTick == 8 || ch.animTick == 14 ) kd.res.SoundBank.playSe("Karaburi");
					if( ch.animTick >= 32 ) ch.setState(ch.airborne ? Aids.GRAB1 : Aids.IDLE);
				} else {
					if( ch.animTick == 4 || ch.animTick == 12
						|| (ch.animTick == 11 && ch.type == 1)
						|| (ch.animTick == 20 && ch.type <= 1)
						|| (ch.animTick == 23 && ch.type >= 2) ) kd.res.SoundBank.playSe("Karaburi");
					{
						var end = SeqTable.transitionTick(ch.actionId, ch.type, ch.bossType);
						if( end > 0 && ch.animTick >= end )
							ch.setState(SeqTable.transitionNext(ch.actionId, ch.airborne, ch.bossType));
					}
				}
			case Aids.PICKUP_ITEM, Aids.PICKUP_WEAPON: // 27/28 捡道具/武器 (13414-13428): tick≥12 → SA=+237?10:3
				if( ch.animTick >= 12 ) {
					ch.setState(ch.dashFlag ? Aids.RUN : Aids.IDLE);
				}
			case Aids.WEAPON_PUNCH: // 142 武器拳 (27429-27610): 退出 heavy≥26 / type7≥15 / type1≥17 / 默认≥22 → air?50:3
				if( ch.animTick <= 4 && !ch.airborne && ch.input != null ) {
					var other = ch.input.pressedB || ch.input.bDown;
					var selfHeld = ch.input.pressedA || ch.input.aDown;
					if( other && selfHeld ) {
						var jdx = (ch.input.right ? 1 : 0) - (ch.input.left ? 1 : 0);
						var jdy = (ch.input.down ? 1 : 0) - (ch.input.up ? 1 : 0);
						ch.tryJump(jdx, jdy);
					}
				}
				{
					var t = ch.heldWeapon != null ? ch.heldWeapon.wtype : 0;
					var end = kd.core.WeaponEnt.isHeavy(t) ? 26 : (t == 1 ? 17 : (t == 7 ? 15 : 22));
					if( ch.animTick >= end ) ch.setState(ch.airborne ? Aids.GRAB1 : Aids.IDLE);
				}
			case Aids.WEAPON_THROW, 171, 172, 173, 180, 183, 184, 185, 186, 189, 190, 191, 192, 193, 194, 195, 196, 197, 198: // 143/171..198 共享 case 0xC6 (27690-27989): tick5 挥击音; 球 tick7 Throw01/tick10 掷出; 其余 tick9
				if( ch.animTick <= 4 && !ch.airborne && ch.input != null ) {
					var other = ch.input.pressedB || ch.input.bDown;
					var selfHeld = ch.input.pressedA || ch.input.aDown;
					if( other && selfHeld ) {
						var jdx = (ch.input.right ? 1 : 0) - (ch.input.left ? 1 : 0);
						var jdy = (ch.input.down ? 1 : 0) - (ch.input.up ? 1 : 0);
						ch.tryJump(jdx, jdy);
					}
				}
				var ball = ch.throwWType == 12;
				if( ch.animTick == 5 ) kd.res.SoundBank.playSe(ch.actionId == Aids.WEAPON_THROW ? "Karaburi" : "Special11"); // L27718 区
				if( ball && ch.animTick == 7 ) kd.res.SoundBank.playSe("Throw01"); // 定向投 (L27768 区)
				if( ch.animTick == (ball ? 10 : 9) && ch.heldWeapon != null ) ch.battle.throwWeapon(ch);
				if( ch.animTick >= (ball ? 25 : 22) ) ch.setState(ch.airborne ? Aids.GRAB1 : Aids.IDLE);
			case 170, 174, 175: // 武器横扫/上挑/下砸 (31377-31439 区): ≥24 → air?50:3
				if( ch.animTick >= 24 ) ch.setState(ch.airborne ? Aids.GRAB1 : Aids.IDLE);
			case Aids.HIGH_SPIN_KICK: // 150 ハイスピンキック (sub_426990:29622-29695): tick12 俯冲下砸
				if( ch.animTick == 12 ) {
					ch.velX = ch.facing * 700;
					ch.velZ = 800;
					ch.gravity = 0;
				}
			case Aids.AIR_VOLLEY: // 157: tick≥30 → SA=50, +360=30 (30070-30080); C L30041+ t1,4,7… 循环播 Tsukitobasi
				if( (ch.animTick - 1) % 3 == 0 ) kd.res.SoundBank.playSe("Tsukitobasi");
				if( ch.animTick >= 30 ) {
					ch.gravity = 30;
					ch.setState(Aids.GRAB1);
				}
			case Aids.RYUBI_KICK: // 154 りゅうびらんぷうきゃく (case 0x9A L29759-29825):
				//   +204 = tick≥40 ? 5 : tick/4%4+78 (基库); BO2/3 (+188∈{2,3}): +212=1,
				//   +204 = tick≥40 ? 4 : tick/4%4+68 (流派库直写); tick≥40 还写 +257=2/+360=30
				if( ch.bossType == 2 || ch.bossType == 3 )
					ch.frameOverride = ch.animTick >= 40 ? 4 : Std.int(ch.animTick / 4) % 4 + 68;
				else
					ch.frameOverride = ch.animTick >= 40 ? 5 : Std.int(ch.animTick / 4) % 4 + 78;
				if( ch.animTick >= 40 ) ch.gravity = 30;
			case Aids.TENSATSU_PUNCH: // 156 てんさつりゅうじんけん (case 0x9C L29931-30020 帧梯)
				if( ch.bossType == 2 || ch.bossType == 3 ) {
					// BO2/3: +204 = <2→87; <4→88; <6→89; <16→102; <19→104; <22→99; <25→100; <28→105; ≥28→4
					ch.frameOverride = ch.animTick < 2 ? 87 : ch.animTick < 4 ? 88 : ch.animTick < 6 ? 89
						: ch.animTick < 16 ? 102 : ch.animTick < 19 ? 104 : ch.animTick < 22 ? 99
						: ch.animTick < 25 ? 100 : ch.animTick < 28 ? 105 : 4;
					if( ch.animTick == 16 ) { ch.bufX = 0; ch.velX = 0; ch.decX = 0; } // t16 急停 +372/+340/+352=0 (29996-30002)
				} else {
					ch.frameOverride = ch.animTick < 5 ? 84 : ch.animTick < 9 ? 85 : 86; // 普通: <5→84; <9→85; ≥9→86 (30004-30020)
				}
			case Aids.CHARGE_PUNCH_CHARGE: // 92 ためパンチ蓄力 (Frame 100)
				if( ch.input != null && ch.input.cDown ) {
					// 按防御保存蓄力 (KD.exe.c L30677: 切入 GUARD 77, 保留 chargeLevel)
					ch.storedChargeLevel = ch.chargeLevel;
					ch.setState(Aids.GUARD);
					return;
				}
				// 命中闪光 type1 双发 (L30575-30647): +476<5 && (tick-1)%5==0; v341=(tick-1)%30/6 索引上下偏移表;
				// x 在 +424!=0(朝右) 取反, param=+424 (旧版朝左才反, 粒子跑到背后)
				if( ch.chargeLevel < 5 && (ch.animTick - 1) % 5 == 0 && ch.battle != null ) {
					var v341 = Std.int((ch.animTick - 1) % 30 / 6);
					var ox = [-8, -7, -6, -5, -4, -3][v341];
					var oyU = [-26, -26, -25, -25, -24, -24][v341];
					var oyL = [-15, -15, -16, -16, -17, -17][v341];
					var p = ch.facing > 0 ? 1 : 0;
					if( p != 0 ) ox = -ox;
					ch.battle.pushFx({ owner: ch, type: 1, age: -1, x: ox, y: oyU, param: p });
					ch.battle.pushFx({ owner: ch, type: 1, age: -1, x: ox, y: oyL, param: p });
				}
				if( ch.input != null && ch.input.aDown ) {
					ch.chargeTimer++;
					if( ch.chargeTimer % 30 == 0 && ch.chargeLevel < 5 ) {
						ch.chargeLevel++;
						kd.res.SoundBank.playSe("Click");
					}
					if( ch.chargeTimer >= 150 && ch.chargeLevel >= 5 ) {
						ch.setState(Aids.CHARGE_PUNCH_RELEASE);
						kd.res.SoundBank.playSe("Special07");
					}
				} else {
					ch.setState(Aids.CHARGE_PUNCH_RELEASE);
					kd.res.SoundBank.playSe("Special07");
				}
			case Aids.AURA_PUNCH_CHARGE: // 91 オーラパンチ蓄力 (case 0x5B L30382-30477): +204=99 恒帧
				// +412=1 (L30390): 蓄力中摇杆改朝向不改移动 — v61 每 tick 镜像 +424 (L10626-10637, 先于 case)
				if( ch.input != null ) {
					var mdx = (ch.input.right ? 1 : 0) - (ch.input.left ? 1 : 0);
					if( mdx != 0 ) ch.facing = mdx;
				}
				// 聚气粒子 type1 (L30417-30456): +444%38∈{0,2,6,8} → 偏移 (-6,-32)/(-11,-27)/(-13,-20)/(-11,-13);
				// x 在 +424!=0(朝右) 取反, param=+424 — 粒子聚在出拳侧 (旧版 p/x 双反, 粒子跑到背后)
				if( ch.battle != null ) {
					var ph = ch.animTick % 38;
					var ox = switch( ph ) { case 0: -6; case 2: -11; case 6: -13; case 8: -11; default: 999; };
					if( ox != 999 ) {
						var oy = switch( ph ) { case 0: -32; case 2: -27; case 6: -20; default: -13; };
						var p = ch.facing > 0 ? 1 : 0;
						ch.battle.pushFx({ owner: ch, type: 1, age: -1, x: p != 0 ? -ox : ox, y: oy, param: p });
					}
				}
				// C 91 case 无 +232 检查: 按 C 无效 (92 才有防御存蓄 L30665-30680)
				if( ch.input != null && ch.input.aDown ) {
					// 档位阈 (+444==37/75/113, L30397-30416): +248=2/3/1, +240=拳×1/2/2.5, +250=·/7/10 —
					// +248/+240 持续进 162; +250 蓄力期是 CPU 威胁检测的纵深门 (L20119), 进 162 被入场重置 (L13087)
					if( ch.animTick == 37 ) ch.chargeLevel = 1;
					else if( ch.animTick == 75 ) { ch.chargeLevel = 2; ch.attackDepth = 7; }
					else if( ch.animTick == 113 ) { ch.chargeLevel = 3; ch.attackDepth = 10; }
					if( ch.animTick >= 113 ) ch.setState(Aids.AURA_PUNCH_RELEASE); // +230>0 && +444>=113 → 162 (L30462)
				} else {
					// 松手 (L30465-30475): +444<=36 → air?50:4 取消; ≥37 → 162 (Karaburi 在 162 tick4)
					if( ch.animTick <= 36 ) ch.setState(ch.airborne ? Aids.GRAB1 : Aids.IDLE_WINK);
					else ch.setState(Aids.AURA_PUNCH_RELEASE);
				}
			case Aids.AURA_PUNCH_RELEASE: // 162 オーラパンチ释放 (case 0xA2 L30478-30560): tick1 +244=-120(负下限对 +246 无效, 不写)/+257=1/+248==1→+249=1
				// +412=1 每 tick (L30479): 释放中摇杆仍可换向 (同 91 蓄力, v61→+424 镜像 L10626-10637)
				if( ch.input != null ) {
					var mdx = (ch.input.right ? 1 : 0) - (ch.input.left ? 1 : 0);
					if( mdx != 0 ) ch.facing = mdx;
				}
				if( ch.animTick == 4 ) kd.res.SoundBank.playSe("Karaburi"); // +444==4 → dword_4B9A08 (L30524/30556)
				// 出口: 满蓄 TY1 支 (+248==1 && +195==1) +444>24→4 (L30520); 普通支 +444>=28→4 (L30557)
				if( (ch.type == 1 && ch.chargeLevel >= 3) ? ch.animTick > 24 : ch.animTick >= 28 ) ch.setState(Aids.IDLE_WINK);
			case Aids.VICTIM_KUBIKARI_LAND: // 114 首刈り投げ落地翻滚 (32448-32480)
				if( ch.animTick == 1 ) kd.res.SoundBank.playSe("Down01");
				if( ch.animTick >= 24 ) {
					ch.scriptDamage(ch.throwDmg > 0 ? ch.throwDmg : 30, ch.throwFrom);
					ch.throwDmg = 0;
					ch.setState(Aids.DOWN);
				}
			case Aids.S39: // 39 出屏回场 (case 0x27 L15244-15320): 无重力直线斜飞; +440 首越界 tick, +60 传送回场
				ch.specialOverlay = false; // +212=0 每 tick (L15245)
				if( ch.animTick <= 1 ) {
					ch.invuln = 6000; // +180=1/+177=1 全程无敌不可选 (回场块清; 落地换态经全量重置清)
					ch.invulnBlink = false; // 反击飞行无敌不闪 (C 仅生成保护期/道具15 写 +176)
					ch.bufX = ch.stateArg0 != 0 ? 600 : -600; // +372=±600(+436)
					ch.bufY = 0;
					ch.velX = ch.velY = ch.decX = ch.decY = 0; // +340/+344/+352/+356=0 (+380 上限槽复刻未建模)
					ch.velZ = -600;
					ch.gravity = 0; // +360=0: 直线斜飞, 非抛物线
					ch.airborne = true;
					ch.stateArg2 = 0; // +440: 首越界 tick 标记
				}
				// 帧 (L15265-15272): (!+424 || +372>=0) && (+424 || +372<=0) → F26 = 朝向与 +372 同向, 否则 F16
				ch.frameOverride = ((ch.facing > 0) == (ch.bufX >= 0)) ? 26 : 16;
				if( ch.stateArg2 != 0 ) {
					// +440+60 == +444 回场 (L15276-15312): 从飞出对侧屏缘起向内 8px/步扫首列落地形
					if( ch.stateArg2 + 60 == ch.animTick && ch.battle != null && ch.battle.map != null ) {
						var sxNow = Std.int(ch.wx / 100) - ch.battle.cameraX;
						// +332(wy) 钳位 [0, 纵深×100-100] (L15281-15289)
						var wyMax = ch.battle.fieldDepth() * 100 - 100;
						ch.wy = ch.wy < 0 ? 0 : (ch.wy > wyMax ? wyMax : ch.wy);
						var stepIn = sxNow >= -32 ? 8 : -8; // 屏x≥-32 (含越右缘) → 左缘起右扫; 越左缘 → 右缘起左扫
						var nx = sxNow >= -32 ? ch.battle.cameraX : ch.battle.cameraX + 320;
						// do-while v45==1020 (L15300-15305): 1020=height255墙/出界非洞 → 继续扫; 实高/坑(-1020) → 停
						var guard = 0;
						do { nx += stepIn; } while ( ch.battle.map.groundPx(nx, Std.int(ch.wy / 100)) == kd.stage.StageMap.WALL && ++guard < 100 );
						ch.wx = nx * 100; // +328 传送列
						ch.bufX = Std.int(ch.bufX / 2); // +372 /= 2
						ch.wz = -48000; // +336=-480px 高空落回
						ch.velZ = 0;
						ch.gravity = 30;
						ch.invuln = 0; // +180=0/+177=0
					}
				} else if( ch.battle != null ) {
					// 屏x越界判定 (L15316-15318): wx/100-camX < -32 || > 352 → +440=+444 (写一次: +440≠0 后此支不再跑)
					var sx = Std.int(ch.wx / 100) - ch.battle.cameraX;
					if( sx < -32 || sx > 352 ) ch.stateArg2 = ch.animTick;
				}
			case Aids.S40: // 40 腹击吹飞 (15375-15390): 每 tick +348=800 强制下坠; tick8 +436=1; 落地 +436≥1 → 46
				ch.velZ = 800;
				if( ch.animTick >= 8 ) ch.stateArg0 = 1;
			case Aids.BLOWBACK_START, Aids.LAUNCH_L, Aids.LAUNCH, Aids.LAUNCH_ARC, Aids.LAUNCH_HEAVY,
				Aids.FALL, Aids.BLOWBACK, Aids.ROLL1, Aids.ROLL2, Aids.ROLL3, Aids.ROLL4, Aids.ROLL5,
				Aids.ROLL6, Aids.S41, Aids.SPIN_DOWN, Aids.S33, Aids.S38,
				Aids.LAUNCH_RECOVER:
				{} // 空中受击/演出态: 等落地分派 (tryLandBounce/landDispatch), 无 tick 出口 (73 已独立成挣脱态; 72 已有独立 case)
			case Aids.GROUND_PUNCH, Aids.GROUND_KICK:
				// AB 错拍容差 (复刻扩充): 原版 A/B 先后按容差为 0 — 先按者当 tick 出招并在提交层
				// default (12976-12983) 清 +400/+404, 键盘双键跨 tick 几乎必失 → 原版靠专用键 Trigger4 (键位 A+B 行)。
				// 这里给基础拳/踢起手 4 tick 补救窗口: 另一键新按且双键仍按住 → 改判起跳
				if( ch.animTick <= 4 && !ch.airborne && ch.input != null ) {
					var other = ch.actionId == Aids.GROUND_PUNCH ? ch.input.pressedB : ch.input.pressedA;
					var selfHeld = ch.actionId == Aids.GROUND_PUNCH ? ch.input.aDown : ch.input.bDown;
					if( other && selfHeld ) {
						var jdx = (ch.input.right ? 1 : 0) - (ch.input.left ? 1 : 0);
						var jdy = (ch.input.down ? 1 : 0) - (ch.input.up ? 1 : 0);
						ch.tryJump(jdx, jdy);
					}
				}
				{
					var end = SeqTable.transitionTick(ch.actionId, ch.type, ch.bossType);
					if( end > 0 && ch.animTick >= end )
						ch.setState(SeqTable.transitionNext(ch.actionId, ch.airborne, ch.bossType));
				}
			case Aids.RUN_KICK: // 125 奔跑踢: TY3 翻越空翻帧 + TY0/1/2/4 计时退出
				ch.tryDashJumpCancel();
				if( ch.actionId != Aids.RUN_KICK ) return; // 被跳打断 (10961-10968) — 余下按新态下 tick 处理
				if( ch.type == 3 && ch.stateArg0 != 0 )
					ch.frameOverride = (ch.animTick - ch.stateArg0 >= 8) ? 35 : 34; // +436=+444 命中翻越: F(tick−436≥8)?35:34 (27084-27121)
				{
					var end = SeqTable.transitionTick(ch.actionId, ch.type, ch.bossType);
					if( end > 0 && ch.animTick >= end )
						ch.setState(SeqTable.transitionNext(ch.actionId, ch.airborne, ch.bossType));
				}
			case Aids.RUN_ROLL_CRASH: // 187 (33169-33171): +444%4==0 → Karaburi(dword_4B9A08) 滚转 SE;
				//   帧 +204=444/4%6+239 由 seq 循环驱动; 无计时出口 (transitionTick=-1) — 落地走 landDispatch → 13
				if( ch.animTick % 4 == 0 ) kd.res.SoundBank.playSe("Karaburi");
			case Aids.VICTORY: // 81 胜利姿势 (sub_4097FE case 0x51 L15873-16240): 帧梯按体格/流派, 定格无出口;
				// 音效: 美铃 tick4 Tsukitobasi, 其余 tick8 (TY4 tick12) Hit02; 输入使能由提交器 default 全清 (12976-12982);
				// 体格映射: switch(+188) — 1=美铃梯, 2/3 各有专用梯 (15912-15978), 仅 default(0/≥4) 走 type 流派支
				{
					var vt = ch.animTick;
					ch.victorySO = true;
					if( ch.bossType == 1 ) {
						ch.frameOverride = vt < 5 ? 6 : vt < 10 ? 7 : vt < 15 ? 8 : vt < 20 ? 9 : 60;
						if( vt == 4 ) kd.res.SoundBank.playSe("Tsukitobasi"); // dword_4B9A24 (L15903-15905)
						if( vt == 8 ) kd.res.SoundBank.playSe("Hit02"); // dword_4B9A10
					} else if( ch.bossType == 2 ) { // 专用梯 (15912-15941): F12/17/18/19/115, +212 恒 1
						ch.frameOverride = vt < 4 ? 12 : vt < 8 ? 17 : vt < 12 ? 18 : vt < 26 ? 19 : 115;
						if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
					} else if( ch.bossType == 3 ) { // 专用梯 (15942-15978): F12/13/14/15/16/115
						ch.frameOverride = vt < 4 ? 12 : vt < 8 ? 13 : vt < 12 ? 14 : vt < 22 ? 15 : vt < 26 ? 16 : 115;
						if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
					} else {
						switch( ch.type ) {
							case 1: // TY1 (15984-16025)
								ch.frameOverride = vt < 4 ? 4 : vt < 8 ? 5 : vt < 10 ? 6 : vt < 21 ? 7 : vt < 25 ? 8 : 69;
								ch.victorySO = ch.frameOverride != 69;
								if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
							case 2: // TY2 (16026-16088)
								ch.frameOverride = vt < 4 ? 5 : vt < 8 ? 6 : vt < 12 ? 7 : vt < 16 ? 8 : vt < 20 ? 9 : vt < 24 ? 10 : vt < 28 ? 11 : vt < 32 ? 3 : 69;
								ch.victorySO = ch.frameOverride != 3 && ch.frameOverride != 69;
								if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
							case 3: // TY3 (16090-16137)
								ch.frameOverride = vt < 4 ? 6 : vt < 8 ? 7 : vt < 12 ? 8 : vt < 16 ? 9 : vt < 20 ? 3 : vt < 24 ? 5 : 69;
								ch.victorySO = ch.frameOverride != 69;
								if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
							case 4: // TY4 (16139-16200)
								ch.frameOverride = vt < 4 ? 6 : vt < 8 ? 7 : vt < 12 ? 8 : vt < 16 ? 9 : vt < 26 ? 10 : vt < 30 ? 11 : vt < 34 ? 7 : vt < 38 ? 6 : 69;
								ch.victorySO = ch.frameOverride != 69;
								if( vt == 12 ) kd.res.SoundBank.playSe("Hit02");
							default: // TY0 (16204-16239)
								ch.frameOverride = vt < 4 ? 4 : vt < 8 ? 5 : vt < 20 ? 6 : vt < 25 ? 4 : 69;
								ch.victorySO = ch.frameOverride != 69;
								if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
						}
					}
				}
			case Aids.TELEPORT: // 200 テレポート (case 0xC8 L34307-34333)
				if( ch.animTick == 1 ) {
					// +257=2(命中帧阶段, 无字段) / +252=0(受击框抑制 → hurtBox animTick<16 门等效);
					// +440 = sign(+224)+8×sign(+225)+9 — +224/225 累计杆量无字段, 以持键瞬值取号
					var jx = ch.input != null ? ((ch.input.right ? 1 : 0) - (ch.input.left ? 1 : 0)) : 0;
					var jy = ch.input != null ? ((ch.input.down ? 1 : 0) - (ch.input.up ? 1 : 0)) : 0;
					ch.stateArg1 = jx + 8 * jy + 9;
					kd.res.SoundBank.playSe("Teleport"); // dword_4B9AE8 = SE_TABLE[59]
				}
				ch.specialOverlay = false;                               // +212=0 (每 tick)
				ch.frameOverride = Std.int(ch.animTick / 4) % 2 + 273;      // +204 = +444/4%2+273
				if( ch.animTick == 16 ) {
					// sub_42526D(this, +436) 落点执行; +252=1 → hurtBox 门随 tick16 自动恢复
					if( ch.battle != null ) ch.battle.teleportMove(ch);
				}
				if( ch.animTick >= 32 ) ch.setState(Aids.GRAB1);            // +432=50
			case Aids.YAMADA_FLASH:
				if( ch.animTick > 60 ) ch.setState(Aids.YAMADA_STRIKE);
			case Aids.STUN_BURST: // 96 起身爆气 (sub_426990 case0x60 L31721-31759): C 不写帧, 保持 F15
				if( ch.animTick == 1 && ch.battle != null )
					ch.battle.pushFx({ owner: ch, type: 17, age: -1, x: 8, y: -6, param: ch.facing > 0 ? 0 : 1 }); // L31721-31733 {x=8,y=-6,param=+424}
				if( ch.animTick == 15 ) kd.res.SoundBank.playSe("Special18"); // dword_4B9AA8
				if( ch.animTick == 60 ) {
					ch.projAtk = Std.int(7 * ch.maxHp / 20); // +240 = 7×sub_41D61F(+500 MaxHP)/20
					ch.dmgMode = 2;                       // +254=2 直伤不除防 (+248=2 击飞型 → hitType 表)
					ch.noGuard = true;                    // +255=0 不可防御 (L31745 区)
					ch.teamHit = 1;                       // +253=1 爆气可击同队 (L31742)
				}
				// t60/61 + t62..64 奇数 → sub_465986 屏闪重触发 (+2544=1/+2545=0, 黑白 2t 交替)
				if( (ch.animTick >= 60 && ch.animTick <= 61) || (ch.animTick >= 62 && ch.animTick < 65 && ch.animTick % 2 == 1) ) {
					if( ch.battle != null ) ch.battle.startFloorFlash();
				}
				if( ch.animTick >= 75 ) ch.setState(Aids.IDLE);
			case Aids.MORPH: // 95 变身 (sub_4097FE case0x5F L31644-31716): +524=目标; 复制 +190脸/+192/全属性, 不复制 +195 流派
				if( ch.animTick == 1 ) {
					var t = ch.battle != null ? ch.battle.findMorphTarget(ch) : null; // sub_46588C: 随机存活非Boss槽, 不限敌我
					if( !ch.morphOn && t != null ) {
						ch.morphPunch = ch.punch; ch.morphKick = ch.kick; ch.morphThw = ch.thw;
						ch.morphWeapon = ch.weapon; ch.morphWt = ch.wt; ch.morphAgl = ch.agl;
						ch.morphJmp = ch.jmp; ch.morphDef = ch.defense; ch.morphRev = ch.rev;
						ch.morphFace = ch.faceId;
						ch.punch = t.punch; ch.kick = t.kick; ch.thw = t.thw;
						ch.weapon = t.weapon; ch.wt = t.wt; ch.agl = t.agl;
						ch.jmp = t.jmp; ch.defense = t.defense; ch.rev = t.rev;
						ch.faceId = t.hudFaceId(); // +190 = sub_420F74(目标) — 目标也变身时取其原脸(+528)
						ch.morphOn = true;
					} else if( ch.morphOn ) {
						ch.punch = ch.morphPunch; ch.kick = ch.morphKick; ch.thw = ch.morphThw;
						ch.weapon = ch.morphWeapon; ch.wt = ch.morphWt; ch.agl = ch.morphAgl;
						ch.jmp = ch.morphJmp; ch.defense = ch.morphDef; ch.rev = ch.morphRev;
						ch.faceId = ch.morphFace;
						ch.morphOn = false;
					}
					if( ch.brain != null ) ch.brain.initPersonality(); // L31704: 双向均重掷 AI 人格 (攻击性/拳腿比随属性变)
					kd.res.SoundBank.playSe("Special17"); // C L31168: 变身 (174) → Special17 (旧版误绑 Special08)
				}
				if( ch.animTick >= 8 ) ch.setState(ch.airborne ? Aids.GRAB1 : Aids.IDLE);
			case Aids.BOSS_SUPER_B:
				if( ch.animTick == 2 ) { kd.res.SoundBank.playSe("Special02"); ch.velX = ch.facing * (ch.stateArg0 == 2 ? 400 : 200); ch.velZ = -200; ch.gravity = 30; ch.airborne = true; }
			case Aids.BOSS_SUPER_C: // 205 (C L33100+): t2/t40 → Special01
				if( ch.animTick == 2 || ch.animTick == 40 ) kd.res.SoundBank.playSe("Special01");
				strikeTickTail(ch); // t80 计时出口 (原 default 路径)
			case Aids.BOSS_SUPER_D:
				if( ch.animTick == 10 ) { kd.res.SoundBank.playSe("Special03"); ch.velX = ch.facing * 250; ch.velZ = -400; ch.gravity = 30; ch.airborne = true; }
			case Aids.BOSS_COMBO: // 97 J·スルー: t1 +264=112 强制受害反应 (命中链见 Battle.applyHit)
				if( ch.animTick == 1 ) ch.forcedVictimAid = Aids.COUNTER_VICTIM;
				strikeTickTail(ch); // 帧/出口走 SeqTable (97 条目)
			case Aids.REBOUND_UP: // 76 反弹起身 (sub_417C83 被持受害释放通用出口 L18400-18430):
				// t1 全速清零 + vz=-300/g30/+304=0; F16 恒 (SeqTable); 无 tick 出口 — 落地链 →44/45
				if( ch.animTick == 1 ) {
					ch.velX = ch.velY = ch.velZ = 0;
					ch.decX = ch.decY = 0;
					ch.bufX = ch.bufY = 0;
					ch.velZ = -300;
					ch.gravity = 30;
					ch.airborne = true;
					ch.holding = null;
					ch.heldBy = null;
					ch.conMask = 0;
				}
			case Aids.MATE_THROW: // 86 美铃同伴投·攻方 (sub_426990 L35224-35398, BO==1 rand%2 代 57)
				var vic = ch.holding; // +304 = 被持受害
				if( ch.animTick == 1 ) {
					if( vic != null ) {
						vic.throwDmg = Fighter.compressThrow(ch.thwVal()); // sub_4175B4(1) 投 stat → sub_41EF8A 受害 +242 延迟伤害
						vic.stateArg0 = vic.stateArg1 = vic.stateArg2 = 0; // sub_423CF2 清受害场
						vic.conMask = 0;
					}
					// sub_464AC9 索第二目标 (排除被持者): 命中 → +436 主轴定向 (0横/1近/2远) + +424 朝向目标
					ch.mateTarget = ch.battle != null ? ch.findMateTarget() : null;
					if( ch.mateTarget != null ) {
						var dx = ch.wx - ch.mateTarget.wx;
						var dy = ch.wy - ch.mateTarget.wy;
						ch.stateArg0 = Math.abs(dx) > Math.abs(dy) ? 0 : (dy <= 0 ? 2 : 1);
						ch.facing = dx < 0 ? 1 : -1;
					} else ch.stateArg0 = 0;
				}
				// 出口 (L35272-35280): >40 / t<21 受害断链 / 2..20 受害非 87 → 3
				if( ch.animTick > 40
					|| (ch.animTick < 21 && vic == null)
					|| (ch.animTick >= 2 && ch.animTick < 21 && vic != null && vic.actionId != Aids.MATE_HELD) ) {
					ch.holding = null;
					ch.setState(Aids.IDLE);
				} else if( vic != null ) {
					if( ch.animTick == 1 ) kd.res.SoundBank.playSe("Tsukami");      // dword_4B9A1C
					if( ch.animTick == 16 ) kd.res.SoundBank.playSe("Tsukitobasi"); // dword_4B9A24 (L35338)
					// 尘烟特效 sub_422B5C 系 (type15/16/19 受害位偏移) — 复刻特效池无世界坐标槽, 省略 (视觉向)
					if( ch.animTick == 21 ) {
						vic.setState(Aids.MATE_FLY); // sub_426050(+304, 88) + sub_408F50
						var t2 = ch.mateTarget;
						var dx2 = t2 != null ? t2.wx - vic.wx : 0;
						// 二目标须处攻方朝向半平面 (L35359-35361: dx≥0↔+424==1)
						if( t2 != null && t2 != vic && ((dx2 >= 0) == (ch.facing > 0)) ) {
							var dy2 = t2.wy - vic.wy;
							var dz2 = t2.wz - (vic.wz + 1700); // 受害被举 +17px 位差 (L35366)
							var hAng = Math.atan2(dy2, dx2);
							var vAng = Math.atan2(dz2, dx2);
							vic.velX = Std.int(Math.cos(hAng) * 800);
							vic.velY = Std.int(Math.sin(hAng) * 800);
							vic.velZ = Std.int(Math.sin(vAng) * 800);
							if( vic.velZ < 0 ) vic.velZ = 0; // L35382: 负 Z 钳 0
							ch.holding = null; // +304=0 (L35387)
						} else {
							vic.velX = ch.facing > 0 ? 800 : -800; // L35391: ±800 直飞
							vic.velY = 0;
							vic.velZ = 0;
						}
					}
				}
			case Aids.MATE_HELD: // 87 同伴投·被持受害 (case 0x57 L28628-28649): +392=1 恒; 持有者非 86 → 50
				ch.airborne = true;
				if( ch.animTick >= 2 && (ch.heldBy == null || ch.heldBy.actionId != Aids.MATE_THROW) ) {
					ch.heldBy = null; // +304=0
					ch.velX = ch.velY = ch.velZ = 0;
					ch.decX = ch.decY = 0;
					ch.bufX = ch.bufY = 0; // L28641-28646: 372/376/340/344/348 全清
					ch.setState(Aids.GRAB1); // C: +392 恒 1 → 恒 50 (L28636-28639)
				}
			case Aids.MATE_FLY: // 88 同伴弹·飞行受害体 (case 0x58 L28650-28667): t1 弹体化; F214 恒 (SeqTable)
				if( ch.animTick == 1 ) {
					ch.throwFrom = ch.heldBy; // +316: 持有者→投掷者归属 (落地自伤 + 弹体豁免)
					ch.heldBy = null; // +304=0
					ch.airborne = true; // +392=1
					ch.projAtk = ch.throwDmg; // sub_41F169(+242): 延迟投伤害 → +240 弹体攻击力
					ch.stateArg0 = 0; // +436=0 (落地 ++ 计数)
					ch.noGuard = true;  // +255=0 不可防御
					// +248=0(hitType 88→0) / +253=1 / +254=2(dmgMode 入场); 命中槽走 isMemsetTick(88)
				}
			case Aids.COUNTER_THROW: // 98 J·スルー反身投·攻方 (case 0x62 L31955-31981):
				// t1 翻面; t4-7 +304=0 断受害链; 帧梯 F129/130/133/134 (SeqTable); t>24 且落地 → 4
				if( ch.animTick == 1 ) ch.facing = -ch.facing;
				if( ch.animTick >= 4 && ch.animTick < 8 ) ch.holding = null;
				if( ch.animTick > 24 && !ch.airborne ) ch.setState(Aids.IDLE_WINK);
			case Aids.COUNTER_VICTIM: // 112 反掷受害飞行体 (case 0x70 L31982-32098)
				if( ch.animTick == 1 ) {
					ch.velX = ch.velY = ch.velZ = 0;
					ch.decX = ch.decY = 0;
					ch.bufX = ch.bufY = 0;
					ch.gravity = 0;
					if( ch.counterStock != 0 ) ch.counterStock--; // --+469 (L31993)
					ch.airborne = true;
					var dir = ch.stateArg0 == 0 ? 1 : -1; // +436 = 2×(+436==0)−1 (L32000)
					ch.stateArg0 = 0;
					ch.velX = 400 * dir; // C 写 +372; 复刻飞行体速度走 velX 约定
					ch.velZ = -550;
					ch.gravity = 30;
					ch.attackDepth = 10; // +250=10
					ch.dmgMode = 1;      // +254=1
					ch.invuln = 300;     // +177=1 (飞行全程; 失败出口归还清除)
					ch.invulnBlink = false; // 84 无敌不闪 (C 仅生成保护期/道具15 写 +176)
					ch.projAtk = ch.throwDmg; // sub_41F169(+242) → +240 (L32015)
					ch.throwFrom = ch.heldBy; // +316 = +304 (L32020)
					// +453[+440]=-1: 飞行体不再命中投掷者槽位
					if( ch.battle != null && ch.heldBy != null ) ch.battle.blockHitPair(ch, ch.heldBy);
				} else if( ch.animTick == 8 ) {
					ch.heldBy = null; // +304=0 (L32024)
					ch.velX = 700 * (ch.velX >= 0 ? 1 : -1); // ±700 同号续飞 (L32029, C +372)
					ch.velZ = -100;
					ch.gravity = 30;
				}
				// t2-7 攻方断链/非 98 → +469 归还 + 清无敌 → 76 (L32039-32050)
				if( ch.animTick > 1 && ch.animTick < 8
					&& (ch.heldBy == null || ch.heldBy.actionId != Aids.COUNTER_THROW) ) {
					ch.invuln = 0;
					ch.counterStock = 1;
					ch.velX = 0; ch.decX = 0; ch.velZ = 0; ch.gravity = 30;
					ch.setState(Aids.REBOUND_UP);
				}
				// 帧 (L32054-32096): +436≠0(落地后) → 顺/逆 F17/F28; 前段 <3→F13, 3-5→F17/28, ≥6→F49
				ch.specialOverlay = false; // +212=0
				if( ch.stateArg0 != 0 ) {
					ch.frameOverride = (ch.velX <= 0 && ch.facing < 0) || (ch.velX >= 0 && ch.facing > 0) ? 17 : 28;
				} else if( ch.animTick < 3 ) {
					ch.frameOverride = 13;
				} else if( ch.animTick < 6 ) {
					ch.frameOverride = (ch.velX <= 0 && ch.facing < 0) || (ch.velX >= 0 && ch.facing > 0) ? 17 : 28;
				} else {
					ch.frameOverride = 49;
				}
			case Aids.BOSS_SUPER_A: // 201 BO超杀A (case 0xC9 L34581-34665; 206 t<10 命中升级)
				if( ch.animTick == 1 ) {
					ch.airborne = false; // +392=0
					ch.velX = ch.velY = ch.velZ = 0;
					ch.decX = ch.decY = 0;
					ch.gravity = 0;
					ch.projAtk = Std.int(ch.punchVal() * 2.5 + ch.punchVal() * ch.jmpVal() / 100); // +240 = 拳×2.5 + 拳×跳力/100 (L34601-34604)
					ch.hitGrade = 1; // +259=1 (L34598; 204/205/206 在 >203 公共入场块)
					// +248=7(hitType 表) / +257=1 / +452=-1(恒 255 单次, cooldownOf 缺省同效) / +260=1 / +213=-1
				}
				ch.specialOverlay = true; // +212=1 恒 (L34607)
				if( ch.animTick == 4 ) kd.res.SoundBank.playSe("Tsukitobasi"); // LABEL_3443 → dword_4B9A24
				if( ch.animTick == 8 ) {
					kd.res.SoundBank.playSe("Special03"); // dword_4B9A40 (L34651, SE 表 L61512)
					ch.airborne = true;
					ch.velX = 200 * ch.facing;          // +340=±200 推进 (L34653)
					ch.decX = Std.int(-ch.velX / 20);   // +352 = −+340/20 = ∓10 减速 (L34654)
					ch.velZ = -600;
					ch.gravity = 30;
				}
				if( ch.animTick == 28 ) { ch.bufX = 0; ch.velX = 0; ch.decX = 0; } // L34661-34663: 372/340/352 停进
				// 出口走落地 default → 13 (C 无专案)
			case Aids.KUBIKARI_THROW: // 99 首刈り投げ·攻方 (case 0x63 L32099-32343)
				if( ch.animTick == 1 ) {
					ch.airborne = true;                       // +392=1
					ch.bufX = ch.bufY = 0;                       // +372/+376
					ch.velX = ch.velY = ch.velZ = 0;                // +340/+344/+348
					ch.decX = ch.decY = 0;                       // +352/+356
					ch.gravity = 0;                           // +360
					kd.res.SoundBank.playSe("Tsukami");    // dword_4B9A1C = SE表[8] (L32111)
				}
				ch.specialOverlay = ch.bossType == 2 || ch.bossType == 3; // +212 (L32113-32116)
				{
					// 体格梯: 体格 2/3 提前 (吸附<18/发射 18/断链 28/出口 35),
					// 普通 (吸附<25/发射 25/断链 36/出口 42); v319=横向偏移(面向右取反), v320=高度偏移
					var bossLad = ch.bossType == 2 || ch.bossType == 3;
					var throwT = bossLad ? 18 : 25;
					var unlinkT = bossLad ? 28 : 36;
					var exitT = bossLad ? 35 : 42;
					var ofsX = 0, ofsZ = 0;
					if( bossLad ) {
						// F74(6-11)/F75(12-17)/F76(18-23)/F77(24-28)/F79(29-33 突进)/F28(34)/空中F4+缓降‖落13(35+)
						if( ch.animTick >= 6 ) {
							if( ch.animTick >= 12 ) {
								if( ch.animTick >= 18 ) {
									if( ch.animTick >= 24 ) {
										if( ch.animTick >= 29 ) {
											if( ch.animTick >= 34 ) {
												if( ch.animTick >= 35 ) {
													if( ch.airborne ) { ch.gravity = 30; ch.frameId = 4; }
													else ch.setState(Aids.HIT2);
												} else ch.frameId = 28;
											} else ch.frameId = 31;
										} else {
											ch.velX = 50 * ch.facing; ch.bufY = 0; ch.velZ = 0; ch.frameId = 79; // +372=±50/+376=0/+348=0
										}
									} else { ofsX = -1600; ofsZ = -100; ch.frameId = 77; }
								} else { ofsX = -1200; ofsZ = -2400; ch.frameId = 76; }
							} else { ofsX = 0; ofsZ = -3000; ch.frameId = 75; }
						} else { ofsX = 1200; ofsZ = -2400; ch.frameId = 74; }
					} else {
						// F181(<9)/F182(9-16)/F183(17-24)/F184(25-32)/F122(33-36 突进)/F23(37-40)/F20(41)/空中F25+缓降‖落13(42+)
						if( ch.animTick >= 9 ) {
							if( ch.animTick >= 17 ) {
								if( ch.animTick >= 25 ) {
									if( ch.animTick >= 33 ) {
										if( ch.animTick >= 37 ) {
											if( ch.animTick >= 41 ) {
												if( ch.animTick >= 42 ) {
													if( ch.airborne ) { ch.gravity = 30; ch.frameId = 25; }
													else ch.setState(Aids.HIT2);
												} else ch.frameId = 20;
											} else ch.frameId = 23;
										} else {
											ch.velX = 50 * ch.facing; ch.bufY = 0; ch.velZ = 0; ch.frameId = 122;
										}
									} else { ofsX = -1600; ofsZ = -100; ch.frameId = 184; }
								} else { ofsX = -1200; ofsZ = -2400; ch.frameId = 183; }
							} else { ofsX = 0; ofsZ = -3000; ch.frameId = 182; }
						} else { ofsX = 1200; ofsZ = -2400; ch.frameId = 181; }
					}
					if( ch.animTick < unlinkT ) { ch.bufX = 0; ch.velZ = 0; } // L32186/32300: 悬持期停进
					var vic113 = ch.holding != null && (ch.holding.actionId == Aids.VICTIM_KUBIKARI_AIR
						|| ch.holding.subActionId == Aids.VICTIM_KUBIKARI_AIR); // GetSchedulerProxy(+304) — 现行/待执行兼容
					if( ch.animTick < throwT && ch.holding != null && vic113 ) {
						if( ch.facing > 0 ) ofsX = -ofsX;              // +424==1 → v319 取反
						ch.bufX = ofsX + ch.holding.wx - ch.wx;              // +372 = 吸附位 − 自身 x
						ch.bufY = ch.holding.wy - ch.wy;                     // +376
						ch.velZ = ofsZ + ch.holding.wz - ch.wz;              // +348 = 目标高度 − 自身 z
					} else {
						if( ch.animTick == throwT ) {                  // 发射 tick: ±600 突进 + +348=1600
							ch.bufX = 600 * ch.facing;
							ch.velZ = 1600;
						} else if( ch.animTick == unlinkT ) {          // 断链 tick: +304=0 + Tsukitobasi
							ch.holding = null;
							kd.res.SoundBank.playSe("Tsukitobasi"); // dword_4B9A24 = SE表[10]
						}
					}
					// 吸附窗内受害断链/非 113 → 中止: +304=0, +432=50 (L32217-32226/32331-32340)
					if( ch.animTick > 1 && ch.animTick < throwT && !vic113 ) {
						ch.holding = null;
						ch.setState(Aids.GRAB1);
					}
				}
			case Aids.VICTIM_KUBIKARI_AIR: // 113 首刈り投げ受害空 (case 0x71 L32344-32447)
				if( ch.animTick == 1 ) {
					ch.airborne = true;                     // +392=1
					ch.bufX = ch.bufY = 0;                     // +372/+376
					ch.velX = ch.velY = ch.velZ = 0;              // +340/+344/+348
					ch.decX = ch.decY = 0;                     // +352/+356
					ch.gravity = 0;                         // +360
					if( ch.throwFrom != null ) ch.stateArg1 = ch.throwFrom.bossType; // +440 = +304 的 +188 (攻方体格变体)
					ch.conMask = 0;                         // memset +453/+461 (L32359-32360)
				} else if( ch.animTick == 2 && ch.throwFrom != null ) {
					ch.scriptDamage(Std.int(ch.thwVal() * 60 / 100), ch.throwFrom); // sub_41EF8A(60%×sub_4175B4(1)) (L32366-32368)
					ch.projAtk = ch.throwDmg;                  // sub_41F169(+242) → +240
					if( ch.battle != null ) ch.battle.blockHitPair(ch, ch.throwFrom); // +453[攻方槽]=-1 (L32370-32372)
				}
				ch.specialOverlay = false;                  // +212=0
				{
					var bossVic = ch.stateArg1 == 2 || ch.stateArg1 == 3; // +440==2‖3 → 体格变体梯
					var launchT = bossVic ? 18 : 25;
					var landT = bossVic ? 24 : 33;
					// 帧梯: 前段 F15, 中段 F13, 发射窗 F19 (L32378-32398/32412-32426)
					if( bossVic ) {
						if( ch.animTick >= 6 ) {
							if( ch.animTick >= 18 && ch.animTick < 20 ) ch.frameId = 19;
							else if( ch.animTick < 18 ) ch.frameId = 13;
						} else ch.frameId = 15;
					} else {
						if( ch.animTick >= 9 ) {
							if( ch.animTick >= 25 && ch.animTick < 29 ) ch.frameId = 19;
							else if( ch.animTick < 25 ) ch.frameId = 13;
						} else ch.frameId = 15;
					}
					ch.velZ = 0; // +348=0 悬空 (L32383/32428)
					if( ch.animTick == launchT ) {            // 发射: 翻面 + vz=-3200 + +392=1
						ch.facing = -ch.facing;                  // +424=(+424==0)
						ch.velZ = -3200;
						ch.airborne = true;
					}
					if( ch.animTick == landT ) ch.setState(Aids.VICTIM_KUBIKARI_LAND); // +432=114
					// 断链中止 (L32400-32408/32437-32444): +304 空 ‖ tick>2 且攻方非 99 → +304=0, +432=76
					var atkGone = ch.throwFrom != null && ch.throwFrom.actionId != Aids.KUBIKARI_THROW
						&& ch.throwFrom.subActionId != Aids.KUBIKARI_THROW;
					if( ch.throwFrom == null || (ch.animTick > 2 && atkGone) ) {
						ch.throwFrom = null;
						ch.setState(Aids.REBOUND_UP);
					}
				}
			case Aids.COMBINE_WAIT: // 82 同队合体待机 (sub_465E7E L51316, KD.exe.c 10512/11212/12897): F29 握手对立待机
				ch.velX = ch.velY = ch.velZ = 0;
				ch.decX = ch.decY = 0;
				var pa = ch.partnerTarget != null ? ch.partnerTarget.actionId : -1;
				var psa = ch.partnerTarget != null ? ch.partnerTarget.subActionId : -1;
				var partnerInCombine = (pa == Aids.COMBINE_WAIT || pa == Aids.COMBINE_ATTACK || psa == Aids.COMBINE_WAIT || psa == Aids.COMBINE_ATTACK);
				if( ch.partnerTarget == null || ch.partnerTarget.dead || ch.partnerTarget.hp <= 0 || !partnerInCombine ) {
					ch.partnerTarget = null;
					ch.combineAura = -1;
					ch.setState(Aids.IDLE);
				} else if( !ch.isCombineLeader && ch.partnerTarget != null ) {
					// 跟随者每 tick 吸到领队身前 14px (面向侧), 同 Y, 走移动管线避免穿墙/进坑
					var st = ch.battle != null ? ch.battle.map : null;
					var tx = ch.partnerTarget.wx + 1400 * ch.partnerTarget.facing;
					var ty = ch.partnerTarget.wy;
					if( st != null ) {
						if( tx != ch.wx ) ch.moveAxisX(st, tx - ch.wx);
						if( ty != ch.wy ) ch.moveAxisY(st, ty - ch.wy);
					} else {
						ch.wx = tx;
						ch.wy = ty;
					}
					ch.facing = ch.partnerTarget.facing > 0 ? -1 : 1;
				}
			case Aids.COMBINE_ATTACK: // 85 多段瞬移拳·合体绝招 (sub_426990 L28304-28621, 逐 tick 核实)
				if( ch.animTick <= 60 ) {
					// 蓄力瞬移段 (L28314-28350): v394=(t-1)/4%6, 跟随者+3; 无每4tick音效 (旧 Teleport 误);
					// +372=0 每 tick 重写 (L28326) — ±700 仅 (t-1)%4==0 换向 tick (L28328-28348)
					var phase = Std.int((ch.animTick - 1) / 4) % 6;
					if( !ch.isCombineLeader ) phase = (phase + 3) % 6;
					ch.frameOverride = (phase != 0 && phase != 3) ? 173 : 29;
					ch.combineHidden = (phase == 4 || phase == 5); // +176 闪烁 (L28324-28325)
					ch.bufX = 0; // +372 每 tick 清 0 (L28326) — 缓冲位不吃地面摩擦, velX(+340) 会被砍半
					if( (ch.animTick - 1) % 4 == 0 ) {
						switch( phase ) {
							case 1, 4:
								ch.bufX = 700 * ch.facing;
							case 2, 5:
								ch.facing = -ch.facing; // +424=(+424==0); +372 已清 0 (L28339-28340)
							case 0, 3:
								ch.bufX = -700 * ch.facing;
						}
					}
				} else {
					// t61 发射块 (L28352-28410): +304 伙伴在 → 双方 +348=-1200/+360=30/+392=1;
					// 仅领队再 SE/+248/+213=-1/+255=0/+254=1 + memset(+453/+461) + +312=sub_466127,
					// 随后同 tick 落 LABEL_1007 追踪 — C 无独立 t61 帧: 领队 +204 被追踪帧覆写, 跟随者冻结蓄力帧
					if( ch.animTick == 61 && ch.partnerTarget != null ) {
						ch.velZ = -1200;
						ch.gravity = 30;
						ch.airborne = true;
						if( ch.isCombineLeader ) {
							// +254=1 已在入场 dmgMode; +248 按 TY 经 hitType 表
							var se = switch( ch.type ) {
								case 1: "Special20";
								case 2: "Special08";
								case 3, 4: "Special04";
								default: "Special19";
							};
							kd.res.SoundBank.playSe(se);
							ch.noGuard = true; // +255=0 不可防御 (L28393)
							if( ch.battle != null ) ch.battle.clearHitMarks(ch); // memset +453/+461 (L28408-28409)
							var tgt = ch.battle != null ? ch.battle.pickCombineTarget(ch) : null; // +312=sub_466127
							ch.combineTarget = tgt;
							if( tgt != null ) tgt.combineTargetMark = true;
						}
					}
					// LABEL_1007 门 (L28412-28415): +312 && +304 && t<300 && 伙伴 AID==85 — 任一破走退出链
					// (查 subActionId: actionId 滞后一拍, 伙伴写 pending 退出即断链);
					// 跟随者 +312 恒为伙伴链非 0 → 其门只需伙伴在 85
					var partnerOk = ch.partnerTarget != null
						&& ch.partnerTarget.subActionId == Aids.COMBINE_ATTACK
						&& !ch.partnerTarget.gone();
					if( ch.animTick < 300 && partnerOk && (!ch.isCombineLeader || ch.combineTarget != null) ) {
						if( !ch.isCombineLeader ) {
							// 跟随者贴领队 +176=1 隐身 + 仅拷 +328/+332/+336 坐标 (L28590-28594),
							// +424/+340..376 不写 (留自身蓄力段残值), 不独立追踪 — +204 不写
							ch.combineHidden = true;
							ch.wx = ch.partnerTarget.wx;
							ch.wy = ch.partnerTarget.wy;
							ch.wz = ch.partnerTarget.wz;
							ch.airborne = ch.partnerTarget.airborne;
						} else {
							// 领队追踪段 (L28417-28587): 目标死(78/79/80,sub_41BE56 不查hp)/无敌(+177)→重选;
							// 被击倒未死(44-47, hp≤0) 仍是合法锁定 — 与 sub_466127 池一致
							var v394 = Std.int((ch.animTick - 1) / 4) % 6;
							if( ch.combineTarget != null
								&& (ch.combineTarget.gone() || ch.combineTarget.dead || ch.combineTarget.invuln > 0) ) {
								ch.combineTarget.combineTargetMark = false;
								var nt = ch.battle != null ? ch.battle.pickCombineTarget(ch) : null;
								ch.combineTarget = nt;
								if( nt != null ) nt.combineTargetMark = true;
							}
							// 朝向自旋 (L28421-28422): (t-1)%4==0 && v394∈{2,5} 翻 +424 — C 从不朝目标转
							if( (ch.animTick - 1) % 4 == 0 && (v394 == 2 || v394 == 5) ) ch.facing = -ch.facing;
							// 追踪段帧 (L28425-28499): v394%3 每 4 tick 一帧 — TY1/2→19:18 TY3→21:20 TY4→14/15/16 TY0→15:14
							var ph3 = v394 % 3;
							ch.frameOverride = switch( ch.type ) {
								case 1, 2: ph3 != 0 ? 19 : 18;
								case 3: ph3 != 0 ? 21 : 20;
								case 4: ph3 == 0 ? 14 : (ph3 == 1 ? 15 : 16);
								default: ph3 != 0 ? 15 : 14;
							};
							if( ch.combineTarget != null ) {
								var edx = ch.combineTarget.wx - ch.wx;
								var edy = ch.combineTarget.wy - ch.wy;
								var adx = edx > 0 ? edx : -edx;
								var ady = edy > 0 ? edy : -edy;
								// 主轴钳 (L28514-28577): X-major 严格 |dx|>|dy| (v269<=v268 走 Y);
								// 主轴 |delta|<限速 → 吸附全 delta, ≥限速 → ±限值 (X 150 / Y 60);
								// 副轴 = permille·次delta/1000, permille = 1000·|主vel|/|主delta| (主delta==0 → 0);
								// C 写 +372/+376 缓冲位 — 落地后地面摩擦不砍 (velX +340 会被 fricA 减半)
								var perm = 0;
								if( adx <= ady ) {
									ch.bufY = ady >= 60 ? (edy > 0 ? 60 : -60) : edy;
									if( edy != 0 ) perm = Std.int(1000 * (ch.bufY > 0 ? ch.bufY : -ch.bufY) / ady);
									ch.bufX = Std.int(perm * edx / 1000);
								} else {
									ch.bufX = adx >= 150 ? (edx > 0 ? 150 : -150) : edx;
									if( edx != 0 ) perm = Std.int(1000 * (ch.bufX > 0 ? ch.bufX : -ch.bufX) / adx);
									ch.bufY = Std.int(perm * edy / 1000);
								}
								// z 追踪 (+436>0 首落后启用, L28579-28585): +348=permille·dz/1000, <0→+392 复升空
								if( ch.stateArg0 > 0 ) {
									var dz = ch.combineTarget.wz - ch.wz - 400;
									ch.velZ = Std.int(perm * dz / 1000);
									if( ch.velZ < 0 ) ch.airborne = true;
								}
							}
						}
					} else {
						// 出口链 (L28597-28607): +348=0/+176=0/+177=0/+304=0 → +392?51:12
						ch.combineExit85();
					}
				}
			case Aids.COMBINE_FLY: // 84 同队举起投出追踪飞踢 (sub_426990 L28145-28302, 逐段核实)
				// 入场初始化在 commitState (velZ=+400/g=0/+436=-1/+312 目标选); 帧 169..172 SeqTable
				if( (ch.animTick - 1) % 6 == 0 ) kd.res.SoundBank.playSe("Special04"); // L28152: 每 6tick 连锁音 (+436 复用 SE 句柄)
				if( ch.combineTarget != null ) {
					var tdx = ch.combineTarget.wx - ch.wx;
					var tdy = ch.combineTarget.wy - ch.wy;
					var tdz = ch.combineTarget.wz - ch.wz - 400; // v396: 瞄目标上方 4px
					var adx = tdx > 0 ? tdx : -tdx;
					var ady = tdy > 0 ? tdy : -tdy;
					// 主轴钳 (L28183-28246): X-major 严格 |dx|>|dy| (v280<=v279 走 Y 主轴);
					// 主轴 |delta|<限速 → 吸附全 delta, ≥限速 → ±限值 (X 300 / Y 60);
					// 副轴 = permille·次delta/1000, permille = 1000·|主vel|/|主delta| (主delta==0 → 0);
					// C 追踪段不写 +424 — 朝向仅入场时按同伴方向定 (L18099);
					// C 写 +372/+376 缓冲位 — 落地后不吃地面摩擦 (velX +340 会被 fricA 减半)
					var perm = 0;
					if( adx <= ady ) {
						ch.bufY = ady >= 60 ? (tdy > 0 ? 60 : -60) : tdy;
						if( tdy != 0 ) perm = Std.int(1000 * (ch.bufY > 0 ? ch.bufY : -ch.bufY) / ady);
						ch.bufX = Std.int(perm * tdx / 1000);
					} else {
						ch.bufX = adx >= 300 ? (tdx > 0 ? 300 : -300) : tdx;
						if( tdx != 0 ) perm = Std.int(1000 * (ch.bufX > 0 ? ch.bufX : -ch.bufX) / adx);
						ch.bufY = Std.int(perm * tdy / 1000);
					}
					// z 追踪 tick≥6 (L28248-28255): +348=permille·dz/1000; ==0 → +348=dz 吸附; <0 → +392=1 复升空
					if( ch.animTick >= 6 ) {
						ch.velZ = Std.int(perm * tdz / 1000);
						if( ch.velZ == 0 ) ch.velZ = tdz;
						if( ch.velZ < 0 ) ch.airborne = true;
					}
				}
				// 出口 (L28154-28167): tick≥300 ∥ +312==0 ∥ 目标 AID==80 → +392?51:12
				if( ch.animTick >= 300 || ch.combineTarget == null || ch.combineTarget.actionId == Aids.DEAD_GONE ) {
					if( ch.combineTarget != null ) ch.combineTarget.combineTargetMark = false;
					ch.combineTarget = null;
					ch.partnerTarget = null;
					ch.setState(ch.airborne ? Aids.GRAB2 : Aids.HIT1);
				}
			case Aids.HUMAN_TORPEDO: // 178 (sub_426990 0xB2 L31593-31612): tick1 +304=0/+212=0/+257=1/+253=1(teamHitOf)/+248=-1/+213=-1;
				//   着地每 tick +340=±4·(+424) 驱动 (摩擦门 +340==0 不成立 → 贴地永不摩擦微加速滑);
				//   +372+=+340 受 +380 单向穿越钳 (16922-16940: 未达上限越界才钳, 已越不拉回); 帧 F162/163 每 4t 交替;
				//   t>8&&t%8==0 周期 memset (isMemsetTick 承)
				if( ch.animTick == 1 ) ch.specialOverlay = false; // +212=0
				if( !ch.airborne ) {
					var nv = ch.velX + 4 * ch.facing;
					var cap = ch.runV(); // +380 近似 (受害体残留奔跑上限)
					if( cap > 0 && ch.velX < cap && nv > cap ) nv = cap;
					else if( cap < 0 && ch.velX > cap && nv < cap ) nv = cap;
					ch.velX = nv;
				}
				ch.frameOverride = 162 + (Std.int((ch.animTick - 1) / 4) % 2);
			case Aids.SELF_TORPEDO: // 179 (0xB3 L31614-31648): tick1 +212=0/+257=1/+248=-1/+240=防/+213=-1;
				//   +340=±4 每 tick (含空中); +372 反向时 ×9/10 收敛 (31631-31636); 着地 +400=1 跳取消;
				//   帧 F164/165; 周期 memset 同 178
				if( ch.animTick == 1 ) ch.specialOverlay = false;
				if( ch.velX != 0 && (ch.velX > 0) != (ch.facing > 0) ) ch.velX = Std.int(ch.velX * 9 / 10);
				{
					var nv2 = ch.velX + 4 * ch.facing;
					var cap2 = ch.runV();
					if( cap2 > 0 && ch.velX < cap2 && nv2 > cap2 ) nv2 = cap2;
					else if( cap2 < 0 && ch.velX > cap2 && nv2 < cap2 ) nv2 = cap2;
					ch.velX = nv2;
				}
				ch.tryDashJumpCancel(); // 着地 !+392→+400=1 (31626): 滑行中可跳
				ch.frameOverride = 164 + (Std.int((ch.animTick - 1) / 4) % 2);
			case Aids.HEADBUTT: // 164: C L30784 仅 t8 播 Karaburi (无 Special)
				if( ch.animTick == 8 ) kd.res.SoundBank.playSe("Karaburi");
				strikeTickTail(ch); // 前4帧 A+B 跳取消 + t28 计时出口 (原 default 路径)
			case Aids.SUKURYU2: // 188 すくりゅうII (case 0xBC L33174-33212):
				//   每 tick +212=0; tick1: +436=0 + Sliding(dword_4B9A18) + +248=255 连打 +
				//   +372×=2 +380=+372 +352×=1.5 +240=(防+敏/2)/2 memset; t%10==0 memset
				//   (isMemsetTick); +204=t/4%4+245; |+372| ≤ 10×|+352| → +432=12
				ch.specialOverlay = false;
				if( ch.animTick == 1 ) {
					ch.stateArg0 = 0;
					kd.res.SoundBank.playSe("Sliding");
					ch.velX *= 2;
					ch.decX = Std.int(ch.decX * 1.5);
				}
				ch.frameOverride = Std.int(ch.animTick / 4) % 4 + 245;
				if( (ch.velX < 0 ? -ch.velX : ch.velX) <= 10 * (ch.decX < 0 ? -ch.decX : ch.decX) )
					ch.setState(Aids.HIT1);
			case Aids.DASH_GRAB: // 167 (L30962-31041): tick1 +308≠0 → +372/+376=锚身侧剩余位移, tick2 +372=±100·sign
				if( ch.animTick == 1 ) kd.res.SoundBank.playSe("Special09"); // C L31009
				if( ch.animTick == 1 && ch.dashGrabAnchor != null ) {
					var t = ch.dashGrabAnchor;
					var tx = t.wx - ch.facing * 50; // 锚 ±50 单位 = 0.5px 身侧 (L30979); 旧版 ×5000=50px 系单位误读
					var ty = t.wy;
					ch.bufX = tx - ch.wx; // +372=剩余位移 → physics 逐像素管线当 tick 抵达 (墙/高坎可拦, 同 C)
					ch.bufY = ty - ch.wy;
					ch.velX = 0; ch.velY = 0; // 位移全经 bufX/Y — 先行的摩擦/decX 衰减会把 +372 位移截半
					if( ch.battle != null && ch.battle.map != null ) {
						var tz = -100 * ch.battle.map.groundPx(Std.int(tx / 100), Std.int(ty / 100)); // sub_446497
						if( tz > ch.wz ) ch.velZ = tz - ch.wz;            // 落点地面更低: +348=落差, 本 tick 落地
						else if( tz < ch.wz ) { ch.velZ = 0; ch.wz = tz; } // 落点地面更高: 瞬吸上台 (+336=v338)
					}
				} else if( ch.animTick == 2 ) {
					ch.velX = 100 * ch.facing; // +372=100·sign(+372): 锚恒在面前 → sign 与朝向一致; 仅此 tick 写,
					ch.velY = 0; ch.velZ = 0;  // 其后 +340=0 由地面摩擦逐 tick 衰减 (~2px 止) — 旧版每 tick 重写=恒速滑行
				}
				{
					var end = SeqTable.transitionTick(ch.actionId, ch.type, ch.bossType);
					if( end > 0 && ch.animTick >= end )
						ch.setState(SeqTable.transitionNext(ch.actionId, ch.airborne, ch.bossType));
				}
			case Aids.CANNON_FLIGHT:
				// 140 人体炮弹 (原版 case 0x8C): 抛物线, 无 tick 出口 — 唯靠落地 (physics→landDispatch)
			case Aids.CANNON_FLIGHT2:
				// 141 机关滑行 (原版 case 0x8D): 水平减速直线, tick==40 → SA=12 且仅清 +352
				// (残速 +372 由地面摩擦滑停; 12/13 入场清 +392 — 28138-28142/12820-12827)
				if( ch.animTick >= 40 ) {
					ch.decX = 0;
					ch.airborne = false;
					ch.setState(Aids.HIT1);
				}
			default:
				if( Fighter.isStrikeState(ch.actionId) ) strikeTickTail(ch);
		}
	}

	/** 出招态 default 尾: 冲刺攻击跳打断 + 127..130 贴地回收 + 计时出口 (专属 case 的 AID 如需同行为须显式调用) */
	public static function strikeTickTail(ch:Fighter) {
		ch.tryDashJumpCancel(); // {125,126,166,97} 冲刺攻击跳打断 (10961-10968)
		// 127..130 无地面态: C 入场 +392=1, 落地 default → 13。贴地却仍留本 AID 时收回 13。
		if( !ch.airborne && (ch.actionId == Aids.AIR_KICK || ch.actionId == Aids.AIR_PUNCH
				|| ch.actionId == Aids.AIR_KICK_DASH || ch.actionId == Aids.AIR_PUNCH_DASH) ) {
			ch.setState(Aids.HIT2);
		} else {
			var end = SeqTable.transitionTick(ch.actionId, ch.type, ch.bossType);
			if( end > 0 && ch.animTick >= end )
				ch.setState(SeqTable.transitionNext(ch.actionId, ch.airborne, ch.bossType));
		}
	}

	/** 状态入口 (sub_409273 提交语义: +470 装填/防御计数清零等 + 出招入场物理) */
	public static function onEnterState(ch:Fighter) {
		// 脚本强帧/释放标记不跨状态 (骑乘 197-199/53-57 只属于 57/59)
		ch.frameOverride = -1;
		ch.stateArg2 = 0;
		// +250 纵深容差: 出招公共段每态入口重置 5 (sub_4097FE:13087), 部分招覆盖 (sub_426990 逐招)
		ch.attackDepth = 5;
		ch.dmgMode = 0; // tick1 默认 +254=0 (L13084)
		ch.noGuard = false; // tick1 默认 +255=1 可防御 (L13085)
		ch.teamHit = 0; // +253 提交清 0 (L13079); 弹体/爆气系各态入口再写 1/2
		ch.hitFx = -1; // +213 提交重置 -1 (L13080); 下表各态入口再写 5/24/26
		ch.forcedVictimAid = 0; // +264 每态重置 83=普通派发 (L13091); 复刻 0=无强制
		ch.hitGrade = 0; // +259 每态 tick1 清 (同一序言块 L13091)
		// 超必杀入场 (提交器 L13096-13107): 新 AID>203 tick1 → SuperCombo SE + type19 收缩环特效 {0,-16}
		if( ch.actionId > 203 ) ch.hitGrade = 1; // +259=1: 204/205/206 入场写点 L34351/34441/34496 (201 的在其 tick1 块 L34598)
		if( ch.actionId > 203 && ch.battle != null ) {
			ch.battle.pushFx({ owner: ch, type: 19, age: -1, x: 0, y: -16, param: 0 });
			kd.res.SoundBank.playSe("SuperCombo"); // dword_4B9AE0
		}
		switch( ch.actionId ) {
			case Aids.BODY_PROJECTILE, Aids.COMBINE_ATTACK: ch.dmgMode = 1; // 169/85 L31264/L28394
			case Aids.COMBINE_FLY: ch.dmgMode = 0; // 84 +248=1 走普通 4×atk/def
			case Aids.CANNON_FLIGHT, Aids.CANNON_FLIGHT2, 88: ch.dmgMode = 2; // 140/141/88 无视防
			case Aids.SPIN_DOWN: ch.noGuard = true; // 17 撞墙反弹 +255=0 (L15018-15030 区)
			default:
		}
		ch.teamHit = Fighter.teamHitOf(ch.actionId); // +253 入场重写组 (提交清 0 在 L2736)
		// +238 空中跳计数: 7/8 tick1 自增 (13284/13334); 落地清 0 在 landDispatch
		if( ch.actionId == Aids.TAKEOFF || ch.actionId == Aids.DASH ) ++ch.airJumpCt;
		switch( ch.actionId ) {
			// +213 命中演出覆盖 (tick1 写点): 61@14913=5 91@30389=5 97@31761=5 169@31262=5
			//   → Hit02; 159@30267/160@30313/161@30367=24 → Hit04; 166@30931=26 → Hit05
			case Aids.HIT_GUARD, Aids.AURA_PUNCH_CHARGE, Aids.BOSS_COMBO, Aids.BODY_PROJECTILE:
				ch.hitFx = 5;
			case Aids.DASH_JUMP_PUNCH, Aids.DASH_PUNCH_ALT, Aids.JUMP_PUNCH:
				ch.hitFx = 24;
			case Aids.RUN_SPIN:
				ch.hitFx = 26;
			default:
		}
		switch( ch.actionId ) {
			case 151, 161, 163, 169: ch.attackDepth = 10;
			case 154: ch.attackDepth = 12;
			case 164: ch.attackDepth = 6;
			case 165: ch.attackDepth = 9;
			default:
		}
		switch( ch.actionId ) {
			case Aids.GRAB1, Aids.GRAB2:
				// 50/51 入场 (sub_4097FE case 0x32/0x33, 13518-13523): +360=30 恢复重力 + +212=0。
				// 85 合体内部落地事件把 gravity 清 0 (landDispatch), z 追踪 velZ<0 再升空不补 gravity;
				// 出口入 51 若仍 g=0 则永远悬空卡落地缓冲帧 — 入口恢复是 C 的正规通路。
				ch.gravity = 30;
				ch.specialOverlay = false;
			case Aids.HIT_GUARD:
				// C L14906-14922: 反弹入口必须脱离抓持，否则 physics 会一直早退。
				ch.stateArg0 = 0;
				ch.frameOverride = 49;
				ch.projAtk = Std.int(Math.min(65535, 2 * ch.throwDmg));
				if( ch.heldBy != null ) {
					ch.throwFrom = ch.heldBy;
					if( ch.heldBy.holding == ch ) ch.heldBy.holding = null;
					ch.heldBy = null;
				}
				ch.conMask = 0;
			case Aids.JUMP_GUILLOTINE, Aids.JUMP_ELBOW, Aids.RUN_KICK:
				ch.stateArg0 = 0; // +436 触地反弹/翻越计数清零 (L29709/29739/27088)
			case Aids.GUARD:
				ch.guardHits = 0; // +221 进入防御清零 (11013/11602)
			case Aids.ROLL_SLAM: // 42: +436 = 翻滚方向 (按入场水平速度)
				ch.stateArg0 = ch.velX >= 0 ? 1 : 0;
			case Aids.WEAPON_THROW, 171, 172, 173, 180, 183, 184, 185, 186, 189, 190, 191, 192, 193, 194, 195, 196, 197, 198:
				if( ch.heldWeapon != null ) ch.throwWType = ch.heldWeapon.wtype;
			case Aids.HELD_FRONT, Aids.HELD_SIDE, Aids.HELD_BEHIND, Aids.HELD_SIDE2:
				loadGetupTimer(ch); // +470 装填 (12766-12782)
			case Aids.HOLD_FRONT, Aids.HOLD_BACK, Aids.HELD_FRONT2, Aids.HELD_BACK2,
				Aids.HOLD_CARRY, Aids.HELD_AIR, Aids.HELD_GROUND,
				Aids.VICTIM_SCREW, Aids.VICTIM_SPIKE, Aids.VICTIM_KUBIKARI_AIR,
				Aids.VICTIM_TRIPLE, Aids.VICTIM_FACE_GRAB, Aids.VICTIM_SHOULDER,
				Aids.VICTIM_SPIN, Aids.VICTIM_HUG, Aids.VICTIM_WINDMILL,
				Aids.VICTIM_PIN, Aids.VICTIM_OVERHEAD, Aids.MATE_HELD, Aids.COUNTER_VICTIM:
				// 被抓瞬间掉武器 (sub_41B990 受害写点末行 → sub_41F6DE L20005):
				// 57/58 与全部专用投 (90..108 受害 110..122) 经同一受害写点 — 持械者被抓即空手
				if( ch.holdWeapon && ch.battle != null ) ch.battle.dropWeapon(ch);
			case Aids.DEAD_PRONE, Aids.DEAD_SUPINE:
				ch.velX = ch.velY = 0;
				ch.decX = ch.decY = 0;
			case Aids.DEAD_GONE:
				if( ch.battle != null ) ch.battle.onFighterGone(ch); // 80 tick==1: 掉落+队伍计数 (16257-16298)
			default:
		}
		ch.applyStrikeEntry(ch.actionId);
	}

	/**
	 * +470 装填 (sub_409273 12766-12782): +246 + 150 − sub_423AC3(this,1), clamp 30..255。
	 * sub_423AC3 = りばーす(+518) 基础值按 HP 比例放大 (<10% ×1.5, <50% ×1.1)。
	 */
	public static function loadGetupTimer(ch:Fighter) {
		if( ch.getupTimer == 0 && ch.getupArmed == 1 ) {
			var t = ch.maxHitDamage + 150 - ch.reversValue();
			if( t < 30 ) t = 30;
			if( t > 255 ) t = 255;
			ch.getupTimer = t;
			ch.getupArmed = 0;
			ch.maxHitDamage = 0;
		}
	}
}
