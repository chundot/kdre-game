package kd.core;

import kd.parsers.Types;
import kd.res.Assets;

/**
 * StoryData — 故事模式跨状态数据 (原版 manager+11436 区段 / profile +11816/+11892)。
 *
 * - 配置项 = 状态 4 ストーリーモードコンフィグ (sub_47482E/47494F/474BC1) 的 9 项, 存储偏移见注释;
 * - 自创角色 profile (76 字节/人 → 复刻为 StoryProfile): 名字/けつえき型(+15)/誕生日(+13/+14)/
 *   数值生成公式 = sub_45948C (L46328-46536);
 * - 赛程 = sub_45B65A (pair.txt 或随机), くみあわせひょう (状态 15) 消费。
 */
class StoryProfile {
	public var name:String = "";
	public var blood:Int = 0;        // 0=Ａ 1=Ｂ 2=ＡＢ 3=Ｏ (profile+15)
	public var month:Int = 1;        // profile+13
	public var day:Int = 1;          // profile+14
	public var level:Int = 1;
	public var hp:Int = 200;
	public var punch:Int = 30;
	public var kick:Int = 30;
	public var thw:Int = 30;
	public var weapon:Int = 30;
	public var wt:Int = 30;
	public var rev:Int = 35;
	public var agl:Int = 80;
	public var jmp:Int = 50;
	public var def:Int = 30;
	public var typeId:Int = 0;       // profile+16
	public var faceId:Int = 19;      // profile+20 (19..22)
	public var headId:Int = 0;       // profile+21 / def.headId
	public var skinId:Int = 0;       // profile+22 / def.skinId
	public var specials:Array<Int> = [0, 0, 0];
	public var created:Bool = false; // true=自创编辑, false=选了基础角色
	public var baseCharId:Int = -1;  // 基础角色路径: CharData 索引+1 (profile+18)
	public var expCarry:Int = 0;     // profile+27, 0..99
	public var pendingLevelUps:Int = 0;
	public var growthRate:Array<Int> = [12, 12, 12, 12, 12, 12, 9, 12, 12, 12];
	public var growthCarry:Array<Int> = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
	public var hidden:Array<Int> = [0, 0, 0, 0, 0]; // +71..75：阈值34/17×4，技能128/131/132/133/134

	public function new() {}

	/** 转成战斗用 CharacterDef (自创角色经 sub_41D84A 从 profile 直灌角色对象) */
	public function toDef():CharacterDef {
		return {
			name: name, faceId: faceId, headId: headId, skinId: skinId, typeId: typeId,
			hp: hp, punch: punch, kick: kick, thw: thw, weapon: weapon, wt: wt,
			agl: agl, jmp: jmp, rev: rev, def: def, specials: specials
		};
	}
}

class StoryData {

	// ---------- 状态 4 設定 (9 项, 偏移为原版 manager 偏移) ----------
	public static var difficulty:Int = 2;        // +11805 0=ちょやさ 1=やさしい 2=ふつう 3=むずかしい 4=ちょむず
	public static var friendlyFire:Bool = false; // +11664 みかたどうしのあたりはんてい
	public static var cpuCombo:Int = 0;          // +11807 0=ファイル 1=ランダム
	public static var weaponCount:Int = 4;       // +11614 0..8 (ctor 初值 4, 69804-69812)
	public static var totalTeams:Int = 8;        // +11688 2..16 (いちどにたたかうチームすう 的倍数)
	public static var battleTeams:Int = 4;       // +11812 2..4
	public static var combineMove:Bool = true;   // +11660 がったいわざのしよう
	public static var groundDamage:Bool = true;  // +11683 ちけいダメージ あり/なし
	public static var instantKillGround:Bool = true; // +11684 そくしちけい あり/なし
	/** +11808..11: [weaponType0+1, weaponType1+1, power0&255, power1&255]. */
	public static var heldWeapons:Array<Int> = [0, 0, 0, 0];
	/** C +13100; retained for status/ranking/save visits, invalidated by a new result or load. */
	public static var anteroomPose:Int = 0;

	// ---------- 自创 profile (原版 +11816[0] / +11892[1]) ----------
	public static var profiles:Array<StoryProfile> = [new StoryProfile(), new StoryProfile()];

	// ---------- 赛程积分 ----------
	public static var round:Int = 1;                       // +11690 联赛 1..17，终章 18..20
	public static var points:Array<Int> = [];              // +11692 每队 POINT
	/** +11788[队] 队色字节: pair.txt 色列-1 (0 列=随机); 随机补的队 rand%调色板数。
	 *  故事战斗调色板不吃它 — C mode1 走 +194=+193+1 桶序号 (L39153-39154),
	 *  +2612 槽色仅在 mode0/4 (対戦/勝抜き) 经 L39156 喂调色板。 */
	public static var teamColors:Array<Int> = [];
	public static var enemyBaseLevel:Int = 0;              // +11814, 周回敌方等级基准
	public static var resultRanks:Array<Array<Int>> = [];  // 状态16：每场各槽名次
	public static var resultCommitted:Bool = false;
	public static var resultPlayerStats:Array<{ hp:Int, maxHp:Int, actionId:Int, ?hitsGiven:Int, ?hitsTaken:Int, ?dashMoveBalance:Int, ?jumpMoveBalance:Int }> = [];
	public static var pitCount:Int = 0;                     // +11691，故事队累计坠穴数
	public static var clearCount:Int = 0;                   // +11806，通关次数（0..255）
	/**
	 * +13044[0]：本章玩家队名次（1=胜出，≥3 败退）。**经存档持久化** —— 原版 Save 文件把它按字节写入
	 * (sub_460412 L49096) 并在读档时还原 (L49377)。准备室 (状态 19) 的胜负姿势分派
	 * (sub_45DC7E L48248-48255) 与胜负 BGM (L48287) 都读它，因此**载入存档后必须恢复**，
	 * 否则玩家明明打赢了存档、读档后却演败者姿势。0=未知（原版未初始化值）。
	 */
	public static var playerRank:Int = 0;
	public static var lastSaveSlot:Int = 0;                 // +13124，上次操作的存档槽（0..5）
	/** 18..20 回合的 sub_462BA9 setup 号；0 表示普通联赛编成。 */
	public static var finalSetup:Int = 0;
	public static var finalCharIds:Array<Int> = [];
	public static var finalTypes:Array<Int> = [];
	/** 保存 C 侧 BossType：setup3=1/2（美铃两变体），setup4=3/4（双截龙）。 */
	public static var finalBossTypes:Array<Int> = [];
	/** Demo 脚本 v0..v7 共用变量区（原版 dword_4B9AEC 起）。 */
	public static var demoVars:Array<Int> = [0, 0, 0, 0, 0, 0, 0, 0];
	/** Legacy reset compatibility; a round0 save now resumes without resetting profiles. */
	public static var preserveMetaOnReset:Bool = false;

	/** 流程标记: 0=非故事编辑流 (かちぬき等), 1=1P, 2=2P (原版 +11968) */
	public static var editMode:Int = 0;
	/** 当前编辑/确认的玩家序号 (原版 +2568) */
	public static var editIdx:Int = 0;
	/** 自创角色合成定义 (确认开战时生成; BattleScene makeFighter 注入, 原版 sub_41D84A 等价) */
	public static var playerDef:Null<CharacterDef> = null;

	/**
	 * 新章节: 首次建队 (每队恒 2 人, 队 0 = 玩家队) 后按 いちどにたたかうチームすう 抽签分组
	 * (sub_461D3E L49617-49709: 轮数 = さんか/いちどに, 玩家队换到所在场槽 0)。
	 */
	public static function newChapter() {
		finalSetup = 0;
		playerRank = 0; // 新章节重置 +13044（本章尚无名次）
		finalCharIds = [];
		finalTypes = [];
		finalBossTypes = [];
		if( teams.length == 0 ) buildTeams();
		battles = [];
		var idx = [for( i in 0...teams.length ) i];
		for( i in 0...idx.length ) {
			var j = Std.int(Math.random() * idx.length);
			var t = idx[i]; idx[i] = idx[j]; idx[j] = t;
		}
		var g:Array<Int> = [];
		for( i in 0...idx.length ) {
			g.push(idx[i]);
			if( g.length == battleTeams ) {
				battles.push(g);
				g = [];
			}
		}
		if( g.length >= 2 ) battles.push(g);
		else if( g.length > 0 && battles.length > 0 ) {
			for( t in g ) battles[battles.length - 1].push(t); // 余队并入末场
		}
		// 玩家队换到所在场槽 0 (原版 L49706-49708)
		battleIdx = 0;
		for( bi in 0...battles.length ) {
			var gi = battles[bi].indexOf(0);
			if( gi < 0 ) continue;
			if( gi > 0 ) {
				battles[bi].splice(gi, 1);
				battles[bi].unshift(0);
			}
			battleIdx = bi;
			break;
		}
	}

	/**
	 * 最终章专用编成（sub_462BA9）：不再经过联赛随机抽签，统一为玩家队 vs 敌队。
	 * setup3 的两种美铃由 C BossType 保留剧情分支；渲染时均映射到美铃资源。
	 */
	public static function prepareFinalBattle(setup:Int) {
		finalSetup = setup;
		switch( setup ) {
			case 1:
				finalCharIds = [16, 17]; finalTypes = [4, 4]; finalBossTypes = [0, 0];
			case 2:
				finalCharIds = [18, 19, 20, 21]; finalTypes = [2, 1, 0, 3]; finalBossTypes = [0, 0, 0, 0];
			case 3:
				finalCharIds = [0]; finalTypes = [0]; finalBossTypes = [pitCount > 3 ? 1 : 2];
			case 4:
				finalCharIds = [0, 0]; finalTypes = [0, 0]; finalBossTypes = [3, 4];
			default:
				finalCharIds = []; finalTypes = []; finalBossTypes = [];
		}
		if( teams.length == 0 ) buildTeams();
		while( teams.length < 2 ) teams.push([0, 0]);
		var shown = finalCharIds.copy();
		if( shown.length == 0 ) shown = [0, 0];
		if( shown.length == 1 ) shown.push(shown[0]);
		teams[1] = shown;
		battles = [[0, 1]];
		battleIdx = 0;
		resultRanks = [];
		resultCommitted = false;
	}

	public static inline function finalDisplayBossType(cBossType:Int):Int {
		return cBossType == 1 || cBossType == 2 ? 1 : (cBossType >= 3 ? 2 : 0);
	}

	/** TigerDemo01 的脚本分支初值：当前玩家队伍的胜率百分比。 */
	public static function seedTigerDemo01Vars() {
		while( demoVars.length < 8 ) demoVars.push(0);
		var point = points.length > 0 ? points[0] : 0;
		demoVars[0] = Std.int(100 * point / Math.max(1, 4 * round));
	}

	/** TigerDemo03 的脚本分支初值；即使玩家跳过演示，也保持与脚本最终结果一致。 */
	public static function seedTigerDemoVars() {
		while( demoVars.length < 8 ) demoVars.push(0);
		var p0 = profiles[0].baseCharId;
		var p1 = profiles[1].baseCharId;
		demoVars[7] = (p0 == 1 && p1 == 5) || (p0 == 5 && p1 == 1) ? 1 : 0;
		demoVars[3] = p0 == 1 ? 0 : (p1 == 1 ? 1 : -1);
	}

	public static function completeEnding() {
		clearCount = Std.int(Math.min(255, clearCount + 1));
		round = 0;
		enemyBaseLevel = Std.int((profiles[0].level + profiles[1].level) / 2);
		finalSetup = 0;
	}

	/**
	 * 建队 (totalTeams 支, 每队 2 人; sub_45B65A L47192-47218):
	 * くみあわせ=ファイル(+11807==0) → pair.txt 填队 1..N (sub_4631F8),
	 * 未填满的队随机补 (L47202-47218: 跳过 16..21 号 + 玩家/同伴已选角色 + 跨队不重复)。
	 */
	static function buildTeams() {
		teams = [];
		points = [];
		teamColors = [0];   // 队 0 = 玩家队, 恒 01p 桶
		var mem0:Array<Int> = [];
		for( m in 0...2 ) {
			var p = profiles[m];
			mem0.push(p.baseCharId > 0 ? p.baseCharId - 1 : 0);
		}
		teams.push(mem0);
		points.push(0);
		var filled = cpuCombo == 0 ? fillFromPair() : 0;
		var palN = Assets.palettes.length > 0 ? Assets.palettes.length : 13;
		var roster = [for( i in 0...Assets.chars.length ) i];
		roster = roster.filter(function(i) return i < 16 || i > 21);
		// L47194-47200: 候选池排除玩家 (profile0+18) 与同伴/2P (profile1+18) 已选角色
		var excl:Array<Int> = [];
		for( m in 0...2 ) {
			var b = profiles[m].baseCharId;
			if( b > 0 ) excl.push(b - 1);
		}
		var legal = roster.filter(function(i) return excl.indexOf(i) < 0);
		var pool = legal.copy();
		// C L47205-47211: pair编成已占用的CPU成员也要从后续随机补员池排除。
		for( t in 1...teams.length ) for( member in teams[t] ) pool.remove(member);
		for( t in (filled + 1)...totalTeams ) {
			var mem:Array<Int> = [];
			for( m in 0...2 ) {
				// C 池耗尽无防护 (16 队×2 人 > 池上限时会死循环); 复刻兜底重装, 放行跨队重复
				if( pool.length == 0 ) pool = legal.copy();
				var pick = pool[Std.int(Math.random() * pool.length)];
				pool.remove(pick);
				mem.push(pick);
			}
			teams.push(mem);
			points.push(0);
			teamColors.push(Std.int(Math.random() * palN));
		}
	}

	/**
	 * pair.txt 编成 (sub_4631F8): 随机无回放抽行, 行名槽 0..2 = 名1/名2/替补,
	 * 槽 3..10 = 通配随机池; 提交 {0,1}|{1,2}|{0,2} (≥2 槽无效 → 行弃用重抽)。
	 * 返回已填队数 (队 1..filled); pair.txt 合法性不排除 16..21 boss 段 (sub_4667C7)。
	 */
	static function fillFromPair():Int {
		var rows = Assets.pairRows;
		var palN = Assets.palettes.length > 0 ? Assets.palettes.length : 13;
		var used = [for( i in 0...rows.length ) false];
		var remaining = rows.length;
		var filled = 0;
		var limit = Std.int(Math.min(totalTeams - 1, rows.length));
		while( filled < limit && remaining > 0 ) {
			// C: rand()%v30+1 → 第 v15 条未用行 (均匀无回放抽取)
			var pick = Std.int(Math.random() * remaining) + 1;
			var r = 0;
			for( i in 0...rows.length ) if( !used[i] && --pick == 0 ) { r = i; break; }
			used[r] = true;
			remaining--;
			var slots = rows[r].slots.copy();
			var flag = [false, false, false];
			var val = [-1, -1, -1];
			var tent:Array<Int> = [];   // 本行暂写成员 (≤2), sub_4667C7 同队去重用
			for( m in 0...3 ) {
				var v = slots[m];
				if( v == -1 ) flag[m] = true;
				else if( v == -2 ) {
					var pool:Array<Int> = [];
					for( n in 3...11 ) if( pairValid(slots[n], filled, tent) ) pool.push(slots[n]);
					if( pool.length > 0 ) {
						v = pool[Std.int(Math.random() * pool.length)];
						slots[m] = v;
					} else flag[m] = true;
				} else if( !pairValid(v, filled, tent) ) flag[m] = true;
				if( !flag[m] && v >= 0 && tent.length < 2 ) tent.push(v);
				val[m] = v;
			}
			var a = -1, b = -1;
			if( !flag[0] && !flag[1] ) { a = val[0]; b = val[1]; }
			else if( flag[0] && !flag[1] && !flag[2] ) { a = val[1]; b = val[2]; }
			else if( !flag[0] && flag[1] && !flag[2] ) { a = val[0]; b = val[2]; }
			if( a < 0 || b < 0 ) continue;   // ≥2 槽无效 → 行弃用, 该队重抽另一行
			teams[filled + 1] = [a, b];
			points[filled + 1] = 0;
			teamColors[filled + 1] = rows[r].color > 0 ? rows[r].color - 1 : Std.int(Math.random() * palN);
			filled++;
		}
		return filled;
	}

	/** sub_4667C7 等价: 负/玩家 (profile0+18) / 同伴 (profile1+18) / 已提交队成员 / 本行暂写 重复 → 无效 */
	static function pairValid(c:Int, parserIdx:Int, tent:Array<Int>):Bool {
		if( c < 0 ) return false;
		if( c == profiles[0].baseCharId - 1 ) return false;
		if( c == profiles[1].baseCharId - 1 ) return false;
		for( t in 1...parserIdx + 1 ) for( m in teams[t] ) if( m == c ) return false;
		return tent.indexOf(c) < 0;
	}

	/**
	 * 一章战斗结算 (状态 16 sub_45C809): 玩家场按实战名次、CPU 场按槽序自动积分;
	 * 2 队场 +4/+2, 3-4 队场 +4/+3/+2/+1 (名次 = 1 + 比它靠前的队数)。
	 * winSlot/battleElim 为战斗内队伍槽 (Battle.team); elim 先灭在前。
	 */
	/** C L41282-41294: capture at the end of WIN, including a defeated holder. */
	public static function captureHeldWeapons(fighters:Array<kd.fighter.Fighter>) {
		for( i in 0...2 ) {
			var w = i < fighters.length ? fighters[i].heldWeapon : null;
			heldWeapons[i] = w == null ? 0 : w.wtype + 1;
			heldWeapons[i + 2] = w == null ? 0 : w.power & 0xFF;
		}
	}

	public static function captureBattleResult(winSlot:Int, battleElim:Array<Int>, fighters:Array<kd.fighter.Fighter>) {
		if( battles.length == 0 || battleIdx >= battles.length ) return;
		resultRanks = [];
		for( bi in 0...battles.length ) {
			var n = battles[bi].length;
			var ranks = [for( i in 0...n ) i + 1];
			if( bi != battleIdx ) {
				for( i in 0...ranks.length ) {
					var j = Std.int(Math.random() * ranks.length);
					var tmp = ranks[i]; ranks[i] = ranks[j]; ranks[j] = tmp;
				}
			}
			resultRanks.push(ranks);
		}
		var bl = battles[battleIdx];
		var ranks = new Map<Int, Int>();
		var next = 1;
		if( winSlot >= 0 && winSlot < bl.length ) {
			ranks.set(winSlot, 1);
			next = 2;
		}
		var el = battleElim.copy();
		el.reverse(); // 后灭 = 名次靠前
		for( s in el ) {
			if( s != winSlot && !ranks.exists(s) && s < bl.length ) {
				ranks.set(s, next);
				next++;
			}
		}
		for( s in 0...bl.length ) {
			if( !ranks.exists(s) ) {
				ranks.set(s, next);
				next++;
			}
		}
		for( s in 0...bl.length ) resultRanks[battleIdx][s] = ranks.get(s);
		// +13044[0] = 玩家所在这场槽 0 的名次 (战斗结束 `*(v113+a1+13044)=1` L40860 / 名次逆序 L40805);
		// 并存进存档 (L49096) 供读档后的准备室还原胜负姿势
		playerRank = ranks.exists(0) ? ranks.get(0) : 0;
		resultPlayerStats = [];
		for( i in 0...2 ) {
			var f = i < fighters.length ? fighters[i] : null;
			resultPlayerStats.push(f == null ? { hp: 0, maxHp: 1, actionId: 80 }
				: { hp: f.hp, maxHp: f.maxHp, actionId: f.actionId, hitsGiven: f.hitsGiven, hitsTaken: f.hitsTaken,
					dashMoveBalance: f.dashMoveBalance, jumpMoveBalance: f.jumpMoveBalance });
		}
		resultCommitted = false;
	}

	/** 状态16确认：统一提交本回合所有场次的 POINT。 */
	public static function commitRoundPoints() {
		if( resultCommitted ) return;
		for( bi in 0...battles.length ) {
			var g = battles[bi];
			var ranks = resultRanks[bi];
			for( s in 0...g.length ) {
				var rank = ranks[s];
				points[g[s]] += g.length == 2 ? (rank == 1 ? 4 : 2) : 5 - rank;
			}
		}
		resultCommitted = true;
	}

	public static function playerRoundRank():Int {
		if( resultRanks.length > battleIdx && resultRanks[battleIdx].length > 0 ) return resultRanks[battleIdx][0];
		return playerRank; // 无本场结果 (例如读档后) → 用存档恢复的 +13044[0]; 0 = 未知
	}

	/** 状态17确认：两名 profile 固定各结算一次经验，返回是否存在升级。 */
	public static function calculateExperience():Bool {
		var rankBonus = switch( playerRoundRank() ) { case 1: 30; case 2: 20; case 3: 10; default: 0; };
		var any = false;
		for( i in 0...2 ) {
			var me = resultPlayerStats.length > i ? resultPlayerStats[i] : { hp: 0, maxHp: 1, actionId: 80 };
			var mate = resultPlayerStats.length > 1 - i ? resultPlayerStats[1 - i] : { hp: 0, maxHp: 1, actionId: 80 };
			var xp = me.actionId == 80 ? 100 : 125;
			if( me.hp >= me.maxHp ) xp += 15;
			if( mate.actionId != 80 ) xp += 15;
			if( mate.hp >= mate.maxHp ) xp += 5;
			xp += rankBonus;
			var p = profiles[i];
			if( me.actionId != 80 ) {
				var conditions = [
					(me.hitsGiven == null ? 0 : me.hitsGiven) < (me.hitsTaken == null ? 0 : me.hitsTaken),
					me.maxHp > 0 && Std.int(100 * (me.hp & 0xFFFF) / me.maxHp) <= 10,
					me.dashMoveBalance != null && me.dashMoveBalance >= 10,
					heldWeapons[i] == 12,
					me.jumpMoveBalance != null && me.jumpMoveBalance >= 10
				];
				for( j in 0...conditions.length ) if( conditions[j] ) p.hidden[j] = (p.hidden[j] + 1) & 0xFF;
			}
			p.expCarry += xp;
			var levels = Std.int(p.expCarry / 100);
			p.expCarry %= 100;
			p.pendingLevelUps += levels;
			if( levels > 0 ) any = true;
		}
		return any;
	}

	/** 状态18 init：永久应用升级与成长余数；返回每名 profile 的 10 项增量。 */
	public static function applyPendingGrowth():Array<Array<Int>> {
		var all:Array<Array<Int>> = [];
		for( p in profiles ) {
			var levels = p.pendingLevelUps;
			var delta = [for( _ in 0...10 ) 0];
			p.pendingLevelUps = 0;
			p.level += levels;
			if( p.level > 99 ) p.level = 99;
			for( i in 0...10 ) {
				var threshold = i < 7 ? 10 : 100;
				p.growthCarry[i] += levels * p.growthRate[i];
				var gain = Std.int(p.growthCarry[i] / threshold);
				p.growthCarry[i] %= threshold;
				delta[i] = i == 0 ? gain * 3 : gain;
				addProfileStat(p, i, delta[i]);
			}
			all.push(delta);
		}
		return all;
	}

	/** 状态18：存活者按训练计数习得隐藏技，与本次等级增量无关。 */
	public static function unlockHiddenSkills() {
		var skills = [128, 131, 132, 133, 134];
		for( i in 0...profiles.length ) {
			if( i >= resultPlayerStats.length || resultPlayerStats[i].actionId == 80 ) continue;
			var p = profiles[i];
			var count = 0;
			for( skill in p.specials ) if( skill != 0 ) count++;
			if( count >= 3 ) continue;
			for( j in 0...skills.length ) {
				if( j >= p.hidden.length || p.hidden[j] < (j == 0 ? 34 : 17) || p.specials.indexOf(skills[j]) >= 0 ) continue;
				p.hidden[j] = 0;
				var slot = p.specials.indexOf(0);
				if( slot >= 0 ) p.specials[slot] = skills[j];
				kd.res.SoundBank.playSe("LvUp!!");
			}
		}
	}

	static function addProfileStat(p:StoryProfile, i:Int, v:Int) {
		switch( i ) {
			case 0: p.hp += v;
			case 1: p.punch += v;
			case 2: p.kick += v;
			case 3: p.thw += v;
			case 4: p.weapon += v;
			case 5: p.wt += v;
			case 6: p.def += v;
			case 7: p.agl += v;
			case 8: p.jmp += v;
			case 9: p.rev += v;
		}
	}

	// ---------- 星座 (sub_4579E8 L46125-46209: month*100+day 分 12 段) ----------
	static final ZODIAC = ["やぎ", "みずがめ", "うお", "おひつじ", "おうし", "ふたご", "かに", "しし", "おとめ", "てんびん", "さそり", "いて"];
	static final ZODIAC_START = [0, 120, 219, 321, 421, 521, 622, 723, 823, 923, 1024, 1122];

	public static function zodiac(month:Int, day:Int):String {
		var v = month * 100 + day;
		var z = 0;
		for( i in 0...ZODIAC_START.length ) if( v >= ZODIAC_START[i] ) z = i;
		// 12/22..12/31 与 1/1..1/19 都是やぎ (段 0 覆盖 v < 120)
		return ZODIAC[z];
	}

	public static function daysInMonth(month:Int):Int {
		return switch( month ) {
			case 2: 29;
			case 4, 6, 9, 11: 30;
			default: 31;
		};
	}

	/**
	 * 自创角色数值生成 (sub_45948C L46328-46511):
	 * 名字剔尾 0x8140 → v6 = Σ_j(血型 + 10^j×SJIS字节) int32 溢出后取绝对值;
	 * HP=v6%40+168, P=v6%10+25, K=v6/2%10+25, T=v6/3%10+25, W=v6/18%10+35, WT=v6/19%10+35,
	 * Rev=v6/4%15+35, AGL=v6/5%10+80, JMP=v6/6%18+50, Def=v6/7%50+30; 等级 1;
	 * 型 = v6/16%4 (0:PKT+10 成长123+5 / 1:P+30 成长1+10,9+2 / 2:K+30 成长2+10,7+2 / 3:T+30 成长3+10,6+2);
	 * 脸 = v6/17%4+19 (==22 → skinId=1);
	 * 特技 = 月日数字位+血型+1 固定权 %72+1, 经 skillConflict(sub_47744C) 去重。
	 */
	public static function generate(p:StoryProfile) {
		if( p.name == "よこよこ" ) {
			// 隐藏强角色 (L46505-46533): 等级 19, HP 255, 全能力 99, 特技 1/3
			p.level = 19;
			p.hp = 255;
			p.punch = p.kick = p.thw = p.weapon = p.wt = p.rev = p.agl = p.jmp = p.def = 99;
			p.specials = [1, 3, 0];
			p.typeId = 0;
			p.faceId = 19;
			p.created = true;
			p.growthRate = [12, 12, 12, 12, 12, 12, 9, 12, 12, 12];
			return;
		}
		// 名字校验和 (sub_45948C L46357-46368): SJIS 字节逐位 v6 += 血型(+15) + 10^j×字节;
		// 乘子无回绕 int32 溢出 → 末尾 v6<0 取反。全角空格尾 (0x8140) 先剔 (L46347-46351)
		var nb = kd.parsers.Sjis.encode(p.name);
		while( nb.length >= 2 && nb.get(nb.length - 2) == 0x81 && nb.get(nb.length - 1) == 0x40 )
			nb = nb.sub(0, nb.length - 2);
		var v6 = 0, pow = 1.0;
		for( j in 0...nb.length ) {
			var term = (pow * nb.get(j)) % 4294967296.0;
			if( term >= 2147483648.0 ) term -= 4294967296.0;
			var sum = (v6 + p.blood + term) % 4294967296.0; // int32 双侧回绕
			if( sum >= 2147483648.0 ) sum -= 4294967296.0 else if( sum <= -2147483648.0 ) sum += 4294967296.0;
			v6 = Std.int(sum);
			pow = (pow * 10) % 4294967296.0;
			if( pow >= 2147483648.0 ) pow -= 4294967296.0;
		}
		if( v6 < 0 ) v6 = -v6;
		p.level = 1;
		p.hp = v6 % 40 + 168;
		p.punch = Std.int(v6 / 1) % 10 + 25;
		p.kick = Std.int(v6 / 2) % 10 + 25;
		p.thw = Std.int(v6 / 3) % 10 + 25;
		p.weapon = Std.int(v6 / 18) % 10 + 35;
		p.wt = Std.int(v6 / 19) % 10 + 35;
		p.rev = Std.int(v6 / 4) % 15 + 35;
		p.agl = Std.int(v6 / 5) % 10 + 80;
		p.jmp = Std.int(v6 / 6) % 18 + 50;
		p.def = Std.int(v6 / 7) % 50 + 30;
		p.typeId = Std.int(v6 / 16) % 4;
		p.growthRate = [
			Std.int(v6 / 8) % 6 + 10, Std.int(v6 / 9) % 6 + 10,
			Std.int(v6 / 10) % 6 + 10, Std.int(v6 / 11) % 6 + 10,
			Std.int(v6 / 20) % 6 + 15, Std.int(v6 / 21) % 6 + 15,
			Std.int(v6 / 12) % 3 + 8, Std.int(v6 / 13) % 5 + 8,
			Std.int(v6 / 14) % 5 + 8, Std.int(v6 / 15) % 5 + 8
		];
		switch( p.typeId ) {
			case 0:
				p.punch += 10; p.kick += 10; p.thw += 10;
				p.growthRate[1] += 5; p.growthRate[2] += 5; p.growthRate[3] += 5;
			case 1:
				p.punch += 30; p.growthRate[1] += 10; p.growthRate[9] += 2;
			case 2:
				p.kick += 30; p.growthRate[2] += 10; p.growthRate[7] += 2;
			case 3:
				p.thw += 30; p.growthRate[3] += 10; p.growthRate[6] += 2;
		}
		p.faceId = Std.int(v6 / 17) % 4 + 19;
		p.headId = 0;
		p.skinId = (p.faceId == 22) ? 1 : 0;
		// 特技槽 (L46423-46503): v14..v17 = 月/日十位个位各 +血型+1;
		// 个数 v9 = 四值和%4 → 0,1→2 / 2→1 / 3→3; v9<3 时属性补偿 v5(v9==2→5,否则10):
		// HP/拳/踢/投/りばーす +v5, 敏捷/跳力/防御 +v5/2 (L46445-46458)
		var blood = p.blood;
		var v14 = Std.int(p.month / 10) + blood + 1, v15 = p.month % 10 + blood + 1;
		var v16 = Std.int(p.day / 10) + blood + 1, v17 = p.day % 10 + blood + 1;
		var v9 = (v14 + v15 + v16 + v17) % 4;
		v9 = v9 >= 2 ? (v9 == 2 ? 1 : 3) : 2;
		if( v9 < 3 ) {
			var v5 = v9 == 2 ? 5 : 10;
			p.hp += v5; p.punch += v5; p.kick += v5; p.thw += v5; p.rev += v5;
			var h5 = Std.int(v5 / 2);
			p.agl += h5; p.jmp += h5; p.def += h5;
		}
		// 各位特技种子固定式 (L46460-46477): k0=3·日十+月十+2·月个+4·日个,
		// k1=MMDD 四位数 (日个+10·日十+100·月个+1000·月十), k2=11·日个+7·日十+5·月个+3·月十
		for( k in 0...v9 ) {
			var v7 = switch( k ) {
				case 0: 3 * v16 + v14 + 2 * v15 + 4 * v17;
				case 1: v17 + 10 * v16 + 100 * v15 + 1000 * v14;
				default: 11 * v17 + 7 * v16 + 5 * v15 + 3 * v14;
			};
			var s = v7 % 72 + 1;
			// 去重+同群冲突 (L46479-46497): 与已选位等值或 sub_47744C 冲突 → ++s 重查, ≥0x49 回 1
			while( true ) {
				var clash = false;
				for( m in 0...k ) if( s == p.specials[m] || skillConflict(s, p.specials[m]) ) { clash = true; break; }
				if( !clash ) break;
				if( ++s >= 0x49 ) s = 1;
			}
			p.specials[k] = s;
		}
		for( k in v9...3 ) p.specials[k] = 0;
		p.created = true;
	}

	/** sub_47744C (58899-59079): 特技互斥 — 同值/同群 (六组计数≥2) / 显式冲突对 → true */
	static function skillConflict(a0:Int, b0:Int):Bool {
		if( a0 == 255 || b0 == 255 ) return false;
		if( a0 == b0 ) return true;
		var a = a0 < b0 ? a0 : b0, b = a0 < b0 ? b0 : a0;
		// 六互斥群 (0x46 同隶 5/6 两群, 0x48 同隶 1/2 两群 — C 单侧 case 双自增)
		var g1 = 0, g2 = 0, g3 = 0, g4 = 0, g5 = 0, g6 = 0;
		for( s in [a0, b0] ) switch( s ) {
			case 3, 0x0C: g1++;
			case 4, 0x0D, 0x0F: g2++;
			case 0x10, 0x1B, 0x2D, 0x37, 0x38, 0x39, 0x3A, 0x3B, 0x47: g3++;
			case 0x19, 0x36: g4++;
			case 0x1D, 0x1F, 0x2C, 0x31, 0x33, 0x3D, 0x3F, 0x41, 0x43: g5++;
			case 0x1E, 0x32, 0x34, 0x3C, 0x3E, 0x40, 0x42, 0x44, 0x45: g6++;
			case 0x46: g5++; g6++;
			case 0x48: g1++; g2++;
			default:
		}
		if( g1 >= 2 || g2 >= 2 || g3 >= 2 || g4 >= 2 || g5 >= 2 || g6 >= 2 ) return true;
		return switch( a ) {
			case 1: b == 22 || b == 46;
			case 2: b == 18 || b == 47;
			case 3: b == 12 || b == 72;
			case 4: b == 13 || b == 15;
			case 6, 11: b == 14 || b == 22;
			case 7: b == 37;
			case 8, 14: b == 22;
			case 13: b == 15;
			case 16: b == 27 || b == 45;
			case 27: b == 45;
			case 17: b == 41;
			case 18: b == 47;
			case 20: b == 21;
			case 22: b == 46;
			case 23: b == 24 || b == 40 || b == 41 || b == 53;
			case 24: b == 40 || b == 53;
			case 29: b == 31 || b == 44 || b == 49;
			case 31: b == 44;
			case 32: b == 33;
			case 40: b == 41 || b == 53;
			default: false;
		};
	}

	/** 从基础角色 CharData 拷贝进 profile (sub_45B346: しません 路径 / パートナー) */
	/**
	 * 基础角色 → 76B 故事档案 (sub_45B346 L47082-47151, LV1):
	 * HP = 825×CharData.hp/1000; 拳/踢/投按流派补正 (0:+5各 / 1:拳+15 / 2:踢+15 / 3:投+15);
	 * 武器/武器投/敏捷/跳力原值; ぼうぎょ = CharData 列13; りばーす = 8×列14/10。
	 */
	public static function fromBase(p:StoryProfile, charId:Int) {
		var def = Assets.chars[charId];
		p.name = def.name;
		p.blood = 0;
		p.month = 1;
		p.day = 1;
		p.level = 1;
		p.hp = Std.int(825 * def.hp / 1000);
		p.punch = def.punch;
		p.kick = def.kick;
		p.thw = def.thw;
		switch( def.typeId ) {
			case 0: p.punch += 5; p.kick += 5; p.thw += 5;
			case 1: p.punch += 15;
			case 2: p.kick += 15;
			case 3: p.thw += 15;
			default:
		}
		p.weapon = def.weapon;
		p.wt = def.wt;
		p.agl = def.agl;
		p.jmp = def.jmp;
		p.def = def.def;
		p.rev = Std.int(8 * def.rev / 10);
		p.typeId = def.typeId;
		p.faceId = def.faceId;
		p.headId = def.headId;
		p.skinId = def.skinId;
		p.specials = def.specials.copy();
		p.created = false;
		p.baseCharId = charId + 1; // profile+18 (sub_475730)
		p.expCarry = 0;
		p.pendingLevelUps = 0;
		p.growthRate = [12, 12, 12, 12, 12, 12, 9, 12, 12, 12];
		p.growthCarry = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
		switch( p.typeId ) {
			case 0: p.growthRate[1] += 5; p.growthRate[2] += 5; p.growthRate[3] += 5;
			case 1: p.growthRate[1] += 10; p.growthRate[9] += 5;
			case 2: p.growthRate[2] += 10; p.growthRate[7] += 5;
			case 3: p.growthRate[3] += 10; p.growthRate[6] += 2;
			default:
		}
	}

	/** 仅数值的档案初始化 (状态14 roster 浏览预览用) */
	public static function previewDef(charId:Int):CharacterDef {
		var p = new StoryProfile();
		fromBase(p, charId);
		return p.toDef();
	}

	/**
	 * 等级成长 (sub_41D84A L20930-20986, 故事模式): MaxHP = 0.8×base+3.6×lv;
	 * 攻击5项 += 1.2×lv; ぼうぎょ += 0.9×lv; 敏捷/跳力/りばーす += lv/10。
	 */
	public static function lvGrow(d:CharacterDef, lv:Int):CharacterDef {
		d.hp = Std.int(0.8 * d.hp + 3.6 * lv);
		d.punch += Std.int(12 * lv / 10);
		d.kick += Std.int(12 * lv / 10);
		d.thw += Std.int(12 * lv / 10);
		d.weapon += Std.int(12 * lv / 10);
		d.wt += Std.int(12 * lv / 10);
		d.def += Std.int(9 * lv / 10);
		d.agl += Std.int(lv / 10);
		d.jmp += Std.int(lv / 10);
		d.rev += Std.int(lv / 10);
		return d;
	}

	/**
	 * CPU 角色战斗数值: 档案值 + 等级成长。
	 * CPU LV = 玩家平均 LV(+11814=1) + 章节 CPU 基础 LV×难度系数
	 * (sub_44508E L38923-38948: なんいど 0..4 → /2, ×75%, ×134%, ×2+5, ×3+10)。
	 */
	public static function cpuDef(charId:Int):CharacterDef {
		var p = new StoryProfile();
		fromBase(p, charId);
		var base = round;
		var sc = switch( difficulty ) {
			case 0: Std.int(base / 2);
			case 1: Std.int(base * 75 / 100);
			case 2: Std.int(base * 134 / 100);
			case 3: base * 2 + 5;
			default: base * 3 + 10;
		};
		p.level = enemyBaseLevel + sc;
		if( round == 19 ) p.level = Std.int(p.level * 75 / 100);
		if( p.level < 1 ) p.level = 1;
		return lvGrow(p.toDef(), p.level);
	}

	// ---------- 状态 20：六槽读档 / 保存（浏览器 localStorage 等价实现） ----------
	static inline function saveKey(slot:Int):String return "kd_story_slot_" + slot;

	static function profileObject(p:StoryProfile):Dynamic {
		return {
			name: p.name, blood: p.blood, month: p.month, day: p.day, level: p.level,
			hp: p.hp, punch: p.punch, kick: p.kick, thw: p.thw, weapon: p.weapon, wt: p.wt,
			rev: p.rev, agl: p.agl, jmp: p.jmp, def: p.def, typeId: p.typeId, faceId: p.faceId,
			headId: p.headId, skinId: p.skinId,
			specials: p.specials.copy(), created: p.created, baseCharId: p.baseCharId,
			expCarry: p.expCarry, growthRate: p.growthRate.copy(), growthCarry: p.growthCarry.copy(),
			hidden: p.hidden.copy()
		};
	}

	static function intField(o:Dynamic, name:String, fallback:Int):Int {
		if( o == null || !Reflect.hasField(o, name) ) return fallback;
		var v:Dynamic = Reflect.field(o, name);
		return v == null ? fallback : Std.int(v);
	}

	static function boolField(o:Dynamic, name:String, fallback:Bool):Bool {
		if( o == null || !Reflect.hasField(o, name) ) return fallback;
		var v:Dynamic = Reflect.field(o, name);
		return v == null ? fallback : v == true;
	}

	static function profileFrom(o:Dynamic):StoryProfile {
		var p = new StoryProfile();
		if( o == null ) return p;
		if( Reflect.hasField(o, "name") ) p.name = Std.string(Reflect.field(o, "name"));
		p.blood = intField(o, "blood", p.blood); p.month = intField(o, "month", p.month); p.day = intField(o, "day", p.day);
		p.level = intField(o, "level", p.level); p.hp = intField(o, "hp", p.hp); p.punch = intField(o, "punch", p.punch);
		p.kick = intField(o, "kick", p.kick); p.thw = intField(o, "thw", p.thw); p.weapon = intField(o, "weapon", p.weapon);
		p.wt = intField(o, "wt", p.wt); p.rev = intField(o, "rev", p.rev); p.agl = intField(o, "agl", p.agl);
		p.jmp = intField(o, "jmp", p.jmp); p.def = intField(o, "def", p.def); p.typeId = intField(o, "typeId", p.typeId);
		p.faceId = intField(o, "faceId", p.faceId);
		p.headId = intField(o, "headId", p.headId);
		p.skinId = intField(o, "skinId", p.skinId);
		p.baseCharId = intField(o, "baseCharId", p.baseCharId);
		p.expCarry = intField(o, "expCarry", 0); p.created = boolField(o, "created", false);
		if( Reflect.hasField(o, "specials") ) p.specials = (cast Reflect.field(o, "specials") : Array<Int>).copy();
		if( Reflect.hasField(o, "growthRate") ) p.growthRate = (cast Reflect.field(o, "growthRate") : Array<Int>).copy();
		if( Reflect.hasField(o, "growthCarry") ) p.growthCarry = (cast Reflect.field(o, "growthCarry") : Array<Int>).copy();
		if( Reflect.hasField(o, "hidden") ) p.hidden = (cast Reflect.field(o, "hidden") : Array<Int>).copy();
		p.pendingLevelUps = 0;
		return p;
	}

	/** C sub_460412 L49087: chapter17 且联赛排名≥2 (未夺冠) → 临时按 round0 保存 (读档回状态4重建)。 */
	public static function savedRound():Int return (round == 17 && playerRank >= 2) ? 0 : round;

	/**
	 * 存档 = 原版 Save%02d.dat 二进制 (SaveDat.write) 的 base64 串, 前缀 "KD7:"。
	 * localStorage 槽内容与原版写盘文件逐字节一致 — E 键导出 .dat / I 键导入原版档。
	 */
	public static function saveSlot(slot:Int):Bool {
		lastSaveSlot = slot;
		#if js
		try {
			var bytes = kd.parsers.SaveDat.capture().write();
			js.Browser.window.localStorage.setItem(saveKey(slot), "KD7:" + haxe.crypto.Base64.encode(bytes));
			return true;
		} catch( e:Dynamic ) return false;
		#else
		return false;
		#end
	}

	/** 槽内原始字节 (导出 .dat 用); 旧 JSON 槽 → null */
	public static function slotBytes(slot:Int):haxe.io.Bytes {
		#if js
		try {
			var raw = js.Browser.window.localStorage.getItem(saveKey(slot));
			if( raw == null || !StringTools.startsWith(raw, "KD7:") ) return null;
			return haxe.crypto.Base64.decode(raw.substr(4));
		} catch( e:Dynamic ) return null;
		#else
		return null;
		#end
	}

	/** 导入原版 .dat 字节到槽 (文件校验在 SaveDat.parse) */
	public static function importBytes(slot:Int, b:haxe.io.Bytes):Bool {
		if( kd.parsers.SaveDat.parse(b) == null ) return false;
		#if js
		try {
			js.Browser.window.localStorage.setItem(saveKey(slot), "KD7:" + haxe.crypto.Base64.encode(b));
			lastSaveSlot = slot;
			return true;
		} catch( e:Dynamic ) return false;
		#else
		return false;
		#end
	}

	/** 调试: 往槽 0/2 写两份样例存档 (存档槽界面截图用), 不参与正常流程 */
	public static function seedDebugSave() {
		#if js
		saveSlot(0);
		var keep = profiles[1].name;
		profiles[1].name = "ともだち";
		profiles[1].level = 6;
		saveSlot(2);
		profiles[1].name = keep;
		#end
	}

	public static function saveSummary(slot:Int):Dynamic {		#if js
		try {
			var raw = js.Browser.window.localStorage.getItem(saveKey(slot));
			if( raw == null ) return null;
			if( StringTools.startsWith(raw, "KD7:") ) {
				// 二进制档探测 = C sub_461335 的 a3!=0 预览支 (解析不提交)
				var d = kd.parsers.SaveDat.parse(haxe.crypto.Base64.decode(raw.substr(4)));
				return d == null ? null : {
					round: d.round,
					points: [for( t in d.teams ) t.point],
					profiles: [for( p in d.profiles ) { name: p.name, level: p.level }]
				};
			}
			return haxe.Json.parse(raw); // 旧版 JSON 槽回退
		} catch( e:Dynamic ) return null;
		#else
		return null;
		#end
	}

	public static inline function hasSave(slot:Int):Bool return saveSummary(slot) != null;

	public static function loadSlot(slot:Int):Bool {
		#if js
		// 二进制档 (C sub_4611A8 真读支 → sub_460D5F a3==0 直写运行时字段)
		var raw0 = js.Browser.window.localStorage.getItem(saveKey(slot));
		if( raw0 != null && StringTools.startsWith(raw0, "KD7:") ) {
			var d = kd.parsers.SaveDat.parse(haxe.crypto.Base64.decode(raw0.substr(4)));
			if( d == null ) return false;
			lastSaveSlot = slot;
			d.apply();
			preserveMetaOnReset = round == 0;
			return true;
		}
		#end
		var o = saveSummary(slot);
		if( o == null ) return false;
		anteroomPose = 0;
		lastSaveSlot = slot;
		round = intField(o, "round", 0); pitCount = intField(o, "pitCount", 0); clearCount = intField(o, "clearCount", 0);
		playerRank = intField(o, "playerRank", 0);
		enemyBaseLevel = intField(o, "enemyBaseLevel", 0); difficulty = intField(o, "difficulty", 2);
		friendlyFire = boolField(o, "friendlyFire", false); cpuCombo = intField(o, "cpuCombo", 0); weaponCount = intField(o, "weaponCount", 4);
		totalTeams = intField(o, "totalTeams", 8); battleTeams = intField(o, "battleTeams", 4);
		combineMove = boolField(o, "combineMove", true); groundDamage = boolField(o, "groundDamage", true);
		instantKillGround = boolField(o, "instantKillGround", true); editMode = intField(o, "editMode", 1);
		var savedWeapons:Array<Int> = cast Reflect.field(o, "heldWeapons");
		heldWeapons = [for( i in 0...4 ) savedWeapons != null && i < savedWeapons.length ? savedWeapons[i] & 0xFF : 0];
		var pp:Array<Dynamic> = cast Reflect.field(o, "profiles");
		profiles = pp != null && pp.length >= 2 ? [profileFrom(pp[0]), profileFrom(pp[1])] : [new StoryProfile(), new StoryProfile()];
		points = Reflect.hasField(o, "points") ? (cast Reflect.field(o, "points") : Array<Int>).copy() : [];
		teams = [];
		if( Reflect.hasField(o, "teams") ) for( t in (cast Reflect.field(o, "teams") : Array<Array<Int>>) ) teams.push(t.copy());
		battles = []; battleIdx = 0; resultRanks = []; resultCommitted = false; resultPlayerStats = [];
		finalSetup = 0; finalCharIds = []; finalTypes = []; finalBossTypes = [];
		playerDef = profiles[0].created ? profiles[0].toDef() : null;
		preserveMetaOnReset = round == 0;
		return true;
	}

	// ---------- 赛程 (状态 15/16/17: 组队 → 每章抽签 → 积分, sub_45B65A/461D3E/45C809) ----------
	/** teams[t] = 一队 2 名成员的 CharData id; 队 0 = 玩家队 (profiles[0]/[1]) */
	public static var teams:Array<Array<Int>> = [];
	/** 本章对战表: battles[i] = 同场竞技的队伍 index 列表 (长度 = いちどにたたかうチームすう) */
	public static var battles:Array<Array<Int>> = [];
	/** 玩家所在场的下标 */
	public static var battleIdx:Int = 0;

	/** C L57279-57288: a cleared save starts a new tournament with its existing profiles. */
	public static function resumeCycleFromSave() {
		anteroomPose = 0;
		buildTeams();
		round = 0; // The anteroom's next-match action advances to chapter 1.
		pitCount = 0;
		battles = [];
		battleIdx = 0;
		resultRanks = [];
		resultPlayerStats = [];
		resultCommitted = false;
		finalSetup = 0;
		finalCharIds = [];
		finalTypes = [];
		finalBossTypes = [];
		demoVars = [0, 0, 0, 0, 0, 0, 0, 0];
		preserveMetaOnReset = false;
	}

	public static function reset() {
		anteroomPose = 0;
		var keepMeta = preserveMetaOnReset;
		var keptClear = clearCount;
		var keptBase = enemyBaseLevel;
		profiles = [new StoryProfile(), new StoryProfile()];
		heldWeapons = [0, 0, 0, 0];
		editMode = 0;
		editIdx = 0;
		round = 1;
		teams = [];
		battles = [];
		battleIdx = 0;
		points = [];
		playerDef = null;
		enemyBaseLevel = keepMeta ? keptBase : 0;
		clearCount = keepMeta ? keptClear : 0;
		resultRanks = [];
		resultCommitted = false;
		resultPlayerStats = [];
		pitCount = 0;
		playerRank = 0;
		finalSetup = 0;
		finalCharIds = [];
		finalTypes = [];
		finalBossTypes = [];
		demoVars = [0, 0, 0, 0, 0, 0, 0, 0];
		preserveMetaOnReset = false;
	}
}
