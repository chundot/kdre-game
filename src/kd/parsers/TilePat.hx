package kd.parsers;
import kd.parsers.Types;

/**
 * TilePat*.dat 瓦片模式解析 (对应 viewer/src/parsers/tilepat.ts)
 * 每个模式由 3 字节头 (flags, width, height in 8px tiles) + width*height 个 uint16 图块索引
 * 文件内图块值为 1-based (0=空)。
 */
class TilePat {

	public static function parse(b:haxe.io.Bytes):Array<TilePattern> {
		var count : Int = b.getUInt16(2);
		var offset = 4;
		var patterns : Array<TilePattern> = [];

		for( i in 0...count ) {
			if( offset >= b.length ) break;
			var flags = b.get(offset);
			var width = b.get(offset + 1);
			var height = b.get(offset + 2);
			offset += 3;

			var tileCount = width * height;
			var indices : Array<Int> = [];
			for( t in 0...tileCount ) {
				if( offset + 2 <= b.length ) {
					indices.push(b.getUInt16(offset));
					offset += 2;
				} else {
					indices.push(0);
				}
			}
			patterns.push({ id: i, flags: flags, width: width, height: height, tileIndices: indices });
		}
		return patterns;
	}
}