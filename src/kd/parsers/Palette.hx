package kd.parsers;
import kd.parsers.Types;

/**
 * 队服调色板 (*pPalette.bin, 768B) 与肤色重映射 (SkinColor.txt)
 * 对应 viewer/src/parsers/palette.ts
 */
class Palette {

	/** 768 字节 → 256 组 RGB；索引 0 为透明 */
	public static function parse(b:haxe.io.Bytes):ColorPalette {
		var pal : ColorPalette = [];
		var count = Std.int(Math.min(256, Math.floor(b.length / 3)));
		for( i in 0...count ) {
			var r = b.get(i * 3);
			var g = b.get(i * 3 + 1);
			var bl = b.get(i * 3 + 2);
			pal.push({ r: r, g: g, b: bl, a: i == 0 ? 0 : 255 });
		}
		while( pal.length < 256 ) pal.push({ r: 0, g: 0, b: 0, a: 255 });
		return pal;
	}

	public static function clone(pal:ColorPalette):ColorPalette {
		return [for( c in pal ) { r: c.r, g: c.g, b: c.b, a: c.a }];
	}

	/** 应用 SkinColor.txt 重映射 (索引替换) */
	public static function applySkin(pal:ColorPalette, entries:Array<SkinColorEntry>):ColorPalette {
		var out = clone(pal);
		if( entries == null ) return out;
		for( e in entries ) {
			if( e.index >= 0 && e.index < 256 ) {
				out[e.index] = { r: e.r, g: e.g, b: e.b, a: e.index == 0 ? 0 : 255 };
			}
		}
		return out;
	}
}