package kd.i18n;

#if macro
import haxe.DynamicAccess;
import haxe.Json;
import haxe.macro.Context;
import sys.io.File;

class CatalogBuild {
	public static function embed() {
		var source = File.getContent("i18n/settings.json");
		var catalog:DynamicAccess<DynamicAccess<String>> = Json.parse(source);
		var metrics = File.getContent("i18n/metrics.json");
		var font:{chars:String, advances:Array<Int>} = Json.parse(metrics);
		if( font.chars.length != font.advances.length ) throw "Invalid UI font metrics";
		for( key => row in catalog ) for( language in ["ja", "en", "zh-CN"] ) {
			var text = row.get(language);
			if( text == null || text == "" ) throw 'Missing $language translation for $key';
			if( language == "ja" && key != "language.name" ) continue;
			for( i in 0...text.length ) {
				var c = text.charAt(i);
				if( c != "\n" && font.chars.indexOf(c) < 0 )
					throw 'Missing glyph "$c" for $key. Run tools/build_ui_font.py.';
			}
		}
		Context.addResource("ui.catalog", haxe.io.Bytes.ofString(source));
		Context.addResource("ui.metrics", haxe.io.Bytes.ofString(metrics));
		Context.addResource("ui.atlas", File.getBytes("i18n/ui.bmp"));
	}
}
#end
