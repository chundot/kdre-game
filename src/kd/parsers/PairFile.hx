package kd.parsers;

/**
 * pair.txt → 故事模式 CPU 编成 (C sub_4631F8 L50152-50429)。
 * 行格式: `<色>, <名1>, <名2>, <名3替补>[, 随机池名...]`
 * - 第 1 列 = チームカラー (0 = 随机); 名槽 0/1 上的 "？？？？？" = 通配符
 *   (从本行槽 3..10 中随机取合法成员); ＊＊＊＊＊ 等未匹配名 = -1 空槽。
 * - tokenizer: `,` 分段、空白终结 token、`/` 起注释至行尾、`#START`/`#END` 块
 *   (C sub_482D44 逐字节分词, 每行至多 12 token = 色 + 11 名槽)。
 * - 名匹配 = CharData 名表 case-insensitive (lstrcmpiA)。
 */
typedef PairRow = {
	var color:Int;
	/** 槽 0..10: >=0 = CharData 索引 / -1 = 空(未匹配) / -2 = 通配符 (仅槽 0/1 可产生) */
	var slots:Array<Int>;
}

class PairFile {

	public static inline var WILDCARD = "？？？？？";

	/** chars = CharData 名表 (C dword_4B92E0); text==null/缺 #END → [] (C 解析失败→全随机) */
	public static function parse(text:String, chars:Array<Types.CharacterDef>):Array<PairRow> {
		var rows:Array<PairRow> = [];
		if( text == null ) return rows;
		var inStart = false, sawEnd = false;
		for( raw in text.split("\n") ) {
			var line = raw;
			var sl = line.indexOf("/");
			if( sl >= 0 ) line = line.substr(0, sl);
			// ',' 分段后段内空白再分 (C: 空格/tab 终结 token, ',' 收 token)
			var toks:Array<String> = [];
			for( seg in line.split(",") ) {
				seg = StringTools.trim(seg);
				if( seg == "" ) continue;
				for( tk in ~/\s+/.split(seg) ) if( tk.length > 0 ) toks.push(tk);
			}
			if( toks.length == 0 ) continue;
			var head = toks[0].toLowerCase();
			if( head == "#start" ) { inStart = true; continue; }
			if( head == "#end" ) { sawEnd = inStart; break; }
			if( !inStart ) continue;
			var color = Std.parseInt(toks[0]);
			var slots = [for( i in 0...11 ) -1];
			var n = Std.int(Math.min(toks.length, 12));
			for( k in 1...n ) {
				var tk = toks[k];
				var slot = -1;
				if( tk == WILDCARD && k <= 2 ) slot = -2;   // 通配仅名槽 0/1 (C v25<3)
				else {
					var low = tk.toLowerCase();
					for( i in 0...chars.length )
						if( chars[i].name.toLowerCase() == low ) { slot = i; break; }
				}
				slots[k - 1] = slot;
			}
			rows.push({ color: color == null ? 0 : color, slots: slots });
		}
		// C: EOF 前未见 #END → return 0 (整块作废走全随机)
		return sawEnd ? rows : [];
	}
}
