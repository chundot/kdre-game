package kd.core;

/**
 * Config — 全局配置单一来源 (对应原版 KD.ini / コンフィグ 持久化结构)。
 * ConfigState 与 StoryConfigState 的 UI 只读写这里; 引擎消费点:
 *   speed        → Main/Game 逻辑节拍 (ゲームスピード)
 *   hitStop      → Battle.applyHit 命中停顿
 *   damageDisplay→ BattleScene.spawnHitFx 伤害数字
 *   fpsDisplay   → Main FPS 角标
 *   sameChar     → CharSelectState 同角色光标限制
 *   weaponCount / weaponRates → 武器投放系统 (未实装, 先持久化)
 *   attackButtonGuard → Fighter.GUARD 保持条件
 *   randomMartialType → CharSelectState 随机选人时连流派一起随机
 */
class Config {

	public static var fpsDisplay:Bool = false;
	public static var speedIndex:Int = 0;       // 0..9 → SPEEDS 表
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

	public static final SPEEDS:Array<String> = ["100%", " 50%", " 66%", " 75%", " 80%", " 83%", " 85%", " 87%", " 88%", " 90%"];

	static var loaded = false;

	/** localStorage 读取 (KD.ini 等价物) */
	public static function load() {
		if( loaded ) return;
		loaded = true;
		#if js
		try {
			var s:String = js.Browser.window.localStorage.getItem("kd.cfg");
			if( s != null && s.length > 0 ) {
				var o:haxe.DynamicAccess<Dynamic> = haxe.Json.parse(s);
				if( o.exists("fps") ) fpsDisplay = o.get("fps") == true;
				if( o.exists("spd") ) speedIndex = o.get("spd");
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
		} catch( e:Dynamic ) { trace('[CFG] load fail: $e'); }
		#end
	}

	public static function save() {
		#if js
		try {
			var wp = [];
			for( p in weaponPoints ) wp.push(p);
			var kb = [];
			for( row in keyBindings ) kb.push(row.copy());
			var s = haxe.Json.stringify({
				fps: fpsDisplay, spd: speedIndex, hs: hitStop, sc: sameChar,
				dd: damageDisplay, wc: weaponCount, abg: attackButtonGuard,
				rmt: randomMartialType, sr: survivalRecords.copy(), wp: wp, kb: kb,
				isp: itemSpawn, ff: friendlyFire, cm: comboMove,
				td: terrainDamage, dtm: deathTerrainMode
			});
			js.Browser.window.localStorage.setItem("kd.cfg", s);
		} catch( e:Dynamic ) { trace('[CFG] save fail: $e'); }
		#end
	}

	/** 游戏速度百分比 (逻辑帧执行率): 100/50/66/75/80/83/85/87/88/90 */
	public static function speedPercent():Int {
		return switch( speedIndex % SPEEDS.length ) {
			case 1: 50;
			case 2: 66;
			case 3: 75;
			case 4: 80;
			case 5: 83;
			case 6: 85;
			case 7: 87;
			case 8: 88;
			case 9: 90;
			default: 100;
		};
	}
}
