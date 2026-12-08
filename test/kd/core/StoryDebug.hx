package kd.core;

import kd.res.Assets;

/**
 * StoryDebug — 故事结算界面 (状态 16/17/18) 的调试入口
 * (`?story=16|17|18`，可选 `&dt=2|3|4` 每场队数、`&teams=N` 队伍总数)。
 * 构造一套样例赛程与 POINT 以便独立截图/核对布局, 不参与正常游戏流程。
 */
class StoryDebug {

	/** `?anteroom=1&confirm=1`: 让角色选择态进入即处于确认子状态 (原版 +2566=1) */
	public static var forceCharSelectConfirm:Bool = false;

	public static function setup(state:Int, ?perBattle:Int = 4, ?teamCount:Int = 8) {
		var S = kd.core.StoryData;
		S.reset();
		if( teamCount < 2 ) teamCount = 2;
		S.totalTeams = teamCount;
		S.battleTeams = perBattle;
		S.round = 3;
		// teamCount 队, 每队 2 人 (CharData 索引; 队 0 = 玩家队)
		S.teams = [];
		for( t in 0...teamCount ) S.teams.push([(t * 2) % Assets.chars.length, (t * 2 + 1) % Assets.chars.length]);
		// 按 perBattle 分组 (对齐 C 的 +12969 组 / +13002 每组队数)
		S.battles = [];
		var g:Array<Int> = [];
		for( t in 0...teamCount ) {
			g.push(t);
			if( g.length == perBattle ) { S.battles.push(g); g = []; }
		}
		if( g.length >= 2 ) S.battles.push(g);
		else if( g.length > 0 && S.battles.length > 0 ) for( t in g ) S.battles[S.battles.length - 1].push(t);
		S.battleIdx = 0;
		// 首场名次: 玩家(槽0) 1 位, 其余按槽序
		S.resultRanks = [];
		for( bi in 0...S.battles.length )
			S.resultRanks.push([for( s in 0...S.battles[bi].length ) s + 1]);
		S.resultCommitted = false;
		// 各队 POINT (供状态 17 排名; 角色名来自 Assets.chars, 故给合理索引)
		S.points = [for( t in 0...teamCount ) (teamCount - t) * 3 + (t % 3)];
		// 两名 profile (玩家队名)
		var p0 = S.profiles[0];
		p0.name = "ゆうしゃ";
		p0.baseCharId = 1;
		p0.pendingLevelUps = 2;
		var p1 = S.profiles[1];
		p1.name = "なかま";
		p1.baseCharId = 2;
		p1.pendingLevelUps = 1;
		S.resultPlayerStats = [
			{ hp: 200, maxHp: 200, actionId: 0 },
			{ hp: 150, maxHp: 200, actionId: 80 }
		];
	}

	/**
	 * 准备室 (状态 19) / 存档槽 (状态 20) 调试样例:
	 * 单人故事 + 两名自创 profile (数值来自 StoryProfile 默认 + generate 近似),
	 * 并写入一个假存档摘要供存档界面展示双人名/回合/点数/等级。
	 */
	public static function setupAnteroom() {
		var S = kd.core.StoryData;
		S.reset();
		S.editMode = 1;
		S.round = 3;
		S.totalTeams = 8;
		S.battleTeams = 4;
		S.teams = [];
		for( t in 0...8 ) S.teams.push([(t * 2) % Assets.chars.length, (t * 2 + 1) % Assets.chars.length]);
		S.battles = [[0, 1, 2, 3], [4, 5, 6, 7]];
		S.points = [22, 18, 15, 12, 9, 6, 3, 0];
		var p0 = S.profiles[0];
		p0.name = "ゆうしゃ";
		p0.level = 7;
		p0.created = true;
		p0.baseCharId = -1;
		generateLike(p0);
		var p1 = S.profiles[1];
		p1.name = "なかま";
		p1.level = 5;
		p1.created = true;
		p1.baseCharId = -1;
		generateLike(p1);
		// 假存档: 让存档槽 (状态 20) 能显示"有内容"
		S.seedDebugSave();
	}

	/** 给 profile 灌一套可信的数值 (近似 sub_45948C 生成结果, 供属性界面截图) */
	static function generateLike(p:kd.core.StoryData.StoryProfile) {
		var base = 20 + p.level * 4;
		p.hp = 180 + p.level * 12;
		p.punch = base + 6;
		p.kick = base + 3;
		p.thw = base;
		p.weapon = base - 2;
		p.wt = base - 4;
		p.def = base + 1;
		p.agl = 70 + p.level * 5;
		p.jmp = 45 + p.level * 3;
		p.rev = 30 + p.level * 2;
		p.specials = [1, 128, 0];
	}
}
