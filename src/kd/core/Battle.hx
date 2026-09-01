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
	public var onFall:(Fighter)->Void = null;
	/** attacker/target 槽对最近结算过的攻击动作序号。 */
	var lastHitSerial:Map<String, Int> = new Map();
	/** 本场队伍全灭顺序 (先灭在前; 故事模式积分用, 原版 +13044 名次) */
	public var elimOrder:Array<Int> = [];
	/** みかたどうしのあたりはんてい (故事配置 +11664): ON 时攻击可命中同队 */
	public var friendlyFire:Bool = false;
	var alivePrev:Map<Int, Bool> = new Map();
	var aliveInit = false;

	/** 开战准备期输入封锁 (原版状态 10 sub_44E5BA 不轮询输入设备; READY/FIGHT 120 tick)。 */
	public static var inputLock:Bool = false;

	/** Fighter.ko 通知入口：生存模式只为 CPU 槽安排延迟换人。 */
	public function notifyKo(f:Fighter) {
		if( survivalMode && f.team != 0 ) {
			survivalStreak++;
			var base = 3.0 * (survivalStreak + 10);
			var factor = switch( survivalDifficulty ) {
				case 0: 2.0;
				case 1: 1.5;
				case 3: 0.75;
				case 4: 0.5;
				default: 1.0;
			};
			respawnQueue.push({ f: f, ticks: Std.int(base * factor) });
			if( onSurvivalWin != null ) onSurvivalWin(survivalStreak);
		}
		if( onKo != null ) onKo(f);
	}
	public var onLand:(Fighter)->Void = null;

	public var cameraX:Float = 0;
	public var viewW = 320;
	public var survivalMode:Bool = false;
	public var survivalDifficulty:Int = 0;
	public var survivalStreak:Int = 0;
	public var onSurvivalWin:(Int)->Void = null;
	public var onSurvivalRespawn:(Fighter)->Void = null;
	var respawnQueue:Array<{ f:Fighter, ticks:Int }> = [];

	/** 命中窗口表: [aid, tickStart, tickEnd] */
	static final HIT_WINDOWS:Array<Array<Int>> = [
		[123, 6, 14], [124, 6, 14], [125, 6, 14], [126, 8, 30], [127, 6, 14],
		[128, 4, 14], [129, 2, 6], [130, 2, 6], [134, 5, 16],
		[142, 6, 12], [143, 8, 13],
		// 特技/奔跑/空中出招 (animations.md §5.3..5.5 帧梯, 窗口取攻击帧段)
		[97, 8, 14], [144, 4, 24], [145, 4, 24], [146, 2, 20], [152, 2, 20],
		[155, 5, 20], [157, 2, 12], [159, 9, 16], [160, 2, 8], [161, 7, 14],
		[162, 8, 20], [163, 5, 25], [164, 8, 20], [165, 5, 30], [166, 2, 14],
		[167, 4, 26], [170, 3, 18], [174, 4, 12], [175, 4, 12], [176, 5, 13],
		[177, 6, 12], [179, 4, 12], [181, 16, 28], [187, 2, 24],
		[200, 4, 16]
	];

	public function new() {
		onLand = f -> {};
		onHurt = f -> {};
		onKo = f -> {};
		onFall = f -> {};
		onHit = (a, t) -> {};
	}

	public function addFighter(f:Fighter, team:Int) {
		f.battle = this;
		f.team = team;
		fighters.push(f);
	}

	/** 在指定 X 的可行走地面放置角色 (取最靠前的非坑行) */
	public function placeFighter(f:Fighter, xPx:Int) {
		placeFighterRow(f, xPx, 0);
	}

	/**
	 * 在指定 X、指定纵深行 (1=倒数第三行, 2=倒数第二行, 0=默认搜索) 放置角色;
	 * 目标行不可站立时回退到 placeFighter 的全行搜索 (sub_452E9A 出生行 + sub_48655E 落位)。
	 */
	public function placeFighterRow(f:Fighter, xPx:Int, depthRow:Int) {
		f.wx = xPx * 100;
		if( map != null && map.data != null ) {
			var rows = map.data.heightInTiles;
			var order:Array<Int> = [];
			if( depthRow > 0 ) order.push(rows - 4 + depthRow);
			// 优先从正数第 2 排到前排寻找可站立地面 (避免被塞进最上方顶墙)
			for( r in 0...rows ) order.push((rows - 2 - r + rows) % rows);
			for( row in order ) {
				if( row < 0 || row >= rows ) continue;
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
			if( !inputLock && f.playerIdx >= 0 && f.input != null && f.brain == null ) f.input.sample();
			f.tick();
		}

		// 2. 被抱同步 + 物理积分/地形碰撞 (sub_4126CE)
		for( f in fighters ) {
			if( f.heldBy != null ) continue;   // 抓投锁定位由 syncHeld 处理
			f.syncHeld();
			f.physics(map, onFall);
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

		// 7. 队伍全灭顺序 (先灭先记) + 生存模式 CPU 延迟换人
		trackElim();
		for( i in 0...respawnQueue.length ) respawnQueue[i].ticks--;
		var i = respawnQueue.length - 1;
		while( i >= 0 ) {
			var entry = respawnQueue[i];
			if( entry.ticks <= 0 ) {
				respawnQueue.splice(i, 1);
				if( onSurvivalRespawn != null ) onSurvivalRespawn(entry.f);
				entry.f.revive(entry.f.maxHp);
				placeFighter(entry.f, Std.int(60 + Math.random() * ((stage != null ? stage.stageW : 496) - 120)));
				entry.f.hitStop = 40;
			}
			i--;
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
				if( tgt.team == atk.team && !friendlyFire ) continue; // 同队不伤 (みかたどうし OFF)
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
		var dmg = computeDamage(atk, tgt, attackPower(atk));
		tgt.hurt(dmg, atk, hitType(atk));
		atk.hitStop = Config.hitStop ? 4 : 0;
		if( onHurt != null ) onHurt(tgt);
	}

	/**
	 * 最终伤害 (sub_448929 L40595-40614):
	 *   dmg = 4×攻方攻击力(+240) / 守方防御值(sub_417924), 背袭(同朝向)防御×85/100, 下限 1。
	 */
	function computeDamage(atk:Fighter, tgt:Fighter, atkP:Int):Int {
		var d = defenseStat(tgt);
		if( atk.facing == tgt.facing ) d = Std.int(d * 85 / 100); // 背袭
		if( d <= 0 ) d = 1;
		var dmg = Std.int(4 * atkP / d);
		return dmg <= 0 ? 1 : dmg;
	}

	/**
	 * 招式攻击力 = 动作 tick1 写入 +240 的值 (sub_426990 各招式系数, 无随机数):
	 *   站立踢123/拳124 = 属性; 走り系129/130 = 属性+敏捷×属性×跳力/10000 (L26891/L26949);
	 *   跳び系127/128 = 1.5×属性 (L26480); 武器134 = +508 (耐久未实现按满计)。
	 */
	function attackPower(f:Fighter):Int {
		return switch( f.actionId ) {
			case 123: f.kick;
			case 124: f.punch;
			case 125, 129: f.kick + Std.int(f.agl * f.kick * f.jmp / 10000);
			case 126, 130: f.punch + Std.int(f.agl * f.punch * f.jmp / 10000);
			case 127: Std.int(f.kick * 3 / 2);
			case 128: Std.int(f.punch * 3 / 2);
			case 134: f.weapon > 0 ? f.weapon : f.thw;
			// 特技/奔跑/空中出招: 拳系按 punch, 踢系按 kick, 奔跑系带敏捷乘区 (同 126)
			case 97, 144, 160, 161, 162, 166, 187, 200: f.punch;
			case 165: f.punch + Std.int(f.agl * f.punch * f.jmp / 10000);
			case 145, 146, 152, 155, 157, 163, 177, 179, 181: f.kick;
			case 159: f.punch + Std.int(f.agl * f.punch * f.jmp / 10000);
			case 167: f.thw;
			case 170, 174, 175, 176: f.weapon > 0 ? f.weapon : f.punch;
			default: f.punch;
		};
	}

	/**
	 * 守方防御值 (sub_417924 L18286-18362): 基础 +512, 按受击状态加成:
	 *   44..47 (被抓/抱持) ×175%; 31..43 (受击硬直) ×150%; 135/89 ×75%。
	 */
	function defenseStat(t:Fighter):Int {
		var d = t.defense;
		var a = t.actionId;
		if( a >= 44 && a <= 47 ) d = Std.int(d * 175 / 100);
		else if( a >= 31 && a <= 43 ) d = Std.int(d * 150 / 100);
		else if( a == 135 || a == 89 ) d = Std.int(d * 75 / 100);
		return d;
	}

	/** 队伍全灭顺序 (原版 +13044 名次判定 sub_448929 L40763-40863) */
	function trackElim() {
		var alive = new Map<Int, Bool>();
		for( f in fighters )
			if( !f.dead ) alive.set(f.team, true);
		if( !aliveInit ) {
			aliveInit = true;
			for( k in alive.keys() ) alivePrev.set(k, true);
			return;
		}
		for( k in alivePrev.keys() ) {
			if( !alive.exists(k) ) {
				elimOrder.push(k);
				alivePrev.remove(k);
			}
		}
	}

	function claimHit(atk:Fighter, tgt:Fighter):Bool {
		var key = fighters.indexOf(atk) + ":" + fighters.indexOf(tgt);
		var seen = lastHitSerial.get(key);
		if( seen != null && seen == atk.actionSerial ) return false;
		lastHitSerial.set(key, atk.actionSerial);
		return true;
	}

	function hitType(atk:Fighter):Int {
		// 基础拳脚 (123/124) 与连打 (144/145) = 轻击硬直;
		// 奔跑/跳跃/空中/特技重招 (125..130, 134, 146..187 段) = 击飞。
		// 键位重映射后 A=124(拳)/B=123(踢), 旧的 "124=重击" 表会把普拳变击飞。
		return switch( atk.actionId ) {
			case 125, 126, 127, 128, 129, 130, 134: 1;
			case 146, 152, 155, 157, 159, 160, 161, 162, 163, 165, 166, 170, 174, 175, 176, 177, 179, 181, 187, 97: 1;
			default: 0;
		}
	}

	function attackActive(f:Fighter):Bool {
		if( !Fighter.isStrikeState(f.actionId) ) return false;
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
			// 抓取 12 ticks 后自动甩投 (AID50 A+C 抓投 / AID134 近身拳踢抓投 / AID182 指令抓投)
			if( f.animTick >= 12 && (f.actionId == Aids.GRAB1 || f.actionId == Aids.GRAB_STRIKE || f.actionId == Aids.HEAVY_KICK) ) {
				var t = f.holding;
				f.holding = null;
				t.heldBy = null;
				var dir = (t.wx >= f.wx ? 1 : -1);
				// 投掷伤害 = 4×投力/+506 ÷ 守方防御 (与 computeDamage 同管线, +506 getter sub_4175B4)
				var dmg = Std.int(4 * f.thw / Math.max(1, defenseStat(t)));
				t.hurtFull(dmg <= 0 ? 1 : dmg, f, 2);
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
		if( survivalMode ) {
			var playerAlive = false;
			for( f in fighters ) if( f.team == 0 && !f.dead ) playerAlive = true;
			if( !playerAlive ) {
				finished = true;
				winnerTeam = 1;
				if( onFinish != null ) onFinish(winnerTeam);
			}
			return;
		}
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
