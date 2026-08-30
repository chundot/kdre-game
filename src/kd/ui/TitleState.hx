package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.parsers.Bmp;
import kd.res.Kd;

/**
 * TitleState — 标题画面 (复刻 KD.exe 状态 2: sub_453A31 / sub_453AAA)。
 * 原版仅在 (0,0) 以 100% 缩放整屏绘制 Graphic/Title.bmp (320x240),
 * 无任何叠加文字; P1 拳/踢/防御键 (sub_476DC7) 进入菜单。
 */
class TitleState extends h2d.Object {

	var game:kd.core.Game;
	var bg:h2d.Bitmap;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		Kd.load("Graphic/Title.bmp", b -> Bmp.parse(b), bmp -> {
			var t = Bmp2Tile.get("title", bmp, bmp.palette, -1);
			bg = new h2d.Bitmap(t, this);
		});
		KFont.ensure(() -> {});
	}

	public function tick() {
		if( game.inTransition() ) return;
		// 原版: P1 拳/踢/防御 (按钮 0/1/2); 复刻版映射 J/K/L + Enter/Space
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.L)
			|| kd.core.InputEdge.pressed(hxd.Key.ENTER) || kd.core.InputEdge.pressed(hxd.Key.SPACE) ) {
			// 确认音 (sub_453AAA L44168: 任意确认键播 Click 后转菜单)
			kd.res.SoundBank.playSe("Click");
			game.gotoMenu();
		}
	}
}
