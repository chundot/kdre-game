package kd.stage;

import kd.parsers.StageData;
import kd.parsers.Types;

/**
 * StageMap — 关卡地形物理, 忠实移植 KD.exe sub_486633 / sub_446497 语义。
 *
 * 原版模型 (逆向确认):
 *   - 世界坐标为整数定点数: 100 单位 = 1px; 地图格 8x8 px (800 单位)。
 *   - groundPx(col,row,x%8) = 4*heightLevel + rampRise
 *     rampRise 由坡度代码给出: code<=2 系数1, <=4 系数2, 其余系数4;
 *     奇数代码朝 +x 上坡 rise=coef*(x%8)/2, 偶数代码朝 -x 上坡 rise=coef*(8-x%8)/2。
 *   - 坑格 (即死穴/落穴/边界落穴): 返回 PIT(-1020), 角色持续下坠, 下沉超 32px 出局。
 *   - 图外/立面墙: 返回 WALL(1020), 位移被阻挡。
 *   - 高度等级 -1 为不可通行立面。
 */
class StageMap {

	public var data:StageMapData;

	/** 地形改写版本号 (rewriteCell 自增) — CPU 寻路网格按此失效重建 (C: 地块改写后重建 +56/+60) */
	public var editVersion:Int = 0;
	public var stageW:Int;   // 背景宽 (px)
	public var viewW = 496;
	public var etcData:Null<StageEtcData>;

	/** 地面高度哨兵值 (单位: px, 与 sub_486633 返回值同义) */
	public static inline var PIT:Int = -1020;
	public static inline var WALL:Int = 1020;

	static inline var TILE = 8;

	/**
	 * 舞台局部坐标锚点: footY = anchorY + wyPx + wzUnits/100 (原版投影
	 * ScreenY = baseY + Y/100 + Z/100 的 stage-local 形式)。
	 * 原版基线 (Stage+36, sub_486189:66048) = 176 - 8*rows + 4*headerByte13,
	 * headerByte13 只有 Stage09 = 8 (整体下移 32px)。
	 */
	public function anchorY():Int {
		var rows = data != null ? data.heightInTiles : 6;
		return 176 - rows * TILE + 4 * (data != null ? data.headerByte13 : 0);
	}

	/** 场景纵深总像素 (= 行数 * 8) */
	public function depthPx():Int {
		return data != null ? data.heightInTiles * TILE : 48;
	}

	public function new(d:StageMapData, stageW:Int) {
		this.data = d;
		this.stageW = stageW;
	}

	public inline function cellAt(tx:Int, ty:Int):Null<StageMapCell> {
		if( data == null || tx < 0 || tx >= data.widthInTiles || ty < 0 || ty >= data.heightInTiles ) return null;
		return data.cells[ty * data.widthInTiles + tx];
	}

	static inline function floorDiv(a:Int, b:Int):Int {
		return Std.int(Math.floor(a / b));
	}

	/**
	 * 坑格: 仅 terrain 7 (即死穴) 且 height==255 (sub_486633:66174 → -1020)。
	 * height 是无符号 u8; terrain 10 (落穴) 是传送机关格而非坑, 引擎按常地形读高度。
	 */
	public static function isPitCell(c:StageMapCell):Bool {
		return c != null && c.terrainType == 7 && c.height == 255;
	}

	/** 立面墙: height==255 → 4*255=1020 ≥ WALL 哨兵 (sub_486633 自然返回, 无 terrain 特判) */
	public static function isWallCell(c:StageMapCell):Bool {
		return c != null && !isPitCell(c) && c.height * 4 >= WALL;
	}

	// =====================================================================
	// sub_486633 移植: 地面高度查询 (像素域)
	// =====================================================================

	/**
	 * 世界像素坐标 → 该处地面高度像素 (相对舞台底面基准), 或 PIT/WALL 哨兵。
	 * 对应原版 sub_486633 经战斗包装 sub_446497 的调用约定。
	 */
	public function groundPx(xPx:Int, yPx:Int):Int {
		var col = floorDiv(xPx, TILE);
		var row = floorDiv(yPx, TILE);
		var c = cellAt(col, row);
		if( c == null ) {
			// 出图: 夹到边界格再查 (sub_486633 out-of-map 分支)
			var cw = data.widthInTiles, ch = data.heightInTiles;
			col = col < 0 ? 0 : (col >= cw ? cw - 1 : col);
			row = row < 0 ? 0 : (row >= ch ? ch - 1 : row);
			c = cellAt(col, row);
			if( c == null ) return WALL;
			return isPitCell(c) ? PIT : WALL;
		}
		return cellGroundPx(c, xPx);
	}

	inline function cellGroundPx(c:StageMapCell, xPx:Int):Int {
		if( isPitCell(c) ) return PIT;
		if( isWallCell(c) ) return WALL;
		var g = c.height * 4;
		var slope = c.slope;
		if( slope > 0 && slope <= 6 ) {
			var mx = xPx - floorDiv(xPx, TILE) * TILE; // x%8 (负数安全)
			var mul = slope <= 2 ? 1 : (slope <= 4 ? 2 : 4);
			g += ((slope & 1) == 1) ? Std.int(mul * mx / 2) : Std.int(mul * (TILE - mx) / 2);
		}
		return g;
	}

	/** 坡度系数 1..3 (1/2/4 抬升档), 用于台阶容差放宽判定 */
	public static function rampMul(code:Int):Int {
		if( code <= 0 ) return 0;
		return code <= 2 ? 1 : (code <= 4 ? 2 : 4);
	}

	/**
	 * 单格运行时属性重推导写回 (关卡脚本 Opcode 2 → sub_45612D 44929 → sub_488FA2 67345-67437)。
	 * rawTerrain >= 0 时整组重置再按 v0 同套推导覆盖 (terrain/伤害线/传送带 vx/摩擦/drawOmit/flags bit1-3);
	 * rawTerrain < 0 跳过整组; height/slope 仅在 != -1 时写入 (sub_489FA0/sub_489FC0 前置判断)。
	 * 格越界整体跳过 (sub_4816F5 返回 0)。Stage07 滚木可见相 (rawTerrain 0, height 6) 清刺抬地,
	 * 隐身相 (rawTerrain 14, height 0) 装回伤害线 5 (刺) 并落回 0 高。
	 */
	public function rewriteCell(col:Int, row:Int, rawTerrain:Int, height:Int, slope:Int):Void {
		var c = cellAt(col, row);
		if( c == null ) return;
		if( rawTerrain >= 0 ) {
			var terrain = rawTerrain;
			var dmgFloor = 0;
			var vx = 0;
			var drawOmit = 0;
			var slopeCat = 1;
			var flagsBit3 = 0;
			var fricA = 50;
			var fricB = 100;
			switch( rawTerrain ) {
				case 2 | 3 | 4 | 9 | 14 | 15:
					terrain = 0;
					dmgFloor = rawTerrain == 2 ? 1 : rawTerrain == 3 ? 2 : rawTerrain == 4 ? 3 : rawTerrain == 9 ? 4 : rawTerrain == 14 ? 5 : 6;
				case 7: terrain = 0; vx = -30;
				case 8: terrain = 0; vx = 30;
				case 11 | 12:
					terrain = 11; vx = (rawTerrain == 12) ? 30 : -30; drawOmit = 8; slopeCat = 2; flagsBit3 = 1;
				case 13: fricA = 90; fricB = 10;
				default:
			}
			c.terrainType = terrain;
			c.damageFloorId = dmgFloor;
			c.vx = vx;
			c.vy = 0;
			c.drawOmit = drawOmit;
			c.frictionA = fricA;
			c.frictionB = fricB;
			c.flags = (c.flags & ~0x0E) | (slopeCat << 1) | (flagsBit3 << 3);
		}
		if( height != -1 ) c.height = height;
		if( slope != -1 ) c.slope = slope;
		c.hazardType = StageData.deriveHazard(c.terrainType, c.vx, c.slope, c.damageFloorId);
		editVersion++;
	}

	// =====================================================================
	// 单元格属性查询 (传送带 / 摩擦 / 伤害线)
	// =====================================================================

	/** 所在格 (角色站立处); 无地图返回 null */
	public function cellOf(xPx:Int, yPx:Int):Null<StageMapCell> {
		return cellAt(floorDiv(xPx, TILE), floorDiv(yPx, TILE));
	}

	/** 原版 sub_40230C：地块 flags 驱动的角色影子可见性。 */
	public static inline function shadowVisibleForFlags(flags:Int, airborne:Bool, battleTick:Int, playerIdx:Int):Bool {
		var mode = (flags & 6) >> 1;
		if( mode != 1 && mode != 2 ) return false;
		if( !airborne && (flags & 8) == 0 ) return false;
		return mode != 2 || (battleTick & 1) == (playerIdx & 1);
	}

	public function shadowVisibleAt(xPx:Int, yPx:Int, airborne:Bool, battleTick:Int, playerIdx:Int):Bool {
		var c = cellOf(xPx, yPx);
		return c != null && shadowVisibleForFlags(c.flags, airborne, battleTick, playerIdx);
	}

	/**
	 * 地表/水面在舞台局部坐标系的投影 Y（像素）= anchorY + yPx - gy - cell.drawOmit。
	 * 供水面影子（-2 居中）与入水水花 FX（sub_4126CE L18023-18027）共用。
	 */
	public function surfaceWorldY(xPx:Int, yPx:Int, fallbackGroundPx:Int = 0):Int {
		var c = cellOf(xPx, yPx);
		var gy = groundPx(xPx, yPx);
		if( c != null && (c.flags & 1) != 0 && !isPitCell(c) && !isWallCell(c) ) {
			gy = c.height * 4;
		}
		if( gy == PIT || gy == WALL ) gy = fallbackGroundPx;
		var omit = c != null ? c.drawOmit : 0;
		return anchorY() + yPx - gy - omit;
	}

	/**
	 * 原版 sub_40230C L10118-10139 / sub_490D23 L71096-71106：
	 * 影子在舞台局部坐标系的投影 Y（像素）= surfaceWorldY(...) - 2。
	 * 使用地块自身的 cell.drawOmit，确保腾空时影子仍固定投射在水面上，不会随起跳下沉到水底。
	 */
	public function shadowWorldY(xPx:Int, yPx:Int, fallbackGroundPx:Int = 0):Int {
		return surfaceWorldY(xPx, yPx, fallbackGroundPx) - 2;
	}

	/**
	 * 传送带推力 (单位/tick)。冰坡 (terrain 13 + slope) 直接覆写为下坡推力
	 * (sub_4126CE 16777-16793: 坡 1/2→30, 3/4→60, 5/6→120; 奇数坡朝 +x 升 → 下坡取负)。
	 */
	public function pushVx(xPx:Int, yPx:Int):Int {
		var c = cellOf(xPx, yPx);
		if( c == null || isPitCell(c) || isWallCell(c) ) return 0;
		if( c.terrainType == 13 && c.slope > 0 && c.slope <= 6 ) {
			var v = c.slope <= 2 ? 30 : (c.slope <= 4 ? 60 : 120);
			return (c.slope & 1) == 1 ? -v : v;
		}
		return c.vx;
	}

	public function pushVy(xPx:Int, yPx:Int):Int {
		var c = cellOf(xPx, yPx);
		if( c == null || isPitCell(c) || isWallCell(c) ) return 0;
		return c.vy;
	}

	/** 是否处于下坡朝向 (斜坡 1/3/5 朝左下 facing<0, 斜坡 2/4/6 朝右下 facing>0; KD.exe.c L10733-10738) */
	public function isSlopeFacingDown(wx:Float, wy:Float, facing:Int):Bool {
		var col = Std.int(wx / 800);
		var row = Std.int(wy / 800);
		var c = cellAt(col, row);
		if( c == null || c.slope <= 0 || c.slope > 6 ) return false;
		var downDir = (c.slope & 1) == 1 ? -1 : 1;
		return (facing > 0 ? 1 : -1) == downDir;
	}

	/** 格摩擦 frictionA (落地动量保留率% / 起动加速系数, sub_4126CE 17862-17884): 50=普通 90=冰 */
	public function fricAAt(xPx:Int, yPx:Int):Int {
		var c = cellOf(xPx, yPx);
		return c != null ? c.frictionA : 50;
	}

	/** 格摩擦 frictionB (速度→位移注入率%, sub_4126CE 16850-16874): 100=即时 10=冰面渐进 */
	public function fricBAt(xPx:Int, yPx:Int):Int {
		var c = cellOf(xPx, yPx);
		return c != null ? c.frictionB : 100;
	}

	/** 伤害地面定义查询 */
	public function damageFloorAt(xPx:Int, yPx:Int):Null<DamageFloorEntry> {
		var c = cellOf(xPx, yPx);
		if( c == null || c.damageFloorId <= 0 || data == null ) return null;
		var idx = c.damageFloorId - 1;
		if( idx < data.damageFloors.length ) return data.damageFloors[idx];
		return null;
	}

	/** 格伤害线触发掩码；无伤害线为 0。 */
	public function sparkFlagsAt(tx:Int, ty:Int):Int {
		var c = cellAt(tx, ty);
		if( c == null || c.damageFloorId <= 0 || data == null ) return 0;
		var idx = c.damageFloorId - 1;
		if( idx < 0 || idx >= data.damageFloors.length ) return 0;
		return data.damageFloors[idx].flags;
	}

	/**
	 * 伤害线 flags&0xC 火花条带一次性消费 (sub_451A0A → sub_488A07 L67188-67253)。
	 * 从踩中格向左走到 (flags&0xC)==4 或 x=0，再向右清格，下一格 flags&8 则继续。
	 * 只清 damageFloorId，不改 terrain（5/6 是编辑器标签，引擎无消费）。
	 * 返回条带 [left, right) 与行号，供隐藏同排 type=1 物件。
	 */
	public function consumeSparkStrip(xPx:Int, yPx:Int):Null<{ left:Int, right:Int, ty:Int }> {
		var tx = floorDiv(xPx, TILE);
		var ty = floorDiv(yPx, TILE);
		if( (sparkFlagsAt(tx, ty) & 0xC) == 0 ) return null;
		var left = tx;
		while( left > 0 ) {
			if( (sparkFlagsAt(left, ty) & 0xC) == 4 ) break;
			left--;
		}
		var x = left;
		clearDamageFloor(x, ty);
		while( true ) {
			var nx = x + 1;
			if( (sparkFlagsAt(nx, ty) & 8) == 0 ) break;
			x = nx;
			clearDamageFloor(x, ty);
		}
		return { left: left, right: x + 1, ty: ty };
	}

	function clearDamageFloor(tx:Int, ty:Int) {
		var c = cellAt(tx, ty);
		if( c != null ) c.damageFloorId = 0;
	}
}
