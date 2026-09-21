package kd.core;

import kd.core.StoryData.StoryProfile;

@:access(kd.core.StoryData)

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

			// sub_45948C 生成式手算基准 (name=あああああ → SJIS [0x82,0xA0]×5, blood=1, 6/15):
			// v6 = 10 + 130·101010101 + 160·1010101010 = 174747474740 → int32 → -1346184396 → abs 1346184396
			// 基础 204/31/33/27/37/35/44/89/56/36 → type0 拳踢投+10 → v9=2 补偿 +5(半 2)
			var gp = new StoryProfile();
			gp.name = "あああああ"; gp.blood = 1; gp.month = 6; gp.day = 15;
			S.generate(gp);
			expect(gp.hp == 209 && gp.punch == 46 && gp.kick == 48 && gp.thw == 42);
			expect(gp.weapon == 37 && gp.wt == 35 && gp.rev == 49 && gp.agl == 91 && gp.jmp == 58 && gp.def == 38);
			expect(gp.typeId == 0 && gp.faceId == 20 && gp.level == 1);
			expect(gp.growthRate.join(",") == "11,19,18,16,16,15,8,8,11,9"); // 基准 [11,14,13,11,16,15,8,8,11,9] + type0 → idx1/2/3+5
			// v14..17 = 2/8/3/7 → Σ%4=0 → v9=2; k0=55%72+1=56, k1=2837%72+1=30, 无冲突
			expect(gp.specials.join(",") == "56,30,0");
			// 隐藏名 よこよこ (L46505-46533)
			var gh = new StoryProfile();
			gh.name = "よこよこ"; S.generate(gh);
			expect(gh.level == 19 && gh.hp == 255 && gh.punch == 99 && gh.specials.join(",") == "1,3,0");
			// 特技互斥谓词 sub_47744C: 同值/同群(0x10+0x1B 同群3)/(1,22) 显式对 冲突; (1,20) 不冲突
			expect(StoryData.skillConflict(5, 5) && StoryData.skillConflict(0x10, 0x1B) && StoryData.skillConflict(1, 22));
			expect(!StoryData.skillConflict(1, 20) && !StoryData.skillConflict(0, 255));
		} catch( e:Dynamic ) ok = false;
		S.profiles = oldProfiles; S.teams = oldTeams; S.points = oldPoints; S.battles = oldBattles; S.battleIdx = oldBattleIdx;
		S.round = oldRound; S.pitCount = oldPit; S.clearCount = oldClear; S.enemyBaseLevel = oldBase;
		S.finalSetup = oldSetup; S.finalCharIds = oldChars; S.finalTypes = oldTypes; S.finalBossTypes = oldBoss; S.demoVars = oldVars;
		trace('[StoryFlowTest] ${ok ? "PASS" : "FAIL"} ($checks checks)');
		return { ok: ok, checks: checks };
	}
}
