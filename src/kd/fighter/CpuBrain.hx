package kd.fighter;

import kd.core.PlayerInput;

/**
 * CPU 决策脑 — 5 档难度 (ちょやさ=1 .. ちょむず=5)。
 * 每 决策间隔 ticks 评估一次, 把意图写入 Fighter.input (PlayerInput 字段)。
 * 当前实现覆盖: 接近/拉开、出拳/踢、跳跃、防御、抓投、起身按键。
 */
class CpuBrain {

	public var diff:Int = 2;      // 1..5
	public var fighter:Fighter;
	var decideTimer = 0;
	var decideEvery = 16;

	public function new(f:Fighter, diff:Int) {
		this.fighter = f;
		this.diff = diff;
	}

	public function tick() {
		decideTimer--;
		if( decideTimer <= 0 ) {
			decideTimer = decideEvery + Std.int(Math.random() * 8) - (diff * 2);
			if( decideTimer < 4 ) decideTimer = 4;
			decide();
		}
	}

	function decide() {
		var inp = fighter.input;
		if( inp == null ) return;
		// 复位
		inp.left = inp.right = inp.up = inp.down = false;
		inp.pressedA = inp.pressedB = inp.pressedC = false;
		inp.aDown = inp.bDown = inp.cDown = false;

		var target = nearestEnemy();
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
				closeCombat(dist, toward);
			case Aids.GRAB_MOUNT, Aids.THROW_HOLDON, Aids.HELD_AIR, Aids.HOLD_WAIT:
				// 抓握中/被抓: 无输入 (脚本驱动)
			case Aids.GETUP:
				// 起身中: 朝目标方向移动 (起身移动 49)
				if( toward > 0 ) inp.right = true; else inp.left = true;
			case Aids.HELD_FRONT, Aids.HELD_SIDE, Aids.HELD_BEHIND, Aids.HELD_SIDE2, Aids.HELD_GROUND:
				// 倒地/被抓: 无输入 (起身倒计时自动推进)
			case Aids.GUARD:
				// 35% 概率继续举盾, 其余解除并照常进攻 (防止永久防御锁)
				if( Math.random() < 0.35 ) {
					inp.cDown = true;
					return;
				}
				closeCombat(dist, toward);
			default:
		}
	}

	/** 接近 / 中距离 / 贴身的统一决策 */
	function closeCombat(dist:Float, toward:Int) {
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
			// 贴身 (<=26): 攻击窗口
			fighter.facing = toward;
			if( r < 0.5 ) {
				inp.pressedA = true; // 拳
			} else if( r < 0.7 ) {
				inp.pressedB = true; // 踢
			} else if( r < 0.8 ) {
				inp.pressedC = true; // 防御蓄势
			} else if( r < 0.9 ) {
				inp.aDown = true; inp.pressedC = true; // A+C 抓投
			} else {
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