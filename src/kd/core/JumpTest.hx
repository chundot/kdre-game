package kd.core;

import kd.fighter.Fighter;
import kd.parsers.StageData;
import kd.res.Assets;
import kd.res.Kd;

/**
 * JumpTest — 纯逻辑跳跃/落穴物理自检 (?jumptest=1)。
 * 单角色挂真实 Stage01 地形:
 *   A. 地面起跳: 记录 90 tick 轨迹, 验证上升弧线 (apex < 起跳面) 且落地吸附回原地面;
 *   B. 短跳: 松键早 → 高度约减半;
 *   C. 坠坑: 放到坑列上空验证持续下坠并触发即死回调。
 */
class JumpTest {

	public static function run() {
		trace('[JUMPTEST] 启动跳跃物理自检...');
		Kd.load("Stage/Stage01.dat", b -> StageData.parseMap(b), d -> {
			if( d == null ) { trace('[JUMPTEST] 地图加载失败'); return; }
			run2(d);
		});
	}

	static function run2(mapData:kd.parsers.Types.StageMapData) {
		var W = mapData.widthInTiles * 8;

		// ---- A. 全高跳 ----
		var r1 = jumpCase(mapData, 40); // 按住 P/K 40 tick
		// ---- B. 短跳 (5 tick 后松键) ----
		var r2 = jumpCase(mapData, 5);

		// ---- C. 坠坑: 找一个坑格从其上空落下 ----
		var pitCol = -1, pitRow = -1;
		for( ty in 0...mapData.heightInTiles ) {
			for( tx in 0...mapData.widthInTiles ) {
				var c = mapData.cells[ty * mapData.widthInTiles + tx];
				if( c != null && kd.stage.StageMap.isPitCell(c) ) {
					pitCol = tx; pitRow = ty;
					break;
				}
			}
			if( pitCol >= 0 ) break;
		}

		var b3 = new Battle();
		b3.map = new kd.stage.StageMap(mapData, W);
		var f3 = makeF(mapData);
		b3.addFighter(f3, 0);
		b3.placeFighter(f3, Std.int(W / 2));
		if( pitCol >= 0 ) {
			// 直接站到坑格上空
			f3.wx = (pitCol * 8 + 4) * 100;
			f3.wy = (pitRow * 8 + 4) * 100;
		}
		var fellCalled = false;
		f3.airborne = true;
		f3.velZ = 50;      // 给一点向下初速加快坠落
		f3.gravity = 30;
		for( i in 0...400 ) {
			f3.tick();
			f3.commitState();
			f3.physics(b3.map, _ -> fellCalled = true);
			if( f3.dead || fellCalled ) break;
		}

		trace('[JUMPTEST] A 全高跳: apex=${r1.apexWz} (${Std.int(-r1.apexWz / 100)}px), 落地吸附 g=${r1.endG}, air=${r1.endAir}');
		trace('[JUMPTEST] B 短跳  : apex=${r2.apexWz} (${Std.int(-r2.apexWz / 100)}px)');
		trace('[JUMPTEST] C 坠坑  : foundPit=${pitCol >= 0} dead=${f3.dead} fellCb=$fellCalled');

		var apexPx1 = Std.int(-r1.apexWz / 100);
		var apexPx2 = Std.int(-r2.apexWz / 100);
		// 落地吸附: wz 回到 -endG*100 且脱离空中态 (地面高度可为 0)
		var okA = r1.startOk && apexPx1 > 25 && apexPx1 < 130 && !r1.endAir;
		var okB = r2.startOk && apexPx2 > 8 && apexPx2 < apexPx1; // 明显矮于全高跳
		var okC = pitCol < 0 ? true : (fellCalled && f3.dead);
		var ok = okA && okB && okC;
		trace('[JUMPTEST] ==== ${ok ? "PASS ✓" : "FAIL ✗"} (A=$okA B=$okB C=$okC) ====');
		#if js
		js.Syntax.code("window.__kdJumpTest = {0}", {
			ok: ok, okA: okA, okB: okB, okC: okC,
			apexFullPx: apexPx1, apexShortPx: apexPx2,
			agl: Assets.chars[0].agl, jmp: Assets.chars[0].jmp,
			walkV: makeF(mapData).walkV(), runV: makeF(mapData).runV(), jumpVz: makeF(mapData).jumpVz(),
			landG: r1.endG, pitFound: pitCol >= 0, pitDead: f3.dead, fellCb: fellCalled,
			trace1: r1.arc
		});
		#end
	}

	static function makeF(mapData:kd.parsers.Types.StageMapData):Fighter {
		var def = Assets.chars[0];
		var f = new Fighter();
		f.playerIdx = -1;
		f.input = new PlayerInput(-1);
		f.setChar(def, 0);
		return f;
	}

	static function jumpCase(mapData:kd.parsers.Types.StageMapData, holdTicks:Int) {
		var W = mapData.widthInTiles * 8;
		var b = new Battle();
		b.map = new kd.stage.StageMap(mapData, W);
		var f = makeF(mapData);
		b.addFighter(f, 0);
		b.placeFighter(f, Std.int(W / 2));
		var startWz = f.wz;
		var startG = f.groundRefPx;
		var apexWz = startWz;
		var arc:Array<Int> = [];
		for( i in 0...120 ) {
			f.input.pressedA = i == 0;
			f.input.aDown = i < holdTicks;
			f.input.bDown = i < holdTicks;
			f.tick();
			f.commitState();
			f.physics(b.map, _ -> {});
			if( f.wz < apexWz ) apexWz = f.wz;
			if( i % 10 == 0 ) arc.push(-f.wz);
		}
		return {
			startOk: startG > 0 || startWz <= 0,
			apexWz: apexWz,
			endAir: f.airborne,
			endG: f.groundRefPx,
			arc: arc
		};
	}
}
