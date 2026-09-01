package kd.fighter;

import kd.fighter.Aids;
import kd.fighter.SeqTable;

/**
 * Fighter — 战斗个体。
 * 物理 = KD.exe sub_402C05 (意图速度) + sub_4126CE (积分/地形碰撞) 的移植。
 *
 * 坐标系 (逆向确认):
 *   - 定点整数: 100 单位 = 1 屏幕像素; 地图格 8px = 800 单位。
 *   - wx/wy: 世界平面坐标 (wy 为纵深行方向, 每行 800 单位)。
 *   - wz: 高度, **向上为负**; 站立在高度 h px 的地面上时 wz = -100*h;
 *     下坠时 wz 向正方向增大。重力 gravity 每 tick 加到 velZ 上。
 *   - 渲染投影: footLocalY = anchorY + (wy + wz)/100 (StageView.stageMap 提供 anchorY)。
 *
 * 状态机: ActionID 驱动 (sub_408F50 提交语义: 本帧设 subActionId 即下一状态),
 * 帧号由 SeqTable(aid, tick) 决定; 流派专属库 / Boss 重映射在 resolveFrame 解析。
 */
class Fighter {

	public var battle:kd.core.Battle;

	// ---- 状态机字段 (C 偏移) ----
	public var actionId:Int = Aids.IDLE;       // +428
	public var subActionId:Int = 0;            // +432
	public var animTick:Int = 0;               // +444
	public var frameId:Int = 0;                // +204 (计算结果)
	public var specialOverlay:Bool = false;    // +212 (0=基础库, 1=流派专属库)
	public var type:Int = 0;                   // +195 流派 0..4
	public var bossType:Int = 0;               // +188 (0=普通, 1=美铃, 2=双截龙)
	public var holdPartner:Null<Fighter> = null; // +288 背负/举起
	public var holdWeapon:Bool = false;        // +480 持械

	// ---- 世界坐标 (定点: 100单位=1px) ----
	public var wx:Int = 12000;                 // +328 X
	public var wy:Int = 0;                     // +332 纵深 Y
	public var wz:Int = 0;                     // +336 高度 (向上为负)
	/** 每 tick 意图位移 (+340/+344/+348) */
	public var velX:Int = 0;
	public var velY:Int = 0;
	public var velZ:Int = 0;
	/** 减速量 (+352/+356, 每 tick 叠加到速度; 跑步衰减用) */
	public var decX:Int = 0;
	public var decY:Int = 0;
	/** 重力加速度 (+360, 加到 velZ; 普通跳=30) */
	public var gravity:Int = 0;
	/** 空中标志 (+392) */
	public var airborne:Bool = false;
	/** 外部位移缓冲 (+372/+376: 击退/传送带/空中漂移写入) */
	public var bufX:Int = 0;
	public var bufY:Int = 0;
	/** 短跳判定: 起跳后已消耗减半 */
	var shortHopDone:Bool = false;

	public var lastDamage:Int = 0;              // 最近一次实伤 (伤害数字弹出用)
	public var facing:Int = 1;                 // 1 右 / -1 左

	// ---- 战斗属性 ----
	public var hp:Int;
	public var maxHp:Int;
	public var stock:Int = 0;                  // HP 库存 (packed 高位, 原版显示于血条右侧)
	public var punch:Int = 0;
	public var kick:Int = 0;
	public var thw:Int = 0;
	public var weapon:Int = 0;                 // +508 武器攻击基数 (sub_41F380)
	public var wt:Int = 0;                     // +510 武器投基数 (sub_41F52F)
	public var agl:Int = 0;
	public var jmp:Int = 0;
	public var rev:Int = 0;                    // +518 りばーす
	public var def:Int = 0;
	public var faceId:Int = 0;                 // 自创角色也能带正确脸 (HUD/预览用)
	public var headId:Int = 0;
	public var name:String;
	public var charId:Int;                     // CharData 索引
	public var team:Int = 0;                   // 队伍
	public var playerIdx:Int = -1;             // -1 = CPU
	/** 已习得必杀指令 ID 列表 (C +520..522 三字节, sub_41BA53 查表; CharData.txt 列 15+) */
	public var specials:Array<Int> = [];

	// ---- 运行时状态 ----
	public var dead:Bool = false;
	public var hitStop:Int = 0;                // 命中停顿
	public var invuln:Int = 0;                 // 无敌帧
	public var guardHits:Int = 0;              // 防御累计 (8 发破防)
	public var koTick:Int = 0;
	public var damageCooldown:Int = 0;         // 伤害地面判定冷却
	/** 每次提交不同动作递增；Battle 用它将一次攻击窗口对同一目标限为一次命中。 */
	public var actionSerial:Int = 0;
	/** 原版动作参数 +436 的第一批映射；当前用于撞墙反弹方向。 */
	public var stateArg0:Int = 0;

	// ---- 输入 ----
	public var input:kd.core.PlayerInput;
	public var brain:Null<CpuBrain> = null;

	/**
	 * packed HP 显示值 (sub_474EB0, u16 @ fighter+214):
	 *   高位 v25 = stock (剩余 HP 库存), 低位 v26 = 当前血量 (0..255 标度)。
	 * 初始打包: sub_41D61F — min(255, maxHp) (生存模式按 CPU 倍率折算)。
	 */
	public function packedHp():Int {
		var cur = maxHp > 0 ? Std.int(hp * 255 / maxHp) : 0;
		if( cur < 0 ) cur = 0;
		if( cur > 255 ) cur = 255;
		return (stock << 8) | cur;
	}

	// 输出
	public var sprite:kd.gfx.FighterSprite = null;
	public var flipped:Bool = false;           // 渲染朝向

	public function new() {
	}

	public function setChar(def:kd.parsers.Types.CharacterDef, idx:Int) {
		name = def.name;
		charId = idx;
		type = def.typeId;
		maxHp = def.hp;
		hp = def.hp;
		punch = def.punch;
		kick = def.kick;
		thw = def.thw;
		weapon = def.weapon;
		wt = def.wt;
		agl = def.agl;
		jmp = def.jmp;
		rev = def.rev;
		defense = def.def;
		faceId = def.faceId;
		headId = def.headId;
		specials = def.specials != null ? def.specials.copy() : [];
	}

	/** 拥有特技判定 (sub_41BA53 20009: 逐项比对 +520..522 指令 ID 列表) */
	public function hasSkill(id:Int):Bool {
		return specials.indexOf(id) >= 0;
	}

	public var defense:Int = 0;

	// ---------- 像素访问器 (战斗外部的既有代码按 px 读坐标) ----------
	/** 世界 X (像素) */
	public var x(get, set):Float;
	inline function get_x():Float return wx / 100.0;
	inline function set_x(v:Float):Float { wx = Std.int(v * 100); return v; }
	/** 纵深 Y (像素; 行数*8 内) */
	public var y(get, set):Float;
	inline function get_y():Float return wy / 100.0;
	inline function set_y(v:Float):Float { wy = Std.int(v * 100); return v; }
	/** 距最后落脚层的高度 (px, 向上为正) */
	public function liftPx():Float return -(wz + groundRefPx * 100) / 100.0;
	/** 最后落脚的地面高度缓存 (px; 吸附/走层更新) */
	public var groundRefPx:Int = 0;

	// ================= 属性换算 (原版字面公式, sub_402C05/sub_41CA5F/sub_41D067) =================
	/** 敏捷 → 行走速度: W = max(50, SPD+5) */
	public inline function walkV():Int {
		return Std.int(Math.max(50, agl + 5));
	}
	/** 敏捷 → 冲刺/奔跑速度: D = max(50, 3*SPD+20) */
	public inline function runV():Int {
		return Std.int(Math.max(50, agl * 3 + 20));
	}
	/** 跳跃力 → 起跳初速: vz = -(405 + trunc(3*JMP/2)) */
	public inline function jumpVz():Int {
		return -(405 + Std.int(jmp * 3 / 2));
	}

	// ================= 状态机主循环 (每逻辑帧 1 tick, 对应 sub_402C05) =================

	public function tick() {
		if( dead ) return;
		if( hitStop > 0 ) { hitStop--; return; }
		animTick++;
		if( brain != null && !kd.core.Battle.inputLock ) {
			if( input == null ) input = new kd.core.PlayerInput(-1);
			brain.tick();
		}
		if( invuln > 0 ) invuln--;
		if( damageCooldown > 0 ) damageCooldown--;

		// 状态中途翻转朝向 (C +424 = (+424==0) 布尔取反, SeqDef.turns):
		// 旋转/连击类播完一遍帧序后镜像再播; 翻转持久 (退出同 tick 先翻转后提交, 如 166@26/168@24)
		var sd = SeqTable.defOf(actionId, type);
		if( sd != null && sd.turns.length > 0 && sd.turns.indexOf(animTick) >= 0 ) facing = -facing;

		switch( actionId ) {
			case Aids.IDLE, Aids.IDLE_WINK, Aids.IDLE_LOOK:
				if( !airborne ) {
					if( input != null ) handleGroundInput(true);
					if( animTick > 240 ) animTick = 0;
				} else airControl();
			case Aids.WALK:
				if( !airborne ) { if( input != null ) handleGroundInput(true); }
				else airControl();
			case Aids.RUN: // 10: 地面奔跑 / 空中腾空循环 (同 ID 双义, 与原版一致)
				if( airborne ) {
					airControl();
				} else {
					// 原版 11421-11437: 维持分支不要求按住方向 —— 松开方向继续奔跑,
					// 只有 反向输入/攻击/跳跃/撞墙 能结束奔跑
					var d = runV();
					if( input != null ) {
						var back = (facing > 0 && input.left) || (facing < 0 && input.right);
						if( back ) {
							// 按反向 → 急停 AID11 (原版 11415-11420): 不清任何速度字段, 保留滑行
							setState(Aids.LAND);
						} else {
							var dy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
							velX = d * facing;
							velY = Std.int(d * dy / 3);
							// 原版 +352 = +340/-30 每 tick 重写 (随速度方向取反, 只作为急停继承字段)
							decX = -Std.int(velX / 30);
							decY = velY > 0 ? -Std.int(velY / 30) : (velY < 0 ? Std.int(-velY / 30) : 0);
							// 冲刺中的起跳与攻击分支
							var both = (input.pressedA && input.bDown) || (input.pressedB && input.aDown);
							if( both ) {
								tryJump(facing, 0);
							} else if( input.pressedA ) {
								punchAttack(); // 奔跑拳 (特技 0x17/0x18/0x28/0x35 升级)
							} else if( input.pressedB ) {
								kickAttack(); // 奔跑踢
							}
						}
					} else {
						velX = d * facing;
						velY = 0;
					}
				}
			case Aids.TAKEOFF: // 7 普通 (垂直) 跳 空中段
				momentumJumpDecay();
				airControlLite();
			case Aids.DASH: // 8 助跑(带惯性)跳 空中段
				momentumJumpDecay();
				airControlLite();
				if( animTick == 24 ) setState(Aids.RUN);
			case Aids.LAND: // 11 奔跑急停: 滑行衰减由 physics 的 decX 完成, tick>=30 → SA=3/4 (原版 13509-13516)
				if( animTick >= 30 ) setState(Aids.IDLE);
			case Aids.GUARD:
				var holdGuard = input != null && (input.cDown
					|| ((input.aDown || input.bDown) && kd.core.Config.attackButtonGuard));
				if( !holdGuard ) setState(Aids.IDLE);
			case Aids.HIT1, Aids.HIT2: // 12/13: tick>6 → SA=3 (animations.md §3)
				if( animTick >= 7 ) setState(Aids.IDLE);
			case Aids.KNOCKBACK_L: // 14 腹击预备: tick>15 → 15 腹击弯腰
				if( animTick >= 16 ) setState(Aids.HIT_BEND);
			case Aids.HIT_BEND: // 15: 弯腰后恢复
				if( animTick >= 24 ) setState(Aids.IDLE);
			case Aids.HIT_GUARD, Aids.S40:
				if( animTick >= 10 ) setState(Aids.IDLE);
			case Aids.BLOWBACK_START, Aids.LAUNCH_L, Aids.LAUNCH, Aids.LAUNCH_ARC, Aids.LAUNCH_HEAVY, Aids.BLOWBACK, Aids.FALL, Aids.S39, Aids.S41:
				// 空中受击: 积分在 physics(), 这里只等落地
			case Aids.ROLL1, Aids.ROLL2, Aids.ROLL3, Aids.ROLL4, Aids.ROLL5, Aids.ROLL6, Aids.ROLL_SLAM, Aids.SPIN_DOWN, Aids.SPIN_LAUNCH, Aids.SPIN_LAUNCH_BOSS:
				if( animTick >= 32 ) setState(Aids.IDLE);
			case Aids.SHOCK1, Aids.SHOCK2:
				if( animTick >= 30 ) setState(Aids.IDLE);
			case Aids.HELD_FRONT, Aids.HELD_SIDE, Aids.HELD_BEHIND, Aids.HELD_SIDE2:
				// 被抱住 — 位置随抓取者 (syncHeld)
			case Aids.GRAB1, Aids.GRAB2:
				if( animTick >= 26 ) setState(Aids.IDLE);
			case Aids.THROW_HOLDON:
				if( animTick >= 56 ) setState(Aids.IDLE);
			case Aids.THROWN_F, Aids.THROWN_B:
				if( !airborne && animTick >= 21 ) setState(Aids.DOWN);
				else if( airborne ) { /* 等落地 (落地统一转 DOWN) */ }
			case Aids.CAROUSEL, Aids.HIT_HEAVY:
				if( animTick >= 48 ) setState(Aids.IDLE);
			case Aids.DOWN, Aids.DOWN2:
				if( animTick >= 16 && input != null ) {
					// 起身 (可快速起身: 连打 A/B)
					if( input.pressedA || input.pressedB ) setState(Aids.IDLE);
					else if( animTick >= 60 ) setState(Aids.IDLE);
				}
			default:
				if( isStrikeState(actionId) ) {
					var end = SeqTable.transitionTick(actionId, type, bossType);
					if( end > 0 && animTick >= end )
						setState(SeqTable.transitionNext(actionId, airborne, bossType));
				} else if( !airborne ) {
					setState(Aids.IDLE);
				}
		}
	}

	// ---------- 地面输入处理 (对应 sub_402C05 行走分支 v61/v58 → +340/+344) ----------

	function handleGroundInput(canAttack:Bool) {
		if( input == null ) return;
		var dx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
		var dy = (input.down ? 1 : 0) - (input.up ? 1 : 0);

		// A+B 同按 → 跳 (P+K 同时按下, 原版唯一起跳方式)
		tryJump(dx, dy);
		if( airborne ) return;

		if( dx != 0 || dy != 0 ) {
			// 奔跑触发: 双击方向缓冲 (近似原版"同向持续≥10帧→输入相位翻转")
			if( dx != 0 && input.dashed ) {
				startRun(dx);
				facing = dx;
				return;
			}
			// 行走: vx = W*dx ; vy = 7W*dy/10 (整除, sub_402C05 11500)
			var w = walkV();
			setState(Aids.WALK);
			if( dx != 0 ) facing = dx;
			velX = w * dx;
			velY = Std.int(7 * w * dy / 10);
		} else {
			// 原版 10930-10934: 松开方向提交待机, 不清残余速度 —— 由地面摩擦自然滑停
			if( actionId != Aids.IDLE ) setState(Aids.IDLE);
		}

		// 防御/攻击/抓投
		if( canAttack ) {
			attackFromButtons(true);
		}
	}

	/** 攻击键处理: C 防, A 拳, B 踢, A+C 抓投 */
	function attackFromButtons(groundOnly:Bool = false) {
		var inp = input;
		if( inp == null ) return;
		if( inp.pressedA && inp.cDown ) { grab(); return; }
		if( inp.pressedC && inp.aDown ) { grab(); return; }
		if( inp.pressedC ) { setState(Aids.GUARD); return; }
		if( inp.pressedA && (!inp.bDown || groundOnly) ) { punchAttack(); return; }
		if( inp.pressedB && (!inp.aDown || groundOnly) ) { kickAttack(); return; }
	}

	/**
	 * 拳键分派 (sub_402C05 11169-11378 摘要):
	 * 奔跑(10) → 特技 0x17/0x18/0x28/0x35 → 165/166/97/187, 否则 126 (11300-11323);
	 * 空中: 助跑跳(8) → 0x17→165 / 0x28(无0x29)→97 / 130; 普通跳(7)/下落(50/51) → 128 (11340-11358);
	 * 地面近身 → 134 抓投(+436=0, 11374-11378); 远身 124, 出口升级 特技2→145 / 0x2F→182 / 0x12→160 (11186-11204)。
	 */
	function punchAttack() {
		if( actionId == Aids.RUN ) { // v62==10: 含空中腾空循环 (C 只查 AID)
			var aid = Aids.RUN_PUNCH;
			if( hasSkill(0x17) ) aid = Aids.RUN_RUSH;
			else if( hasSkill(0x18) ) aid = Aids.RUN_SPIN;
			else if( hasSkill(0x28) ) aid = Aids.BOSS_COMBO;
			else if( hasSkill(0x35) ) aid = Aids.RUN_ROLL_CRASH;
			attack(aid);
			return;
		}
		if( airborne || actionId == Aids.GRAB1 || actionId == Aids.GRAB2 ) {
			if( actionId == Aids.DASH ) {
				var aid = Aids.AIR_PUNCH_DASH;
				if( hasSkill(0x17) ) aid = Aids.RUN_RUSH;
				else if( hasSkill(0x28) && !hasSkill(0x29) ) aid = Aids.BOSS_COMBO;
				attack(aid);
			} else {
				attack(Aids.AIR_PUNCH);
			}
			return;
		}
		if( battle != null && battle.findGrabTarget(this) != null ) { grabStrike(Aids.GRAB_STRIKE, 0); return; }
		var aid = Aids.GROUND_PUNCH;
		if( hasSkill(2) ) aid = Aids.KICK_RUSH;
		else if( hasSkill(0x2F) && battle != null ) { grabStrike(Aids.HEAVY_KICK, 0); return; } // 0x2F 指令抓投需目标
		else if( hasSkill(0x12) ) aid = Aids.DASH_PUNCH_ALT;
		attack(aid);
	}

	/**
	 * 踢键分派 (sub_402C05 11405/11607-11881 摘要):
	 * 奔跑且无特技 0x16 → 125 (11864-11867);
	 * 空中: 助跑跳(8) → 0xE→157 / 129; 普通跳(7)/下落(50/51) → 0xB→154 / 0xE→157 / 127 (11840-11850);
	 * 地面近身 → 134 抓投(+436=1, 11858-11862); 远身 123, 出口升级 特技 0x2E→181 / 1→144 (11870-11881)。
	 */
	function kickAttack() {
		if( actionId == Aids.RUN ) {
			if( hasSkill(0x16) ) { kickGround(); return; } // 0x16: 奔跑中也走常规踢树
			attack(Aids.RUN_KICK);
			return;
		}
		if( airborne || actionId == Aids.GRAB1 || actionId == Aids.GRAB2 ) {
			if( actionId == Aids.DASH ) {
				attack(hasSkill(0xE) ? Aids.AIR_VOLLEY : Aids.AIR_KICK_DASH);
			} else {
				var aid = Aids.AIR_KICK;
				if( hasSkill(0xB) ) aid = 154;
				else if( hasSkill(0xE) ) aid = Aids.AIR_VOLLEY;
				attack(aid);
			}
			return;
		}
		kickGround();
	}

	/** 地面踢: 近身 → 134(+436=1), 远身 123 + 特技升级 (11802-11881) */
	function kickGround() {
		if( battle != null && battle.findGrabTarget(this) != null ) { grabStrike(Aids.GRAB_STRIKE, 1); return; }
		var aid = Aids.GROUND_KICK;
		if( hasSkill(0x2E) ) aid = Aids.QUAD_COMBO;
		else if( hasSkill(1) ) aid = Aids.PUNCH_RUSH;
		attack(aid);
	}

	/** 近身抓投 (134 抓投 +436: 0=拳起手 1=踢起手 / 182 指令抓投; sub_402C05 11374/11858), 捕获目标同 grab() */
	function grabStrike(aid:Int, kickVariant:Int) {
		var target = battle.findGrabTarget(this);
		if( target == null ) {
			attack(kickVariant == 1 ? Aids.GROUND_KICK : Aids.GROUND_PUNCH);
			return;
		}
		kd.res.SoundBank.playSe("Tsukami");
		stateArg0 = kickVariant; // +436
		setState(aid);
		target.setState(Aids.HELD_FRONT);
		target.heldBy = this;
		holding = target;
	}

	function startRun(dx:Int) {
		setState(Aids.RUN);
		facing = dx;
		var d = runV();
		velX = d * dx;
		decX = -Std.int(velX / 30); // 原版 +352 = +340/-30 (随方向取反; 急停继承)
		kd.res.SoundBank.playSe("Dash");
	}

	/** 起跳 (sub_402C05 10955-11005): P+K 同按; 跑动/空中惯性时用动作 8, 否则动作 7 */
	public function tryJump(dx:Int, dy:Int) {
		var inp = input;
		if( inp == null ) return;
		var both = (inp.pressedA && inp.bDown) || (inp.pressedB && inp.aDown);
		if( !both ) return;
		var momentumJump = actionId == Aids.RUN || actionId == Aids.DASH || airborne;
		shortHopDone = false;
		airborne = true;
		velZ = jumpVz();
		gravity = 30;
		decX = 0;
		decY = 0;
		if( momentumJump ) {
			setState(Aids.DASH); // 8: 保留 velX/velY 惯性
			velY = 50 * dy;
		} else {
			setState(Aids.TAKEOFF); // 7
			velX = 150 * dx;
			velY = 50 * dy;
			if( dx != 0 ) facing = dx;
		}
		kd.res.SoundBank.playSe("Jump");
	}

	/** 短跳: 起跳前 8 tick 内松开 P/K 任一键 → velZ 减半一次 (sub_4097FE case7/8) */
	inline function momentumJumpDecay(always:Bool = false) {
		if( shortHopDone ) return;
		if( !always && actionId != Aids.TAKEOFF && actionId != Aids.DASH ) return;
		if( animTick < 8 && input != null && (!input.aDown || !input.bDown) ) {
			shortHopDone = true;
			velZ = Std.int(velZ / 2);
		}
	}

	/** 空中微操: 跳跃动作 7/8 中方向键每 tick ±3 单位漂移 (11476), 支持空中拳/飞踢 */
	inline function airControlLite() {
		if( input == null ) return;
		var dx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
		var dy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
		if( dx != 0 ) { bufX += 3 * dx; facing = dx; }
		if( dy != 0 ) bufY += 3 * dy;
		if( input.pressedA ) punchAttack();
		else if( input.pressedB ) kickAttack();
	}

	/** 空中常规操控 (简化空中转向 + 空中出招) */
	function airControl() {
		momentumJumpDecay();
		if( input == null ) return;
		var dx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
		if( dx != 0 ) {
			facing = dx;
			bufX += Std.int(Math.max(-300, Math.min(300, dx * 30)));
		}
		var dy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
		if( dy != 0 ) bufY += dy * 20;
		if( input.pressedA ) punchAttack();
		else if( input.pressedB ) kickAttack();
	}

	// =====================================================================
	// 物理: 积分 + 地形碰撞 (sub_4126CE 移植)
	// 由 Battle.tickBattle 在每个 f.tick() 之后调用
	// =====================================================================

	static inline var STEP_TOL = 400;       // 步行自动上坎容差 (单位, =4px=1级)
	static inline var DROP_TOL = 300;       // 超过 3px 的向下落差转入下坠，不直接吸地
	static inline var SLOPE_TOL = 1200;     // 坡道邻接吸附容差 (=12px)
	static inline var DEPTH_STEP_TOL = 800; // 纵深换行允许台阶 (8px)
	static inline var PIT_KO_DEPTH = 3200;  // 坠坑深度阈值 (=32px)

	/**
	 * @param st    地形表 (null 时用平地 fallback: AutoTest/headless)
	 * @param fell  坠坑出局回调
	 */
	public function physics(st:kd.stage.StageMap, fell:Fighter->Void) {
		if( heldBy != null ) return; // 抓投锁定: 位置由 syncHeld 强制 (16823)

		// --- 速度合成: 减速场作用于持久速度, 越零即硬停 (原版 17879-17889: sign(ax+buf)==sign(ax) → 清零) ---
		// 仅在无每 tick 速度写入的状态消费 (RUN/WALK 每 tick 重写 velX, decX 只作为急停继承字段;
		// 否则向左跑 velX 与 decX 同号会被误判越零 → 原地跑步)
		if( actionId != Aids.RUN && actionId != Aids.WALK ) {
			if( decX != 0 ) {
				var nv = velX + decX;
				if( nv == 0 || (nv < 0) == (decX < 0) ) { velX = 0; decX = 0; }
				else velX = nv;
			}
			if( decY != 0 ) {
				var nv = velY + decY;
				if( nv == 0 || (nv < 0) == (decY < 0) ) { velY = 0; decY = 0; }
				else velY = nv;
			}
		}
		// --- 地面摩擦 (原版 LABEL_565 17865-17871): 无本帧加速度时持久速度按格字节衰减 (普通 ×50/100) ---
		if( st != null && !airborne && decX == 0 && actionId != Aids.WALK && actionId != Aids.RUN ) {
			if( velX != 0 ) velX = Std.int(velX * 50 / 100);
			if( velY != 0 ) velY = Std.int(velY * 50 / 100);
		}

		// 传送带推力: 站立时叠加到缓冲 (物件驱动语义)
		if( st != null && !airborne ) {
			var push = st.pushVx(Std.int(wx / 100), Std.int(wy / 100));
			if( push != 0 ) bufX += push;
		}

		var mvx = velX + bufX;
		var mvy = velY + bufY;
		bufX = 0;
		bufY = 0;

		// --- X 方向逐像素推进 (17079-17227) ---
		if( mvx != 0 ) moveAxisX(st, mvx);

		// --- Y 方向纵深闸门 (17090-17100) ---
		if( mvy != 0 ) moveAxisY(st, mvy);

		// --- 世界边界 (16997-17067) ---
		var minX = 800, maxX = (st != null ? st.stageW - 8 : 496) * 100;
		if( wx < minX ) {
			wx = minX;
			if( actionId == Aids.RUN && !airborne ) {
				enterWallBounce(-1);
				kd.res.SoundBank.playSe("Hit");
			}
		}
		if( wx > maxX ) {
			wx = maxX;
			if( actionId == Aids.RUN && !airborne ) {
				enterWallBounce(1);
				kd.res.SoundBank.playSe("Hit");
			}
		}
		if( st != null ) {
			var maxWy = st.depthPx() * 100 - 1;
			if( wy < 0 ) wy = 0;
			if( wy > maxWy ) wy = maxWy;
		}

		// --- Z: 高度积分 / 落地 / 吸附 ---
		integrateZ(st, fell);
	}

	/** X 推进: 步行台阶容差 400, 坡邻接 1200 直接吸 Z, 更高阻挡 */
	function moveAxisX(st:kd.stage.StageMap, mv:Int) {
		var sign = mv > 0 ? 1 : -1;
		var remain = mv < 0 ? -mv : mv;
		var feetPx = -wz;
		while( remain > 0 ) {
			var step = remain > 100 ? 100 : remain;
			var nx = wx + sign * step;
			if( st == null ) {
				wx = nx;
			} else {
				var gNew = st.groundPx(Std.int(nx / 100), Std.int(wy / 100));
				if( gNew == kd.stage.StageMap.WALL ) {
					// 普通墙碰撞进入 34；131 是冲刺跳踢，不能复用为墙反弹。
					if( actionId == Aids.RUN && !airborne ) {
						enterWallBounce(sign);
						kd.res.SoundBank.playSe("Hit");
					}
					break;
				}
				if( gNew != kd.stage.StageMap.PIT && !airborne ) {
					var diff = gNew * 100 - feetPx;                  // 目标地面相对脚底
					var tol = STEP_TOL;
					var slopeOk = diff > tol && diff <= SLOPE_TOL;
					if( diff > tol ) {
						if( !(slopeOk && !airborne) ) break;          // 过高的坎: 阻挡
					}
					if( diff < -DROP_TOL ) {
						// 跨到明显更低的地面：保留当前高度，交给 Z 积分产生下落过程。
						airborne = true;
						velZ = 0;
						gravity = 30;
					} else {
						// 上坎/坡道/小落差: 直接把 Z 吸附到新地面 (sub_4126CE ★坡道自动抬升)
						wz = -gNew * 100;
						velZ = 0;
						gravity = 0;
						groundRefPx = gNew;
						feetPx = gNew * 100;
					}
				}
				wx = nx;
			}
			remain -= step;
		}
	}

	function enterWallBounce(sign:Int):Void {
		stateArg0 = sign < 0 ? 1 : 0;
		setStateHard(Aids.LAUNCH_L);
		facing = -sign;
		velX = -sign * 280;
		decX = sign * 14;
		// 当前复刻尚未接入原版完整的墙反弹物理分派，先给 34 一个可落地的小弧线。
		airborne = true;
		velZ = -300;
		gravity = 30;
	}

	/** Y 纵深: 行走允许 ≤8px 台阶换行; 更高行阻挡; 空中不许插入比脚低的地板 */
	function moveAxisY(st:kd.stage.StageMap, mv:Int) {
		if( st == null ) {
			wy += mv;
			return;
		}
		var sign = mv > 0 ? 1 : -1;
		var remain = mv < 0 ? -mv : mv;
		while( remain > 0 ) {
			var step = remain > 100 ? 100 : remain;
			var ny = wy + sign * step;
			var gNew = st.groundPx(Std.int(wx / 100), Std.int(ny / 100));
			var blocked = false;
			if( gNew == kd.stage.StageMap.WALL ) {
				blocked = true;
			} else if( gNew == kd.stage.StageMap.PIT ) {
				// 走入坑上空: 允许 (随后站立吸附失败转入下坠)
				if( !airborne ) {
					airborne = true;
					velZ = 0;
					gravity = 30;
					actionId = Aids.RUN; // freefall 分支: 保持空中态直到下次着地
					animTick = 0;
				}
			} else if( !airborne ) {
				var curG = st.groundPx(Std.int(wx / 100), Std.int(wy / 100));
				var diff = gNew - curG;
				if( diff > 0 ) {
					blocked = diff * 100 > DEPTH_STEP_TOL; // 目标行更高且超容差: 阻挡
				}
			} else {
				// 空中: 不许移进脚下地板以下 (插进地面)
				if( -wz < gNew * 100 - 400 ) blocked = true;
			}
			if( blocked ) break;
			wy = ny;
			remain -= step;
		}
	}

	/** Z 积分 + 落地检测 + 站立硬吸附 (16731-16737 / 17346 / LABEL_565) */
	function integrateZ(st:kd.stage.StageMap, fell:Fighter->Void) {
		if( st == null ) {
			// 无地形 fallback (AutoTest): 平面 z=0
			if( airborne ) {
				var prevWz = wz;
				var usedVz = velZ;
				wz += usedVz;
				if( usedVz >= 0 && -prevWz >= 0 && -wz < 0 ) {
					wz = 0;
					velZ = 0;
					gravity = 0;
					airborne = false;
					onLanded(null);
					return;
				}
				velZ = usedVz + gravity;
			} else {
				wz = 0;
			}
			return;
		}

		var xPx = Std.int(wx / 100);
		var yPx = Std.int(wy / 100);

		if( !airborne ) {
			// 站立: 吸附到当前格地面 (sub_4126CE 采样前吸附)。
			// 台阶落差 >3px (超过坡道每像素 ±2px 的连续变化) → 转入下坠, 不瞬移到低处地面。
			var g = st.groundPx(xPx, yPx);
			if( g == kd.stage.StageMap.PIT ) {
				// 站立点消失 (坑): 转入下坠
				airborne = true;
				velZ = 0;
				gravity = 30;
			} else if( g != kd.stage.StageMap.WALL ) {
				if( groundRefPx - g > 3 ) {
					airborne = true;
					velZ = 0;
					gravity = 30;
				} else {
					wz = -g * 100;
					groundRefPx = g;
				}
			}
			return;
		}

		// 空中: 积分 (原版顺序: 先按当前 vz 位移, tick 末 +348 += +360 @17980; 无下落末速上限)
		var prevWz = wz;
		var usedVz = velZ;
		wz += usedVz;

		xPx = Std.int(wx / 100);
		yPx = Std.int(wy / 100);
		var g2 = st.groundPx(xPx, yPx);
		if( g2 == kd.stage.StageMap.PIT ) {
			// 坠坑: 下沉超过 32px 出局 (sub_4259A4 判据 *336 > 3200)
			if( wz > PIT_KO_DEPTH ) {
				dead = true;
				hp = 0;
				if( battle != null ) battle.notifyKo(this);
				if( fell != null ) fell(this);
			}
			velZ = usedVz + gravity;
			return;
		}
		var groundZ = g2 * 100;
		var crossedDown = usedVz >= 0 && -prevWz >= groundZ && -wz < groundZ;
		if( g2 != kd.stage.StageMap.WALL && crossedDown ) {
			// 已越过地面: 着地吸附三连 (Z=-g, VZ=0, G=0)
			wz = -g2 * 100;
			velZ = 0;
			gravity = 0;
			airborne = false;
			groundRefPx = g2;
			onLanded(st);
			return;
		}
		velZ = usedVz + gravity;
	}

	/** 落地状态分派 (17398 区段大 switch 的初步子集) */
	function onLanded(st:kd.stage.StageMap) {
		if( dead ) return;
		if( battle != null ) battle.onLand(this);
		switch( actionId ) {
			case Aids.THROWN_F, Aids.THROWN_B:
				setState(Aids.DOWN);
			case Aids.LAUNCH, Aids.LAUNCH_ARC, Aids.LAUNCH_HEAVY, Aids.BLOWBACK, Aids.BLOWBACK_START, Aids.LAUNCH_L, Aids.S39, Aids.S41, Aids.FALL:
				// 受击落地 → 按|速度|选滚地
				var vAbs = velX < 0 ? -velX : velX;
				var rolls = [Aids.ROLL1, Aids.ROLL2, Aids.ROLL6];
				setState(rolls[Std.int(Math.min(2, vAbs / 150))]);
			default:
				// 原版默认落地 (17811-17828): SA=13 (帧=站立 F6, tick>6 → 待机), 水平速度保留由摩擦吸收
				setState(Aids.HIT2);
		}
	}

	// ---------- 攻击 / 受击 / 状态 ----------

	/** 出招态占位判定 (sub_409273: 非待机/行走/奔跑/跳跃态 +404 攻击使能清零) */
	public static function isStrikeState(aid:Int):Bool {
		return (aid >= 94 && aid <= 200) || aid == Aids.BOSS_COMBO;
	}

	public function attack(aid:Int) {
		if( actionId == Aids.GUARD ) return;
		if( isStrikeState(actionId) ) return; // 攻击中
		setState(aid);
		kd.res.SoundBank.playSe("Karaburi");
	}

	public function grab() {
		var target = battle.findGrabTarget(this);
		if( target == null ) {
			kd.res.SoundBank.playSe("Karaburi");
			return;
		}
		kd.res.SoundBank.playSe("Tsukami");
		setState(Aids.GRAB1);
		target.setState(Aids.HELD_FRONT);
		target.heldBy = this;
		holding = target;
	}

	public var heldBy:Null<Fighter> = null;
	public var holding:Null<Fighter> = null;

	// ================= 受击 (类型 0轻击 1重击击飞 2甩飞 3触电 4高空抛) =================

	public function hurt(dmg:Int, from:Fighter, type:Int) {
		if( invuln > 0 || dead ) return;
		if( actionId == Aids.GUARD ) {
			// 防御: 1/4 削血, 挡 8 发破防
			kd.res.SoundBank.playSe("Guard0" + (1 + Std.int(Math.random() * 2)));
			guardHits++;
			var chip = Std.int(dmg / 4);
			if( chip < 1 ) chip = 1;
			hp -= chip;
			lastDamage = chip;
			// 防御击退 (§3.6: 地面 +340=100×方向, ax=-+340/5; 空中 vx/=2, +340=50×方向, +348=-60)
			var gdir = wx >= from.wx ? 1 : -1;
			if( airborne ) {
				velX = Std.int(velX / 2) + 50 * gdir;
				velZ = -60;
			} else {
				velX = 100 * gdir;
				decX = -20 * gdir;
			}
			if( guardHits >= 8 ) {
				guardHits = 0;
				hitStop = 6;
			}
			// 普通格挡保持 AID77；AID61 是被抓反弹，不能作为格挡受击状态。
			if( hp <= 0 ) ko();
			return;
		}
		hurtFull(dmg, from, type);
	}

	public function hurtFull(dmg:Int, from:Fighter, type:Int) {
		hp -= dmg;
		lastDamage = dmg;
		guardHits = 0;
		kd.res.SoundBank.playSe("Hit0" + (1 + Std.int(Math.random() * 8)));
		if( hp <= 0 ) {
			hp = 0;
			ko();
			return;
		}
		// 击退方向: 背离攻击者
		var dir = wx >= from.wx ? 1 : -1;
		switch( type ) {
			case 0: // 轻攻击: 硬直小击退 (地面 +340=100×方向, ax=-+340/5, §3.6)
				setState(Aids.HIT1);
				velX = 80 * dir;
				decX = -16 * dir;
				invuln = 12;
			case 1: // 重攻击 → 击飞腾空 (vz<0 向上, 原版 -300..-500 档; 水平速度持久至落地)
				setState(Aids.LAUNCH);
				velX = 260 * dir;
				decX = -Std.int(260 / 30) * dir;
				velZ = -650;
				gravity = 30;
				airborne = true;
				invuln = 12;
			case 2: // 投掷 → 弧线甩飞
				setState(Aids.LAUNCH_ARC);
				velX = 340 * dir;
				decX = -11 * dir;
				velZ = -850;
				gravity = 30;
				airborne = true;
				invuln = 12;
			case 3: // 触电
				setState(Aids.SHOCK1);
				velX = 0;
				velZ = 0;
				invuln = 20;
			case 4: // 高空抛物线重击
				setState(Aids.LAUNCH_HEAVY);
				velX = 300 * dir;
				decX = -10 * dir;
				velZ = -900;
				gravity = 30;
				airborne = true;
				invuln = 12;
			default:
				setState(Aids.HIT1);
				invuln = 12;
		}
		battle.onHurt(this);
	}

	/** 伤害地面结算 (电击带 SHOCK 态; 每帧最多一次, 自带冷却) */
	public function applyDamageFloor(def:kd.parsers.Types.DamageFloorEntry):Bool {
		if( dead || damageCooldown > 0 ) return false;
		damageCooldown = 30;
		var dmg = def.damageBase;
		if( dmg <= 0 ) dmg = 1;
		hp -= dmg;
		lastDamage = dmg;
		if( hp <= 0 ) {
			hp = 0;
			ko();
			return true;
		}
		if( def.damageType == 2 ) {
			kd.res.SoundBank.playSe("Shock");
			setState(Aids.SHOCK1);
		} else {
			kd.res.SoundBank.playSe("Hit01");
			setState(Aids.HIT1);
		}
		battle.onHurt(this);
		return true;
	}

	public function ko() {
		hp = 0;
		dead = true;
		koTick = 0;
		if( !airborne ) setState(Aids.DOWN);
		holding = null;
		if( heldBy != null ) heldBy.holding = null;
		heldBy = null;
		battle.notifyKo(this);
	}

	public function revive(hp_:Int) {
		dead = false;
		hp = hp_;
		koTick = 0;
		airborne = false;
		setStateHard(Aids.IDLE);
	}

	// ================= 帧解析 =================

	/** 在状态机更新后调用, 计算实际渲染帧号 */
	public function resolveFrame():Int {
		var aid = actionId;
		var tick = animTick;

		// 持械帧分支: 基础态 +135/215
		var heldDelta = 0;
		if( holdWeapon && (aid == Aids.IDLE || aid == Aids.WALK) ) heldDelta = 135;
		if( holdPartner != null && (aid == Aids.IDLE || aid == Aids.WALK) ) heldDelta = 44;

		// 无帧状态 (SeqTable 未收录: 2/9/31/32/41 等, animations.md §2) 保留前一帧
		var pk = SeqTable.pick(aid, tick, type);
		if( pk != null && pk.frame >= 0 ) {
			var f = pk.frame;
			// 受击方向帧组 (sub_4097FE 15085-15224): 朝向(+424)×水平速度(+372) 同号 → F26/F28, 否则 F16/F17
			if( f == 16 || f == 17 ) {
				var consistent = facing > 0 ? velX >= 0 : velX <= 0;
				if( aid == Aids.LAUNCH_L || aid == Aids.LAUNCH || aid == Aids.LAUNCH_ARC || aid == Aids.S39 ) {
					if( f == 16 ) f = consistent ? 26 : 16;
				} else if( aid == Aids.LAUNCH_HEAVY && consistent ) {
					f = f == 16 ? 26 : 28;
				}
			}
			frameId = f + heldDelta;
		}

		// 库选择 (sub_41C915 优先级 BO → SO → 通用): SO 按 tick 所在段 (混合 SO 状态段级切换)
		specialOverlay = bossType == 0 && pk != null && pk.spec > 0;

		// Boss 重映射 (sub_41C915): bossType 1=美铃, 2=双截龙
		if( bossType > 0 ) {
			var curRole = frameId;
			var tab = bossType == 1 ? kd.res.Assets.spGraphic1 : kd.res.Assets.spGraphic2;
			for( m in tab ) {
				if( m.actionId == aid ) {
					frameId = m.frameId;
					break;
				}
			}
			if( frameId == curRole && tab.length > 0 ) frameId = tab[0].frameId;
			return frameId;
		}
		return frameId;
	}

	/** 战斗高度基准 (px, 向上为正): -wz/100 */
	public inline function zPx():Float {
		return -wz / 100.0;
	}

	/** 攻击判定框 (当前帧 hitBox, 局部相对于角色世界原点 (x, z)) */
	public function attackBox():Null<{ l:Float, t:Float, r:Float, b:Float }> {
		var f = currentFrame();
		if( f == null ) return null;
		var hb = f.hitBox;
		if( hb.right - hb.left <= 0 ) return null;
		return {
			l: x + (facing > 0 ? hb.left : -hb.right),
			t: -zPx() + hb.top,
			r: x + (facing > 0 ? hb.right : -hb.left),
			b: -zPx() + hb.bottom
		};
	}

	/** 受击判定框 (damageBox, 局部相对于角色世界原点 (x, z)) */
	public function hurtBox():{ l:Float, t:Float, r:Float, b:Float } {
		var f = currentFrame();
		if( f == null ) return { l: x - 8, t: -zPx() - 48, r: x + 8, b: -zPx() };
		var db = f.damageBox;
		var w = db.right - db.left;
		if( w <= 0 ) return { l: x - 8, t: -zPx() - 32, r: x + 8, b: -zPx() };
		return {
			l: x + (facing > 0 ? db.left : -db.right),
			t: -zPx() + db.top,
			r: x + (facing > 0 ? db.right : -db.left),
			b: -zPx() + db.bottom
		};
	}

	public function currentFrame():Null<kd.parsers.Types.CharGraphicFrame> {
		var lib = currentLib();
		if( lib == null || frameId < 0 || frameId >= lib.length ) return null;
		return lib[frameId];
	}

	public function currentLib():Null<Array<kd.parsers.Types.CharGraphicFrame>> {
		var A = kd.res.Assets;
		if( bossType == 1 ) return A.misuzuCg;
		if( bossType == 2 ) return A.ddCg;
		if( specialOverlay && A.specCg[type] != null ) return A.specCg[type];
		return A.baseCg;
	}

	/** 当前帧对应的切片模式表 (必须与 currentLib 同步切换, 否则 tpIndex 错位) */
	public function currentPatterns():Array<kd.parsers.Types.TilePattern> {
		var A = kd.res.Assets;
		if( bossType == 1 ) return A.misuzuTp != null && A.misuzuTp.length > 0 ? A.misuzuTp : A.baseTp;
		if( bossType == 2 ) return A.ddTp != null && A.ddTp.length > 0 ? A.ddTp : A.baseTp;
		if( specialOverlay && A.specTp[type] != null && A.specTp[type].length > 0 ) return A.specTp[type];
		return A.baseTp;
	}

	public function setState(aid:Int) {
		if( actionId == aid ) return;
		actionId = aid;
		animTick = 0;
		actionSerial++;
		applyStrikeEntry(aid);
	}

	/** 出招态入场物理 (C 在分派点写入 +340/+348; 仅 docs 给出显式数值的招式) */
	function applyStrikeEntry(aid:Int) {
		switch( aid ) {
			case Aids.SLIDE: // 146 滑铲: +340=±500, +348=-220 (docs/logic.md 状态表)
				velX = 500 * facing;
				velZ = -220;
				gravity = 30;
				airborne = true;
			case Aids.JUMP_HEAVY: // 155 跳重击: +348=-420
				velZ = -420;
				gravity = 30;
				airborne = true;
		}
	}

	public function setStateHard(aid:Int) {
		actionId = aid;
		animTick = 0;
		actionSerial++;
	}

	/** 抓取者位置同步 (被抱/被投): 三轴强制锁定 (sub_4126CE 16823 区段语义) */
	public function syncHeld() {
		if( heldBy == null ) return;
		var h = heldBy;
		wx = h.wx - h.facing * 1200;
		facing = -h.facing;
		wy = h.wy;
		wz = h.wz;
		airborne = h.airborne;
	}
}
