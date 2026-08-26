package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/**
 * Battle — 战斗控制器 (对应 KD.exe 状态 11 战斗模拟 sub_448929)。
 * 每逻辑帧: 输入采样 → 个体更新 → 攻击判定 → 投掷同步 → 相机 → KO 结算。
 */
class Battle {

	public var fighters:Array<Fighter> = [];
	public var stage:kd.stage.StageView;
	public var tick:Int = 0;
	public var finished:Bool = false;
	public var winnerTeam:Int = -1;
	public var onFinish:(Int)->Void = null;   // 胜利队伍回调
	public var onHurt:(Fighter)->Void = null;
	public var onKo:(Fighter)->Void = null;

	/** Fighter.ko 通知入口: 生存模式入复活队列, 再广播 */
	public function notifyKo(f:Fighter) {
		if( respawnMode ) respawnQueue.push(f);
		if( onKo != null ) onKo(f);
	}
	public var onLand:(Fighter)->Void = null;
	public var onHit:(Fighter, Fighter)->Void = null;
	public var onShock:(Fighter)->Void = null;

	public var cameraX:Float = 0;
	public var viewW = 496;
	public var respawnMode:Bool = false; // 生存模式: KO 后复活续战
	var respawnQueue:Array<Fighter> = [];

	/** 命中窗口表: [aid, tickStart, tickEnd] */
	static final HIT_WINDOWS:Array<Array<Int>> = [
		[123, 6, 14], [124, 6, 14], [125, 6, 14], [126, 8, 30], [127, 6, 14],
		[128, 4, 14], [129, 2, 6], [130, 2, 6], [134, 5, 16],
		[142, 6, 12], [143, 8, 13]
	];

	public function new() {
		// 默认空回调 (未订阅时保持稳定)
		onLand = f -> {};
		onHurt = f -> {};
		onKo = f -> {};
		onHit = (a, t) -> {};
		onShock = f -> {};
	}

	public function addFighter(f:Fighter, team:Int) {
		f.battle = this;
		f.team = team;
		fighters.push(f);
	}

	public function tickBattle() {
		tick++;
		if( finished ) return;

		// 1. 输入采样 + 个体更新 (CPU 的 input 由 CpuBrain 填充, 不采样键盘)
		for( f in fighters ) {
			if( f.playerIdx >= 0 && f.input != null && f.brain == null ) f.input.sample();
			f.tick();
		}

		// 2. 被抱者位置同步 + 位移 + 舞台边界 + 2.5D 地形贴合
		var stageW = stage != null ? stage.stageW : 496;
		for( f in fighters ) {
			if( f.heldBy != null ) f.syncHeld();
			var oldX = f.x;
			f.x += f.vx;
			if( f.x < 8 ) f.x = 8;
			if( f.x > stageW - 8 ) f.x = stageW - 8;
			f.vx = 0;
			// 地面状态贴合局部地表 (sub_486633/486724): 上台阶 ≤8px 自动踏上,
			// 更高台阶阻挡; 走下台阶/落穴转入 AIR 自然下落
			if( f.heldBy == null && f.z <= 0 && f.vy == 0 && stage != null && stage.mapReady() ) {
				var g = stage.map.groundYNear(f.x, f.y);
				if( g < 1e8 ) {
					if( g < f.y - 8 ) {
						f.x = oldX; // 台阶过高 → 阻挡
					} else if( g > f.y ) {
						f.setStateHard(Aids.AIR); // 走落台阶 → 悬空下落
						f.vy = 0;
						f.onGround = false;
					} else {
						f.y = g;
					}
				} else if( stage.map.hasFloorAbove(f.x, f.y - 8) ) {
					f.x = oldX; // 只有更高地板 (立面) → 阻挡
				} else {
					f.setStateHard(Aids.AIR); // 落穴 → 下落
					f.vy = 0;
					f.onGround = false;
				}
			}
			// 掉出场景底部 → 即死 (落穴/边界)
			if( f.y > 260 && !f.dead ) f.ko();
		}

		// 3. 攻击判定
		detectAttacks();

		// 4. 投掷释放
		detectThrows();

		// 5. 相机
		updateCamera();

		// 6. KO 结算 (生存模式: 车轮复活)
		if( respawnMode && respawnQueue.length > 0 ) {
			var f = respawnQueue.shift();
			f.revive(f.maxHp);
			f.x = 60 + Math.random() * (stage != null ? stage.stageW - 120 : 300);
			f.hitStop = 40;
		}
		checkFinish();
	}

	function detectAttacks() {
		for( atk in fighters ) {
			if( atk.dead || !attackActive(atk) ) continue;
			var ab = atk.attackBox();
			if( ab == null ) continue;
			for( tgt in fighters ) {
				if( tgt == atk || tgt.dead ) continue;
				if( tgt.team == atk.team ) continue; // 同队不伤
				if( tgt.invuln > 0 ) continue;
				var hb = tgt.hurtBox();
				if( intersect(ab, hb) ) {
					applyHit(atk, tgt);
				}
			}
		}
	}

	function applyHit(atk:Fighter, tgt:Fighter) {
		kd.res.SoundBank.playSe("Hit0" + (1 + Std.int(Math.random() * 8)));
		var dmg = atk.punch + Std.int(Math.random() * 6);
		if( atk.actionId == 124 || atk.actionId == 134 || atk.actionId == 129 ) dmg = atk.kick + Std.int(Math.random() * 6);
		tgt.hurt(dmg, atk, hitType(atk));
		atk.hitStop = 4;
		if( onHurt != null ) onHurt(tgt);
		if( onHit != null ) onHit(atk, tgt);
	}

	function hitType(atk:Fighter):Int {
		switch( atk.actionId ) {
			case 129, 130, 134, 124:
				return 1; // 重击击飞
			case 123, 125, 127:
				return 0; // 轻击
			default:
				return 0;
		}
	}

	function attackActive(f:Fighter):Bool {
		if( f.actionId < 123 || f.actionId > 143 ) return false;
		// 特定状态窗口
		for( w in HIT_WINDOWS ) {
			if( w[0] == f.actionId ) {
				return f.animTick >= w[1] && f.animTick <= w[2];
			}
		}
		return f.animTick >= 6 && f.animTick <= 14;
	}

	/** 抓取: 前方近身 (<=24px), 目标非倒地/防/无敌 */
	public function findGrabTarget(f:Fighter):Fighter {
		for( t in fighters ) {
			if( t == f || t.dead || t.team == f.team ) continue;
			if( t.invuln > 0 ) continue;
			if( t.actionId == Aids.GUARD || t.actionId == Aids.DOWN || t.actionId == Aids.DOWN2 ) continue;
			var dx = (t.x - f.x) * f.facing;
			if( dx > 0 && dx < 26 ) return t;
		}
		return null;
	}

	function detectThrows() {
		for( f in fighters ) {
			if( f.holding == null ) continue;
			// 抓取 12 ticks 后自动甩投
			if( f.animTick >= 12 && f.actionId == Aids.GRAB1 ) {
				var t = f.holding;
				f.holding = null;
				t.heldBy = null;
				var dir = (t.x >= f.x ? 1 : -1);
				// 投掷伤害 (投力 + 随机)
				t.hurt(f.thw + Std.int(Math.random() * 8), f, 2);
				t.setState(f.facing > 0 ? Aids.THROWN_F : Aids.THROWN_B);
				t.vx = 3.0 * dir;
				t.vy = 7.0;
				t.z = 0;
				t.onGround = false;
				f.vx = -0.8 * dir;
				f.setState(Aids.IDLE);
			}
		}
	}

	public function updateCamera() {
		if( stage == null || fighters.length == 0 ) return;
		var minX = 999999.0, maxX = -999999.0;
		for( f in fighters ) {
			if( f.dead ) continue;
			if( f.x < minX ) minX = f.x;
			if( f.x > maxX ) maxX = f.x;
		}
		if( minX > maxX ) return;
		var mid = (minX + maxX) / 2;
		var w = stage.stageW;
		var half = viewW / 2;
		cameraX = mid - half;
		if( cameraX < 0 ) cameraX = 0;
		if( cameraX > w - viewW ) cameraX = w - viewW;
		if( stage != null ) stage.scrollX = cameraX;
	}

	function checkFinish() {
		var teams = new Map<Int, Bool>();
		var aliveTeams = new Map<Int, Bool>();
		for( f in fighters ) {
			teams.set(f.team, true);
			if( !f.dead ) aliveTeams.set(f.team, true);
		}
		if( Lambda.count(aliveTeams) == 1 && Lambda.count(teams) > 1 ) {
			finished = true;
			for( k in aliveTeams.keys() ) winnerTeam = k;
			if( onFinish != null ) onFinish(winnerTeam);
		} else if( Lambda.count(aliveTeams) == 0 ) {
			finished = true;
			winnerTeam = -1; // 平局
			if( onFinish != null ) onFinish(-1);
		}
	}

	static inline function intersect(a:{ l:Float, t:Float, r:Float, b:Float }, b:{ l:Float, t:Float, r:Float, b:Float }):Bool {
		return a.l < b.r && a.r > b.l && a.t < b.b && a.b > b.t;
	}
}