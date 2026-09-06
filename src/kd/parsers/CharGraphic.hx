package kd.parsers;
import kd.parsers.Types;

/**
 * CharGraphic*.dat 动作帧解析 (对应 viewer/src/parsers/chargraphic.ts)
 * 通用帧格式: 12 字节头 "CharGraphic\0" + version(1B) + frameCount(u16)
 * 每帧: 5B flags/头部参数 [+4B v2] + 部件数(1B, v0 固定2) + 部件*6B + 2 组 16B 判定框
 * Boss (misuzu_cg / Double_Dragon_CG / WeaponCG) 复用它。
 */
class CharGraphic {

	public static function parse(b:haxe.io.Bytes):Array<CharGraphicFrame> {
		if( b == null || b.length < 15 ) return [];
		var magic = b.getString(0, 12);
		var isWp = magic.indexOf("WpGraphic") >= 0;
		var offset = 12;
		var version = b.get(offset++);
		var frameCount : Int = b.getUInt16(offset);
		offset += 2;

		var frames : Array<CharGraphicFrame> = [];

		for( i in 0...frameCount ) {
			if( offset >= b.length ) break;

			var facePattern = 0;
			var headOffsetX = 0;
			var headOffsetY = 0;
			var layer = 0;
			var flags = [0, 0, 0, 0, 0];
			// v2 扩展 4B (sub_40197E 9779-9786): +10 姿势类 / +11 手x / +13 手y / +15 武器插入层
			var poseClass = 0;
			var handX = 0;
			var handY = 0;
			var weaponLayer = 0;

			if( !isWp ) {
				facePattern = b.get(offset);
				headOffsetX = b.get(offset + 1);
				if( headOffsetX >= 128 ) headOffsetX -= 256;
				headOffsetY = b.get(offset + 2);
				if( headOffsetY >= 128 ) headOffsetY -= 256;
				var flipFlags = b.get(offset + 3);
				layer = b.get(offset + 4);
				flags = [facePattern, headOffsetX, headOffsetY, flipFlags, layer];
				offset += 5;

				if( version == 2 ) {
					poseClass = b.get(offset);
					handX = b.get(offset + 1);
					if( handX >= 128 ) handX -= 256;
					handY = b.get(offset + 2);
					if( handY >= 128 ) handY -= 256;
					weaponLayer = b.get(offset + 3);
					offset += 4;
				}
			}

			var partCount = 2;
			if( isWp || version != 0 ) {
				partCount = b.get(offset);
				offset += 1;
			}

			var parts : Array<FramePart> = [];
			for( p in 0...partCount ) {
				if( offset + 6 <= b.length ) {
					var tpIndex : Int = Le.i16(b, offset);
					var oX : Int = b.get(offset + 2);
					if( oX >= 128 ) oX -= 256;
					var oY : Int = b.get(offset + 3);
					if( oY >= 128 ) oY -= 256;
					var f1 : Int = b.get(offset + 4);
					if( f1 >= 128 ) f1 -= 256;
					var f2 : Int = b.get(offset + 5);
					if( f2 >= 128 ) f2 -= 256;
					parts.push({ tpIndex: tpIndex, offsetX: oX, offsetY: oY, flags1: f1, flags2: f2 });
					offset += 6;
				}
			}

			// 2026-09 逐帧分布核实: 记录内第一个矩形只在攻击姿态帧非零 (CG00 92/275 帧) = 攻击框;
			// 第二个矩形在绝大多数帧非零 (227/275) = 受击框。旧字段名互为颠倒, 已换正。
			var hitBox : HitboxRect = { left: 0, top: 0, right: 0, bottom: 0 };
			if( offset + 16 <= b.length ) {
				hitBox = readRect(b, offset);
				offset += 16;
			}
			var damageBox : HitboxRect = { left: 0, top: 0, right: 0, bottom: 0 };
			if( offset + 16 <= b.length ) {
				damageBox = readRect(b, offset);
				offset += 16;
			}

			frames.push({
				id: i,
				flags: flags,
				facePattern: facePattern,
				headOffsetX: headOffsetX,
				headOffsetY: headOffsetY,
				layer: layer,
				parts: parts,
				damageBox: damageBox,
				hitBox: hitBox,
				poseClass: poseClass,
				handX: handX,
				handY: handY,
				weaponLayer: weaponLayer
			});
		}
		return frames;
	}

	static inline function readRect(b:haxe.io.Bytes, o:Int):HitboxRect {
		return { left: b.getInt32(o), top: b.getInt32(o + 4), right: b.getInt32(o + 8), bottom: b.getInt32(o + 12) };
	}
}