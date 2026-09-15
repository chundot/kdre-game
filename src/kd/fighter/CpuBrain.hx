package kd.fighter;

import kd.core.PlayerInput;
import kd.core.WeaponEnt;
import kd.stage.StageMap;

/**
 * CPU 决策脑 — 对齐原版虚拟输入式 AI (sub_4181B5 每 tick 生成摇杆+按钮, 与人类走同一分派管线)。
 * 分层 (docs/logic.md §7):
 * - 人格 (sub_41F712): 攻击性 +86 (基础 20, 冲刺/投掷/武器特技 +50)、拳腿偏好 (拳×100/(拳+腿))、
 *   投技偏好、决策倒计时 +140 (原版 150..450 tick 随机 — 复刻按档位压缩到 12..28)。
 * - 按钮语义 = 倒计时寄存器 (18753-18760): 每 tick 清边沿/按住位, 由本 tick 持有者重写;
 *   CPU 原值直取 (10407-10413, 按住恒视为新按) → 按住 C 即入防御, A∧B 即跳, A∧C 即抓投。
 * - 冲刺攻击 (+155 相位, 19196-19209): 远距 |Δx|>128 或 |Δy|>44 时 10%/tick 发动,
 *   A+B 按住 3 tick (短/短跳) 或 8 tick (长/满跳); 跳起当 tick 剩余按住键被空中分派消费成跳攻 (27/28)。
 * - 模式 3 捡武器 (sub_41FE85): 空手选躺地武器, type-12 仅 0x85; 到达 ≤7 格/5 纵深/3 高按 A。
 * - 合体技邀请 (18964-18975): UseCombineMove 开时 ~10%/tick Select+A 或 Select+B。
 * - 坑格反向 (7.4-5): 前进一格 isPitCell 则反向推杆。
 * - 对峙防御 (19034-19049): 目标无敌/持械/非防御态 50% 弃守/无第三方威胁 → 计数清零,
 *   否则按住 C; ≥120 摇杆抖动破僵局。这是 AI 防御的唯一来源。
 * - 技能招式不经 AI 特判: 123/124 出口按特技自动升级 (0x2E→181 马赫腿 / 2→145 / 0x2F→182 等,
 *   11871-11876/11186-11204), AI 只需按偏好出拳/踢; 奔跑态 A/B 出冲刺技 (11300-11323)。
 *   因此 CPU "使不出技能" 的旧症结 = 贴身才按 A/B 永远走不进远端升级分支 — 由中远距离出招修复。
 */
class CpuBrain {

	public var diff:Int = 2;      // 1..5
	public var fighter:Fighter;

	// AI 块 (§7.2) 等价字段
	var mode:Int = 0;             // +8 意图: 0 空闲 / 2 接近 / 3 捡武器 / 4 捡道具 / 6 跳跃追击 / 7 保持距离
	var target:Null<Fighter>;     // +124 焦点目标 (非逐 tick 重选, 决策节拍刷新)
	var targetItem:Null<{ x:Float, y:Float, z:Int, type:Int, age:Int }> = null; // 模式 4 拾取目标道具
	var targetWeapon:Null<WeaponEnt> = null; // +80 模式 3 目标武器 (sub_41FE85)
	var decideTimer:Int = 0;      // +140 决策倒计时
	var guardCount:Int = 0;       // +136 对峙防御计数
	var aggression:Int = 20;      // +86 攻击性
	var punchPref:Int = 50;       // +103 拳偏好%
	var throwPref:Int = 25;       // +106 投技偏好% (近似, 原版按 投/(投+武) )
	var pickupProb:Int = 50;      // +107 捡道具概率%
	var holdABLeft:Int = 0;       // +155/156: A+B 按住剩余 tick (3=短 8=长)
	var dashCooldown:Int = 0;     // 冲刺攻击后摇 (原版由相位寄存器清零节流)
	var walkAnchor:Float = 0;     // 卡住检测锚点
	var walkTicks:Int = 0;
	var stuckTicks:Int = 0;       // 脱困动作剩余 tick (§7.4-6 卡住复位近似: 跳越障/纵向绕行)

	public function new(f:Fighter, diff:Int) {
		this.fighter = f;
		this.diff = diff;
		initPersonality();
	}

	/** 人格生成 (sub_41F712 21720 摘要): 攻击性/拳腿偏好按特技与属性加权 */
	function initPersonality() {
		var f = fighter;
		aggression = 20;
		if( f.hasSkill(0x1C) || f.hasSkill(0x17) || f.hasSkill(0x18) || f.hasSkill(0x20) || f.hasSkill(0x21) )
			aggression += 50; // 投掷/冲刺/武器特技 → 攻击性 70
		var punch = f.punch, kick = f.kick;
		if( f.hasSkill(1) || f.hasSkill(0x16) ) kick *= 2;      // 腿特技 ×2
		if( f.hasSkill(2) || f.hasSkill(0x12) ) punch *= 2;     // 拳特技 ×2
		punchPref = Std.int(100 * punch / Math.max(1, punch + kick));
		if( f.bossType == 1 ) punchPref = 100; // Boss 形态 1 → 全拳
		// 注: 原版 Boss 形态攻击性归零 (脚本化, sub_41F712); 复刻故事 Boss 仍走本脑, 不归零避免死板
		// 拾取概率: 50 固定 (原版 +107; 0x88 是效果量 ×2 非概率, 2026-09 勘正)
		pickupProb = 50;
	}

	public function tick() {
		var inp = fighter.input;
		if( inp == null ) return;
			// 按钮衰减 (18756-18760): 边沿/按住位每 tick 清零, 本 tick 由持有者重写
		inp.pressedA = inp.pressedB = inp.pressedC = inp.pressedUp = inp.pressedDown = false;
		inp.pressedSelect = false;
		inp.aDown = inp.bDown = inp.cDown = false;
		inp.dashed = false;
		// 摇杆同样逐 tick 重写 (sub_4181B5 每 tick 生成摇杆+按钮): 残留旧方向位 → 目标换边后
		// left/right 同按 dx=0, 走不动且起跳 velX=150*0=0 (原地循环跳攻)
		inp.left = inp.right = inp.up = inp.down = false;
		if( dashCooldown > 0 ) dashCooldown--;

		// 弹性擂台反弹保护: 保持反向跑出擂台，防止 CPU 反复撞绳震荡
		if( fighter.bounceStunTimer > 0 ) {
			setJoystickToward(inp, fighter.facing);
			return;
		}

		// 82 合体待机 (COMBINE_WAIT): 短暂停顿后按 A 发动绝招
		if( fighter.actionId == Aids.COMBINE_WAIT ) {
			if( fighter.animTick >= 10 ) {
				inp.pressedA = true;
			}
			return;
		}

		// 攻击中 (isStrikeState) 或硬直/抽搐态 (CONVULSE) 期间锁定，禁止 AI 决策与外部输入篡改朝向
		if( Fighter.isStrikeState(fighter.actionId) || fighter.actionId == Aids.CONVULSE ) return;
		// 冲刺攻击维持 (19196-19209): A+B 按住 3/8 tick — 起跳后剩余按住键被空中分派消费为跳攻。
		// 维持段同时保向: tryJump/airControlLite 吃当 tick 摇杆, 而目标反应/脱困等分支会提前 return
		// 且不写摇杆 → 缺此则跳攻原地竖跳 (2026-09 勘正)
		if( holdABLeft > 0 ) {
			holdABLeft--;
			inp.aDown = inp.bDown = true;
			if( !fighter.airborne || mode == 6 ) {
				inp.pressedA = inp.pressedB = true;
			}
			setJoystickToward(inp, fighter.facing);
		}
		standoffTick(inp);
		// 目标状态反应 (§7.4-1: 各分支命中即 return, 跳过余下流程)
		// 目标有效性 = !gone() (+177 语义, 非 hp): 站立死亡尸 (hp0 但 AID 3/4/+177=0) 原版
		// AI 仍可索敌打倒送入 44→78/79 (39333 hp 门只用于追打倒地者; 命中扫描无 hp 门)
		if( target != null && !target.gone() && targetReaction(inp) ) return;
		// 卡住检测 (§7.4-6 近似): 摇杆持续 50 tick 位移 <3px = 被地形挡住 → 跳越障或纵向绕行
		if( walkTicks > 0 ) {
			walkTicks++;
			if( walkTicks >= 50 ) {
				var moved = Math.abs(fighter.wx - walkAnchor);
				walkAnchor = fighter.wx;
				walkTicks = 0;
				if( moved < 300 ) stuckTicks = 40;
			}
		}
		if( stuckTicks > 0 ) {
			stuckTicks--;
			if( holdABLeft == 0 && dashCooldown == 0 && (Math.random() < 0.08 || (target != null && target.wz < fighter.wz - 300)) ) {
				holdABLeft = 8; // 满跳越障登上高台
				dashCooldown = 60;
				if( target != null ) {
					var toward = target.x > fighter.x ? 1 : -1;
					fighter.facing = toward;
					setJoystickToward(inp, toward);
				}
			} else if( target != null ) {
				var vdy = target.y - fighter.y;
				if( vdy < -4 ) inp.up = true;
				else if( vdy > 4 ) inp.down = true;
				else if( Std.random(2) == 0 ) inp.up = true
				else inp.down = true;
			}
			return;
		}
		// 决策节拍 (原版 +140: 150..450 tick; 复刻压缩 — 摇杆逐 tick 导航, 决策只切模式/出招)
		decideTimer--;
		if( decideTimer <= 0 ) {
			decideTimer = 12 + Std.random(17) - (diff * 2);
			if( decideTimer < 4 ) decideTimer = 4;
			decide();
		}
		navigate(inp);
	}

	/** 对峙防御 (19034-19049, 每 tick): AI 按住 C 的唯一来源 */
	function standoffTick(inp:PlayerInput) {
		if( target == null || target.gone() ) target = nearestEnemy();
		var t = target;
		if( t == null ) { guardCount = 0; return; }
		if( t.invuln > 0 || t.holdWeapon
			|| (Math.random() < 0.5 && t.actionId != Aids.GUARD)
			|| !threatNear(t) ) {
			guardCount = 0;
			return;
		}
		guardCount++;
		inp.cDown = true;
		if( guardCount == 1 ) inp.pressedC = true; // 按住首 tick 发沿 → 进入防御态
		if( guardCount >= 120 ) {
			// 打破僵局: 摇杆 X 每 tick 随机 (19046-19049), C 继续按住
			var r = Std.random(3) - 1;
			if( r < 0 ) inp.left = true else if( r > 0 ) inp.right = true;
		}
	}

	/**
	 * 目标状态反应 (§7.4-1, 18775-18886 摘要): 返回 true = 本 tick 消费 (跳过余下流程)。
	 * - 目标起身 (44/45/48) → 压制走位 (随机横移贴身);
	 * - 目标正抓着非队友 → A+B 冲刺跳攻 (18775-18791: +147=2 + A+B);
	 * - 队友被敌方持/骑 → 5%/tick 走近出拳解救 (sub_420FA1 路径近似)。
	 */
	function targetReaction(inp:PlayerInput):Bool {
		if( fighter.airborne || Fighter.isStrikeState(fighter.actionId) ) return false;
		var t = target;
		var dx = t.x - fighter.x;
		var toward = dx > 0 ? 1 : -1;
		if( t.actionId == Aids.HELD_FRONT || t.actionId == Aids.HELD_SIDE || t.actionId == Aids.GETUP || t.actionId == Aids.HELD_BEHIND || t.actionId == Aids.HELD_SIDE2 ) {
			// 压制走位: 目标倒地/起身时仅在近身贴身范围 (|dx| <= 24 且 |dy| <= 12) 贴身压制
			// 远距离时绝不空挥 A, 返回 false 继续走正常接近寻路
			var dy = t.y - fighter.y;
			if( Math.abs(dx) <= 24 && Math.abs(dy) <= 12 ) {
				fighter.facing = toward;
				if( fighter.hasSkill(5) ) {
					// 柴田特技 5 站立快速踩踏: 靠近倒地敌人按 B 触发 Action 148
					inp.pressedB = true;
					return true;
				}
				if( Math.random() < 0.6 ) {
					// 走动靠近踩上倒地者上骑
					if( toward > 0 ) inp.right = true else inp.left = true;
					if( Math.random() < 0.25 ) inp.pressedA = true;
				}
				return true;
			}
			return false;
		}
		if( t.holding != null && t.holding.team != fighter.team ) {
			// 目标抓着别人 → A+B 冲刺跳攻 (18775-18791)
			if( holdABLeft == 0 ) {
				holdABLeft = 3;
				fighter.facing = toward;
				setJoystickToward(inp, toward);
			}
			return true;
		}
		// 队友合体待机呼应 (Action 82): 如果同队队友已在合体待机，靠近并面向队友
		for( f in fighter.battle.fighters ) {
			if( f == fighter || f.gone() || f.team != fighter.team ) continue;
			if( f.actionId == Aids.COMBINE_WAIT && !fighter.holdWeapon && !fighter.airborne ) {
				var rdx = f.x - fighter.x;
				var rdy = f.y - fighter.y;
				if( Math.abs(rdx) > 12 ) {
					if( rdx > 0 ) inp.right = true else inp.left = true;
				} else if( Math.abs(rdy) > 4 ) {
					if( rdy > 0 ) inp.down = true else inp.up = true;
				} else {
					fighter.facing = -f.facing;
					setJoystickToward(inp, fighter.facing);
				}
				return true;
			}
			if( f.heldBy != null && f.heldBy.team != fighter.team && Math.random() < 0.05 ) {
				var rdx = f.heldBy.x - fighter.x;
				if( rdx != 0 ) fighter.facing = rdx > 0 ? 1 : -1;
				setJoystickToward(inp, fighter.facing);
				inp.pressedA = true;
				return true;
			}
		}
		return false;
	}

	/** 决策 (§7.4-2/3/4): 刷新目标/模式/攻击意图 — 摇杆在 navigate 逐 tick 落地 */
	function decide() {
		target = nearestEnemy();
		var f = fighter;
		targetItem = null;
		targetWeapon = null;
		// 已持械/持人: 不进捡取意图 (空手模式 3/4)
		if( f.holdWeapon || f.holding != null ) {
			if( target == null ) { mode = 0; return; }
			var adx = Math.abs(target.x - f.x);
			var hasJumpSkill = f.hasSkill(6) || f.hasSkill(7) || f.hasSkill(8) || f.hasSkill(43);
			mode = adx > 100 && hasJumpSkill && Math.random() < 0.15 ? 6 : 2;
			return;
		}
		// 模式 3: 捡场上躺地武器 (sub_41FE85). type-12 躲避球仅 0x85 可捡
		if( f.battle != null && f.actionId != Aids.RUN ) {
			var w = findEligibleWeapon();
			if( w != null ) {
				targetWeapon = w;
				mode = 3;
				return;
			}
		}
		// 模式 4: 全场搜寻最近掉落道具 (sub_456B0D a3=0 L18895-18906 + sub_4223AF L23096)
		if( f.battle != null && f.battle.items.length > 0 && Math.random() * 100 < pickupProb
			&& f.actionId != Aids.RUN ) {
			var it = f.battle.findNearestItem(f);
			if( it != null ) {
				targetItem = it;
				mode = 4;
				return;
			}
		}
		if( target == null ) { mode = 0; return; }
		var dx = target.x - f.x;
		var dist = Math.abs(dx);
		var hasJumpSkill = f.hasSkill(6) || f.hasSkill(7) || f.hasSkill(8) || f.hasSkill(43);
		mode = dist > 100 && hasJumpSkill && Math.random() < 0.15 ? 6 : 2;
	}

	/** 躺地可用武器: type12 仅 0x85; 持械/持人不可选 */
	function findEligibleWeapon():Null<WeaponEnt> {
		var f = fighter;
		if( f.battle == null || f.holdWeapon || f.holding != null ) return null;
		var best:WeaponEnt = null;
		var bd = 1e9;
		for( w in f.battle.weapons ) {
			if( !w.active || w.state != WeaponEnt.LIE ) continue;
			if( w.wtype == 12 && !f.hasSkill(0x85) ) continue;
			var d = Math.abs(w.x - f.wx) + Math.abs(w.y - f.wy) * 1.5;
			if( d < bd ) { bd = d; best = w; }
		}
		return best;
	}

	/** 逐 tick 导航/攻击执行 (原版摇杆逐 tick 重写的等价) */
	function navigate(inp:PlayerInput) {
		var f = fighter;
		// 骑乘状态下 AI 决策 (KD.exe.c L11630-11640): 有特技 0x2A (42) 按 B 发动 Action 100 骑乘连打, 否则按 A/B 踩人或跳踩
		if( f.actionId == Aids.STOMP_STAND ) {
			if( f.hasSkill(0x2A) || f.hasSkill(42) ) {
				inp.pressedB = true;
			} else {
				if( Math.random() < 0.5 ) inp.pressedA = true;
				else inp.pressedB = true;
			}
			return;
		}

		// 出招/受击/抓握中不发指令 (分派树在非常规态本就不消费)
		switch( f.actionId ) {
			case Aids.IDLE, Aids.IDLE_WINK, Aids.IDLE_LOOK, Aids.WALK, Aids.RUN, Aids.GUARD, Aids.GETUP:
			default: return;
		}

		// CPU 超必杀 (L10877-10908): 仅 BO2/3, ki≥100, 指令 2/3 → 204/205 或 206/205
		if( (f.bossType == 2 || f.bossType == 3) && f.kiValue >= 100 && target != null ) {
			var sdx = target.x - f.x;
			if( Math.abs(sdx) < 48 && Math.random() < 0.10 ) {
				var cmd2 = Math.random() < 0.5;
				var said = f.bossType == 2
					? (cmd2 ? Aids.BOSS_SUPER_B : Aids.BOSS_SUPER_C)
					: (cmd2 ? Aids.BOSS_SUPER_D : Aids.BOSS_SUPER_C);
				f.setState(said);
				return;
			}
		}

		// 模式 3: 捡躺地武器 (sub_41FE85: ≤7 格/5 纵深/3 高 按 A)
		if( mode == 3 && targetWeapon != null ) {
			if( f.holdWeapon || f.holding != null
				|| f.battle == null || !targetWeapon.active || targetWeapon.state != WeaponEnt.LIE
				|| (targetWeapon.wtype == 12 && !f.hasSkill(0x85)) ) {
				targetWeapon = null;
				mode = 2;
			} else {
				var wdx = targetWeapon.x - f.wx;
				var wdy = targetWeapon.y - f.wy;
				var wdz = targetWeapon.z - f.wz;
				var wtoward = wdx > 0 ? 1 : -1;
				fighter.facing = wtoward;
				if( Math.abs(wdy) > 400 ) {
					if( wdy > 0 ) inp.down = true else inp.up = true;
				}
				// 7 格到达窗开始按 A 电平; 躺地拾取扫描是 |dx|≤800 (8px)。
				// 停步只按 A 会在 56px 原地出拳, 永远走不进 8px 窗。
				var inPickup = Math.abs(wdx) <= 800 && Math.abs(wdy) <= 500 && Math.abs(wdz) <= 600;
				var inApproach = Math.abs(wdx) <= 7 * 800 && Math.abs(wdy) <= 5 * 800 && Math.abs(wdz) <= 3 * 800;
				if( inApproach ) {
					inp.aDown = true; // CPU tryPickup 读电平
					if( inPickup ) inp.pressedA = true;
				}
				if( !inPickup ) {
					setJoystickToward(inp, wtoward);
					if( Math.abs(wdx) > 4000 && Math.random() < 0.25 ) inp.dashed = true;
				}
				return;
			}
		}

		// 模式 4: 拾取场上掉落强化道具 (sub_4223AF L23096-23102 导航至道具坐标，L18881-18893 拾取输入)
		if( mode == 4 && targetItem != null ) {
			if( f.battle == null || f.battle.items.indexOf(targetItem) < 0 ) {
				targetItem = null;
				mode = 2; // 道具已被吃或消失，恢复常规接近
			} else {
				var idx = targetItem.x - f.x;
				var idy = targetItem.y - f.y;
				var idist = Math.abs(idx);
				var itoward = idx > 0 ? 1 : -1;
				fighter.facing = itoward;

				if( Math.abs(idy) > 4 ) {
					if( idy > 0 ) inp.down = true else inp.up = true;
				}
				if( idist > 10 ) {
					setJoystickToward(inp, itoward);
					if( idist > 40 && Math.random() < 0.25 ) inp.dashed = true;
				} else {
					// 到达道具处，输入拾取 (原版: 奔跑按C, 通常按A)
					if( f.actionId == Aids.RUN ) { inp.pressedC = true; inp.cDown = true; }
					else { inp.pressedA = true; inp.aDown = true; }
				}
				return;
			}
		}

		var t = target;
		if( t == null || t.gone() ) return;
		var dx = t.x - f.x;
		var dist = Math.abs(dx);
		var toward = dx > 0 ? 1 : -1;
		var dy = t.y - f.y;
		// 2.5D 纵向对齐 (高度差 >12px 走位, 空中或跳跃追击时 ↑↓ 追)
		if( Math.abs(dy) > 12 ) {
			if( dy > 0 ) inp.down = true else inp.up = true;
		}

		// 目标在高台上（wz 高度差 >= 3px / 300 刻度）：主动起跳登台
		var isTargetHigher = t.wz < f.wz - 300;

		if( f.actionId == Aids.RUN ) {
			// 奔跑中: 维持分支不吃方向 (11421-11437) — 冲过目标/贴身时急停或出冲刺技
			var runDir = f.velX > 0 ? 1 : -1;
			var passed = (runDir > 0 && t.x < f.x) || (runDir < 0 && t.x > f.x);
			// 冲向高处目标时接近高台直接起跳
			if( isTargetHigher && dist < 90 && holdABLeft == 0 && dashCooldown == 0 ) {
				holdABLeft = 8;
				dashCooldown = 60;
				fighter.facing = toward;
				inp.pressedA = inp.pressedB = true;
				inp.aDown = inp.bDown = true;
				setJoystickToward(inp, toward);
				return;
			}
			if( dist < 30 && Math.random() < 0.30 + aggression / 200 ) {
				if( Math.random() * 100 < punchPref ) inp.pressedA = true;
				else inp.pressedB = true;
			} else if( passed || dist < 10 ) {
				fighter.facing = toward;
				setJoystickToward(inp, toward); // 反向输入 → 急停 11 (11415-11420)
			}
			return;
		}

		if( f.actionId == Aids.GUARD ) {
			// 对峙按 C 期间只走位 (A 沿会被管线解释为 A+C 抓投)
			if( dist > 26 ) setJoystickToward(inp, toward);
			return;
		}

		// 常规行走中接近高台目标起跳登台 (须先于邀请, 否则 10% Select 会吞掉满跳)
		if( isTargetHigher && dist < 120 ) {
			if( holdABLeft == 0 && dashCooldown == 0 ) {
				holdABLeft = 8; // 满跳跃上高台
				dashCooldown = 60;
				fighter.facing = toward;
				inp.pressedA = inp.pressedB = true;
				inp.aDown = inp.bDown = true;
				setJoystickToward(inp, toward);
				return;
			}
		}

		// D 键合体技邀请 (18964-18975): UseCombineMove 开时 ~10%/tick Select+A 或 Select+B
		if( kd.core.Config.comboMove && !f.holdWeapon && f.holding == null && Math.random() * 100 < 10 ) {
			inp.pressedSelect = true;
			if( Math.random() < 0.5 ) { inp.pressedA = true; inp.aDown = true; }
			else { inp.pressedB = true; inp.bDown = true; }
			setJoystickToward(inp, toward);
			return;
		}

		// 攻击执行 (§7.4-4); 距离阈值 ~20px = 拳框前伸 26.9px − 受击框半宽 8px (无角色推挤, 贴脸会穿框)
		if( dist > 128 || Math.abs(dy) > 44 ) {
			// 远距: 10%/tick 冲刺攻击 (相位 1=A+B 3 tick / 2=8 tick; C 19196-19209)
			if( holdABLeft == 0 && dashCooldown == 0 && Math.random() < 0.10 ) {
				startDashAttack(inp, toward, Math.random() < 0.5 ? 3 : 8);
			} else {
				setJoystickToward(inp, toward);
			}
			return;
		}
		if( dist > 20 ) {
			// 中距离: 接近为主 + 奔跑合成 (双击缓冲 dashed); 严禁高频起跳
			fighter.facing = toward;
			setJoystickToward(inp, toward);
			if( dist > 40 && Math.random() < 0.25 ) {
				inp.dashed = true; // 奔跑接近
			} else if( dist <= 36 && Math.random() < 0.15 ) {
				inp.pressedB = true; // 远踢试探 (出口可升级 144/181)
			}
			return;
		}
		// 贴身 (≤20): 攻击窗口 — 投技/拳腿按人格偏好
		fighter.facing = toward;
		var r2 = Math.random();
		// 走近抓投 A+C (19427-19429: mode≠3, 400≤|Δx|<1600, |Δy|<500;
		// 目标有反击技 +99 时 50%/tick, 否则沿用投技偏好)
		if( mode != 3 && Math.abs(dy) < 5 && dist >= 4 && dist < 16 ) {
			var counter = t.hasSkill(0x14) || t.hasSkill(0x15) || t.hasSkill(0x22);
			if( (counter && Math.random() < 0.5) || (!counter && r2 * 100 < throwPref) ) {
				setJoystickToward(inp, toward);
				inp.pressedA = true;
				inp.aDown = true;
				inp.cDown = true;
				return;
			}
		}
		if( dist < 10 ) {
			// 死区脱出 (先于攻击掷骰): 攻框前伸 12.9px vs 受框半宽 8px — dist≈0 重叠时挥空, 退到攻击距离
			if( toward > 0 ) inp.left = true else inp.right = true;
		} else if( r2 * 100 < aggression + 30 ) {
			if( Math.random() * 100 < punchPref ) inp.pressedA = true;
			else inp.pressedB = true;
		} else if( r2 < 0.9 ) {
			// 后撤/绕走 (模式 7 保距近似)
			if( toward > 0 ) inp.left = true else inp.right = true;
		}
	}

	function startDashAttack(inp:PlayerInput, toward:Int, hold:Int) {
		// 本 tick 已写出 A+B, 余下 hold-1 由 tick() 维持段消费 (相位 1=3 / 2=8 含发动帧)
		holdABLeft = hold > 1 ? hold - 1 : hold;
		fighter.facing = toward;
		inp.pressedA = inp.pressedB = true;
		inp.aDown = inp.bDown = true;
		setJoystickToward(inp, toward);
	}

	/** 前方格为坑 (terrain 7 + height 255) → 反向推杆 (7.4-5) */
	function pitAhead(toward:Int):Bool {
		var b = fighter.battle;
		if( b == null || b.map == null ) return false;
		var xPx = Std.int(fighter.wx / 100) + toward * 8;
		var yPx = Std.int(fighter.wy / 100);
		return StageMap.isPitCell(b.map.cellOf(xPx, yPx));
	}

	inline function setJoystickToward(inp:PlayerInput, toward:Int) {
		var dir = toward;
		if( pitAhead(dir) ) dir = -dir; // 目标落穴风险 → 反向推杆避免自杀
		if( dir > 0 ) inp.right = true else inp.left = true;
		if( walkTicks == 0 ) walkAnchor = fighter.wx; // 卡住检测窗口起点
		walkTicks++;
	}

	/** sub_41BB24 (20040-20150) 近似: 焦点目标正被威胁 — 攻击态第三方 32px 内面朝目标, 或逃走跑 91/162 */
	function threatNear(t:Fighter):Bool {
		for( f in fighter.battle.fighters ) {
			if( f == t || f.gone() || f.team == t.team ) continue;
			var aid = f.actionId;
			if( aid == 91 || aid == 162 ) {
				if( f.animTick > 36 ) return true;
				continue;
			}
			if( aid < Aids.ATK_BASE ) continue;
			var dx = t.x - f.x;
			if( Math.abs(dx) >= 32 ) continue;
			if( dx != 0 && (dx > 0 ? 1 : -1) != f.facing ) continue;
			if( Math.abs(t.y - f.y) > 16 ) continue;
			return true;
		}
		return false;
	}

	function nearestEnemy():Null<Fighter> {
		var best:Fighter = null;
		var bd = 1e9;
		for( f in fighter.battle.fighters ) {
			if( f == fighter || f.gone() ) continue;
			if( f.team == fighter.team ) continue;
			var d = Math.abs(f.x - fighter.x);
			if( d < bd ) { bd = d; best = f; }
		}
		return best;
	}
}
