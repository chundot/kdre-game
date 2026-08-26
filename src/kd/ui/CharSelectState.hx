package kd.ui;

import kd.fighter.CharGfx;
import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.res.Assets;

/**
 * CharSelectState — 角色选择 (320x240 原生布局)。
 * 头像格: Face.bmp 每角色 16x8 五官切片 (row=faceId), 2x 放大;
 * 标题 "キャラクターセレクト" (exe 0x4B0B74); 状态行用原版用语
 * (てわざ/あしわざ/なげわざ/ぶき/すばやさ/ぼうぎょ, exe 0x4B1F40..)。
 */
class CharSelectState extends h2d.Object {

	var game:kd.core.Game;
	var sel = 0;
	var palSel = 0;
	var player = 0;
	var preview:FighterSprite;
	var previewRoot:h2d.Object;
	var gridRoot:h2d.Object;
	var cursorG:h2d.Graphics;
	var infoRoot:h2d.Object = null;
	var tickCount = 0;
	var built = false;

	static final GX = 8;
	static final GY = 34;
	static final CELL_W = 32;
	static final CELL_H = 16;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return;
		built = true;

		// 菜单背景 (System04.bmp)
		UiKit.menuBackground(this);

		UiKit.menuWindowTiles(this, 8, 1, 24, 3, true);
		KFont.drawText(this, 160, 10, "キャラクターセレクト", 4);

		// 头像格 (Face.bmp 切片)
		gridRoot = new h2d.Object(this);
		var faceTile = Bmp2Tile.get("face", Assets.faceBmp, Assets.faceBmp.palette, 0);
		for( i in 0...Assets.chars.length ) {
			var faceId = Assets.chars[i].faceId;
			var bm = new h2d.Bitmap(faceTile.sub(0, faceId * 8, 16, 8), gridRoot);
			bm.x = GX + (i % 8) * CELL_W;
			bm.y = GY + Std.int(i / 8) * CELL_H;
			bm.scaleX = 2;
			bm.scaleY = 2;
		}
		cursorG = new h2d.Graphics(this);

		previewRoot = new h2d.Object(this);
		previewRoot.x = 40;
		previewRoot.y = 168;
		refreshPreview();
		updateLabels();
	}

	function refreshPreview() {
		if( previewRoot == null ) return;
		previewRoot.removeChildren();
		preview = CharGfx.preview(fromId(sel), palSel, previewRoot);
		preview.x = 24;
		preview.y = 40;
	}

	function fromId(i:Int):Int return i % Assets.chars.length;

	function updateLabels() {
		if( !built ) return;
		if( cursorG != null ) {
			cursorG.clear();
			var cx = GX + (sel % 8) * CELL_W - 2;
			var cy = GY + Std.int(sel / 8) * CELL_H - 2;
			cursorG.lineStyle(1, player == 0 ? 0xffffff : 0xff6060, 1);
			cursorG.drawRect(cx, cy, CELL_W + 3, CELL_H + 3);
		}
		if( infoRoot != null ) infoRoot.remove();
		infoRoot = new h2d.Object(this);
		var c = Assets.chars[fromId(sel)];
		var head = player == 0 ? "1>　つかうキャラ?" : "2>　つかうキャラ?";
		KFont.drawText(infoRoot, 110, 152, head);
		// 原版状态用语 (exe 0x4B1F34..): ＨＰ/てわざ/あしわざ/なげわざ/ぶき/すばやさ/ぼうぎょ
		KFont.drawText(infoRoot, 110, 168,
			'ＨＰ${fw(c.hp)}　て${fw(c.punch)}　あし${fw(c.kick)}');
		KFont.drawText(infoRoot, 110, 184,
			'なげ${fw(c.thw)}　ぶき${fw(c.weapon)}　はや${fw(c.agl)}');
		KFont.drawText(infoRoot, 110, 200,
			'ぼう${fw(c.def)}　いろ${fw(palSel + 1)}/13');
		KFont.drawText(infoRoot, 16, 226, "カーソル　で　えらんで　Ｊけってい　Ｋもどる");
	}

	static function fw(n:Int):String {
		var s = Std.string(n);
		var out = "";
		for( i in 0...s.length ) {
			var d = s.charCodeAt(i) - "0".code;
			out += String.fromCharCode(0xFF10 + d);
		}
		return out;
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		tickCount++;
		var changed = false;
		if( hxd.Key.isPressed(hxd.Key.LEFT) || hxd.Key.isPressed(hxd.Key.A) ) {
			sel = (sel + Assets.chars.length - 1) % Assets.chars.length;
			changed = true;
		}
		if( hxd.Key.isPressed(hxd.Key.RIGHT) || hxd.Key.isPressed(hxd.Key.D) ) {
			sel = (sel + 1) % Assets.chars.length;
			changed = true;
		}
		if( hxd.Key.isPressed(hxd.Key.UP) || hxd.Key.isPressed(hxd.Key.W) ) {
			palSel = (palSel + 12) % 13;
			changed = true;
		}
		if( hxd.Key.isPressed(hxd.Key.DOWN) || hxd.Key.isPressed(hxd.Key.S) ) {
			palSel = (palSel + 1) % 13;
			changed = true;
		}
		if( changed ) {
			refreshPreview();
			updateLabels();
		}
		if( preview != null && tickCount % 40 == 0 ) {
			CharGfx.setFrame(preview, tickCount % 80 == 0 ? 4 : 0);
		}
		var confirm = hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER);
		if( confirm ) {
			if( player == 0 ) {
				game.p1Char = fromId(sel);
				game.p1Pal = palSel;
				player = 1;
				if( game.p2Cpu ) {
					game.p2Char = Std.int(Math.random() * Assets.chars.length);
					game.p2Pal = Std.int(Math.random() * 13);
					game.gotoStageSelect();
				} else {
					sel = 0;
					palSel = 0;
					refreshPreview();
					updateLabels();
				}
			} else {
				game.p2Char = fromId(sel);
				game.p2Pal = palSel;
				game.gotoStageSelect();
			}
		}
		if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
			if( player == 1 && !game.p2Cpu ) {
				player = 0;
				refreshPreview();
				updateLabels();
			} else {
				game.gotoMenu();
			}
		}
	}
}
