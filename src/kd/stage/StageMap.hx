package kd.stage;

import kd.parsers.StageData;
import kd.parsers.Types;

/**
 * StageMap — 关卡地形物理 (KD.exe sub_486633 / sub_486724 / sub_481F98)。
 * 高度等级: 1 级 = 4px; 地面世界坐标 GroundY = 176 - h*8 + ty*8 - 4*height
 * 坡度: 角色横向偏移 x%8 后按 6 种坡度线性抬升。
 * -1 高度 = 不可通行立面。
 */
class StageMap {

	public var data:StageMapData;
	public var stageW:Int;   // 背景宽 (px)
	public var viewW = 496;

	static inline var TILE = 8;
	static inline var H_UNIT = 4; // 1 高度等级 = 4px
	static inline var BASE_Y = 176.0;

	public function new(d:StageMapData, stageW:Int) {
		this.data = d;
		this.stageW = stageW;
	}

	public inline function cellAt(tx:Int, ty:Int):Null<StageMapCell> {
		if( tx < 0 || tx >= data.widthInTiles || ty < 0 || ty >= data.heightInTiles ) return null;
		return data.cells[ty * data.widthInTiles + tx];
	}

	/** 地表 Y 像素 (无坡度的脚底基准) */
	public function groundYAt(ty:Int):Float {
		return BASE_Y - data.heightInTiles * TILE + ty * TILE;
	}

	/** 由世界 X 找所在列的地表 Y (含坡度修正, sub_486724) — 以基准面 176 为参考层 */
	public function groundY(x:Float):Float {
		return groundYNear(x, BASE_Y);
	}

	/**
	 * 距 yRef 最近的可行走地板 Y (2.5D 核心):
	 * - 优先返回 yRef 上方 ≤8px 的台阶 (自动踏上);
	 * - 否则返回 yRef 下方最近的一层 (当前层或下落目标);
	 * - 该列无地板 (落穴/全墙) 返回 1e9。
	 * 高处行 (如 col30 rows0-1) 是悬空平台, 站在主地面时不会被当作脚下地板。
	 */
	public function groundYNear(x:Float, yRef:Float):Float {
		var c = floorCellNear(x, yRef);
		if( c == null ) return 1e9;
		return groundYAt(c.y) - c.height * H_UNIT + slopeRise(c.slope, x);
	}

	/** groundYNear 对应的地形格 (传送带/摩擦/伤害线查询用) */
	public function floorCellNear(x:Float, yRef:Float):Null<StageMapCell> {
		var tx = Std.int(x / TILE);
		if( tx < 0 || tx >= data.widthInTiles ) return null;
		var below:Null<StageMapCell> = null, belowY = 1e9;
		var above:Null<StageMapCell> = null, aboveY = -1e9;
		for( ty in 0...data.heightInTiles ) {
			var c = cellAt(tx, ty);
			if( c == null || c.height < 0 || c.terrainType == 7 || c.terrainType == 255 ) continue;
			var g = groundYAt(ty) - c.height * H_UNIT + slopeRise(c.slope, x);
			if( g >= yRef ) {
				if( g < belowY ) { belowY = g; below = c; }
			} else if( g > aboveY ) {
				aboveY = g;
				above = c;
			}
		}
		if( above != null && yRef - aboveY <= 8 ) return above;
		return below;
	}

	/** 该列在 limitY (越小越高) 之上是否还有地板 (行走阻挡判定用) */
	public function hasFloorAbove(x:Float, limitY:Float):Bool {
		var tx = Std.int(x / TILE);
		if( tx < 0 || tx >= data.widthInTiles ) return false;
		for( ty in 0...data.heightInTiles ) {
			var c = cellAt(tx, ty);
			if( c == null || c.height < 0 || c.terrainType == 7 || c.terrainType == 255 ) continue;
			if( groundYAt(ty) - c.height * H_UNIT + slopeRise(c.slope, x) < limitY ) return true;
		}
		return false;
	}

	/** 坡度线性抬升: 6 种代码 (1:1, 1:2, 1:4 左右双向) */
	public function slopeRise(slope:Int, x:Float):Float {
		if( slope == 0 ) return 0;
		var phase = x % TILE;
		switch( slope ) {
			case 1: return phase / 2;            // / 1:1 (左低右高)
			case 2: return (TILE - phase) / 2;   // \ 1:1 (左高右低)
			case 3: return phase / 4;            // / x2
			case 4: return (TILE - phase) / 4;   // \ x2
			case 5: return phase / 8;            // / x4
			case 6: return (TILE - phase) / 8;   // \ x4
			default: return 0;
		}
	}

	/** 单元格属性查询 (伤害线/传送带/摩擦) — 站立面参考基准层 */
	public function cellProps(x:Float):Null<StageMapCell> {
		return floorCellNear(x, BASE_Y);
	}

	/** 碰撞: 世界 x 处是否被立面阻挡 (height<0 或壁) */
	public function blocked(x:Float, y:Float):Bool {
		var tx = Std.int(x / TILE);
		for( ty in 0...data.heightInTiles ) {
			var c = cellAt(tx, ty);
			if( c == null ) continue;
			if( c.height < 0 ) {
				var cy = groundYAt(ty);
				if( y >= cy - 32 && y <= cy + 24 ) return true;
			}
		}
		// 场景左右边界
		if( x < 0 || x > stageW ) return true;
		return false;
	}

	/** 伤害线: 返回所在格关联的伤害线定义 (含 v0 默认线) */
	public function damageFloorAt(x:Float, y:Float):Null<DamageFloorEntry> {
		var tx = Std.int(x / TILE);
		var ty = Std.int((BASE_Y - y) / TILE); // 世界 y → 行
		var c = cellAt(tx, ty);
		if( c == null || c.damageFloorId <= 0 ) return null;
		var idx = c.damageFloorId - 1;
		if( idx < data.damageFloors.length ) return data.damageFloors[idx];
		return null;
	}

	/** 传送带推力 */
	public function conveyorVx(x:Float):Float {
		var c = cellProps(x);
		return c == null ? 0 : c.vx * 0.1;
	}
}