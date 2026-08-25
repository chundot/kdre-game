package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.parsers.Bmp;
import kd.res.Assets;
import kd.res.Kd;

/**
 * TitleState — 标题画面 (Title.bmp + 按键提示)。
 */
class TitleState extends h2d.Object {

	var game:kd.core.Game;
	var blink = 0;
	var bg:h2d.Bitmap;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		// 背景
		Kd.load("Graphic/Title.bmp", b -> Bmp.parse(b), bmp -> {
			var t = Bmp2Tile.get("title", bmp, bmp.palette, -1);
			bg = new h2d.Bitmap(t, this);
			bg.scaleX = 2;
			bg.scaleY = 2;
		});
		// 提示
		var hint = UiKit.text("PRESS START / 任意键", 200, 420, this, 0xffcc00, 20);
		hint.alpha = 0;
		prompt = hint;
	}

	var prompt:h2d.Text;
	var tickCount = 0;

	public function tick() {
		tickCount++;
		if( prompt != null ) {
			prompt.alpha = (tickCount / 20) % 2 < 1 ? 1 : 0.1;
		}
		// 任意键进入菜单 (排除纯方向键? 原版任意键)
		if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) || hxd.Key.isPressed(hxd.Key.SPACE) ) {
			game.gotoMenu();
		}
	}
}