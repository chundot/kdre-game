package kd.parsers;
import kd.parsers.Types;

/**
 * CharData.txt / SkinColor.txt / SpCharGraphic*.txt 解析
 * 对应 viewer/src/parsers/chardata.ts
 */
class CharData {

	/** CharData.txt → 角色定义表 */
	public static function parse(text:String):Array<CharacterDef> {
		var chars : Array<CharacterDef> = [];
		var inStart = false;
		for( raw in text.split("\n") ) {
			var line = StringTools.trim(raw);
			if( line == "" ) continue;
			if( StringTools.startsWith(line, "//") ) continue;
			if( line == "#START" ) { inStart = true; continue; }
			if( line == "#END" ) break;
			if( inStart ) {
				var parts = line.split(",").map(StringTools.trim).filter(s -> s.length > 0);
				if( parts.length >= 15 ) {
					var specials : Array<Int> = [];
					for( i in 15...parts.length ) {
						var n = Std.parseInt(parts[i]);
						if( n != null ) specials.push(n);
					}
					chars.push({
						name: parts[0],
						faceId: p(parts[1]), headId: p(parts[2]), skinId: p(parts[3]), typeId: p(parts[4]),
						hp: p(parts[5]), punch: p(parts[6]), kick: p(parts[7]), thw: p(parts[8]),
						weapon: p(parts[9]), wt: p(parts[10]), agl: p(parts[11]), jmp: p(parts[12]),
						// 列13(Rev)→+518 りばーす, 列14(Def)→+512 ぼうぎょ — 表头即语义。
						// 原版装载器把两列内存序写反 (列13→rec+31, 列14→rec+30, sub_47EBF0/sub_47EBD0),
						// 斗士初始化 +512←rec+30 / +518←rec+31 (L20893-20899);
						// Replay.bin 快照实锤: kunio +518=80(列13), +512=47(列14)。
						rev: p(parts[13]), def: p(parts[14]),
						specials: specials
					});
				}
			}
		}
		return chars;
	}

	/** SkinColor.txt → skinId → [(paletteIndex, r, g, b), ...] */
	public static function parseSkinColors(text:String):Map<Int, Array<SkinColorEntry>> {
		var map = new Map<Int, Array<SkinColorEntry>>();
		var inStart = false;
		for( raw in text.split("\n") ) {
			var line = StringTools.trim(raw);
			if( line == "" ) continue;
			if( StringTools.startsWith(line, "//") ) continue;
			if( line == "#START" ) { inStart = true; continue; }
			if( line == "#END" ) break;
			if( inStart ) {
				var parts = line.split(",").map(StringTools.trim).filter(s -> s.length > 0);
				if( parts.length >= 2 ) {
					var id = Std.parseInt(parts[0]);
					var count = Std.parseInt(parts[1]);
					if( id == null ) continue;
					var entries : Array<SkinColorEntry> = [];
					var idx = 2;
					for( c in 0...count ) {
						if( idx + 3 < parts.length ) {
							entries.push({
								index: Std.parseInt(parts[idx]),
								r: Std.parseInt(parts[idx + 1]),
								g: Std.parseInt(parts[idx + 2]),
								b: Std.parseInt(parts[idx + 3])
							});
							idx += 4;
						}
					}
					map.set(id, entries);
				}
			}
		}
		return map;
	}

	/** SpCharGraphic01/02.txt → Boss 动作重映射表 (actionId, frameId, 注释) */
	public static function parseSpCharGraphic(text:String):Array<ActionMapping> {
		var list : Array<ActionMapping> = [];
		var inStart = false;
		for( raw in text.split("\n") ) {
			var line = StringTools.trim(raw);
			if( line == "" ) continue;
			if( StringTools.startsWith(line, "#GRAPHICSTART") ) { inStart = true; continue; }
			if( StringTools.startsWith(line, "#GRAPHICEND") ) break;
			if( inStart ) {
				var ci = line.indexOf("//");
				var comment = ci >= 0 ? StringTools.trim(line.substr(ci + 2)) : "";
				var data = ci >= 0 ? line.substr(0, ci) : line;
				var parts = data.split(",").map(StringTools.trim).filter(s -> s.length > 0);
				if( parts.length >= 2 ) {
					var a = Std.parseInt(parts[0]);
					var f = Std.parseInt(parts[1]);
					if( a != null && f != null ) {
						list.push({ actionId: a, frameId: f, name: comment == "" ? 'Action $a' : comment });
					}
				}
			}
		}
		return list;
	}

	static inline function p(s:String):Int {
		var n = Std.parseInt(s);
		return n == null ? 0 : n;
	}
}