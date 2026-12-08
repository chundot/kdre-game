package kd.i18n;

import haxe.DynamicAccess;
import kd.core.Config;

class Locale {
	public static final languages = ["ja", "zh-CN", "en"];
	static final catalog:DynamicAccess<DynamicAccess<String>> = haxe.Json.parse(haxe.Resource.getString("ui.catalog"));

	public static function initial():String {
		#if js
		var lang = js.Browser.navigator.language.toLowerCase().split("-")[0];
		if( lang == "zh" ) return "zh-CN";
		if( lang == "en" ) return "en";
		#end
		return "ja";
	}

	public static function text(key:String):String {
		var row = catalog.get(key);
		if( row == null ) throw 'Unknown translation key: $key';
		return row.get(Config.language) ?? row.get("ja");
	}
}
