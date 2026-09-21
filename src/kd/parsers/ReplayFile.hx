package kd.parsers;

import haxe.io.Bytes;

/**
 * Replay.bin — KD.exe F3 录像 / F4 回放文件 (sub_483B1D 写 / sub_484723 读)。
 *
 * 布局 (全小端):
 *   +0   "KD_Replay_File\0" (15B)
 *   +15  u8 版本 (写 3; 读 v<2 无 setup 字节, v==0 无队色表, v<=2 快照 48B)
 *   +16  u32 RNG 种子 (dword_4B9980 = timeGetTime)
 *   +20  u8 槽位数 byte_4B9985
 *   +21  u8 provider 数 byte_4B9986
 *   +22  u8×N provider→槽位映射 byte_4B9988
 *   之后 u8: teamCount(4B9990) / mode(sub_425CD0) / setup(4B9984, v>=2) /
 *        difficulty(4B9998) / stage(4B9999) / weaponCount(4B999A)
 *   u8[8] 槽位初始武器 byte_4B999B, u8[8] 参数 byte_4B99A3
 *   u8 概率表数 + N×u16 (0x4B99AC, 写固定 14)
 *   u8[6] 旗标 byte_4B99C8..CD
 *   v>0: u8[8] 队色表 (sub_485160)
 *   slotCount × 编成快照 (sub_4231E6 写 / sub_422C3A 读): v>2=50B, v<=2=48B
 *   providerCount × 5 × u32 流条目数 (流0=方向 {dir,count} 对, 流1..4=按钮 RLE)
 *   tagged 块: tag=(stream<<4)|provider, 每块 ≤16 条目;
 *     方向条目 2B [dir,count] (sub_4844AE 先读后向码再读重复数), 按钮条目 1B RLE (bit7=状态, 低7=run)
 */
class ReplayFile {

	public static inline var MAGIC = "KD_Replay_File";
	public static inline var VERSION = 3;

	public var version:Int = VERSION;
	public var seed:Int = 0;
	public var slotCount:Int = 0;
	public var providerMap:Array<Int> = [];    // provider i → 槽位号
	public var teamCount:Int = 0;
	public var mode:Int = 0;                   // C 模式号 (+116)
	public var setup:Int = 0;
	public var difficulty:Int = 0;
	public var stage:Int = 0;
	public var weaponCount:Int = 0;
	public var slotWeapons:Array<Int> = [0, 0, 0, 0, 0, 0, 0, 0];
	public var slotWeaponParams:Array<Int> = [0, 0, 0, 0, 0, 0, 0, 0];
	public var weaponProbs:Array<Int> = [];
	// C8..CD: combine, hit stop, attack-button guard, items, friendly fire, same character.
	// Terrain damage/death mode are not present in the original replay format.
	public var flags:Array<Int> = [0, 0, 0, 0, 0, 0];
	public var teamPals:Array<Int> = [0, 0, 0, 0, 0, 0, 0, 0];
	public var fighters:Array<ReplayFighter> = [];
	public var providers:Array<ReplayProvider> = [];

	public var providerCount(get, never):Int;
	inline function get_providerCount() return providerMap.length;

	// C sub_484175 close: Buffer = count + 16 - count%16 (0 条目流也报 16, 由块补零兑现)
	static inline function pad16(n:Int):Int return n + 16 - n % 16;

	public function new() {}

	// ==================== 编成快照 (50B, sub_4231E6 写序) ====================

	static function writeSnap(out:BytesOutputW, f:ReplayFighter, ver:Int) {
		var nb = Sjis.encode(f.name == null ? "" : f.name);
		for( i in 0...11 ) out.u8(i < nb.length ? nb.get(i) : 0);
		out.u16(f.charId);            // +190
		out.u8(f.headGrp);            // +192 = CharData rec+18 (对战路径=headId, sub_4016F0)
		out.u16(f.skinId);            // → +498 (经 sub_47C20C/unknown_libname_22 类型表查换)
		out.u8(f.type);               // +195 流派
		// 12×u16 数值块 (C 写序 +496,+500,+214,+502..+510,+514,+516,+518,+512;
		// v<=2 仅 11 项 — 盘序无 +214, 对应内存序 index 2, 写出时跳过)
		if( ver > 2 ) {
			for( i in 0...12 ) out.u16(i < f.stats.length ? f.stats[i] : 0);
		} else {
			for( i in 0...11 ) out.u16((i < 2 ? i : i + 1) < f.stats.length ? f.stats[i < 2 ? i : i + 1] : 0);
		}
		for( i in 0...3 ) out.u8(i < f.specials.length ? f.specials[i] : 0); // +520..522
		out.u8(f.team);               // +193
		out.u8(f.palette);            // +194
		out.u16(f.charId2);           // +186 charId 复本 (变身还原用; 非 HP)
		out.u8(f.bossType);           // +188
		out.u8(f.profile);            // +168 故事档案来源标记 (对战恒 0)
	}

	static function readSnap(inp:Bytes, pos:Int, ver:Int):{f:ReplayFighter, size:Int} {
		var f = new ReplayFighter();
		var nb = inp.sub(pos, 11); pos += 11;
		f.name = kd.res.Kd.bytesToSjis(nb);
		// 尾 NUL 裁掉
		var z = f.name.indexOf("\x00");
		if( z >= 0 ) f.name = f.name.substr(0, z);
		f.charId = inp.getUInt16(pos); pos += 2;
		f.headGrp = inp.get(pos); pos += 1;
		f.skinId = inp.getUInt16(pos); pos += 2;
		f.type = inp.get(pos); pos += 1;
		var n = ver > 2 ? 12 : 11;
		f.stats = [];
		for( i in 0...n ) { f.stats.push(inp.getUInt16(pos)); pos += 2; }
		// v<=2: 盘序第 3 项 (+214) 无 → 内存序补 0
		if( ver <= 2 ) f.stats.insert(2, 0);
		f.specials = [inp.get(pos), inp.get(pos + 1), inp.get(pos + 2)]; pos += 3;
		f.team = inp.get(pos); pos += 1;
		f.palette = inp.get(pos); pos += 1;
		f.charId2 = inp.getUInt16(pos); pos += 2;
		f.bossType = inp.get(pos); pos += 1;
		f.profile = inp.get(pos); pos += 1;
		return { f: f, size: ver > 2 ? 50 : 48 };
	}

	// ==================== 序列化 ====================

	public function write():Bytes {
		var out = new BytesOutputW();
		out.bytes(Bytes.ofString(MAGIC));
		out.u8(0);
		out.u8(version);
		out.u32(seed);
		out.u8(slotCount);
		out.u8(providerMap.length);
		for( m in providerMap ) out.u8(m);
		out.u8(teamCount);
		out.u8(mode);
		if( version >= 2 ) out.u8(setup);
		out.u8(difficulty);
		out.u8(stage);
		out.u8(weaponCount);
		for( i in 0...8 ) out.u8(i < slotWeapons.length ? slotWeapons[i] : 0);
		for( i in 0...8 ) out.u8(i < slotWeaponParams.length ? slotWeaponParams[i] : 0);
		out.u8(weaponProbs.length);
		for( w in weaponProbs ) out.u16(w);
		for( i in 0...6 ) out.u8(i < flags.length ? flags[i] : 0);
		if( version > 0 ) for( i in 0...8 ) out.u8(i < teamPals.length ? teamPals[i] : 0);
		for( f in fighters ) writeSnap(out, f, version);
		// 流条目数表 (providerCount × 5) — C close 写 count+16-count%16 (块定长 16, 补零计入)
		for( p in providers ) {
			out.u32(pad16(p.dirCount.length));
			for( s in 0...4 ) out.u32(pad16(p.btnBytes[s].length));
		}
		// tagged 块: 每块定长 16 条目, tag=(stream<<4)|provider; 末块内补零
		// (C close: 盘上块数 = ceil(count/16), 尺寸字段 = count+16-count%16 可超报一块)
		for( pi in 0...providers.length ) {
			var p = providers[pi];
			var n = p.dirCount.length > 0 ? Std.int(Math.ceil(p.dirCount.length / 16)) : 0;
			for( c in 0...n ) {
				out.u8(0 << 4 | pi);
				for( e in 0...16 ) {
					var i = c * 16 + e;
					out.u8(i < p.dirVal.length ? p.dirVal[i] : 0);
					out.u8(i < p.dirCount.length ? p.dirCount[i] : 0);
				}
			}
			for( s in 0...4 ) {
				var bytes = p.btnBytes[s];
				n = bytes.length > 0 ? Std.int(Math.ceil(bytes.length / 16)) : 0;
				for( c in 0...n ) {
					out.u8((s + 1) << 4 | pi);
					for( e in 0...16 ) {
						var i = c * 16 + e;
						out.u8(i < bytes.length ? bytes[i] : 0);
					}
				}
			}
		}
		return out.done();
	}

	/** 解析失败返回 null (头不合/截断) */
	public static function parse(inp:Bytes):ReplayFile {
		if( inp == null || inp.length < 22 ) return null;
		for( i in 0...MAGIC.length )
			if( inp.get(i) != MAGIC.charCodeAt(i) ) return null;
		if( inp.get(MAGIC.length) != 0 ) return null;
		var r = new ReplayFile();
		var pos = MAGIC.length + 1;
		r.version = inp.get(pos); pos += 1;
		r.seed = inp.getInt32(pos); pos += 4;
		r.slotCount = inp.get(pos); pos += 1;
		var np = inp.get(pos); pos += 1;
		if( inp.length < pos + np + 4 ) return null;
		for( i in 0...np ) { r.providerMap.push(inp.get(pos)); pos += 1; }
		r.teamCount = inp.get(pos); pos += 1;
		r.mode = inp.get(pos); pos += 1;
		if( r.version < 2 ) r.setup = 0;
		else { r.setup = inp.get(pos); pos += 1; }
		if( inp.length < pos + 3 + 16 + 1 ) return null;
		r.difficulty = inp.get(pos); pos += 1;
		r.stage = inp.get(pos); pos += 1;
		r.weaponCount = inp.get(pos); pos += 1;
		for( i in 0...8 ) { r.slotWeapons[i] = inp.get(pos); pos += 1; }
		for( i in 0...8 ) { r.slotWeaponParams[i] = inp.get(pos); pos += 1; }
		var nw = inp.get(pos); pos += 1;
		if( inp.length < pos + nw * 2 + 6 ) return null;
		r.weaponProbs = [];
		for( i in 0...nw ) { r.weaponProbs.push(inp.getUInt16(pos)); pos += 2; }
		for( i in 0...6 ) { r.flags[i] = inp.get(pos); pos += 1; }
		if( r.version > 0 ) {
			if( inp.length < pos + 8 ) return null;
			for( i in 0...8 ) { r.teamPals[i] = inp.get(pos); pos += 1; }
		}
		for( i in 0...r.slotCount ) {
			var snap = readSnap(inp, pos, r.version);
			r.fighters.push(snap.f);
			pos += snap.size;
		}
		// 流条目数 + tagged 块
		var total = 0;
		var sizes:Array<Array<Int>> = [];
		for( i in 0...np ) {
			var ss = [];
			for( j in 0...5 ) {
				if( inp.length < pos + 4 ) return null;
				var sz = inp.getInt32(pos); pos += 4;
				ss.push(sz);
				total += sz;
			}
			sizes.push(ss);
		}
		for( i in 0...np ) r.providers.push(new ReplayProvider());
		var read = 0;
		while( read < total ) {
			// C 尺寸字段可超报一块 (count+16-count%16): EOF 越读按补零容忍, 不当坏档
			if( pos >= inp.length ) break;
			var tag = inp.get(pos); pos += 1;
			var pi = tag & 0xF;
			var st = (tag >>> 4) & 0xF;
			if( pi >= np || st > 4 ) break;
			var p = r.providers[pi];
			for( k in 0...16 ) {
				if( read >= total ) break;
				if( st == 0 ) {
					if( inp.length < pos + 2 ) break;
					p.dirVal.push(inp.get(pos));
					p.dirCount.push(inp.get(pos + 1));
					pos += 2;
				} else {
					if( pos >= inp.length ) break;
					p.btnBytes[st - 1].push(inp.get(pos));
					pos += 1;
				}
				read++;
			}
		}
		return r;
	}
}

/** 编成快照 (sub_422C3A 读侧字段 → remake 语义映射) */
class ReplayFighter {
	public var name:String = "";
	public var charId:Int = 0;             // +190 (读侧越界钳 CharData 数)
	public var headGrp:Int = 0;            // +192 = CharData rec+18 (对战=headId)
	public var skinId:Int = 0;             // 盘上=皮肤表解析 id → +498 (sub_47C20C)
	public var type:Int = 0;               // +195 流派
	/** 12×u16 C 盘序: [+496等级, +500最大HP, +214当前HP, +502拳, +504踢, +506投,
	 *  +508武器, +510武投, +514敏捷, +516跳力, +518りばーす, +512ぼうぎょ] */
	public var stats:Array<Int> = [];
	public var specials:Array<Int> = [0, 0, 0]; // +520..522 (CharData 列15..17)
	public var team:Int = 0;               // +193
	public var palette:Int = 0;            // +194
	public var charId2:Int = 0;            // +186 charId 复本 (非 HP)
	public var bossType:Int = 0;           // +188
	public var profile:Int = 0;            // +168 档案来源标记 (非操作者标记; 对战恒 0)
	public function new() {}
}

/**
 * 回放输入 provider (manager+13400 槽区, sub_4844AE 每 tick 推进)。
 * 流耗尽后输出中立 (dir=1, 按钮=0) — C 同语义, 战斗模拟自然延续。
 */
class ReplayProvider {

	// 流 0: 方向条目 (盘上 [dir,count] 序); 流 1..4: 按钮 RLE 字节
	public var dirCount:Array<Int> = [];   // 重复 tick 数
	public var dirVal:Array<Int> = [];     // 方向码 1..9 (byte_4B6CED 表)
	public var btnBytes:Array<Array<Int>> = [[], [], [], []];

	// 回放游标
	var di = 0; var dLeft = 0;
	var bi = [0, 0, 0, 0]; var bLeft = [0, 0, 0, 0];

	// 输出面 (C provider +269..274)
	public var outDir:Int = 1;
	public var outA = false; public var outB = false; public var outC = false; public var outSel = false;

	public function new() {}

	/** 装载前哨 (sub_484F5F): 游标复位, 首条目由首个 tick() 载入 */
	public function prefetch() {
		di = 0; dLeft = 0;
		for( s in 0...4 ) { bi[s] = 0; bLeft[s] = 0; }
	}

	/** 每 tick 推进并刷新输出 (sub_4844AE): 本 tick 输出 = 当前条目前沿 */
	public function tick() {
		// 方向流 (0-run 补零条目跳过)
		if( dLeft <= 0 ) {
			while( di < dirCount.length && dirCount[di] <= 0 ) di++;
			if( di < dirCount.length ) {
				dLeft = dirCount[di];
				outDir = dirVal[di];
				di++;
			} else outDir = 1; // 耗尽 → 中立
		}
		dLeft--;
		// 按钮流 (RLE: bit7=态, 低7=run; run=0 补零条目跳过)
		for( s in 0...4 ) {
			if( bLeft[s] <= 0 ) {
				while( bi[s] < btnBytes[s].length && (btnBytes[s][bi[s]] & 0x7F) <= 0 ) bi[s]++;
				if( bi[s] < btnBytes[s].length ) {
					var b = btnBytes[s][bi[s]];
					bLeft[s] = b & 0x7F;
					var v = (b & 0x80) != 0;
					switch( s ) {
						case 0: outA = v; case 1: outB = v; case 2: outC = v; default: outSel = v;
					}
					bi[s]++;
				} else {
					switch( s ) {
						case 0: outA = false; case 1: outB = false; case 2: outC = false; default: outSel = false;
					}
				}
			}
			bLeft[s]--;
		}
	}
}

/**
 * 录制器 — 每 tick 收 provider 输出 (方向码 + 4 按钮), RLE 累积。
 * 方向: 同码续 run (≤255); 按钮: 同态续 run (≤127, bit7=态)。
 */
class ReplayRecorder {

	public var providers:Array<ReplayProvider> = [];
	var curDir:Array<Int> = [];
	var curDirRun:Array<Int> = [];
	var curBtn:Array<Array<Bool>> = [];
	var curBtnRun:Array<Array<Int>> = [];

	public function new(nProviders:Int) {
		for( i in 0...nProviders ) {
			providers.push(new ReplayProvider());
			curDir.push(-1); curDirRun.push(0);
			curBtn.push([false, false, false, false]);
			curBtnRun.push([0, 0, 0, 0]);
		}
	}

	public function tick(pi:Int, dir:Int, a:Bool, b:Bool, c:Bool, sel:Bool) {
		var p = providers[pi];
		// 方向
		if( curDir[pi] == dir && curDirRun[pi] < 255 ) curDirRun[pi]++;
		else {
			flushDir(pi);
			curDir[pi] = dir; curDirRun[pi] = 1;
		}
		var btns = [a, b, c, sel];
		for( s in 0...4 ) {
			if( curBtn[pi][s] == btns[s] && curBtnRun[pi][s] < 127 ) curBtnRun[pi][s]++;
			else {
				flushBtn(pi, s);
				curBtn[pi][s] = btns[s]; curBtnRun[pi][s] = 1;
			}
		}
	}

	function flushDir(pi:Int) {
		if( curDirRun[pi] <= 0 ) return;
		providers[pi].dirCount.push(curDirRun[pi]);
		providers[pi].dirVal.push(curDir[pi]);
		curDirRun[pi] = 0;
	}

	function flushBtn(pi:Int, s:Int) {
		if( curBtnRun[pi][s] <= 0 ) return;
		providers[pi].btnBytes[s].push((curBtn[pi][s] ? 0x80 : 0) | curBtnRun[pi][s]);
		curBtnRun[pi][s] = 0;
	}

	/** 收尾: 冲刷全部挂起 run (C close 时 sub_483927 末块冲刷) */
	public function finish() {
		for( pi in 0...providers.length ) {
			flushDir(pi);
			for( s in 0...4 ) flushBtn(pi, s);
		}
	}
}

/** Bytes 写出助手 (haxe.io.BytesBuffer 缺 u16 便捷名) */
class BytesOutputW {
	var b = new haxe.io.BytesBuffer();
	public function new() {}
	public inline function u8(v:Int) b.addByte(v & 0xFF);
	public inline function u16(v:Int) { b.addByte(v & 0xFF); b.addByte((v >>> 8) & 0xFF); }
	public inline function u32(v:Int) { u16(v & 0xFFFF); u16((v >>> 16) & 0xFFFF); }
	public inline function bytes(x:Bytes) b.addBytes(x, 0, x.length);
	public inline function done():Bytes return b.getBytes();
}
