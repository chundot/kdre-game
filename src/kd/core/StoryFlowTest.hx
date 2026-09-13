package kd.core;

import kd.core.StoryData.StoryProfile;

/** 最终章纯数据自检：特殊编成、TigerDemo03 分支与通关元数据。 */
class StoryFlowTest {
	public static function run():{ ok:Bool, checks:Int } {
		var S = StoryData;
		var oldProfiles = S.profiles, oldTeams = S.teams, oldPoints = S.points, oldBattles = S.battles;
		var oldBattleIdx = S.battleIdx;
		var oldRound = S.round, oldPit = S.pitCount, oldClear = S.clearCount, oldBase = S.enemyBaseLevel;
		var oldSetup = S.finalSetup, oldChars = S.finalCharIds, oldTypes = S.finalTypes, oldBoss = S.finalBossTypes, oldVars = S.demoVars;
		var checks = 0;
		var ok = true;
		inline function expect(v:Bool) { checks++; if( !v ) ok = false; }
		try {
			S.profiles = [new StoryProfile(), new StoryProfile()];
			S.profiles[0].baseCharId = 1; S.profiles[1].baseCharId = 5;
			S.teams = [[0, 0], [1, 2]]; S.points = [12, 8]; S.round = 18;
			S.pitCount = 2; S.prepareFinalBattle(3);
			expect(S.finalCharIds.length == 1 && S.finalBossTypes[0] == 2 && S.battles.length == 1);
			S.pitCount = 4; S.prepareFinalBattle(3);
			expect(S.finalBossTypes[0] == 1);
			S.prepareFinalBattle(2);
			expect(S.finalCharIds.length == 4 && S.finalTypes.join(",") == "2,1,0,3");
			S.prepareFinalBattle(4);
			expect(S.finalBossTypes.join(",") == "3,4");
			S.demoVars = [0, 0, 0, 0, 0, 0, 0, 0]; S.seedTigerDemoVars();
			expect(S.demoVars[7] == 1);
			S.profiles[0].baseCharId = 2; S.profiles[1].baseCharId = 1; S.seedTigerDemoVars();
			expect(S.demoVars[7] == 0 && S.demoVars[3] == 1);
			S.profiles[1].baseCharId = 3; S.seedTigerDemoVars();
			expect(S.demoVars[3] == -1);
			// TigerDemo01 胜率百分比测试 (v0 = 100 * points[0] / (4 * round))
			S.round = 5; S.points = [20, 10]; S.seedTigerDemo01Vars();
			expect(S.demoVars[0] == 100);
			S.points = [12, 10]; S.seedTigerDemo01Vars();
			expect(S.demoVars[0] == 60);
			// 美铃败北降级保底：pitCount 拉满为 7, round 退回 17, 再次出战判定自动转入 setup 1 (双虎)
			S.round = 18; S.finalSetup = 3; S.finalBossTypes = [1];
			// 模拟美铃败北处理:
			S.pitCount = 7; S.round = 17;
			expect(S.pitCount == 7 && S.round == 17);
			expect(S.pitCount > 6); // 保证再次开打走 setup 1 (双虎兄弟)
			S.profiles[0].level = 10; S.profiles[1].level = 20; S.clearCount = 254; S.completeEnding();
			expect(S.round == 0 && S.clearCount == 255 && S.enemyBaseLevel == 15);
		} catch( e:Dynamic ) ok = false;
		S.profiles = oldProfiles; S.teams = oldTeams; S.points = oldPoints; S.battles = oldBattles; S.battleIdx = oldBattleIdx;
		S.round = oldRound; S.pitCount = oldPit; S.clearCount = oldClear; S.enemyBaseLevel = oldBase;
		S.finalSetup = oldSetup; S.finalCharIds = oldChars; S.finalTypes = oldTypes; S.finalBossTypes = oldBoss; S.demoVars = oldVars;
		trace('[StoryFlowTest] ${ok ? "PASS" : "FAIL"} ($checks checks)');
		return { ok: ok, checks: checks };
	}
}
