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
	var lastHit:Map<String, { serial:Int, until:Int, armed:Bool, atkIdx:Int }> = new Map();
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

	// ---------- 武器/投射物 (manager+7524 每槽 196B; sub_4914CC/sub_49507B; 2026-09 逆向) ----------

	public var weapons:Array<WeaponEnt> = [];

	/** C L50778-50799: preheld weapons occupy slots; ground weapons fill the remainder. */
	public function initWeapons() {
		weapons = [for( w in weapons ) if( w.state == WeaponEnt.HELD ) w];
		// C raises the runtime slot count after the replay header records the configured count.
		initialHeldWeaponCount = weapons.length;
		var n = weaponCount;
		for( i in weapons.length...n ) weapons.push(WeaponEnt.spawnInitial(this));
	}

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

	/** 武器索敌 (sub_464229 50562): 躺地 |dx|≤800/|dy|≤500/|dz|≤600; 飞行(2/5, 球含3) |dx|≤1600/|dz|≤2400; 取最近。
	 *  allowLie=false (斗士空中, sub_425D30 门 L50606) 时跳过躺地武器 */
	public function findWeaponNear(f:Fighter, aerial:Bool, allowLie:Bool = true):WeaponEnt {
		var best:WeaponEnt = null, bd = 0x7fffffff;
		for( w in weapons ) {
			if( !w.active ) continue;
			if( w.state == WeaponEnt.LIE && !allowLie ) continue;
			var flying = w.state == WeaponEnt.FLY || w.state == WeaponEnt.HOVER || (w.wtype == 12 && w.state == WeaponEnt.ROLL);
			if( w.state != WeaponEnt.LIE && !flying ) continue;
			if( flying && !aerial && w.state != WeaponEnt.ROLL ) continue; // 飞行武器只有空中能接
			var lim = flying && w.state != WeaponEnt.ROLL;
			var dx = f.wx - w.x, dy = f.wy - w.y, dz = f.wz - w.z;
			if( Math.abs(dx) > (lim ? 1600 : 800) || Math.abs(dy) > 500 || Math.abs(dz) > (lim ? 2400 : 600) ) continue;
			var d = dx * dx + dy * dy + dz * dz;
			if( d < bd ) { bd = d; best = w; }
		}
		return best;
	}

	/** 拾取/接管 (L11017-11043 + sub_41F24C 21538): 地面 SA=28+WeaponGet; 空中接 Tsukami+吸动量;
	 *  末尾 sub_491639 (L71330-71348): state=1、+172/+168 清、三轴速度清 */
	public function pickupWeapon(f:Fighter, w:WeaponEnt, aerial:Bool) {
		w.state = WeaponEnt.HELD;
		w.holder = f;
		w.thrown = false;
		w.hitOk = false;
		w.variant = 0; // +22 拾取清零 (L74523, type9/10 落地残量到此为止)
		w.vx = w.vy = w.vz = 0;
		w.ax = w.ay = w.az = 0;
		w.dir = f.facing > 0 ? 1 : 0;
		f.catchTimer = 0; // 接击窗口清零 (sub_41F24C L21543)
		f.heldWeapon = w;
		f.holdWeapon = true;
		f.pickups += f.hasSkill(0x88) ? 2 : 1; // +598 拾取计数 (sub_41E5C9 L21056; 特技0x88 双倍)
		// 接器动量 (L21551-21577): 逐轴非零门 — 空中 → velX+=wvx/velY+=wvy 且 velZ=0+gravity=30;
		// 地面 → bufX=wvx decX=-wvx/10 / bufY=wvy decY=-wvy/10 (接后滑行)
		if( aerial ) {
			if( w.vx != 0 ) { f.velX += w.vx; f.velZ = 0; f.gravity = 30; }
			if( w.vy != 0 ) { f.velY += w.vy; f.velZ = 0; f.gravity = 30; }
			kd.res.SoundBank.playSe("Tsukami");
		} else {
			if( w.vx != 0 ) { f.bufX = w.vx; f.decX = -Std.int(w.vx / 10); }
			if( w.vy != 0 ) { f.bufY = w.vy; f.decY = -Std.int(w.vy / 10); }
			f.setState(Aids.PICKUP_WEAPON);
			kd.res.SoundBank.playSe("WeaponGet");
		}
	}

	/** 勝抜き候补持武继承出场 (C 候补记录 +10/+11): 直接生成 HELD 武器挂到手上,
	 *  不经 pickupWeapon 的拾取动作与音效。power 为 +190 原始字节直写。 */
	public function equipWeapon(f:Fighter, wtype:Int, power:Int):WeaponEnt {
		var w = new WeaponEnt(this);
		w.active = true;
		w.state = WeaponEnt.HELD;
		w.wtype = wtype;
		w.power = power;
		w.holder = f;
		w.x = f.wx; w.y = f.wy; w.z = f.wz;
		w.frame = WeaponEnt.heldFrame(wtype, 7);
		w.dir = f.facing > 0 ? 1 : 0;
		f.heldWeapon = w;
		f.holdWeapon = true;
		weapons.push(w);
		return w;
	}

	/** 掉武器 (sub_41F6DE 21705 + sub_494979 L72602-29): +12=+16=3, +172=1, +152=30, 清 vx/vy/vz, 不写 z —
	 *  从手高直落, 落地走同一弹跳链 (门只看 +172)。type2/13 预置 +76=3、type3 +76=4 → 弹后躺地不转持续滚。
	 *  +168=0 → 不参与命中 (接击 +172 窗仍可空中接住)。 */
	public function dropWeapon(f:Fighter) {
		var w = f.heldWeapon;
		if( w == null ) return;
		f.heldWeapon = null;
		f.holdWeapon = false;
		w.holder = null;
		w.state = WeaponEnt.ROLL;
		w.roll = switch( w.wtype ) {
			case 2, 13: 3;
			case 3: 4;
			default: 0;
		};
		w.thrown = true;
		w.hitOk = false;
		w.bounces = 0;
		w.phase = 0;
		w.x = f.wx; w.y = f.wy; // +96/100 = 持有者 x/y 快照
		// 不写 z: 保持被持锚点高度 (C L72602-20 无 +104 写点)
		w.vx = 0;
		w.vy = 0;
		w.vz = 0;
		w.ax = 0;
		w.ay = 0;
		w.az = 30; // +152=30 (L72628)
	}

	/** やまだのじゅつ 悬浮弹射体驱动 (sub_464C06 L50868 遍历 +494D01 L72700):
	 *  mode0 (AID94 入场 tick1, L31494): 占用槽中「场内躺地」(+12==0 && +96/100>=0, 场外 park 负坐标滤掉)
	 *        → +56=f, +12=+16=5 HOVER, +156=0/+76=0/+128=0/+152=0, 非爆弾系 +80=0;
	 *  mode1 (AID176 入场 tick1, L31501): f 的悬浮武器 → +12=+16=2 FLY,
	 *        速度 = (目标坐标−弹体坐标−{0,0,800})/(rand%10+5) 即 5..14 tick 到位、瞄准点高目标 8px,
	 *        +144/148/152=0 无重力匀速直线, +192 = 武投(+510 getter 含 0x82/0x8C)×+190/100+50
	 *        (byte_4B999A≥4 再 ÷count>>2, 钳 0xFFFF), +194=0/+195=5, +172=1/+168=1, +76=0/+156=0/+180=0,
	 *        爆弾系 +84<0 时装引信 rand%300+300 并快照 +80, memset +181 且登己槽免疫;
	 *        无合格目标 → mode2;
	 *  mode2 (受害打断 L12327 / HOVER 自检 L74262): 悬浮武器 → +16=+12=2, +76=255, +152=30, +168=0,
	 *        原地失速坠落 (无伤害; +172 残留=1 坠落途中仍可被接)。 */
	public function yamadaWave(f:Fighter, mode:Int) {
		for( w in weapons ) {
			if( !w.active ) continue; // unknown_libname_22 = +4 槽占用
			if( mode == 0 ) {
				if( w.state == WeaponEnt.LIE && w.x >= 0 && w.y >= 0 ) {
					w.holder = f;
					w.state = WeaponEnt.HOVER;
					w.phase = 0; w.roll = 0;
					w.vz = 0; w.az = 0;
					if( !WeaponEnt.isBomb(w.wtype) ) w.timer = 0;
				}
			} else if( mode == 1 ) {
				if( w.state == WeaponEnt.HOVER && w.holder == f ) {
					var t = randomTarget(f);
					if( t == null ) { releaseHoverWeapon(w); continue; }
					var div = Rnd.n(10) + 5;
					w.vx = Std.int((t.wx - w.x) / div);
					w.vy = Std.int((t.wy - w.y) / div);
					w.vz = Std.int((t.wz - w.z - 800) / div);
					w.ax = 0; w.ay = 0; w.az = 0; // 匀速直线 (无追踪无重力)
					w.state = WeaponEnt.FLY;
					var d7 = Std.int(f.wtVal() * w.power / 100) + 50;
					if( weapons.length >= 4 ) d7 = Std.int(d7 / (weapons.length >> 2));
					w.dmg = d7 > 0xFFFF ? 0xFFFF : d7;
					w.hitType = 0;
					w.kType = 5;
					w.phase = 0; w.bounces = 0;
					w.thrown = true; w.hitOk = true; w.roll = 0;
					if( WeaponEnt.isBomb(w.wtype) ) {
						if( w.fuse < 0 ) { w.fuse = 300 + Rnd.n(300); w.fuseSnap = w.fuse; }
					} else w.timer = 0;
					for( i in 0...w.hitReg.length ) w.hitReg[i] = false;
					var fi = fighters.indexOf(f);
					if( fi >= 0 && fi < w.hitReg.length ) w.hitReg[fi] = true; // +181[owner 槽]=1
					w.thrower = f;
					w.flashKind = 0; w.shootFlash = false; // +71=0
				}
			} else if( w.state == WeaponEnt.HOVER && w.holder == f ) {
				releaseHoverWeapon(w);
			}
		}
	}

	/** sub_464AC9 (L50827-50862): 随机合格目标 (非最近) — 排除自身/消滅链/+177 无敌;
	 *  みかたどうし(friendlyFire) ON 时队友也可中, 否则仅异队。无候选 → null。 */
	function randomTarget(f:Fighter):Null<Fighter> {
		var cand:Array<Fighter> = [];
		for( t in fighters ) {
			if( t == f || t.gone() || t.invuln > 0 ) continue;
			if( !friendlyFire && t.team == f.team ) continue;
			cand.push(t);
		}
		return cand.length == 0 ? null : cand[Rnd.n(cand.length)];
	}

	/** mode2 释放 (sub_494D01 a3==2 支): 悬浮武器失速坠落成无害道具。 */
	function releaseHoverWeapon(w:WeaponEnt) {
		w.state = WeaponEnt.FLY;
		w.phase = 0;
		w.roll = 255;
		w.az = 30;
		w.hitOk = false;
		w.bounces = 0;
	}

	/** 投出 (143/171..198 释放 tick → sub_4917E7 71392); WP12 定向投选面前最近敌人 */
	public function throwWeapon(f:Fighter) {
		var w = f.heldWeapon;
		if( w == null ) return;
		f.heldWeapon = null;
		f.holdWeapon = false;
		w.track = null;
		if( !f.airborne && w.wtype == 12 && f.hasSkill(0x85) ) {
			var best:Fighter = null, bd = 0x7fffffff;
			for( t in fighters ) {
				if( t == f || t.gone() || t.team == f.team ) continue;
				// 面前前方 (L27773/27901)
				if( (f.facing > 0 && t.wx < f.wx) || (f.facing < 0 && t.wx > f.wx) ) continue;
				var d = Std.int(Math.abs(t.wx - f.wx)) + Std.int(Math.abs(t.wy - f.wy));
				if( d < bd ) { bd = d; best = t; }
			}
			w.track = best;
		}
		w.throwFrom(f, f.actionId);
	}

	/**
	 * 武器攻击框 (sub_491709 i=0: WeaponCG[+20+(s8)+22] 帧攻击矩形 = 文件第 1 矩形, 加载器入 +4 槽 L70919-70922)。
	 * 内存帧矩形按朝向双槽 (+32×facing), 素材朝左基准 → 朝右镜像 (同 Fighter.attackBox 规则); 世界位 = 武器 x/z 平移。
	 */
	/**
	 * 武器攻击框 (sub_491709 i=0: WeaponCG[+20+(s8)+22] 帧攻击矩形 = 文件第 1 矩形, 加载器入 +4 槽 L70919-70922)。
	 * 内存帧矩形按朝向双槽 (+32×facing), 素材朝左基准 → 朝右镜像 (同 Fighter.attackBox 规则); 世界位 = 武器 x/z 平移。
	 */
	function weaponHitBox(w:WeaponEnt):Null<{ l:Float, t:Float, r:Float, b:Float }> {
		var fi = w.frame + w.variant;
		if( fi < 0 || fi >= kd.res.Assets.weaponCg.length ) return null;
		var hb = kd.res.Assets.weaponCg[fi].hitBox;
		if( hb.right - hb.left <= 0 || hb.bottom - hb.top <= 0 ) return null;
		var right = w.dir == 1;
		var l = right ? -hb.right : hb.left;
		var r = right ? -hb.left : hb.right;
		return { l: w.x / 100.0 + l, t: w.z / 100.0 + hb.top, r: w.x / 100.0 + r, b: w.z / 100.0 + hb.bottom };
	}

	/**
	 * 武器受击框 (sub_466BEC L51859 → sub_49530B → sub_47EE60: WeaponCG[+20+(s8)+22] 帧受击矩形 = 文件第 2 矩形,
	 * 加载器入 +68 槽 L70921-70922; 朝向镜像规则同攻击框)。场上仅偏大重型武器 (type8 木箱, type9 垃圾桶,
	 * type10 铁箱, type13 大炸弹) 在躺地/移动帧拥有非零受击框 (如帧 72/84/99/183)。
	 */
	function weaponHurtBox(w:WeaponEnt):Null<{ l:Float, t:Float, r:Float, b:Float }> {
		var fi = w.frame + w.variant;
		if( fi < 0 || fi >= kd.res.Assets.weaponCg.length ) return null;
		var db = kd.res.Assets.weaponCg[fi].damageBox;
		if( db.right - db.left <= 0 || db.bottom - db.top <= 0 ) return null;
		var right = w.dir == 1;
		var l = right ? -db.right : db.left;
		var r = right ? -db.left : db.right;
		return { l: w.x / 100.0 + l, t: w.z / 100.0 + db.top, r: w.x / 100.0 + r, b: w.z / 100.0 + db.bottom };
	}

	static function boxHit(a:{ l:Float, t:Float, r:Float, b:Float }, b:{ l:Float, t:Float, r:Float, b:Float }):Bool {
		return a.l < b.r && b.l < a.r && a.t < b.b && b.t < a.b;
	}

	/**
	 * 武器→斗士扫描 (LABEL_203 40671-40761; sub_494209 武器门 L72310-72320):
	 * 活跃 + state∈{2,8}(7 未建模) + +168≠0 → 逐斗士: 命中位图 → 接击支(+222窗+空中+非爆+方向门+矩形) →
	 * 命中支(无敌+177门 + sub_464550 矩形 AABB + 深度门 |Δy|/100 ≤ +195)。伤害 = 4×+192/防 (背袭×85%, 爆炸直读)。
	 */
	function weaponHits() {
		for( w in weapons ) {
			if( !w.active ) continue;
			if( w.state != WeaponEnt.FLY && w.state != WeaponEnt.BOOM && w.state != WeaponEnt.KNOCK ) continue;
			if( !w.hitOk && w.state != WeaponEnt.KNOCK ) continue; // +168: 刚重生天降 (L74281 只置 +172) 不参与命中/接击
			var wb = weaponHitBox(w);
			for( i in 0...fighters.length ) {
				if( i >= w.hitReg.length ) break;
				var f = fighters[i];
				if( f.gone() || f == w.thrower || w.hitReg[i] || f.invuln > 0 ) continue;
				// 接击支 (L40681-40691): +222 A键窗口 + 武器空中(+172) + 非爆炸 + 方向门 → sub_4238DE 接住收编
				if( w.state == WeaponEnt.FLY && w.thrown && f.catchTimer > 0 ) {
					// 方向门 (L40683-40685 有符号 vx): vx==0 恒可接; 朝右要 vx≤0 / 朝左要 vx≥0 — 只接朝自己飞来的
					var toward = w.vx == 0 || (f.facing > 0 ? w.vx <= 0 : w.vx >= 0);
					var fb0 = f.hurtBox();
					if( toward && wb != null && fb0 != null && Math.abs(f.wy - w.y) <= w.kType * 100 && boxHit(wb, fb0) ) {
						w.hitReg[i] = true;
						pickupWeapon(f, w, true);
						continue;
					}
				}
				var fb = f.hurtBox();
				if( wb == null || fb == null ) continue;
				if( Math.abs(f.wy - w.y) > w.kType * 100 ) continue; // 深度门: +195 投出=5 爆炸=16 (sub_4264F0 L25177)
				if( !boxHit(wb, fb) ) continue; // sub_464550 x/z AABB (L50724-50727)
				// 爆炸: 倒地者免疫 (v67 != 8 门, L40690), 伤害 = +192 直读不除防御
				if( w.state == WeaponEnt.BOOM && f.actionId >= Aids.HELD_FRONT && f.actionId <= Aids.HELD_SIDE2 ) continue;
				w.hitReg[i] = true;
				var dmg:Int;
				if( w.state == WeaponEnt.BOOM ) {
					dmg = w.dmg;
				} else {
					var d = defenseStat(f);
					if( (w.vx > 0 ? 1 : -1) == f.facing ) d = Std.int(d * 85 / 100); // 背袭: 弹从背后追上
					if( d <= 0 ) d = 1;
					dmg = Std.int(4 * w.dmg / d);
					if( dmg <= 0 ) dmg = 1;
				}
				f.hitsTaken++; // C 40754: weapon collision calls only the target callback.
				f.hurt(dmg, w.thrower != null ? w.thrower : f, w.hitType);
				if( w.variantAid == 190 && w.upperHit == 0 ) {
					w.upperHit = 1;
					w.vx = Std.int(w.vx / 2);
					w.az = -60;
				}
				// 命中反弹 (L40760 sub_494257(·,0,0,1) → sub_494754 L72430-72433 + 调用方续写 vx/=2、vy/=2):
				// 净效果 vx=−vx/4、vy=/4、vz=/2、+168=0; 类型尾 roll 映射 → 滚中轮胎下 tick 起跳 → 触地链全停
				if( w.state == WeaponEnt.FLY ) {
					if( !w.piercing ) {
						w.knockBounce();
						w.vx = Std.int(w.vx / 2);
						w.vy = Std.int(w.vy / 2);
					}
				} else if( w.state == WeaponEnt.KNOCK ) {
					w.vx = Std.int(w.vx / 2);
					w.vy = Std.int(w.vy / 2);
					if( Math.abs(w.vx) >= 100 ) {
						w.vx = (w.vx > 0 ? 100 : -100);
						w.vz = -300;
						w.az = 30;
						w.state = WeaponEnt.FLY;
						w.thrown = true;
						w.bounces = 0;
					}
				}
			}
		}
	}

	/** 逐 tick 武器状态机 (sub_4914CC) + 全丢重生 (L40390-40401/74474-74486) */
	function updateWeapons() {
		var lost = 0;
		for( w in weapons ) {
			w.update();
			if( w.active && w.state == WeaponEnt.LIE && (w.x < 0 || w.y < 0 || groundZAt(w.x, w.y) < 0) ) lost++;
		}
		if( weapons.length > 0 && lost >= weapons.length )
			for( w in weapons )
				if( w.active && w.state == WeaponEnt.LIE ) w.toRespawn();
	}

	/** 攻击命中武器位图 (C 斗士 +461+槽, 与 +453..460 同块 memset 清): 攻击段首 memset tick 重获资格 */
	var weaponClaims = new Map<String, Bool>();

	/**
	 * 攻击命中场上武器 (sub_448750 攻击结算 k==1 支 L40501-40659; 矩形 sub_466BEC = 攻方当前攻击帧矩形 ×
	 * 武器矩形 + 纵深 |Δwy|≤攻方判定深度): 方向按攻方/武器相对位置 (相等取朝向); 伤害 = 攻方 +240 攻击力
	 * (不除防御); 攻方侧仅 +461+槽 命中登记 (sub_407756 a4=1 L12403-12406) — 无硬直无 hitstop, 不影响
	 * 同招继续命中斗士; 武器侧 sub_494257 → state7 被打飞 (vx=10×伤害 钳 [100,2000], 挑空属性 5 → 上抛)。
	 */
	function detectWeaponHits() {
		for( ai in 0...fighters.length ) {
			var atk = fighters[ai];
			if( atk.gone() ) continue;
			var ab = atk.attackBox();
			if( ab == null ) continue;
			for( mi in 0...weapons.length ) {
				var w = weapons[mi];
				if( !w.active ) continue;
				if( w.state == WeaponEnt.HELD || w.state == WeaponEnt.RESPAWN || w.state == WeaponEnt.BOOM ) continue;
				var ckey = ai + ":" + mi;
				if( weaponClaims.get(ckey) == true ) continue; // 本攻击已登记 (sub_4753F0 = +461+m)
				var wb = weaponHurtBox(w);
				if( wb == null ) continue;
				if( Math.abs(atk.wy - w.y) > atk.attackDepth * 100 ) continue;
				if( !intersect(ab, wb) ) continue;
				weaponClaims.set(ckey, true);
				atk.hitsGiven++; // C 40655: attacker callback also runs for weapon targets.
				var dirS = atk.wx < w.x ? 1 : (atk.wx > w.x ? -1 : atk.facing); // L40566-40580
				w.knocked(atk, attackPower(atk), dirS, hitType(atk) == 5); // 挑空技上抛 (sub_4753B0==5)
			}
		}
	}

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

	/**
	 * 攻击判定 (sub_448929 40489-40669 + sub_443B2A):
	 * 激活 = 攻击方当前帧攻击矩形非零 (无 tick 窗口表, 窗口由帧数据表达);
	 * 守方 = 队伍过滤 + 无敌 + 纵深容差 (攻方 +250, 出招默认 5px 逐招覆盖, sub_4264B0)
	 * + 矩形相交 + 命中冷却; 守方受击框全零 = 不命中 (C 38304)。
	 */
	function detectAttacks() {
		for( atk in fighters ) {
			if( atk.gone() ) continue;
			var allHit = atk.fieldHit(); // +249: 96 爆气 t60-74 全场必中 (sub_443B2A L38306 旁路)
			var ab = allHit ? null : atk.attackBox();
			if( ab == null && !allHit ) continue;
			for( tgt in fighters ) {
				if( tgt == atk || tgt.gone() ) continue;
				if( atk.heldBy == tgt || atk.holding == tgt ) continue; // 118/120 +453[攻槽]=-1 (33500/33859)
				if( atk.actionId == Aids.HIT_GUARD && tgt == atk.throwFrom ) continue; // C L14919: 61只豁免投掷者。
				// 弹体受害系 +453[投掷者槽]=-1 定向封锁: 态入口 blockHitPair (113/118/122/169/112) 或
				// 释放支写入 (136/137/138/178 — sub_417173/41745B); 仅豁免投掷者本人, 不豁免其队友。
				// 178 tick 入口不另写 (31592 块), 88 全程无豁免 (28650); 封锁随周期 memset (t16/24..) armed 解除。
				// 同队判定 (L40533-40547): 攻方 +253 → 0=常规(友伤开关控), 1=可击同队, 2=绝不击同队
				if( tgt.team == atk.team ) {
					if( atk.teamHit == 2 ) continue;
					if( atk.teamHit == 0 && !friendlyFire ) continue;
				}
				if( tgt.invuln > 0 ) continue;
				var hb = tgt.hurtBox(); // 守方受击框全零 = 不命中 (C 38304, +249 之前先行判定)
				if( hb == null ) continue;
				if( !allHit ) {
					// 2.5D 纵深容差: |Δwy|/100 ≤ 攻方 +250 (38308-38319; 出招公共段默认 5, 部分招 6..12)
					var dwy = Math.abs(atk.wy - tgt.wy);
					if( dwy > atk.attackDepth * 100 ) continue;
					if( !intersect(ab, hb) ) continue;
				}
				if( !claimHit(atk, tgt) ) continue;
				applyHit(atk, tgt);
			}
		}
	}

	function applyHit(atk:Fighter, tgt:Fighter) {
		// C sub_407756 双调用 (L40655 a2=0 攻方 / L40663 a2=1 受方) — 本实现合并两路:
		// 命中回调计数先于一切反应 (含防御/霸体/零伤/特殊投), 11992-11995 / 40655-40663
		atk.hitsGiven++;
		tgt.hitsTaken++;

		// ==== 命中请求包快照 (sub_4020B0 装包 L40615-40642) ====
		// a3+0 结算伤害 / a3+12 方向码 / a3+28 = 攻+256 停顿拷贝 / a3+48 = 攻+264 强制反应态 —
		// 攻方在本函数内改态, 之后所有判定必须走快照而非攻方现值
		var type = hitType(atk);                              // v27 = 攻方 +259 命中型 (-1=连打 255)
		var armored = tgt.armorHits > 0 || tgt.armorDamage > 0;
		// a3+12 方向码 v88 (L40560-40588): 受害相对方向 0/1 — 攻x<受x→1(右), >→0(左),
		// 同x→攻方+424 (C 0/1 布尔: 0=左 1=右 → 我方 facing>0?1:0)
		var reqDir01 = atk.wx < tgt.wx ? 1 : (atk.wx > tgt.wx ? 0 : (atk.facing > 0 ? 1 : 0));
		var reqAid = atk.forcedVictimAid != 0 ? atk.forcedVictimAid : 83; // a3+48 = 攻方 +264 (83=普通派发)
		var reqDmg = computeDamage(atk, tgt, attackPower(atk)); // a3+0 = v85 常规结算伤害
		var reqHitstop = 6;                                   // a3+28 = 攻方 +256 拷贝 (L12625, 默认 6)
		var dirIn = atk.input != null ? ((atk.input.right ? 1 : 0) - (atk.input.left ? 1 : 0)) : 0; // +224
		var vIn = atk.input != null ? ((atk.input.down ? 1 : 0) - (atk.input.up ? 1 : 0)) : 0;      // +225 (<0=上)
		var kubikari = false;
		if( atk.actionId == Aids.BOSS_COMBO ) {
			// L40643-40654 装包期 97 校验: 受害无反制资格 (sub_4211AC: +469==0
			// 或美铃受害 rand%3<2) → reqAid=83 中和 + 可防位; 合格 → a3+0=40%×投技威力
			if( tgt.counterStock != 0 && (tgt.bossType != 1 || Rnd.n(3) >= 2) ) {
				reqDmg = Std.int(atk.thwVal() * 40 / 100);
			} else {
				reqAid = 83;
			}
		}

		// ==== 攻方侧调用 (L12406-12565) ====
		// 135 冲刺体命中支 (L12419-12426): 撞到任何人当 tick 自身也离场 — 无 +268 门, 且与
		// 其余分支互斥 (else if); sub_41261C 直扣 rand%10+1 + +432=34 (+436=(a3+12==0) → 反向撞飞)
		if( atk.actionId == Aids.CONVULSE ) {
			atk.hp -= Rnd.n(10) + 1;
			if( atk.hp < 0 ) atk.hp = 0;
			if( atk.hp == 0 ) atk.ko();
			atk.reactTo(Aids.LAUNCH_L, 2, reqDir01 == 0 ? 1 : -1); // 34 入场 ±200/-500/g40
		} else if( !atk.hitThisTick ) {
			// 125 柔道跑踢命中翻越 (L12429-12434): +195==3 && +428==125 && !+436 →
			// +436=+444(命中时 animTick), +372/=-2 (复刻 velX 约定), +348=-300 — 无防御排除
			if( atk.type == 3 && atk.actionId == Aids.RUN_KICK && atk.stateArg0 == 0 ) {
				atk.stateArg0 = atk.animTick;
				atk.velX = Std.int(atk.velX / -2);
				atk.velZ = -300;
			}
			if( atk.actionId != Aids.BAKURETSU_KICK || atk.stateArg0 != 0 ) {
				if( atk.actionId != Aids.SPIN_ATTACK || atk.stateArg0 != 0 ) {
					// 129→149 (L12439-12468): 特技 6 トルネード派生;
					// 人类门 = +224≠0‖+225<0, CPU(+164)门 = rand%2==0 — 互斥两路
					if( atk.actionId == Aids.AIR_KICK_DASH && atk.hasSkill(6)
						&& (atk.brain == null ? (dirIn != 0 || vIn < 0) : Rnd.n(2) == 0) ) {
						atk.stateArg0 = 1;
						atk.setState(Aids.TORNADO_ATTACK); // +432=149
						atk.velX = 200 * atk.facing;       // +372=±200 面向 (复刻 velX 约定)
						atk.bufY = 0;                      // +376
						atk.gravity = 20;                  // +360
						if( dirIn != 0 && dirIn == atk.facing ) {
							atk.velZ = -400;               // 前按 → vz=-400 (L12459-12462 else 支)
						} else if( dirIn != 0 ) {
							atk.velX = -atk.velX;          // 后拉 → 反向 + vz=-400 (L12452-12457)
							atk.velZ = -400;
						}
						// 中立: vx 保 ±200 无 vz
						if( vIn < 0 ) {                    // +225<0 上: vx 再减半 + vz=-400 (L12463-12467)
							atk.velX = Std.int(atk.velX / 2);
							atk.velZ = -400;
						}
						atk.airborne = true;
					} else if( atk.actionId != Aids.BOSS_COMBO || reqAid == 83 ) {
						// 非 97 或已中和 → 130→99 判定 (L12471-12518)
						// 人类门 = 按前 (+224 与面向同号); CPU(+164)门 = rand%2==0; 需特技 0x29
						if( atk.actionId == Aids.AIR_PUNCH_DASH && atk.hasSkill(0x29)
							&& (atk.brain != null ? Rnd.n(2) == 0 : (dirIn != 0 && dirIn == atk.facing)) ) {
							// 受害谓词 (L12504-12511): 待执行/调度态 ∉{77,153,113,114}
							// && sub_4211AC(+469,美铃 rand%3) && !sub_425EB0(+470==0) && sub_425E90(+471≠0)
							var vicOk = tgt.subActionId != Aids.GUARD && tgt.subActionId != 153
								&& tgt.subActionId != Aids.VICTIM_KUBIKARI_AIR && tgt.subActionId != Aids.VICTIM_KUBIKARI_LAND
								&& tgt.actionId != Aids.GUARD && tgt.actionId != 153
								&& tgt.actionId != Aids.VICTIM_KUBIKARI_AIR && tgt.actionId != Aids.VICTIM_KUBIKARI_LAND;
							if( vicOk && tgt.counterStock != 0 && (tgt.bossType != 1 || Rnd.n(3) >= 2)
								&& tgt.getupTimer == 0 && tgt.getupArmed != 0 ) {
								atk.setState(Aids.KUBIKARI_THROW); // +432=99
								atk.holding = tgt;                 // +304 = 受害
								kubikari = true;                   // +280=1 → 配对走下行受害侧
								reqHitstop = 0;                    // a3+28=0 (L12517): 双方 +474=0 不冻结
							}
						}
					} else {
						// 97→98 (L12523-12528): a3+12 ≠ +424 → +424=(+424==0) 布尔翻面 (0↔1);
						// +432=98, +304=受害, +453 全槽=-1 — 我方 facing 为 ±1 号, 等价 = 反号
						if( (reqDir01 == 1) != (atk.facing > 0) ) atk.facing = atk.facing > 0 ? -1 : 1;
						atk.setState(Aids.COUNTER_THROW);
						atk.holding = tgt;
						for( f2 in fighters ) if( f2 != atk ) blockHitPair(atk, f2);
					}
				} else {
					// 147 落地取消命中变向 (L12533-12559): +436=1, +372/=2(持久动量→我方 velX),
					// +344=0(意图Y, 我方 velY 复刻 +376 动量故无对应写), +360=20;
					// +224 横电平: 后按(+224 反面向) → +372 反号; 前/后按均 +376=0(→velY), +348=-400;
					// +225<0 上按 → +372 再/=2, +376=0, +348=-500
					atk.stateArg0 = 1;
					atk.velX = Std.int(atk.velX / 2);
					atk.gravity = 20;
					if( dirIn != 0 ) {
						var fs = atk.facing > 0 ? 1 : -1;   // C +424 0=左→-1
						if( dirIn != fs ) atk.velX = -atk.velX;
						atk.velY = 0;                     // +376=0
						atk.velZ = -400;                  // +348
					}
					if( vIn < 0 ) {
						atk.velX = Std.int(atk.velX / 2);
						atk.velY = 0;
						atk.velZ = -500;
					}
				}
			} else {
				// 146 (L12561-12565): +436=1, +372/=2
				atk.stateArg0 = 1;
				atk.velX = Std.int(atk.velX / 2);
			}
			// 84 追踪飞踢命中即退场 (L12479-12484): +432 = +392?51:13 — 单体一击终结
			if( atk.actionId == Aids.COMBINE_FLY ) {
				if( atk.combineTarget != null ) atk.combineTarget.combineTargetMark = false;
				atk.combineTarget = null;
				atk.setState(atk.airborne ? Aids.GRAB2 : Aids.HIT2);
			}
			// 85 合体命中 → +312=sub_466127 重选未被标敌 (L12486-12489, +320 领队):
			// 池空 → +312==0 → tickState 出口链 combineExit85 (「打完最后不重复敌人即终」)
			if( atk.actionId == Aids.COMBINE_ATTACK && atk.isCombineLeader ) {
				if( atk.combineTarget != null ) atk.combineTarget.combineTargetMark = false;
				var nt = pickCombineTarget(atk);
				atk.combineTarget = nt;
				if( nt != null ) nt.combineTargetMark = true;
			}
			// 206 咬命中 → 201 超杀升级 (L12490-12492): tick<10 且命中成立 → +432=201
			if( atk.actionId == Aids.BOSS_SUPER_D && atk.animTick < 10 ) {
				atk.setState(Aids.BOSS_SUPER_A);
			}
		}

		// ==== 受害侧调用 (L12040-12637) ====
		// 强制反应态 (L12263-12271): reqAid≠83 → v22=reqAid; ==112 → +304=攻方 + +440=攻方槽。
		// 防御先行 (v24): 格挡成立 → 走防御支不派 112 (破防 v24=0 则正常落强制支)
		var forced = reqAid != 83;
		if( forced ) {
			var guarding = tgt.actionId == Aids.GUARD && !atk.noGuard;
			if( guarding ) {
				tgt.hurt(reqDmg, atk, type); // 防御支 (含 0x1A 取消/破防转 hurtFull)
				if( tgt.actionId == Aids.GUARD && tgt.subActionId == Aids.GUARD ) forced = false;
			}
		}
		if( forced ) {
			// L12078-12081: reqAid==112 → sub_41EF8A(reqDmg) 直扣 + sub_41F169(+242→+240)
			tgt.hitThisTick = true; // +268=1 (L12097)
			if( reqAid == Aids.COUNTER_VICTIM ) {
				tgt.scriptDamage(reqDmg, atk);
				tgt.throwDmg = Fighter.compressThrow(reqDmg); // +242 = 40%×投 (L40652)
				tgt.projAtk = tgt.throwDmg;
				tgt.heldBy = atk;                             // +304 = a3+32 攻方 (L12269)
				tgt.stateArg0 = reqDir01;                     // +436 = a3+12 方向码 (L12294)
			}
			tgt.setState(reqAid); // +432 = reqAid (L12275)
		} else {
			// 常规受害结算: 命中音/伤害/反应分派全在 hurt/hurtFull (C 仅 sub_407756 一处; 12351-12357)
			tgt.hurt(reqDmg, atk, type);
		}

		// 130→99 配对 (sub_41B990 L19988-20006, +280 标记经 L40982-40986 帧末 pass 驱动):
		// 受害先走常规结算 (a3+48=83 → v22 正常反应), 配对写点覆盖 → +432=113;
		// +304=攻方、+444=0、+340/+344/+352=0、+284/+280=0; aid==113 不清 +474/+475 (a3+28 已 0)
		if( kubikari ) {
			tgt.setState(Aids.VICTIM_KUBIKARI_AIR);
			tgt.throwFrom = atk;   // +304 = 攻方
			tgt.velX = 0; tgt.velY = 0; tgt.decX = 0; // +340/+344/+352
			tgt.animTick = 0;      // +444=0 (提交即 tick1)
			tgt.hitStop = 0; tgt.hitSlide = false;    // a3+28=0 → +474=0 (L12625)
			tgt.holdPending = null;
		}

		// ==== 攻方 +474 尾块 (L12600-12634, a2=0) ====
		// 受害霸体(v26) → 7 不受 ini 门控 (L12619); 其余 HitStop 开且非连打(255) → +474=a3+28;
		// +475 攻方侧: 本 tick 自身也被击中(交换)保留, 否则清 0 (L12632-12634)
		if( armored ) {
			atk.hitStop = 7;
			atk.hitSlide = atk.hitThisTick;
		} else if( Config.hitStop && type != -1 ) {
			atk.hitStop = reqHitstop;
			atk.hitSlide = atk.hitThisTick;
		}
		// 空手按前命中 (+248==0) → 抱持待命 (12405-12417): 徒手/地面/未持人/按前方向
		if( type == 0 && !atk.holdWeapon && !atk.airborne && atk.holding == null && atk.heldBy == null
			&& atk.holdPending == null && tgt.heldBy == null && atk.input != null
			&& dirIn != 0 && dirIn == atk.facing ) {
			atk.holdPending = tgt;
		}
		// 注: 169 人体弹命中第三方时**不改弹体任何字段** (2026-09 勘误)。旧实现照 L12533/L12563 置
		// +436=1 并 halve vx, 但这两行的条件键是 `+428 == 146` / `+428 == 147` (见 L12435/L12437 的
		// `!= 146 || +436` / `!= 147 || +436` 分支结构), **169 不在其中** —— 全文件 `+428 == 169`
		// 仅 17378/17386 (落地分派读取) 与 31226/34280 (入态写入) 四处, 无任何撞人写点。
		// 误置 +436=1 的后果: 落地 `+++436` 直接跨过 `==1` 落到 `==2` 分支 → 跳过 sub_41261C 的
		// +242 交付 (L17392-17395 唯一结算点) → 「中途碰到人后落地就没有投技伤害」。
		// onHurt 由 Fighter 侧各实扣血路径触发 (hurtFull 霸体/普通、防御削血、scriptDamage、
		// 地形 damageType) — 此处不再代发, 否则普通命中双触发 (2026-09 勘正)
	}

	/**
	 * 抱持待命结算 (战斗循环 40969-40976 + sub_41242D/sub_412502 16475-16533):
	 * 目标进入弯腰态 15 → 攻 52/53 (朝向相同=背后抱 53, 美铃体格强制正面 52), 受害 54/55。
	 */
	function resolveHolds() {
		for( f in fighters ) {
			var t = f.holdPending;
			if( t == null ) continue;
			// C +272 是同 tick 临时标志 (sub_402C05 入口 10371-10374 清零, 命中 12416 置位,
			// 战斗循环 40969-40976 同拍消费): 命中拍受害反应非 15 即放弃, 无等待窗 (旧 40 tick 建模偏差)
			if( f.gone() || t.gone() || t.heldBy != null || t.team == f.team || f.holding != null ) {
				f.holdPending = null;
				continue;
			}
			var st = t.subActionId != t.actionId ? t.subActionId : t.actionId;
			f.holdPending = null; // 一次性消费
			if( st != Aids.HIT_BEND ) continue; // 非弯腰反应 → 仅清 +304 (16480-16486)
			var front = f.facing != t.facing || f.bossType == 1;
			// C 直接写 +432 (sub_41242D/412502), 不经受击管线 — 必须立即落状态:
			// 受害者带 hitStop 时 pending 提交不了, 持人者配对检查 (52↔54) 会立刻超时解散
			f.setStateHard(front ? Aids.HOLD_FRONT : Aids.HOLD_BACK);
			t.setStateHard(front ? Aids.HELD_FRONT2 : Aids.HELD_BACK2);
			t.conMask = 0; t.conX = t.conY = t.conZ = 0; // 54/55 定位走固定抱持, 不吃 57/58 链遗留约束
			t.heldBy = f;
			f.holding = t;
			f.velX = f.velY = f.velZ = 0;
			f.bufX = f.bufY = 0;
			var fdir = f.facing > 0 ? 1 : -1;
			t.wx = f.wx + fdir * 1600;
			t.wy = f.wy;
			t.wz = f.wz;
			t.velX = t.velY = t.velZ = 0;
			t.bufX = t.bufY = 0;
			kd.res.SoundBank.playSe("Tsukami");
		}
	}

	/**
	 * 最终伤害 (sub_448929 L40595-40614):
	 *   dmg = 4×攻方攻击力(+240) / 守方防御值(sub_417924), 背袭(同朝向)防御×85/100, 下限 1。
	 */
	function computeDamage(atk:Fighter, tgt:Fighter, atkP:Int):Int {
		var d = defenseStat(tgt, atk.actionId);
		if( atk.facing == tgt.facing ) d = Std.int(d * 85 / 100); // 背袭
		if( atk.dmgMode == 1 ) d = Std.int(d / 2); // +254==1: 防御先/2 (L40605-40606)
		if( d <= 0 ) d = 1;
		if( atk.dmgMode == 2 ) return atkP <= 0 ? 1 : atkP; // +254==2: dmg=atk 不除防
		var dmg = Std.int(4 * atkP / d);
		return dmg <= 0 ? 1 : dmg;
	}

	/**
	 * 招式攻击力 = 动作 tick1 写入 +240 的值 (sub_426990 逐行核对, 无随机数):
	 *   123/127 站立踢 (26150-26168): 地面=腿, 空中=腿+腿×跳力/200;
	 *   124/128 站立拳 (25779-25794): 地面=拳, 空中=拳+拳×跳力/200;
	 *   129/130 助跑跳 (26890/26948): 属性+属性×敏捷×跳力/10000;
	 *   134 抓投 (26434 区): 1.5×拳或腿 (按 +436 起手);
	 *   144 踢连打 (28668): 地面 腿/2, 空中 腿×跳力/200+腿/2; 145 拳连打 (29037) 同型用拳;
	 *   146 滑铲 (29517): 腿+腿/10; 155 跳重击 (29826): 1.5×腿+腿×敏捷/200;
	 *   165 奔跑连击 (30798): 1.4×拳+拳×敏捷/200 (空中 拳×跳力/100+追加);
	 *   166 奔跑旋转击 (30919): 拳×敏捷/200+拳/3。
	 */
	function attackPower(f:Fighter):Int {
		var air = f.airborne;
		return switch( f.actionId ) {
			case Aids.DASH: (f.hasSkill(0x2B) || f.hasSkill(43))
				? Std.int((f.defVal() + Std.int(f.jmpVal() / 2) + Std.int(f.aglVal() / 2)) / 3)
				: f.kickVal();
			case 123, 127: air ? f.kickVal() + Std.int(f.kickVal() * f.jmpVal() / 200) : f.kickVal();
			case 124, 128: air ? f.punchVal() + Std.int(f.punchVal() * f.jmpVal() / 200) : f.punchVal();
			case 129: f.kickVal() + Std.int(f.kickVal() * f.aglVal() * f.jmpVal() / 10000);
			case 130: f.punchVal() + Std.int(f.punchVal() * f.aglVal() * f.jmpVal() / 10000);
			case 125: f.kickVal() + Std.int(f.kickVal() * f.aglVal() / 200);  // 125 奔跑踢 tick1 (27009-27012), 无流派减半
			// 126 奔跑拳 tick1 (27163-27176): 攻方流派1(拳 TY1) 整式减半 — 减半条件是 +195 流派, 非 +188 体格
			case 126: f.type == 1 ? Std.int((f.punchVal() + Std.int(f.punchVal() * f.aglVal() / 200)) / 2)
				: f.punchVal() + Std.int(f.punchVal() * f.aglVal() / 200);
			// 134 近身: 徒手 1.5×拳或腿 (按 +436); 持械 (26558-26611): (拳×1.5×威力词/100+50)/2
			case 134: f.holdWeapon && f.heldWeapon != null
				? Std.int((Std.int(Std.int(f.punchVal() * 3 / 2) * f.heldWeapon.power / 100) + 50) / 2)
				: Std.int((f.stateArg0 == 1 ? f.kickVal() : f.punchVal()) * 3 / 2);
			case 144: air ? Std.int(f.kickVal() * f.jmpVal() / 200) + Std.int(f.kickVal() / 2) : Std.int(f.kickVal() / 2);
			// 145 持械 (29037-29058): 拳×威力词/200 (空中 + 拳×跳力/200); 徒手同型用拳
			case 145: f.holdWeapon && f.heldWeapon != null
				? (air ? Std.int(f.punchVal() * f.jmpVal() / 200) + Std.int(f.punchVal() * f.heldWeapon.power / 200)
					: Std.int(f.punchVal() * f.heldWeapon.power / 200))
				: (air ? Std.int(f.punchVal() * f.jmpVal() / 200) + Std.int(f.punchVal() / 2) : Std.int(f.punchVal() / 2));
			case 146: f.kickVal() + Std.int(f.kickVal() / 10);
			// 148 tick1 (case 0x94 L29578): +240 = sub_41F169(sub_41CCEA(1) 腿) — 腿值 clamp 0..65535
			case 148: Std.int(Math.min(65535, Math.max(0, f.kickVal())));
			// 188 tick1 (case 0xBC L33184-33186): +240 = sub_41F169((sub_417924(3,1)防 + sub_41CA5F(1)敏/2)/2)
			case 188: Std.int(Math.min(65535, Math.max(0, Std.int((f.defVal() + Std.int(f.aglVal() / 2)) / 2))));
			case 155: Std.int(f.kickVal() * 3 / 2) + Std.int(f.kickVal() * f.aglVal() / 200);
			case Aids.TENSATSU_PUNCH: Std.int(f.punchVal() * 3 / 2) + Std.int(f.punchVal() * f.jmpVal() / 200);
			case Aids.BOMB_PUNCH: f.punchVal() + Std.int(f.punchVal() * f.jmpVal() / 100) + Std.int(f.punchVal() / 5);
			case Aids.DOUBLE_CHOP: Std.int(f.punchVal() * 17 / 10) + Std.int(f.punchVal() * f.jmpVal() / 100) + Std.int(f.punchVal() * f.wtVal() / 100);
			case Aids.BRAIN_CHOP: Std.int(f.punchVal() * 3 / 2) + Std.int(f.punchVal() * f.jmpVal() / 100);
			case Aids.HEADBUTT: Std.int(3 * (f.punchVal() + f.kickVal() + f.wtVal()) / 5) + Std.int(f.punchVal() * f.jmpVal() / 200);
			// 178: +240 释放时装 = (投掷者投(sub_4175B4)+受害防(sub_417924))/2 (18077-18081) → projAtk 已载;
			// 179 自鱼雷 tick1 +240 = sub_417924(3,1) = 自身防 (31619-31620)
			case Aids.HUMAN_TORPEDO: f.projAtk > 0 ? f.projAtk : f.punchVal();
			case Aids.SELF_TORPEDO: f.defVal();
			case 165: air ? Std.int(f.punchVal() * f.jmpVal() / 100) + Std.int(f.punchVal() * 7 / 5)
				: Std.int(f.punchVal() * 7 / 5) + Std.int(f.punchVal() * f.aglVal() / 200);
			case 166: Std.int(f.punchVal() * f.aglVal() / 200) + Std.int(f.punchVal() / 3);
			// 57 骑乘/58 投技 tick1 伤害基数 ×投/100 (13809-13813/14444 区): TY0→28/38, 1→27/35, 2→26/30, 3→30/40
			case 57: Std.int((switch( f.type ) { case 1: 27; case 2: 26; case 3: 30; default: 28; }) * f.thwVal() / 100);
			case 58: Std.int((switch( f.type ) { case 1: 35; case 2: 30; case 3: 40; default: 38; }) * f.thwVal() / 100);
			// 150 ハイスピンキック (sub_426990:29628-29644): tick1..11 腿×跳/200+腿/2, tick12+ 腿×跳/200+9×腿/10
			case Aids.HIGH_SPIN_KICK:
				f.animTick >= 12
					? Std.int(f.kickVal() * f.jmpVal() / 200) + Std.int(f.kickVal() * 9 / 10)
					: Std.int(f.kickVal() * f.jmpVal() / 200) + Std.int(f.kickVal() / 2);
			case Aids.TORNADO_ATTACK:
				// 149 トルネードアタック (sub_426990:29596-29621): base = punch*jump/100 + punch; scale = (t-1)*1.3+75
				var scale = (f.animTick - 1) * 1.3 + 75;
				var base = Std.int(f.punchVal() * f.jmpVal() / 100) + f.punchVal();
				Std.int(scale * base / 100);
			// 151/152 (KD.exe.c L29696-29730): 151=腿+腿×跳/200; 152=1.2×拳+拳×跳/100
			case Aids.JUMP_GUILLOTINE: f.kickVal() + Std.int(f.kickVal() * f.jmpVal() / 200);
			case Aids.JUMP_ELBOW: Std.int(f.punchVal() * 6 / 5) + Std.int(f.punchVal() * f.jmpVal() / 100);
			// 97 J·スルー tick1 (case 0x61 L31757-31784): 空中 拳·敏·跳/10000+拳 (+248=2); 地面 拳·敏/200+拳 (+248=3)
			case 97: air
				? Std.int(f.punchVal() * f.aglVal() * f.jmpVal() / 10000) + f.punchVal()
				: Std.int(f.punchVal() * f.aglVal() / 200) + f.punchVal();
			case 160: Std.int(f.punchVal() / 3); // 0xA0 tick1 (L30304-30309): +240=拳/3, +244=-120
			// 187 冲刺翻滚撞墙 tick1 (0xBB L33135-33144): 1.5·拳 + 敏·拳·跳/10000 + (入招时奔跑tick+436)·拳/180
			case 187: Std.int(f.punchVal() * 3 / 2)
				+ Std.int(f.aglVal() * f.punchVal() * f.jmpVal() / 10000)
				+ Std.int(f.stateArg0 * f.punchVal() / 180);
			case 200: 0; // 0xC8 合体瞬移 (L34307-34333): 无 +240 — 伤害在后续 SA=50 合体链
			// 201 BO超杀A (case 0xC9 L34581-34665): t1 写 +240 = 拳×2.5 + 拳×跳力/100 (L34601-34604);
			// 命中结算读 +240 — 旧码漏 case 落 default 只算普通拳
			case Aids.BOSS_SUPER_A: f.projAtk > 0 ? f.projAtk : f.punchVal();
			// 85 合体绝招 tick61 (L28395-28620): 三属性取领队+伙伴均值; TY1→3×拳 TY2→3×腿 TY3→3×投
			// TY4/无流派 → 拳+腿+投之和 (无 ×3); +254=1 防御减半已走 dmgMode
			case Aids.COMBINE_ATTACK: {
				var p = f.partnerTarget != null ? f.partnerTarget : f;
				var pv = Std.int((f.punchVal() + p.punchVal()) / 2);
				var kv = Std.int((f.kickVal() + p.kickVal()) / 2);
				var tv = Std.int((f.thwVal() + p.thwVal()) / 2);
				switch( f.type ) {
					case 1: pv * 3;
					case 2: kv * 3;
					case 3: tv * 3;
					default: pv + kv + tv;
				}
			}
			// 84 追踪飞踢 tick1 +240 (L28277-28302): 飞行者自身属性, TY1→3×拳 TY2→3×腿 TY3→3×投
			// TY4/无流派 → 拳+腿+投之和
			case Aids.COMBINE_FLY: switch( f.type ) {
				case 1: f.punchVal() * 3;
				case 2: f.kickVal() * 3;
				case 3: f.thwVal() * 3;
				default: f.punchVal() + f.kickVal() + f.thwVal();
			}
			case Aids.RYUBI_KICK: f.kickVal() + Std.int(f.kickVal() * f.jmpVal() / 200);
			case Aids.ACTION_STOMP_RAPID: Std.int(f.kickVal() * 12 / 10) + Std.int(f.kickVal() * f.jmpVal() / 200);
			case Aids.CHARGE_PUNCH_RELEASE: Std.int(((6 * f.chargeLevel + 10) * f.punchVal()) / 10) + 2 * f.chargeLevel;
			// 162: +240 由蓄力档持续写入 (L30399-30416): 档1=拳 / 档2=2×拳 / 档3=2.5×拳 (__int64 截断)
			case Aids.AURA_PUNCH_RELEASE: f.chargeLevel >= 3 ? Std.int(f.punchVal() * 2.5) : f.chargeLevel == 2 ? 2 * f.punchVal() : f.punchVal();
			case 157: Std.int(f.kickVal() / 2) + Std.int(f.kickVal() * f.jmpVal() / 200); // 30030-30033
			case 177: f.kickVal();
			case 167: Std.int(Math.max(1, f.level + Std.int(f.aglVal() / 3) + 6 * (f.aglVal() - 80))); // L30970-30974
			case Aids.CANNON_FLIGHT, Aids.CANNON_FLIGHT2: 16; // +240=16 且 +254=2
			case 88: f.projAtk > 0 ? f.projAtk : (f.throwDmg > 0 ? f.throwDmg : f.punchVal());
			case Aids.COUNTER_VICTIM: f.projAtk > 0 ? f.projAtk : f.punchVal(); // 112 弹体: +240=tick1 装的 +242
			case Aids.HIT_GUARD: f.projAtk; // C L14912: 61飞行命中威力为延迟投伤害的两倍。
			case Aids.AIR_DASH_KICK: Std.int(f.punchVal() * 1.5);
			case 132, 139: Std.int(f.kickVal() * 12 / 10) + Std.int(f.kickVal() * f.jmpVal() / 200);
			case 133: Std.int(f.punchVal() * 12 / 10) + Std.int(f.punchVal() * f.jmpVal() / 200);
			// 181/182 连打: tick1 +240=stat×75% (空中 + stat×跳力/200), 收尾重击窗起 ×85% 覆写
			// (181 case 0xB5 末窗 22/25/23/25; 182 哨兵块 34737-35217 终结 tick 20/20/23/23, L34839/34924/35012;
			//  182 持械支 35127-35219: tick1 拳×威力词/200, tick17 拳×威力词/150)
			case 181: f.animTick >= [22, 25, 23, 25, 22][f.type] && !air ? Std.int(f.kickVal() * 85 / 100)
				: air ? Std.int(f.kickVal() * f.jmpVal() / 200) + Std.int(f.kickVal() * 3 / 4) : Std.int(f.kickVal() * 3 / 4);
			case 182: f.holdWeapon && f.heldWeapon != null
				? (f.animTick >= 17 ? Std.int(f.punchVal() * f.heldWeapon.power / 150)
					: (air ? Std.int(f.punchVal() * f.jmpVal() / 200) : 0) + Std.int(f.punchVal() * f.heldWeapon.power / 200))
				: f.animTick >= [20, 20, 23, 23, 20][f.type] ? Std.int(f.punchVal() * 85 / 100)
				: air ? Std.int(f.punchVal() * f.jmpVal() / 200) + Std.int(f.punchVal() * 3 / 4) : Std.int(f.punchVal() * 3 / 4);
			case Aids.STUN_BURST: f.projAtk;             // 96: t60 +240=7×maxHp/20 直写 (31741-31743)
			// 135 痉挛体撞人自带攻击数据 (28011-28016): +240=10, +248=2 (hitType 已映射); 89 无此块 → 4×0/def
			case 135: 10;
			case 89: 0;
			case Aids.SPIN_DOWN: 30; // 17 撞墙反弹 tick1 +240=30 直写 (+255=0 不可防走 noGuard)
			// 专用投本体 90/93/101 无 +240 (伤害走 sub_41261C 直扣/受害侧), 不经命中管线
			case 90, 93, 101, 103, 105, 107, 110, 111, 115, 117, 119, 121: 0;
			case 104, 106: 0;
			case 118, 120: f.projAtk > 0 ? f.projAtk : f.throwDmg;
			// 169 人体弹: 对第三方威力 = +240 (tick1=+242, 每 tick +1, 31263/31305; 落地自伤另用 +242)
			case 169: f.projAtk > 0 ? f.projAtk : f.punchVal();

			// 142 武器拳 (27438-27468): 基数 = type1?拳:+508 (+空中×跳/250), ×威力词/100+50, type1 ÷2
			case 142: weaponStrikePower(f);
			// 170/174/175 棒类技 tick1 (31312-31459): 基数恒 +508 (+冲刺+237→敏/250 +空中+392→跳/250),
			// ×威力词/100+50 后按招分档: 170÷2 / 174÷1 / 175÷3
			case 170, 174, 175: poleStrikePower(f);
			case 176: f.weaponVal() > 0 ? f.weaponVal() : f.punchVal();
			// 143/171..198 投掷变体前段 (27696-27701): +240 = 威力词×+508/100 (弹伤害在掷出时另算)
			case 143, 171, 172, 173, 180, 183, 184, 185, 186, 189, 190, 191, 192, 193, 194, 195, 196, 197, 198:
				f.heldWeapon != null ? Std.int(f.heldWeapon.power * f.weaponVal() / 100) : f.punchVal();
			default: f.punchVal();
		};
	}

	/**
	 * 守方防御值 (sub_417924 L18286-18362): 基础 +512, 按受击状态加成:
	 *   44..47 (被抓/抱持) ×175%; 31..43 (受击硬直) ×150%; 135/89 ×75%。
	 */
	function defenseStat(t:Fighter, atkAid:Int = 0):Int {
		var d = t.defVal(); // sub_417924: 0x83 低血 / 0x8C 水中
		var a = t.actionId;
		if( a >= 44 && a <= 47 ) {
			if( atkAid == 148 ) d = Std.int(d * 125 / 100);
			else if( atkAid == 177 ) d = d * 2;
			else d = Std.int(d * 175 / 100);
		}
		else if( a >= 31 && a <= 43 ) d = Std.int(d * 150 / 100);
		else if( a == 135 || a == 89 ) d = Std.int(d * 75 / 100);
		return d <= 0 ? 1 : d;
	}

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
	 * 段首 memset 扫描 (C +453..460 全清语义): 攻方机推进且当前处于清槽点 → 其全部命中条目重获资格。
	 * 清槽点 = 各攻击/受击撞人 case 的 tick1 memset + 连打系周期 memset (isMemsetTick)。
	 */
	function armMemsetClaims() {
		for( i in 0...fighters.length ) {
			var mf = fighters[i];
			if( mf.machineRan && isMemsetTick(mf) ) {
				for( e in lastHit )
					if( e.atkIdx == i ) e.armed = true;
				// +461..468 武器命中位图与 +453..460 同块 memset (L12403-12406 同一登记族)
				for( k in weaponClaims.keys() )
					if( k.indexOf(i + ":") == 0 ) weaponClaims.remove(k);
			}
		}
	}

	/**
	 * 命中冷却 (C +453..460/+461..468 槽, 2026-09 逐行核实):
	 * 普通招 = 动作域封锁 — 命中写槽 +452 (每招 tick1 重置 255 哨兵 13090), 255 被递减环显式跳过
	 * (11908-11912) = 永久封锁; **槽残留跨动作有效** (50/3/4 等非攻击态不清槽), 仅当攻方进入
	 * 带 tick1 memset 的动作 (全部近战招/135/受击撞人系) 时整批清槽 — 旧「任意 setState 换 serial
	 * 即解封」模型不等价 (跳攻命中倒地者的第二次判定因此漏进)。连打系无冷却概念, 靠 case 周期
	 * memset 破封锁: 144 每 4 tick (28697); 145 按 TY/持械分派 (TY1 {4,11,18}/TY4 {4,10,16}/持械
	 * (t-4)%6/余 %4, L29091-29438); 166 tick 2/8/16/22 (30936-30942)。
	 * 真冷却 = tick1 写 +452 数值, 每 tick 递减到 0 恢复可命中: 147=12 (29560), 204=5 (34350), 205=8 (34447);
	 *   154/155/156/202 仅 BO2/3 = 8/5/10/8 (否则 255 封锁); 201 恒 255 (34599) 单次。
	 * 57/58 不走命中扫描 (tick1 脚本直扣 + 受害侧变体续伤), 12 仅为复刻多段近似。
	 */
	/** +453[槽]=-1 定向永久封锁 (112 飞行体不命中投掷者): 写封锁条目, 攻方 memset tick 才解 */
	public function blockHitPair(atk:Fighter, tgt:Fighter) {
		lastHit.set(fighters.indexOf(atk) + ":" + fighters.indexOf(tgt),
			{ serial: atk.actionSerial, until: 0, armed: false, atkIdx: fighters.indexOf(atk) });
	}

	function claimHit(atk:Fighter, tgt:Fighter):Bool {
		var key = fighters.indexOf(atk) + ":" + fighters.indexOf(tgt);
		var e = lastHit.get(key);
		if( e != null ) {
			if( e.until > tick ) return false; // 真冷却 (+452 数值递减窗)
			// 动作域封锁 255: 即使换了动作也保持, 仅 memset tick (armed) 重发资格
			if( e.until <= 0 && !e.armed ) return false;
		}
		var cd = cooldownOf(atk);
		lastHit.set(key, { serial: atk.actionSerial, until: cd > 0 ? tick + cd : 0, armed: false, atkIdx: fighters.indexOf(atk) });
		return true;
	}

	/** 武器攻击基数 (sub_426990 case 0x8E 27438-27468):
	 *  基数 = type1?拳(+502):武器(+508), 空中 +跳×基数/250; ×武器威力词(+190)/100 + 50; type1 再 ÷2。 */
	function weaponStrikePower(f:Fighter):Int {
		var w = f.heldWeapon;
		var t = w != null ? w.wtype : 0;
		var base = t == 1 ? f.punchVal() : f.weaponVal();
		if( f.dashFlag ) base += Std.int(f.aglVal() * base / 250); // +237 冲刺加成 (L27441; 170/174/175 同式 L31317 区)
		if( f.airborne ) base += Std.int(f.jmpVal() * base / 250);
		if( w == null ) return base;
		var d = Std.int(base * w.power / 100) + 50;
		return t == 1 ? Std.int(d / 2) : d;
	}

	/** 170/174/175 棒类武器技威力 (L31312-31459): 基数恒 +508 不分武器类型,
	 * +237 冲刺 +base×敏/250、+392 空中 +base×跳/250; ×威力词/100+50 后 170÷2/174÷1/175÷3。 */
	function poleStrikePower(f:Fighter):Int {
		var w = f.heldWeapon;
		var base = f.weaponVal();
		if( f.dashFlag ) base += Std.int(f.aglVal() * base / 250);
		if( f.airborne ) base += Std.int(f.jmpVal() * base / 250);
		if( w == null ) return base;
		var d = Std.int(base * w.power / 100) + 50;
		return f.actionId == 170 ? Std.int(d / 2) : f.actionId == 175 ? Std.int(d / 3) : d;
	}

	/** 连打/多段系段首 memset 判定 (145 变体差近似取默认周期)。仅当本 tick 提交机推进过
	 * (冻结中段机停 L12652, memset 不执行); 置 armed 的时点在 tickBattle 统一扫, 命中时消耗。 */
	function isMemsetTick(atk:Fighter):Bool {
		var t = atk.animTick;
		var aid = atk.actionId;
		// tick1 memset 组 (各攻击 case 入口 25797/26169/26901/26959/27997 区 + 受击撞人 17-25/61
		// 15040/15051/15074/14914 + 特技支 13342): 全部近战招 123..205 与下列 <123 攻击者
		if( t == 1 && ((aid >= 123 && aid <= 206)
			|| (aid >= 17 && aid <= 25) || aid == 61 || aid == 85 || aid == 86 || aid == 88 || aid == 91 || aid == 96 || aid == 97
			|| aid == Aids.COUNTER_VICTIM // 112 t1 memset +453/+461 (L32016-32017)
			|| (aid == Aids.DASH && (atk.hasSkill(0x2B) || atk.hasSkill(43)))) )
			return true;
		// 连打系周期 memset
		return switch( aid ) {
			case Aids.DASH: (atk.hasSkill(0x2B) || atk.hasSkill(43)) && t % 6 == 0;
			case 144: t % 4 == 0;
			case 145: atk.holdWeapon ? (t - 4) % 6 == 0  // 持械支 L29434-29438: {4,10,16,22,28}
				: switch( atk.type ) { case 1: t == 4 || t == 11 || t == 18; case 4: t == 4 || t == 10 || t == 16; default: t % 4 == 0; }; // TY1 29091 TY4 29297 余 %4
			case 148: t % 8 == 0; // 0x94 29586-29590
			case 188: t % 10 == 0; // 0xBC L33190-33194
			case 157: (t - 1) % 3 == 0; // 0x9D 30070-30074
			case 160: (t - 1) % 4 == 0; // 0xA0 30329-30338
			case 168: (t - 1) % 4 == 0; // 0xA8 31057-31061
			case Aids.TORNADO_ATTACK: (t - 1) % 12 == 0; // sub_426990:29618
			// 147 无周期 memset: 0x93 memset 仅 tick1 块 (L29548-29551, 上方 123..206 组已盖);
			// 重击间隔走 +452=12 (cooldownOf)
			case 150: t == 12 || (t < 12 && t % 4 == 0);
			case 166: t == 2 || t == 8 || t == 16 || t == 22;
			case 126: atk.type == 1 && t == 10; // TY1 二段 memset L27268
			case 177: (t - 1) % 6 == 0; // 0xB1 31574-31578
			case 178, 179: t > 8 && t % 8 == 0; // 0xB2/0xB3 周期 memset: t>8 && %8==0 → {16,24,32..} (31609-31612/31640-31646)
			case 181: atk.type == 2 ? (t == 4 || t == 11 || t == 18) : t % 4 == 0;
			// 182 memset 实测 (34779/34864/34952/35039): TY0 {4,12,22}, TY1 {4,11,18}, TY2/3 {4,12,23}; 持械支 {4,10,17} (35127)
			case 182: atk.holdWeapon ? (t == 4 || t == 10 || t == 17)
				: switch( atk.type ) { case 0: t == 4 || t == 12 || t == 22; case 1: t == 4 || t == 11 || t == 18; default: t == 4 || t == 12 || t == 23; };
			default: false;
		};
	}

	function cooldownOf(atk:Fighter):Int {
		var bo23 = atk.bossType == 2 || atk.bossType == 3;
		return switch( atk.actionId ) {
			case 147: 12;
			case 204: 5;
			case 205: 8;
			case 154: bo23 ? 8 : 0;
			case 155: bo23 ? 5 : 0;
			case 156: bo23 ? 10 : 0;
			case 202: bo23 ? 8 : 0;
			case 57, 58: 0; // C 无 +452 冷却: tick1 预写受害+242, 受害侧 59/60 脚本按 TY 定时交付 (13810/14445)
			default: 0;
		};
	}

	/**
	 * 击飞类型 (a3+4 = 攻方 +248, 命中时随攻击数据传给受害者分派表; 逐招锚点见 docs/logic.md §3.6)。
	 * C 机制 = 每个带攻击判定的招在自己 case 的 tick1 初始化段写自己的类型值 (123/127 每 tick 写 0,
	 * 25779-25795/26150-26155), 提交层无复位 (2026-09 全量核查, 补齐 docs 391 行遗漏写点):
	 *   0 = 123/124/127/128/132/133/139/142/143/157/174/175/176/178/179/181/198/200/88
	 *       + 投掷变体共享组 171/172/173/180/183/184/185/186/189..197 (L27672-27702);
	 *   1 = 131/134/140/141/146/147/149/150/151/154(BO2/3→12)/84/163/167/169;
	 *   2 = 129/130/135/61/89/161/187, 159(TY3→3), 164(条件→3), 97(空中 2/地面 3);
	 *   3 = 125/126(BO2/3→0)/155/165/158;
	 *   4/14/15/16 = 受击态撞人 17/23/24/25 (15018-15030);
	 *   5 = 156 (29915); 17 = 152 (29730); 7 = 201; 85 按 TY 1..4/0 → 10/7/8/9/6 (28367-28390);
	 *  -1(=255 连打, 分级同 0) = 144/145/148/160/166(tick22→2)/168/170/177/188;
	 *   162 自身不写 +248 — 由蓄力 91 在 +444==37/75/113 写 2/3/1 持续进 162 (L30397-30415)。
	 */
	function hitType(atk:Fighter):Int {
		if( atk.actionId == Aids.DASH && (atk.hasSkill(0x2B) || atk.hasSkill(43)) ) return 0;
		return switch( atk.actionId ) {
			case 123, 124, 127, 128, 132, 133, 139, 142, 157, 174, 175, 176, 198, 200, 88: 0;
			case 162: atk.chargeLevel >= 3 ? 1 : atk.chargeLevel == 2 ? 3 : 2; // +248 蓄力档写入持续 (L30399-30415): 档1→2/档2→3/档3→1
			case 131, 134, 140, 141, 146, 147, 149, 150, 151, Aids.COMBINE_FLY, 167, 169: 1;
			case 163: atk.chargeLevel >= 5 ? 3 : 1;
			case 154: (atk.bossType == 2 || atk.bossType == 3) ? 12 : 1;
			case 129, 130, 135, 61, 89, 161, 187, 118, 120, Aids.STUN_BURST, Aids.COUNTER_VICTIM: 2; // 96/112 +248=2 (31745/32005)
			case 159: (atk.actionId == Aids.DASH || atk.subActionId == Aids.DASH || atk.type == 3) ? 3 : 2;
			case 97: atk.airborne ? 2 : 3;
			case 164: (atk.actionId == Aids.RUN || atk.subActionId == Aids.RUN || Math.abs(atk.velX) > 200) ? 3 : 2;
			case 125, 126, 155, 165: (atk.bossType == 2 || atk.bossType == 3) ? 0 : 3;
			case 158: 3;
			case 17: 4;
			case 23: 14;
			case 24: 15;
			case 25: 16;
			case 85: switch( atk.type ) { case 1: 10; case 2: 7; case 3: 8; case 4: 9; default: 6; }
			case 152: 17;
			case 156: 5;
			case 201: 7;
			case 204: atk.stateArg0 == 2 ? 3 : 2;
			case 206: 0;
			// 178/179 鱼雷 tick1 +248=-1 (31598/31622): 滑行体连打, 周期 memset 每 8t 重发资格
			case 144, 145, 148, 160, 168, 170, 177, 178, 179, 188: -1;
			// 武器投掷变体前段共享落合 case (L27672-27702): +248=0 统一 (143/171/172/173/180/183-186/189-198);
			// 弹伤害走武器对象 +195=5 另算
			case 143, 171, 172, 173, 180, 183, 184, 185, 186, 189, 190, 191, 192, 193, 194, 195, 196, 197: 0;
			case 166: atk.animTick >= 22 ? 2 : -1;
			// 连打: tick1 写 +248=255(连打) → 前段无停顿/轻击分级; 收尾重击相位起写 0
			// (181 末窗 22/25/23/25; 182 +248=0 相位: TY0 F21@22, TY1 F25@20, TY2 F25@23, TY3 F28@23; 持械 F209@17, 35159)
			case 181: atk.animTick >= [22, 25, 23, 25, 22][atk.type] ? 0 : -1;
			case 182: atk.holdWeapon ? (atk.animTick >= 17 ? 0 : -1)
				: atk.animTick >= [22, 20, 23, 23, 22][atk.type] ? 0 : -1;
			case 91: atk.animTick >= 113 ? 1 : atk.animTick >= 75 ? 3 : 2;
			default: 0;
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

	/**
	 * 站立抓索敌 (sub_447276 39617-39700): 射程按体型 BO1→3200/BO2→1200/BO3→2400/其余 1600;
	 * |Δwy|≤500, |Δwz|≤800, 目标须在面前 (39670); AID≥123 (攻击态) 与排除表不可抓 (39673-39698)。
	 */
	public function findGrabTarget(f:Fighter):Fighter {
		var bt = f.bossType;
		var range = bt == 1 ? 3200 : bt == 2 ? 1200 : bt == 3 ? 2400 : 1600;
		var fdir = f.facing > 0 ? 1 : -1;
		for( t in fighters ) {
			if( t == f || t.gone() || t.team == f.team ) continue;
			if( t.invuln > 0 || t.heldBy != null || t.holding != null ) continue; // +304 正抓着人不可被抓 (39650); +288 背负/+292 冻结复刻未建模
			var aid = t.actionId;
			if( aid >= 123 ) continue;
			switch( aid ) {
				case 44, 45, 46, 47, 42, 14, 48, 52, 53, 54, 55, 56, 57, 58, 59, 60,
					62, 63, 64, 75, 78, 79, 26, 82, 85:
					continue;
				default:
			}
			var dx = t.wx - f.wx;
			if( dx * fdir <= 0 || Math.abs(dx) > range ) continue;
			if( Math.abs(t.wy - f.wy) > 500 || Math.abs(t.wz - f.wz) > 800 ) continue;
			return t;
		}
		return null;
	}

	/** 167 冲刺抓索敌 (sub_457731 L45580-45634): 排除自身/同队/无敌/死亡 78-80, |Δwy|≤500, 面前最近。无 AID/wz 过滤。 */
	public function findDashGrabTarget(f:Fighter):Fighter {
		var fdir = f.facing > 0 ? 1 : -1;
		var best:Fighter = null;
		var bestD = 0x7fffffff;
		for( t in fighters ) {
			if( t == f || t.gone() || t.team == f.team || t.invuln > 0 ) continue;
			var dx = t.wx - f.wx;
			if( dx * fdir <= 0 ) continue;
			if( Math.abs(t.wy - f.wy) > 500 ) continue;
			var adx = dx < 0 ? -dx : dx;
			if( adx < bestD ) { bestD = adx; best = t; }
		}
		return best;
	}

	/** 站桩拦冲刺 (sub_446D6F L39471-39595 / 拳树 L11292): 攻方 AID∈{3,4,5,6} 且地面, 目标∈{10,125,126,135,89,188}, 对向, wz 相等, |Δwy|≤500, |Δwx'|≤流派射程。无队伍过滤。槽序首个。 */
	public function findDashIntercept(f:Fighter):Fighter {
		if( f.airborne || f.holdPartner != null || f.carriedBy != null || f.holding != null ) return null;
		var fdir = f.facing > 0 ? 1 : -1;
		var range = switch( f.type ) { case 1: 1600; case 2: 1200; case 3: 3200; case 4: 3600; default: 2400; };
		for( t in fighters ) {
			if( t == f || t.gone() || t.invuln > 0 ) continue;
			if( t.holding != null || t.heldBy != null || t.holdPartner != null || t.carriedBy != null ) continue;
			if( (f.facing > 0) == (t.facing > 0) ) continue; // L39516 对向
			var aid = t.actionId;
			if( aid != Aids.RUN && aid != Aids.RUN_PUNCH && aid != Aids.RUN_KICK
				&& aid != Aids.CONVULSE && aid != Aids.CONVULSE2 && aid != 188 ) continue;
			if( t.wy - f.wy > 500 || f.wy - t.wy > 500 ) continue;
			if( t.wz != f.wz ) continue; // L39574 必须相等, 不是容差
			var tx = interceptAdjWx(t);
			var dx = tx - f.wx;
			if( dx * fdir <= 0 ) continue; // 面前, 等 x 不算
			if( dx < 0 ) dx = -dx;
			if( dx > range ) continue;
			return t;
		}
		return null;
	}

	/** 目标当前帧攻/受框朝向侧前伸加到 wx (L39522-39568); 无帧则不伸。 */
	function interceptAdjWx(t:Fighter):Int {
		var ext = 0.0;
		function consider(box:Null<{ l:Float, t:Float, r:Float, b:Float }>) {
			if( box == null ) return;
			if( t.facing > 0 ) {
				var r = box.r - t.x;
				if( r > ext ) ext = r;
			} else {
				var l = box.l - t.x;
				if( l < ext ) ext = l;
			}
		}
		consider(t.hurtBox());
		consider(t.attackBox());
		return t.wx + Std.int(ext * 100);
	}

	/** 134 近身重击索敌 (sub_474032 56905-56951): 目标须 AID==15 弯腰态且不同队, |Δwx|<3200, |Δwz|≤1699, |Δwy|≤599 (原版按 /100 除法量化) */
	public function findBendTarget(f:Fighter):Fighter {
		for( t in fighters ) {
			if( t == f || t.gone() || t.team == f.team ) continue;
			if( t.actionId != Aids.HIT_BEND ) continue;
			if( Math.abs(t.wx - f.wx) >= 3200 ) continue;
			if( Math.abs(t.wz - f.wz) > 1699 || Math.abs(t.wy - f.wy) > 599 ) continue; // /100≤16 → ≤1699, /100≤5 → ≤599 (56929-56933)
			return t;
		}
		return null;
	}

	/** 举起索敌 (sub_446814 39307-39361): 44/45 且 pending 同值, |dx|≤600 |dy|≤500 wz 相等, 存活非+177 非被举; 无队伍过滤 */
	public function findLiftTarget(f:Fighter):Fighter {
		for( t in fighters ) {
			if( t == f || t.gone() || t.carriedBy != null ) continue;
			if( t.actionId != Aids.HELD_FRONT && t.actionId != Aids.HELD_SIDE ) continue;
			if( t.subActionId != t.actionId ) continue; // +428==+432 (39317 区)
			if( t.invuln > 0 ) continue; // +177
			if( Math.abs(t.wx - f.wx) > 600 || Math.abs(t.wy - f.wy) > 500 || t.wz != f.wz ) continue;
			return t;
		}
		return null;
	}

	/** 地面殴打索敌 (sub_446A62 39363-39440 a3=0): 44..47, |dx|≤1600 |dy|≤500, wz 相等, 存活异队 */
	public function findPoundTarget(f:Fighter):Fighter {
		return findDownedStrikeTarget(f, false);
	}

	/** あんますぺしゃる索敌 (sub_446A62 a3=1 L39416-39426): 仅 44/45, 朝向配对, 身前 margin 800 (美铃 0) */
	public function findAnmaTarget(f:Fighter):Fighter {
		return findDownedStrikeTarget(f, true);
	}

	function findDownedStrikeTarget(f:Fighter, anma:Bool):Fighter {
		for( t in fighters ) {
			if( t == f || t.team == f.team || t.gone() || t.invuln > 0 ) continue;
			if( t.actionId < Aids.HELD_FRONT || t.actionId > Aids.HELD_SIDE2 ) continue;
			if( t.carriedBy != null ) continue;
			if( Math.abs(t.wx - f.wx) > 1600 || Math.abs(t.wy - f.wy) > 500 || t.wz != f.wz ) continue;
			if( anma ) {
				if( t.actionId == Aids.HELD_BEHIND || t.actionId == Aids.HELD_SIDE2 ) continue; // 跳过 46/47
				var sameFace = (f.facing > 0) == (t.facing > 0);
				if( t.actionId == Aids.HELD_FRONT && sameFace ) continue; // 44 须对向
				if( t.actionId == Aids.HELD_SIDE && !sameFace ) continue; // 45 须同向
				var dx = t.wx - f.wx;
				var margin = t.bossType == 1 ? 0 : 800; // sub_425E70==1 → 0
				if( f.facing > 0 ) { if( dx < margin ) continue; }
				else { if( dx > -margin ) continue; }
			}
			return t;
		}
		return null;
	}

	/** 踩体索敌 (sub_444DE2 38651-38696, a3=44 再 45, a4=0, a5=6, a6=2):
	 *  仅倒地 44/45, |dz|≤16px, |dx|<6px, |dy|≤5px, 异队, 存活/无人踩/未被举, 取 |dx| 最近。 */
	public function findClimbTarget(f:Fighter):Fighter {
		var best:Fighter = null, bd = 0x7fffffff;
		for( t in fighters ) {
			if( t == f || t.team == f.team ) continue;
			if( t.actionId != Aids.HELD_FRONT && t.actionId != Aids.HELD_SIDE ) continue;
			if( t.gone() || t.carriedBy != null || t.steppedBy != null || t.invuln > 0 ) continue;
			if( Math.abs(t.wz - f.wz) > 1600 ) continue;
			var dx = t.wx - f.wx; if( dx < 0 ) dx = -dx;
			if( dx >= 600 ) continue; // C v8 < 6px
			if( Math.abs(t.wy - f.wy) > 500 ) continue;
			if( dx < bd ) { bd = dx; best = t; }
		}
		return best;
	}

	/** 喘气搂抱索敌 (sub_444DE2 38635-38698 + sub_402C05 11498-11536):
	 *  target.actionId == Aids.HIT_BEND (15), |wz - f.wz| <= 1600, |wy - f.wy| <= 500,
	 *  前方扇区 (facing > 0 ? target.wx > f.wx : target.wx < f.wx),
	 *  水平距离 |target.wx - f.wx| < 1600, 异队, 存活, 未被抓 (heldBy == null), 无敌清 (+177=0)。
	 *  取 |dx| 最近者。
	 */
	public function findPantingTarget(f:Fighter):Fighter {
		var best:Fighter = null, bd = 0x7fffffff;
		for( t in fighters ) {
			if( t == f || t.team == f.team || t.gone() || t.heldBy != null || t.invuln > 0 ) continue;
			var st = t.subActionId != t.actionId ? t.subActionId : t.actionId;
			if( st != Aids.HIT_BEND ) continue;
			if( Math.abs(t.wz - f.wz) > 1600 || Math.abs(t.wy - f.wy) > 500 ) continue;
			if( f.facing > 0 && t.wx <= f.wx ) continue;
			if( f.facing < 0 && t.wx >= f.wx ) continue;
			var dx = Math.abs(t.wx - f.wx);
			if( dx >= 1600 ) continue;
			if( dx < bd ) {
				bd = Std.int(dx);
				best = t;
			}
		}
		return best;
	}

	/**
	 * 同队合体技索敌 (sub_465E7E L51316-51403):
	 * 同队, 存活, 非自身, 均无武器 (!holdWeapon), 均非浮空/倒地 (!airborne, !dead, hp > 0),
	 * 未被举/持/踩 (heldBy==null, holding==null, holdPartner==null, carriedBy==null),
	 * 同伴在地面待机/行走 (3 IDLE, 4 WALK, 6 IDLE_WINK),
	 * 朝向相反 (f.facing != t.facing),
	 * 面向同伴移动 (dx > 0 && f.facing > 0 || dx < 0 && f.facing < 0),
	 * 距离: 800 <= |dx| <= 1600 (8px..16px), |dy| <= 500 (5px), |dz| <= 800 (8px).
	 */
	public function findCombinePartner(f:Fighter):Null<Fighter> {
		if( !comboMove || mode == 4 || mode == 2 ) return null; // がったいわざのしよう (mode4 快速対戦/mode2 生存均强制关, C L41672/L41713)
		var best:Fighter = null, bd = 0x7fffffff;
		for( t in fighters ) {
			if( t == f || t.team != f.team || t.gone() || t.dead || t.hp <= 0 ) continue;
			if( t.holdWeapon || t.airborne || t.heldBy != null || t.holding != null || t.holdPartner != null || t.carriedBy != null ) continue;
			if( t.brain != null && t.brain.combineKind == 1 && t.brain.combineTimer > 0 ) continue;
			if( f.brain != null && f.brain.combineKind == 1 && f.brain.combineTimer > 0 ) continue;
			var st = t.subActionId != t.actionId ? t.subActionId : t.actionId;
			if( st != Aids.IDLE && st != Aids.WALK && st != Aids.IDLE_WINK && st != Aids.COMBINE_WAIT ) continue;
			if( f.facing == t.facing ) continue;
			var dx = t.wx - f.wx;
			if( (dx > 0 && f.facing <= 0) || (dx < 0 && f.facing >= 0) ) continue;
			var adx = Math.abs(dx);
			if( adx < 800 || adx > 1600 ) continue;
			var ady = Math.abs(t.wy - f.wy);
			if( ady > 500 ) continue;
			var adz = Math.abs(t.wz - f.wz);
			if( adz > 800 ) continue;
			var totalDist = Std.int(adx + ady);
			if( totalDist < bd ) {
				bd = totalDist;
				best = t;
			}
		}
		return best;
	}

	/**
	 * Select+ABC 合体邀请 (sub_46622B L51444-51614):
	 * 不立即改 ActionID; 只对同队 CPU 写 AI mode 6/7 + 台词 128..133。
	 * a3=3 取消跟踪本发起者的 mode 6/7。
	 */
	public function inviteCombine(inviter:Fighter, kind:Int):Null<Fighter> {
		if( inviter == null ) return null;
		if( kind == 3 ) {
			cancelCombineInvite(inviter);
			inviter.dissolveCombine();
			return null;
		}
		if( !comboMove || mode == 4 || mode == 2 ) return null;
		if( kind != 1 && kind != 2 ) return null;
		var best:Fighter = null;
		var bd = 0x7fffffff;
		for( t in fighters ) {
			if( t == inviter || t.team != inviter.team || t.gone() || t.dead || t.hp <= 0 ) continue;
			if( t.brain == null ) continue; // 只邀请 CPU (sub_41BEA6)
			var d = Std.int(Math.abs(t.wx - inviter.wx) + Math.abs(t.wy - inviter.wy));
			if( d < bd ) {
				bd = d;
				best = t;
			}
		}
		if( best == null ) return null;
		var brain = best.brain;
		if( brain.isCombineBusy() ) {
			best.taunt(130); // ムリ
			return null;
		}
		if( brain.combineTimer > 0 && brain.combineFocus == inviter
			&& ((kind == 1 && brain.mode == 6) || (kind == 2 && brain.mode == 7)) ) {
			best.taunt(132 + Rnd.n(2)); // あわてんな/わかってる
			return best;
		}
		if( brain.combineTimer > 0 && brain.combineFocus != null && brain.combineFocus != inviter
			&& (brain.mode == 6 || brain.mode == 7 || brain.mode == 8) ) {
			best.taunt(130 + Rnd.n(2)); // ムリ/ヤダ
			return null;
		}
		best.taunt(128 + Rnd.n(2)); // ＯＫ/りょうかい
		brain.setCombineInvite(inviter, kind);
		if( inviter.brain != null ) inviter.brain.setCombineIssuer(best, kind);
		return best;
	}

	/** Select+C: 清跟踪发起者的 AI 6/7/8, 并解散发起者已结成的举起/抱住 */
	public function cancelCombineInvite(inviter:Fighter) {
		for( t in fighters ) {
			if( t == inviter || t.team != inviter.team || t.brain == null ) continue;
			var br = t.brain;
			if( br.combineFocus == inviter && (br.mode == 6 || br.mode == 7 || br.mode == 8) ) {
				br.clearCombineInvite();
				t.taunt(128 + Rnd.n(2));
			}
		}
		if( inviter.brain != null ) inviter.brain.clearCombineInvite();
	}

	/**
	 * 同队站立举起: 复用 +288/+292 头顶胶合 (sub_417780 z−2400), 非 64 举尸动画。
	 * 发起者搬运、同伴骑头顶, 水平同步后可走。
	 */
	public function startCombineLift(carrier:Fighter, rider:Fighter):Bool {
		if( !comboMove || mode == 4 || mode == 2 ) return false;
		if( carrier == null || rider == null || carrier == rider ) return false;
		if( carrier.team != rider.team ) return false;
		if( carrier.gone() || rider.gone() || carrier.hp <= 0 || rider.hp <= 0 ) return false;
		if( carrier.holdWeapon || rider.holdWeapon ) return false;
		if( carrier.holdPartner != null || rider.holdPartner != null ) return false;
		if( carrier.holding != null || rider.holding != null ) return false;
		if( carrier.carriedBy != null || rider.carriedBy != null ) return false;
		if( carrier.airborne || rider.airborne ) return false;
		carrier.holdPartner = rider;
		rider.carriedBy = carrier;
		carrier.partnerTarget = rider;
		rider.partnerTarget = carrier;
		carrier.isCombineLeader = true;
		rider.isCombineLeader = false;
		carrier.combineAura = 0; // +4 气场特效槽 (84 投出时窗 sub_420FA1 用)
		carrier.combineAuraDir = 1;
		carrier.combineAuraStep = 15 + 5 * Std.int(carrier.combineCount / 3); // 15+5×(+325/3)
		rider.velX = rider.velY = rider.velZ = 0;
		rider.decX = rider.decY = 0;
		rider.wx = carrier.wx;
		rider.wy = carrier.wy;
		rider.wz = carrier.wz - 2400;
		if( rider.brain != null ) rider.brain.clearCombineInvite();
		if( carrier.brain != null ) carrier.brain.clearCombineInvite();
		return true;
	}

	/**
	 * +453/+461 入场 memset (84 tick1 L28281-28282 / 85 领队 t61 L28408-28409):
	 * 合体选敌前清攻方全部命中槽 — 入场前刚被该攻方打过的敌人重新可被选/可被打。
	 * 复刻等价 = 删该攻方全部 lastHit 条目与 weaponClaims 键 (memset 0 = 无记录 = 重获资格)。
	 */
	public function clearHitMarks(atk:Fighter) {
		var ai = fighters.indexOf(atk);
		for( k in lastHit.keys() )
			if( lastHit.get(k).atkIdx == ai ) lastHit.remove(k);
		for( k in weaponClaims.keys() )
			if( k.indexOf(ai + ":") == 0 ) weaponClaims.remove(k);
	}

	// +453[槽] 命中标记等价物: lastHit 封锁条目即「已标不可重选」
	// — 数值冷却(until>tick)或动作域 255 封锁(未 armed)都算已标
	function combineHitMarked(atk:Fighter, tgt:Fighter):Bool {
		var e = lastHit.get(fighters.indexOf(atk) + ":" + fighters.indexOf(tgt));
		return e != null && (e.until > tick || !e.armed);
	}

	/** 合体技目标选择 (sub_466127): 合格敌人中随机取一 — 存活(sub_41BE56:78/79/80,不查hp)/异队/非无敌(+177)/未被标(+312锁, +453命中冷却) */
	public function pickCombineTarget(f:Fighter):Null<Fighter> {
		var pool:Array<Fighter> = [];
		for( t in fighters ) {
			if( t == f || t.gone() || t.dead ) continue; // C 不查 hp — 被击倒未死(44-47)仍可选可被打
			if( t.team == f.team ) continue;
			if( t.invuln > 0 ) continue;               // sub_4263D0 = +177
			if( t.combineTargetMark ) continue;
			if( combineHitMarked(f, t) ) continue;     // +453[槽] 命中冷却排除
			pool.push(t);
		}
		if( pool.length == 0 ) return null;
		return pool[Rnd.n(pool.length)];
	}

	/** 95 变身目标 (sub_46588C L51145-51171): 随机取存活槽 — 非自身、未消灭(78/79/80)、非 Boss(+188==0), 不限敌我 */
	public function findMorphTarget(f:Fighter):Null<Fighter> {
		var pool:Array<Fighter> = [];
		for( t in fighters )
			if( t != f && !t.gone() && t.bossType == 0 ) pool.push(t);
		return pool.length == 0 ? null : pool[Rnd.n(pool.length)];
	}

	/** 查找最近的存活敌方斗士 */
	public function findNearestEnemy(f:Fighter):Null<Fighter> {
		var best:Fighter = null;
		var bd = 1e9;
		for( t in fighters ) {
			if( t == f || t.gone() || t.dead || t.hp <= 0 ) continue;
			if( t.team == f.team ) continue;
			var dx = t.wx - f.wx;
			var dy = t.wy - f.wy;
			var d = dx * dx + dy * dy;
			if( d < bd ) {
				bd = d;
				best = t;
			}
		}
		return best;
	}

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

	/**
	 * 场景 12 躲避球工厂刷球机制 (Stage12_Obj.txt + sub_48CD23 L69199-69354):
	 * 开战 120 tick 后启动, 左右端交替发射, 具有 5 种模式 (*SHOOT1..5):
	 * 0 (SHOOT1): 普通球 vx=500, dmg=50, SE53
	 * 1 (SHOOT2): 贯通球 vx=650, dmg=50, 高穿透, 闪烁, SE29+51
	 * 2 (SHOOT3): 坚果球 vx=750, z=-8000, vz=-400, az=30, dmg=75, 高跳抛射, SE2+29+51
	 * 3 (SHOOT4): 圆环曲球 vx=150, z=-1200, dmg=50, 波浪轨迹, SE29
	 * 4 (SHOOT5): 压缩球 vx=500, z=-8000, vz=-400, az=30, dmg=150, 重压击倒, SE2+29+51
	 */
	function tickStage12Balls() {
		if( tick < 120 ) return;
		stage12Timer++;
		var activeFactoryBalls = 0;
		for( w in weapons ) {
			if( w.active && w.isFactoryBall && (w.state == WeaponEnt.FLY || w.state == WeaponEnt.ROLL || w.lostTimer > 0) ) {
				activeFactoryBalls++;
			}
		}
		if( activeFactoryBalls >= 2 ) return;
		if( stage12Timer < 90 ) return;
		stage12Timer = 0;

		var w = new WeaponEnt(this);
		w.active = true;
		w.wtype = 12;
		w.frame = 165;
		w.variant = 0;
		w.power = 200;
		w.isFactoryBall = true;
		w.state = WeaponEnt.FLY;
		w.thrown = true;
		w.hitOk = true;
		w.kType = 5;
		w.hitType = 0;
		w.thrower = null;

		var leftSide = (stage12Side == 0);
		stage12Side = (stage12Side + 1) % 2;
		var dirS = leftSide ? 1 : -1;
		w.dir = leftSide ? 1 : 0;
		w.x = leftSide ? -1200 : (fieldWidth() + 12) * 100;
		w.z = -1200;

		var pat = stage12Pattern;
		stage12Pattern = (stage12Pattern + 1) % 5;
		w.specialShoot = pat + 1; // 1..5

		switch( pat ) {
			case 0: // SHOOT1: 普通球
				w.y = (24 + Rnd.n(Std.int(56))) * 100;
				w.vx = 500 * dirS;
				w.vy = 0; w.vz = 0; w.az = 0;
				w.dmg = 50;
				kd.res.SoundBank.playSe("Special04");
			case 1: // SHOOT2: 贯通球
				w.y = (24 + Rnd.n(Std.int(56))) * 100;
				w.vx = 650 * dirS;
				w.vy = 0; w.vz = 0; w.az = 0;
				w.dmg = 50;
				w.piercing = true;
				kd.res.SoundBank.playSe("Dash");
			case 2: // SHOOT3: 坚果球 (高空重力下砸)
				w.y = (24 + Rnd.n(Std.int(56))) * 100;
				w.z = -9200;
				w.vx = 750 * dirS;
				w.vy = Rnd.n(Std.int(100)) - 50;
				w.vz = -(Rnd.n(Std.int(10)) + 1) * 30;
				w.az = 30;
				w.dmg = 75;
				kd.res.SoundBank.playSe("Jump");
			case 3: // SHOOT4: 圆环波浪球 (地面 X-Y 水平二维正弦回旋)
				w.y = 5600;
				w.z = -1200;
				w.vx = 150 * dirS;
				w.ax = 30 * dirS;
				var up = (Rnd.n(2) == 0);
				w.vy = (up ? 300 : -300);
				w.ay = (up ? -20 : 20);
				w.vz = 0; w.az = 0;
				w.dmg = 50;
				w.piercing = true;
				kd.res.SoundBank.playSe("Dash");
			default: // SHOOT5: 压缩球 (高空超高速重击压杀)
				w.y = (24 + Rnd.n(Std.int(56))) * 100;
				w.z = -9200;
				w.vx = 500 * dirS;
				w.vy = Rnd.n(Std.int(100)) - 50;
				w.vz = -(Rnd.n(Std.int(10)) + 1) * 30;
				w.az = 30;
				w.dmg = 150;
				w.hitType = 11; // 强压重击
				kd.res.SoundBank.playSe("Jump");
		}
		weapons.push(w);
	}

	/** 关卡机关大炮与弹射陷阱 (sub_4126CE:16769 检测 → sub_41D3D7:20661 执行 → sub_488EAC:67317 查表)。
	 *  踩上 terrain-10 格 (wz 已到该格面或更低, 落地那拍亦可触发) 先释放持人 (+304 链 L20667-20688),
	 *  再按 {trigX,trigX+1}×trigY 命中触发项查 16B 目标记录; 显式槽越界 → 不传送;
	 *  exitSel: 0→rand%2+1, 1→SA140, 2→SA141, ≥3→仅传送不改动作。 */
	function tickStageEtcData() {
		if( map == null || map.etcData == null || map.etcData.triggers == null || map.etcData.triggers.length == 0 ) return;
		for( f in fighters ) {
			if( f.gone() || f.actionId == Aids.DEAD_GONE || f.actionId == Aids.READY || f.actionId == Aids.VICTORY ) continue;
			var tx = Std.int(Math.floor(f.wx / 800.0));
			var ty = Std.int(Math.floor(f.wy / 800.0));
			// C v105==10 门: 脚下格须为 terrain-10, 且脚底在格面或更低 (-v100<=+336)
			var cell = map.cellAt(tx, ty);
			if( cell == null || cell.terrainType != 10 ) continue;
			var gpx = map.groundPx(Std.int(f.wx / 100), Std.int(f.wy / 100));
			if( gpx == kd.stage.StageMap.PIT || gpx == kd.stage.StageMap.WALL || f.wz < -gpx * 100 ) continue;
			f.dropHeld(); // 踩 terrain-10 即解除抱持 (sub_41D3D7 查表前 +304 释放链, 无表亦生效)
			for( trig in map.etcData.triggers ) {
				var v5 = trig.tx - tx;
				if( (v5 == 0 || v5 == -1) && ty == trig.ty ) {
					var targets = map.etcData.targets;
					if( targets == null || targets.length == 0 ) break;
					var slot = trig.targetSlot;
					if( slot == 0 ) slot = Rnd.n(targets.length) + 1;
					else if( slot > targets.length ) break; // C sub_488EAC: 显式槽越界 → 返 0 不传送
					var tgt = targets[slot - 1];
					// sub_41D3D7 L20698-20720: +328/+332/+336=100*目标xyz; +424=(b12==1);
					// +176=0/+177=0 (不闪不无敌), +178=1; +340..+384 全清零
					f.wx = tgt.dx * 100;
					f.wy = tgt.dy * 100;
					f.wz = tgt.dz * 100;
					f.facing = (tgt.dir == 1) ? 1 : -1;
					f.resetMotion();
					f.invuln = 0;
					var sel = tgt.flightAction; // exitSel (目标记录 +13)
					if( sel == 0 ) sel = Rnd.n(2) + 1;
					if( sel == 1 || sel == 140 ) {
						f.airborne = true;
						f.setStateHard(Aids.CANNON_FLIGHT);
						// 140 人体炮弹 (sub_426990 case 0x8C, 28096-28102): 抛物线
						f.velX = f.facing * 450;
						f.velZ = -350;
						f.gravity = 30;
						kd.res.SoundBank.playSe("Taihou");
					} else if( sel == 2 || sel == 141 ) {
						f.airborne = true;
						f.setStateHard(Aids.CANNON_FLIGHT2);
						// 141 机关滑行 (case 0x8D, 28121-28126): 水平直线, +352=-v/90 线性减速,
						// 无重力无竖直位移, 落地判定整段跳过 (LABEL_654, 17321) — 与 140 抛物线轨迹完全不同
						f.velX = f.facing * 600;
						f.decX = -Std.int(f.velX / 90);
						kd.res.SoundBank.playSe("Taihou");
					}
					// exitSel ≥3: 仅传送, 不改动作 (C 不写 +432)
					break;
				}
			}
		}
	}

	static inline function intersect(a:{ l:Float, t:Float, r:Float, b:Float }, b:{ l:Float, t:Float, r:Float, b:Float }):Bool {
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

	/** Opcode 42 伤害: a4(+344)==0 直读 +284；否则 4*atk/(def*a4/100)，背袭防御×85% (L40434-40453) */
	function stageBoxDamage(f:Fighter, box:kd.parsers.Types.StageAttackBox, dir:Int):Int {
		if( box.defScale == 0 ) return box.damage;
		var d = defenseStat(f);
		if( dir == f.facing ) d = Std.int(d * 85 / 100);
		if( d <= 0 ) d = 1;
		var scaled = Std.int(d * box.defScale / 100);
		if( scaled <= 0 ) scaled = 1;
		var dmg = Std.int(4 * box.damage / scaled);
		return dmg <= 0 ? 1 : dmg;
	}

	/** 关卡机关攻击判定盒检测 (IDA sub_448929 / sub_474234 / Opcode 42) */
	public function tickStageAttackBoxes() {
		if( stage == null || stage.vm == null ) return;
		var vm = stage.vm;
		for( obj in vm.objects ) {
			var box = obj.attackBox;
			if( box == null || !box.active ) continue;

			var ox = obj.x * 100;
			var oy = obj.y * 100;
			var oz = obj.z * 100;

			var minX = ox + box.x1 * 100;
			var maxX = ox + box.x2 * 100;
			if( minX > maxX ) { var t = minX; minX = maxX; maxX = t; }

			for( fi in 0...fighters.length ) {
				var f = fighters[fi];
				if( f.gone() || f.dead || f.actionId == Aids.DEAD_GONE || f.actionId == Aids.READY || f.actionId == Aids.VICTORY ) continue;
				if( f.invuln > 0 ) continue;
				if( fi < obj.cooldowns.length && obj.cooldowns[fi] > 0 ) continue;

				// 1. 物理纵深检查 (z1, z2 代表地面物理 Y 轴容差)
				var depthOk = (f.wy >= oy + box.z1 * 100 && f.wy <= oy + box.z2 * 100);
				if( !depthOk ) continue;

				// 2. 2D 投影面 AABB 相交检查
				// 2. 2D 投影面 AABB 相交检查
				var fMinX = f.wx - 1600;
				var fMaxX = f.wx + 1600;

				// 机关高度盒: 以 obj.z 为基准叠加 (y1, y2) 垂直高度偏移
				var bMinY = -(obj.z * 100) + box.y1 * 100;
				var bMaxY = -(obj.z * 100) + box.y2 * 100;
				if( bMinY > bMaxY ) { var t = bMinY; bMinY = bMaxY; bMaxY = t; }

				// 斗士受击高度: 脚底 wz (向上为负), 头顶 wz - 4800
				var fMinY = f.wz - 4800;
				var fMaxY = f.wz;
				if( fMinY > fMaxY ) { var t = fMinY; fMinY = fMaxY; fMaxY = t; }

				var overlapX = !(fMaxX < minX || fMinX > maxX);
				var overlapY = !(fMaxY < bMinY || fMinY > bMaxY);

				if( overlapX && overlapY ) {
					f.hitsTaken++; // C 40480: stage collision has no attacker callback.
					var dir = (f.wx < ox) ? -1 : 1;
					var dmg = stageBoxDamage(f, box, dir);
					if( !terrainDamage ) dmg = 0;
					if( f.battle == null ) f.battle = this;
					if( box.guardable && f.actionId == Aids.GUARD ) {
						// 可格挡 (SHOOT1 a3=1): 走 407756 防御块 — 成功无弹字
						f.hurt(dmg, f, box.hitType);
					} else {
						// 机关命中: sub_448929 L40480 → 407756, 倒地须 forceState 击飞
						f.hurtFromStage(dmg, box.hitType, dir);
					}
					if( fi < obj.cooldowns.length ) {
						obj.cooldowns[fi] = (box.cooldown > 0) ? box.cooldown : 120;
					}
					if( f.hp <= 0 && onKo != null ) onKo(f);
					// Opcode 4 槽 3 = 攻击盒命中跳表 (sub_48DC76)；dest<0 为贯通不跳
					if( obj.collisionSlots != null && obj.collisionSlots.length > 2 && obj.collisionSlots[2] >= 0 ) {
						vm.fireCollision(obj, 2);
					}
				}
			}
		}
	}
}
