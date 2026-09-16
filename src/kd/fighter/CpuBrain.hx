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
	public var mode:Int = 0;      // +8 意图: 0 空闲 / 2 接近 / 3 捡武器 / 4 捡道具 / 6 举起邀请 / 7 抱住邀请 / 8 发起者等待
	var target:Null<Fighter>;     // +124 焦点目标 (非逐 tick 重选, 决策节拍刷新)
	public var combineFocus:Null<Fighter> = null; // AI+128 合体邀请对象 (sub_46622B)
	public var combineTimer:Int = 0;              // AI+132 邀请剩余 tick (C 写 600)
	public var combineKind:Int = 0;               // 1=举起(mode6) 2=抱住(mode7)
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
	var stuckYDir:Int = 0;        // 卡住绕行纵向: -1 上 / 1 下, 持续持有避免每 tick 掷骰

	/** AID 10/11 时 +412=0, 摇杆不改朝向 (sub_409273 12809-12818)。AI 从不写 +424。 */
	inline function facingLocked():Bool {
		var a = fighter.actionId;
		return a == Aids.RUN || a == Aids.LAND;
	}

	inline function faceToward(dir:Float) {
		if( dir != 0 && !facingLocked() ) fighter.facing = dir > 0 ? 1 : -1;
	}

	/** C 19400-19482: |Δy|>5px 且 |Δx|≤24px 不写 +141, 先走纵深, 避免 sign(Δx) 每 tick 翻转。 */
	inline function shouldSteerX(dx:Float, dy:Float):Bool {
		return Math.abs(dy) <= 5 || Math.abs(dx) > 24;
	}

	inline function steerX(inp:PlayerInput, toward:Int, dx:Float, dy:Float) {
		if( toward != 0 && shouldSteerX(dx, dy) ) setJoystickToward(inp, toward);
	}

	/** 模式 3 目标仍可捡: 躺地、未持、type12 须 0x85 */
	inline function weaponIntentValid(w:WeaponEnt):Bool {
		return w != null && w.active && w.state == WeaponEnt.LIE
			&& !(w.wtype == 12 && !fighter.hasSkill(0x85));
	}

	/** 站立对手近身可打, 或武器明显比对手远 → 先打不绕路捡.
	 *  已进 7 格接近窗则收尾; 倒地/起身不挡捡 (压制另走 targetReaction). */
	function shouldPreferWeapon(w:WeaponEnt):Bool {
		if( !weaponIntentValid(w) ) return false;
		var f = fighter;
		var wdx = Math.abs(w.x - f.wx) / 100;
		var wdy = Math.abs(w.y - f.wy) / 100;
		if( wdx <= 56 && wdy <= 40 ) return true;
		var e = target;
		if( e == null || e.gone() ) return true;
		var aid = e.actionId;
		if( e.isDown() || aid == Aids.GETUP || aid == Aids.GETUP_MOVE ) return true;
		var edx = Math.abs(e.x - f.x);
		var edy = Math.abs(e.y - f.y);
		if( edx < 48 && edy < 24 ) return false;
		if( wdx > edx + 24 ) return false;
		return true;
	}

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

		if( fighter.carriedBy != null ) return; // 被同队举起时不决策

		// 82 合体待机 (COMBINE_WAIT): 短暂停顿后按 A 发动绝招
		if( fighter.actionId == Aids.COMBINE_WAIT ) {
			if( fighter.animTick >= 10 ) {
				inp.pressedA = true;
			}
			return;
		}

		// Select 邀请应答 (sub_46622B → AI mode 6/7/8, 计时 600)
		if( combineTimer > 0 ) {
			combineTimer--;
			if( combineFocus == null || combineFocus.gone() || combineFocus.hp <= 0
				|| fighter.holdWeapon || fighter.holding != null || fighter.holdPartner != null ) {
				clearCombineInvite();
			} else {
				navigateCombine(inp);
				return;
			}
		}

		// 攻击中 (isStrikeState) 或硬直/抽搐态 (CONVULSE) 期间锁定，禁止 AI 决策与外部输入篡改朝向
		if( Fighter.isStrikeState(fighter.actionId) || fighter.actionId == Aids.CONVULSE ) return;
		var picking = mode == 3 && shouldPreferWeapon(targetWeapon) && !fighter.holdWeapon;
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
		if( !picking ) standoffTick(inp);
		// 目标状态反应 (§7.4-1: 各分支命中即 return, 跳过余下流程)
		// 目标有效性 = !gone() (+177 语义, 非 hp): 站立死亡尸 (hp0 但 AID 3/4/+177=0) 原版
		// AI 仍可索敌打倒送入 44→78/79 (39333 hp 门只用于追打倒地者; 命中扫描无 hp 门)
		// 模式 3 粘住捡武器: 不因倒地/抓持反应改去进攻
		if( !picking && target != null && !target.gone() && targetReaction(inp) ) return;
		// 卡住检测 (§7.4-6 近似): 摇杆持续 50 tick 位移 <3px = 被地形挡住 → 跳越障或纵向绕行
		if( walkTicks > 0 ) {
			walkTicks++;
			if( walkTicks >= 50 ) {
				var moved = Math.abs(fighter.wx - walkAnchor);
				walkAnchor = fighter.wx;
				walkTicks = 0;
				if( moved < 300 ) { stuckTicks = 40; stuckYDir = 0; }
			}
		}
		if( stuckTicks > 0 ) {
			stuckTicks--;
			var gx = goalX();
			var gz = goalZ();
			var stoward = gx > fighter.x ? 1 : (gx < fighter.x ? -1 : 0);
			if( stoward == 0 ) stoward = fighter.facing > 0 ? 1 : -1;
			if( holdABLeft == 0 && dashCooldown == 0
				&& (Math.random() < 0.08 || gz < fighter.wz - 300 || ledgeStepPx(stoward) >= 8) ) {
				startClimbJump(inp, stoward);
			} else if( target != null || (mode == 3 && targetWeapon != null) || (mode == 4 && targetItem != null) ) {
				var vdy = goalY() - fighter.y;
				if( vdy < -5 ) { inp.up = true; stuckYDir = -1; }
				else if( vdy > 5 ) { inp.down = true; stuckYDir = 1; }
				else {
					if( stuckYDir == 0 ) stuckYDir = Std.random(2) == 0 ? -1 : 1;
					if( stuckYDir < 0 ) inp.up = true else inp.down = true;
				}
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
		var toward = dx > 0 ? 1 : (dx < 0 ? -1 : 0);
		if( t.actionId == Aids.HELD_FRONT || t.actionId == Aids.HELD_SIDE || t.actionId == Aids.GETUP || t.actionId == Aids.HELD_BEHIND || t.actionId == Aids.HELD_SIDE2 ) {
			// 压制走位: 目标倒地/起身时仅在近身贴身范围 (|dx| <= 24 且 |dy| <= 12) 贴身压制
			// 远距离时绝不空挥 A, 返回 false 继续走正常接近寻路
			var dy = t.y - fighter.y;
			if( fighter.hasSkill(0x30) && fighter.battle != null && fighter.battle.findAnmaTarget(fighter) != null ) {
				inp.pressedB = true;
				return true;
			}
			if( Math.abs(dx) <= 24 && Math.abs(dy) <= 12 ) {
				// |Δx|<10: 与 navigate 近距死区同一条, 不按 sign(Δx) 写 facing/左右
				if( Math.abs(dx) >= 10 && toward != 0 ) faceToward(toward);
				if( fighter.hasSkill(5) ) {
					// 柴田特技 5 站立快速踩踏: 靠近倒地敌人按 B 触发 Action 148
					inp.pressedB = true;
					return true;
				}
				if( Math.random() < 0.6 ) {
					// 走动靠近踩上倒地者上骑; 死区内停步, Δx=0 不默认朝左
					if( Math.abs(dx) >= 10 ) {
						if( toward > 0 ) inp.right = true else if( toward < 0 ) inp.left = true;
					}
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
				faceToward(toward);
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
					faceToward(-f.facing);
					setJoystickToward(inp, fighter.facing);
				}
				return true;
			}
			if( f.heldBy != null && f.heldBy.team != fighter.team && Math.random() < 0.05 ) {
				var rdx = f.heldBy.x - fighter.x;
				if( rdx != 0 ) faceToward(rdx);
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
		// 已持械/持人: 不进捡取意图 (空手模式 3/4)
		if( f.holdWeapon || f.holding != null ) {
			targetWeapon = null;
			if( target == null ) { mode = 0; return; }
			var adx = Math.abs(target.x - f.x);
			var hasJumpSkill = f.hasSkill(6) || f.hasSkill(7) || f.hasSkill(8) || f.hasSkill(43);
			mode = adx > 100 && hasJumpSkill && Math.random() < 0.15 ? 6 : 2;
			return;
		}
		// 模式 3: C L18977-18997 redecide 时 rand%100<+86 且非 Boss 才尝试捡;
		// 成功则 +140=150..449, 到期整段重掷 (不是武器还在就永远捡).
		// 复刻另加近身站立对手优先, 避免绕路; 倒地/已进窗仍捡完.
		if( rollWeaponIntent() ) return;
		targetWeapon = null;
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

	/** C L18977: 非 Boss、空手、rand%100<攻击性, 且 shouldPreferWeapon. 成功则锁定 150..449 tick. */
	function rollWeaponIntent():Bool {
		var f = fighter;
		if( f.bossType != 0 || f.battle == null ) return false;
		if( Std.random(100) >= aggression ) return false;
		var w = weaponIntentValid(targetWeapon) ? targetWeapon : findEligibleWeapon();
		if( !shouldPreferWeapon(w) ) return false;
		targetWeapon = w;
		mode = 3;
		holdABLeft = 0;
		dashCooldown = 0;
		decideTimer = 150 + Std.random(300);
		return true;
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
			if( f.holdWeapon || f.holding != null || !shouldPreferWeapon(targetWeapon) ) {
				targetWeapon = null;
				mode = 2;
			} else {
				navigatePickupWeapon(inp);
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
				var itoward = idx > 0 ? 1 : (idx < 0 ? -1 : 0);
				if( Math.abs(idy) <= 5 || idist > 24 ) faceToward(itoward);

				if( Math.abs(idy) > 4 ) {
					if( idy > 0 ) inp.down = true else inp.up = true;
				}
				var itemHigher = targetItem.z < f.wz - 300;
				var itemLedge = itoward != 0 && ledgeStepPx(itoward) >= 8;
				if( (itemHigher || itemLedge) && idist > 10 && holdABLeft == 0 && dashCooldown == 0 ) {
					startClimbJump(inp, itoward != 0 ? itoward : f.facing);
					return;
				}
				if( idist > 10 ) {
					if( Math.abs(idy) <= 5 || idist > 24 )
						setJoystickToward(inp, itoward);
					if( !itemHigher && idist > 40 && Math.random() < 0.25 ) inp.dashed = true;
				} else if( !itemHigher ) {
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
		var toward = dx > 0 ? 1 : (dx < 0 ? -1 : 0);
		var dy = t.y - f.y;
		// 2.5D 纵向对齐 (C 19489-19506: |Δy|>500 = 5px 才写 +142; 无滞回)
		if( Math.abs(dy) > 5 ) {
			if( dy > 0 ) inp.down = true else inp.up = true;
		}
		// 踩体 69 入口要 v58>0; 贴身倒地 44/45 时按下来上骑
		if( (t.actionId == Aids.HELD_FRONT || t.actionId == Aids.HELD_SIDE)
			&& Math.abs(t.wx - f.wx) < 600 && Math.abs(t.wy - f.wy) <= 500 )
			inp.down = true;

		// 目标在高台上（wz 高度差 >= 3px / 300 刻度）：主动起跳登台
		var isTargetHigher = t.wz < f.wz - 300;
		var atLedge = toward != 0 && ledgeStepPx(toward) >= 8;

		if( f.actionId == Aids.RUN ) {
			// 奔跑中: 维持分支不吃方向 (11421-11437) — 冲过目标/贴身时急停或出冲刺技
			var runDir = f.velX > 0 ? 1 : -1;
			var passed = (runDir > 0 && t.x < f.x) || (runDir < 0 && t.x > f.x);
			// 冲向高处目标/前方高台时接近直接起跳
			if( (isTargetHigher || atLedge) && dist < 90 && holdABLeft == 0 && dashCooldown == 0 ) {
				startClimbJump(inp, f.facing);
				return;
			}
			if( dist < 30 && Math.random() < 0.30 + aggression / 200 ) {
				if( Math.random() * 100 < punchPref ) inp.pressedA = true;
				else inp.pressedB = true;
			} else if( passed || (dist < 10 && Math.abs(dy) <= 5) ) {
				// |Δy|>5 且未冲过: 松开 X 续跑 (11421), 不因贴 X 急停左右横跳
				setJoystickReverse(inp); // 反向摇杆 → 急停 11 (11415-11420); 禁止改 facing
			}
			return;
		}

		if( f.actionId == Aids.GUARD ) {
			// 对峙按 C 期间只走位 (A 沿会被管线解释为 A+C 抓投)
			if( dist > 26 ) steerX(inp, toward, dx, dy);
			return;
		}

		// 常规行走中接近高台目标/前方 8..32px 台阶起跳登台 (C 19539-19563)
		if( (isTargetHigher || atLedge) && dist < 120 ) {
			if( holdABLeft == 0 && dashCooldown == 0 ) {
				startClimbJump(inp, toward != 0 ? toward : f.facing);
				return;
			}
		}

		// D 键合体技邀请 (18964-18975): UseCombineMove 开时 ~10%/tick Select+A 或 Select+B
		if( kd.core.Config.comboMove && !f.holdWeapon && f.holding == null && Math.random() * 100 < 10 ) {
			inp.pressedSelect = true;
			if( Math.random() < 0.5 ) { inp.pressedA = true; inp.aDown = true; }
			else { inp.pressedB = true; inp.bDown = true; }
			if( dist >= 10 ) steerX(inp, toward, dx, dy);
			return;
		}

		// 攻击执行 (§7.4-4); 距离阈值 ~20px = 拳框前伸 26.9px − 受击框半宽 8px (无角色推挤, 贴脸会穿框)
		if( dist > 128 || Math.abs(dy) > 44 ) {
			// 远距: 10%/tick 冲刺攻击 (相位 1=A+B 3 tick / 2=8 tick; C 19196-19209)
			if( holdABLeft == 0 && dashCooldown == 0 && Math.random() < 0.10 ) {
				startDashAttack(inp, shouldSteerX(dx, dy) ? toward : 0, Math.random() < 0.5 ? 3 : 8);
			} else {
				steerX(inp, toward, dx, dy);
			}
			return;
		}
		if( dist > 20 ) {
			// 中距离: 接近为主 + 奔跑合成 (双击缓冲 dashed); 严禁高频起跳
			if( shouldSteerX(dx, dy) ) {
				faceToward(toward);
				setJoystickToward(inp, toward);
				if( dist > 40 && Math.random() < 0.25 ) {
					inp.dashed = true; // 奔跑接近
				} else if( dist <= 36 && Math.random() < 0.15 ) {
					inp.pressedB = true; // 远踢试探 (出口可升级 144/181)
				}
			}
			return;
		}
		// 贴身 (≤20): |Δy|>5 先对齐纵深 (C 19400 此带不写 +141)
		if( Math.abs(dy) > 5 ) return;
		var r2 = Math.random();
		// C 19432: |Δx|<400 写反向挤开; 19400: |Δy|<5 且 |Δx|<24 且 |Δz|<16 写 +141=sign。
		// 复刻无角色推挤, 按 sign(Δx) 左右/改朝向会穿过 x=0 乒乓 → 死区内停左右、AI 不写 facing。
		// 死区取 10px (覆盖 C 内圈 4px + 旧 dist<10 后撤带); 10px 外仍面向目标出拳/踢/A+C。
		if( dist < 10 ) {
			// 死区内可出招但不写左右/facing。A+C 窗 4..16px 仍按, 摇杆会经行走改朝向故不推。
			if( mode != 3 && dist >= 4 ) {
				var closeCounter = t.hasSkill(0x14) || t.hasSkill(0x15) || t.hasSkill(0x22);
				if( (closeCounter && Math.random() < 0.5) || (!closeCounter && r2 * 100 < throwPref) ) {
					inp.pressedA = true;
					inp.aDown = true;
					inp.cDown = true;
					return;
				}
			}
			if( r2 * 100 < aggression + 30 ) {
				if( Math.random() * 100 < punchPref ) inp.pressedA = true;
				else inp.pressedB = true;
			}
			return;
		}
		// 走近抓投 A+C (19427-19429: mode≠3, 400≤|Δx|<1600, |Δy|<500;
		// 目标有反击技 +99 时 50%/tick, 否则沿用投技偏好)
		if( mode != 3 && dist >= 4 && dist < 16 ) {
			var counter = t.hasSkill(0x14) || t.hasSkill(0x15) || t.hasSkill(0x22);
			if( (counter && Math.random() < 0.5) || (!counter && r2 * 100 < throwPref) ) {
				setJoystickToward(inp, toward);
				inp.pressedA = true;
				inp.aDown = true;
				inp.cDown = true;
				return;
			}
		}
		if( r2 * 100 < aggression + 30 ) {
			if( toward != 0 ) faceToward(toward);
			if( Math.random() * 100 < punchPref ) inp.pressedA = true;
			else inp.pressedB = true;
		} else if( r2 < 0.9 ) {
			// 后撤/绕走 (模式 7 保距近似); 仅死区外, 避免 sign 过冲
			if( toward > 0 ) inp.left = true else if( toward < 0 ) inp.right = true;
		}
	}

	/** 模式 3 走向躺地武器. C 19466 |Δx|>800 才写 +141; 19489 |Δy|>400 写 +142; 不冲刺.
	 *  AID 10 拾取键是 C (10814), A 会出冲刺技且跑过 8px 窗后捡不到.
	 *  纵深未齐且 |Δx|≤24px 不写左右、不改 facing: 走速过冲会让 sign(Δx) 每 tick 翻转. */
	function navigatePickupWeapon(inp:PlayerInput) {
		var f = fighter;
		var w = targetWeapon;
		if( w == null ) return;
		var wdx = w.x - f.wx;
		var wdy = w.y - f.wy;
		var wdz = w.z - f.wz;
		var wtoward = wdx > 0 ? 1 : (wdx < 0 ? -1 : 0);
		if( Math.abs(wdy) > 400 ) {
			if( wdy > 0 ) inp.down = true else inp.up = true;
		}
		var inPickup = Math.abs(wdx) <= 800 && Math.abs(wdy) <= 500 && Math.abs(wdz) <= 600;
		var inApproach = Math.abs(wdx) <= 7 * 800 && Math.abs(wdy) <= 5 * 800 && Math.abs(wdz) <= 3 * 800;
		var steerX = pickupShouldSteerX(wdx, wdy) && !inPickup;
		var weaponHigher = w.z < f.wz - 300;
		var atLedge = wtoward != 0 && ledgeStepPx(wtoward) >= 8;
		// 高台武器: 先满跳登台, 不能在脚下按 A 对着墙壁出拳 (C 19539 前方高台 A+B)
		if( !inPickup && (weaponHigher || atLedge) && holdABLeft == 0 && dashCooldown == 0
			&& (atLedge || Math.abs(wdx) <= 12000) ) {
			var jdir = wtoward != 0 ? wtoward : f.facing;
			if( f.actionId == Aids.RUN ) jdir = f.facing;
			startClimbJump(inp, jdir);
			return;
		}
		if( f.actionId == Aids.RUN ) {
			var runDir = f.velX > 0 ? 1 : (f.velX < 0 ? -1 : f.facing);
			var passed = (runDir > 0 && wdx < 0) || (runDir < 0 && wdx > 0);
			if( passed || inPickup || !steerX ) setJoystickReverse(inp);
			else setJoystickToward(inp, wtoward);
			if( inApproach && !weaponHigher ) { inp.cDown = true; inp.pressedC = true; }
			return;
		}
		if( inApproach && !weaponHigher ) {
			inp.aDown = true;
			if( inPickup ) inp.pressedA = true;
		}
		if( steerX ) {
			faceToward(wtoward);
			setJoystickToward(inp, wtoward);
		}
	}

	/** 捡取 X: 先过 8px 窗; 纵深未齐时再要 |Δx|>24px, 否则只走 ↑↓ 且保持朝向. */
	inline function pickupShouldSteerX(wdx:Float, wdy:Float):Bool {
		if( Math.abs(wdx) <= 800 ) return false;
		if( Math.abs(wdy) > 400 && Math.abs(wdx) <= 2400 ) return false;
		return true;
	}

	inline function goalX():Float {
		if( mode == 3 && targetWeapon != null ) return targetWeapon.x / 100;
		if( mode == 4 && targetItem != null ) return targetItem.x;
		return target != null ? target.x : fighter.x;
	}

	inline function goalY():Float {
		if( mode == 3 && targetWeapon != null ) return targetWeapon.y / 100;
		if( mode == 4 && targetItem != null ) return targetItem.y;
		return target != null ? target.y : fighter.y;
	}

	inline function goalZ():Float {
		if( mode == 3 && targetWeapon != null ) return targetWeapon.z;
		if( mode == 4 && targetItem != null ) return targetItem.z;
		return target != null ? target.wz : fighter.wz;
	}

	/** 前方地面相对本格的抬升 (px). C 19539-19563: 探测自身+速度+4px×摇杆,
	 *  v122=selfZ−地面z 落在 800..3200 则满跳; 无速度时查 4px 与下一格 8px. WALL/PIT 不计. */
	function ledgeStepPx(toward:Int):Int {
		var b = fighter.battle;
		if( b == null || b.map == null || toward == 0 ) return 0;
		var xPx = Std.int(fighter.wx / 100);
		var yPx = Std.int(fighter.wy / 100);
		var gHere = b.map.groundPx(xPx, yPx);
		if( gHere == StageMap.WALL || gHere == StageMap.PIT ) return 0;
		var best = 0;
		for( step in [4, 8] ) {
			var gAhead = b.map.groundPx(xPx + toward * step, yPx);
			if( gAhead == StageMap.WALL || gAhead == StageMap.PIT ) continue;
			var d = gAhead - gHere;
			if( d >= 8 && d <= 32 && d > best ) best = d;
		}
		return best;
	}

	function startClimbJump(inp:PlayerInput, toward:Int) {
		holdABLeft = 8;
		dashCooldown = 60;
		faceToward(toward);
		inp.pressedA = inp.pressedB = true;
		inp.aDown = inp.bDown = true;
		setJoystickToward(inp, toward != 0 ? toward : (fighter.facing > 0 ? 1 : -1));
	}

	function startDashAttack(inp:PlayerInput, toward:Int, hold:Int) {
		// 本 tick 已写出 A+B, 余下 hold-1 由 tick() 维持段消费 (相位 1=3 / 2=8 含发动帧)
		holdABLeft = hold > 1 ? hold - 1 : hold;
		faceToward(toward);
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
		if( toward == 0 ) return;
		var dir = toward;
		if( pitAhead(dir) ) dir = -dir; // 目标落穴风险 → 反向推杆避免自杀
		if( dir > 0 ) inp.right = true else inp.left = true;
		if( walkTicks == 0 ) walkAnchor = fighter.wx; // 卡住检测窗口起点
		walkTicks++;
	}

	/** 奔跑中反向摇杆 → 急停 AID11; 不改 +424 (C 11415-11420) */
	inline function setJoystickReverse(inp:PlayerInput) {
		if( fighter.facing > 0 ) inp.left = true else inp.right = true;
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

	/** sub_46622B 接受邀请: mode 6=举起 / 7=抱住, 计时 600 */
	public function setCombineInvite(leader:Fighter, kind:Int) {
		combineFocus = leader;
		combineKind = kind;
		combineTimer = 600;
		mode = kind == 1 ? 6 : 7;
	}

	/** 发起者自己: Select+A → mode 8 等待骑乘; Select+B → mode 7 对走 82 */
	public function setCombineIssuer(partner:Fighter, kind:Int) {
		combineFocus = partner;
		combineKind = kind;
		combineTimer = 600;
		mode = kind == 1 ? 8 : 7;
	}

	public function clearCombineInvite() {
		combineFocus = null;
		combineTimer = 0;
		combineKind = 0;
		if( mode == 6 || mode == 7 || mode == 8 ) mode = 2;
	}

	/** 忙碌拒绝: 持械/+288/+292/+304/AID∈{82,84,85,94} (sub_46622B L51580) */
	public function isCombineBusy():Bool {
		var a = fighter.actionId;
		return fighter.holdWeapon || fighter.holdPartner != null || fighter.carriedBy != null
			|| fighter.holding != null
			|| a == Aids.COMBINE_WAIT || a == Aids.COMBINE_FLY || a == Aids.COMBINE_ATTACK || a == 94;
	}

	/** mode 6 走近发起者上头顶; mode 7 走进 8..16px 抱住窗; mode 8 原地等骑乘 */
	function navigateCombine(inp:PlayerInput) {
		var f = fighter;
		var t = combineFocus;
		if( t == null ) return;
		var dx = t.wx - f.wx;
		var dy = t.wy - f.wy;
		var dz = t.wz - f.wz;
		var adx = Math.abs(dx);
		var toward = dx > 0 ? 1 : (dx < 0 ? -1 : 0);

		if( mode == 6 ) {
			// 举起: 走近发起者, 近距挂 +292 头顶 (复用 sub_417780; C mode6 本是跳攻, 结对按邀请语义)
			if( adx <= 1600 && Math.abs(dy) <= 500 && Math.abs(dz) <= 800 && !f.airborne && !t.airborne ) {
				if( f.battle != null ) f.battle.startCombineLift(t, f);
				return;
			}
			if( toward != 0 ) {
				faceToward(toward);
				setJoystickToward(inp, toward);
			}
			if( Math.abs(dy) > 5 ) {
				if( dy > 0 ) inp.down = true else inp.up = true;
			}
			return;
		}

		if( mode == 8 ) {
			if( t.carriedBy == f || f.holdPartner == t ) {
				clearCombineInvite();
				return;
			}
			if( toward != 0 ) faceToward(toward);
			return;
		}

		// mode 7 抱住: |Δx|>1200 接近, ≤1200 停在 82 窗内 (8..16px) 相向走
		if( adx > 1200 ) {
			if( toward != 0 ) {
				faceToward(toward);
				setJoystickToward(inp, toward);
			}
		} else if( adx < 800 ) {
			var away = toward != 0 ? -toward : 1;
			faceToward(away);
			setJoystickToward(inp, away);
		} else {
			// 8..16px: 面向同伴走动以触发 sub_465E7E
			if( toward != 0 ) {
				faceToward(toward);
				setJoystickToward(inp, toward);
			}
		}
		if( Math.abs(dy) > 5 ) {
			if( dy > 0 ) inp.down = true else inp.up = true;
		}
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
