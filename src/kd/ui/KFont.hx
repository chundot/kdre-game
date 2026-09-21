package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.parsers.Bmp;
import kd.res.Kd;

/**
 * KFont — 原版 8x8 像素字体渲染器 (复刻 KD.exe sub_47B91A)。
 * - 字形: Graphic/Font00.bmp (128x120, 16 列 8x8);
 * - 映射: KD.exe .data byte_4B4158 (VA 0x4B4158) 246 项, 表位置 = 字形索引;
 *   含 ASCII 二字对 (->, VS, 1>..8> 等) 特殊字形;
 * - 浊音/半浊音: byte_4B443C/4B4624 映射为清音字形 + 上方 8px 叠加 ゛(120,56)/゜(0,64);
 * - 全角每字 8px, 行高 16px, "\n" 换行; 对齐: 0 左 / 2 半居中 / 4 居中 (原 a4 位标志);
 *   阴影: a4&1 → 右移 1px 再画一遍。
 */
class KFont {

	public static var sheet:h2d.Tile = null;
	/** 半宽 ASCII 字体 (原版 dword_4B9218 = Graphic/Font01.bmp, 256×24 = 32 列×3 行 8x8, 索引 c-32; sub_47B7ED) */
	public static var halfSheet:h2d.Tile = null;

	static var one:Map<String, Int> = new Map();
	static var two:Map<String, Int> = new Map();
	static var dak:Map<String, String> = new Map();
	static var han:Map<String, String> = new Map();
	static var loading = false;
	static var loaded = false;
	static var waiters:Array<Void->Void> = [];
	static var glyphTiles:Map<Int, h2d.Tile> = new Map();

	// 246 项字形表: Unicode 字符码 → Font00.bmp 字形索引 (表位置即索引)。
	// 提取自 KD.exe .data byte_4B4158 (VA 0x4B4158), Shift-JIS 码已转 Unicode。
	public static final GLYPHS:Array<Int> = [
		0x3000,0xFF21,0xFF22,0xFF23,0xFF24,0xFF25,0xFF26,0xFF27,0xFF28,0xFF29,0xFF2A,0xFF2B,
		0xFF2C,0xFF2D,0xFF2E,0xFF2F,0xFF30,0xFF31,0xFF32,0xFF33,0xFF34,0xFF35,0xFF36,0xFF37,
		0xFF38,0xFF39,0xFF3A,0xFF41,0xFF42,0xFF43,0xFF44,0xFF45,0xFF46,0xFF47,0xFF48,0xFF49,
		0xFF4A,0xFF4B,0xFF4C,0xFF4D,0xFF4E,0xFF4F,0xFF50,0xFF51,0xFF52,0xFF53,0xFF54,0xFF55,
		0xFF56,0xFF57,0xFF58,0xFF59,0xFF5A,0,0,0x4EBA,0x300E,0x300F,0x3092,0x3063,
		0x3083,0x3085,0x3087,0xFF10,0xFF11,0xFF12,0xFF13,0xFF14,0xFF15,0xFF16,0xFF17,0xFF18,
		0xFF19,0x3042,0x3044,0x3046,0x3048,0x304A,0x304B,0x304D,0x304F,0x3051,0x3053,0x3055,
		0x3057,0x3059,0x305B,0x305D,0x305F,0x3061,0x3064,0x3066,0x3068,0x306A,0x306B,0x306C,
		0x306D,0x306E,0x306F,0x3072,0x3075,0x3078,0x307B,0x307E,0x307F,0x3080,0x3081,0x3082,
		0x3084,0x3086,0x3088,0x3089,0x308A,0x308B,0x308C,0x308D,0x308F,0x3092,0x3093,0x30A3,
		0x300C,0x30A7,0x30A9,0x30C3,0x30E3,0x30E5,0x30E7,0x309B,0x309C,0x30FC,0x2026,0xFF01,
		0xFF1F,0xFF05,0xFF0F,0xFF1A,0x300D,0x30A2,0x30A4,0x30A6,0x30A8,0x30AA,0x30AB,0x30AD,
		0x30AF,0x30B1,0x30B3,0x30B5,0x30B7,0x30B9,0x30BB,0x30BD,0x30BF,0x30C1,0x30C4,0x30C6,
		0x30C8,0x30CA,0x30CB,0x30CC,0x30CD,0x30CE,0x30CF,0x30D2,0x30D5,0x30D8,0x30DB,0x30DE,
		0x30DF,0x30E0,0x30E1,0x30E2,0x30E4,0x30E6,0x30E8,0x30E9,0x30EA,0x30EB,0x30EC,0x30ED,
		0x30EF,0x30F2,0x30F3,0,0,0,0x3041,0x3043,0x3045,0x3047,0x3049,0x201D,
		0x3001,0x3002,0x30FB,0,0xFF08,0xFF09,0,0x2191,0x2193,0,0,0,
		0,0,0,0,0,0x30A1,0x30A5,0x8A95,0x751F,0x65E5,0x6708,0x578B,
		0x5EA7,0x52DD,0x6557,0x8CA0,0,0,0,0,0xFF06,0x4F4D,0,0xFF0B,
		0x70B9,0x301C,0x5341,0,0,0,0,0,0,0,0,0,
		0,0,0,0,0,0,
	];

	// ASCII 二字对 → 字形索引 (同表, 2 字节 ASCII 序列项)
	public static final GLYPH_PAIRS:Array<{s:String, g:Int}> = [
		{ s: "<>", g: 53 }, { s: ">>", g: 54 }, { s: "<-", g: 183 }, { s: "->", g: 184 },
		{ s: "><", g: 185 }, { s: "$1", g: 195 }, { s: "VS", g: 198 },
		{ s: "1>", g: 201 }, { s: "2>", g: 202 }, { s: "3>", g: 203 }, { s: "4>", g: 204 },
		{ s: "5>", g: 205 }, { s: "6>", g: 206 }, { s: "7>", g: 207 }, { s: "8>", g: 208 },
		{ s: "UP", g: 220 }, { s: "DO", g: 221 }, { s: "LE", g: 222 }, { s: "RI", g: 223 },
		{ s: "II", g: 226 }, { s: "05", g: 231 }, { s: "06", g: 232 }, { s: "07", g: 233 },
	];

	// 浊音对: 字符→基础字符 (画基础字形后在其上方 8px 叠加 ゛, 取字形表 (120,56))
	public static final DAKUTEN:String = "がかぎきぐくげけごこざさじしずすぜせぞそだたぢちづつでてどとばはびひぶふべへぼほガカギキグクゲケゴコザサジシズスゼセゾソダタヂチヅツデテドトバハビヒブフベヘボホヴウ";
	// 半浊音对: 字符→基础字符 (叠加 ゜, 取字形表 (0,64))
	public static final HANDAKUTEN:String = "ぱはぴひぷふぺへぽほパハピヒプフペヘポホ";

	public static function ensure(onDone:Void->Void) {
		if( loaded ) { onDone(); return; }
		waiters.push(onDone);
		if( loading ) return;
		loading = true;
		var i = 0;
		while( i < GLYPHS.length ) {
			if( GLYPHS[i] != 0 ) one.set(String.fromCharCode(GLYPHS[i]), i);
			i++;
		}
		// 自动建立 ASCII 半角字符与全角字形的双向映射
		for( c in 0...26 ) {
			var uc = String.fromCharCode("A".code + c);
			var g = one.get(String.fromCharCode(0xFF21 + c));
			if( g != null ) one.set(uc, g);
			var lc = String.fromCharCode("a".code + c);
			var g2 = one.get(String.fromCharCode(0xFF41 + c));
			if( g2 != null ) one.set(lc, g2);
		}
		for( d in 0...10 ) {
			var dc = String.fromCharCode("0".code + d);
			var g = one.get(String.fromCharCode(0xFF10 + d));
			if( g != null ) one.set(dc, g);
		}
		one.set(" ", 0);
		one.set("　", 0);
		one.set("%", 133);
		one.set("(", 196);
		one.set(")", 197);
		one.set("+", 227);
		one.set(":", 135);
		one.set("/", 134);
		one.set("!", 131);
		one.set("?", 132);
		one.set("-", 129);
		one.set(".", 193);
		one.set("◀", 183);
		one.set("▶", 184);
		one.set("◆", 185);
		one.set("♥", 195);
		one.set("♡", 195);
		one.set("▸", 54);
		one.set("▲", 199);
		one.set("▼", 200);
		one.set(">", 54);
		one.set("＞", 54);

		for( p in GLYPH_PAIRS ) two.set(p.s, p.g);
		two.set("◀▶", 53);
		i = 0;
		while( i < DAKUTEN.length ) {
			dak.set(DAKUTEN.charAt(i), DAKUTEN.charAt(i + 1));
			i += 2;
		}
		i = 0;
		while( i < HANDAKUTEN.length ) {
			han.set(HANDAKUTEN.charAt(i), HANDAKUTEN.charAt(i + 1));
			i += 2;
		}
		var pending = 2;
		function oneDone() {
			pending--;
			if( pending <= 0 ) {
				loaded = true;
				var ws = waiters; waiters = [];
				for( w in ws ) w();
			}
		}
		Kd.load("Graphic/Font01.bmp", b -> Bmp.parse(b), bmp -> {
			if( bmp != null ) halfSheet = Bmp2Tile.get("font01", bmp, bmp.palette, 0);
			oneDone(); // 缺文件也放行, drawHalf 回退全角
		});
		Kd.load("Graphic/Font00.bmp", b -> Bmp.parse(b), bmp -> {
			if( bmp != null ) sheet = Bmp2Tile.get("font00", bmp, bmp.palette, 0);
			oneDone();
		});
	}

	public static function ready():Bool return sheet != null;

	/** 文本占用宽度：每个绘制字形8px，二字对一格；多行取最长行。无需字体加载完成。 */
	public static function width(text:String):Int {
		var widest = 0;
		for( line in splitLines(text) ) {
			var count = 0;
			var i = 0;
			while( i < line.length ) {
				if( i + 1 < line.length && pairGlyph(line.substr(i, 2)) >= 0 ) i += 2;
				else i++;
				count++;
			}
			if( count * 8 > widest ) widest = count * 8;
		}
		return widest;
	}

	/** ASCII 数字 → 全角数字 (原版字体表仅含全角字形) */
	public static function fw(n:Int):String {
		var s = Std.string(n);
		var out = "";
		for( i in 0...s.length ) {
			var d = s.charCodeAt(i) - "0".code;
			out += d >= 0 && d <= 9 ? String.fromCharCode(0xFF10 + d) : s.charAt(i);
		}
		return out;
	}

	/** ASCII 二字对 (如 "1>".."8>") → 字形索引; 无匹配返回 -1 */
	public static function pairGlyph(s:String):Int {
		for( p in GLYPH_PAIRS )
			if( p.s == s ) return p.g;
		return -1;
	}

	/** 字形索引对应的 8x8 tile；集中缓存，避免各界面重复裁切字体图集。 */
	public static function glyphTile(g:Int):h2d.Tile {
		if( glyphTiles.exists(g) ) return glyphTiles.get(g);
		var tile = sheet.sub(8 * (g % 16), 8 * Std.int(g / 16), 8, 8);
		glyphTiles.set(g, tile);
		return tile;
	}

	/** ASCII 二字对对应的 tile；未知字形回退为普通菜单光标。 */
	public static function pairGlyphTile(s:String):h2d.Tile {
		var g = pairGlyph(s);
		return glyphTile(g >= 0 ? g : 54);
	}

	/** 0-based 玩家编号光标（1>..8>）。 */
	public static function playerCursorTile(player:Int):h2d.Tile {
		var n = player + 1;
		if( n < 1 ) n = 1;
		if( n > 8 ) n = 8;
		return pairGlyphTile(n + ">");
	}

	/**
	 * 绘制一行原版字体文本。
	 * align: 0=左对齐(x 为左缘) / 2=半居中 / 4=水平居中(原 a4&2 / a4&4);
	 * shadow: 右移 1px 不透明重画以加粗 (原 a4&1); color: 白色字形染色。
	 */
	public static function drawText(parent:h2d.Object, x:Float, y:Float, text:String,
			?align:Int = 0, ?shadow:Bool = false, ?color:Null<Int> = null):h2d.Object {
		var root = new h2d.Object(parent);
		var passes = shadow ? 2 : 1;
		for( n in 0...passes ) {
			var cx = x + n;
			var cy = y;
			emitLine(root, cx, cy, text, align, 1.0, color);
		}
		return root;
	}

	/** Original sub_47B91A byte-pair path, used by stage names truncated in CP932 buffers. */
	public static function drawSjisPairs(parent:h2d.Object, x:Float, y:Float, bytes:haxe.io.Bytes):h2d.Object {
		var root = new h2d.Object(parent);
		if( sheet == null || bytes == null ) return root;
		var cx = x;
		var cy = y;
		var i = 0;
		while( i < bytes.length && bytes.get(i) != 0 ) {
			var a = bytes.get(i);
			var b = i + 1 < bytes.length ? bytes.get(i + 1) : 0;
			if( a == 92 && b == 110 ) { cy += 16; cx = x; }
			else {
				var pair = haxe.io.Bytes.alloc(2);
				pair.set(0, a); pair.set(1, b);
				var text = kd.res.Kd.bytesToSjis(pair);
				// Never split an unknown two-byte cell into two Unicode glyphs.
				if( b != 0 && (two.exists(text) || (text.length == 1
					&& (one.exists(text) || dak.exists(text) || han.exists(text)))) )
					emitLine(root, cx, cy, text, 0, 1.0, null);
				cx += 8;
			}
			i += 2;
		}
		return root;
	}

	/** 多行绘制: "\n" 或原版字面 "\\n" 换行, 行高 16px */
	public static function drawMulti(parent:h2d.Object, x:Float, y:Float, text:String,
			?align:Int = 0, ?shadow:Bool = false, ?color:Null<Int> = null):h2d.Object {
		var root = new h2d.Object(parent);
		var lines = splitLines(text);
		for( li in 0...lines.length )
			drawText(root, x, y + li * 16, lines[li], align, shadow, color);
		return root;
	}

	static function splitLines(text:String):Array<String> {
		var out:Array<String> = [];
		var cur = "";
		var i = 0;
		while( i < text.length ) {
			if( text.charAt(i) == "\\" && i + 1 < text.length && text.charAt(i + 1) == "n" ) {
				out.push(cur); cur = ""; i += 2; continue;
			}
			if( text.charAt(i) == "\n" ) {
				out.push(cur); cur = ""; i += 1; continue;
			}
			cur += text.charAt(i);
			i++;
		}
		out.push(cur);
		return out;
	}

	public static function drawRight(parent:h2d.Object, rightX:Float, y:Float, text:String,
			?shadow:Bool = false, ?color:Null<Int> = null):h2d.Object {
		return drawText(parent, rightX, y, text, 8, shadow, color);
	}

	/**
	 * 半宽 ASCII 一行 (原版 sub_47B7ED: Font01 字形, 8px/字符, 空格跳绘只进位)。
	 * align: 0=左 / 2=半居中 / 4=居中 / 8=右对齐(x 为右缘)。非 ASCII 字符回退全角字形。
	 */
	public static function drawHalf(parent:h2d.Object, x:Float, y:Float, text:String, ?align:Int = 0):h2d.Object {
		var root = new h2d.Object(parent);
		if( sheet == null ) return root;
		var startX = x;
		if( align == 8 ) startX -= 8 * text.length;
		else if( align & 2 != 0 ) startX -= 4 * text.length;
		else if( align & 4 != 0 ) startX -= 8 * text.length;
		var cx = startX;
		for( i in 0...text.length ) {
			var c = text.charCodeAt(i);
			if( c >= 32 && c < 128 && c != " ".code ) {
				if( halfSheet != null ) {
					// Font01.bmp 实测 256×24 = 32 列 × 3 行 8x8: row0=0x20..0x3F, row1=@A-Z, row2=a-z
					var g = c - 32;
					var b = new h2d.Bitmap(halfSheet.sub(8 * (g % 32), 8 * Std.int(g / 32), 8, 8), root);
					b.x = cx;
					b.y = y;
				} else {
					var g2 = one.get(text.charAt(i));
					if( g2 != null ) emit(root, g2, cx, y, 1.0, null);
				}
			} else if( c < 32 || c >= 128 ) {
				var g3 = one.get(text.charAt(i));
				if( g3 != null ) emit(root, g3, cx, y, 1.0, null);
			}
			cx += 8;
		}
		return root;
	}

	/** C "%2d": 半宽右对齐两位 (不足补空格, 空格跳绘只进位) */
	public static function half2(n:Int):String {
		var s = Std.string(n);
		return s.length >= 2 ? s : " " + s;
	}

	/** C "%3d": 半宽右对齐三位 */
	public static function half3(n:Int):String {
		var s = Std.string(n);
		while( s.length < 3 ) s = " " + s;
		return s;
	}

	static function emitLine(parent:h2d.Object, x:Float, y:Float, text:String, align:Int, alpha:Float, color:Null<Int>) {
		if( sheet == null ) return;
		var startX = x;
		var span = align == 0 ? 0 : width(text);
		if( align == 8 ) {
			startX -= span;
		} else if( align & 2 != 0 ) startX -= span / 4;
		else if( align & 4 != 0 ) startX -= span / 2;
		var cx = startX;
		var cy = y;
		var i = 0;
		while( i < text.length ) {
			// 二字对优先 (ASCII 特殊字形)
			var pair = i + 2 <= text.length ? text.substr(i, 2) : null;
			var g = pair != null ? two.get(pair) : null;
			var consumed = 2;
			if( g == null ) {
				var ch = text.charAt(i);
				// 原版 "\n"(0x5C 0x6E) 换行
				if( ch == "\\" && i + 1 < text.length && text.charAt(i + 1) == "n" ) {
					cy += 16; cx = startX; i += 2; continue;
				}
				if( ch == "\n" ) {
					cy += 16; cx = startX; i += 1; continue;
				}
				g = one.get(ch);
				consumed = 1;
				// 浊音/半浊音 → 清音字形 + 叠加记号
				var base = dak.get(ch);
				var mark = 0;
				if( base != null ) mark = 1;
				else {
					base = han.get(ch);
					if( base != null ) mark = 2;
				}
				if( base != null ) {
					var bg = one.get(base);
					if( bg != null ) emit(parent, bg, cx, cy, alpha, color);
					if( mark == 1 ) emitTile(parent, 120, 56, cx, cy - 8, alpha, color);
					else if( mark == 2 ) emitTile(parent, 0, 64, cx, cy - 8, alpha, color);
					cx += 8;
					i += 1;
					continue;
				}
			}
			if( g != null ) emit(parent, g, cx, cy, alpha, color);
			cx += 8;
			i += consumed;
		}
	}

	static function emit(parent:h2d.Object, g:Int, x:Float, y:Float, alpha:Float, color:Null<Int>) {
		emitTile(parent, 8 * (g % 16), 8 * Std.int(g / 16), x, y, alpha, color);
	}

	static function emitTile(parent:h2d.Object, sx:Float, sy:Float, x:Float, y:Float, alpha:Float, color:Null<Int>) {
		var b = new h2d.Bitmap(sheet.sub(sx, sy, 8, 8), parent);
		b.x = x;
		b.y = y;
		b.alpha = alpha;
		if( color != null ) b.color.setColor((color & 0xFFFFFF) | 0xFF000000); // 强制 alpha=255
	}

	/**
	 * 绘制单个字符 (供打字机或逐字渲染使用, 含浊音/半浊音叠加, 支持二字对与 ASCII)。
	 */
	public static function emitChar(parent:h2d.Object, ch:String, x:Float, y:Float, ?alpha:Float = 1.0, ?color:Null<Int> = null):Void {
		if( sheet == null ) return;
		if( ch == " " || ch == "　" || ch == "" ) return;

		// 优先二字对 (如 "$1" ♥)
		if( two.exists(ch) ) {
			var g = two.get(ch);
			emit(parent, g, x, y, alpha, color);
			return;
		}

		// 半角 ASCII (32..127)
		var code = ch.charCodeAt(0);
		if( code >= 32 && code < 128 ) {
			if( halfSheet != null ) {
				var g = code - 32;
				var b = new h2d.Bitmap(halfSheet.sub(8 * (g % 32), 8 * Std.int(g / 32), 8, 8), parent);
				b.x = x;
				b.y = y;
				b.alpha = alpha;
				if( color != null ) b.color.setColor((color & 0xFFFFFF) | 0xFF000000);
				return;
			}
		}

		// 浊音/半浊音
		var base = dak.get(ch);
		var mark = 0;
		if( base != null ) mark = 1;
		else {
			base = han.get(ch);
			if( base != null ) mark = 2;
		}

		if( base != null ) {
			var bg = one.get(base);
			if( bg != null ) emit(parent, bg, x, y, alpha, color);
			if( mark == 1 ) emitTile(parent, 120, 56, x, y - 8, alpha, color);
			else if( mark == 2 ) emitTile(parent, 0, 64, x, y - 8, alpha, color);
			return;
		}

		var g = one.get(ch);
		if( g != null ) emit(parent, g, x, y, alpha, color);
	}
}
