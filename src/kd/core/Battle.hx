package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/**
 * Battle — 战斗控制器 (对应 KD.exe 状态 11 战斗模拟 sub_448929)。
 * 每逻辑帧时序 (与原版一致):
 *   1. 输入/意图 sub_402C05 (Fighter.tick, 写 pending)
 *   2. 状态提交 sub_408F50 (Fighter.commitState: 推进 animTick / 提交 / 帧逻辑)
 *   3. 被抱位置同步 + 物理积分/地形碰撞 sub_4126CE (Fighter.physics; 落地分派写 pending)
 *   4. 抓取释放 / 攻击判定 / 相机 / KO 结算
 *
 * 攻击判定 (2026-09 对齐 sub_443B2A/sub_407756): 命中 = 攻击方当前帧攻击矩形非零
 * 与守方受击框相交 + 纵深容差 + 命中冷却; 无 tick 窗口表 (窗口由帧数据本身表达)。
 */
@:allow(kd.core)
class Battle {

	public var fighters:Array<Fighter> = [];
	/** 地形表 (StageView 载入完成后注入; null = 无地形 fallback) */
	public var map:kd.stage.StageMap;
	/** 战斗模式 (BattleScene 注入; 复刻编号: 0=对战 1=故事 2=生存 3=胜抜き 4=七面楚歌; C +116 中生存=3) */
	public var mode:Int = 0;
	// Per-battle story rules; null preserves Config behavior for other modes/replays.
	public var comboMoveOverride:Null<Bool> = null;
	public var terrainDamageOverride:Null<Bool> = null;
	public var deathTerrainModeOverride:Null<Int> = null;
	public var weaponCountOverride:Null<Int> = null;
	public var weaponCount(get, never):Int;
	inline function get_weaponCount():Int return weaponCountOverride == null ? Config.weaponCount : weaponCountOverride;
	/** 單場道具開關 (勝抜き注入; null 時沿用 Config) */
	public var itemSpawnOverride:Null<Bool> = null;
	public var itemSpawn(get, never):Bool;
	inline function get_itemSpawn():Bool return itemSpawnOverride == null ? Config.itemSpawn : itemSpawnOverride;
	var initialHeldWeaponCount:Int = 0;
	public var effectiveWeaponCount(get, never):Int;
	inline function get_effectiveWeaponCount():Int return Std.int(Math.max(weaponCount, initialHeldWeaponCount));
	public var comboMove(get, never):Bool;
	inline function get_comboMove():Bool return comboMoveOverride == null ? Config.comboMove : comboMoveOverride;
	public var terrainDamage(get, never):Bool;
	inline function get_terrainDamage():Bool return terrainDamageOverride == null ? Config.terrainDamage : terrainDamageOverride;
	public var deathTerrainMode(get, never):Int;
	inline function get_deathTerrainMode():Int return deathTerrainModeOverride == null ? Config.deathTerrainMode : deathTerrainModeOverride;
	public var stage:kd.stage.StageView;      // 渲染视图 (相机用)
	public var tick:Int = 0;
	public var finished:Bool = false;
	// F3 录像 (C manager 录制器): 槽位号→provider 号映射; 非录制中 = null
	public var recorder:kd.parsers.ReplayFile.ReplayRecorder = null;
	public var recProvOf:Array<Int> = null;
	public var winnerTeam:Int = -1;
	public var onFinish:(Int)->Void = null;   // 胜利队伍回调
	public var victoryPending:Bool = false;   // 终局姿势窗口 (sub_448929 L40812-40863: 全员入 81 才转结算)
	var victoryWait:Int = 0;
	public var onHurt:(Fighter)->Void = null;
	public var onKo:(Fighter)->Void = null;
	public var onFall:(Fighter)->Void = null;
	/** attacker/target 槽对最近结算 {动作序号, 冷却截止, 再击资格, 攻方槽号} (C +453..460 命中冷却槽等价模型)。
	 * armed = 自上次命中后段首 memset 是否扫过 (+453 槽清零态); 命中即消耗, 下段 memset 重置。 */
	var lastHit:Map<Int, { serial:Int, until:Int, armed:Bool, atkIdx:Int }> = new Map();

	/** 将 (攻方槽, 目标槽) 编码为单整数键，避免热路径字符串拼接与 GC 分配。 */
	public static inline function pairKey(a:Int, b:Int):Int return ((a + 1) << 8) | ((b + 1) & 0xFF);
	/** 本场队伍全灭顺序 (先灭在前; 故事模式积分用, 原版 +13044 名次) */
	public var elimOrder:Array<Int> = [];
	/** みかたどうしのあたりはんてい (故事配置 +11664): ON 时攻击可命中同队 */
	public var friendlyFire:Bool = false;
	var alivePrev:Map<Int, Bool> = new Map();
	var aliveInit = false;

	/** 开战准备期输入封锁 (原版状态 10 sub_44E5BA 不轮询输入设备; READY/FIGHT 120 tick)。 */
	public static var inputLock:Bool = false;

	var stage12Timer:Int = 0;
	var stage12Side:Int = 0;
	var stage12Pattern:Int = 0;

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

	public var cameraX:Int = 0; // 场景+28 卷动值 (整数像素; 投影 sub_48977D L67666: ScreenX = X/100 − 此值)
	public var viewW = 320;
	public var survivalMode:Bool = false;
	/** 个人名次计数 (manager+13043): init=人数+1 (L50766), 消滅批量扣减后取值即名次 (updateRankMarkers) */
	public var rankCounter:Int = 0;
	public var survivalDifficulty:Int = 0;
	public var survivalStreak:Int = 0;
	public var onSurvivalWin:(Int)->Void = null;
	public var onSurvivalRespawn:(Fighter)->Void = null;
	var respawnQueue:Array<{ f:Fighter, ticks:Int }> = [];

	public function new() {
		onLand = f -> {};
		onHurt = f -> {};
		onKo = f -> {};
		onFall = f -> {};
	}

	public function addFighter(f:Fighter, team:Int) {
		f.battle = this;
		f.team = team;
		f.rankMarker = 0;
		fighters.push(f);
		// 中途入场维持「未定名次人数+1」不变量 (sub_468011 52395-52396); 首发角色在首个逻辑 tick
		// 惰性初始化前加入, 不计数
		if( rankCounter > 0 && !survivalMode ) rankCounter++;
	}

	/** 在指定 X 放置到默认纵深行 (row0 = 深度中点, sub_452E9A 2 人支) */
	public function placeFighter(f:Fighter, xPx:Int) {
		placeFighterRow(f, xPx, 0);
	}

	/** 出生纵深行像素 (sub_486189 L66040-66043 默认值): row0=4×H(深度中点), row1=9×(8H/10)≈0.87 深, row2=3×(8H/10)≈0.3 深。StartLine 覆写 +316/+320/+324。 */
	public function rowYPx(row:Int):Int {
		if( stage != null && stage.objData != null && stage.objData.startLine != null ) {
			var sl = stage.objData.startLine;
			return switch( row ) {
				case 1: sl.maxY;
				case 2: sl.boundZ;
				default: sl.minY;
			};
		}
		var dpx = fieldDepth();
		return switch( row ) {
			case 1: 9 * Std.int(dpx / 10);
			case 2: 3 * Std.int(dpx / 10);
			default: 4 * Std.int(dpx / 8);
		}
	}

	/** 安全站立地块校验 (sub_4773CC L58890: 排除墙体、即死深渊与伤害地块) */
	public function isSafeCell(xPx:Int, yPx:Int):Bool {
		if( map == null || map.data == null ) return true;
		var g = map.groundPx(xPx, yPx);
		if( g == kd.stage.StageMap.PIT || g == kd.stage.StageMap.WALL ) return false;
		var cell = map.cellOf(xPx, yPx);
		if( cell != null && cell.terrainType == 7 ) return false;
		var df = map.damageFloorAt(xPx, yPx);
		if( df != null ) return false;
		return true;
	}

	/**
	 * 200 瞬移落点执行 (sub_42526D L24485-24498): +440 方向码解出 dx/dy →
	 * sub_42532C 格搜索 → wx/wy = 落点 (百分像素), wz = −100×地面高−4000, +392=1。
	 * C 不清 +372/+340/+348/+360 — 保留原速度, 由常规重力落回。
	 */
	public function teleportMove(f:Fighter) {
		if( map == null || map.data == null ) return;
		var dx = f.stateArg1 % 8 - 1;              // *(this+110)%8−1 → +440%8−1
		var dy = Std.int(f.stateArg1 / 8) - 1;     // +440/8−1
		var dest = teleportFindCell(f, dx, dy, f.stateArg0);
		f.wx = dest.x;
		f.wy = dest.y;
		f.wz = -100 * map.groundPx(Std.int(f.wx / 100), Std.int(f.wy / 100)) - 4000; // +84
		f.airborne = true;                         // *(this+98)=1 → +392
	}

	/**
	 * 瞬移格搜索 (sub_42532C L24503-24616): mode(+436)==0 → 屏左缘锚
	 * (128·sgn+cameraX+160 px, 纵深 = 场高格×(4+3·sgn)/8); ==1 → 自身锚 (±128/±44 px)。
	 * 符号三段式 a<=0→(a>=0)-1 = 普通 sign (负→−1, 0→0, 正→1) — 中立不偏。
	 * 格钳 [1,cols−2]×[0,rows−1] 后曼哈顿菱形环搜最近可走格: 须在屏 40 格窗
	 * [loCell,loCell+40) 且 teleportCellOk; 落点 = 格中心 800·cell+400。
	 * 搜尽 → 原样返回钳后格号 (C LABEL_47 退化路径)。
	 */
	function teleportFindCell(f:Fighter, dx:Int, dy:Int, mode:Int):{ x:Int, y:Int } {
		var cols = map.data.widthInTiles;          // v24 = sub_4897D0(map)/8
		var rows = map.data.heightInTiles;         // v23 = sub_4261D0(map)
		var camL = cameraX;                        // v25 = sub_446465 (卷动左缘 px)
		var sdx = dx;                              // v11/v9 = sign(a2) — dx 已是 {−1,0,1}
		var sdy = dy;                              // v10/v8 = sign(a3)
		var ax:Int, ay:Int;
		if( mode == 0 ) {
			ax = (sdx << 7) + camL + 160;          // v21
			ay = rows * (3 * sdy + 4);             // v19
		} else {
			ax = (sdx << 7) + Std.int(f.wx / 100);
			ay = 44 * sdy + Std.int(f.wy / 100);
		}
		var col = Std.int(ax / 8);                 // v22
		var row = Std.int(ay / 8);                 // v20
		if( col > 0 ) { if( col >= cols ) col = cols - 2; } else col = 1;
		if( row >= 0 ) { if( row >= rows ) row = rows - 1; } else row = 0;
		var loCell = Std.int((camL + 7) / 8);      // v27
		var radius = 0;                            // v26
		while( true ) {
			var steps = 4 * radius;                // v13
			if( steps == 0 ) steps = 1;
			var cx = col;                          // v16
			var cy = row - radius;                 // v14
			var sx = 1, sy = 1;                    // v18/v17
			var i = 0;
			while( i < steps
				&& (cx < loCell || cx >= loCell + 40 || cx < 1 || cx >= cols - 1
					|| cy < 0 || cy >= rows || !teleportCellOk(cx, cy)) ) {
				cx += sx; cy += sy;
				if( cy == row ) sx = -sx;
				if( cx == col ) sy = -sy;
				i++;
			}
			if( i < steps ) { col = cx; row = cy; return { x: 800 * cx + 400, y: 800 * cy + 400 }; }
			radius++;
			if( radius > cols && radius > rows ) break;
		}
		return { x: col, y: row };                 // LABEL_47: 搜尽返回钳后格号 (未转像素, 忠实)
	}

	/** 瞬移可走格 (sub_4773CC L58890-58895): 非 1020 墙 && 无伤害线 && terrain≠7 — 坑 −1020 不挡。 */
	inline function teleportCellOk(cx:Int, cy:Int):Bool {
		var px = 8 * cx, py = 8 * cy;
		if( map.groundPx(px, py) == kd.stage.StageMap.WALL ) return false;
		if( map.damageFloorAt(px, py) != null ) return false;
		var cell = map.cellOf(px, py);
		return cell == null || cell.terrainType != 7;
	}

	/**
	 * 在指定 X、指定纵深行放置角色 (sub_452E9A 出生行 → sub_48655E → sub_41C432 直写;
	 * 世界 wy = 行值本身)。原版出生安全网 (sub_42532C 螺旋退让): 排除坑、即死坑与伤害地面。
	 */
	public function placeFighterRow(f:Fighter, xPx:Int, depthRow:Int) {
		var wyWant = rowYPx(depthRow);
		if( map != null && map.data != null ) {
			var wpx = fieldWidth();
			var dpx = fieldDepth();
			var maxRadius = 16;
			for( r in 0...maxRadius ) {
				for( dy in -r...(r + 1) ) {
					for( dx in -r...(r + 1) ) {
						if( Math.abs(dx) != r && Math.abs(dy) != r ) continue;
						var curX = xPx + dx * 8;
						var curY = wyWant + dy * 8;
						if( curX < 16 || curX > wpx - 16 || curY < 16 || curY > dpx - 16 ) continue;
						if( isSafeCell(curX, curY) ) {
							var g = map.groundPx(curX, curY);
							f.wx = curX * 100;
							f.wy = curY * 100;
							f.wz = -g * 100;
							f.groundRefPx = g;
							f.airborne = false;
							return;
						}
					}
				}
			}
		}
		f.wx = xPx * 100;
		f.wy = wyWant * 100;
		f.wz = 0;
	}

	// ================= KO 掉落道具 (C +10760 池 40×8; 唯一写入源 = 80 态入口 sub_456A74, 45180-45193) =================
	public var items:Array<{ x:Float, y:Float, z:Int, type:Int, age:Int }> = [];
	/** 特效池 (manager+9608 36B×32, sub_4561A5): x/y=偏移px(有主)或世界x/屏y(无主), param=+28(朝向翻转) */
	public var fx:Array<{ owner:Fighter, type:Int, age:Int, x:Int, y:Int, param:Int }> = [];
	/** 伤害线 flags&0xC 白闪 (sub_451A0A: +2544=1, +2545 计数, 绘 320×176 白/黑) */
	public var floorFlash:Int = 0;
	public var floorFlashTick:Int = 0;

	/**
	 * 战士消滅 (AID 80 tick==1, sub_4097FE 16257-16298): UseItem + 非空中 → 22 类均匀随机掉落。
	 * C 模式门 = {0 故事, 1 対戦, 4 勝抜き} (生存 C3 无掉落) — 复刻编号: 0=対戦, 1=故事, 3=勝抜き,
	 * 4=七面楚歌(生存系) → 门 = {0,1,3}; noHeavy (C mode4 半数剔 8..14) = mode==3 已接。
	 * 其余排除门 (16266-16296): 未开武器数剔 16/17; 无 ≥2 人队伍剔 21。
	 */
	public function onFighterGone(f:Fighter) {
		// 特技 0x82 (130 ねっけつこうは) 队友阵亡属性永久增幅 (sub_467E7D L52342-52353 & sub_42511B L24436-24481)
		for( t in fighters ) {
			if( t != f && !t.dead && t.actionId != Aids.DEAD_GONE && t.team == f.team ) {
				if( t.hasSkill(0x82) || t.hasSkill(130) ) {
					// 基础攻击属性: punch, kick, thw, weapon, wt: + (10 + 25 * stat / 100)
					t.punch += Std.int(10 + 25 * t.punch / 100);
					t.kick += Std.int(10 + 25 * t.kick / 100);
					t.thw += Std.int(10 + 25 * t.thw / 100);
					t.weapon += Std.int(10 + 25 * t.weapon / 100);
					t.wt += Std.int(10 + 25 * t.wt / 100);
					// 防御与机动属性: defense, agl, jmp: + (10 + 25 * stat / 100) / 4
					t.defense += Std.int((10 + 25 * t.defense / 100) / 4);
					t.agl += Std.int((10 + 25 * t.agl / 100) / 4);
					t.jmp += Std.int((10 + 25 * t.jmp / 100) / 4);
					pushFx({ owner: t, type: 15, age: -1, x: 0, y: -24, param: 0 }); // ALL Up!! (Effect01 消息条 15, 条目偏移 0,-24)
					kd.res.SoundBank.playSe("LvUp!!"); // dword_4B9AD4
				}
			}
		}

		if( mode != 0 && mode != 1 && mode != 3 ) return;
		if( !itemSpawn || f.airborne ) return;
		var noHeavy = mode == 3; // C +116==4 勝抜き: rand%2 剔类型 8..14
		var noWeapon = effectiveWeaponCount <= 0;
		var hasDuo = false;
		for( t in fighters ) {
			var n = 0;
			for( t2 in fighters ) if( t2.team == t.team ) n++;
			if( n >= 2 ) hasDuo = true;
		}
		var cand:Array<Int> = [];
		for( k in 0...22 ) {
			var type = k + 1;
			if( noHeavy && k >= 7 && k <= 13 && Rnd.n(2) == 0 ) continue;
			if( noWeapon && (type == 16 || type == 17) ) continue;
			if( !hasDuo && type == 21 ) continue;
			cand.push(type);
		}
		if( cand.length == 0 ) return;
		var xPx = Std.int(f.wx / 100), yPx = Std.int(f.wy / 100);
		var gz = 0;
		if( map != null && map.data != null ) {
			var g = map.groundPx(xPx, yPx);
			if( g != kd.stage.StageMap.PIT && g != kd.stage.StageMap.WALL ) gz = g;
		}
		items.push({ x: f.wx / 100.0, y: f.wy / 100.0, z: gz, type: cand[Rnd.n(cand.length)], age: 0 });
	}

	/** 近距索敌 (sub_456B0D a3=1, 45247-45250): |dx|≤16 |dy|≤5 |dz|≤4, 首个命中即返回 */
	public function findItemNear(f:Fighter) {
		var fx = f.wx / 100.0, fy = f.wy / 100.0, fz = -f.wz / 100.0;
		for( it in items ) {
			if( Math.abs(it.x - fx) <= 16 && Math.abs(it.y - fy) <= 5 && Math.abs(it.z - fz) <= 4 ) return it;
		}
		return null;
	}

	/** 全场搜寻最近道具 (sub_456B0D a3=0, 45210-45240): 按距离取最近掉落物 */
	public function findNearestItem(f:Fighter):Null<{ x:Float, y:Float, z:Int, type:Int, age:Int }> {
		if( items.length == 0 ) return null;
		var fx = f.wx / 100.0, fy = f.wy / 100.0;
		var best = null;
		var bd = 1e9;
		for( it in items ) {
			var d = Math.abs(it.x - fx) + Math.abs(it.y - fy) * 1.5;
			if( d < bd ) {
				bd = d;
				best = it;
			}
		}
		return best;
	}

	/**
	 * 拾取结算 (sub_41E5C9 → 分派器 21036-21204): 效果立即生效 + Click 音 + 条目移除。
	 * v5 = 持特技 0x88 → 效果量 ×2 (21053-21055)。属性字段名按 docs/logic.md §10 (+502 拳/+504 腿/+506 投/+508 武器/+512 防/+514 敏/+516 跳)。
	 */
	public function consumeItem(f:Fighter, it:{ x:Float, y:Float, z:Int, type:Int, age:Int }) {
		var v5 = f.hasSkill(0x88) ? 2 : 1;
		var msg = 0; // 拾取文字条消息号 (sub_41E5C9 v11, L21059-21189 → Effect01 文字格; 21 复活无文字 L21153)
		switch( it.type ) {
			case 1: f.defense += 15 * v5; msg = 2; // DEF Up!!
			case 2: f.agl += 5 * v5; msg = 3; // AGL Up!!
			case 3: { f.kick += 20 * v5; f.agl -= 5 * v5; } msg = 4; // AGL Down!! + KICK Up!!
			case 4: f.kick += 15 * v5; msg = 5; // KICK Up!!
			case 5: f.punch += 15 * v5; msg = 6; // PUNCH Up!!
			case 6: f.thw += 15 * v5; msg = 7; // THROW Up!!
			case 7: // HP ±64v 各 50% (21088-21097) → HP Up!!/Down!!
				var up = Rnd.n(2) == 0;
				f.healHp((up ? 64 : -64) * v5);
				msg = up ? 8 : 9;
			case 8, 9, 10, 11, 12, 13: f.healHp(Std.int(255 * 100 * (it.type - 7) / 7 / 100)); msg = 8; // HP Up!! (21188)
			case 14: // 新鲜度衰减; age<300 另 MaxHP+32 (21213-21234)
				f.healHp(Std.int(255 * Std.int(10 * (480 - it.age) / 48) / 100));
				if( it.age < 300 ) f.maxHp += 32;
				msg = 8;
			case 15: { f.invuln = 600 * v5; f.invulnBlink = true; } msg = 10; // MUTEKI (单条居中; C 10598-10612: +172=600/+177=1/+176 闪烁)
			case 16: f.weapon += 15 * v5; msg = 11; // WEAPON Up!!
			case 17: f.wt += 15 * v5; msg = 12; // WEAPON THROW Up!!
			case 18: { f.punch += 10 * v5; f.kick += 10 * v5; f.thw += 10 * v5; f.weapon += 10 * v5; } msg = 13; // ALL ATTACK Up!!
			case 19: // 3(或开武器数 4)选一 +15 → 对应文字 6/5/7/11 (L21133-21147)
				var k = Rnd.n(effectiveWeaponCount > 0 ? 4 : 3);
				if( k == 0 ) { f.punch += 15 * v5; msg = 6; }
				else if( k == 1 ) { f.kick += 15 * v5; msg = 5; }
				else if( k == 2 ) { f.thw += 15 * v5; msg = 7; }
				else { f.weapon += 15 * v5; msg = 11; }
			case 20: f.jmp += 10 * v5; msg = 14; // JUMP Up!!
			case 21: { // 复活同队 AID==80 死体 (sub_4659A5 51183-51222 满状态重置)
				var deads = fighters.filter(t -> t != f && t.dead && t.actionId == Aids.DEAD_GONE && t.team == f.team);
				if( deads.length > 0 ) { var d = deads[Rnd.n(deads.length)]; d.revive(d.maxHp); }
			}
			case 22: { // 全属性 ±(15/10) 毒/药双效 (21156-21182) → ALL Up!!/Down!!
				var good = Rnd.n(2) == 0;
				var a = good ? 15 : -15;
				var b = good ? 10 : -10;
				f.punch += a; f.kick += a; f.thw += a; f.weapon += a; f.defense += a;
				f.agl += b; f.jmp += b;
				msg = good ? 15 : 16;
			}
		}
		if( msg > 0 ) pushFx({ owner: f, type: msg, age: -1, x: 0, y: -24, param: 0 }); // 气泡 sub_4561A5 (L21200, 偏移 (0,-24))
		kd.res.SoundBank.playSe("Click"); // 21201
		items.remove(it);                 // sub_47F14A (21202)
	}

	/** 特效登记 (sub_4561A5 L37288-37301): C 以 age=−1 入池并立即预跑 sub_4419F6 一拍,
	 *  type1/17 的 age0 偏移变换在**登记当帧**生效 (旧版入池 age0 → 首帧渲染无 −4 偏移, 偏 4px)。
	 *  调用方统一 push age:-1; 预跑即死 (type17 属主非 AID96) 不入池。 */
	public function pushFx(e:{ owner:Fighter, type:Int, age:Int, x:Int, y:Int, param:Int }) {
		if( !stepFx(e) ) fx.push(e);
	}

	/** 特效单步 (sub_4419F6 L37306-37453): ++age; 进入 age0 那一拍做登记初始化
	 *  (type1 x/y −4/−4 = 把 8x8 格心对到偏移点; type17 param!=0 先镜像 x 再 −4/−4)。 */
	function stepFx(e:{ owner:Fighter, type:Int, age:Int, x:Int, y:Int, param:Int }):Bool {
		e.age++;
		if( e.age == 0 ) {
			if( e.type == 1 ) { e.x -= 4; e.y -= 4; }                    // L37315-37329
			else if( e.type == 17 ) { if( e.param != 0 ) e.x = -e.x; e.x -= 4; e.y -= 4; } // L37334-37354
		}
		return switch( e.type ) {
			case 1: e.age >= 6;                                                 // L37327
			case 17: e.age >= 75 || e.owner == null || e.owner.actionId != 96;  // 存活=属主仍 AID96
			case 18: e.age >= 24;                                               // L37355-37363
			case 19: e.age >= 31;                                               // L37364-37380
			case 20: e.age >= 20;                                               // L37381-37385
			default: e.age >= 60;                                               // 文字条 2..16 (L37390-37400)
		};
	}

	/** 特效池逐 tick (sub_4419F6): 每 tick stepFx 一次, 死亡出池 */
	function updateFx() {
		var i = fx.length - 1;
		while( i >= 0 ) {
			if( stepFx(fx[i]) ) fx.splice(i, 1);
			i--;
		}
		if( floorFlash != 0 ) {
			floorFlashTick++;
			if( floorFlashTick >= 4 ) { floorFlash = 0; floorFlashTick = 0; }
		}
	}

	/**
	 * C sub_448929 L41020: 白/黑相位 = (tick/2)&1，0=黑、1=白（tick0 先黑）。
	 * 原版逻辑 tick (L40366) 与渲染帧 (L41028) 各 ++ 一次，阈值 4 → 默认约 3 个可见帧。
	 */
	public static inline function floorFlashWhite(t:Int):Bool return ((t >> 1) & 1) != 0;

	/** 伤害线火花条带白闪起算 (sub_451A0A L43162: +2544=1, +2545=0) */
	public function startFloorFlash() {
		floorFlash = 1;
		floorFlashTick = 0;
	}

	/** 道具逐 tick: 寿命 480, ≥300 起闪烁 (sub_47F04A 62563-62577) */
	function updateItems() {
		var i = items.length - 1;
		while( i >= 0 ) {
			var it = items[i];
			it.age++;
			if( it.age >= 480 ) items.splice(i, 1);
			i--;
		}
	}

	// ---------- 武器/投射物 (委托 BattleWeapons) ----------

	public var weapons:Array<WeaponEnt> = [];
	/** 攻击命中武器位图 (C 斗士 +461+槽, 与 +453..460 同块 memset 清): 攻击段首 memset tick 重获资格 */
	var weaponClaims = new Map<Int, Bool>();

	/** C L50778-50799: preheld weapons occupy slots; ground weapons fill the remainder. */
	public function initWeapons() BattleWeapons.initWeapons(this);

	public function fieldWidth():Int return stage != null ? stage.stageW : 496;
	public function fieldDepth():Int return map != null ? map.depthPx() : 176;

	/** 落穴重生落点 (sub_4259A4 L24736-24750 → sub_4773CC 可走判): x = 屏带
	 *  cameraX+8+rand%303 (px), y = rand%(行数*8) 全纵深; 地面 <1020 且非坑/非伤害线。
	 *  与通用 randomGroundCell (sub_4654DA, x 全图宽) 区分: 落穴重生限视野带内。 */
	public function pitRespawnCell():{ x:Int, y:Int, ground:Int } {
		var rows = map != null && map.data != null ? map.data.heightInTiles : 8;
		var x0 = cameraX + 8;
		for( tries in 0...64 ) {
			var xp = x0 + Rnd.n(303);
			var yp = Rnd.n(rows * 8);
			var c = map != null ? map.cellAt(Std.int(xp / 8), Std.int(yp / 8)) : null;
			var g = map != null ? map.groundPx(xp, yp) : 0;
			if( g == kd.stage.StageMap.PIT || g == kd.stage.StageMap.WALL ) continue;
			if( c != null && c.damageFloorId > 0 ) continue;
			return { x: xp, y: yp, ground: g };
		}
		return { x: cameraX + 160, y: rows * 4, ground: 0 };
	}

	/** 随机合法格 (sub_4654DA 51032: 非坑/墙; 返回 ×100 坐标) */
	public function randomGroundCell():{ x:Int, y:Int } {
		var wpx = fieldWidth(), dpx = fieldDepth();
		for( tries in 0...64 ) {
			var xp = 40 + Rnd.n(wpx - 80);
			var d2 = dpx - 20;
			if( d2 < 1 ) d2 = 1;
			var yp = 10 + Rnd.n(d2);
			var g = map != null && map.data != null ? map.groundPx(xp, yp) : 0;
			if( g != kd.stage.StageMap.PIT && g != kd.stage.StageMap.WALL ) return { x: xp * 100, y: yp * 100 };
		}
		return { x: Std.int(wpx / 2) * 100, y: Std.int(dpx / 2) * 100 };
	}

	/** 地面高度 ×100 (PIT/WALL → -1; 与 Fighter physics 的 groundZ=g*100 同义) */
	public function groundZAt(x:Int, y:Int):Int {
		if( map == null || map.data == null ) return 0;
		var g = map.groundPx(Std.int(x / 100), Std.int(y / 100));
		return (g == kd.stage.StageMap.PIT || g == kd.stage.StageMap.WALL) ? -1 : g * 100;
	}

	public function findWeaponNear(f:Fighter, aerial:Bool, allowLie:Bool = true):WeaponEnt return BattleWeapons.findWeaponNear(this, f, aerial, allowLie);
	public function pickupWeapon(f:Fighter, w:WeaponEnt, aerial:Bool) BattleWeapons.pickupWeapon(f, w, aerial);
	public function equipWeapon(f:Fighter, wtype:Int, power:Int):WeaponEnt return BattleWeapons.equipWeapon(this, f, wtype, power);
	public function dropWeapon(f:Fighter) BattleWeapons.dropWeapon(f);
	public function yamadaWave(f:Fighter, mode:Int) BattleWeapons.yamadaWave(this, f, mode);
	public function throwWeapon(f:Fighter) BattleWeapons.throwWeapon(this, f);
	function weaponHits() BattleWeapons.weaponHits(this);
	function updateWeapons() BattleWeapons.updateWeapons(this);
	function detectWeaponHits() BattleWeapons.detectWeaponHits(this);

	public function tickBattle() {
		// 镜头块位于 C 逻辑 tick 体前部 (sub_448929 L40313, 角色更新前); 结算期冻结 (状态机离开 case 11 后不再进 sub_448929)
		if( !finished ) updateCamera();
		tick++;
		updateItems();
		updateFx();

		// 终局姿势钉位 (sub_41BEBA L20163-20173): 胜队存活成员落地且 +396 使能 (待机/走系) 即强制 81;
		// 全员入姿势才转结算; 结算中每帧再钉 (sub_44B63F L41312)
		if( victoryPending ) pinVictory();

		// 1. 输入采样 + 意图/状态逻辑 (CPU 的 input 由 CpuBrain 填充; sub_402C05)
		// 败者死亡链照常走完 (78/79→80 掉落/消滅, 见下方 finished 早退注释); 胜者由 81 姿势锁输入
		var fi = 0;
		for( f in fighters ) {
			if( f.playerIdx >= 0 && f.input != null && f.brain == null ) {
				// C provider 恒流设备输入 (录制点 = provider 输出), READY/结算锁只门控 fighter 消费侧
				f.input.sample();
				if( inputLock ) f.input.reset();
				// F3 录像: provider 输出 → RLE 流 (sub_4844AE 对偶)
				if( recorder != null && recProvOf != null ) {
					var pi = fi < recProvOf.length ? recProvOf[fi] : -1;
					if( pi >= 0 ) recorder.tick(pi, f.input.rawDir, f.input.rawA, f.input.rawB, f.input.rawC, f.input.rawSel);
				}
			}
			f.tick();
			fi++;
			if( f.catchTimer > 0 ) f.catchTimer--; // +222 接击窗口 (L10801-10811)
		}

		// 2. 状态提交 (sub_408F50: pending → animTick=1 / animTick++ / 帧 tick 逻辑 / 链式提交)
		for( f in fighters ) f.commitState();

		// 3. 被抱同步 + 物理积分/地形碰撞 (sub_4126CE; 落地分派写 pending, 下一 tick 提交)
		// 专用投受害态 (110/111/115) 例外: 约束吸附仅定 x/y, 自身 z/轨迹仍需物理 (C 约束消费在物理内)
		for( f in fighters ) {
			if( f.heldBy != null && !f.needsHeldPhysics() ) continue;   // 抓投锁定位由 syncHeld 处理
			f.syncHeld(map);
			f.physics(map, onFall);
		}
		for( f in fighters ) {
			if( f.carriedBy != null ) f.syncCarried(map);
			if( f.heldBy == null || f.needsHeldPhysics() ) continue;
			f.syncHeld(map);
		}

		// 名次标记 (sub_448929 帧尾): 终局后死亡链仍走 commitState, 78/79→80 消滅定名次须继续,
		// 故置于 finished 早退之前每 tick 更新
		updateRankMarkers();

		// 终局后仍模拟死亡链 (C 78/79 闪烁 80 tick → 80 消滅 + 掉落期间战斗照常走 tick),
		// 只停交互与胜负再判定 (C 结算前胜者仍可行动)
		if( finished ) return;

		// 4. 伤害地面结算 (sub_42455B 站立/倒卧/空中触地路径: 触发掩码 bit0, 每 tick; 击飞弧线自然分隔; READY期豁免)
		if( map != null && map.data != null && !inputLock ) {
			for( f in fighters ) {
				if( f.gone() || f.damageCooldown > 0 || f.actionId == Aids.READY ) continue;
				var groundH = map.groundPx(Std.int(f.wx / 100), Std.int(f.wy / 100));
				if( groundH != kd.stage.StageMap.WALL && groundH != kd.stage.StageMap.PIT && -f.wz > groundH * 100 + 400 ) continue;
				var def = map.damageFloorAt(Std.int(f.wx / 100), Std.int(f.wy / 100));
				if( def != null && (def.flags & 1) != 0 ) f.applyDamageFloor(def);
			}
		}

		// 4.5 关卡机关大炮与弹射陷阱 (sub_41D580:20689 #ETCDATA)
		if( map != null && map.etcData != null && !inputLock ) {
			tickStageEtcData();
		}

		// 4.6 关卡机关攻击判定盒检测 (IDA sub_448929 / sub_474234 / Opcode 42)
		if( stage != null && stage.vm != null && !inputLock ) {
			tickStageAttackBoxes();
		}

		// 5. 攻击判定 (抓持释放已内置于 Fighter.tickState) + 抱持待命结算
		// 段首 memset 扫描: 机推进且段首 tick → 该攻方所有旧命中条目重获再击资格 (C +453[8] 全清)
		armMemsetClaims();
		detectAttacks();
		detectWeaponHits();
		resolveHolds();

		// 5b. 武器/投射物 (C: 命中判定 LABEL_203 40671-40761 → 状态机 sub_4914CC 每tick)
		weaponHits();
		updateWeapons();

		// 6. 队伍全灭顺序 (先灭先记) + 生存模式 CPU 延迟换人
		trackElim();
		for( i in 0...respawnQueue.length ) respawnQueue[i].ticks--;
		var i = respawnQueue.length - 1;
		while( i >= 0 ) {
			var entry = respawnQueue[i];
			if( entry.ticks <= 0 ) {
				respawnQueue.splice(i, 1);
				if( onSurvivalRespawn != null ) onSurvivalRespawn(entry.f);
				entry.f.revive(entry.f.maxHp); // sub_41D697: 1 入场待机态 + +177=1 — 120 tick 内不可行动且本体闪烁, 出口同灭
				placeFighter(entry.f, 60 + Rnd.n((stage != null ? stage.stageW : 496) - 120));
			}
			i--;
		}
		checkFinish();
	}

	// ---------- 战斗结算与冷却槽 (委托 BattleCombat) ----------
	function detectAttacks() BattleCombat.detectAttacks(this);
	function applyHit(atk:Fighter, tgt:Fighter) BattleCombat.applyHit(this, atk, tgt);
	function resolveHolds() BattleCombat.resolveHolds(this);
	function computeDamage(atk:Fighter, tgt:Fighter, atkP:Int):Int return BattleCombat.computeDamage(atk, tgt, atkP);
	function attackPower(f:Fighter):Int return BattleCombat.attackPower(f);
	function defenseStat(t:Fighter, atkAid:Int = 0):Int return BattleCombat.defenseStat(t, atkAid);
	function armMemsetClaims() BattleCombat.armMemsetClaims(this);
	public function blockHitPair(atk:Fighter, tgt:Fighter) BattleCombat.blockHitPair(this, atk, tgt);
	function claimHit(atk:Fighter, tgt:Fighter):Bool return BattleCombat.claimHit(this, atk, tgt);
	function isMemsetTick(atk:Fighter):Bool return BattleCombat.isMemsetTick(atk);
	function cooldownOf(atk:Fighter):Int return BattleCombat.cooldownOf(atk);
	function hitType(atk:Fighter):Int return BattleCombat.hitType(atk);

	/**
	 * 个人名次标记 (manager+13052+槽; 计数器 +13043, sub_448929 帧尾 L40933-40950 + 胜者 L40840-40861):
	 * AID==80 消滅即排队, 同 tick 批量扣减计数器后取值定名次 → 最先死=人数位、同 tick 多死共享名次;
	 * 仅剩一队时存活成员写 1 = 胜捷标记 (存活胜者 HUD 确显「1位」, L38448 无 mode==2 特判)。
	 * 生存模式不参与 (HUD 显示门 mode!=3); 中途入场计数 +1 由 addFighter 维持。
	 */
	public function updateRankMarkers() {
		if( survivalMode ) return;
		if( rankCounter == 0 ) rankCounter = fighters.length + 1;
		var k = 0;
		for( f in fighters ) if( f.actionId == Aids.DEAD_GONE && f.rankMarker == 0 ) k++;
		if( k > 0 ) {
			rankCounter -= k;
			for( f in fighters ) if( f.actionId == Aids.DEAD_GONE && f.rankMarker == 0 ) f.rankMarker = rankCounter;
		}
		var teams = new Map<Int, Bool>(), aliveTeams = new Map<Int, Bool>();
		for( f in fighters ) {
			teams.set(f.team, true);
			if( !f.gone() ) aliveTeams.set(f.team, true);
		}
		if( Lambda.count(aliveTeams) == 1 && Lambda.count(teams) > 1 ) {
			for( f in fighters ) {
				if( !f.gone() && f.rankMarker == 0 ) f.rankMarker = 1;
			}
			var nextRank = 2;
			for( f in fighters ) {
				if( f.team != winnerTeam && f.rankMarker == 0 ) {
					f.rankMarker = (rankCounter > 1) ? (rankCounter - 1) : nextRank;
				}
			}
		}
	}

	/** 队伍全灭顺序 (原版 +13044 名次判定 sub_448929 L40763-40863) */
	function trackElim() {
		var alive = new Map<Int, Bool>();
		for( f in fighters )
			if( !f.gone() ) alive.set(f.team, true);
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

	/**
	 * 镜头每逻辑 tick 更新 (C sub_448929 L40313-40365): 无目标点/无插值——统计屏幕左右 80px
	 * 带内 (sx<80 / sx>240) 朝外侧移动者的平均**实际位移**并直接平移。驱动量是物理里重算的
	 * +388 = 上一 tick 实际整数位移×100 (L17313-17316), 不是指令速度 — 用指令速度且 <100 定点
	 * 截断后走路恒 0px/tick, 角色会走出屏幕 (2026-09 勘误, 复刻用 dispX 像素值等价)。
	 * 有人贴死边 (sx≤8 → 左 / sx≥311 → 右, L40330-40338) 时该向禁动 (L40362 旗标门)。
	 * 消滅态(+432==80)除外, 78/79 濒死飞行仍计入 (L40325-40327)。
	 * 生存模式 (原版 +116==3 = 3=生存, 复刻 mode==2) 仅 0 号槽驱动 (L40323 循环条件)。
	 */
	public function updateCamera() {
		if( stage == null || stage.stageW <= 0 || fighters.length == 0 ) return;
		var sum = 0, n = 0, hitL = false, hitR = false;
		for( i in 0...fighters.length ) {
			if( mode == 2 && i > 0 ) break;
			var f = fighters[i];
			if( f.actionId == Aids.DEAD_GONE ) continue; // 仅排除消滅 80; 78/79 仍驱动镜头
			var sx = Std.int(f.wx / 100) - cameraX;
			if( sx <= 8 ) hitL = true;
			else if( sx >= 311 ) hitR = true;
			var vx = f.dispX; // 实际位移 px/tick (C +388/100)
			if( (sx < 80 && vx < 0) || (sx > 240 && vx > 0) ) {
				if( vx > 80 ) vx = 80;
				else if( vx < -80 ) vx = -80;
				sum += vx;
				n++;
			}
		}
		if( n > 0 ) {
			var avg = Std.int(sum / n);
			if( (avg >= 0 || !hitR) && (avg <= 0 || !hitL) )
				setScroll(cameraX + avg + Std.int(viewW / 2)); // avg 已是像素 (C ×100 定点两次截断的等价式)
		}
		stage.scrollX = cameraX;
	}

	/** 卷动写入钳位 (sub_486947 66276 模式 1): [0, 场宽−viewW]; a3=0 的无钳位路径是剧情脚本专用 */
	function setScroll(centerPlus:Int) {
		var half = Std.int(viewW / 2);
		if( centerPlus <= half ) cameraX = 0;
		else if( centerPlus + half < stage.stageW ) cameraX = centerPlus - half;
		else cameraX = stage.stageW - viewW;
	}

	/** 开打初值: 居中 (sub_488CCB L67274 scroll = +312 − 160); StartPos 覆写 +312 */
	public function initCamera() {
		if( stage == null || stage.stageW <= 0 ) return;
		cameraX = 0;
		var center = Std.int(stage.stageW / 2);
		if( stage.objData != null && stage.objData.startPos != 0 ) center = stage.objData.startPos;
		setScroll(center);
		stage.scrollX = cameraX;
	}

	// ---------- 索敌与合体技调度 (委托 BattleTargets) ----------
	public function findGrabTarget(f:Fighter):Fighter return BattleTargets.findGrabTarget(this, f);
	public function findDashGrabTarget(f:Fighter):Fighter return BattleTargets.findDashGrabTarget(this, f);
	public function findDashIntercept(f:Fighter):Fighter return BattleTargets.findDashIntercept(this, f);
	public function findBendTarget(f:Fighter):Fighter return BattleTargets.findBendTarget(this, f);
	public function findLiftTarget(f:Fighter):Fighter return BattleTargets.findLiftTarget(this, f);
	public function findPoundTarget(f:Fighter):Fighter return BattleTargets.findPoundTarget(this, f);
	public function findAnmaTarget(f:Fighter):Fighter return BattleTargets.findAnmaTarget(this, f);
	function findDownedStrikeTarget(f:Fighter, anma:Bool):Fighter return BattleTargets.findDownedStrikeTarget(this, f, anma);
	public function findClimbTarget(f:Fighter):Fighter return BattleTargets.findClimbTarget(this, f);
	public function findPantingTarget(f:Fighter):Fighter return BattleTargets.findPantingTarget(this, f);
	public function findCombinePartner(f:Fighter):Null<Fighter> return BattleTargets.findCombinePartner(this, f);
	public function inviteCombine(inviter:Fighter, kind:Int):Null<Fighter> return BattleTargets.inviteCombine(this, inviter, kind);
	public function cancelCombineInvite(inviter:Fighter) BattleTargets.cancelCombineInvite(this, inviter);
	public function startCombineLift(carrier:Fighter, rider:Fighter):Bool return BattleTargets.startCombineLift(this, carrier, rider);
	public function clearHitMarks(atk:Fighter) BattleTargets.clearHitMarks(this, atk);
	function combineHitMarked(atk:Fighter, tgt:Fighter):Bool return BattleTargets.combineHitMarked(this, atk, tgt);
	public function pickCombineTarget(f:Fighter):Null<Fighter> return BattleTargets.pickCombineTarget(this, f);
	public function findMorphTarget(f:Fighter):Null<Fighter> return BattleTargets.findMorphTarget(this, f);
	public function findNearestEnemy(f:Fighter):Null<Fighter> return BattleTargets.findNearestEnemy(this, f);

	/** 投技/抓持释放全部内置于 Fighter.tickState (57/58 TY 计时, 182 tick21, 59/60 受害者脚本) */

	/**
	 * 终局胜利姿势钉位 (sub_41BEBA L20163-20173 + sub_448929 L40840-40861):
	 * +428==81 → 已入姿势; +392!=0 (空中) 或 +396==0 (输入使能关 = 攻击/受击/奔跑中) → 排队失败本帧不结束;
	 * 否则 +432=81、+444=0。全部胜队存活成员入姿势才 finished → 结算 (复刻等价 +396 = 地面待机/走系状态)。
	 * 600 tick 兜底防软锁 (原版理论上可无限重试, 复刻取防御上限)。
	 */
	static function victoryTargetTick(f:Fighter):Int {
		if( f.bossType == 1 ) return 20;
		return switch( f.type ) {
			case 1: 25;
			case 2: 32;
			case 3: 24;
			case 4: 38;
			default: 25;
		};
	}

	function pinVictory() {
		Battle.inputLock = true;
		var allReady = true;
		for( f in fighters ) {
			if( f.team != winnerTeam || f.gone() ) continue;
			if( f.actionId != Aids.VICTORY ) {
				if( !f.airborne ) {
					if( f.actionId != Aids.IDLE && f.actionId != Aids.IDLE_WINK && f.actionId != Aids.IDLE_LOOK ) {
						f.dropHeld();
						f.velX = 0;
						f.velY = 0;
						f.setStateHard(Aids.IDLE);
					}
					f.setState(Aids.VICTORY);
					f.velX = 0;
					f.velY = 0;
				}
				allReady = false;
			} else {
				// 胜者重击大叫: 等待流派专属重击挥拳动作播完并进入大叫定格帧 (Frame 69) 且定格稳定
				var targetT = victoryTargetTick(f);
				if( f.animTick < targetT + 15 ) {
					allReady = false;
				}
			}
		}
		victoryWait++;
		if( !finished && (allReady || victoryWait > 120) ) {
			finished = true;
			if( onFinish != null ) onFinish(winnerTeam);
		}
	}

	public function checkFinish() {
		if( survivalMode ) {
			var playerAlive = false;
			for( f in fighters ) if( f.team == 0 && !f.gone() ) playerAlive = true;
			if( !playerAlive ) {
				finished = true;
				winnerTeam = 1;
				if( onFinish != null ) onFinish(winnerTeam);
			}
			return;
		}
		// 原版 sub_448929 L40812-40828 的队伍计数: 只把 **状态 80 (消滅)** 的 fighter 排除在外
		// (`GetSchedulerProxy(...) != 80`)。死亡闪烁 78/79 仍计入"在场", 因此败者闪烁期间
		// 队伍数仍 >=2 → sub_41BEBA（胜者重击大叫）不会被调用, 必须等闪烁走完进 80 才起姿势。
		var teams = new Map<Int, Bool>();
		var aliveTeams = new Map<Int, Bool>();
		for( f in fighters ) {
			teams.set(f.team, true);
			if( f.actionId != Aids.DEAD_GONE ) aliveTeams.set(f.team, true);
		}
		if( !victoryPending && Lambda.count(aliveTeams) == 1 && Lambda.count(teams) > 1 ) {
			// C 不直接结算: 胜队存活成员逐帧强制胜利姿势 (sub_41BEBA), 全员入 81 才 sub_44B5EF 转 12
			// (L40840-40861 任一排队失败 → v40=0 本帧不结束, 下帧重试)
			victoryPending = true;
			for( k in aliveTeams.keys() ) winnerTeam = k;
			// 胜负决出立即封锁所有玩家输入 (sub_41BEBA 首行置 +178 = 0)
			Battle.inputLock = true;
			for( f in fighters ) {
				if( f.input != null ) f.input.reset();
				// 战斗结束终止所有存活人物目前的动作到站立待机，清除持人/倒地状态，防止卡死
				if( !f.gone() && f.actionId != Aids.DEAD_PRONE && f.actionId != Aids.DEAD_SUPINE ) {
					f.dropHeld();
					f.mountTarget = null;
					f.steppedBy = null;
					f.carriedBy = null;
					f.holdPartner = null;
					f.liftTarget = null;
					f.holding = null;
					f.heldBy = null;
					f.holdPending = null;
					if( !f.airborne ) {
						f.velX = 0;
						f.velY = 0;
						f.decX = 0;
						f.decY = 0;
						f.setStateHard(Aids.IDLE);
					}
				}
			}
		} else if( Lambda.count(aliveTeams) == 0 ) {
			finished = true;
			winnerTeam = -1; // 平局
			if( onFinish != null ) onFinish(-1);
		}
	}

	// ---------- 关卡机关与攻击盒 (委托 BattleStageHazards) ----------
	function tickStage12Balls() BattleStageHazards.tickStage12Balls(this);
	function tickStageEtcData() BattleStageHazards.tickStageEtcData(this);

	public static inline function intersect(a:{ l:Float, t:Float, r:Float, b:Float }, b:{ l:Float, t:Float, r:Float, b:Float }):Bool {
		return a.l < b.r && a.r > b.l && a.t < b.b && a.b > b.t;
	}

	/**
	 * 胜队存活人数 (对应原版 this + 2524 + 2546, 见 L38827-38842 / L41196)。
	 * 原版在开战时对每个出战 fighter 执行 ++*(this + 队伍槽 + 2546), 故该字节 = 该队参战人数;
	 * WIN 文本据此区分「1P WIN!!」(单人) 与「1P TEAM WIN!!」(多人, L41363-41369)。
	 */
	public function survivorCount(team:Int):Int {
		if( team < 0 ) return 0;
		var n = 0;
		for( f in fighters ) if( f.team == team && !f.gone() ) n++;
		return n;
	}

	/** 该队参战总人数 (原版 +2546 的等价: 进场 fighter 数, 不剔除已败者)。 */
	public function teamSize(team:Int):Int {
		if( team < 0 ) return 0;
		var n = 0;
		for( f in fighters ) if( f.team == team ) n++;
		return n;
	}

	function stageBoxDamage(f:Fighter, box:kd.parsers.Types.StageAttackBox, dir:Int):Int return BattleStageHazards.stageBoxDamage(this, f, box, dir);
	public function tickStageAttackBoxes() BattleStageHazards.tickStageAttackBoxes(this);
}
