package kd.core;

import kd.fighter.Aids;
import kd.fighter.CpuBrain;
import kd.fighter.Fighter;
import kd.parsers.Bmp;
import kd.parsers.StageData;
import kd.res.Assets;
import kd.res.Kd;

/**
 * AutoTest — 纯逻辑战斗自检 (URL 带 ?autotest 时运行, 无渲染依赖)。
 * 同步循环驱动 battle.tickBattle 4000 tick, 打印双方 HP/行动轨迹/KO 结果,
 * 用于 headless 验证: 出拳 → 受击 → HP 扣减 → KO → 结算 闭环。
 */
class AutoTest {

	public static var seven = false;

	public static function run() {
		trace('[AUTOTEST] 启动逻辑自检...');
		Kd.load("Stage/Stage01.dat", b -> StageData.parseMap(b), mapData -> {
			if( mapData == null ) {
				trace('[AUTOTEST] 地图加载失败!');
				return;
			}
			run2(mapData);
		});
	}

	static function run2(mapData:kd.parsers.Types.StageMapData) {
		// 命中判定 = 逐帧攻击矩形 (sub_443B2A), 必须等 Assets.loadAll 的 CG 回调到位再开战;
		// 同步战斗循环会阻塞事件队列, 资源在循环期间永远不会到达。
		Assets.loadAll();
		waitForCg(() -> run3(mapData));
	}

	static function waitForCg(ready:Void->Void, tries:Int = 0) {
		if( Assets.baseCg.length > 0 && Assets.specCg.length >= 5 && Assets.specCg[0] != null && Assets.weaponCg.length > 0 ) {
			ready();
			return;
		}
		if( tries > 400 ) {
			trace('[AUTOTEST] CG 资源加载超时 (判定框将缺失)');
			ready();
			return;
		}
		haxe.Timer.delay(() -> waitForCg(ready, tries + 1), 25);
	}

	static function run3(mapData:kd.parsers.Types.StageMapData) {
		// 构造战斗 (无渲染): 挂接真实 Stage01 地形表
		kd.core.Rnd.initRandom(); // 战斗域确定性 RNG — 测试取随机种, 回放路径用文件种
		var rngStart = rngSnapshot();
		var configStart = configSnapshot();
		var battle = new Battle();
		battle.viewW = 496;
		battle.map = new kd.stage.StageMap(mapData, mapData.widthInTiles * 8);

		var f1 = makeF(0, 0, 1);
		var f2 = makeF(1, 1, 1);
		battle.addFighter(f1, 0);
		battle.addFighter(f2, 1);
		battle.placeFighter(f1, 120);
		battle.placeFighter(f2, mapData.widthInTiles * 8 - 120);
		var statePhysics = StatePhysicsTest.run(battle.map);
		var storyFlow = StoryFlowTest.run();
		var weaponFlow = WeaponFlowTest.run(mapData);
		var batchFix = BatchFixTest.run(battle.map);
		var rngAfterSubtests = rngSnapshot();
		Battle.inputLock = false;
		f1.facing = 1;
		f2.facing = -1;
		if( seven ) {
			// 七面楚歌: 追加 6 CPU 同队
			for( i in 0...6 ) {
				var fc = makeF(2 + i, 10 + i, 1);
				battle.addFighter(fc, 1);
				battle.placeFighter(fc, Std.int(80 + Math.random() * (mapData.widthInTiles * 8 - 160)));
				fc.facing = fc.x < 200 ? 1 : -1;
			}
			trace('[AUTOTEST] 七面楚歌模式: 8 名格斗家');
		}

		// 只记录状态，不重置子测已消费的 RNG，也不改变烟测的成功条件。
		var rngBeforeSmoke = rngSnapshot();
		var configBeforeSmoke = configSnapshot();
		// 阶段轨迹统计
		var hitCount = 0;
		var koCount = 0;
		var koTick = -1;
		// 防御回合统计 (CpuBrain 对峙块: 按住应成段, 短回合占比高 = 闪烁)
		var guardEpisodes = 0;
		var guardShort = 0;
		var guardTicks = 0;
		var guardMax = 0;
		var guardPrev = [false, false];
		var guardLen = [0, 0];
		battle.onHurt = f -> hitCount++;
		battle.onKo = f -> {
			koCount++;
			koTick = battle.tick;
			trace('[AUTOTEST] KO @tick=$koTick: ${f.name} (hp=${f.hp})');
		};
		battle.onFinish = team -> {
			trace('[AUTOTEST] 战斗结束 @tick=${battle.tick}: 队伍 $team 胜');
		};

		// 同步循环 4000 tick
		var maxTick = 4000;
		var lastLog = 0;
		var started = false;
		while( battle.tick < maxTick && !battle.finished ) {
			battle.tickBattle();
			for( fi in 0...2 ) {
				var ff = fi == 0 ? f1 : f2;
				var g = ff.actionId == Aids.GUARD;
				if( g ) {
					if( !guardPrev[fi] ) { guardEpisodes++; guardLen[fi] = 0; }
					guardLen[fi]++;
					guardTicks++;
					if( guardLen[fi] > guardMax ) guardMax = guardLen[fi];
				} else if( guardPrev[fi] && guardLen[fi] <= 2 ) {
					guardShort++;
				}
				guardPrev[fi] = g;
			}
			if( !started && battle.tick > 0 ) {
				started = true;
				trace('[AUTOTEST] 战斗开始 tick=${battle.tick} f1(${f1.name}) vs f2(${f2.name})');
			}
			if( battle.tick - lastLog >= 500 ) {
				lastLog = battle.tick;
				trace('[AUTOTEST] t=${battle.tick} f1 hp=${f1.hp} aid=${f1.actionId} x=${Std.int(f1.x)} | f2 hp=${f2.hp} aid=${f2.actionId} x=${Std.int(f2.x)}');
			}
		}

		trace('[AUTOTEST] ==== 结果 ====');
		trace('总 tick: ${battle.tick}, 命中次数: $hitCount, KO: $koCount, 结束: ${battle.finished}');
		trace('f1(${f1.name}): hp=${f1.hp}/${f1.maxHp} | f2(${f2.name}): hp=${f2.hp}/${f2.maxHp}');
		var dxs = Std.int(Math.abs(f1.x - f2.x));
		var dys = Std.int(Math.abs(f1.y - f2.y));
		trace('间距 dx=$dxs 纵深差 dy=$dys | f1 aid=${f1.actionId} aidT=${f1.animTick} | f2 aid=${f2.actionId}');
		trace('防御回合: episodes=$guardEpisodes short(≤2tick)=$guardShort ticks=$guardTicks max=$guardMax');
		var battleOk = hitCount > 3 && (koCount >= 1 || f1.hp < f1.maxHp || f2.hp < f2.maxHp);
		var ok = battleOk && statePhysics.ok && storyFlow.ok && weaponFlow.ok && batchFix.ok;
		var failedChecks:Array<String> = [];
		if( !battleOk ) failedChecks.push("battleOk");
		appendFailures(failedChecks, "statePhysics", statePhysics);
		appendFailures(failedChecks, "storyFlow", storyFlow);
		appendFailures(failedChecks, "weaponFlow", weaponFlow);
		appendFailures(failedChecks, "batchFix", batchFix);
		trace('[AUTOTEST] ' + (ok ? 'PASS ✓ (战斗闭环: 出拳→受击→扣血→OK)' : 'FAIL ✗ (战斗未交互)'));
		#if js
		// 结果标志: headless 自动化可直接读取 (无需解析控制台)
		js.Syntax.code("window.__kdTest = {0}", {
			ok: ok, battleOk: battleOk, statePhysics: statePhysics, storyFlow: storyFlow, weaponFlow: weaponFlow, batchFix: batchFix,
			ticks: battle.tick, hits: hitCount, ko: koCount, finished: battle.finished,
			guard: { episodes: guardEpisodes, short: guardShort, ticks: guardTicks, max: guardMax },
			dx: dxs, dy: dys, hp1: f1.hp, hp2: f2.hp,
			diagnostics: {
				failedChecks: failedChecks,
				rng: { start: rngStart, afterSubtests: rngAfterSubtests, beforeSmoke: rngBeforeSmoke, end: rngSnapshot() },
				config: { start: configStart, beforeSmoke: configBeforeSmoke, end: configSnapshot() },
				fighters: [for( f in battle.fighters ) fighterSnapshot(f, battle)]
			}
		});
		#end
	}

	static function rngSnapshot() {
		return { seed: Rnd.seed, state: (@:privateAccess Rnd.state) };
	}

	static function configSnapshot() {
		return {
			speedIndex: Config.speedIndex, hitStop: Config.hitStop, sameChar: Config.sameChar,
			weaponCount: Config.weaponCount, weaponPoints: Config.weaponPoints.copy(),
			attackButtonGuard: Config.attackButtonGuard, randomMartialType: Config.randomMartialType,
			itemSpawn: Config.itemSpawn, friendlyFire: Config.friendlyFire, comboMove: Config.comboMove,
			terrainDamage: Config.terrainDamage, deathTerrainMode: Config.deathTerrainMode
		};
	}

	static function appendFailures(out:Array<String>, name:String, result:Dynamic) {
		if( Reflect.field(result, "ok") != false ) return;
		out.push(name);
		for( field in Reflect.fields(result) ) {
			var value = Reflect.field(result, field);
			if( field != "ok" && Std.isOfType(value, Bool) && value == false ) out.push(name + "." + field);
		}
	}

	static function fighterSnapshot(f:Fighter, battle:Battle) {
		return {
			slot: battle.fighters.indexOf(f), playerIdx: f.playerIdx, charId: f.charId, type: f.type, team: f.team,
			hp: f.hp, maxHp: f.maxHp, action: f.actionId, pendingAction: f.subActionId, animTick: f.animTick,
			stateArg0: f.stateArg0, stateArg1: f.stateArg1, stateArg2: f.stateArg2,
			x: f.wx, y: f.wy, z: f.wz, velX: f.velX, velY: f.velY, velZ: f.velZ, gravity: f.gravity,
			airborne: f.airborne, dead: f.dead, hitStop: f.hitStop, conMask: f.conMask,
			heldBy: battle.fighters.indexOf(f.heldBy), holding: battle.fighters.indexOf(f.holding),
			throwFrom: battle.fighters.indexOf(f.throwFrom)
		};
	}

	static function makeF(charId:Int, idx:Int, diff:Int):Fighter {
		var def = Assets.chars[charId];
		var f = new Fighter();
		f.playerIdx = idx;
		f.input = new kd.core.PlayerInput(idx);
		f.setChar(def, charId);
		f.brain = new CpuBrain(f, diff);
		return f;
	}
}
