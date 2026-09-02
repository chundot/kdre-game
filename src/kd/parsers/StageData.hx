package kd.parsers;
import kd.parsers.Types;

/**
 * 关卡地图与机关解析 (对应 viewer/src/parsers/stagedata.ts)
 * - StageXX.dat: v0(3B/格)/v1(11B)/v2(13B) + v2 49B 伤害线表
 * - StageXX_Obj.txt: #INIT/#PUT/#MOVE 机关动画脚本
 * - StageXX_data.txt: 名称与说明
 */
class StageData {

	// ---------- 官方地面/地形分类 ----------
	public static final TERRAIN:Map<Int, String> = [
		0 => "床 (Normal Floor)", 1 => "マット (Ring Mat)", 5 => "地雷後左 (Mine L)",
		6 => "地雷後右 (Mine R)", 7 => "即死穴 (Death Pit)", 8 => "右传送带 (Conveyor R)",
		10 => "穴 (Pit Trap)", 11 => "水 (Water)", 12 => "右高压电网 (Electric R)",
		13 => "氷の床 (Ice)", 16 => "壁 (Wall)", 255 => "边界落穴 (OOB)"
	];

	public static final SLOPES:Map<Int, String> = [
		0 => "- (平地)", 1 => "/ (1:1)", 2 => "\\ (1:1)", 3 => "/x2 (1:2)", 4 => "\\x2 (1:2)",
		5 => "/x4 (1:4)", 6 => "\\x4 (1:4)"
	];

	public static final DAMAGE_TYPES:Map<Int, String> = [
		0 => "変化なし", 1 => "通常ダメージ", 2 => "電撃(攻撃有)", 3 => "電撃(攻撃無)",
		4 => "氷(攻撃有)", 5 => "氷(攻撃無)", 6 => "炎(攻撃有)", 7 => "炎(攻撃無)",
		8 => "波動(攻撃有)", 9 => "波動(攻撃無)", 10 => "竜巻"
	];

	/** v0/v1 地图自动挂载的 6 条默认伤害线 (sub_482427:64147-64291; 实测与 Stage09-13 v2 内嵌表逐字节一致) */
	public static final DEFAULT_V0_DAMAGE_FLOORS:Array<DamageFloorEntry> = [
		{ id:1, damageType:2, seType:0, seNo:19, damageBase:14, damageLvFactor:0, damageLvDivisor:1, flags:2, modes:[21,0,11,11,0,11], maxVx:0,   maxVy:0,   vx:300, vy:0,   vh:-550, gx:0, gy:0, gh:30 },
		{ id:2, damageType:1, seType:0, seNo:14, damageBase:40, damageLvFactor:0, damageLvDivisor:1, flags:5, modes:[42,0,11,11,0,11], maxVx:300, maxVy:0,   vx:100, vy:0,   vh:-500, gx:0, gy:0, gh:30 },
		{ id:3, damageType:1, seType:0, seNo:14, damageBase:40, damageLvFactor:0, damageLvDivisor:1, flags:9, modes:[42,0,11,11,0,11], maxVx:300, maxVy:0,   vx:100, vy:0,   vh:-500, gx:0, gy:0, gh:30 },
		{ id:4, damageType:1, seType:0, seNo:19, damageBase:9,  damageLvFactor:0, damageLvDivisor:1, flags:3, modes:[21,0,11,11,0,11], maxVx:0,   maxVy:0,   vx:400, vy:0,   vh:-700, gx:0, gy:0, gh:30 },
		{ id:5, damageType:1, seType:0, seNo:19, damageBase:9,  damageLvFactor:0, damageLvDivisor:1, flags:3, modes:[0,11,11,11,0,11], maxVx:0,   maxVy:0,   vx:0,   vy:100, vh:-500, gx:0, gy:0, gh:30 },
		{ id:6, damageType:1, seType:0, seNo:19, damageBase:9,  damageLvFactor:0, damageLvDivisor:1, flags:3, modes:[21,0,11,11,0,11], maxVx:0,   maxVy:0,   vx:200, vy:0,   vh:-500, gx:0, gy:0, gh:30 }
	];

	/** StageXX.dat 碰撞/地形网格 */
	public static function parseMap(b:haxe.io.Bytes):StageMapData {
		var ver = 0;
		var headerByte13 = 0;
		var widthInTiles = 0;
		var heightInTiles = 0;
		var offset = 0;

		if( b.length >= 16 && b.get(0) == 0x4b && b.get(1) == 0x44 ) {
			ver = b.getUInt16(11);
			headerByte13 = b.get(13);
			widthInTiles = b.get(14);
			heightInTiles = b.get(15);
			offset = 16;
		} else {
			ver = 0;
			widthInTiles = b.get(0);
			heightInTiles = b.get(1);
			offset = 2;
		}

		var cellSize = ver >= 2 ? 13 : ver == 1 ? 11 : 3;
		var cells : Array<StageMapCell> = [];

		for( cy in 0...heightInTiles ) {
			for( cx in 0...widthInTiles ) {
				if( offset + cellSize > b.length ) break;
				var rawTerrainType = b.get(offset);
				// height 为无符号 u8 (sub_481F98 按无符号使用): 255 = 墙哨兵 (4*255=1020=WALL),
				// terrain 7 且 255 才是即死坑 (sub_486633:66174)。有符号化会把墙全变坑。
				var height : Int = b.get(offset + 1);
				var slope = b.get(offset + 2);

				var drawOmit = 0;
				var terrainType = rawTerrainType;
				var vx = 0;
				var vy = 0;
				var flags = 0;
				var frictionA = 50;
				var frictionB = 100;
				var damageFloorId = 0;

				if( ver >= 1 ) {
					var vvx : Int = Le.i16(b, offset + 3);
					var vvy : Int = Le.i16(b, offset + 5);
					vx = vvx; vy = vvy;
					drawOmit = b.get(offset + 7);
					flags = b.get(offset + 8);
					frictionA = b.get(offset + 9);
					frictionB = b.get(offset + 10);
				} else {
					// v0 运行时推导 (sub_481F98:63977-64078)
				}
				// 伤害线推导对 v0/v1 都生效 (version<2, sub_481B9F:63957 分派 sub_482427 前置)
				if( ver < 2 ) {
					flags = (rawTerrainType == 11 || rawTerrainType == 12) ? 12 : 2;
					switch( rawTerrainType ) {
						case 7: vx = -30; terrainType = 0;
						case 8: vx = 30;  terrainType = 0;
						case 11: drawOmit = 8; vx = -30; terrainType = 11;
						case 12: drawOmit = 8; vx = 30;  terrainType = 11;
						case 13: frictionA = 90; frictionB = 10;
						case 2: damageFloorId = 1; terrainType = 0;
						case 3: damageFloorId = 2; terrainType = 0;
						case 4: damageFloorId = 3; terrainType = 0;
						case 9: damageFloorId = 4; terrainType = 0;
						case 14: damageFloorId = 5; terrainType = 0;
						case 15: damageFloorId = 6; terrainType = 0;
						default:
					}
				}

				if( ver >= 2 ) {
					damageFloorId = b.getUInt16(offset + 11);
				}

				// UI 危险分类标签 (与 viewer 一致)
				var hazardType = 0;
				if( damageFloorId == 1 || terrainType == 11 || terrainType == 12 ) hazardType = 2;
				else if( vx != 0 || slope > 0 ) hazardType = 1;
				else if( terrainType == 13 || damageFloorId == 4 || damageFloorId == 5 ) hazardType = 3;
				else if( damageFloorId == 6 || damageFloorId == 7 ) hazardType = 4;
				else if( terrainType == 10 || damageFloorId == 10 ) hazardType = 5;
				else if( terrainType == 255 || terrainType == 7 ) hazardType = 6;
				else if( terrainType == 16 || terrainType == 1 ) hazardType = 7;
				else if( terrainType > 0 || damageFloorId > 0 ) hazardType = 8;

				cells.push({
					x: cx, y: cy, height: height, terrainType: terrainType, drawOmit: drawOmit,
					vx: vx, vy: vy, slope: slope, flags: flags,
					frictionA: frictionA, frictionB: frictionB,
					damageFloorId: damageFloorId, hazardType: hazardType
				});

				offset += cellSize;
			}
		}

		var damageFloors : Array<DamageFloorEntry> = [];
		if( ver >= 2 && offset + 2 <= b.length ) {
			var lineCount : Int = b.getUInt16(offset);
			offset += 2;
			for( i in 0...lineCount ) {
				if( offset + 49 > b.length ) break;
				damageFloors.push({
					id: i + 1,
					damageType: b.get(offset),
					seType: b.get(offset + 1),
					seNo: b.getUInt16(offset + 2),
					damageBase: Le.i16(b, offset + 4),
					damageLvFactor: Le.i16(b, offset + 6),
					damageLvDivisor: Le.i16(b, offset + 8),
					flags: b.get(offset + 10),
					modes: [b.get(offset + 19), b.get(offset + 20), b.get(offset + 21),
					        b.get(offset + 22), b.get(offset + 23), b.get(offset + 24)],
					maxVx: Le.i32(b, offset + 11),
					maxVy: Le.i32(b, offset + 15),
					vx: Le.i32(b, offset + 25),
					vy: Le.i32(b, offset + 29),
					vh: Le.i32(b, offset + 33),
					gx: Le.i32(b, offset + 37),
					gy: Le.i32(b, offset + 41),
					gh: Le.i32(b, offset + 45)
				});
				offset += 49;
			}
		}

		return {
			version: ver, headerByte13: headerByte13,
			widthInTiles: widthInTiles, heightInTiles: heightInTiles,
			cells: cells,
			damageFloors: damageFloors.length > 0 ? damageFloors : DEFAULT_V0_DAMAGE_FLOORS
		};
	}

	/** StageXX_Obj.txt → 机关物件与动画 */
	public static function parseObj(text:String):StageObjData {
		var result : StageObjData = {
			startPos: 0, bmpPath: null,
			patterns: [], instances: [], anims: new Map()
		};
		var currentSection = "";
		var currentAnimName = "";
		var currentAnimFrames : Array<StageObjAnimFrame> = [];

		var flush = function() {
			if( currentAnimName != "" && currentAnimFrames.length > 0 ) {
				result.anims.set(currentAnimName, currentAnimFrames);
			}
			currentAnimName = "";
			currentAnimFrames = [];
		};

		for( raw in (text == null ? "" : text).split("\n") ) {
			var line = StringTools.trim(raw);
			if( line == "" ) continue;
			if( StringTools.startsWith(line, "//") ) continue;

			if( line == "#INITEND" || line == "#PUTEND" || line == "#MOVEEND" || line == "#ETCDATAEND" ) {
				if( line == "#MOVEEND" ) flush();
				currentSection = "";
				continue;
			}
			if( line == "#INIT" ) { currentSection = "INIT"; continue; }
			if( line == "#PUT" ) { currentSection = "PUT"; continue; }
			if( line == "#MOVE" ) { currentSection = "MOVE"; continue; }
			if( line == "#ETCDATA" ) { currentSection = "ETCDATA"; continue; }

			var parts = line.split(",").map(StringTools.trim);
			var clean = [for( s in parts ) if( s.length > 0 ) s];

			switch( currentSection ) {
				case "INIT":
					if( clean.length == 0 ) continue;
					switch( clean[0] ) {
						case "StartPos": result.startPos = Std.parseInt(clean[1]) ?? 0;
						case "LoadBmp": if( clean.length > 1 ) result.bmpPath = clean[1];
						case "EntryPat":
							if( clean.length >= 6 ) {
								result.patterns.push({
									id: result.patterns.length,
									srcX: Std.parseInt(clean[1]) ?? 0,
									srcY: Std.parseInt(clean[2]) ?? 0,
									width: Std.parseInt(clean[3]) ?? 0,
									height: Std.parseInt(clean[4]) ?? 0,
									numPatterns: Std.parseInt(clean[6]) ?? 1
								});
							}
						default:
					}
				case "PUT":
					if( clean.length >= 5 ) {
						result.instances.push({
							type: Std.parseInt(clean[0]) ?? 0,
							x: Std.parseInt(clean[1]) ?? 0,
							y: Std.parseInt(clean[2]) ?? 0,
							z: Std.parseInt(clean[3]) ?? 0,
							animName: StringTools.replace(clean[4], "*", ""),
							extra: clean.slice(5).map(s -> Std.parseInt(s) ?? 0)
						});
					}
				case "MOVE":
					if( StringTools.startsWith(line, "*") ) {
						flush();
						currentAnimName = StringTools.replace(clean[0], "*", "");
						if( clean.length >= 4 ) {
							currentAnimFrames.push({
								count: Std.parseInt(clean[1]) ?? 1,
								patIndex: Std.parseInt(clean[2]) ?? 0,
								durationTicks: Std.parseInt(clean[3]) ?? 1
							});
						}
					} else if( line == "255" ) {
						// 序列终止
					} else if( clean.length >= 3 ) {
						currentAnimFrames.push({
							count: Std.parseInt(clean[0]) ?? 1,
							patIndex: Std.parseInt(clean[1]) ?? 0,
							durationTicks: Std.parseInt(clean[2]) ?? 1
						});
					}
				default:
			}
		}
		flush();
		return result;
	}

	/** StageXX_data.txt → 名称与解说 */
	public static function parseInfo(id:Int, text:String):StageDataInfo {
		var name = 'Stage ${StringTools.lpad(Std.string(id), "0", 2)}';
		var help = "";
		for( raw in (text == null ? "" : text).split("\n") ) {
			var line = StringTools.trim(raw);
			if( line == "" ) continue;
			if( StringTools.startsWith(line, "//") ) continue;
			if( StringTools.startsWith(line, "#NAME") ) {
				name = StringTools.trim(line.substr(5));
			} else if( StringTools.startsWith(line, "#HELP") ) {
				help = StringTools.trim(line.substr(5));
				help = StringTools.replace(help, "\\n", "\n");
				help = ~/\$[0-9]+/g.replace(help, "");
			}
		}
		return { id: id, name: name, help: help };
	}
}
