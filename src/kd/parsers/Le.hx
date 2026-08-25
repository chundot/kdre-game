package kd.parsers;

/**
 * Little-endian 读取工具 — haxe.io.Bytes 缺少有符号 16 位读取,
 * 在此补齐 (对应 viewer DataView(true))。
 */
class Le {

	public static inline function i16(b:haxe.io.Bytes, o:Int):Int {
		var v = b.getUInt16(o);
		return v >= 0x8000 ? v - 0x10000 : v;
	}

	/** 有符号 32 位 LE (haxe.io.Bytes.getInt32 已是 LE 有符号) */
	public static inline function i32(b:haxe.io.Bytes, o:Int):Int {
		return b.getInt32(o);
	}

	/** int8 (已签名) */
	public static inline function i8(b:haxe.io.Bytes, o:Int):Int {
		var v = b.get(o);
		return v >= 0x80 ? v - 0x100 : v;
	}
}
