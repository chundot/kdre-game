package kd.core;

import kd.res.Assets;

/** 勝抜き候补的跨回合数据。应援/回复/战绩按 C sub_470596/sub_43EE02/L41233-41272 实装。 */
class KnockoutMember {
	public var charId:Int = 0;
	public var name:String = "";
	public var palette:Int = 0;
	public var cheer:Int = 0;
	public var currentHp:Int = 200;
	public var maxHp:Int = 200;
	public var matches:Int = 0;
	public var type:Int = 0;
	// C 候补记录 +1392+28m: +6 累计得分(可负), +22/+24 单场最佳/最差, +26 道具拾取数 — 状态25 五项奖惩的判定源
	public var cumScore:Int = 0;
	public var bestScore:Int = 0;
	public var worstScore:Int = 0;
	public var pickups:Int = 0;
	// C +10/+11: type+1 (0=none), raw power low byte (+190); weaponDur is the legacy field name.
	public var weaponId:Int = 0;
	public var weaponDur:Int = 0;

	public function new() {}
}

class KnockoutTeam {
	public var name:String = "";
	public var palette:Int = 0;
	public var cheer:Int = 0;
	public var members:Array<KnockoutMember> = [];
	public var active:Array<Int> = [];
	/** -1=CPU, 0..N=PlayerInput index。tag 双槽: controller=第一槽, controller2=第二槽 (C byte_4B9988 2槽/队)。 */
	public var controller:Int = -1;
	public var controller2:Int = -1;
	public var score:Int = 0;

	public function new() {}
}

/**
 * 勝抜き状态 21..27 的会话模型。固定四队、每队六候补；所有 UI 与 Battle 只交换槽数组。
 * 本阶段计分使用已确认的名次基础分 200/150/100/50。
 */
class KnockoutData {
	public var gameCount:Int = 3;
	public var isTag:Bool = false;
	public var playerCount:Int = 1;
	public var item:Bool = true;
	public var weaponCount:Int = 1;
	public var showPoint:Bool = true;
	public var groundDamage:Bool = true;
	public var deathTerrainMode:Int = 0; // 0=あり, 1=なし, 2=げんてん
	public var combine:Bool = true;
	public var friendlyFire:Bool = false;
	public var sameChar:Bool = false;

	/**
	 * mode 3 单场规则 → Battle 局部 overrides（C +116 单场字节语义）。
	 * 不写全局 Config：普通对战/故事模式仍使用自己的设置。
	 * friendlyFire 由 BattleScene.rosterFriendlyFire 独立传递。
	 */
	public function applyBattleRules(b:Battle):Void {
		b.itemSpawnOverride = item;
		b.weaponCountOverride = weaponCount;
		b.terrainDamageOverride = groundDamage;
		b.deathTerrainModeOverride = deathTerrainMode;
		b.comboMoveOverride = combine;
	}

	public static final PRESET_TEAMS:Array<{ cheer:String, name:String, members:Array<String> }> = [
		{ cheer: "ももぞの", name: "ねっけつ", members: ["くにお", "すがた", "ななせ", "たかみね", "もりもと", "いちじょう"] },
		{ cheer: "まみ", name: "はなぞの", members: ["りき", "さおとめ", "よしの", "しみず", "まえだ", "わしお"] },
		{ cheer: "あいはら", name: "れいほう", members: ["りゅういち", "りゅうじ", "こばやし", "もちづき", "おとなし", "はやさか"] },
		{ cheer: "きりしま", name: "れんごう", members: ["ごうだ", "ごだい", "にしむら", "さわぐち", "くまだ", "はやみ"] },
		{ cheer: "＊＊＊＊", name: "かくとういち", members: ["ひめやま", "すが", "みどう", "おおくま", "いしづき", "ましば"] },
		{ cheer: "＊＊＊＊", name: "かくとうに", members: ["ふじくら", "えびはら", "しばた", "らいどう", "あおい", "あんざわ"] },
		{ cheer: "＊＊＊＊", name: "だぶるたいがーず", members: ["とらいち", "とらじ", "しんいち", "いちろう", "かみじょう", "やまもと"] },
		{ cheer: "はせべ", name: "しんれいほう", members: ["とうどう", "やまだ", "おにづか", "きのした", "たいら", "まつど"] },
		{ cheer: "＊＊＊＊", name: "がいじんさんとおまけ", members: ["じょにー", "らふぁえる", "へいるまん", "じみー", "ねだち", "そのかわ"] }
	];

	public static function findCharIdByName(name:String):Int {
		if( Assets.chars == null ) return 0;
		for( i in 0...Assets.chars.length ) {
			if( Assets.chars[i].name == name ) return i;
		}
		return 0;
	}

	/** 啦啦队名 → CheerGirlData 索引 (C sub_46D747: lstrcmpiA 对 dword_4B92D4 名表, 未中=-1) */
	public static function cheerIndex(name:String):Int {
		for( i in 0...Assets.cheerGirls.length )
			if( Assets.cheerGirls[i].name == name ) return i;
		return -1;
	}

	/**
	 * 预设队源 = kk_team.txt 实载行优先 (sub_46D747), 缺文件回退内建快照表
	 * (C 侧无回退: 文件缺失时预设项 NULL 崩溃; 复刻兜底为内建表 = 随发行版文件等价内容)。
	 * 内建行 palette=行序 (文件色列 1..9 → 字节 0..8)。
	 */
	public static function presetRows():Array<kd.parsers.KkTeamFile.KkTeamRow> {
		if( Assets.kkTeams.length > 0 ) return Assets.kkTeams;
		return [for( i in 0...PRESET_TEAMS.length ) {
			var p = PRESET_TEAMS[i];
			{ palette: i, cheer: cheerIndex(p.cheer), name: p.name,
				members: [for( n in p.members ) findCharIdByName(n)] };
		}];
	}

	public var teams:Array<KnockoutTeam> = [];
	public var stagePlan:Array<Int> = [];
	public var playedCount:Int = 0;
	var recoveredRound:Int = -1;
	/** 上一场名次，索引为队号，值 1..4。 */
	public var roundPlacement:Array<Int> = [0, 0, 0, 0];
	/** 当前 Battle 槽到候补的映射，供战后写回。 */
	public var roundSlotTeams:Array<Int> = [];
	public var roundSlotMembers:Array<Int> = [];
	public var roundPointsApplied:Bool = false;

	public function new() {
		resetDefaults();
	}

	/** [KKConfig] 组局缺省 → 会话初值 (C +2477..+2452 由 KD.ini 提供)。 */
	public function resetDefaults() {
		gameCount = Config.kkGameNum;
		isTag = Config.kkIsTag;
		playerCount = Config.kkPlayerNum;
		item = Config.kkUseItem;
		weaponCount = Config.kkWeaponNum;
		showPoint = Config.kkShowPoint;
		groundDamage = Config.kkGroundDamage;
		deathTerrainMode = Config.kkBlackHole;
		combine = Config.kkCombine;
		friendlyFire = Config.kkHitSameTeam;
		sameChar = Config.sameChar;
		resetSession();
	}

	public function loadPresetTeam(t:Int, presetIdx:Int, occupied:Map<Int, Bool>):Void {
		if( t < 0 || t >= teams.length ) return;
		var presets = presetRows();
		var pIdx = (presetIdx + presets.length) % presets.length;
		var preset = presets[pIdx];
		var team = teams[t];
		team.name = preset.name;
		// C +238 色列-1 → +2612 槽色 → mode4 战斗调色板 (L39134-39156); -1/缺省 → 桶序号兜底
		team.palette = preset.palette >= 0 ? preset.palette : t;
		team.cheer = preset.cheer;
		team.members = [];
		for( cId in preset.members ) {
			if( cId < 0 || Assets.chars == null || cId >= Assets.chars.length ) continue; // 空槽/无效角色由编成屏补足
			if( occupied != null && occupied.exists(cId) ) continue;
			var cDef = Assets.chars != null && cId < Assets.chars.length ? Assets.chars[cId] : null;
			var m = new KnockoutMember();
			m.charId = cId;
			m.name = cDef != null ? cDef.name : "?";
			m.type = cDef != null ? cDef.typeId : 0;
			m.palette = team.palette;
			m.currentHp = cDef != null ? cDef.hp : 200;
			m.maxHp = m.currentHp;
			team.members.push(m);
			if( occupied != null ) occupied.set(cId, true);
			if( team.members.length >= 6 ) break;
		}
	}

	/** 保留配置，重开四队赛事。 */
	public function resetSession() {
		teams = [];
		for( t in 0...4 ) {
			var team = new KnockoutTeam();
			team.name = "TEAM " + (t + 1);
			team.palette = t;
			team.cheer = -1;
			team.controller = t < playerCount ? t : -1;
			team.controller2 = -1;
			teams.push(team);
		}
		stagePlan = [];
		playedCount = 0;
		recoveredRound = -1;
		roundPlacement = [0, 0, 0, 0];
		roundSlotTeams = [];
		roundSlotMembers = [];
		roundPointsApplied = false;
	}

	/** 玩家→队槽分配 (C byte_4B9988[2*(i%4)+(i>=4)]): tag 每队双槽, 同队可容纳两名人类。
	 *  键位表仅 keyBindings.length 组 — 超出槽位保持 CPU (不覆盖已分配槽)。 */
	public function configureControllers(playerTeams:Array<Int>) {
		for( team in teams ) { team.controller = -1; team.controller2 = -1; }
		var maxPad = Config.keyBindings.length;
		var cap = isTag ? 2 : 1;
		for( p in 0...playerCount ) {
			if( p >= maxPad ) break;
			var t = p < playerTeams.length ? playerTeams[p] : (p % 4);
			if( t < 0 || t >= teams.length ) continue;
			var team = teams[t];
			if( team.controller < 0 ) team.controller = p;
			else if( cap > 1 && team.controller2 < 0 ) team.controller2 = p;
		}
	}

	function memberFor(charId:Int, palette:Int):KnockoutMember {
		var m = new KnockoutMember();
		var count = Assets.chars.length;
		m.charId = count > 0 ? charId % count : 0;
		m.palette = Assets.palettes.length > 0 ? palette % Assets.palettes.length : 0;
		if( count > 0 ) {
			var def = Assets.chars[m.charId];
			m.name = def.name;
			m.currentHp = def.hp;
			m.maxHp = def.hp;
			m.type = def.typeId;
		} else {
			m.name = "MEMBER " + (charId + 1);
		}
		return m;
	}

	/** 四队一次随机完成；角色资源足够时 sameChar OFF 保证全局 24 人不重复。 */
	public function randomFill() {
		var count = Assets.chars.length;
		if( count <= 0 ) count = 1;
		var pool = [for( i in 0...count ) i];
		shuffle(pool);
		for( t in 0...4 ) {
			teams[t].members = [];
			for( m in 0...6 ) {
				var charId:Int;
				if( !sameChar && pool.length > 0 ) charId = pool.shift();
				else charId = Std.int(Math.random() * count);
				teams[t].members.push(memberFor(charId, t * 3 + m));
			}
		}
	}

	/** 只重抽一队；sameChar OFF 时避开其余三队已有角色。 */
	public function randomizeTeam(teamIdx:Int) {
		if( teamIdx < 0 || teamIdx >= teams.length ) return;
		var count = Assets.chars.length;
		if( count <= 0 ) count = 1;
		var used = new Map<Int, Bool>();
		if( !sameChar ) for( t in 0...teams.length ) if( t != teamIdx )
			for( m in teams[t].members ) used.set(m.charId, true);
		var pool:Array<Int> = [];
		for( i in 0...count ) if( sameChar || !used.exists(i) ) pool.push(i);
		shuffle(pool);
		teams[teamIdx].members = [];
		for( m in 0...6 ) {
			var charId = pool.length > 0 ? pool.shift() : Std.int(Math.random() * count);
			teams[teamIdx].members.push(memberFor(charId, teamIdx * 3 + m));
		}
	}

	static function shuffle(a:Array<Int>) {
		for( i in 0...a.length ) {
			var j = Std.int(Math.random() * a.length);
			var v = a[i]; a[i] = a[j]; a[j] = v;
		}
	}

	/** 队应援 girl 定义 (team.cheer: -1=＊＊＊＊无 girl) */
	public function girlDef(t:Int):Null<kd.parsers.CheerGirlData.CheerGirlDef> {
		if( t < 0 || t >= teams.length ) return null;
		var c = teams[t].cheer;
		return (c >= 0 && c < Assets.cheerGirls.length) ? Assets.cheerGirls[c] : null;
	}

	/** C sub_43ED9E: girl 是否持有 (type,detail) 特技对 (+31..36) */
	public function girlHasSkill(t:Int, type:Int, detail:Int):Bool {
		var g = girlDef(t);
		if( g == null ) return false;
		for( s in g.skills ) if( s.t == type && s.v == detail ) return true;
		return false;
	}

	/** C sub_43EE02: 读 +18..27 状态位, 带特技 2 的名次修正 — 上轮名次 (roundPlacement, 0=无) 加成
	 *  仅作用非 0 项: 类型0 → 1位+0/2位+3/3位+6/4位+9; 类型1 → 1位-9/2位-6/3位-3/4位±0; HP 项 ×5。 */
	public function girlStatus(t:Int, idx:Int):Int {
		var g = girlDef(t);
		if( g == null || idx < 0 || idx >= g.status.length ) return 0;
		var v = g.status[idx];
		var prevRank = t < roundPlacement.length ? roundPlacement[t] : 0;
		if( v != 0 && prevRank > 0 ) {
			for( s in g.skills ) if( s.t == 2 ) {
				var b = 3 * (prevRank - 1) - (s.v == 1 ? 9 : 0);
				v += idx == 0 ? b * 5 : b;
				break;
			}
		}
		return v;
	}

	/** C sub_470596/sub_4705D7 (L54595/L55433-55510): 轮间候补回复 — 上场成员(28字节行 +16)不回,
	 *  未上场: 基础 32(单)/64(组) +96, 上轮名次 2位+16/3位+32/4位+64, 应援特技3 ±32,
	 *  下限 32/64, 上限 maxHp。首轮 (+2476==0 → a2) 全员满血。 */
	public function recoverMembers() {
		if( recoveredRound == playedCount ) return;
		recoveredRound = playedCount;
		var first = playedCount == 0;
		for( t in 0...teams.length ) {
			var team = teams[t];
			var prevRank = t < roundPlacement.length ? roundPlacement[t] : 0;
			for( mi in 0...team.members.length ) {
				var m = team.members[mi];
				if( m.currentHp > m.maxHp ) continue;
				if( first ) { m.currentHp = m.maxHp; continue; }
				if( team.active.indexOf(mi) >= 0 ) continue; // 上场者战后血量不回 (+16 旗)
				var rec = (isTag ? 64 : 32) + 96;
				rec += prevRank == 2 ? 16 : (prevRank == 3 ? 32 : (prevRank == 4 ? 64 : 0));
				if( girlHasSkill(t, 3, 0) ) rec += 32;
				if( girlHasSkill(t, 3, 1) ) rec -= 32;
				var floor = isTag ? 64 : 32;
				if( rec < floor ) rec = floor;
				m.currentHp = Std.int(Math.min(m.maxHp, m.currentHp + rec));
			}
		}
	}

	/** C sub_46E35A: HP×(基础防御+HP)/应援后最大HP，同分逐槽抛硬币。 */
	public function chooseLineupMember(t:Int, selected:Array<Int>):Int {
		var best = -1, bestScore = 0;
		for( i in 0...teams[t].members.length ) {
			if( selected.indexOf(i) >= 0 ) continue;
			var m = teams[t].members[i];
			var def = Assets.chars[m.charId];
			var max = Std.int(Math.max(1, def.hp + girlStatus(t, 0)));
			var score = Std.int(m.currentHp * (def.def + m.currentHp) / max);
			if( best < 0 || score > bestScore || (score == bestScore && Std.random(2) != 0) ) {
				best = i; bestScore = score;
			}
		}
		return best;
	}

	/** CPU 队按原版权重预选出场 1/2 人；人类队 active 留空由选人权逐槽填入。 */
	public function prepareLineup() {
		recoverMembers(); // 先按上轮 active 回复未上场者, 再重建 active
		var need = isTag ? 2 : 1;
		for( t in 0...teams.length ) {
			var team = teams[t];
			team.active = [];
			if( team.controller >= 0 ) continue;
			for( slot in 0...need ) {
				var chosen = chooseLineupMember(t, team.active);
				if( chosen >= 0 ) team.active.push(chosen);
			}
		}
	}

	/** 生成 Game/Battle 使用的平坦槽；tag 槽位 0/1 分别映射 controller/controller2 (无该玩家 → CPU)。 */
	public function buildBattleRoster():{
		chars:Array<Int>, pals:Array<Int>, types:Array<Int>, teamIds:Array<Int>,
		controllers:Array<Int>, memberIds:Array<Int>, hps:Array<Int>,
		weapons:Array<Int>, weaponDurs:Array<Int>
	} {
		var chars:Array<Int> = [], pals:Array<Int> = [], types:Array<Int> = [];
		var teamIds:Array<Int> = [], controllers:Array<Int> = [], memberIds:Array<Int> = [], hps:Array<Int> = [];
		var weapons:Array<Int> = [], weaponDurs:Array<Int> = [];
		roundSlotTeams = [];
		roundSlotMembers = [];
		for( t in 0...teams.length ) {
			var team = teams[t];
			for( pos in 0...team.active.length ) {
				var mi = team.active[pos];
				if( mi < 0 || mi >= team.members.length ) mi = 0;
				var m = team.members[mi];
				chars.push(m.charId); pals.push(m.palette); types.push(m.type); teamIds.push(t);
				controllers.push(pos == 0 ? team.controller : (pos == 1 ? team.controller2 : -1));
				// C +8 下场 HP 在 recordRound 已写回 (KO→16 / 败北残血减半), 此处原样出场
				memberIds.push(mi); hps.push(m.currentHp > 0 ? m.currentHp : 1); roundSlotTeams.push(t); roundSlotMembers.push(mi);
				weapons.push(m.weaponId); weaponDurs.push(m.weaponDur);
			}
		}
		return { chars: chars, pals: pals, types: types, teamIds: teamIds,
			controllers: controllers, memberIds: memberIds, hps: hps,
			weapons: weapons, weaponDurs: weaponDurs };
	}

	/** elimOrder 是先淘汰在前；返回队号→名次。 */
	public function placementFromBattle(winner:Int, elimOrder:Array<Int>):Array<Int> {
		var order:Array<Int> = [];
		if( winner >= 0 && winner < 4 ) order.push(winner);
		var i = elimOrder.length - 1;
		while( i >= 0 ) {
			var t = elimOrder[i--];
			if( t >= 0 && t < 4 && order.indexOf(t) < 0 ) order.push(t);
		}
		for( t in 0...4 ) if( order.indexOf(t) < 0 ) order.push(t);
		var result = [0, 0, 0, 0];
		for( rank in 0...order.length ) result[order[rank]] = rank + 1;
		return result;
	}

	/** 战斗只写候补状态并将已打场数加一；积分由状态 24 独立提交。 */
	public function recordRound(placement:Array<Int>, fighters:Array<kd.fighter.Fighter>) {
		roundPlacement = placement.copy();
		for( s in 0...fighters.length ) {
			if( s >= roundSlotTeams.length || s >= roundSlotMembers.length ) break;
			var t = roundSlotTeams[s], mi = roundSlotMembers[s];
			if( t < 0 || t >= teams.length || mi < 0 || mi >= teams[t].members.length ) continue;
			var m = teams[t].members[mi];
			var f = fighters[s];
			// C L41248-41258 (+8 下场 HP): 败北态(state80) → 残余 HP 减半, HP=0(真KO) → 写 16; 存活原样
			m.currentHp = (f.dead || f.hp <= 0) ? (f.hp > 0 ? f.hp >> 1 : 16) : f.hp;
			if( m.currentHp > m.maxHp ) m.currentHp = m.maxHp; // 应援 HP 上限提升不落库 (每场重算)
			m.matches++;
			// C L41260-41270: no weapon/defeat clears it; otherwise type+1 and raw power low byte.
			if( f.heldWeapon == null || f.dead ) { m.weaponId = 0; m.weaponDur = 0; }
			else { m.weaponId = f.heldWeapon.wtype + 1; m.weaponDur = f.heldWeapon.power & 0xFF; }
			// C L41233-41272: +6+=fighter+580 净得分; +22/+24 记单场最值; +26+=fighter+598 拾取;
			// 队总分吸收上场成员的运行累计 (L41259 team+168 += member+6); +12..+19 本段不写 (五奖不用)
			m.cumScore += f.score;
			if( f.score > m.bestScore ) m.bestScore = f.score;
			if( f.score < m.worstScore ) m.worstScore = f.score;
			m.pickups += f.pickups;
			teams[t].score += m.cumScore;
		}
		playedCount++;
		roundPointsApplied = false;
	}

	/** C sub_470968 (L55625-55633): 名次行奖分 = 50*(4-(rank-1)) → 200/150/100/50;
	 *  应援特技 (1,0) → 300*(4-r)/5 = 240/180/120/60; (1,1) → 200*(4-r)/5 = 160/120/80/40。 */
	public function placementAward(t:Int):Int {
		var rank = t < roundPlacement.length ? roundPlacement[t] : 4;
		if( rank < 1 || rank > 4 ) rank = 4;
		var base = 4 - (rank - 1);
		return girlHasSkill(t, 1, 0) ? Std.int(300 * base / 5)
			: (girlHasSkill(t, 1, 1) ? Std.int(200 * base / 5) : 50 * base);
	}

	public function applyPlacement() {
		if( roundPointsApplied ) return;
		for( t in 0...4 ) teams[t].score += placementAward(t); // L55637: 揭晓行绘制时入账
		roundPointsApplied = true;
	}

	/** C L56110-56120: 竞赛名次 = 1 + 严格更高分队数 (同分共享名次)。 */
	public function rankOf(t:Int):Int {
		var r = 1;
		for( o in 0...4 ) if( o != t && teams[o].score > teams[t].score ) r++;
		return r;
	}

	/**
	 * 状态 25 五项奖惩 (sub_4710B5 L55828-55911): 每项选获胜候补, 胜者编码 member+10*team (100=空)。
	 * 判定值先 + 当前队名次 (1..4) — 同分时名次差的队胜; 平手 rand 取一。
	 * 奖名 = exe 数据段真值 (byte_4B38E4/8F4/914/92C/944, KD.exe 直接提取)。
	 * 返回 {name, delta, team, member}, member<0 = 该项空席。
	 */
	public function computeAwards():Array<{name:String, delta:Int, team:Int, member:Int}> {
		var teamRank = [for( t in 0...4 ) rankOf(t)]; // C 竞赛名次 (同分共享)
		// 候选: (t, m, 判定值) — 判定值已含名次 tiebreak
		function pick(cands:Array<{t:Int, m:Int, v:Int}>, maximize:Bool):{t:Int, m:Int} {
			var best:Array<{t:Int, m:Int}> = [], bv = 0, has = false;
			for( c in cands ) {
				if( !has || (maximize ? c.v > bv : c.v < bv) ) { bv = c.v; best = [c]; has = true; }
				else if( c.v == bv ) best.push(c);
			}
			if( !has ) return { t: -1, m: -1 };
			var w = best[Std.random(best.length)];
			return { t: w.t, m: w.m };
		}
		function eachMember(f:Int->Int->KnockoutMember->Bool, val:Int->Int->KnockoutMember->Int):Array<{t:Int, m:Int, v:Int}> {
			var out:Array<{t:Int, m:Int, v:Int}> = [];
			for( t in 0...teams.length ) {
				var ms = teams[t].members;
				for( mi in 0...ms.length ) if( f(t, mi, ms[mi]) ) out.push({ t: t, m: mi, v: val(t, mi, ms[mi]) });
			}
			return out;
		}
		var played = (t, mi, m) -> m.matches > 0;
		var awards = [];
		// 1. かんとうしょう +100: 最多出场 (胜场数<2 空席 — C L55857)
		var w = pick(eachMember(played, (t, mi, m) -> m.matches + teamRank[t]), true);
		var wM = w.m >= 0 ? teams[w.t].members[w.m] : null;
		if( wM == null || wM.matches < 2 ) w = { t: -1, m: -1 };
		awards.push({ name: "かんとうしょう", delta: 100, team: w.t, member: w.m });
		// 2. さいゆうしゅうせんしゅしょう +200: 累计得分最大 (上场过才有资格)
		w = pick(eachMember(played, (t, mi, m) -> m.cumScore + teamRank[t]), true);
		awards.push({ name: "さいゆうしゅうせんしゅしょう", delta: 200, team: w.t, member: w.m });
		// 3. なめてるやつでしょう -100: |累计得分| 最小 (无 whistle SE — C L56019)
		w = pick(eachMember(played, (t, mi, m) -> (m.cumScore < 0 ? -m.cumScore : m.cumScore) + teamRank[t]), false);
		awards.push({ name: "なめてるやつでしょう", delta: -100, team: w.t, member: w.m });
		// 4. がめつかったでしょう +50: 拾取最多 (0 拾取 → 空席)
		w = pick(eachMember(played, (t, mi, m) -> m.pickups + teamRank[t]), true);
		wM = w.m >= 0 ? teams[w.t].members[w.m] : null;
		if( wM == null || wM.pickups < 1 ) w = { t: -1, m: -1 };
		awards.push({ name: "がめつかったでしょう", delta: 50, team: w.t, member: w.m });
		// 5. しんさいんとくべつしょう +100: best − 2×worst 最大 (无门槛 — C L55873)
		w = pick(eachMember((t, mi, m) -> true, (t, mi, m) -> m.bestScore - 2 * m.worstScore + teamRank[t]), true);
		awards.push({ name: "しんさいんとくべつしょう", delta: 100, team: w.t, member: w.m });
		return awards;
	}

	public inline function isFinished():Bool return playedCount >= gameCount;
}
