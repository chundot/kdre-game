package kd.fighter;

import kd.core.PlayerInput;
import kd.core.WeaponEnt;
import kd.stage.StageMap;
import kd.core.Rnd;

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
 * - 合体技邀请 (18964-18975): redecide 节拍 (C +132=150..449 tick) 到期掷 10%,
 *   BossType2/3 不邀请, 须 UseCombineMove 开 + 有存活同队 CPU 同伴 (sub_4666C5>0)
 *   + 空手/未举/未被举/未持人 → Select+A(举起) 或 Select+B(抱住)。
 * - 坑格反向 (7.4-5): 前进一格 isPitCell 则反向推杆。
 * - 对峙防御 (19033-19047): 条件全在自身 — 自身无敌/持械/(非防御态 50% 弃守)/自身无威胁
 *   → 计数清零, 否则按住 C; ≥120 摇杆抖动破僵局。敌 91/162 蓄力威胁经 sub_41BB24 特判。
 * - 技能招式不经 AI 特判: 123/124 出口按特技自动升级 (0x2E→181 马赫腿 / 2→145 / 0x2F→182 等,
 *   11871-11876/11186-11204), AI 只需按偏好出拳/踢; 奔跑态 A/B 出冲刺技 (11300-11323)。
 *   因此 CPU "使不出技能" 的旧症结 = 贴身才按 A/B 永远走不进远端升级分支 — 由中远距离出招修复。
 */
class CpuBrain {

	public var diff:Int = 2;      // 1..5
	public var fighter:Fighter;

	// AI 块 (§7.2) 等价字段
	public var mode:Int = 0;      // +8 意图: 0 空闲 / 2 接近 / 3 捡武器 / 4 捡道具 / 6 举起邀请 / 7 抱住邀请 / 8 发起者等待 (C sub_4210E3 同号)
	var target:Null<Fighter>;     // +124 焦点目标 (非逐 tick 重选, 决策节拍刷新)
	public var combineFocus:Null<Fighter> = null; // AI+128 合体邀请对象 (sub_46622B)
	public var combineTimer:Int = 0;              // AI+132 邀请剩余 tick (C 写 600)
	public var combineKind:Int = 0;               // 1=举起(mode6) 2=抱住(mode7)
	var combineCd:Int = 0;                        // 合体邀请掷骰周期 (C +132 redecide 节拍 150..449, 非逐 tick)
	var combineBackoff:Bool = false;              // mode7 回退滞回位 (8px 边界防逐 tick 换向)
	var targetItem:Null<{ x:Float, y:Float, z:Int, type:Int, age:Int }> = null; // 模式 4 拾取目标道具
	var targetWeapon:Null<WeaponEnt> = null; // +80 模式 3 目标武器 (sub_41FE85)
	var decideTimer:Int = 0;      // +140 决策倒计时
	var guardCount:Int = 0;       // +136 对峙防御计数
	var aggression:Int = 20;      // +86 攻击性
	var punchPref:Int = 50;       // +95 拳偏好%
	var grabPref:Int = 25;        // 抓投尝试% (复刻设计值; C 走近抓投门=目标反击技+50%, 非 +98)
	var weaponThrowPref:Int = 0;  // +98 持械投出偏好 (rand%1000 门, L22002)
	var throwSkillArmed:Bool = false; // +88≠0 等价: 持投掷系特技 (C 位域 (2·B)|A)
	var pickupProb:Int = 50;      // +99 捡道具概率%
	var holdABLeft:Int = 0;       // +155/156: A+B 按住剩余 tick (3=短 8=长)
	var climbJumpHold:Bool = false; // 寻路/登台起跳维持: 空中只按住 A+B 维持满跳, 不连发空中拳
	var carryingAlly:Bool = false;  // 头顶背负同队队友时禁止普通战斗 A/B 误投成哑弹
	var chargeHold:Int = 0;       // 蓄力拳 A 按住剩余 tick (C sub_420119 L22146-22159 写 20)
	var dashCooldown:Int = 0;     // 冲刺攻击后摇 (原版由相位寄存器清零节流)
	var dashLatchT:Int = 0;       // +84→+416==255 闩保持窗 (≤10t 松开期, C L10638-10688)
	var jumpPursuit:Bool = false; // 保留字段兼容
	var walkAnchor:Float = 0;     // 卡住检测锚点 X
	var walkAnchorY:Float = 0;    // 卡住检测锚点 Y
	var walkTicks:Int = 0;
	var walkedThisTick:Bool = false;
	var stuckTicks:Int = 0;       // 脱困动作剩余 tick (§7.4-6 卡住复位近似: 跳越障/纵向绕行)
	var stuckYDir:Int = 0;        // 卡住绕行纵向: -1 上 / 1 下, 持续持有避免每 tick 掷骰
	var deadSign:Int = 0;         // 贴身死区 dx 同号追踪: ±1 记录符号, 0=无
	var deadSignTicks:Int = 0;    // 同号持续 tick 数 (≥2 才校正面朝 — 抖动目标不翻面)

	// ---- 寻路网格 (C sub_42132D 分配 / sub_424C9A 出口位 / sub_425617 跳链 / sub_42142F BFS) ----
	// 格 = 8×8px; 出口位掩码 U=1 R=2 D=4 L=8 UR=16 DR=32 DL=64 UL=128;
	// 步升容差 = 跳高天花板 vz²/2g, 下坡任意; 对角须两翼基本向均通 (不削角)。
	var pfCols = 0;
	var pfRows = 0;
	var pfExit:Array<Int> = null;      // +56 每格 8 向出口位
	var pfLink:Array<Int> = null;      // +60 每格 2 条水平跳链 (格索引 delta, 0=无)
	var pfCost:Array<Int> = null;      // +52 BFS 代价 (0=未达)
	var pfFrom:Array<Int> = null;      // BFS 前驱
	var pfViaLink:Array<Bool> = null;  // 该格经跳链抵达
	var pfMap:kd.stage.StageMap = null;
	var pfMapVer = -1;
	var pfJmp = -1;                  // 建网时的跳跃力缓存: jmp/变身/道具变更后重建
	var pfApex:Float = 32;           // 跳高天花板 px — 路径可达台阶的探测上限 (C v20)
	var pfSrcCx = -1;                // 上次 BFS 源格 (格界滞回: 跨边界 <2px 不换格, 防首步抖动)
	var pfSrcCy = -1;
	var pfTick = 0;                  // 脑内 tick 计数 (跳边封禁过期比较)
	var pfBan:haxe.ds.IntMap<Int> = new haxe.ds.IntMap(); // 寻路跳失败封禁: srcIdx*n+hopIdx → 解禁 tick
	var pfPendFrom = -1;             // 路径驱动起跳时所在格索引
	var pfPendHop = -1;              // 应抵达的首步格索引
	var pfPendAir = false;           // 已离地待落地评估
	var pfPendAge = 0;               // 起跳未离地的超时 (输入被抢时丢弃)
	var pfLastDst = -1;              // 上次成功回溯的目标格 (C sub_4219B1 不可达时保留旧转向点语义)

	/** +412 摇杆换向使能白名单 (sub_409273 L12786-12908 + 态内写点):
	 *  恒 1 = {3,4,5,6,7,8,12,13,51,56,162}; tick 门 = 50(t≥5), 91/92/163(t≥1);
	 *  其余 AID 提交即 +412=0 — 投技/持人/倒地等态 AI 摇杆不得换向
	 *  (AI 从不写 +424; faceToward 仅模拟 "v61→+424 镜像" 的允许窗口) */
	inline function facingLocked():Bool {
		var a = fighter.actionId;
		return switch( a ) {
			case Aids.IDLE, Aids.IDLE_WINK, Aids.IDLE_LOOK, Aids.WALK,
			     Aids.TAKEOFF, Aids.DASH, Aids.HIT1, Aids.HIT2,
			     Aids.GRAB2, Aids.HOLD_CARRY, Aids.AURA_PUNCH_RELEASE,
			     Aids.AURA_PUNCH_CHARGE, Aids.CHARGE_PUNCH_CHARGE,
			     Aids.CHARGE_PUNCH_RELEASE: false;
			case Aids.GRAB1: fighter.animTick < 5;
			default: true;
		}
	}

	inline function faceToward(dir:Float) {
		if( dir != 0 && !facingLocked() ) fighter.facing = dir > 0 ? 1 : -1;
	}

	/** C L19394-19429 走近抓投门: mode∈{0,4}(外链 mode≠2、否决 mode≠3) ∧ +396 行走态
	 *  ∧ |Δx|<1600 ∧ |Δy|<500 ∧ Δz==0 ∧ rand()%99<50 (~50%/tick 固定, 无 counter/grabPref)。
	 *  距离/纵深带由调用点门控 (死区支 4..10px / 中带支 4..16px 同为 C [400,1600) 窗)。 */
	inline function canActiveGrab(t:Fighter):Bool {
		var f = fighter;
		return (mode == 0 || mode == 4)
			&& f.actionId >= Aids.IDLE && f.actionId <= Aids.WALK
			&& t.wz == f.wz
			&& Rnd.n(99) < 50;
	}

	/** C 19400-19482: |Δy|>5px 且 |Δx|≤24px 不写 +141, 先走纵深, 避免 sign(Δx) 每 tick 翻转。 */
	inline function shouldSteerX(dx:Float, dy:Float):Bool {
		return Math.abs(dy) <= 5 || Math.abs(dx) > 24;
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

	/** 人格生成 (sub_41F712 21720-21865): 攻击性/拳腿/武器偏好按特技与属性加权; 95 变身双向重掷 */
	public function initPersonality() {
		var f = fighter;
		// +88 (21799-21818): 投掷系特技位域 (2·B)|A — 任一しゅーと系即非零 (持械时走特技投, 不走 +98 掷骰)
		throwSkillArmed = f.hasSkill(0x1D) || f.hasSkill(0x1E) || f.hasSkill(0x1F) || f.hasSkill(0x2C)
			|| f.hasSkill(0x31) || f.hasSkill(0x32) || f.hasSkill(0x33) || f.hasSkill(0x34)
			|| f.hasSkill(0x3C) || f.hasSkill(0x3D) || f.hasSkill(0x3E) || f.hasSkill(0x3F)
			|| f.hasSkill(0x40) || f.hasSkill(0x41) || f.hasSkill(0x42) || f.hasSkill(0x43)
			|| f.hasSkill(0x44) || f.hasSkill(0x45);
		// +86 (21819-21826): 20 + 50·(0x1C || +88 || 0x20 || 0x21)
		aggression = 20;
		if( f.hasSkill(0x1C) || throwSkillArmed || f.hasSkill(0x20) || f.hasSkill(0x21) )
			aggression += 50;
		// +86 武器侧修正 (21827-21832): 用原始属性 (加权块之前) — 武器均值弱于徒手且跌破 20 时压差值
		var wAvg = Std.int((f.weapon + f.wt) / 2), mAvg = Std.int((f.punch + f.kick) / 2);
		if( wAvg - mAvg + aggression < 20 ) aggression += wAvg - mAvg;
		// 注: 原版 Boss 形态 1-3/TY4 攻击性归零 (21833-21835); 复刻故事 Boss 仍走本脑, 不归零避免死板
		var punch = f.punch, kick = f.kick;
		if( f.hasSkill(1) || f.hasSkill(0x16) ) kick *= 2;      // 腿特技 ×2
		if( f.hasSkill(2) || f.hasSkill(0x12) ) punch *= 2;     // 拳特技 ×2
		punchPref = Std.int(100 * punch / Math.max(1, punch + kick));
		if( f.bossType == 1 ) punchPref = 100; // Boss 形态 1 → 全拳
		// +99 捡道具概率 = 50 + 50·ability(0x88) (21844) — 0x88 既乘效果量也提概率
		pickupProb = f.hasSkill(0x88) ? 100 : 50;
		// +97/+98 (21850-21861): w=max(武器+508,1) t=max(武投+510,1);
		// 挥技(0x1C || +87:0x20||0x21)→w×3, +88→t×3; +97=100w/(w+t), +98=100−+97
		var wv = f.weapon > 0 ? f.weapon : 1, tv = f.wt > 0 ? f.wt : 1;
		if( f.hasSkill(0x1C) || f.hasSkill(0x20) || f.hasSkill(0x21) ) wv *= 3;
		if( throwSkillArmed ) tv *= 3;
		weaponThrowPref = 100 - Std.int(100 * wv / (wv + tv));
	}

	public function resetForNewChar() {
		initPersonality();
		target = null;
		targetWeapon = null;
		targetItem = null;
		mode = 0;
		decideTimer = 0;
		holdABLeft = 0;
		climbJumpHold = false;
		carryingAlly = false;
		chargeHold = 0;
		dashCooldown = 0;
		dashLatchT = 0;
		jumpPursuit = false;
		walkAnchor = 0;
		walkAnchorY = 0;
		walkTicks = 0;
		walkedThisTick = false;
		stuckTicks = 0;
		stuckYDir = 0;
		deadSign = 0;
		deadSignTicks = 0;
		guardCount = 0;
		pfMap = null;
		pfMapVer = -1;
		pfJmp = -1;
		pfLastDst = -1;
		pfPendHop = -1;
		clearCombineInvite();
	}

	public function tick() {
		tickInner();
		// sub_4244B5 (L19566-19579): 仅地面准备起跳时校验落点; 空中禁止误触发短跳砍半
		var inp = fighter.input;
		if( !fighter.airborne && inp != null && inp.aDown && inp.bDown && !jumpLandsOk() ) {
			inp.aDown = inp.bDown = inp.pressedA = inp.pressedB = false;
		}
	}

	function tickInner() {
		var inp = fighter.input;
		if( inp == null ) return;
			// 按钮衰减 (18756-18760): 边沿/按住位每 tick 清零, 本 tick 由持有者重写
		inp.pressedA = inp.pressedB = inp.pressedC = inp.pressedUp = inp.pressedDown = false;
		inp.pressedSelect = false;
		inp.aDown = inp.bDown = inp.cDown = false;
		inp.dashed = false;
		inp.dashUp = inp.dashDown = false;
		walkedThisTick = false;
		carryingAlly = false;
		// +416==255 闩的 CPU 侧 +84 写源 (C L22132-22145): 触发后保持 ≤10 tick 松开窗,
		// 供 RUN/188 态 0x36→188 / 0x19→167 消费 (L10837-11095)
		if( dashLatchT > 0 && --dashLatchT == 0 ) inp.dashLatched = false;
		// 摇杆同样逐 tick 重写 (sub_4181B5 每 tick 生成摇杆+按钮): 残留旧方向位 → 目标换边后
		// left/right 同按 dx=0, 走不动且起跳 velX=150*0=0 (原地循环跳攻)
		inp.left = inp.right = inp.up = inp.down = false;
		if( dashCooldown > 0 ) dashCooldown--;
		if( combineCd > 0 ) combineCd--;

		pfTick++;
		evalPendingJump();

		// 弹性擂台反弹保护: 保持反向跑出擂台，防止 CPU 反复撞绳震荡
		if( fighter.bounceStunTimer > 0 ) {
			setJoystickToward(inp, fighter.facing);
			return;
		}

		// 被搬运中 (L18775-18791): 敌方搬运或合体关闭且已非倒地/起身时按 A+B 跳离头顶
		if( fighter.carriedBy != null ) {
			var canHopOff = !fighter.isDown() && fighter.actionId != Aids.GETUP && fighter.actionId != Aids.GETUP_MOVE;
			var wantEscape = fighter.carriedBy.team != fighter.team
				|| !(fighter.battle != null ? fighter.battle.comboMove : kd.core.Config.comboMove);
			if( canHopOff && wantEscape && Rnd.chance(0.15) ) {
				inp.pressedA = inp.pressedB = inp.aDown = inp.bDown = true;
				if( Rnd.chance(0.5) ) inp.left = true else inp.right = true;
			}
			return;
		}

		// 82 合体待机 (COMBINE_WAIT): 仅 CPU+CPU 配对且为领队时 5%/tick 在时窗内按 A (不抢人类玩家 QTE)
		if( fighter.actionId == Aids.COMBINE_WAIT ) {
			var p = fighter.partnerTarget;
			if( p != null && p.brain != null && fighter.isCombineLeader
				&& fighter.animTick >= 10 && fighter.combineWindowOpen() && Rnd.chance(0.05) ) {
				inp.pressedA = true;
			}
			return;
		}

		// 举着人 (+288): 同队等气场时窗投出 84 (窗外禁止普通战斗键误投哑弹); 异队立刻投出 (0x24 按 B)
		if( fighter.holdPartner != null ) {
			var allyCarry = fighter.holdPartner.team == fighter.team
				&& (fighter.battle != null ? fighter.battle.comboMove : kd.core.Config.comboMove);
			if( allyCarry ) {
				if( Rnd.chance(0.05) && fighter.combineWindowOpen() ) {
					inp.pressedA = true;
					return;
				}
				carryingAlly = true;
			} else {
				if( target != null ) faceToward(target.x - fighter.x);
				if( fighter.hasSkill(0x24) ) inp.pressedB = true;
				else if( Rnd.chance(0.20) ) {
					if( Rnd.chance(0.5) ) inp.pressedA = true else inp.pressedB = true;
					return;
				}
			}
		}

		// 攻击中 (isStrikeState) 或硬直/抽搐态 (CONVULSE) 期间锁定，禁止 AI 决策与外部输入篡改朝向
		if( Fighter.isStrikeState(fighter.actionId) || fighter.actionId == Aids.CONVULSE ) return;

		// Select 邀请应答 (sub_46622B → AI mode 6/7/8, 计时 600)
		if( combineTimer > 0 ) {
			combineTimer--;
			var focusInvalid = combineFocus == null || combineFocus.gone() || combineFocus.hp <= 0
				|| fighter.holdWeapon || fighter.holding != null || fighter.holdPartner != null;
			var focusBroken = !focusInvalid && (combineFocus.actionId == Aids.COMBINE_ATTACK || combineFocus.actionId == Aids.COMBINE_FLY
				|| (combineFocus.brain != null && combineFocus.brain.combineTimer <= 0
					&& combineFocus.actionId != Aids.COMBINE_WAIT && combineFocus.holdPartner != fighter));
			if( focusInvalid || focusBroken ) {
				clearCombineInvite();
			} else if( fighter.isDown() || combineFocus.isDown() || Fighter.isStrikeState(combineFocus.actionId) ) {
				return;
			} else {
				navigateCombine(inp);
				return;
			}
		}
		// 倒地/起身中 44..47: C +141/+142 摇杆寄存器不受倒地冻结 — AI 接近向在起身 (48) tick1
		// 被 +436/+440 捕获 → 起身移动 (49)。只写方向不出招; 转向点格轴与主接近同源
		if( fighter.actionId == Aids.HELD_FRONT || fighter.actionId == Aids.HELD_SIDE
			|| fighter.actionId == Aids.HELD_BEHIND || fighter.actionId == Aids.HELD_SIDE2 ) {
			if( holdABLeft > 0 ) holdABLeft--; // 冲刺按住计时照常递减 (不写键 — 倒地期只输出方向)
			var t = target;
			if( t == null || t.actionId == Aids.DEAD_GONE ) { t = pickTarget(); if( t != null ) { target = t; pfLastDst = -1; } }
			if( t != null ) {
				var wp2 = pathStep(t.x, t.y);
				var exX = 0, exY = 0;
				if( wp2 != null ) {
					exX = wp2.cx > pfSrcCx ? 1 : (wp2.cx < pfSrcCx ? -1 : 0);
					exY = wp2.cy > pfSrcCy ? 1 : (wp2.cy < pfSrcCy ? -1 : 0);
				} else {
					var edx = t.x - fighter.x, edy = t.y - fighter.y;
					if( edx > 5 ) exX = 1 else if( edx < -5 ) exX = -1;
					if( edy > 5 ) exY = 1 else if( edy < -5 ) exY = -1;
				}
				if( exX > 0 ) inp.right = true else if( exX < 0 ) inp.left = true;
				if( exY > 0 ) inp.down = true else if( exY < 0 ) inp.up = true;
			}
			return;
		}
		var picking = mode == 3 && shouldPreferWeapon(targetWeapon) && !fighter.holdWeapon;
		// 冲刺攻击维持 (19196-19209): A+B 按住 3/8 tick — 冲刺跳按偏好写 A 或 B 出拳/踢技,
		// 寻路/登台起跳只按住 A+B 维持满跳不盲挥拳。空中推进不经 pitAhead 反向。
		if( holdABLeft > 0 ) {
			holdABLeft--;
			inp.aDown = inp.bDown = true;
			if( !climbJumpHold ) {
				if( Rnd.chance(punchPref / 100.0) ) inp.pressedA = true;
				else inp.pressedB = true;
			}
			if( fighter.facing > 0 ) inp.right = true else inp.left = true;
		} else {
			climbJumpHold = false;
		}
		// C L19033-19047: 对峙防御块每 tick 求值, 凌驾 mode3 捡武器意图 —
		// 敌意念拳威胁时守卫, 不因 picking 跳过 (威胁下捡武器键另有 cDown 抑制)
		standoffTick(inp);
		// AI 技能层 (C sub_420119 21937-22700): 蓄力拳 / 落地取消 / 上下双击技 / 空中特技。
		// C 仅在 mode∉{2,6,7,8} 时运行 — mode 2 是犹豫/对峙, 不是普通追击。
		if( mode != 2 && mode < 6 && skillLayer(inp) ) return;
		// 目标状态反应 (§7.4-1: 各分支命中即 return, 跳过余下流程)
		// 目标有效性 = C L18910: +128 存在且 +428!=80 — 78/79 尸身仍是合法目标
		// 模式 3 粘住捡武器: 不因倒地/抓持反应改去进攻
		if( !picking && target != null && target.actionId != Aids.DEAD_GONE && targetReaction(inp) ) return;
		// 决策节拍 (原版 +140: 150..450 tick; 复刻压缩 — 摇杆逐 tick 导航, 决策只切模式/出招)
		decideTimer--;
		if( decideTimer <= 0 ) {
			decideTimer = 12 + Rnd.n(17) - (diff * 2);
			if( decideTimer < 4 ) decideTimer = 4;
			decide();
		}
		if( stuckTicks > 0 ) {
			stuckTicks--;
			var gx = goalX();
			var gz = goalZ();
			// 卡住脱困按寻路转向点 (非目标直线) — 跳链/绕行方向解困
			var swp = pathStep(gx, goalY());
			// 首步方向实测抬升超跳高天花板 → 封禁该边重寻路 (同 navigate 主支)
			if( swp != null ) {
				var sdx = swp.cx - pfSrcCx, sdy = swp.cy - pfSrcCy;
				if( (sdx != 0 || sdy != 0) && ledgeUnclimbable(sdx > 0 ? 1 : (sdx < 0 ? -1 : 0), sdy > 0 ? 1 : (sdy < 0 ? -1 : 0)) ) {
					pfBan.set((pfSrcCy * pfCols + pfSrcCx) * pfCols * pfRows + swp.cell, pfTick + 240);
					swp = pathStep(gx, goalY());
				}
			}
			var stoward = swp != null ? (swp.cx > pfSrcCx ? 1 : (swp.cx < pfSrcCx ? -1 : 0))
				: (gx > fighter.x ? 1 : (gx < fighter.x ? -1 : 0));
			if( stoward == 0 ) stoward = fighter.facing > 0 ? 1 : -1;
			var stuckLedge = swp != null
				? ledgeStepVec(swp.x - fighter.x, swp.y - fighter.y, Std.int(pfApex)) >= 8
				: ledgeStepPx(stoward) >= 8;
			if( holdABLeft == 0 && dashCooldown == 0 && jumpLandsOk()
				&& (Rnd.chance(0.08) || (swp == null && gz < fighter.wz - 300) || stuckLedge
					|| (swp != null && swp.jump != 0)) ) {
				if( swp != null ) markPathJump(swp.cell);
				startClimbJump(inp, swp != null
					? (swp.jump != 0 ? swp.jump : (swp.cx > pfSrcCx ? 1 : (swp.cx < pfSrcCx ? -1 : 0)))
					: stoward);
			} else if( target != null || (mode == 3 && targetWeapon != null) || (mode == 4 && targetItem != null) ) {
				var vdy = swp != null ? (swp.cy - pfSrcCy) * 8 : goalY() - fighter.y;
				if( vdy < -5 ) { inp.up = true; stuckYDir = -1; }
				else if( vdy > 5 ) { inp.down = true; stuckYDir = 1; }
				else {
					if( stuckYDir == 0 ) stuckYDir = Rnd.n(2) == 0 ? -1 : 1;
					if( stuckYDir < 0 ) inp.up = true else inp.down = true;
				}
			}
			return;
		}
		navigate(inp);
		// 卡住检测 (§7.4-6 近似): 实际移动推杆持续 50 tick 且总位移 <3px = 被地形挡住 → 跳越障或纵向绕行
		if( walkedThisTick ) {
			if( walkTicks == 0 ) {
				walkAnchor = fighter.wx;
				walkAnchorY = fighter.wy;
			}
			walkTicks++;
			if( walkTicks >= 50 ) {
				var moved = Math.abs(fighter.wx - walkAnchor) + Math.abs(fighter.wy - walkAnchorY);
				walkAnchor = fighter.wx;
				walkAnchorY = fighter.wy;
				walkTicks = 0;
				if( moved < 300 ) { stuckTicks = 40; stuckYDir = 0; }
			}
		} else {
			walkTicks = 0;
		}
	}

	/** 对峙防御 (sub_4181B5 L19033-19047, 每 tick): AI 按住 C 的唯一来源。
	 *  条件全在自身 (a1+124=fighter+132=自身指针, 2026-10 勘正旧记"目标") — 自身无敌/持械/
	 *  (50%掷骰 && 自身非防御态)/自身未被威胁 → +136 清零; 否则 ++ 且 +145(C)=1。
	 *  敌蓄力 91 在 tick37..100 于同纵深线即算威胁 (320000 横距+免朝向)、>100 无条件,
	 *  162 全段同 — CPU 看到意念拳蓄力来不及打断 → 举盾 (sub_41BB24 L20069-20143)。 */
	function standoffTick(inp:PlayerInput) {
		if( fighter.invuln > 0 || fighter.holdWeapon
			|| (Rnd.chance(0.5) && fighter.actionId != Aids.GUARD)
			|| !threatNear(fighter) ) {
			guardCount = 0;
			return;
		}
		guardCount++;
		inp.cDown = true;
		if( guardCount == 1 ) inp.pressedC = true; // 按住首 tick 发沿 → 进入防御态
		if( guardCount >= 120 ) {
			// 打破僵局: 摇杆 X 每 tick 随机 (19046-19049), C 继续按住
			var r = Rnd.n(3) - 1;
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
				if( Rnd.chance(0.6) ) {
					// 走动靠近踩上倒地者上骑; 死区内停步, Δx=0 不默认朝左
					if( Math.abs(dx) >= 10 ) {
						if( toward > 0 ) inp.right = true else if( toward < 0 ) inp.left = true;
					}
					if( !inp.cDown && !carryingAlly && Rnd.chance(0.25) ) inp.pressedA = true;
				}
				return true;
			}
			return false;
		}
		if( t.holding != null && t.holding.team == fighter.team && Math.abs(dx) <= 128 && Math.abs(t.y - fighter.y) <= 44 ) {
			// 敌方正抓着己方队友 → A+B 冲刺跳攻解救
			if( holdABLeft == 0 && !carryingAlly ) {
				holdABLeft = 3;
				climbJumpHold = false;
				faceToward(toward);
				setJoystickToward(inp, toward);
			}
			return true;
		}
		// 队友被敌方持/骑 → 5%/tick 走近出拳解救
		for( f in fighter.battle.fighters ) {
			if( f == fighter || f.gone() || f.team != fighter.team ) continue;
			if( f.heldBy != null && f.heldBy.team != fighter.team && Rnd.chance(0.05) ) {
				var rdx = f.heldBy.x - fighter.x;
				if( rdx != 0 ) faceToward(rdx);
				setJoystickToward(inp, fighter.facing);
				if( !inp.cDown && !carryingAlly ) inp.pressedA = true;
				return true;
			}
		}
		return false;
	}

	/** 决策 (§7.4-2/3/4): 刷新目标/模式/攻击意图 — 摇杆在 navigate 逐 tick 落地 */
	function decide() {
		var prevTarget = target;
		var prevWeapon = targetWeapon;
		var prevItem = targetItem;
		var prevMode = mode;
		target = pickTarget();
		if( target != prevTarget ) pfLastDst = -1;
		var f = fighter;
		targetItem = null;
		// 已持械/持人/举人: 不进捡取意图 (保持 mode=0 使 skillLayer 正常运转)
		jumpPursuit = false;
		if( f.holdWeapon || f.holding != null || f.holdPartner != null ) {
			targetWeapon = null;
			mode = 0;
			if( prevMode != mode ) pfLastDst = -1;
			return;
		}
		// 模式 3: C L18977-18997 redecide 时 rand%100<+86 且非 Boss 才尝试捡
		if( rollWeaponIntent() ) {
			if( targetWeapon != prevWeapon || prevMode != 3 ) pfLastDst = -1;
			return;
		}
		targetWeapon = null;
		// 模式 4: 搜寻最近有效道具 (屏内+可着陆)
		if( f.battle != null && f.battle.items.length > 0 && Rnd.chance(pickupProb / 100.0)
			&& f.actionId != Aids.RUN ) {
			var it = findEligibleItem();
			if( it != null ) {
				targetItem = it;
				mode = 4;
				if( targetItem != prevItem || prevMode != 4 ) pfLastDst = -1;
				return;
			}
		}
		if( target == null ) { mode = 0; return; }
		// C L19010-19018: 普通追击 mode=0; 仅目标无敌或 20% 掷骰进入 mode=2 (犹豫/对峙 — 技能层停止)
		mode = (target.invuln > 0 || Rnd.chance(0.20)) ? 2 : 0;
		if( prevMode != mode ) pfLastDst = -1;
	}

	function rollWeaponIntent():Bool {
		var f = fighter;
		if( f.bossType != 0 || f.battle == null ) return false;
		if( Rnd.n(100) >= aggression ) return false;
		var w = weaponIntentValid(targetWeapon) ? targetWeapon : findEligibleWeapon();
		if( !shouldPreferWeapon(w) ) return false;
		targetWeapon = w;
		mode = 3;
		holdABLeft = 0;
		dashCooldown = 0;
		decideTimer = 150 + Rnd.n(300);
		return true;
	}

	function posValidForPickup(px:Float, py:Float):Bool {
		var b = fighter.battle;
		if( b == null ) return true;
		if( b.mode != 2 && b.stage != null && b.stage.stageW > 0 ) {
			if( px < b.cameraX + 8 || px > b.cameraX + 311 ) return false;
		}
		if( b.map != null && b.map.data != null ) {
			if( !cellLandable(Std.int(Math.floor(px / 8)), Std.int(Math.floor(py / 8))) ) return false;
		}
		return true;
	}

	function findEligibleItem():Null<{ x:Float, y:Float, z:Int, type:Int, age:Int }> {
		var f = fighter;
		if( f.battle == null || f.battle.items.length == 0 ) return null;
		var best:Null<{ x:Float, y:Float, z:Int, type:Int, age:Int }> = null;
		var bd = 1e9;
		for( it in f.battle.items ) {
			if( !posValidForPickup(it.x, it.y) ) continue;
			var d = Math.abs(it.x - f.x) + Math.abs(it.y - f.y) * 1.5;
			if( d < bd ) { bd = d; best = it; }
		}
		return best;
	}

	/** 躺地可用武器: type12 仅 0x85; 过滤屏外及不可着陆陷阱/坑格; 持械/持人不可选 */
	function findEligibleWeapon():Null<WeaponEnt> {
		var f = fighter;
		if( f.battle == null || f.holdWeapon || f.holding != null ) return null;
		var best:WeaponEnt = null;
		var bd = 1e9;
		for( w in f.battle.weapons ) {
			if( !w.active || w.state != WeaponEnt.LIE ) continue;
			if( w.wtype == 12 && !f.hasSkill(0x85) ) continue;
			if( !posValidForPickup(w.x / 100.0, w.y / 100.0) ) continue;
			var d = Math.abs(w.x - f.wx) + Math.abs(w.y - f.wy) * 1.5;
			if( d < bd ) { bd = d; best = w; }
		}
		return best;
	}

	/** AI 技能层 (C sub_420119 L21937-22700; 原版 CPU 主动技的主要入口)。
	 *  调用条件 = mode∉{2,6,7,8} (见 tickInner)。返回 true = 本 tick 输入已写, 跳过导航。
	 *  覆盖: 蓄力拳 0x14/0x15、落地取消 0x03/0x04/0x0C/0x0F/0x48、上下双击 0x22/0x23/0x27、
	 *  空中 0x07/0x25/0x26。原版不用的 0x08/0x09 与 0x24 不在此列。 */
	function skillLayer(inp:PlayerInput):Bool {
		var f = fighter;
		if( f.hp <= 0 || f.dead ) return false;
		// --- 蓄力拳维持/释放 (L22148-22172) ---
		if( f.actionId == Aids.AURA_PUNCH_CHARGE ) {
			chargeHold = 0;
			// tick<37 恒按住; ≥37 且正前 320px 同线有敌 → 松手打 162; 否则继续蓄到 113 自动释放
			if( f.animTick < 37 || !enemyAhead(320) ) inp.aDown = true;
			return true;
		}
		if( f.actionId == Aids.CHARGE_PUNCH_CHARGE ) {
			chargeHold = 0;
			if( f.chargeLevel >= 3 ) { inp.pressedC = true; inp.cDown = true; return true; } // +476==3 → C 存蓄
			if( f.chargeLevel > 0 && enemyAhead(32) ) return true;                          // 正前 32px → 松手
			inp.aDown = true;
			return true;
		}
		if( chargeHold > 0 ) {
			chargeHold--;
			inp.aDown = true;
			return true;
		}
		var groundIdle = !f.airborne && f.actionId >= Aids.IDLE && f.actionId <= Aids.WALK;
		// --- 蓄力拳起手 (L22146-22159): 地面空手 5%/tick → 直接给 A 20 tick 按住量 ---
		if( groundIdle && !f.holdWeapon && f.holding == null && f.heldBy == null && !inp.cDown ) {
			if( f.hasSkill(0x14) && f.actionId != Aids.AURA_PUNCH_RELEASE && Rnd.chance(0.05) ) {
				chargeHold = 20; inp.pressedA = true; inp.aDown = true; return true;
			}
			if( f.hasSkill(0x15) && f.actionId != Aids.CHARGE_PUNCH_RELEASE
				&& f.storedChargeLevel < 3 && Rnd.chance(0.05) ) {
				chargeHold = 20; inp.pressedA = true; inp.aDown = true; return true;
			}
		}
		// --- 落地硬直取消 (L22111-22131): AID13 animTick≥2, 20%/tick, 正前 128px 同线 ---
		if( f.actionId == Aids.HIT2 && f.animTick >= 2 && !f.holdWeapon && f.holding == null
			&& f.heldBy == null && Rnd.chance(0.20) && enemyAhead(128) ) {
			var hasA = f.hasSkill(0x04) || f.hasSkill(0x0F) || f.hasSkill(0x48); // 147/158/200
			var hasB = f.hasSkill(0x03) || f.hasSkill(0x0C) || f.hasSkill(0x48); // 146/155/200
			if( hasA || hasB ) {
				if( hasA && (!hasB || Rnd.chance(punchPref / 100.0)) ) { inp.pressedA = true; inp.aDown = true; }
				else { inp.pressedB = true; inp.bDown = true; }
				return true;
			}
		}
		// --- 上下双击技 (L22012-22211): C 写 AI+85 让纵向摇杆 0/±1 逐帧交替喂双击闩;
		// 复刻 CPU 不跑输入状态机, 直接等价置 dashDown/dashUp (Fighter 消费点同闩)。 ---
		if( groundIdle && !f.holdWeapon && f.holding == null && f.carriedBy == null && f.heldBy == null ) {
			if( f.hasSkill(0x23) && enemyAhead(32) && Rnd.chance(0.05) ) { inp.dashDown = true; return true; } // 177
			if( f.hasSkill(0x22) && anyLyingWeapon() && Rnd.chance(0.03) ) { inp.dashUp = true; return true; }  // 94
		}
		if( f.actionId == Aids.HIT_BEND && f.hasSkill(0x27) ) { inp.dashUp = true; return true; }                 // 96
		// --- 空中特技 (L22070-22105) ---
		if( f.airborne ) {
			if( f.actionId == Aids.DASH && f.hasSkill(7) && enemyAhead(32) ) { // 150 ハイスピンキック
				inp.down = true; inp.pressedDown = true; return true;
			}
			if( f.hasSkill(0x25) && enemyAhead(32) && Rnd.chance(0.05) ) {      // 179 じぶんぎょらい (下+A)
				inp.down = true; inp.pressedDown = true; inp.pressedA = true; inp.aDown = true; return true;
			}
			if( f.hasSkill(0x26) && !f.morphOn && Rnd.chance(0.05) ) {           // 95 へんしん (下+A+B)
				inp.down = true; inp.pressedDown = true;
				inp.pressedA = true; inp.aDown = true;
				inp.pressedB = true; inp.bDown = true;
				return true;
			}
		}
		return false;
	}

	/** C sub_4655EF: 正前 px 内、同纵深(≤5px)、同高(≤16px) 的有效目标。 */
	function enemyAhead(px:Float):Bool {
		var t = target;
		var f = fighter;
		if( t == null || t.gone() || t.hp <= 0 || f.facing == 0 ) return false;
		var dx = t.wx - f.wx;
		if( dx == 0 || (dx > 0) != (f.facing > 0) ) return false;
		return Math.abs(dx) <= px * 100
			&& Math.abs(t.wy - f.wy) <= 500
			&& Math.abs(t.wz - f.wz) <= 1600;
	}

	/** C sub_420CD4: 场上存在可用的躺地武器 (やまだのじゅつ起手门)。 */
	function anyLyingWeapon():Bool {
		if( fighter.battle == null ) return false;
		for( w in fighter.battle.weapons )
			if( w.active && w.state == WeaponEnt.LIE ) return true;
		return false;
	}

	/** 逐 tick 导航/攻击执行 (原版摇杆逐 tick 重写的等价) */
	function navigate(inp:PlayerInput) {
		var f = fighter;
		// 骑乘/抱持状态下 AI 决策 (KD.exe.c L19181-19189)
		if( f.actionId == Aids.STOMP_STAND ) {
			if( f.hasSkill(0x2A) || f.hasSkill(42) ) {
				inp.pressedB = true;
			} else {
				if( Rnd.chance(0.5) ) inp.pressedA = true;
				else inp.pressedB = true;
			}
			return;
		}
		if( f.actionId == Aids.HOLD_FRONT || f.actionId == Aids.HOLD_BACK || f.actionId == Aids.HOLD_CARRY ) {
			if( f.bossType == 2 || f.bossType == 3 ) {
				inp.pressedA = true;
			} else if( Rnd.chance(0.5) ) {
				inp.pressedA = true;
			} else {
				inp.pressedB = true;
			}
			return;
		}

		// 出招/受击/抓握中不发指令 (分派树在非常规态本就不消费)
		switch( f.actionId ) {
			case Aids.IDLE, Aids.IDLE_WINK, Aids.IDLE_LOOK, Aids.WALK, Aids.RUN, Aids.GUARD, Aids.GETUP:
			default: return;
		}

		// CPU 超必杀 (L10877-10908): 仅 BO2/3, ki≥100, 同线同高存活目标, 非防御/起身态
		if( (f.bossType == 2 || f.bossType == 3) && f.kiValue >= 100 && target != null && !target.gone()
			&& f.actionId != Aids.GUARD && f.actionId != Aids.GETUP ) {
			var sdx = target.x - f.x;
			if( Math.abs(sdx) < 48 && Math.abs(target.y - f.y) <= 16 && Math.abs(target.wz - f.wz) <= 1600
				&& Rnd.chance(0.10) ) {
				faceToward(sdx);
				var said = f.bossType == 2 ? Aids.BOSS_SUPER_B : Aids.BOSS_SUPER_D;
				f.setState(said);
				return;
			}
		}

		// 模式 3: 捡躺地武器 (sub_41FE85: ≤7 格/5 纵深/3 高 按 A)
		if( mode == 3 && targetWeapon != null ) {
			if( f.holdWeapon || f.holding != null || !shouldPreferWeapon(targetWeapon)
				|| !posValidForPickup(targetWeapon.x / 100.0, targetWeapon.y / 100.0) ) {
				targetWeapon = null;
				mode = 0;
			} else {
				navigatePickupWeapon(inp);
				return;
			}
		}

		// 模式 4: 拾取场上掉落强化道具 (sub_4223AF L23096-23102 导航至道具坐标，L18881-18893 拾取输入)
		if( mode == 4 && targetItem != null ) {
			if( f.battle == null || f.battle.items.indexOf(targetItem) < 0 || !posValidForPickup(targetItem.x, targetItem.y) ) {
				targetItem = null;
				mode = 0; // 道具已被吃、消失或出屏，恢复常规接近
			} else {
				var idx = targetItem.x - f.x;
				var idy = targetItem.y - f.y;
				var idist = Math.abs(idx);
				var itoward = idx > 0 ? 1 : (idx < 0 ? -1 : 0);
				// 寻路转向点 (同主接近): 道具被高墙/沟壑挡时沿出口位绕行;
				// 转向轴格粒度 — 转向点同列不写 X、同行不写 Y
				var wpi = pathStep(targetItem.x, targetItem.y);
				var axI = 0, ayI = 0;
				if( wpi != null ) {
					axI = wpi.cx > pfSrcCx ? 1 : (wpi.cx < pfSrcCx ? -1 : 0);
					ayI = wpi.cy > pfSrcCy ? 1 : (wpi.cy < pfSrcCy ? -1 : 0);
				} else {
					ayI = Math.abs(idy) > 4 ? (idy > 0 ? 1 : -1) : 0;
					axI = (Math.abs(idy) <= 5 || idist > 24) ? itoward : 0;
				}
				// 首步方向实测抬升超跳高天花板 → 封禁该边重寻路 (同主接近支)
				if( wpi != null && (axI != 0 || ayI != 0) && ledgeUnclimbable(axI, ayI) ) {
					pfBan.set((pfSrcCy * pfCols + pfSrcCx) * pfCols * pfRows + wpi.cell, pfTick + 240);
					wpi = pathStep(targetItem.x, targetItem.y);
					if( wpi != null ) {
						axI = wpi.cx > pfSrcCx ? 1 : (wpi.cx < pfSrcCx ? -1 : 0);
						ayI = wpi.cy > pfSrcCy ? 1 : (wpi.cy < pfSrcCy ? -1 : 0);
					}
				}
				if( axI != 0 ) faceToward(axI);
				if( ayI != 0 ) {
					if( ayI > 0 ) inp.down = true else inp.up = true;
				}
				// targetItem.z 为正像素高度, f.wz 为负百分像素
				var itemHigher = (-targetItem.z * 100) < f.wz - 300;
				var itemLedge = ledgeStepVec(axI * 8.0, ayI * 8.0, wpi != null ? Std.int(pfApex) : 32) >= 8
					|| hazardAheadVec(axI * 8.0, ayI * 8.0);
				if( wpi != null && wpi.jump != 0 && holdABLeft == 0 && dashCooldown == 0 && jumpLandsOk() ) {
					markPathJump(wpi.cell);
					startClimbJump(inp, wpi.jump);
					return;
				}
				if( (itemLedge || (wpi == null && itemHigher)) && (wpi != null || idist > 10) && holdABLeft == 0 && dashCooldown == 0 && jumpLandsOk() ) {
					if( wpi != null ) markPathJump(wpi.cell);
					startClimbJump(inp, axI); // 同列纵阶 → 纯纵跳
					return;
				}
				if( idist > 10 ) {
					setJoystickToward(inp, axI);
					var runRoomI = wpi != null ? Math.abs(wpi.cx - pfSrcCx) * 8 : idist;
					if( !itemHigher && runRoomI > 40 * mapFricA() / 50 && Rnd.chance(0.25) ) { inp.dashed = true; inp.dashLatched = true; dashLatchT = 10; }
				} else if( !itemHigher && !inp.cDown && !carryingAlly ) {
					// 到达道具处，输入拾取 (原版: 奔跑按C, 通常按A);
					// cDown 已被对峙防御写 → 不写 A, 否则 A+C 复合成抓投抢走防御
					if( f.actionId == Aids.RUN ) { inp.pressedC = true; inp.cDown = true; }
					else { inp.pressedA = true; inp.aDown = true; }
				}
				return;
			}
		}

		var t = target;
		if( t == null || t.actionId == Aids.DEAD_GONE ) return;
		// C L18945-18956: 自身无敌 / 目标在 {92,94,82} 时取消 mode=2 退避，切回 mode=0 主动冲上去压制/打断
		if( f.invuln > 0 || t.actionId == Aids.CHARGE_PUNCH_CHARGE
			|| t.actionId == Aids.YAMADA_FLASH || t.actionId == Aids.COMBINE_WAIT ) {
			if( mode == 2 ) mode = 0;
		}
		var dx = t.x - f.x;
		var dist = Math.abs(dx);
		var toward = dx > 0 ? 1 : (dx < 0 ? -1 : 0);
		var dy = t.y - f.y;
		// 寻路转向点 (C sub_42142F BFS + sub_4219B1 回溯): 直通被高墙/沟壑挡时沿出口位
		// 绕行 (斜坡走通/跳链跨沟) — 转向点取代直线, 不再对墙连跳
		var wp = pathStep(t.x, t.y);
		// 转向轴 (C L19151-19159: 有路径时摇杆差 = 转向点格 − 自身格 → 格粒度 sign:
		//  转向点同列不写 X、同行不写 Y — x 相近的移动目标不再 ±1px 换向微抖,
		//  行差必写 Y → 纵深收敛不再被水平首步饿死); 无路径回退旧死区语义
		var axX = 0, axY = 0;
		if( wp != null ) {
			axX = wp.cx > pfSrcCx ? 1 : (wp.cx < pfSrcCx ? -1 : 0);
			axY = wp.cy > pfSrcCy ? 1 : (wp.cy < pfSrcCy ? -1 : 0);
		} else {
			// 2.5D 纵向对齐 (C 19489-19506: |Δy|>500 = 5px 才写 +142; 无滞回)
			if( Math.abs(dy) > 5 ) axY = dy > 0 ? 1 : -1;
			if( shouldSteerX(dx, dy) ) axX = toward;
		}

		// 首步方向的实际抬升 > 跳高天花板 = 网格格心采样误判可达 (坡格地面高随采样点
		// 插值, 格心 36 可能实测 39) — 封禁该有向边让 BFS 绕行 (场景7 低跳力角色
		// 顶 39px 台面: 格心判可达但物理跳不上, 不封禁会永远推墙)
		if( wp != null && (axX != 0 || axY != 0) && ledgeUnclimbable(axX, axY) ) {
			pfBan.set((pfSrcCy * pfCols + pfSrcCx) * pfCols * pfRows + wp.cell, pfTick + 240);
			wp = pathStep(t.x, t.y); // 封禁后立即重寻路, 本 tick 即按绕行转向点推杆
			if( wp != null ) {
				axX = wp.cx > pfSrcCx ? 1 : (wp.cx < pfSrcCx ? -1 : 0);
				axY = wp.cy > pfSrcCy ? 1 : (wp.cy < pfSrcCy ? -1 : 0);
			}
		}
		if( axY != 0 ) {
			if( axY > 0 ) inp.down = true else inp.up = true;
		}
		// 踩体 69 入口要 v58>0; 贴身倒地 44/45 时按下来上骑
		if( (t.actionId == Aids.HELD_FRONT || t.actionId == Aids.HELD_SIDE)
			&& Math.abs(t.wx - f.wx) < 600 && Math.abs(t.wy - f.wy) <= 500 )
			inp.down = true;

		// 目标在高台上（wz 高度差 >= 3px / 300 刻度）：主动起跳登台
		var isTargetHigher = t.wz < f.wz - 300;
		// 台阶 8..maxRise 或前方危险地形 (rawTerrain 9/14/15 → damageFloorId≥4) 均触发跳
		// — 探针沿摇杆向量 (C: self+vel+4px×摇杆); 转向点同列时 x 探针分量为 0 → 纯纵向
		var atLedge = ledgeStepVec(axX * 8.0, axY * 8.0, wp != null ? Std.int(pfApex) : 32) >= 8
			|| hazardAheadVec(axX * 8.0, axY * 8.0);

		// 首步为跳链 → 满跳跨沟/登台 (C L19362-19378: 路径首边是跳链时 +147=2 满跳)
		// jumpLandsOk: 预测落点仍属坑/伤害线则本 tick 不起跳 (C sub_4244B5 前置,
		// 避免否决不白烧 60t 冷却 — 逐 tick 重估, 走到能跳过的位置才放)
		if( wp != null && wp.jump != 0 && holdABLeft == 0 && dashCooldown == 0 && jumpLandsOk() ) {
			markPathJump(wp.cell);
			startClimbJump(inp, wp.jump);
			return;
		}

		if( f.actionId == Aids.RUN ) {
			// C AI 闩触发 (L22132-22145): 奔跑中 0x36(10% 且前方索敌 sub_4655EF≈128px)
			//   / 0x19(10% 且 167 锚点 sub_457731) → +84=1 ≈ 置 dashLatched
			if( f.hasSkill(0x36) && Rnd.chance(0.10) && f.battle != null ) {
				var ne = f.battle.findNearestEnemy(f);
				if( ne != null && (ne.wx - f.wx) * (f.facing > 0 ? 1 : -1) > 0
					&& Math.abs(ne.wx - f.wx) <= 12800 && Math.abs(ne.wy - f.wy) <= 12800 ) {
					inp.dashLatched = true; dashLatchT = 10;
				}
			}
			if( f.hasSkill(0x19) && Rnd.chance(0.10) && f.battle != null
				&& f.battle.findDashGrabTarget(f) != null ) {
				inp.dashLatched = true; dashLatchT = 10;
			}
			// 奔跑中: 维持分支不吃方向 (11421-11437) — 冲过目标/贴身时急停或出冲刺技
			var runDir = f.velX > 0 ? 1 : -1;
			// passed 按目标直线判过头 — 仅无路径回退时生效; 有路径时绕行方向
			// 可与目标相反 (绕墙先背向), 过头判定交给转向点 wpassed
			var passed = wp == null && ((runDir > 0 && t.x < f.x) || (runDir < 0 && t.x > f.x));
			// 寻路转向点列按停止距离提前急停: 急停减速 decX=-velX/30 指数衰减 →
			// 停止距 ≈ |v|*30 centi = |v|*0.3 px (C "奔跑刹车距离参与判断"同思路 —
			// 到列才刹 245 速会滑过 ~9 格, 滑出可走区落坑 → 转向列两侧来回弹跳)
			var stopPx = Math.abs(f.velX) * 0.3;
			var wpassed = wp != null && ((runDir > 0 && wp.cx * 8 - f.x <= stopPx)
				|| (runDir < 0 && f.x - (wp.cx * 8 + 8) <= stopPx));
			var runLedge = ledgeStepVec(runDir * 8.0, 0, wp != null ? Std.int(pfApex) : 32) >= 8
				|| hazardAheadVec(runDir * 8.0, 0);
			// 冲向高处目标/前方高台时接近直接起跳 (寻路可达时仅按前方实台阶, 不限目标距)
			if( (runLedge || (wp == null && isTargetHigher)) && (wp != null || dist < 90)
				&& holdABLeft == 0 && dashCooldown == 0 && jumpLandsOk() ) {
				if( wp != null ) markPathJump(wp.cell);
				startClimbJump(inp, f.facing);
				return;
			}
			var runRate = 0.30 + (aggression > 0 ? Math.min(0.35, aggression / 200.0) : 0);
			if( dist < 30 && Math.abs(dy) <= 12 && Math.abs(t.wz - f.wz) <= 1600
				&& (t.wx - f.wx) * runDir > 0 && !inp.cDown && !carryingAlly && Rnd.chance(runRate) ) {
				if( Rnd.chance(punchPref / 100.0) ) inp.pressedA = true;
				else inp.pressedB = true;
			} else if( passed || wpassed || (dist < 10 && Math.abs(dy) <= 5) ) {
				// |Δy|>5 且未冲过: 松开 X 续跑 (11421), 不因贴 X 急停左右横跳
				setJoystickReverse(inp); // 反向摇杆 → 急停 11 (11415-11420); 禁止改 facing
			}
			return;
		}

		if( f.actionId == Aids.GUARD ) {
			// 对峙按 C 期间只走位 (A 沿会被管线解释为 A+C 抓投)
			if( dist > 26 ) setJoystickToward(inp, axX);
			return;
		}

		// 常规行走中接近高台目标/前方实台阶起跳登台 (C 19539-19563)
		// 寻路可达 (wp!=null): 前方台阶 ≤跳高天花板即跳, 不限目标距 — 路径需要登阶;
		// 无路径 (wp==null): 回退旧高台判定 (高差或近处台阶且目标 <120px)
		if( (atLedge || (wp == null && isTargetHigher)) && (wp != null || dist < 120) ) {
			if( holdABLeft == 0 && dashCooldown == 0 && jumpLandsOk() ) {
				if( wp != null ) markPathJump(wp.cell);
				startClimbJump(inp, axX); // axX=0=同列纵阶 → 纯纵跳不侧漂
				return;
			}
		}

		// D 键合体技邀请 (18964-18975): redecide 节拍掷骰 — C +132 到期整段重掷
		// (重置 150..449), 非逐 tick 10% (逐 tick 掷会 ~30-75× 过频 → "合体意图太强烈")
		if( combineCd <= 0 ) {
			combineCd = 150 + Rnd.n(300);
			if( canCombineInvite() && Rnd.n(100) < 10 ) {
				inp.pressedSelect = true;
				if( Rnd.chance(0.5) ) { inp.pressedA = true; inp.aDown = true; }
				else { inp.pressedB = true; inp.bDown = true; }
				if( dist >= 10 ) setJoystickToward(inp, axX);
				return;
			}
		}

		// 持械投武器掷骰 (21987-22009): 须前方 128px 同线有活敌; +88 投掷特技持有者也可在合适条件投出
		if( f.holdWeapon && !carryingAlly && !inp.cDown && enemyAhead(128) ) {
			if( !throwSkillArmed && Rnd.n(1000) <= weaponThrowPref ) {
				inp.pressedB = true;
				inp.bDown = true;
				return;
			} else if( throwSkillArmed && Rnd.chance(0.08) ) {
				inp.pressedB = true;
				inp.bDown = true;
				return;
			}
		}

		// 攻击执行 (§7.4-4); 距离阈值 ~20px = 拳框前伸 26.9px − 受击框半宽 8px (无角色推挤, 贴脸会穿框)
		if( dist > 128 || Math.abs(dy) > 44 ) {
			// 远距: 10%/tick 冲刺攻击 (相位 1=A+B 3 tick / 2=8 tick; C 19196-19209)
			if( holdABLeft == 0 && dashCooldown == 0 && !carryingAlly && Rnd.chance(0.10) && jumpLandsOk() ) {
				startDashAttack(inp, axX, Rnd.chance(0.5) ? 3 : 8);
			} else {
				setJoystickToward(inp, axX);
			}
			return;
		}
		if( dist > 20 ) {
			// 中距离: 接近为主 + 奔跑合成 (双击缓冲 dashed); 严禁高频起跳
			if( axX != 0 ) {
				faceToward(axX);
				setJoystickToward(inp, axX);
				var runRoom = wp != null ? Math.abs(wp.cx - pfSrcCx) * 8 : dist;
				if( runRoom > 40 * mapFricA() / 50 && Rnd.chance(0.25) ) {
					inp.dashed = true; // 奔跑接近
					inp.dashLatched = true; dashLatchT = 10; // +84 脉冲 → +416=255 松开窗保持
				} else if( dist <= 36 && Math.abs(dy) <= 10 && Math.abs(t.wz - f.wz) <= 1600
					&& !inp.cDown && !carryingAlly && Rnd.chance(0.15) ) {
					inp.pressedB = true; // 远踢试探 (出口可升级 144/181)
				}
			}
			return;
		}
		// 贴身 (≤20): |Δy|>5 先对齐纵深 (C 19400 此带不写 +141);
		if( Math.abs(dy) > 5 ) {
			if( axX != 0 ) {
				faceToward(axX);
				setJoystickToward(inp, axX);
			}
			return;
		}
		var r2 = Rnd.next() / 32768.0;
		var meleeRate = 50 + (aggression > 0 ? Std.int(Math.min(40, aggression / 2)) : 0);
		var dzOk = Math.abs(t.wz - f.wz) <= (f.bossType == 1 ? 4000 : 1200);
		if( dist < 10 ) {
			if( dist >= 4 ) {
				faceToward(toward);
				deadSign = 0; deadSignTicks = 0;
			} else {
				if( toward != 0 && toward == deadSign ) deadSignTicks++;
				else { deadSign = toward; deadSignTicks = toward != 0 ? 1 : 0; }
				if( deadSignTicks >= 2 ) faceToward(deadSign);
				if( f.battle == null || f.battle.mode != 2 ) {
					if( deadSignTicks >= 2 && deadSign != 0 ) {
						if( deadSign > 0 ) inp.left = true else inp.right = true;
					} else if( toward == 0 ) {
						if( Rnd.chance(0.5) ) inp.left = true else inp.right = true;
					}
				}
			}
			if( dist >= 4 && !carryingAlly && !inp.cDown && canActiveGrab(t) ) {
				inp.pressedA = true;
				inp.aDown = true;
				inp.cDown = true;
				return;
			}
			if( dzOk && !inp.cDown && !carryingAlly && r2 * 100 < meleeRate ) {
				if( Rnd.chance(punchPref / 100.0) ) inp.pressedA = true;
				else inp.pressedB = true;
			}
			return;
		}
		// 走近抓投 A+C (19427-19429)
		if( dist >= 4 && dist < 16 && !carryingAlly && !inp.cDown && canActiveGrab(t) ) {
			setJoystickToward(inp, toward);
			inp.pressedA = true;
			inp.aDown = true;
			inp.cDown = true;
			return;
		}
		if( dzOk && !inp.cDown && !carryingAlly && r2 * 100 < meleeRate ) {
			if( toward != 0 ) faceToward(toward);
			if( Rnd.chance(punchPref / 100.0) ) inp.pressedA = true;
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
		// 寻路转向点 (同主接近): 武器被高墙/沟壑挡时沿出口位绕行; 首步跳链 → 满跳;
		// 转向轴格粒度 — 转向点同列不写 X、同行不写 Y
		var wpw = pathStep(w.x / 100, w.y / 100);
		var axW = 0, ayW = 0;
		if( wpw != null ) {
			axW = wpw.cx > pfSrcCx ? 1 : (wpw.cx < pfSrcCx ? -1 : 0);
			ayW = wpw.cy > pfSrcCy ? 1 : (wpw.cy < pfSrcCy ? -1 : 0);
		} else {
			ayW = Math.abs(wdy) > 400 ? (wdy > 0 ? 1 : -1) : 0;
			axW = pickupShouldSteerX(wdx, wdy) ? wtoward : 0;
		}
		// 首步方向实测抬升超跳高天花板 → 封禁该边重寻路 (同主接近支)
		if( wpw != null && (axW != 0 || ayW != 0) && ledgeUnclimbable(axW, ayW) ) {
			pfBan.set((pfSrcCy * pfCols + pfSrcCx) * pfCols * pfRows + wpw.cell, pfTick + 240);
			wpw = pathStep(w.x / 100, w.y / 100);
			if( wpw != null ) {
				axW = wpw.cx > pfSrcCx ? 1 : (wpw.cx < pfSrcCx ? -1 : 0);
				ayW = wpw.cy > pfSrcCy ? 1 : (wpw.cy < pfSrcCy ? -1 : 0);
			}
		}
		if( ayW != 0 ) {
			if( ayW > 0 ) inp.down = true else inp.up = true;
		}
		var inPickup = Math.abs(wdx) <= 800 && Math.abs(wdy) <= 500 && Math.abs(wdz) <= 600;
		var inApproach = Math.abs(wdx) <= 7 * 800 && Math.abs(wdy) <= 5 * 800 && Math.abs(wdz) <= 3 * 800;
		var steerXw = (wpw != null ? axW != 0 : pickupShouldSteerX(wdx, wdy)) && !inPickup;
		var weaponHigher = w.z < f.wz - 300;
		var atLedge = ledgeStepVec(axW * 8.0, ayW * 8.0, wpw != null ? Std.int(pfApex) : 32) >= 8
			|| hazardAheadVec(axW * 8.0, ayW * 8.0);
		if( wpw != null && wpw.jump != 0 && holdABLeft == 0 && dashCooldown == 0 && jumpLandsOk() ) {
			markPathJump(wpw.cell);
			startClimbJump(inp, wpw.jump);
			return;
		}
		// 高台武器: 先满跳登台, 不能在脚下按 A 对着墙壁出拳 (C 19539 前方高台 A+B)
		if( !inPickup && (atLedge || (wpw == null && weaponHigher)) && holdABLeft == 0 && dashCooldown == 0 && jumpLandsOk()
			&& (atLedge || Math.abs(wdx) <= 12000) ) {
			if( wpw != null ) markPathJump(wpw.cell);
			var jdir = axW; // 同列纵阶 → toward=0 纯纵跳
			if( f.actionId == Aids.RUN ) jdir = f.facing;
			startClimbJump(inp, jdir);
			return;
		}
		if( f.actionId == Aids.RUN ) {
			var runDir = f.velX > 0 ? 1 : (f.velX < 0 ? -1 : f.facing);
			var passed = wpw == null && ((runDir > 0 && wdx < 0) || (runDir < 0 && wdx > 0));
			// 寻路转向点列按停止距离提前急停 (同主分支 — |v|*0.3px 内即刹, 过冲弹跳根修)
			var stopPxW = Math.abs(f.velX) * 0.3;
			var wpassed = wpw != null && ((runDir > 0 && wpw.cx * 8 - f.x <= stopPxW)
				|| (runDir < 0 && f.x - (wpw.cx * 8 + 8) <= stopPxW));
			if( passed || wpassed || inPickup || !steerXw ) setJoystickReverse(inp);
			else setJoystickToward(inp, axW);
			if( inApproach && !weaponHigher ) { inp.cDown = true; inp.pressedC = true; }
			return;
		}
		// 拾取键臂只在拾取窗内按 (CPU aDown 电平 → tryPickup L3094): C +153 在道具处
		// 单点写 — 接近段持续按住会喂满蓄力门 (aHoldTicks>=5 → 技0x14/0x15 误触发 91/92);
		// cDown 已被对峙防御写 → 不写 A, 否则 A+C 复合成抓投抢走防御
		if( !inp.cDown && !weaponHigher && inPickup ) {
			inp.aDown = true;
			inp.pressedA = true;
		}
		if( steerXw ) {
			faceToward(axW);
			setJoystickToward(inp, axW);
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
		if( mode == 4 && targetItem != null ) return -targetItem.z * 100;
		return target != null ? target.wz : fighter.wz;
	}

	/** MapData+15 全图摩擦极值 (C sub_47421B → sub_4181B5 追击步长/保距公式, L19447/19633/19699)。
	 *  加载期一次性 max(格 frictionA); 无地图/未填 → 50 普通地。 */
	function mapFricA():Int {
		var b = fighter.battle;
		var m = b != null ? b.map : null;
		var mf = m != null && m.data != null ? m.data.maxFricA : null;
		return mf != null && mf > 0 ? mf : 50;
	}

	/** 寻路网格构建 (C sub_424C9A +56 出口位 / sub_425617 +60 跳链)。
	 *  步升容差 = 跳高天花板 (vz=405+3*jmp/2, apex=vz*(vz/30)/2 → px); 下坡任意;
	 *  对角须两翼基本向均通 + 同台阶规则 (不削角)。地图改写 (editVersion) 后重建。 */
	function buildGrid():Bool {
		var b = fighter.battle;
		var map = b != null ? b.map : null;
		if( map == null || map.data == null ) { pfExit = null; pfMap = null; return false; }
		var curJmp = fighter.jmpVal();
		if( pfExit != null && pfMap == map && pfMapVer == map.editVersion && pfJmp == curJmp ) return true;
		pfMap = map; pfMapVer = map.editVersion; pfJmp = curJmp;
		pfBan = new haxe.ds.IntMap(); // 地形改写后旧封禁边可能已可走 — 清空
		pfSrcCx = -1; pfSrcCy = -1;
		pfPendHop = -1;
		pfLastDst = -1;
		var cols = map.data.widthInTiles, rows = map.data.heightInTiles;
		pfCols = cols; pfRows = rows;
		var n = cols * rows;
		pfExit = [for( i in 0...n ) 0];
		pfLink = [for( i in 0...n * 2 ) 0];
		pfCost = [for( i in 0...n ) 0];
		pfFrom = [for( i in 0...n ) 0];
		pfViaLink = [for( i in 0...n ) false];
		var vz = -fighter.jumpVz();
		var apex = vz * Std.int(vz / 30) / 200; // 跳高天花板 px (C v20)
		if( apex < 8 ) apex = 8;
		pfApex = apex;
		// 格中心地面高 px: -2e9=实心墙WALL(跳链阻断) / -1e9=坑或伤害线或机关格(不可走但跳链可飞跃)
		var h = [for( i in 0...n ) -1e9];
		for( cy in 0...rows ) for( cx in 0...cols ) {
			var g = map.groundPx(cx * 8 + 4, cy * 8 + 4);
			var cell = map.cellAt(cx, cy);
			if( g == kd.stage.StageMap.WALL ) h[cy * cols + cx] = -2e9;
			else if( g != kd.stage.StageMap.PIT
				&& (cell == null || (cell.damageFloorId == 0 && cell.terrainType != 7)) ) h[cy * cols + cx] = g;
		}
		// 大炮/落穴触发格 (etcData, sub_41D580): 踩上即被传送走 — 对寻路等效陷阱,
		// 标不可走让 BFS 绕行 (跳链仍可跨过); 否则 CPU 循环"进洞→弹出→再进洞"
		if( map.etcData != null && map.etcData.triggers != null ) {
			for( trig in map.etcData.triggers ) {
				for( dxc in 0...2 ) { // 判定带 = trig.tx 与 trig.tx+1 (v5==0||v5==-1)
					var hx = trig.tx + dxc;
					if( hx >= 0 && hx < cols && trig.ty >= 0 && trig.ty < rows )
						h[trig.ty * cols + hx] = -1e9;
				}
			}
		}
		for( cy in 0...rows ) for( cx in 0...cols ) {
			var i = cy * cols + cx, hc = h[i];
			if( hc <= -1e8 ) continue;
			var m = 0;
			if( cy > 0 && h[i - cols] > -1e8 && h[i - cols] - hc <= apex ) m |= 1;         // U
			if( cx + 1 < cols && h[i + 1] > -1e8 && h[i + 1] - hc <= apex ) m |= 2;        // R
			if( cy + 1 < rows && h[i + cols] > -1e8 && h[i + cols] - hc <= apex ) m |= 4;  // D
			if( cx > 0 && h[i - 1] > -1e8 && h[i - 1] - hc <= apex ) m |= 8;               // L
			if( (m & 3) == 3 && h[i - cols + 1] > -1e8 && h[i - cols + 1] - hc <= apex ) m |= 16;  // UR
			if( (m & 6) == 6 && h[i + cols + 1] > -1e8 && h[i + cols + 1] - hc <= apex ) m |= 32;  // DR
			if( (m & 12) == 12 && h[i + cols - 1] > -1e8 && h[i + cols - 1] - hc <= apex ) m |= 64; // DL
			if( (m & 9) == 9 && h[i - cols - 1] > -1e8 && h[i - cols - 1] - hc <= apex ) m |= 128; // UL
			pfExit[i] = m;
		}
		// 跳链 (+60): 基本向不通时, 从 s=1 起水平扫 ±8 格取 ±apex 内首个可走落点; 遇实心墙即断
		for( cy in 0...rows ) for( cx in 0...cols ) {
			var i = cy * cols + cx, hc = h[i];
			if( hc <= -1e8 ) continue;
			for( side in 0...2 ) {
				var dx = side == 0 ? -1 : 1;
				var ni = i + dx;
				var inRow = ni >= cy * cols && ni < cy * cols + cols;
				if( inRow && h[ni] > -1e8 && (pfExit[i] & (side == 0 ? 8 : 2)) != 0 ) continue;
				var found = 0;
				for( s in 1...9 ) {
					var nx = cx + dx * s;
					if( nx < 0 || nx >= cols ) break;
					var ch = h[cy * cols + nx];
					if( ch <= -1.5e9 ) break;            // 实心墙阻断跳链 (C sub_425617)
					if( ch <= -1e8 ) continue;           // 可跨坑/伤害地板/触发格
					if( ch - hc > apex ) break;          // 目标高于跳跃力
					if( s >= 2 ) { found = cy * cols + nx - i; break; }
				}
				pfLink[i * 2 + side] = found;
			}
		}
		return true;
	}

	/** 路径跳落点评估: 起跳→离地→落地仍未脱离原格邻域 (未达首步格) = 该有向边物理不可行
	 *  (跳弧校验 sub_4244B5 未接的补偿) — 封禁 src→hop ~240 tick, BFS 改走绕行/不可达回退。 */
	function evalPendingJump() {
		if( pfPendHop < 0 || pfCols <= 0 ) return;
		if( fighter.airborne ) { pfPendAir = true; return; }
		if( !pfPendAir ) { if( ++pfPendAge > 40 ) pfPendHop = -1; return; }
		var fx = Std.int(fighter.wx / 800), fy = Std.int(fighter.wy / 800);
		var fromX = pfPendFrom % pfCols, fromY = Std.int(pfPendFrom / pfCols);
		var reached = fx == pfPendHop % pfCols && fy == Std.int(pfPendHop / pfCols);
		// 未达首步格: 落回原格邻域 (没跳起来) 或落在不可走格 (跳短了落进坑/伤害线)
		// 都视为该有向边物理不可行 → 封禁
		if( !reached && ((Math.abs(fx - fromX) <= 1 && Math.abs(fy - fromY) <= 1) || !cellLandable(fx, fy)) )
			pfBan.set(pfPendFrom * pfCols * pfRows + pfPendHop, pfTick + 240);
		pfPendHop = -1;
	}

	/** 路径驱动起跳登记 (跳链/台阶跳): 记录起跳格与应达首步格, 供 evalPendingJump 判失败 */
	inline function markPathJump(hopCell:Int) {
		if( fighter.airborne ) return; // 空中再触发不覆盖起跳格
		var cx = Std.int(fighter.wx / 800), cy = Std.int(fighter.wy / 800);
		if( cx < 0 ) cx = 0 else if( cx >= pfCols ) cx = pfCols - 1;
		if( cy < 0 ) cy = 0 else if( cy >= pfRows ) cy = pfRows - 1;
		pfPendFrom = cy * pfCols + cx;
		pfPendHop = hopCell;
		pfPendAir = false;
		pfPendAge = 0;
	}

	/** BFS 转向点 (C sub_42142F 填 +52 代价 / sub_4219B1 回溯):
	 *  返回 {x,y,cx,cy,jump,cell} = 转向点格中心世界 px + 转向点格 + 首步跳链方向
	 *  (0 非跳链 / ±1) + 首步格索引。转向点 = 距自身最近的首拐点 (直线路径即目标格);
	 *  相机外格 (斗士被钳 [camX+8,camX+311]) 与跳失败封禁边不参与扩展;
	 *  目标不可达/同格/无图/链断 → null (回退直线行为)。 */
	function pathStep(gxPx:Float, gyPx:Float):{x:Float, y:Float, cx:Int, cy:Int, jump:Int, cell:Int} {
		if( !buildGrid() ) return null;
		var cols = pfCols, rows = pfRows, n = cols * rows;
		var b = fighter.battle;
		// 相机掩蔽: 斗士被钳在 [cameraX+8, cameraX+311] (生存 mode2 CPU 屏外入场不钳, C mode3) —
		// 相机外格 BFS 不扩展, 防止寻路把斗士顶在隐形镜头缘上
		var camMask = b != null && b.mode != 2 && b.stage != null && b.stage.stageW > 0;
		var camC0 = 0, camC1 = cols - 1;
		if( camMask ) {
			camC0 = Std.int((b.cameraX + 8 - 4 + 7) / 8);
			camC1 = Std.int((b.cameraX + 311 - 4) / 8);
		}
		var scx = Std.int(fighter.wx / 800), scy = Std.int(fighter.wy / 800);
		if( scx < 0 ) scx = 0 else if( scx >= cols ) scx = cols - 1;
		if( scy < 0 ) scy = 0 else if( scy >= rows ) scy = rows - 1;
		// 格界滞回: 跨入新格 <2px 仍按旧格 — 边界两侧首步格不抖动
		if( pfSrcCx >= 0 ) {
			var rx = fighter.wx / 100, ry = fighter.wy / 100;
			if( scx != pfSrcCx && (scx - pfSrcCx == 1 || scx - pfSrcCx == -1) ) {
				var bx = scx > pfSrcCx ? scx * 8 : (scx + 1) * 8;
				if( Math.abs(rx - bx) < 2 ) scx = pfSrcCx;
			}
			if( scy != pfSrcCy && (scy - pfSrcCy == 1 || scy - pfSrcCy == -1) ) {
				var by = scy > pfSrcCy ? scy * 8 : (scy + 1) * 8;
				if( Math.abs(ry - by) < 2 ) scy = pfSrcCy;
			}
		}
		pfSrcCx = scx; pfSrcCy = scy;
		var gcx = Std.int(gxPx / 8), gcy = Std.int(gyPx / 8);
		if( gcx < 0 ) gcx = 0 else if( gcx >= cols ) gcx = cols - 1;
		if( gcy < 0 ) gcy = 0 else if( gcy >= rows ) gcy = rows - 1;
		var src = scy * cols + scx, dst = gcy * cols + gcx;
		if( src == dst ) return null;
		for( i in 0...n ) { pfCost[i] = 0; pfViaLink[i] = false; }
		pfCost[src] = 1;
		var q = [src];
		var head = 0;
		while( head < q.length ) {
			var c = q[head++];
			if( c == dst ) break;
			var cc = pfCost[c], m = pfExit[c];
			// 邻格入队条件: 未达 + 相机内列 + 未封禁
			var push = function(nb:Int, link:Bool) {
				if( pfCost[nb] != 0 ) return;
				var ncol = nb % cols;
				if( ncol < camC0 || ncol > camC1 ) return;
				var unban = pfBan.get(c * n + nb);
				if( unban != null && unban > pfTick ) return;
				pfCost[nb] = cc + 1; pfFrom[nb] = c; pfViaLink[nb] = link; q.push(nb);
			};
			if( (m & 1) != 0 ) push(c - cols, false);
			if( (m & 2) != 0 ) push(c + 1, false);
			if( (m & 4) != 0 ) push(c + cols, false);
			if( (m & 8) != 0 ) push(c - 1, false);
			if( (m & 16) != 0 ) push(c - cols + 1, false);
			if( (m & 32) != 0 ) push(c + cols + 1, false);
			if( (m & 64) != 0 ) push(c + cols - 1, false);
			if( (m & 128) != 0 ) push(c - cols - 1, false);
			var l0 = pfLink[c * 2], l1 = pfLink[c * 2 + 1];
			if( l0 != 0 ) push(c + l0, true);
			if( l1 != 0 ) push(c + l1, true);
		}
		if( pfCost[dst] == 0 ) {
			// C 不可达语义: 回溯从目标格起步, 未达格 cost=0 → 不产出新路径,
			// +36/+40 转向点寄存器保留上次值 — 复刻等价为改朝"上次成功目标格"重走
			// (该格仍在相机内可达), 避免目标出相机掩蔽窗时退回直线推杆把斗士顶死屏缘。
			if( pfLastDst >= 0 && pfLastDst != src && pfCost[pfLastDst] != 0 ) dst = pfLastDst;
			else return null;
		}
		// C sub_4219B1 回溯: 目标格沿 cost-1 递减走回源格。每步候选 = 8 邻格 (反向
		// 出口位须通) + 跳链来源格, 取 |候选-目标|+|候选-自身| 最小者, 同分按 k 序
		// (0:L 1:R 2:TL 3:TR 5:BL 6:BR 7:T 8:B, 跳链在后); 方向变化/跳链处记转向点
		// (+36/+40, 覆盖语义) → 终值 = 距自身最近的首拐点 (直线路径 = 目标格)。
		// 与我队列 BFS 的 pfFrom 首邻格不同 — C 回溯同分偏向对角, x 相近 y 有差的
		// 移动目标不再得到水平首步 (不再只推 x 不走 y 的左右微抖)
		var dcx = dst % cols, dcy = Std.int(dst / cols); // 回溯起点 (可能被 pfLastDst 接管)
		var cx = dcx, cy = dcy, cost = pfCost[dst];
		var tpCx = dcx, tpCy = dcy;
		var hop = dst, hopLink = 0;
		var lastDir = -1, guard = 0;
		while( (cx != scx || cy != scy) && cost > 1 && guard++ < 512 ) {
			var cur = cy * cols + cx;
			var bk = -1, bs = 0x7FFFFFFF, bx = 0, by = 0, bl = 0;
			for( k in 0...9 ) {
				if( k == 4 ) continue;
				var dxk = (k == 1 || k == 3 || k == 6) ? 1 : ((k == 0 || k == 2 || k == 5) ? -1 : 0);
				var dyk = (k == 5 || k == 6 || k == 8) ? 1 : ((k == 2 || k == 3 || k == 7) ? -1 : 0);
				var nx = cx + dxk, ny = cy + dyk;
				if( nx < 0 || ny < 0 || nx >= cols || ny >= rows ) continue;
				var nc = ny * cols + nx;
				if( pfCost[nc] != cost - 1 ) continue;
				// 候选→当前方向的出口位须通 (C v46[k] 反向位映射: L→R, R→L, TL→BR...)
				var back = switch( k ) {
					case 0: 2; case 1: 8; case 2: 32; case 3: 64;
					case 5: 16; case 6: 128; case 7: 4; default: 1;
				};
				if( (pfExit[nc] & back) == 0 ) continue;
				// 封禁边在 trace 同样无效 (填充时已跳过, 回溯不复活)
				var unban = pfBan.get(nc * n + cur);
				if( unban != null && unban > pfTick ) continue;
				var s = Std.int(Math.abs(nx - dcx) + Math.abs(ny - dcy) + Math.abs(nx - scx) + Math.abs(ny - scy));
				if( bk < 0 || s < bs ) { bk = k; bs = s; bx = nx; by = ny; bl = 0; }
			}
			// 跳链候选: 当前格若经跳链入队, 起跳格 (pfFrom) 即 cost-1 前驱 (C 读 +60)
			if( pfViaLink[cur] ) {
				var nc = pfFrom[cur];
				if( pfCost[nc] == cost - 1 ) {
					var unban = pfBan.get(nc * n + cur);
					if( unban == null || unban <= pfTick ) {
						var nx = nc % cols, ny = Std.int(nc / cols);
						var s = Std.int(Math.abs(nx - dcx) + Math.abs(ny - dcy) + Math.abs(nx - scx) + Math.abs(ny - scy));
						if( bk < 0 || s < bs ) { bk = 9; bs = s; bx = nx; by = ny; bl = cur - nc; }
					}
				}
			}
			if( bk < 0 ) break;
			if( bk != lastDir || bk >= 9 ) { tpCx = cx; tpCy = cy; lastDir = bk; }
			hop = cur; hopLink = bl; // 覆盖语义 → 循环末次 = 源邻格 = 前向首步
			cx = bx; cy = by; cost--;
		}
		if( cx != scx || cy != scy ) return null; // 链断: 回溯未达源格 (封禁/边界) 按不可达
		pfLastDst = dst; // 成功回溯 → 转向点"寄存器"刷新 (下次不可达时沿此格重走)
		return {
			x: tpCx * 8 + 4, y: tpCy * 8 + 4, cx: tpCx, cy: tpCy,
			jump: hopLink != 0 ? (hopLink > 0 ? 1 : -1) : 0, cell: hop
		};
	}

	/** 前方地面相对本格的抬升 (px). C 19539-19563: 探测自身+速度+4px×摇杆,
	 *  v122=selfZ−地面z 落在 800..3200 则满跳; 无速度时查 4px 与下一格 8px. WALL/PIT 不计. */
	inline function ledgeStepPx(toward:Int):Int {
		return ledgeStepVec(toward * 8.0, 0);
	}

	/** 摇杆方向实测抬升超过跳高天花板 = 该方向物理不可爬 (供有向边封禁判定) */
	inline function ledgeUnclimbable(axX:Int, axY:Int):Bool {
		return ledgeStepVec(axX * 8.0, axY * 8.0, 0x40000000) > pfApex;
	}

	/** 摇杆向量方向的地面抬升 (px): 探测 (self + 4/8px × 摇杆向量) 落点地面 —
	 *  对角/纯纵向上台阶也命中 (C 探针取摇杆二维向量, 非仅水平)。8..maxRise → 满跳
	 *  (无路径上限 32px; 有路径按跳高天花板 pfApex — 大台阶也是可达边)。 */
	function ledgeStepVec(sdx:Float, sdy:Float, maxRise:Int = 32):Int {
		var b = fighter.battle;
		if( b == null || b.map == null ) return 0;
		var vx = sdx > 0 ? 1 : (sdx < 0 ? -1 : 0);
		var vy = sdy > 0 ? 1 : (sdy < 0 ? -1 : 0);
		if( vx == 0 && vy == 0 ) return 0;
		var xPx = Std.int(fighter.wx / 100);
		var yPx = Std.int(fighter.wy / 100);
		var gHere = b.map.groundPx(xPx, yPx);
		if( gHere == StageMap.WALL || gHere == StageMap.PIT ) return 0;
		var best = 0;
		for( step in [4, 8] ) {
			var gAhead = b.map.groundPx(xPx + vx * step, yPx + vy * step);
			if( gAhead == StageMap.WALL || gAhead == StageMap.PIT ) continue;
			var d = gAhead - gHere;
			if( d >= 8 && d <= maxRise && d > best ) best = d;
		}
		return best;
	}

	/** 摇杆向量方向的危险地形探测 (C 19559-19562: 探针格 rawTerrain 9/14/15 → A+B 满跳):
	 *  复刻格存派生值 — rawTerrain 9/14/15 经推导为 damageFloorId 4/5/6 (刺/熔岩等),
	 *  刺坑条前沿 4/8px 即触发, 不再走下坑才跳。 */
	function hazardAheadVec(sdx:Float, sdy:Float):Bool {
		var b = fighter.battle;
		if( b == null || b.map == null ) return false;
		var vx = sdx > 0 ? 1 : (sdx < 0 ? -1 : 0);
		var vy = sdy > 0 ? 1 : (sdy < 0 ? -1 : 0);
		if( vx == 0 && vy == 0 ) return false;
		var xPx = Std.int(fighter.wx / 100), yPx = Std.int(fighter.wy / 100);
		for( step in [4, 8] ) {
			var cell = b.map.cellOf(xPx + vx * step, yPx + vy * step);
			if( cell != null && cell.damageFloorId >= 4 ) return true;
		}
		return false;
	}

	/** sub_4773CC 可着陆判据: 地面!=1020(WALL/OOB) && 伤害线==0 && terrain!=7(坑) */
	function cellLandable(cx:Int, cy:Int):Bool {
		var b = fighter.battle;
		if( b == null || b.map == null || b.map.data == null ) return true;
		var cols = b.map.data.widthInTiles, rows = b.map.data.heightInTiles;
		if( cx < 0 ) cx = 0; if( cx >= cols ) cx = cols - 1;
		if( cy < 0 ) cy = 0; if( cy >= rows ) cy = rows - 1;
		var cell = b.map.cellAt(cx, cy);
		if( cell == null ) return false;
		if( b.map.groundPx(cx * 8, cy * 8) == kd.stage.StageMap.WALL ) return false;
		if( cell.damageFloorId != 0 ) return false;
		if( cell.terrainType == 7 ) return false;
		// 大炮/落穴触发格不可着陆 (buildGrid 同样标不可走 — 冲刺落点预测进触发格须否决,
		// 否则 CPU 反复"冲刺进炮口→被弹出→再冲刺"循环)
		if( b.map.etcData != null && b.map.etcData.triggers != null ) {
			for( trig in b.map.etcData.triggers )
				if( cy == trig.ty && (cx == trig.tx || cx == trig.tx + 1) ) return false;
		}
		return true;
	}

	/** sub_4244B5 落点校验: A+B 起跳前预测落点格 (pos + vel×airTicks×1.2, airTicks=vz0/15),
	 *  不可着陆 (墙/OOB/伤害线/坑) → false。C 据此当 tick 清 +143/+144 取消起跳 —
	 *  远距冲刺/路径跳链在落点仍属坑内时不起跳, 走到能跳过的位置才放行。 */
	function jumpLandsOk():Bool {
		var b = fighter.battle;
		if( b == null || b.map == null || b.map.data == null ) return true;
		var airTicks = Std.int(-fighter.jumpVz() / 15);
		if( airTicks < 1 ) airTicks = 1;
		var lx = fighter.wx + Std.int(fighter.velX * airTicks * 1.2);
		var ly = fighter.wy + Std.int(fighter.velY * airTicks * 1.2);
		return cellLandable(Std.int(Math.floor(lx / 800)), Std.int(Math.floor(ly / 800)));
	}

	function startClimbJump(inp:PlayerInput, toward:Int) {
		holdABLeft = 7;
		climbJumpHold = true;
		dashCooldown = 60;
		faceToward(toward);
		inp.pressedA = inp.pressedB = true;
		inp.aDown = inp.bDown = true;
		// 寻路/跳链起跳直接按目标方向推杆 (不经 pitAhead 反向, 否则坑边起跳向反方向跌落)
		if( toward > 0 ) inp.right = true else if( toward < 0 ) inp.left = true;
	}

	function startDashAttack(inp:PlayerInput, toward:Int, hold:Int) {
		// 本 tick 已写出 A+B, 余下 hold-1 由 tick() 维持段消费 (相位 1=3 / 2=8 含发动帧)
		holdABLeft = hold > 1 ? hold - 1 : hold;
		climbJumpHold = false;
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
		walkedThisTick = true;
	}

	/** 奔跑中反向摇杆 → 急停 AID11; 不改 +424 (C 11415-11420) */
	inline function setJoystickReverse(inp:PlayerInput) {
		if( fighter.facing > 0 ) inp.left = true else inp.right = true;
	}

	/** sub_41BB24 (L20069-20143): 判 t 是否被敌方攻击威胁 — 攻击者循环跳过 t 己槽/同队;
	 *  门 = 敌 +257!=2(收招) 且 (AID≥123 ‖ 91/162); 91 tick>100 恒真/tick<37 跳过,
	 *  91@37..100 与 162 走 v16=320000 全横距+免朝向仅纵深门; 其余 |Δx|<3200+面朝 t。 */
	function threatNear(t:Fighter):Bool {
		for( f in fighter.battle.fighters ) {
			if( f == t || f.gone() || f.team == t.team ) continue;
			var aid = f.actionId;
			if( aid == 91 || aid == 162 ) {
				if( aid == 91 ) {
					if( f.animTick > 100 ) return true;
					if( f.animTick < 37 ) continue;
				} else if( f.type == 1 && f.chargeLevel >= 3 && f.animTick >= 10 ) continue;
				// 162 满蓄 TY1 支 tick≥10 写 +257=2 (L30502) → 收招不算威胁
				// 蓄力中后段/释放: 横向全图 (v16=320000), 仅余纵深门, 不查面朝
				if( Math.abs(t.y - f.y) < f.attackDepth ) return true;
				continue;
			}
			if( aid < Aids.ATK_BASE ) continue;
			if( f.attackBox() == null ) continue; // +257==2 收招/无攻击框不算威胁 (复刻以无框近似 +257 未建模)
			var dx = t.x - f.x;
			if( Math.abs(dx) >= 32 ) continue;
			if( dx != 0 && (dx > 0 ? 1 : -1) != f.facing ) continue;
			if( Math.abs(t.y - f.y) >= f.attackDepth ) continue; // 100×(+250) 纵深门
			return true;
		}
		for( w in fighter.battle.weapons ) {
			// sub_494209 (72310-72318): 槽有效 && state∈{2飞,7打飞,8爆} && +168 可命中
			if( !w.active || (w.state != WeaponEnt.FLY && w.state != WeaponEnt.KNOCK && w.state != WeaponEnt.BOOM)
				|| !w.hitOk ) continue;
			if( w.thrower == t || w.holder == t ) continue; // unknown_libname_8(+56 持有者) != 目标
			if( Math.abs(t.wy - w.y) >= 100 * w.kType ) continue; // 纵深 = 100×武器+195
			if( Math.abs(t.wx - w.x) >= 3200 || Math.abs(t.wz - w.z) >= 3200 ) continue;
			return true;
		}
		return false;
	}

	/** sub_46622B 接受邀请: mode 6=举起 / 7=抱住, 计时 600 */
	public function setCombineInvite(leader:Fighter, kind:Int) {
		combineFocus = leader;
		combineKind = kind;
		combineTimer = 600;
		jumpPursuit = false;
		mode = kind == 1 ? 6 : 7;
	}

	/** 发起者自己: Select+A → mode 8 等待骑乘; Select+B → mode 7 对走 82 */
	public function setCombineIssuer(partner:Fighter, kind:Int) {
		combineFocus = partner;
		combineKind = kind;
		combineTimer = 600;
		jumpPursuit = false;
		mode = kind == 1 ? 8 : 7;
	}

	public function clearCombineInvite() {
		combineFocus = null;
		combineTimer = 0;
		combineKind = 0;
		combineBackoff = false;
		if( mode == 6 || mode == 7 || mode == 8 ) mode = 0;
	}

	/** 合体邀请前置门 (18964-18972): BossType2/3 不邀请; byte_4B99C8(=comboMove/mode2/4 禁);
	 *  sub_4666C5>0 须 ≥1 存活同队 CPU 同伴; 空手/未举人/未被举/未持人。 */
	function canCombineInvite():Bool {
		var f = fighter;
		if( f.bossType == 2 || f.bossType == 3 ) return false;
		if( f.battle != null ? (!f.battle.comboMove || f.battle.mode == 2 || f.battle.mode == 4)
			: !kd.core.Config.comboMove ) return false;
		if( f.holdWeapon || f.holdPartner != null || f.carriedBy != null || f.holding != null ) return false;
		if( f.battle == null ) return false;
		for( t in f.battle.fighters )
			if( t != f && t.team == f.team && !t.gone() && t.brain != null ) return true;
		return false;
	}

	/** 忙碌拒绝: 持械/+288/+292/+304/AID∈{82,84,85,94} (sub_46622B L51580) */
	public function isCombineBusy():Bool {
		var a = fighter.actionId;
		return fighter.holdWeapon || fighter.holdPartner != null || fighter.carriedBy != null
			|| fighter.holding != null
			|| a == Aids.COMBINE_WAIT || a == Aids.COMBINE_FLY || a == Aids.COMBINE_ATTACK || a == 94;
	}

	/** mode 6 走近发起者上头顶; mode 7 走进 8..16px 抱住窗; mode 8 原地等骑乘 (带寻路与登台) */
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
			// 举起: 走近发起者, 近距挂 +292 头顶 (复用 sub_417780)
			if( adx <= 1600 && Math.abs(dy) <= 500 && Math.abs(dz) <= 800 && !f.airborne && !t.airborne ) {
				if( f.battle != null ) f.battle.startCombineLift(t, f);
				return;
			}
			// C L19324-19359 mode6 专属: 落点预测 (self + vel×airTicks) 距邀请者 <4px/≤5px
			// → +147=2 满跳接近 (跳上肩); 近距清杆防漂移
			if( !f.airborne && !f.isDown() ) {
				var airT = Std.int(-f.jumpVz() / 15) - 7;
				var lx = f.wx + f.velX * airT;
				var ly = f.wy + f.velY * airT;
				if( Math.abs(lx - t.wx) < 400 && Math.abs(ly - t.wy) <= 500 && jumpLandsOk() ) {
					if( adx < 400 ) { inp.left = inp.right = false; }
					if( Math.abs(dy) < 500 ) { inp.up = inp.down = false; }
					inp.pressedA = inp.pressedB = inp.aDown = inp.bDown = true;
					return;
				}
			}
		}

		if( mode == 8 ) {
			if( t.carriedBy == f || f.holdPartner == t ) {
				clearCombineInvite();
				return;
			}
		}

		if( mode == 7 ) {
			if( adx >= 1100 ) combineBackoff = false;
			if( adx <= 750 ) combineBackoff = true;
			if( combineBackoff ) {
				var away = toward != 0 ? -toward : -f.facing;
				faceToward(away);
				setJoystickToward(inp, away);
				if( Math.abs(dy) > 500 ) {
					if( dy > 0 ) inp.down = true else inp.up = true;
				}
				return;
			}
		}

		// 远距/高差走位接入 BFS 寻路与登阶
		var wpc = pathStep(t.x, t.y);
		var axC = wpc != null ? (wpc.cx > pfSrcCx ? 1 : (wpc.cx < pfSrcCx ? -1 : 0)) : toward;
		var ayC = wpc != null ? (wpc.cy > pfSrcCy ? 1 : (wpc.cy < pfSrcCy ? -1 : 0)) : (Math.abs(dy) > 500 ? (dy > 0 ? 1 : -1) : 0);
		if( wpc != null && wpc.jump != 0 && holdABLeft == 0 && dashCooldown == 0 && jumpLandsOk() ) {
			markPathJump(wpc.cell);
			startClimbJump(inp, wpc.jump);
			return;
		}
		var combineLedge = ledgeStepVec(axC * 8.0, ayC * 8.0, wpc != null ? Std.int(pfApex) : 32) >= 8
			|| hazardAheadVec(axC * 8.0, ayC * 8.0);
		if( (combineLedge || (wpc == null && t.wz < f.wz - 300)) && holdABLeft == 0 && dashCooldown == 0 && jumpLandsOk() ) {
			if( wpc != null ) markPathJump(wpc.cell);
			startClimbJump(inp, axC);
			return;
		}
		var needX = (mode != 6 || adx > 1600 || wpc != null) && axC != 0;
		if( needX ) {
			faceToward(axC);
			setJoystickToward(inp, axC);
		}
		if( ayC != 0 ) {
			if( ayC > 0 ) inp.down = true else inp.up = true;
		}
	}

	/** sub_41B465 (L19826-19871): 随机挑非己队组 → 组内随机成员 — C 无最近索敌;
	 *  有效性 = 槽位存在且 +428!=80 (78/79 尸身仍可选 — AI 会走近抬尸);
	 *  己队组无条件跳过 (与友好火力开关无关 — FF 只影响命中判定, 不影响索敌)。 */
	function pickTarget():Null<Fighter> {
		var f = fighter;
		if( f.battle == null ) return null;
		var groups = new Map<Int, Array<Fighter>>();
		var keys = new Array<Int>();
		for( t in f.battle.fighters ) {
			if( t == f || t.team == f.team || t.actionId == Aids.DEAD_GONE ) continue;
			var arr = groups.get(t.team);
			if( arr == null ) { arr = []; groups.set(t.team, arr); keys.push(t.team); }
			arr.push(t);
		}
		if( keys.length == 0 ) return null;
		var m = groups.get(keys[Rnd.n(keys.length)]);
		return m[Rnd.n(m.length)];
	}
}
