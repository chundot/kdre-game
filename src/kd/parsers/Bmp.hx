package kd.parsers;
import kd.parsers.Types;

/**
 * 8-bit 索引色 BMP 解析 (对应 viewer/src/parsers/bmp.ts)
 * 与游戏渲染一致: 索引 0 = 透明/背景。
 */
class Bmp {

	public static function parse(b:haxe.io.Bytes):BMPImage {
		if( b == null || b.length < 54 ) throw "BMP too small";
		var magic = b.getString(0, 2);
		if( magic != "BM" ) throw 'Invalid BMP magic: $magic';

		var offBits : Int = b.getInt32(10);
		var biWidth : Int = b.getInt32(18);
		var biHeight : Int = b.getInt32(22);
		var biBitCount : Int = b.getUInt16(28);
		if( biBitCount != 8 ) throw 'Unsupported BMP bit count: $biBitCount, expected 8-bit indexed';

		var width = Std.int(Math.abs(biWidth));
		var height = Std.int(Math.abs(biHeight));
		var isBottomUp = biHeight > 0;
		var rowStride = Std.int((width + 3) / 4) * 4;

		var pixels = haxe.io.Bytes.alloc(width * height);
		// 像素数据必须从 offBits 开始读 (8bit 256 色图为 1078), 否则文件头+调色板
		// 被当作像素, 整图错位 (viewer bmp.ts: new Uint8Array(buffer, offBits))
		for( y in 0...height ) {
			var srcY = isBottomUp ? height - 1 - y : y;
			var srcRow = offBits + srcY * rowStride;
			var dstRow = y * width;
			for( x in 0...width ) {
				pixels.set(dstRow + x, b.get(srcRow + x));
			}
		}

		var biClrUsed : Int = Le.i32(b, 46);
		if( biClrUsed == 0 ) biClrUsed = 256;
		var palOffset : Int = 14 + Le.i32(b, 14);
		var palette : ColorPalette = [];
		for( i in 0...biClrUsed ) {
			if( palOffset + i * 4 + 3 > b.length ) break;
			var bl = b.get(palOffset + i * 4);
			var gr = b.get(palOffset + i * 4 + 1);
			var rd = b.get(palOffset + i * 4 + 2);
			palette.push({ r: rd, g: gr, b: bl, a: i == 0 ? 0 : 255 });
		}

		return { width: width, height: height, pixels: pixels, palette: palette };
	}
}