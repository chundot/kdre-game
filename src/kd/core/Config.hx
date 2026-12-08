package kd.core;

/**
 * Config — 全局配置单一来源 (对应原版 KD.ini / コンフィグ 持久化结构)。
 * ConfigState 与 StoryConfigState 的 UI 只读写这里; 引擎消费点:
 *   speed        → Main/Game 逻辑节拍 (ゲームスピード)
 *   hitStop      → Battle.applyHit 命中停顿
 *   damageDisplay→ BattleScene.spawnHitFx 伤害数字
 *   fpsDisplay   → Main FPS 角标
 *   sameChar     → CharSelectState 同角色光标限制
 *   weaponCount / weaponPoints → 武器投放系统 (WeaponEnt.rollType 140 点权重抽取已实装)
 *   attackButtonGuard → Fighter.GUARD 保持条件
 *   randomMartialType → CharSelectState 随机选人时连流派一起随机
 */
class Config {

	public static var language:String = kd.i18n.Locale.initial();
	public static var fpsDisplay:Bool = false;
	/** GameSpeed (KD.ini [Config], C +2496): idx+1=N；N==1全速，其余跳过frame%N==0。 */
	public static var speedIndex:Int = 0;
	public static var hitStop:Bool = true;
	public static var sameChar:Bool = false;
	public static var damageDisplay:Bool = true;
	public static var weaponCount:Int = 4;
	public static var attackButtonGuard:Bool = true;
	public static var randomMartialType:Bool = false;
	/** サバイバル五档连胜纪录（原版 +11380..+11396）。 */
	public static var survivalRecords:Array<Int> = [0, 0, 0, 0, 0];
	/** 14 种武器出现率点数 (合计 ≤140) */
	public static var weaponPoints:Array<Int> = [10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10, 10];

	/** 键位绑定表 (原版 byte_4B9410 槽+92..+102 的 11 键/人): [玩家][槽] → VK 码。
	 *  槽序: 0=上 1=下 2=左 3=右 4=拳(T1) 5=踢(T2) 6=防(T3) 7=T4 8=T5 9=Select 10=Start。
	 *  コンフィグ→キーコンフィグ 改键写这里, 战斗 PlayerInput 每 tick 读取 (原版 :42721 即时生效)。 */
	public static var keyBindings:Array<Array<Int>> = [
		[38, 40, 37, 39, 74, 75, 76, 90, 88, 16, 13], // 1P: ↑↓←→ + J/K/L + Z/X + Shift/Enter
		[87, 83, 65, 68, 70, 71, 72, 81, 69, 17, 16], // 2P: WASD + F/G/H + Q/E + Ctrl/Shift (T4/T5 避让 1P K/L)
		[89, 66, 71, 74, 65, 83, 68, 90, 88, 81, 87], // 3P: Y/B/G/J + A/S/D + Z/X + Q/W
		[104, 98, 100, 102, 73, 79, 80, 75, 76, 56, 57], // 4P: Num8/2/4/6 + I/O/P + K/L + 8/9
		// P5-8: 原版奇偶设备模板 (sub_47652C 58530): 偶数槽=YBGJ+ASD+QW+E/Tab, 奇数槽=方向键+IOP+89+0/Shift
		// (原版默认本就与 1-4P 重叠, 由玩家在キーコンフィグ重绑; 超出 8 槽仍 CPU)
		[89, 66, 71, 74, 65, 83, 68, 81, 87, 69, 9],   // 5P
		[38, 40, 37, 39, 73, 79, 80, 56, 57, 48, 16],  // 6P
		[89, 66, 71, 74, 65, 83, 68, 81, 87, 69, 9],   // 7P
		[38, 40, 37, 39, 73, 79, 80, 56, 57, 48, 16],  // 8P
	];

	// バトルモード「そのほかのせってい」6 项中的战斗规则项 (原版 manager+79/80/76/99/100, 即时生效)
	public static var itemSpawn:Bool = true;      // アイテムのしゅつげん
	public static var friendlyFire:Bool = false;  // みかたどうしのあたりはんてい
	public static var comboMove:Bool = true;      // がったいわざのしよう (原版默认 ON)
	public static var terrainDamage:Bool = true;  // ちけいダメージ
	/** そくしちけい (原版 byte_4B99E0, [Config]BlackHoleType 默认 1): 0=あり(坠坑即死) 1=なし(安全地块重生) 2=げんてん(重生+得分-5) */
	public static var deathTerrainMode:Int = 1;
	/** 旧 Bool 接口代理: true ↔ mode 0; 写 false → mode 1 (対戦通用菜单只切 あり/なし) */
	public static var deathTerrain(get, set):Bool;
	static function get_deathTerrain():Bool return deathTerrainMode == 0;
	static function set_deathTerrain(v:Bool):Bool { deathTerrainMode = v ? 0 : 1; return v; }

	// ---- KD.ini 其余段落 (浏览器无对应设备, 解析存储以保读写往返) ----
	/** [JoyStickAssignNP] 8×11 (C +11176): 轴 -1..-4 / 按钮号 */
	public static var joyBindings:Array<Array<Int>> = [for( p in 0...8 ) [-1, -2, -3, -4, 1, 2, 3, 4, 5, 6, 7]];
	/** [InitDevice] 1P..8P = 摇杆号, -1=键盘 (C sub_47652C) */
	public static var initDevices:Array<Int> = [-1, -1, -1, -1, -1, -1, -1, -1];
	/** [DirectDrawConfig] */
	public static var ddFullScreen:Bool = false;
	public static var ddBackGroundRun:Bool = false;
	public static var ddVsyncWait:Bool = false;
	public static var ddZoom:Int = 1;

	// ---- [KKConfig] 勝抜き组局缺省 (KnockoutData.resetDefaults 消费) ----
	public static var kkGameNum:Int = 3;        // GameNum %10
	public static var kkIsTag:Bool = false;     // IsTag
	public static var kkPlayerNum:Int = 1;      // PlayerNum
	public static var kkUseItem:Bool = true;    // IsUseItem
	public static var kkWeaponNum:Int = 4;      // WeaponNum %9
	public static var kkShowPoint:Bool = false; // ShowPoint
	public static var kkGroundDamage:Bool = true;  // GroundDamage
	public static var kkBlackHole:Int = 0;      // BlackHoleType %3
	public static var kkCombine:Bool = true;    // UseCombineMove
	public static var kkHitSameTeam:Bool = false;  // HitSameTeam

	public static final SPEEDS:Array<String> = ["100%", "50%", "66%", "75%", "80%", "83%", "85%", "87%", "88%", "90%"];

	static var loaded = false;

	/** localStorage 读取 (KD.ini 等价物) */
	public static function load() {
		if( loaded ) return;
		loaded = true;
		#if js
		try {
			var s:String = js.Browser.window.localStorage.getItem("kd.cfg");
			if( s != null && s.length > 0 ) applyJson(haxe.Json.parse(s));
		} catch( e:Dynamic ) { trace('[CFG] load fail: $e'); }
		#end
	}

	#if js
	/** 应用 localStorage JSON 存档 (KD.ini 导入后重放, 保持「ini 打底 < 本地改动」优先级) */
	static function applyJson(o:haxe.DynamicAccess<Dynamic>) {
		{
				if( kd.i18n.Locale.languages.contains(o.get("language")) ) language = o.get("language");
				if( o.exists("fps") ) fpsDisplay = o.get("fps") == true;
				if( o.exists("spd") ) {
					var v:Int = o.get("spd");
					// 保存的是 GameSpeed 除数-1；重复读档不能重新映射档位。
					speedIndex = v >= 0 && v < SPEEDS.length ? v : 0;
				}
				if( o.exists("hs") ) hitStop = o.get("hs") == true;
				if( o.exists("sc") ) sameChar = o.get("sc") == true;
				if( o.exists("dd") ) damageDisplay = o.get("dd") == true;
				if( o.exists("wc") ) weaponCount = o.get("wc");
				if( o.exists("abg") ) attackButtonGuard = o.get("abg") == true;
				if( o.exists("rmt") ) randomMartialType = o.get("rmt") == true;
				// そのほか 5 项 (原版 [Config]/[KKConfig] 写盘字段; 此前运行期生效但刷新即丢)
				if( o.exists("isp") ) itemSpawn = o.get("isp") == true;
				if( o.exists("ff") ) friendlyFire = o.get("ff") == true;
				if( o.exists("cm") ) comboMove = o.get("cm") == true;
				if( o.exists("td") ) terrainDamage = o.get("td") == true;
				if( o.exists("dtm") ) {
					var v:Int = o.get("dtm");
					if( v >= 0 && v <= 2 ) deathTerrainMode = v; // KKConfig %3 域
				}
				if( o.exists("kkGameNum") ) {
					var v:Int = o.get("kkGameNum");
					if( v >= 1 && v <= 9 ) kkGameNum = v;
				}
				if( o.exists("kkIsTag") ) kkIsTag = o.get("kkIsTag") == true;
				if( o.exists("kkPlayerNum") ) {
					var v:Int = o.get("kkPlayerNum");
					if( v >= 1 && v <= 8 ) kkPlayerNum = v;
				}
				if( o.exists("kkWeaponNum") ) {
					var v:Int = o.get("kkWeaponNum");
					if( v >= 0 && v <= 8 ) kkWeaponNum = v;
				}
				if( o.exists("kkBlackHole") ) {
					var v:Int = o.get("kkBlackHole");
					if( v >= 0 && v <= 2 ) kkBlackHole = v;
				}
				if( o.exists("kkUseItem") ) kkUseItem = o.get("kkUseItem") == true;
				if( o.exists("kkShowPoint") ) kkShowPoint = o.get("kkShowPoint") == true;
				if( o.exists("kkGroundDamage") ) kkGroundDamage = o.get("kkGroundDamage") == true;
				if( o.exists("kkCombine") ) kkCombine = o.get("kkCombine") == true;
				if( o.exists("kkHitSameTeam") ) kkHitSameTeam = o.get("kkHitSameTeam") == true;
				if( o.exists("sr") ) {
					var arr:Array<Dynamic> = o.get("sr");
					for( i in 0...survivalRecords.length )
						if( arr != null && i < arr.length ) survivalRecords[i] = arr[i];
				}
				if( o.exists("wp") ) {
					var arr:Array<Dynamic> = o.get("wp");
					for( i in 0...14 ) weaponPoints[i] = arr != null && i < arr.length ? arr[i] : 10;
				}
				if( o.exists("kb") ) {
					var arr:Array<Dynamic> = o.get("kb");
					for( p in 0...keyBindings.length ) {
						if( arr == null || p >= arr.length ) continue;
						var row:Array<Dynamic> = arr[p];
						for( k in 0...11 ) if( row != null && k < row.length ) keyBindings[p][k] = row[k];
					}
				}
		}
	}
	#end

	/** 载入原版 KD.ini 文本并应用 (localStorage 改动在其后重放, 本地优先) */
	public static function loadIni(text:String) {
		applyIni(text);
		#if js
		try {
			var s:String = js.Browser.window.localStorage.getItem("kd.cfg");
			if( s != null && s.length > 0 ) applyJson(haxe.Json.parse(s));
		} catch( e:Dynamic ) {}
		#end
	}

	// ---- KD.ini 读写兼容 (C sub_450FF8 读 L43050 / sub_44FE88 写 L42768) ----

	static final INI_KEYS = ["Up", "Down", "Left", "Right", "Trigger1", "Trigger2", "Trigger3", "Trigger4", "Trigger5", "Select", "Start"];
	static final SURV_NAMES = ["VeryEasy", "Easy", "Normal", "Hard", "VeryHard"];

	/** 应用原版 KD.ini 文本; 缺键保留现值。GameSpeed=除数(1..10)→speedIndex=除数-1。 */
	public static function applyIni(text:String) {
		if( text == null ) return;
		var ini = kd.parsers.IniFile.parse(text);
		inline function b(sec:String, k:String, cur:Bool, def:Bool):Bool {
			var v = ini.get(sec, k); return v == null ? cur : v != "0";
		}
		fpsDisplay = b("Config", "ShowFPS", fpsDisplay, false);
		damageDisplay = b("Config", "PutDamage", damageDisplay, true);
		speedIndex = ini.getInt("Config", "GameSpeed", speedIndex + 1) - 1;
		if( speedIndex < 0 || speedIndex > 9 ) speedIndex = 0;
		hitStop = b("Config", "HitStop", hitStop, true);
		sameChar = b("Config", "SameChar", sameChar, false);
		itemSpawn = b("Config", "UseItem", itemSpawn, true);
		friendlyFire = b("Config", "HitSameTeam", friendlyFire, false);
		weaponCount = Std.int(Math.max(0, ini.getInt("Config", "UseWeaponNum", weaponCount) % 9));
		comboMove = b("Config", "UseCombineMove", comboMove, true);
		attackButtonGuard = b("Config", "AttackButtonGuard", attackButtonGuard, true);
		terrainDamage = b("Config", "GroundDamage", terrainDamage, true);
		deathTerrainMode = Std.int(Math.max(0, ini.getInt("Config", "BlackHoleType", deathTerrainMode) % 3));
		randomMartialType = b("Config", "RandomSelectFightType", randomMartialType, false);
		for( i in 0...5 )
			survivalRecords[i] = ini.getInt("Config", "SurvivalRecord" + SURV_NAMES[i], survivalRecords[i]);
		// [KKConfig] → 勝抜き组局缺省 (k=mode4 存储 +2477..+2452); 负值/越界按 applyJson 域钳
		kkGameNum = Std.int(Math.max(1, ini.getInt("KKConfig", "GameNum", kkGameNum) % 10));
		kkIsTag = b("KKConfig", "IsTag", kkIsTag, false);
		kkPlayerNum = Std.int(Math.min(Math.max(ini.getInt("KKConfig", "PlayerNum", kkPlayerNum), 1), 8));
		kkUseItem = b("KKConfig", "IsUseItem", kkUseItem, true);
		kkWeaponNum = Std.int(Math.max(0, ini.getInt("KKConfig", "WeaponNum", kkWeaponNum) % 9));
		kkShowPoint = b("KKConfig", "ShowPoint", kkShowPoint, false);
		kkGroundDamage = b("KKConfig", "GroundDamage", kkGroundDamage, true);
		kkBlackHole = Std.int(Math.max(0, ini.getInt("KKConfig", "BlackHoleType", kkBlackHole) % 3));
		kkCombine = b("KKConfig", "UseCombineMove", kkCombine, true);
		kkHitSameTeam = b("KKConfig", "HitSameTeam", kkHitSameTeam, false);
		// [DirectDrawConfig] / [InitDevice] — 浏览器无对应后端, 存值保往返
		ddFullScreen = b("DirectDrawConfig", "FullScreen", ddFullScreen, true);
		ddBackGroundRun = b("DirectDrawConfig", "BackGroundRun", ddBackGroundRun, false);
		ddVsyncWait = b("DirectDrawConfig", "VsyncWait", ddVsyncWait, false);
		ddZoom = ini.getInt("DirectDrawConfig", "Zoom", ddZoom);
		for( p in 0...8 )
			initDevices[p] = ini.getInt("InitDevice", (p + 1) + "P", initDevices[p]);
		// [WeaponRate] 00..13 → weaponPoints
		for( i in 0...14 ) {
			var v = ini.get("WeaponRate", (i < 10 ? "0" : "") + i);
			if( v != null ) { var n = Std.parseInt(v); if( n != null ) weaponPoints[i] = n; }
		}
		// [KeyBoardAssignNP] 11 键 VK → keyBindings; [JoyStickAssignNP] → joyBindings (无存端)
		for( p in 0...8 ) {
			for( k in 0...11 ) {
				var kv = ini.get("KeyBoardAssign" + (p + 1) + "P", INI_KEYS[k]);
				if( kv != null ) { var n = Std.parseInt(kv); if( n != null ) keyBindings[p][k] = n; }
				var jv = ini.get("JoyStickAssign" + (p + 1) + "P", INI_KEYS[k]);
				if( jv != null ) { var n = Std.parseInt(jv); if( n != null ) joyBindings[p][k] = n; }
			}
		}
	}

	/** 序列化为原版 KD.ini 布局 (段序/键序与 KD.exe 写盘点 sub_44FE88 一致)。 */
	public static function toIni():String {
		var b = new StringBuf();
		inline function kv(k:String, v:Dynamic) b.add('$k = $v\n');
		inline function sec(s:String) b.add('[$s]\n');
		sec("Config");
		kv("ShowFPS", fpsDisplay ? 1 : 0); kv("PutDamage", damageDisplay ? 1 : 0);
		kv("GameSpeed", speedIndex + 1); kv("HitStop", hitStop ? 1 : 0);
		kv("SameChar", sameChar ? 1 : 0); kv("UseItem", itemSpawn ? 1 : 0);
		kv("HitSameTeam", friendlyFire ? 1 : 0); kv("UseWeaponNum", weaponCount);
		kv("UseCombineMove", comboMove ? 1 : 0); kv("AttackButtonGuard", attackButtonGuard ? 1 : 0);
		kv("GroundDamage", terrainDamage ? 1 : 0); kv("BlackHoleType", deathTerrainMode);
		kv("RandomSelectFightType", randomMartialType ? 1 : 0);
		for( i in 0...5 ) kv("SurvivalRecord" + SURV_NAMES[i], survivalRecords[i]);
		sec("KKConfig");
		kv("GameNum", kkGameNum); kv("IsTag", kkIsTag ? 1 : 0); kv("PlayerNum", kkPlayerNum);
		kv("IsUseItem", kkUseItem ? 1 : 0); kv("WeaponNum", kkWeaponNum); kv("ShowPoint", kkShowPoint ? 1 : 0);
		kv("GroundDamage", kkGroundDamage ? 1 : 0); kv("BlackHoleType", kkBlackHole);
		kv("UseCombineMove", kkCombine ? 1 : 0); kv("HitSameTeam", kkHitSameTeam ? 1 : 0);
		sec("DirectDrawConfig");
		kv("FullScreen", ddFullScreen ? 1 : 0); kv("BackGroundRun", ddBackGroundRun ? 1 : 0);
		kv("VsyncWait", ddVsyncWait ? 1 : 0); kv("Zoom", ddZoom);
		sec("InitDevice");
		for( p in 0...8 ) kv((p + 1) + "P", initDevices[p]);
		sec("WeaponRate");
		for( i in 0...14 ) kv((i < 10 ? "0" : "") + i, weaponPoints[i]);
		for( p in 0...8 ) {
			sec("JoyStickAssign" + (p + 1) + "P");
			for( k in 0...11 ) kv(INI_KEYS[k], joyBindings[p][k]);
			sec("KeyBoardAssign" + (p + 1) + "P");
			for( k in 0...11 ) kv(INI_KEYS[k], keyBindings[p][k]);
		}
		return b.toString();
	}

	public static function save() {
		#if js
		try {
			var wp = [];
			for( p in weaponPoints ) wp.push(p);
			var kb = [];
			for( row in keyBindings ) kb.push(row.copy());
			var s = haxe.Json.stringify({
				language: language, fps: fpsDisplay, spd: speedIndex, hs: hitStop, sc: sameChar,
				dd: damageDisplay, wc: weaponCount, abg: attackButtonGuard,
				rmt: randomMartialType, sr: survivalRecords.copy(), wp: wp, kb: kb,
				isp: itemSpawn, ff: friendlyFire, cm: comboMove,
				td: terrainDamage, dtm: deathTerrainMode,
				kkGameNum: kkGameNum, kkIsTag: kkIsTag, kkPlayerNum: kkPlayerNum,
				kkUseItem: kkUseItem, kkWeaponNum: kkWeaponNum, kkShowPoint: kkShowPoint,
				kkGroundDamage: kkGroundDamage, kkBlackHole: kkBlackHole,
				kkCombine: kkCombine, kkHitSameTeam: kkHitSameTeam
			});
			js.Browser.window.localStorage.setItem("kd.cfg", s);
			// 同步留一份 KD.ini 文本 (导出/调试可直接取)
			js.Browser.window.localStorage.setItem("kd_ini", toIni());
		} catch( e:Dynamic ) { trace('[CFG] save fail: $e'); }
		#end
	}

	/** C L40300-40313: N==1 全执行；其余只跳过 frame%N==0。 */
	public static function speedPercent():Float {
		var n = speedIndex % SPEEDS.length + 1;
		return n == 1 ? 100.0 : 100.0 * (n - 1) / n;
	}
}
