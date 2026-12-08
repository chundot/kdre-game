package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.parsers.Bmp;

/** Pixel advances and glyphs from the same subset atlas. Coordinates are logical pixels. */
class MenuFont {
	static final metrics:{chars:String, advances:Array<Int>} = haxe.Json.parse(haxe.Resource.getString("ui.metrics"));
	static var tiles = new Map<String, h2d.Tile>();
	static var atlas:h2d.Tile;

	public static function draw(parent:h2d.Object, x:Int, y:Int, text:String, centered = false):h2d.Object {
		if( atlas == null ) {
			var bmp = Bmp.parse(haxe.Resource.getBytes("ui.atlas"));
			atlas = Bmp2Tile.get("ui.locale", bmp, bmp.palette);
		}
		var root = new h2d.Object(parent);
		for( line in text.split("\n") ) {
			var pen = 0;
			var run = new h2d.Object(root);
			for( i in 0...line.length ) {
				var c = line.charAt(i);
				var index = metrics.chars.indexOf(c);
				if( index < 0 ) index = metrics.chars.indexOf("?");
				if( c != " " ) {
					var tile = tiles.get(c);
					if( tile == null ) {
						tile = atlas.sub((index % 16) * 16, Std.int(index / 16) * 16, 16, 16);
						tiles.set(c, tile);
					}
					new h2d.Bitmap(tile, run).x = pen;
				}
				pen += metrics.advances[index];
			}
			run.x = centered ? x - Std.int(pen / 2) : x;
			run.y = y - 2;
			y += 16;
		}
		return root;
	}
}
