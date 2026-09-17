package kd.parsers;

/** Data/CheerGirlData.txt 一条 #DEF 记录 (C 84 字节行: +0 名字/+16 脸 / +18..27 STATUS 十项 /
 *  +28..30 SP_MOVE 三格 / +31..36 ETC_SKILL {type,detail}×3 / #MES 台词 / #HELP 说明 / #BIRI 垫底标签)。 */
typedef CheerGirlDef = {
	name:String,
	face:Int,
	status:Array<Int>,             // 10 项: [HP, punch, kick, thw, weapon, wt, agl, jmp, rev, def]
	spMoves:Array<Int>,            // ≤3, 0=空
	skills:Array<{ t:Int, v:Int }>,// ≤3 {种类, 0=增益/1=减益}
	mes:Map<Int, String>,
	help:Map<Int, String>,
	biri:String                    // #BIRI 垫底演出标签 (默认 *Biri)
}

/**
 * CheerGirlData.txt 解析 (かちぬき应援ガール数值注入表)。
 * C 侧: sub_43EE02 逐项读 +18..27 并按特技 2 + 上轮名次修正; sub_475090 读 +28..30 授技;
 * sub_43ED9E 查 +31..36 特技对 (1=得分倍率 / 2=名次修正 / 3=轮间回復±32)。
 */
class CheerGirlData {

	public static function parse(text:String):Array<CheerGirlDef> {
		var girls:Array<CheerGirlDef> = [];
		var cur:CheerGirlDef = null;
		for( raw in text.split("\n") ) {
			var line = StringTools.trim(raw);
			if( line == "" ) continue;
			if( StringTools.startsWith(line, "//") ) continue;
			if( line == "#DEF" ) {
				cur = { name: "", face: 0, status: [0,0,0,0,0,0,0,0,0,0], spMoves: [],
					skills: [], mes: new Map(), help: new Map(), biri: "*Biri" };
				continue;
			}
			if( line == "#DEFEND" ) { if( cur != null ) girls.push(cur); cur = null; continue; }
			if( line == "#END" ) break;
			if( cur == null ) continue;
			var parts = line.split(",").map(StringTools.trim);
			var tok = [for( p in parts ) if( p.length > 0 ) p];
			if( tok.length == 0 ) continue;
			// "#BASIC まみ, 1," 与 "#BASIC, ももぞの, 0," 两种写法并存
			var head = tok[0];
			var isBasic = head == "#BASIC" || StringTools.startsWith(head, "#BASIC ") || StringTools.startsWith(head, "#BASIC　");
			if( isBasic ) {
				var nameTok = 1;
				var sp = head.length > 6 ? StringTools.trim(head.substr(6)) : "";
				if( sp.length > 0 ) cur.name = sp;
				else { cur.name = tok.length > 1 ? tok[1] : ""; nameTok = 2; }
				if( tok.length > nameTok ) cur.face = Std.parseInt(tok[nameTok]) ?? 0;
				continue;
			}
			switch( head ) {
				case "#STATUS":
					for( i in 0...10 ) if( i + 1 < tok.length ) cur.status[i] = Std.parseInt(tok[i + 1]) ?? 0;
				case "#SP_MOVE":
					for( i in 1...tok.length ) {
						var m = Std.parseInt(tok[i]);
						if( m != null && m > 0 && cur.spMoves.length < 3 ) cur.spMoves.push(m);
					}
				case "#ETC_SKILL":
					var i = 1;
					while( i + 1 < tok.length && cur.skills.length < 3 ) {
						var t = Std.parseInt(tok[i]), v = Std.parseInt(tok[i + 1]);
						if( t != null && t > 0 ) cur.skills.push({ t: t, v: v ?? 0 });
						i += 2;
					}
				case "#MES":
					if( tok.length > 2 ) {
						var id = Std.parseInt(tok[1]);
						if( id != null ) cur.mes.set(id, tok[2]);
					}
				case "#HELP":
					if( tok.length > 2 ) {
						var id = Std.parseInt(tok[1]);
						if( id != null ) cur.help.set(id, tok[2]);
					}
				case "#BIRI":
					if( tok.length > 1 ) cur.biri = tok[1];
				default:
			}
		}
		if( cur != null ) girls.push(cur);
		return girls;
	}
}
