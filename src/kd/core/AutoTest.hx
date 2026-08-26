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
		// 构造战斗 (无渲染)
		var battle = new Battle();
		battle.viewW = 496;

		var f1 = makeF(0, 0, 1);
		var f2 = makeF(1, 1, 1);
		f1.x = 120;
		f2.x = 376;
		f1.facing = 1;
		f2.facing = -1;
		battle.addFighter(f1, 0);
		battle.addFighter(f2, 1);
		if( seven ) {
			// 七面楚歌: 追加 6 CPU 同队
			for( i in 0...6 ) {
				var fc = makeF(2 + i, 10 + i, 1);
				fc.x = 80 + Math.random() * 300;
				fc.y = 176;
				fc.facing = fc.x < 200 ? 1 : -1;
				battle.addFighter(fc, 1);
			}
			trace('[AUTOTEST] 七面楚歌模式: 8 名格斗家');
		}

		// 阶段轨迹统计
		var hitCount = 0;
		var koCount = 0;
		var koTick = -1;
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
		var ok = hitCount > 3 && (koCount >= 1 || f1.hp < f1.maxHp || f2.hp < f2.maxHp);
		trace('[AUTOTEST] ' + (ok ? 'PASS ✓ (战斗闭环: 出拳→受击→扣血→OK)' : 'FAIL ✗ (战斗未交互)'));
		#if js
		// 结果标志: headless 自动化可直接读取 (无需解析控制台)
		js.Syntax.code("window.__kdTest = {0}", { ok: ok, ticks: battle.tick, hits: hitCount, ko: koCount, finished: battle.finished });
		#end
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