package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/**
 * Battle — 战斗控制器 (对应 KD.exe 状态 11 战斗模拟 sub_448929)。
 * 每逻辑帧时序 (与原版一致):
 *   1. 输入/状态机 sub_402C05 (Fighter.tick)
 *   2. 被抱位置同步 + 物理积分/地形碰撞 sub_4126CE (Fighter.physics)
 *   3. 抓取释放 / 攻击判定 / 相机 / KO 结算
 */
class Battle {

	public var fighters:Array<Fighter> = [];
	/** 地形表 (StageView 载入完成后注入; null = 无地形 fallback) */
	public var map:kd.stage.StageMap;
	public var stage:kd.stage.StageView;      // 渲染视图 (相机用)
	public var tick:Int = 0;
	public var finished:Bool = false;
	public var winnerTeam:Int = -1;
	public var onFinish:(Int)->Void = null;   // 胜利队伍回调
	public var onHurt:(Fighter)->Void = null;
	public var onHit:(Fighter, Fighter)->Void = null;
	public var onKo:(Fighter)->Void = null;
	/** attacker/target 槽对最近结算过的攻击动作序号。 */
	var lastHitSerial:Map<String, Int> = new Map();

	/** Fighter.ko 通知入口: 生存模式入复活队列, 再广播 */
	public function notifyKo(f:Fighter) {
		if( respawnMode ) respawnQueue.push(f);
		if( onKo != null ) onKo(f);
	}
	public var onLand:(Fighter)->Void = null;

	public var cameraX:Float = 0;
	public var viewW = 320;
	public var respawnMode:Bool = false; // 生存模式: KO 后复活续战
	var respawnQueue:Array<Fighter> = [];

	/** 命中窗口表: [aid, tickStart, tickEnd] */
	static final HIT_WINDOWS:Array<Array<Int>> = [
		[123, 6, 14], [124, 6, 14], [125, 6, 14], [126, 8, 30], [127, 6, 14],
		[128, 4, 14], [129, 2, 6], [130, 2, 6], [134, 5, 16],
		[142, 6, 12], [143, 8, 13]
	];

	public function new() {
		onLand = f -> {};
		onHurt = f -> {};
		onKo = f -> {};
		onHit = (a, t) -> {};
	}

	public function addFighter(f:Fighter, team:Int) {
		f.battle = this;
		f.team = team;
		fighters.push(f);
	}

	/** 在指定 X 的可行走地面放置角色 (取最靠前的非坑行) */
	public function placeFighter(f:Fighter, xPx:Int) {
		f.wx = xPx * 100;
		if( map != null && map.data != null ) {
			var rows = map.data.heightInTiles;
			// 优先从正数第 2 排到前排寻找可站立地面 (避免被塞进最上方顶墙)
			var checkOrder = [for( r in 0...rows ) (rows - 2 - r + rows) % rows];
			for( row in checkOrder ) {
				var wyPx = row * 8 + 4;
				var g = map.groundPx(xPx, wyPx);
				if( g != kd.stage.StageMap.PIT && g != kd.stage.StageMap.WALL ) {
					f.wy = wyPx * 100;
					f.wz = -g * 100;
					f.groundRefPx = g;
					f.airborne = false;
					return;
				}
			}
			f.wy = (rows - 2) * 800 + 400;
			f.wz = 0;
		} else {
			f.wy = 17600;
			f.wz = 0;
		}
	}

	public function tickBattle() {
		tick++;
		if( finished ) return;

		// 1. 输入采样 + 状态机 (CPU 的 input 由 CpuBrain 填充)
		for( f in fighters ) {
			if( f.playerIdx >= 0 && f.input != null && f.brain == null ) f.input.sample();
			f.tick();
		}

		// 2. 被抱同步 + 物理积分/地形碰撞 (sub_4126CE)
		for( f in fighters ) {
			if( f.heldBy != null ) continue;   // 抓投锁定位由 syncHeld 处理
			f.syncHeld();
			f.physics(map, _ -> {});
		}
		for( f in fighters ) {
			if( f.heldBy == null ) continue;
			f.syncHeld();
		}

		// 3. 伤害地面结算
		if( map != null && map.data != null ) {
			for( f in fighters ) {
				if( f.dead || f.airborne || f.damageCooldown > 0 ) continue;
				var def = map.damageFloorAt(Std.int(f.wx / 100), Std.int(f.wy / 100));
				if( def != null ) f.applyDamageFloor(def);
			}
		}

		// 4. 抓取释放
		detectThrows();

		// 5. 攻击判定 (放抓取之后: 原版顺序为碰撞→抓→攻击结算)
		detectAttacks();

		// 6. 相机
		updateCamera();

		// 7. KO 结算 (生存模式: 车轮复活)
		if( respawnMode && respawnQueue.length > 0 ) {
			var f = respawnQueue.shift();
			f.revive(f.maxHp);
			placeFighter(f, Std.int(60 + Math.random() * ((stage != null ? stage.stageW : 496) - 120)));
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
				// 2.5D 纵深容差判定: 深度差必须在 12px (1200 单位) 之内 (sub_448929 lines 408..415)
				var dwy = Math.abs(atk.wy - tgt.wy);
				if( dwy > 1200 ) continue;
				var hb = tgt.hurtBox();
				if( intersect(ab, hb) ) {
					if( !claimHit(atk, tgt) ) continue;
					applyHit(atk, tgt);
				}
			}
		}
	}

	function applyHit(atk:Fighter, tgt:Fighter) {
		kd.res.SoundBank.playSe("Hit0" + (1 + Std.int(Math.random() * 8)));
		var dmg = damageBase(atk) + Std.int(Math.random() * 6);
		tgt.hurt(dmg, atk, hitType(atk));
		atk.hitStop = Config.hitStop ? 4 : 0;
		if( onHurt != null ) onHurt(tgt);
	}

	function claimHit(atk:Fighter, tgt:Fighter):Bool {
		var key = fighters.indexOf(atk) + ":" + fighters.indexOf(tgt);
		var seen = lastHitSerial.get(key);
		if( seen != null && seen == atk.actionSerial ) return false;
		lastHitSerial.set(key, atk.actionSerial);
		return true;
	}

	static function damageBase(f:Fighter):Int {
		return switch( f.actionId ) {
			case 123, 125, 127, 129: f.kick;
			case 124, 126, 128, 130: f.punch;
			case 134: f.thw;
			default: f.punch;
		}
	}

	function hitType(atk:Fighter):Int {
		// 基础拳脚 (123/124) = 轻击硬直; 奔跑/跳跃/冲刺跳攻击 (125..130) 与武器 (134) = 击飞。
		// 键位重映射后 A=124(拳)/B=123(踢), 旧的 "124=重击" 表会把普拳变击飞。
		return switch( atk.actionId ) {
			case 125, 126, 127, 128, 129, 130, 134: 1;
			default: 0;
		}
	}

	function attackActive(f:Fighter):Bool {
		if( f.actionId < 123 || f.actionId > 143 ) return false;
		for( w in HIT_WINDOWS ) {
			if( w[0] == f.actionId ) {
				return f.animTick >= w[1] && f.animTick <= w[2];
			}
		}
		return f.animTick >= 6 && f.animTick <= 14;
	}

	/** 抓取: 前方近身 (<=26px), 目标非倒地/防/无敌 */
	public function findGrabTarget(f:Fighter):Fighter {
		for( t in fighters ) {
			if( t == f || t.dead || t.team == f.team ) continue;
			if( t.invuln > 0 ) continue;
			if( t.actionId == Aids.GUARD || t.actionId == Aids.DOWN || t.actionId == Aids.DOWN2 ) continue;
			var dx = (t.wx - f.wx) * f.facing;
			if( dx > 0 && dx < 2600 ) return t;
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
				var dir = (t.wx >= f.wx ? 1 : -1);
				// 投掷伤害 (投力 + 随机), 弧线甩飞
				t.hurtFull(f.thw + Std.int(Math.random() * 8), f, 2);
				t.setState(f.facing > 0 ? Aids.THROWN_F : Aids.THROWN_B);
				t.bufX = 340 * dir;
				t.velZ = -600;
				t.gravity = 30;
				t.airborne = true;
				f.bufX = -80 * dir;
				setStateHard(f, Aids.IDLE);
			}
		}
	}

	static inline function setStateHard(f:Fighter, aid:Int) {
		f.actionId = aid;
		f.animTick = 0;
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
