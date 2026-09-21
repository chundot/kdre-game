package kd.parsers;

import haxe.io.Bytes;
import kd.core.StoryData;

/**
 * SaveDat — 原版 Save%02d.dat 二进制兼容读写。
 * 写 = sub_460758 (L49134) + sub_460412 (L49087) + sub_460089 (L49026);
 * 读 = sub_4611A8 (L49339) + sub_460D5F (L49254) + sub_460813 (L49154)。
 *
 * 文件布局 (小端, 无校验和):
 *   0x00  "KDSAVEDATA" 10B (无 NUL)
 *   0x0A  u8 版本 = 7
 *   0x0B  体: u8 玩家人数(+11968) / u8 玩家队名次(+13044) / u8 进度回合(+11690) /
 *        u8 战斗不能累计(+11691) / u8 周回(+11806) / u8 难度(+11805) / u16 平均LV(+11814) /
 *        u8 友伤(+11664) / u8 CPU编成(+11807) / u8 武器数(+11614) / u8 同场队数(+11812) /
 *        u8 合体技(+11660) / u8 地形伤害(+11683) / u8 即死地形(+11684) /
 *        u8×4 持武器 {type+1,param}×2(+11808/9,+11810/11 交错) / u8 队数N(+11688) /
 *        N×{u16 成员0 charId+2, u16 成员1 charId+2 (+11724), u16 POINT(+11692), u8 队色(+11788)} /
 *        2×73B 角色记录 (+11816 玩家 / +11892 同伴)
 *
 * 角色记录盘序 (73B, sub_460089 写序≠内存偏移序):
 *   name[11] / u8 月+u8 日 / u8 血型 / u16 faceId / u8 skin / u16 headId / u8 流派 /
 *   u16 charId+1 / u16 LV / u8 +27(expCarry) / 10×u16 数值 / 10×u8 成长率 /
 *   10×u8 成长端数 (盘序=stat序; C 内存存储乱序 58,59,60,63,61,62,64..67) /
 *   5×u8 隐藏技计数(+71..75) / 3×u8 特技(+68..70)
 *
 * 版本降级读 (sub_460D5F/sub_460813 各 a3 门):
 *   v<2: 武器数=4 / 持武器=0 / N=8
 *   v<3: 同场队数=4 / 队色=t%8 / headId=0
 *   v<4: 合体技=1
 *   v<5: 战斗不能=round/2 / 平均LV=30×周回
 *   v<6: skin=(face==22) / 隐藏计数=0
 *   v<7: 地形伤害=1 / 即死地形=0
 *   v==1: 数值[4,5]=(拳+腿+投)/3, 成长率[4,5]=(率1+率2+率3)/3, 端数[4,5]=0 (盘上无此 3 组字节)
 */
class SaveDat {

	public static inline var VERSION = 7;
	public static inline var MAGIC = "KDSAVEDATA";

	public var players = 1;
	public var playerRank = 0;
	public var round = 0;
	public var pitCount = 0;
	public var clearCount = 0;
	public var difficulty = 2;
	public var avgLv = 0;
	public var friendlyFire = false;
	public var cpuCombo = 0;
	public var weaponCount = 4;
	public var battleTeams = 4;
	public var combineMove = true;
	public var groundDamage = true;
	public var instantKill = true;
	public var heldWeapons:Array<Int> = [0, 0, 0, 0];
	public var teams:Array<{ m0:Int, m1:Int, point:Int, color:Int }> = [];
	public var profiles:Array<StoryProfile> = [];

	public function new() {}

	// ------------------------------------------------------------------ 写

	public static function capture():SaveDat {
		var d = new SaveDat();
		d.players = StoryData.editMode >= 1 && StoryData.editMode <= 2 ? StoryData.editMode : 1;
		d.playerRank = StoryData.playerRank;
		d.round = StoryData.savedRound(); // C L49097: 17 且未夺冠 → 盘上记 0
		d.pitCount = StoryData.pitCount;
		d.clearCount = StoryData.clearCount;
		d.difficulty = StoryData.difficulty;
		d.avgLv = StoryData.enemyBaseLevel;
		d.friendlyFire = StoryData.friendlyFire;
		d.cpuCombo = StoryData.cpuCombo;
		d.weaponCount = StoryData.weaponCount;
		d.battleTeams = StoryData.battleTeams;
		d.combineMove = StoryData.combineMove;
		d.groundDamage = StoryData.groundDamage;
		d.instantKill = StoryData.instantKillGround;
		d.heldWeapons = StoryData.heldWeapons.copy();
		var n = StoryData.teams.length;
		if( n > 16 ) n = 16; // C 不 clamp (+11688 u8 可越界写坏内存) — 复刻防护
		for( t in 0...n ) {
			var mem = StoryData.teams[t];
			var e0:Int, e1:Int;
			if( t == 0 ) { e0 = 0; e1 = 1; } // 玩家队 = profile 槽标记 (L47177-78)
			else {
				e0 = (mem.length > 0 ? mem[0] : 0) + 2;
				e1 = (mem.length > 1 ? mem[1] : 0) + 2;
			}
			d.teams.push({
				m0: e0, m1: e1,
				point: t < StoryData.points.length ? StoryData.points[t] : 0,
				color: t < StoryData.teamColors.length ? StoryData.teamColors[t] : 0
			});
		}
		for( i in 0...2 ) d.profiles.push(StoryData.profiles[i]);
		return d;
	}

	public function write():Bytes {
		var o = new haxe.io.BytesOutput();
		o.writeString(MAGIC); // 10B 无 NUL
		o.writeByte(VERSION);
		// sub_460412 体序
		o.writeByte(players & 0xFF);
		o.writeByte(playerRank & 0xFF);
		o.writeByte(round & 0xFF);
		o.writeByte(pitCount & 0xFF);
		o.writeByte(clearCount & 0xFF);
		o.writeByte(difficulty & 0xFF);
		o.writeUInt16(avgLv & 0xFFFF);
		o.writeByte(friendlyFire ? 1 : 0);
		o.writeByte(cpuCombo & 0xFF);
		o.writeByte(weaponCount & 0xFF);
		o.writeByte(battleTeams & 0xFF);
		o.writeByte(combineMove ? 1 : 0);
		o.writeByte(groundDamage ? 1 : 0);
		// Original index: 0 = enabled (あり), 1 = disabled (なし).
		o.writeByte(instantKill ? 0 : 1);
		for( i in 0...2 ) { // {+11808+i, +11810+i} 交错
			o.writeByte(i < heldWeapons.length ? heldWeapons[i] & 0xFF : 0);
			o.writeByte(i + 2 < heldWeapons.length ? heldWeapons[i + 2] & 0xFF : 0);
		}
		o.writeByte(teams.length & 0xFF);
		for( t in teams ) {
			o.writeUInt16(t.m0 & 0xFFFF);
			o.writeUInt16(t.m1 & 0xFFFF);
			o.writeUInt16(t.point & 0xFFFF);
			o.writeByte(t.color & 0xFF);
		}
		for( p in profiles ) writeProfile(o, p);
		return o.getBytes();
	}

	static function writeProfile(o:haxe.io.BytesOutput, p:StoryProfile) {
		// +2 名字 11B SJIS 槽 (5 全角+NUL; 不足补 0)
		var nb = Sjis.encode(p.name);
		for( i in 0...11 ) o.writeByte(i < nb.length ? nb.get(i) : 0);
		o.writeByte(p.month & 0xFF);  // +13
		o.writeByte(p.day & 0xFF);    // +14
		o.writeByte(p.blood & 0xFF);  // +15
		o.writeUInt16(p.faceId & 0xFFFF);   // +20
		o.writeByte(p.skinId & 0xFF);       // +22
		o.writeUInt16(p.headId & 0xFFFF);   // +24
		o.writeByte(p.typeId & 0xFF);       // +16
		o.writeUInt16((p.baseCharId > 0 ? p.baseCharId : 0) & 0xFFFF); // +18 = charId+1
		o.writeUInt16(p.level & 0xFFFF);    // +0 LV
		o.writeByte(p.expCarry & 0xFF);     // +27
		var stats = [p.hp, p.punch, p.kick, p.thw, p.weapon, p.wt, p.def, p.agl, p.jmp, p.rev];
		for( i in 0...10 ) o.writeUInt16(stats[i] & 0xFFFF);
		for( i in 0...10 ) o.writeByte(i < p.growthRate.length ? p.growthRate[i] & 0xFF : 0);
		for( i in 0...10 ) o.writeByte(i < p.growthCarry.length ? p.growthCarry[i] & 0xFF : 0);
		for( i in 0...5 ) o.writeByte(i < p.hidden.length ? p.hidden[i] & 0xFF : 0);
		for( i in 0...3 ) o.writeByte(i < p.specials.length ? p.specials[i] & 0xFF : 0);
	}

	// ------------------------------------------------------------------ 读

	/** 解析为中间结构; 头部非法 → null。version 缺字节按 v1 处理, >7 按 v7 布局读 (C 同式)。 */
	public static function parse(b:Bytes):SaveDat {
		if( b == null || b.length < 11 ) return null;
		var head = b.getString(0, 10);
		if( head == null || head.toLowerCase() != MAGIC.toLowerCase() ) return null; // C lstrcmpiA
		var ver = b.get(10); // 读失败场景 C 按 v1; Bytes.get 越界抛 — 上方 length 门已防
		var inp = new haxe.io.BytesInput(b, 11);
		function u8():Int return inp.readByte();
		function u16():Int return inp.readUInt16();
		function readByte0():Int { try return inp.readByte() catch( e:Dynamic ) return 0; }
		function readU160():Int { try return inp.readUInt16() catch( e:Dynamic ) return 0; }

		var d = new SaveDat();
		d.players = readByte0();
		d.playerRank = readByte0();
		d.round = readByte0();
		d.pitCount = ver < 5 ? Std.int(d.round / 2) : readByte0();
		d.clearCount = readByte0();
		d.difficulty = readByte0();
		d.avgLv = ver < 5 ? 30 * d.clearCount : readU160();
		d.friendlyFire = readByte0() != 0;
		d.cpuCombo = readByte0();
		d.weaponCount = ver < 2 ? 4 : readByte0();
		d.battleTeams = ver < 3 ? 4 : readByte0();
		d.combineMove = ver < 4 ? true : readByte0() != 0;
		if( ver < 7 ) { d.groundDamage = true; d.instantKill = true; }
		else { d.groundDamage = readByte0() != 0; d.instantKill = readByte0() == 0; }
		var n:Int;
		if( ver < 2 ) { d.heldWeapons = [0, 0, 0, 0]; n = 8; }
		else {
			for( i in 0...2 ) {
				d.heldWeapons[i] = readByte0();
				d.heldWeapons[i + 2] = readByte0();
			}
			n = readByte0();
		}
		if( n > 16 ) n = 16; // C 不 clamp — 复刻防护 (report §缺陷)
		for( t in 0...n ) {
			var m0 = readU160(), m1 = readU160(), pt = readU160();
			var color = ver < 3 ? t % 8 : readByte0();
			d.teams.push({ m0: m0, m1: m1, point: pt, color: color });
		}
		for( i in 0...2 ) d.profiles.push(readProfile(inp, ver));
		return d;
	}

	static function readProfile(inp:haxe.io.BytesInput, ver:Int):StoryProfile {
		var p = new StoryProfile();
		var nb = inp.read(11);
		var nameEnd = 0;
		while( nameEnd < 11 && nb.get(nameEnd) != 0 ) nameEnd++;
		p.name = kd.res.Kd.bytesToSjis(nb.sub(0, nameEnd));
		p.month = inp.readByte();
		p.day = inp.readByte();
		p.blood = inp.readByte();
		p.faceId = inp.readUInt16();
		p.skinId = ver >= 6 ? inp.readByte() : (p.faceId == 22 ? 1 : 0);
		p.headId = ver >= 3 ? inp.readUInt16() : 0;
		p.typeId = inp.readByte();
		var cid = inp.readUInt16(); // charId+1 (0=自创)
		p.baseCharId = cid <= 0 ? -1 : cid;
		p.created = cid <= 0;
		p.level = inp.readUInt16();
		p.expCarry = inp.readByte();
		var stats = [for( _ in 0...10 ) 0];
		var rates = [for( _ in 0...10 ) 0];
		var fracs = [for( _ in 0...10 ) 0];
		for( i in 0...10 ) if( ver != 1 || i < 4 || i > 5 ) stats[i] = inp.readUInt16();
		for( i in 0...10 ) if( ver != 1 || i < 4 || i > 5 ) rates[i] = inp.readByte();
		for( i in 0...10 ) if( ver != 1 || i < 4 || i > 5 ) fracs[i] = inp.readByte();
		if( ver >= 6 ) for( i in 0...5 ) p.hidden[i] = inp.readByte();
		for( i in 0...3 ) p.specials[i] = inp.readByte();
		if( ver == 1 ) {
			var m = Std.int((stats[3] + stats[1] + stats[2]) / 3); // (投+拳+腿)/3
			stats[4] = m; stats[5] = m;
			var r = Std.int((rates[3] + rates[1] + rates[2]) / 3);
			rates[4] = r; rates[5] = r;
		}
		p.hp = stats[0]; p.punch = stats[1]; p.kick = stats[2]; p.thw = stats[3];
		p.weapon = stats[4]; p.wt = stats[5]; p.def = stats[6]; p.agl = stats[7];
		p.jmp = stats[8]; p.rev = stats[9];
		p.growthRate = rates;
		p.growthCarry = fracs;
		return p;
	}

	/** 把解析结果提交回 StoryData (C L49372-81 提交段语义) */
	public function apply() {
		StoryData.anteroomPose = 0;
		StoryData.editMode = players;
		StoryData.playerRank = playerRank;
		StoryData.round = round;
		StoryData.pitCount = pitCount;
		StoryData.clearCount = clearCount;
		StoryData.difficulty = difficulty;
		StoryData.enemyBaseLevel = avgLv;
		StoryData.friendlyFire = friendlyFire;
		StoryData.cpuCombo = cpuCombo;
		StoryData.weaponCount = weaponCount;
		StoryData.battleTeams = battleTeams;
		StoryData.combineMove = combineMove;
		StoryData.groundDamage = groundDamage;
		StoryData.instantKillGround = instantKill;
		StoryData.heldWeapons = heldWeapons.copy();
		StoryData.totalTeams = teams.length;
		StoryData.teams = [];
		StoryData.points = [];
		StoryData.teamColors = [];
		for( t in teams ) {
			// 队 0 = {0,1} profile 标记; 其余 charId = 编码-2
			StoryData.teams.push(t.m0 == 0 && t.m1 == 1
				? [0, 0] : [t.m0 - 2, t.m1 - 2]);
			StoryData.points.push(t.point);
			StoryData.teamColors.push(t.color);
		}
		// 队 0 成员重载自 profile (编码恒 {0,1}, CharData 由 baseCharId 决定)
		if( StoryData.teams.length > 0 ) StoryData.teams[0] = [0, 0];
		StoryData.profiles = [profiles[0], profiles[1]];
		StoryData.battles = []; StoryData.battleIdx = 0;
		StoryData.resultRanks = []; StoryData.resultCommitted = false; StoryData.resultPlayerStats = [];
		StoryData.finalSetup = 0; StoryData.finalCharIds = []; StoryData.finalTypes = []; StoryData.finalBossTypes = [];
		StoryData.playerDef = profiles[0].created ? profiles[0].toDef() : null;
	}
}
