package kd.fighter;

import kd.core.PlayerInput;

/**
 * CPU 决策脑 — 5 档难度 (ちょやさ=1 .. ちょむず=5)。
 * 原版 sub_4181B5 每 tick 运行, 复刻分两层等价:
 * - 按钮语义 = 倒计时寄存器 (18753-18760: 摇杆每 tick 清零重写; 按钮写 1 = 按住 1 tick,
 *   持续按住须逐 tick 重写): 每 tick 清边沿/按住位, 由本 tick 持有者重写 → 攻击边沿只存活 1 tick。
 * - 对峙防御块 (19034-19049) 每 tick 求值: 目标无敌/持械/(目标非防御态时 50% 弃守掷骰)/
 *   无第三方威胁 任一成立 → 计数=0; 否则 ++计数 且按住 C (按住首 tick 发 pressedC 沿进防御态);
 *   计数≥120 → 摇杆 X 随机抖动打破僵局 (C 继续按住, 计数不封顶)。
 *   这是 AI 防御的唯一来源 — 原版不存在"目标没防御时随机举盾"的路径。
 * - 移动/攻击意图按决策节拍 (decideEvery) 写入, 摇杆在两次决策间保持 (原版逐 tick 导航的压缩近似)。
 */
class CpuBrain {

	public var diff:Int = 2;      // 1..5
	public var fighter:Fighter;
	var decideTimer = 0;
	var decideEvery = 16;
	var guardCount = 0;           // 对峙防御计数 (AI 块 +136)
	var target:Fighter = null;    // 焦点目标 (原版块 +124 稳定指针, 非逐 tick 重选)

	public function new(f:Fighter, diff:Int) {
		this.fighter = f;
		this.diff = diff;
	}

	public function tick() {
		var inp = fighter.input;
		if( inp == null ) return;
		// 按钮衰减 (18756-18760): 边沿/按住位每 tick 清零, 本 tick 由 standoff/decide 重写
		inp.pressedA = inp.pressedB = inp.pressedC = false;
		inp.aDown = inp.bDown = inp.cDown = false;
		standoffTick(inp);
		decideTimer--;
		if( decideTimer <= 0 ) {
			decideTimer = decideEvery + Std.int(Math.random() * 8) - (diff * 2);
			if( decideTimer < 4 ) decideTimer = 4;
			decide();
		}
	}

	/** 对峙防御 (sub_4181B5 19034-19049, 每 tick): AI 按住 C 的唯一来源 */
	function standoffTick(inp:PlayerInput) {
		if( target == null || target.dead ) target = nearestEnemy();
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
	 * sub_41BB24 (20040-20150): 焦点目标正被威胁 — 攻击态(AID≥123)第三方在 32px 内面朝目标,
	 * 或逃走跑 {91,162} (animTick<37 跳过, 之后全图有效)。原版另有飞近武器威胁项与
	 * +257 收招阶段排除, 复刻暂无飞行武器实体/命中阶段字段, 未接。
	 */
	function threatNear(t:Fighter):Bool {
		for( f in fighter.battle.fighters ) {
			if( f == t || f.dead || f.team == t.team ) continue;
			var aid = f.actionId;
			if( aid == 91 || aid == 162 ) {
				if( f.animTick > 36 ) return true;
				continue;
			}
			if( aid < Aids.ATK_BASE ) continue;
			var dx = t.x - f.x;
			if( Math.abs(dx) >= 32 ) continue;                        // |Δx|<3200 (1/100px)
			if( dx != 0 && (dx > 0 ? 1 : -1) != f.facing ) continue;  // 面朝目标 (+106 对 Δx 符号)
			if( Math.abs(t.y - f.y) > 16 ) continue;                  // 纵深容差 (原版 <100×(+250))
			return true;
		}
		return false;
	}

	function decide() {
		var inp = fighter.input;
		if( inp == null ) return;
		// 摇杆按决策节拍重算 (原版逐 tick 清零重写的压缩近似); 目标同节拍重选
		inp.left = inp.right = inp.up = inp.down = false;

		target = nearestEnemy();
		if( target == null ) return;

		var dx = target.x - fighter.x;
		var dist = Math.abs(dx);
		var toward = dx > 0 ? 1 : -1;
		// 2.5D: 纵向对齐目标 (高度差 >12px 时 ↑↓ 走位)
		var dy = target.y - fighter.y;
		if( Math.abs(dy) > 12 ) {
			if( dy > 0 ) inp.down = true; else inp.up = true;
		}

		switch( fighter.actionId ) {
			case Aids.IDLE, Aids.IDLE_WINK, Aids.IDLE_LOOK, Aids.WALK:
				// 待机/行走: 常规决策
				closeCombat(dist, toward, dy);
			case Aids.GRAB_MOUNT, Aids.THROW_HOLDON, Aids.HELD_AIR, Aids.HOLD_WAIT:
				// 抓握中/被抓: 无输入 (脚本驱动)
			case Aids.GETUP:
				// 起身中: 朝目标方向移动 (起身移动 49)
				if( toward > 0 ) inp.right = true; else inp.left = true;
			case Aids.HELD_FRONT, Aids.HELD_SIDE, Aids.HELD_BEHIND, Aids.HELD_SIDE2, Aids.HELD_GROUND:
				// 倒地/被抓: 无输入 (起身倒计时自动推进)
			case Aids.GUARD:
				// 对峙按住 C: 原版攻击节拍 (+140, 150..450 tick) 远慢于本复刻决策节拍,
				// 且 cDown 按住时任何 A 沿都会被管线解释为 A+C 抓投 → 这里只写走位不发攻击
				if( dist > 26 ) { if( toward > 0 ) inp.right = true; else inp.left = true; }
			default:
		}
	}

	/** 接近 / 中距离 / 贴身的统一决策 */
	function closeCombat(dist:Float, toward:Int, dy:Float) {
		var inp = fighter.input;
		var r = Math.random();
		if( dist > 70 ) {
			// 接近
			if( r < 0.9 ) {
				fighter.facing = toward;
				if( toward > 0 ) inp.right = true; else inp.left = true;
			}
		} else if( dist > 26 ) {
			// 中距离: 接近为主 (攻击判定只有 ~20px 射程)
			fighter.facing = toward;
			if( r < 0.8 ) {
				if( toward > 0 ) inp.right = true; else inp.left = true;
			} else if( r < 0.9 ) {
				inp.aDown = true; inp.pressedA = true; inp.bDown = true; // A+B 跳
			} else {
				inp.pressedB = true; // 偶尔远踢
			}
		} else {
			// 贴身 (<=26): 攻击窗口 (防御只来自对峙块, 不随机举盾)
			fighter.facing = toward;
			if( dist >= 4 && dist < 16 && Math.abs(dy) < 5 && Math.random() < 0.5 ) {
				// 走近抓投 A+C (19427-19429: 400≤|Δx|<1600, |Δy|<500 同高; 反击技/持械条件未接)
				if( toward > 0 ) inp.right = true; else inp.left = true;
				inp.aDown = true; inp.pressedA = true; inp.cDown = true; inp.pressedC = true;
			} else if( r < 0.5 ) {
				inp.pressedA = true; // 拳
			} else if( r < 0.7 ) {
				inp.pressedB = true; // 踢
			} else if( r < 0.9 ) {
				// 后撤
				if( toward > 0 ) inp.left = true; else inp.right = true;
			}
		}
	}

	function nearestEnemy():Null<Fighter> {
		var best:Fighter = null;
		var bd = 1e9;
		for( f in fighter.battle.fighters ) {
			if( f == fighter || f.dead ) continue;
			if( f.team == fighter.team ) continue;
			var d = Math.abs(f.x - fighter.x);
			if( d < bd ) { bd = d; best = f; }
		}
		return best;
	}
}
