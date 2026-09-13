package kd.core;

import kd.res.Assets;

/** 勝抜き候补的跨回合数据。第二阶段再补原版应援与精确伤害统计。 */
class KnockoutMember {
	public var charId:Int = 0;
	public var name:String = "";
	public var palette:Int = 0;
	public var cheer:Int = 0;
	public var currentHp:Int = 200;
	public var maxHp:Int = 200;
	public var matches:Int = 0;
	public var damage:Int = 0;
	public var kos:Int = 0;
	public var type:Int = 0;

	public function new() {}
}

class KnockoutTeam {
	public var name:String = "";
	public var palette:Int = 0;
	public var cheer:Int = 0;
	public var members:Array<KnockoutMember> = [];
	public var active:Array<Int> = [];
	/** -1=CPU, 0..3=PlayerInput index。tag 第一槽由玩家控制，第二槽为 CPU。 */
	public var controller:Int = -1;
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
	public var deathTerrain:Bool = true;
	public var deathTerrainMode:Int = 0; // 0=あり, 1=なし, 2=げんてん
	public var combine:Bool = true;
	public var friendlyFire:Bool = false;
	public var sameChar:Bool = false;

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

	public var teams:Array<KnockoutTeam> = [];
	public var stagePlan:Array<Int> = [];
	public var playedCount:Int = 0;
	/** 上一场名次，索引为队号，值 1..4。 */
	public var roundPlacement:Array<Int> = [0, 0, 0, 0];
	/** 当前 Battle 槽到候补的映射，供战后写回。 */
	public var roundSlotTeams:Array<Int> = [];
	public var roundSlotMembers:Array<Int> = [];
	public var roundPointsApplied:Bool = false;

	public function new() {
		resetDefaults();
	}

	public function resetDefaults() {
		gameCount = 3;
		isTag = false;
		playerCount = 1;
		item = true;
		weaponCount = 4;
		showPoint = false;
		groundDamage = true;
		deathTerrain = true;
		deathTerrainMode = 0;
		combine = true;
		friendlyFire = false;
		sameChar = false;
		resetSession();
	}

	public function loadPresetTeam(t:Int, presetIdx:Int, occupied:Map<Int, Bool>):Void {
		if( t < 0 || t >= teams.length ) return;
		var pIdx = (presetIdx + PRESET_TEAMS.length) % PRESET_TEAMS.length;
		var preset = PRESET_TEAMS[pIdx];
		var team = teams[t];
		team.name = preset.name;
		team.palette = t;
		team.cheer = switch( preset.cheer ) {
			case "ももぞの": 0;
			case "まみ": 1;
			case "あいはら": 2;
			case "きりしま": 3;
			case "はせべ": 4;
			default: -1;
		};
		team.members = [];
		for( mName in preset.members ) {
			var cId = findCharIdByName(mName);
			if( occupied != null && occupied.exists(cId) ) continue;
			var cDef = Assets.chars != null && cId < Assets.chars.length ? Assets.chars[cId] : null;
			var m = new KnockoutMember();
			m.charId = cId;
			m.name = cDef != null ? cDef.name : mName;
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
			teams.push(team);
		}
		stagePlan = [];
		playedCount = 0;
		roundPlacement = [0, 0, 0, 0];
		roundSlotTeams = [];
		roundSlotMembers = [];
		roundPointsApplied = false;
	}

	public function configureControllers(playerTeams:Array<Int>) {
		for( team in teams ) team.controller = -1;
		for( p in 0...playerCount ) {
			var t = p < playerTeams.length ? playerTeams[p] : p;
			if( t < 0 || t >= 4 ) t = p % 4;
			teams[t].controller = p;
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

	/** 每队按当前 HP 选本场 1/2 人；同队绝不重复。 */
	public function prepareLineup() {
		var need = isTag ? 2 : 1;
		for( team in teams ) {
			var ids = [for( i in 0...team.members.length ) i];
			ids.sort(function(a, b) return team.members[b].currentHp - team.members[a].currentHp);
			team.active = ids.slice(0, need);
		}
	}

	/** 生成 Game/Battle 使用的平坦槽；tag 每支人类队仅第一槽由其玩家控制。 */
	public function buildBattleRoster():{
		chars:Array<Int>, pals:Array<Int>, types:Array<Int>, teamIds:Array<Int>,
		controllers:Array<Int>, memberIds:Array<Int>, hps:Array<Int>
	} {
		var chars:Array<Int> = [], pals:Array<Int> = [], types:Array<Int> = [];
		var teamIds:Array<Int> = [], controllers:Array<Int> = [], memberIds:Array<Int> = [], hps:Array<Int> = [];
		roundSlotTeams = [];
		roundSlotMembers = [];
		for( t in 0...teams.length ) {
			var team = teams[t];
			for( pos in 0...team.active.length ) {
				var mi = team.active[pos];
				if( mi < 0 || mi >= team.members.length ) mi = 0;
				var m = team.members[mi];
				chars.push(m.charId); pals.push(m.palette); types.push(m.type); teamIds.push(t);
				controllers.push(pos == 0 ? team.controller : -1);
				// TODO: 第二阶段按原版候补回复公式恢复；骨架至少保证 KO 候补能以 1 HP 再出场。
				memberIds.push(mi); hps.push(m.currentHp > 0 ? m.currentHp : 1); roundSlotTeams.push(t); roundSlotMembers.push(mi);
			}
		}
		return { chars: chars, pals: pals, types: types, teamIds: teamIds,
			controllers: controllers, memberIds: memberIds, hps: hps };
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
			m.currentHp = fighters[s].hp < 0 ? 0 : fighters[s].hp;
			m.matches++;
			// TODO: 第二阶段从真实击倒归属累计 m.kos / m.damage。
		}
		playedCount++;
		roundPointsApplied = false;
	}

	public function applyPlacement() {
		if( roundPointsApplied ) return;
		var points = [200, 150, 100, 50];
		for( t in 0...4 ) {
			var rank = t < roundPlacement.length ? roundPlacement[t] : 4;
			if( rank < 1 || rank > 4 ) rank = 4;
			teams[t].score += points[rank - 1];
		}
		roundPointsApplied = true;
	}

	/** 总分降序；同分保持低队号优先，第二阶段再对照原版 tie-break。 */
	public function overallRank():Array<Int> {
		var ids = [0, 1, 2, 3];
		ids.sort(function(a, b) {
			var d = teams[b].score - teams[a].score;
			return d != 0 ? d : a - b;
		});
		return ids;
	}

	public inline function isFinished():Bool return playedCount >= gameCount;
}
