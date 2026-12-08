package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.parsers.Bmp;
import kd.parsers.StageData;
import kd.res.Assets;
import kd.res.Kd;

/**
 * 状态 21：かちぬきかくとう 地图选择 (严格复刻 KD.exe.c sub_4737C8 L56708-56830 与图 2)。
 * - 顶部标题窗 (14, 0, 12, 3): 「ステージセレクト」
 * - 左侧轮次窗 (1, 4, 18, 2*rounds+1): 列表展示 1..N 回战，光标指示当前轮，已选显示场地名
 * - 右侧预览窗 (20, 4, 19, 10):
 *   - 选关中: 显示关卡名称与 32x32 缩略图（0 为 StageSelect.bmp 问号块，1..13 为各关预览图）
 *   - 全选完: 显示原版完成确认两行文案
 * - 底部说明 (24, 208): 0 显示「ランダムで　ステージが　せんたくされます」，1..13 显示各关说明
 */
class KnockoutStagePlanState extends h2d.Object {

	static final ITEMS = kd.res.Assets.STAGE_COUNT + 1; // 0 = ランダム
	var game:kd.core.Game;
	var built = false;
	var stageIdx = 0;
	var locked = 0;
	var rouletteTick = 0;
	var thumbs:Array<h2d.Tile> = [];
	var fallbackThumbs:Array<h2d.Bitmap> = [];
	var names:Array<String> = [];
	var rawNames:Array<haxe.io.Bytes> = [];
	var helps:Array<String> = [];
	var dyn:h2d.Object;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		locked = game.knockout.stagePlan.length;
		if( locked > 0 ) stageIdx = game.knockout.stagePlan[locked - 1];
		KFont.ensure(() -> build());
	}

	function p2(n:Int):String return StringTools.lpad(Std.string(n), "0", 2);

	/** Preserve original CP932 bytes instead of re-encoding through the limited font table. */
	static function readNameBytes(data:haxe.io.Bytes):haxe.io.Bytes {
		var result = haxe.io.Bytes.alloc(0);
		var start = 0;
		while( start < data.length ) {
			var end = start;
			while( end < data.length && data.get(end) != 10 ) end++;
			var left = start;
			var right = end;
			while( left < right && isNameSpace(data.get(left)) ) left++;
			while( right > left && isNameSpace(data.get(right - 1)) ) right--;
			var marker = "#NAME";
			var match = right - left >= marker.length;
			for( i in 0...marker.length )
				if( !match || data.get(left + i) != marker.charCodeAt(i) ) { match = false; break; }
			if( match ) {
				left += marker.length;
				while( left < right && isNameSpace(data.get(left)) ) left++;
				var stop = left;
				while( stop < right && data.get(stop) != 0 ) stop++;
				result = data.sub(left, stop - left);
			}
			start = end + 1;
		}
		return result;
	}
	static inline function isNameSpace(c:Int):Bool return c == 32 || c == 9 || c == 13;

	function clippedNameBytes(stage:Int, limit:Int):haxe.io.Bytes {
		var b = rawNames[stage];
		return b == null ? haxe.io.Bytes.alloc(0) : b.sub(0, Std.int(Math.min(limit, b.length)));
	}

	// Same composition as StageSelectState.loadFallbackThumb (C 43239-43271).
	function loadFallbackThumb(idx:Int) {
		Kd.load('Stage/Stage${p2(idx)}.bmp', b -> Bmp.parse(b), bmp -> {
			if( !built || bmp == null ) return;
			Kd.load("Graphic/StageSelect.bmp", b -> Bmp.parse(b), frame -> {
				if( !built || frame == null ) return;
				var thumb = new h2d.Bitmap(h2d.Tile.fromColor(0, 32, 32, 0));
				if( bmp.width >= 176 && bmp.height >= 176 ) {
					var stageTile = Bmp2Tile.get('sel_fallback${idx}', bmp, bmp.palette, -1);
					var preview = new h2d.Bitmap(stageTile.sub(Std.int(bmp.width / 2) - 88, 0, 176, 176), thumb);
					preview.scaleX = preview.scaleY = 31 / 176;
				}
				var frameTile = Bmp2Tile.get("stagesel_frame", frame, frame.palette, 0);
				new h2d.Bitmap(frameTile.sub(0, 0, 32, 32), thumb);
				fallbackThumbs[idx] = thumb;
				if( dyn != null && idx == stageIdx ) refresh();
			});
		});
	}

	function build() {
		if( built ) return;
		built = true;

		// 1. 底图
		UiKit.menuBackground(this);

		// 2. 顶部标题窗 (14, 0, 12, 3) (KD.exe.c L56725)
		UiKit.menuWindowTiles(this, 14, 0, 12, 3, false);
		KFont.drawText(this, 128, 8, "ステージセレクト");

		names[0] = "ランダム";
		helps[0] = "ランダムで　ステージが　せんたくされます";

		// 预载 StageSelect.bmp 问号
		if( Assets.stageSelectTile != null ) {
			thumbs[0] = Assets.stageSelectTile.sub(32, 0, 32, 32);
		} else {
			Kd.load("Graphic/StageSelect.bmp", b -> Bmp.parse(b), bmp -> {
				if( bmp != null ) {
					var t = Bmp2Tile.get("stageselect", bmp, bmp.palette, 0);
					thumbs[0] = t.sub(32, 0, 32, 32);
					if( stageIdx == 0 ) refresh();
				}
			});
		}

		for( i in 1...ITEMS ) {
			var idx = i;
			names[idx] = "";
			helps[idx] = "";
			Kd.load('Stage/Stage${p2(idx)}_Select.bmp', b -> Bmp.parse(b), bmp -> {
				if( bmp == null ) { loadFallbackThumb(idx); return; }
				var t = Bmp2Tile.get('sel${idx}', bmp, bmp.palette, -1);
				thumbs[idx] = t;
				if( idx == stageIdx ) refresh();
			});
			Kd.load('Stage/Stage${p2(idx)}_data.txt', b -> b, bytes -> {
				if( bytes == null ) return;
				var text = Kd.tryUtf8(bytes);
				var info = StageData.parseInfo(idx, text == null ? Kd.bytesToSjis(bytes) : text);
				var name = readNameBytes(bytes);
				names[idx] = text == null ? Kd.bytesToSjis(name) : name.toString();
				rawNames[idx] = text == null ? name : kd.parsers.Sjis.encode(names[idx], true);
				helps[idx] = info.help;
				if( idx == stageIdx ) refresh();
			});
		}

		dyn = new h2d.Object(this);
		refresh();
	}

	function refresh() {
		dyn.removeChildren();
		var d = game.knockout;
		var rounds = d.gameCount;

		// 1. 左侧窗口: (1, 4, 18, 2 * rounds + 1) (KD.exe.c L56727)
		UiKit.menuWindowTiles(dyn, 1, 4, 18, 2 * rounds + 1, false);
		for( i in 0...rounds ) {
			var y = 16 * i + 40;
			if( i == locked ) {
				// 当前待选轮次显示光标 (KD.exe.c L56733 asc_4B3D68 = ">>" -> glyph 54)
				KFont.drawText(dyn, 16, y, ">>");
			} else {
				KFont.drawHalf(dyn, 16, y, Std.string(i + 1));
			}

			if( i < locked ) {
				// 已确定的轮次显示关卡名称 (KD.exe.c L56742-56762)
				var st = d.stagePlan[i];
				var sName = (st >= 0 && st < names.length) ? names[st] : "ランダム";
				if( sName == null || sName == "" ) {
					KFont.drawText(dyn, 32, y, "ステージ");
					KFont.drawText(dyn, 64, y, KFont.fw(st)); // C sub_47BC5A: Font00 digits, no zero padding.
				} else if( st == 0 ) KFont.drawText(dyn, 32, y, sName);
				else KFont.drawSjisPairs(dyn, 32, y, clippedNameBytes(st, 28));
			}
		}

		// 2. 右侧窗口: (20, 4, 19, 10) (KD.exe.c L56765)
		UiKit.menuWindowTiles(dyn, 20, 4, 19, 10, false);
		if( locked >= rounds ) {
			// 全部轮次选满 (KD.exe.c L56768-56769)
			KFont.drawText(dyn, 188, 52, "いじょうで　よろしければ");
			KFont.drawText(dyn, 168, 80, "けっていボタンを　おしてください$1");
		} else {
			// 关卡名称居中 (KD.exe.c L56795)
			var curName = (stageIdx >= 0 && stageIdx < names.length) ? names[stageIdx] : "ランダム";
			var noName = curName == null || curName == "";
			if( noName || stageIdx == 0 ) KFont.drawText(dyn, 236, 40, noName ? "ステージ　　" : curName, 4);
			else {
				var bytes = clippedNameBytes(stageIdx, 34);
				KFont.drawSjisPairs(dyn, 236 - 2 * bytes.length, 40, bytes);
			}
			if( noName ) KFont.drawHalf(dyn, 244, 40, p2(stageIdx));

			// 32x32 缩略图 (KD.exe.c L56801-56814)
			var tile = thumbs[stageIdx];
			if( tile != null ) {
				var bm = new h2d.Bitmap(tile, dyn);
				bm.x = 220;
				bm.y = 64;
			} else if( fallbackThumbs[stageIdx] != null ) {
				var bm = fallbackThumbs[stageIdx];
				dyn.addChild(bm);
				bm.x = 220;
				bm.y = 64;
			}
		}

		// 3. 底部说明文字 (KD.exe.c L56822-56827)
		if( locked < rounds ) {
			var h = (stageIdx >= 0 && stageIdx < helps.length) ? helps[stageIdx] : "";
			if( h != "" ) {
				KFont.drawText(dyn, 24, 208, h);
			}
		}
	}

	public function tick() {
		if( !built ) return;
		var d = game.knockout;
		var rounds = d.gameCount;
		var input = !game.inTransition();
		var horizontal = input ? (kd.core.UiInput.playerDirection(0, 3) ? 1 : 0) - (kd.core.UiInput.playerDirection(0, 2) ? 1 : 0) : 0;
		var vertical = input ? (kd.core.UiInput.playerDirection(0, 1) ? 1 : 0) - (kd.core.UiInput.playerDirection(0, 0) ? 1 : 0) : 0;
		var ok = input && kd.core.UiInput.confirm();
		var cancel = input && kd.core.UiInput.cancelButton();
		var select = input && kd.core.UiInput.select();
		var start = input && kd.core.InputEdge.pressed(kd.core.Config.keyBindings[0][10]);
		var se = kd.res.SoundBank;
		var changed = false;

		// C56637: roulette continues through curtains, before the button action.
		if( locked < rounds ) {
			if( rouletteTick > 0 ) {
				if( ++rouletteTick > 5 ) {
					rouletteTick = 1;
					stageIdx = Std.random(ITEMS);
					se.playSe("Cursour");
					changed = true;
				}
			} else if( horizontal != 0 || vertical != 0 ) {
				var step = horizontal != 0 ? horizontal : vertical * (ITEMS < 10 ? 10 - ITEMS : 10);
				stageIdx = (stageIdx + step + ITEMS * 2) % ITEMS;
				se.playSe("Cursour");
				changed = true;
			}
		}
		if( ok ) {
			se.playSe("Click");
			if( locked < rounds ) {
				d.stagePlan.push(stageIdx);
			}
			locked++;
			if( locked > rounds ) game.gotoKnockoutLineup();
			changed = true;
		} else if( cancel ) {
			if( locked > 0 ) {
				locked--;
				d.stagePlan.pop();
			}
			// Undo only removes the locked entry; the current candidate is unchanged.
			changed = true;
		} else if( select ) {
			rouletteTick = rouletteTick == 0 ? 1 : 0;
		} else if( start ) {
			while( d.stagePlan.length < rounds ) d.stagePlan.push(Std.random(ITEMS));
			locked = rounds + 1;
			se.playSe("Click");
			game.gotoKnockoutLineup();
			changed = true;
		}
		if( changed ) refresh();
	}
}
