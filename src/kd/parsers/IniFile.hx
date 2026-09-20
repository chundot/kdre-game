package kd.parsers;

/**
 * IniFile — KD.ini 解析/序列化 (C `GetPrivateProfileIntA`/`WritePrivateProfileStringA` 等价物)。
 * 仅承载原版用到的最小子集: [section] / `key = value` / `;` 与 `#` 注释;
 * 键名不区分大小写 (Win32 INI 语义), 键序不保留 (写侧由 Config.toIni 输出原版固定序)。
 */
class IniFile {

	public var sections:Map<String, Map<String, String>> = new Map();

	public function new() {}

	public static function parse(text:String):IniFile {
		var ini = new IniFile();
		var cur:Map<String, String> = null;
		for( raw in text.split("\n") ) {
			var line = StringTools.trim(StringTools.replace(raw, "\r", ""));
			if( line == "" || line.charAt(0) == ";" || line.charAt(0) == "#" ) continue;
			if( line.charAt(0) == "[" ) {
				var close = line.indexOf("]");
				if( close < 0 ) continue;
				cur = new Map();
				ini.sections.set(line.substr(1, close - 1).toLowerCase(), cur);
				continue;
			}
			var eq = line.indexOf("=");
			if( eq <= 0 || cur == null ) continue;
			cur.set(StringTools.trim(line.substr(0, eq)).toLowerCase(),
				StringTools.trim(line.substr(eq + 1)));
		}
		return ini;
	}

	public function get(sec:String, key:String):Null<String> {
		var s = sections.get(sec.toLowerCase());
		return s == null ? null : s.get(key.toLowerCase());
	}

	public function getInt(sec:String, key:String, def:Int):Int {
		var v = get(sec, key);
		if( v == null ) return def;
		var n = Std.parseInt(v);
		return n == null ? def : n;
	}
}
