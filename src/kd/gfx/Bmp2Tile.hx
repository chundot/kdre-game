package kd.gfx;

import kd.parsers.Bmp;
import kd.parsers.CharData;
import kd.parsers.CharGraphic;
import kd.parsers.Palette;
import kd.parsers.StageData;
import kd.parsers.TilePat;
import kd.parsers.Types;

/**
 * BMPImage(索引色) → hxd.BitmapData / h2d.Tile 转换。
 * JS 目标下 BitmapData 是 Canvas2D 背板，bulk putImageData 上传。
 * 提供调色板可变体的缓存。
 */
class Bmp2Tile {

	static var cache = new Map<String, h2d.Tile>();

	/** 按 (imageKey, paletteKey) 缓存整个 BMP 的 h2d.Tile (WebGL 纹理) */
	public static function get(imageKey:String, bmp:BMPImage, pal:ColorPalette, ?transparentIndex:Int = 0):h2d.Tile {
		var key = imageKey + "|" + paletteHash(pal) + "|" + transparentIndex;
		var t = cache.get(key);
		if( t != null ) return t;
		t = build(bmp, pal, transparentIndex);
		cache.set(key, t);
		return t;
	}

	public static function build(bmp:BMPImage, pal:ColorPalette, transparentIndex:Int):h2d.Tile {
		var w = bmp.width;
		var h = bmp.height;
		var px = haxe.io.Bytes.alloc(w * h * 4);
		var src = bmp.pixels;
		var p = pal;
		for( i in 0...(w * h) ) {
			var idx = src.get(i);
			var o = i * 4;
			if( idx == transparentIndex ) {
				px.set(o, 0); px.set(o + 1, 0); px.set(o + 2, 0); px.set(o + 3, 0);
			} else {
				var c = p[idx];
				if( c == null ) c = { r: 0, g: 0, b: 0, a: 255 };
				px.set(o, c.r);
				px.set(o + 1, c.g);
				px.set(o + 2, c.b);
				px.set(o + 3, c.a);
			}
		}
		var hxp = new hxd.Pixels(w, h, px, hxd.PixelFormat.RGBA);
		var bd = new hxd.BitmapData(w, h);
		bd.setPixels(hxp);
		var tile = h2d.Tile.fromBitmap(bd);
		// 像素艺术: 关闭平滑 (Heaps 纹理默认 Linear, 2x 放大时纹素边界渗色)
		tile.getTexture().filter = Nearest;
		return tile;
	}

	public static function paletteHash(pal:ColorPalette):String {
		// 用几个代表性颜色快速哈希 (调色板条目数量固定 256)
		var h = 0;
		for( i in [0, 1, 2, 3, 4, 100, 255] ) {
			var c = pal[i];
			if( c != null ) h = (h * 31 + c.r * 65536 + c.g * 256 + c.b) & 0x7fffffff;
		}
		return Std.string(h);
	}

	/** 释放全部缓存 (场景切换时) */
	public static function clear() {
		cache = new Map();
	}
}