package kd.parsers;

/**
 * kk_team.txt → 勝抜き预设队表 (C sub_46D747 L54382-54507)。
 * 行格式: `<色>, <啦啦队名>, <队名>, <成员1..6>` — 每行至多 9 token;
 * - 色列 atoi-1 → palette (>=palCount 或 0 → -1 = 手动设); 啦啦队名查 CheerGirlData 表 → 索引/-1;
 * - 成员名查 CharData 名表 (lstrcmpiA 大小写不敏感), 未匹配 → -1 (空槽, C 侧变为手动可设);
 * - 分词器同 pair.txt (`,` 分段、空白终结、`/` 注释、`#START/#END` 块; #END 后行忽略)。
 */
typedef KkTeamRow = {
	var palette:Int;           // +238: 色列-1 (0/越界 → -1)
	var cheer:Int;             // +236: CheerGirlData 索引 (-1 = 无)
	var name:String;           // +172 队名
	var members:Array<Int>;    // ≤6 CharData 索引, -1 = 空槽
}

class KkTeamFile {

	public static function parse(text:String, chars:Array<Types.CharacterDef>, cheerNames:Array<String>, palCount:Int):Array<KkTeamRow> {
		var rows:Array<KkTeamRow> = [];
		if( text == null ) return rows;
		var inStart = false;
		for( raw in text.split("\n") ) {
			var line = raw;
			var sl = line.indexOf("/");
			if( sl >= 0 ) line = line.substr(0, sl);
			var toks:Array<String> = [];
			for( seg in line.split(",") ) {
				seg = StringTools.trim(seg);
				if( seg == "" ) continue;
				for( tk in ~/\s+/.split(seg) ) if( tk.length > 0 ) toks.push(tk);
			}
			if( toks.length == 0 ) continue;
			var head = toks[0].toLowerCase();
			if( head == "#start" ) { inStart = true; continue; }
			if( head == "#end" ) break;   // C: #END 后行忽略 (两行扫一遍)
			if( !inStart ) continue;
			// 至多 9 token = 色+啦啦队+队名+6成员 (第 10 token 起整行剩余被 skipLine)
			var n = Std.int(Math.min(toks.length, 9));
			var c = Std.parseInt(toks[0]);
			var pal = c == null ? -1 : c - 1;
			if( pal >= palCount ) pal = -1;   // C: >=word_4B99E4 → -1
			var cheer = -1;
			if( n > 1 ) {
				var low = toks[1].toLowerCase();
				for( i in 0...cheerNames.length )
					if( cheerNames[i].toLowerCase() == low ) { cheer = i; break; }
			}
			var members:Array<Int> = [];
			for( k in 3...n ) {
				var low = toks[k].toLowerCase();
				var id = -1;
				for( i in 0...chars.length )
					if( chars[i].name.toLowerCase() == low ) { id = i; break; }
				members.push(id);
			}
			rows.push({ palette: pal, cheer: cheer, name: n > 2 ? toks[2].substr(0, 32) : "", members: members });
		}
		return rows;
	}
}
