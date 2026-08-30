package kd.core;

import kd.parsers.Types;
import kd.res.Assets;

/**
 * StoryData — 故事模式跨状态数据 (原版 manager+11436 区段 / profile +11816/+11892)。
 *
 * - 配置项 = 状态 4 ストーリーモードコンフィグ (sub_47482E/47494F/474BC1) 的 9 项, 存储偏移见注释;
 * - 自创角色 profile (76 字节/人 → 复刻为 StoryProfile): 名字/けつえき型(+15)/誕生日(+13/+14)/
 *   数值生成公式 = sub_45948C (L46328-46536);
 * - 赛程 = sub_45B65A (pair.txt 或随机), くみあわせひょう (状态 15) 消费。
 */
class StoryProfile {
	public var name:String = "";
	public var blood:Int = 0;        // 0=Ａ 1=Ｂ 2=ＡＢ 3=Ｏ (profile+15)
	public var month:Int = 1;        // profile+13
	public var day:Int = 1;          // profile+14
	public var level:Int = 1;
	public var hp:Int = 200;
	public var punch:Int = 30;
	public var kick:Int = 30;
	public var thw:Int = 30;
	public var weapon:Int = 30;
	public var wt:Int = 30;
	public var rev:Int = 35;
	public var agl:Int = 80;
	public var jmp:Int = 50;
	public var def:Int = 30;
	public var typeId:Int = 0;       // profile+16
	public var faceId:Int = 19;      // profile+20 (19..22)
	public var specials:Array<Int> = [0, 0, 0];
	public var created:Bool = false; // true=自创编辑, false=选了基础角色
	public var baseCharId:Int = -1;  // 基础角色路径: CharData 索引+1 (profile+18)

	public function new() {}

	/** 转成战斗用 CharacterDef (自创角色经 sub_41D84A 从 profile 直灌角色对象) */
	public function toDef():CharacterDef {
		return {
			name: name, faceId: faceId, headId: 0, skinId: 0, typeId: typeId,
			hp: hp, punch: punch, kick: kick, thw: thw, weapon: weapon, wt: wt,
			agl: agl, jmp: jmp, rev: rev, def: def, specials: specials
		};
	}
}

class StoryData {

	// ---------- 状态 4 設定 (9 项, 偏移为原版 manager 偏移) ----------
	public static var difficulty:Int = 2;        // +11805 0=ちょやさ 1=やさしい 2=ふつう 3=むずかしい 4=ちょむず
	public static var friendlyFire:Bool = false; // +11664 みかたどうしのあたりはんてい
	public static var cpuCombo:Int = 0;          // +11807 0=ファイル 1=ランダム
	public static var weaponCount:Int = 1;       // +11614 0..8
	public static var totalTeams:Int = 8;        // +11688 2..16 (いちどにたたかうチームすう 的倍数)
	public static var battleTeams:Int = 4;       // +11812 2..4
	public static var combineMove:Bool = true;   // +11660 がったいわざのしよう
	public static var groundDamage:Bool = true;  // +11683 ちけいダメージ あり/なし
	public static var instantKillGround:Bool = true; // +11684 そくしちけい あり/なし

	// ---------- 自创 profile (原版 +11816[0] / +11892[1]) ----------
	public static var profiles:Array<StoryProfile> = [new StoryProfile(), new StoryProfile()];

	// ---------- 赛程积分 ----------
	public static var round:Int = 1;                       // +11690 章节 1..16
	public static var points:Array<Int> = [];              // +11692 每队 POINT

	/** 流程标记: 0=非故事编辑流 (かちぬき等), 1=1P, 2=2P (原版 +11968) */
	public static var editMode:Int = 0;
	/** 当前编辑/确认的玩家序号 (原版 +2568) */
	public static var editIdx:Int = 0;
	/** 自创角色合成定义 (确认开战时生成; BattleScene makeFighter 注入, 原版 sub_41D84A 等价) */
	public static var playerDef:Null<CharacterDef> = null;

	/**
	 * 新章节: 首次建队 (每队恒 2 人, 队 0 = 玩家队) 后按 いちどにたたかうチームすう 抽签分组
	 * (sub_461D3E L49617-49709: 轮数 = さんか/いちどに, 玩家队换到所在场槽 0)。
	 */
	public static function newChapter() {
		if( teams.length == 0 ) buildTeams();
		battles = [];
		var idx = [for( i in 0...teams.length ) i];
		for( i in 0...idx.length ) {
			var j = Std.int(Math.random() * idx.length);
			var t = idx[i]; idx[i] = idx[j]; idx[j] = t;
		}
		var g:Array<Int> = [];
		for( i in 0...idx.length ) {
			g.push(idx[i]);
			if( g.length == battleTeams ) {
				battles.push(g);
				g = [];
			}
		}
		if( g.length >= 2 ) battles.push(g);
		else if( g.length > 0 && battles.length > 0 ) {
			for( t in g ) battles[battles.length - 1].push(t); // 余队并入末场
		}
		// 玩家队换到所在场槽 0 (原版 L49706-49708)
		battleIdx = 0;
		for( bi in 0...battles.length ) {
			var gi = battles[bi].indexOf(0);
			if( gi < 0 ) continue;
			if( gi > 0 ) {
				battles[bi].splice(gi, 1);
				battles[bi].unshift(0);
			}
			battleIdx = bi;
			break;
		}
	}

	/** 建队 (totalTeams 支, 每队 2 人; roster 跳过 16..21 号 L46884-46897) */
	static function buildTeams() {
		teams = [];
		points = [];
		var roster = [for( i in 0...Assets.chars.length ) i];
		roster = roster.filter(function(i) return i < 16 || i > 21);
		var pool = roster.copy();
		for( t in 0...totalTeams ) {
			var mem:Array<Int> = [];
			for( m in 0...2 ) {
				if( t == 0 ) {
					var p = profiles[m];
					mem.push(p.baseCharId > 0 ? p.baseCharId - 1 : 0);
				} else {
					if( pool.length == 0 ) pool = roster.copy();
					var pick = pool[Std.int(Math.random() * pool.length)];
					pool.remove(pick);
					mem.push(pick);
				}
			}
			teams.push(mem);
			points.push(0);
		}
	}

	/**
	 * 一章战斗结算 (状态 16 sub_45C809): 玩家场按实战名次、CPU 场按槽序自动积分;
	 * 2 队场 +4/+2, 3-4 队场 +4/+3/+2/+1 (名次 = 1 + 比它靠前的队数)。
	 * winSlot/battleElim 为战斗内队伍槽 (Battle.team); elim 先灭在前。
	 */
	public static function applyBattleResult(winSlot:Int, battleElim:Array<Int>) {
		if( battles.length == 0 || battleIdx >= battles.length ) return;
		var bl = battles[battleIdx];
		var ranks = new Map<Int, Int>();
		var next = 1;
		if( winSlot >= 0 && winSlot < bl.length ) {
			ranks.set(winSlot, 1);
			next = 2;
		}
		var el = battleElim.copy();
		el.reverse(); // 后灭 = 名次靠前
		for( s in el ) {
			if( s != winSlot && !ranks.exists(s) && s < bl.length ) {
				ranks.set(s, next);
				next++;
			}
		}
		for( s in 0...bl.length ) {
			if( !ranks.exists(s) ) {
				ranks.set(s, next);
				next++;
			}
		}
		for( s in 0...bl.length ) {
			var rank = ranks.get(s);
			points[bl[s]] += bl.length == 2 ? (rank == 1 ? 4 : 2) : 5 - rank;
		}
		// 其余 CPU 场: 按槽序自动积分 (sub_45C809 v6=k 默认路径推断)
		for( bi in 0...battles.length ) {
			if( bi == battleIdx ) continue;
			var g = battles[bi];
			for( s in 0...g.length ) {
				var rank = s + 1;
				points[g[s]] += g.length == 2 ? (rank == 1 ? 4 : 2) : 5 - rank;
			}
		}
		battles = [];
		battleIdx = 0;
		round++;
	}

	// ---------- 星座 (sub_4579E8 L46125-46209: month*100+day 分 12 段) ----------
	static final ZODIAC = ["やぎ", "みずがめ", "うお", "おひつじ", "おうし", "ふたご", "かに", "しし", "おとめ", "てんびん", "さそり", "いて"];
	static final ZODIAC_START = [0, 120, 219, 321, 421, 521, 622, 723, 823, 923, 1024, 1122];

	public static function zodiac(month:Int, day:Int):String {
		var v = month * 100 + day;
		var z = 0;
		for( i in 0...ZODIAC_START.length ) if( v >= ZODIAC_START[i] ) z = i;
		// 12/22..12/31 与 1/1..1/19 都是やぎ (段 0 覆盖 v < 120)
		return ZODIAC[z];
	}

	public static function daysInMonth(month:Int):Int {
		return switch( month ) {
			case 2: 29;
			case 4, 6, 9, 11: 30;
			default: 31;
		};
	}

	/**
	 * 自创角色数值生成 (sub_45948C L46328-46536):
	 * v6 = Σ( profile+15(血液型) + 名字 SJIS 字节[j]×10^j );
	 * HP=v6%40+168, P=v6%10+25, K=v6/2%10+25, T=v6/3%10+25, W=v6/18%10+35, WT=v6/19%10+35,
	 * Rev=v6/4%15+35, AGL=v6/5%10+80, JMP=v6/6%18+50, Def=v6/7%50+30; 等级 1;
	 * 型 = v6/16%4 (0:PKT+10 / 1:P+30 / 2:K+30 / 3:T+30); 脸 = v6/17%4+19;
	 * 特技由生日四位数与血液型加权派生。
	 */
	public static function generate(p:StoryProfile) {
		if( p.name == "よこよこ" ) {
			// 隐藏强角色 (L46505-46533): 等级 19, HP 255, 全能力 99, 特技 1/3
			p.level = 19;
			p.hp = 255;
			p.punch = p.kick = p.thw = p.weapon = p.wt = p.rev = p.agl = p.jmp = p.def = 99;
			p.specials = [1, 3, 0];
			p.typeId = 0;
			p.faceId = 19;
			p.created = true;
			return;
		}
		// 原版按 SJIS 字节求和; 复刻按 charCode 低字节近似 (同一名字结果稳定)
		var v6 = p.blood;
		var pow = 1.0;
		for( i in 0...p.name.length ) {
			v6 += Std.int((p.name.charCodeAt(i) & 0xFF) * pow);
			pow *= 10;
			if( pow > 1e9 ) pow = 1;
		}
		p.level = 1;
		p.hp = v6 % 40 + 168;
		p.punch = Std.int(v6 / 1) % 10 + 25;
		p.kick = Std.int(v6 / 2) % 10 + 25;
		p.thw = Std.int(v6 / 3) % 10 + 25;
		p.weapon = Std.int(v6 / 18) % 10 + 35;
		p.wt = Std.int(v6 / 19) % 10 + 35;
		p.rev = Std.int(v6 / 4) % 15 + 35;
		p.agl = Std.int(v6 / 5) % 10 + 80;
		p.jmp = Std.int(v6 / 6) % 18 + 50;
		p.def = Std.int(v6 / 7) % 50 + 30;
		p.typeId = Std.int(v6 / 16) % 4;
		switch( p.typeId ) {
			case 0: p.punch += 10; p.kick += 10; p.thw += 10;
			case 1: p.punch += 30;
			case 2: p.kick += 30;
			case 3: p.thw += 30;
		}
		p.faceId = Std.int(v6 / 17) % 4 + 19;
		// 特技: 生日四位数 + 血液型 的加权和 (原版 %72+1 查重, 复刻同式)
		var m1 = Std.int(p.month / 10), m2 = p.month % 10, d1 = Std.int(p.day / 10), d2 = p.day % 10;
		var t = (m1 + m2 + d1 + d2 + p.blood + 1) % 4;
		var count = [2, 2, 1, 3][t];
		var w = [7, 5, 3, 2];
		var used:Array<Int> = [];
		var vals = [m1, m2, d1, d2];
		for( k in 0...count ) {
			var s = 0;
			for( i in 0...4 ) s += vals[i] * w[(i + k) % 4];
			s = s % 72 + 1;
			for( u in used ) if( u == s ) s = s % 72 + 1; // 查重
			used.push(s);
			if( k < 3 ) p.specials[k] = s;
		}
		for( k in count...3 ) p.specials[k] = 0;
		p.created = true;
	}

	/** 从基础角色 CharData 拷贝进 profile (sub_45B346: しません 路径 / パートナー) */
	/**
	 * 基础角色 → 76B 故事档案 (sub_45B346 L47082-47151, LV1):
	 * HP = 825×CharData.hp/1000; 拳/踢/投按流派补正 (0:+5各 / 1:拳+15 / 2:踢+15 / 3:投+15);
	 * 武器/武器投/敏捷/跳力原值; ぼうぎょ = CharData 列13; りばーす = 8×列14/10。
	 */
	public static function fromBase(p:StoryProfile, charId:Int) {
		var def = Assets.chars[charId];
		p.name = def.name;
		p.blood = 0;
		p.month = 1;
		p.day = 1;
		p.level = 1;
		p.hp = Std.int(825 * def.hp / 1000);
		p.punch = def.punch;
		p.kick = def.kick;
		p.thw = def.thw;
		switch( def.typeId ) {
			case 0: p.punch += 5; p.kick += 5; p.thw += 5;
			case 1: p.punch += 15;
			case 2: p.kick += 15;
			case 3: p.thw += 15;
			default:
		}
		p.weapon = def.weapon;
		p.wt = def.wt;
		p.agl = def.agl;
		p.jmp = def.jmp;
		p.def = def.def;
		p.rev = Std.int(8 * def.rev / 10);
		p.typeId = def.typeId;
		p.faceId = def.faceId;
		p.specials = def.specials.copy();
		p.created = false;
		p.baseCharId = charId + 1; // profile+18 (sub_475730)
	}

	/** 仅数值的档案初始化 (状态14 roster 浏览预览用) */
	public static function previewDef(charId:Int):CharacterDef {
		var p = new StoryProfile();
		fromBase(p, charId);
		return p.toDef();
	}

	/**
	 * 等级成长 (sub_41D84A L20930-20986, 故事模式): MaxHP = 0.8×base+3.6×lv;
	 * 攻击5项 += 1.2×lv; ぼうぎょ += 0.9×lv; 敏捷/跳力/りばーす += lv/10。
	 */
	public static function lvGrow(d:CharacterDef, lv:Int):CharacterDef {
		d.hp = Std.int(0.8 * d.hp + 3.6 * lv);
		d.punch += Std.int(12 * lv / 10);
		d.kick += Std.int(12 * lv / 10);
		d.thw += Std.int(12 * lv / 10);
		d.weapon += Std.int(12 * lv / 10);
		d.wt += Std.int(12 * lv / 10);
		d.def += Std.int(9 * lv / 10);
		d.agl += Std.int(lv / 10);
		d.jmp += Std.int(lv / 10);
		d.rev += Std.int(lv / 10);
		return d;
	}

	/**
	 * CPU 角色战斗数值: 档案值 + 等级成长。
	 * CPU LV = 玩家平均 LV(+11814=1) + 章节 CPU 基础 LV×难度系数
	 * (sub_44508E L38923-38948: なんいど 0..4 → /2, ×75%, ×134%, ×2+5, ×3+10)。
	 */
	public static function cpuDef(charId:Int):CharacterDef {
		var p = new StoryProfile();
		fromBase(p, charId);
		var base = round - 1;
		var sc = switch( difficulty ) {
			case 0: Std.int(base / 2);
			case 1: Std.int(base * 75 / 100);
			case 2: Std.int(base * 134 / 100);
			case 3: base * 2 + 5;
			default: base * 3 + 10;
		};
		p.level = 1 + sc;
		return lvGrow(p.toDef(), p.level);
	}

	// ---------- 赛程 (状态 15/16/17: 组队 → 每章抽签 → 积分, sub_45B65A/461D3E/45C809) ----------
	/** teams[t] = 一队 2 名成员的 CharData id; 队 0 = 玩家队 (profiles[0]/[1]) */
	public static var teams:Array<Array<Int>> = [];
	/** 本章对战表: battles[i] = 同场竞技的队伍 index 列表 (长度 = いちどにたたかうチームすう) */
	public static var battles:Array<Array<Int>> = [];
	/** 玩家所在场的下标 */
	public static var battleIdx:Int = 0;

	public static function reset() {
		profiles = [new StoryProfile(), new StoryProfile()];
		editMode = 0;
		editIdx = 0;
		round = 1;
		teams = [];
		battles = [];
		battleIdx = 0;
		points = [];
		playerDef = null;
	}
}
