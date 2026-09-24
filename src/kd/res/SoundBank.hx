package kd.res;

import haxe.io.Bytes;

/**
 * SoundBank — 音频系统 (KD/BGM + KD/Sound, 8-bit PCM WAV)。
 * 惰性加载 + 缓存; 经 hxd.fs.BytesFileSystem 包装为 hxd.res.Sound 播放。
 * BGM 单通道切换; SE 一次性播放。
 */
class SoundBank {

	static var cache = new Map<String, hxd.res.Sound>();
	static var pending = new Map<String, Bool>();

	public static var bgmChannel:Null<hxd.snd.Channel> = null;
	public static var currentBgm = "";
	public static var bgmPaused(default, null) = false;
	public static function setBgmPaused(value:Bool) {
		bgmPaused = value;
		if( bgmChannel != null ) bgmChannel.pause = value;
	}
	public static var muted = false;
	public static var bgmVolume = 1.0;
	public static var seVolume = 1.0;

	/** 系统 SE 表 (dword_4B99FC, sub_43FC18 装载序 L61494-61555, 共 60 项 — docs/resref.md §SE 表):
	 *  伤害包 a3+17 (=攻方 +213) 作下标命中音变体 (sub_407756 L12357 dword_4B99FC[v21]);
	 *  伤害地面线 14=Explosion01 / 19=Down02 同表消费。 */
	public static final SE_TABLE:Array<String> = [
		"Cursour","Click","Jump","Karaburi","Hit01","Hit02","Down01","Sliding", // 0..7
		"Tsukami","Hit03","Tsukitobasi","Guard01","Down03","GoodBy","Explosion01", // 8..14
		"Special01","Special02","Special03","Special04","Down02","Taihou", // 15..20
		"Special05","Special06","Special07","Hit04","Special08","Hit05", // 21..26
		"Special09","Special10","Special11","WeaponGet","Bound01","Bound02","Bound03","Bound04", // 27..34
		"Karaburi2","Bound05","Special12","Special13","Special14","Special15","Special16", // 35..41
		"Special17","Special18","Special19","Special20","Command01","Special21", // 42..47
		"Hit06","Hit07","Explosion02","Dash","Bound06","Throw01","LvUp!!","Cheer", // 48..55
		"Hit08","SuperCombo","SplashDown","Teleport" // 56..59
	];

	/** 表下标 → SE 名 (越界返回 null 不播) */
	public static inline function seName(idx:Int):String {
		return idx >= 0 && idx < SE_TABLE.length ? SE_TABLE[idx] : null;
	}

	/** SE 播放 (KD/Sound/{name}.wav); volMul = 演示脚本音量% (cmd16 op3) */
	public static function playSe(name:String, ?volMul:Float = 1.0) {
		if( muted ) return;
		ensure("Sound/" + name + ".wav", s -> s.play(false, seVolume * volMul, null, null));
	}

	/**
	 * BGM 循环点 (sub_456D33 L45268-45310): 播 BGM\<name>.wav 前探同名 .txt 的
	 * `#LOOPPOS <ms>` → 循环回跳毫秒位 (sub_440C04 预设); 无文件整曲循环。
	 * 原版仅三文件有循环点 (DoubleDragon/Stage02/KK_End); 复刻以查表等价, 用
	 * 非循环播放 + onEnd 链回跳 position=loopSec 模拟 (Channel.position 可寻址)。
	 */
	static final LOOP_MS:Map<String,Int> = [
		"DoubleDragon" => 667, "Stage02" => 3168, "KK_End" => 9225
	];

	/** BGM 播放 (KD/BGM/{name}.wav); 同名不重启; 404 时回退 Stage00 */
	public static function playBgm(name:String, ?loop:Bool = true) {
		if( name == currentBgm ) return;
		var loopMs = loop && LOOP_MS.exists(name) ? LOOP_MS.get(name) : -1;
		ensure("BGM/" + name + ".wav", s -> {
			stopBgm();
			currentBgm = name;
			bgmChannel = s.play(loopMs < 0 && loop, bgmVolume, null, null);
			bgmChannel.pause = bgmPaused;
			if( loopMs >= 0 ) {
				var loopSec = loopMs / 1000.0;
				var replay:Void->Void = null;
				replay = () -> {
					if( currentBgm != name ) return; // stopBgm 后 onEnd 误触发防线
					var ch = s.play(false, bgmVolume, null, null);
					ch.position = loopSec;
					ch.pause = bgmPaused;
					ch.onEnd = replay;
					bgmChannel = ch;
				};
				bgmChannel.onEnd = replay;
			}
		}, "Stage00");
	}

	public static function stopBgm() {
		if( bgmChannel != null ) {
			bgmChannel.onEnd = () -> {}; // 断循环链防 stop 触发回跳
			bgmChannel.stop();
			bgmChannel = null;
		}
		currentBgm = "";
	}

	/** 状态切换时直接指定并强制 (同名也重启, 用于重开战斗) */
	public static function playBgmForce(name:String, ?loop:Bool = true) {
		if( name == currentBgm ) {
			stopBgm();
		}
		playBgm(name, loop);
	}

	static function ensure(path:String, cb:hxd.res.Sound->Void, ?fallback:String) {
		var s = cache.get(path);
		if( s != null ) {
			cb(s);
			return;
		}
		if( pending.exists(path) ) return;
		pending.set(path, true);
		Kd.load(path, b -> b, bytes -> {
			if( bytes == null ) {
				pending.remove(path);
				if( fallback != null ) {
					ensure("BGM/" + fallback + ".wav", cb);
				}
				return;
			}
			var sound = makeSound(path, bytes);
			cache.set(path, sound);
			pending.remove(path);
			cb(sound);
		});
	}

	static function makeSound(path:String, bytes:Bytes):hxd.res.Sound {
		var fs = new OneFileFs(path, bytes);
		var loader = new hxd.res.Loader(fs);
		var any = loader.load(path);
		var s = new hxd.res.Sound(any.entry);
		// 预解析 (WavData 支持 8-bit UI8)
		s.getData();
		return s;
	}
}

/** 单文件内存文件系统 (包装一个 wav 为 hxd.res.Sound) */
private class OneFileFs extends hxd.fs.BytesFileSystem {
	var path:String;
	var bytes:Bytes;
	public function new(path:String, bytes:Bytes) {
		super();
		this.path = path;
		this.bytes = bytes;
	}
	override function getBytes(p:String):Bytes {
		return p == path ? bytes : null;
	}
}
