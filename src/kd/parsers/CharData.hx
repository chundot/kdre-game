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
						// 列位订正 (sub_45B346 L47106-47107): 表头写作 Rev 的列13 实际是ぼうぎょ(+512 防御),
						// 写作 Def 的列14 实际是りばーす(+518, 档案值 = 8×列/10)
						rev: p(parts[14]), def: p(parts[13]),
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