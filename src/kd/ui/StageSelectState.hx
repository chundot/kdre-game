package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.parsers.Bmp;
import kd.parsers.StageData;
import kd.res.Kd;

/**
 * StageSelectState — 场地选择 (复刻 KD.exe 状态 5)。
 * 原版加载 13 张 Stage%02d_Select.bmp 缩略图 (64x32) + "ステージ　セレクト" 标题
 * (exe 0x4B1550); 场地名称/解说来自 Stage%02d_data.txt (#NAME/#HELP, Shift-JIS)。
 */
class StageSelectState extends h2d.Object {

	static final COLS = 5;
	static final THUMB_W = 64;
	static final THUMB_H = 32;
	static final GRID_X = 8;
	static final GRID_Y = 40;
	static final STEP_X = 62;
	static final STEP_Y = 44;

	var game:kd.core.Game;
	var stageIdx = 0;
	var thumbs:Array<h2d.Bitmap> = [];
	var names:Array<String> = [];
	var helps:Array<String> = [];
	var nameText:h2d.Object;
	var helpText:h2d.Object;
	var numText:h2d.Object;
	var cursorG:h2d.Graphics;
	var built = false;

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

		// 标题窗口 "ステージ　セレクト" (exe 0x4B1550)
		UiKit.menuWindowTiles(this, 8, 1, 24, 3, true);
		KFont.drawText(this, 160, 10, "ステージ　セレクト", 4);

		for( i in 0...13 ) {
			var idx = i;
			names[idx] = 'Stage ${idx + 1}';
			helps[idx] = "";
			Kd.load('Stage/Stage${p2(idx + 1)}_Select.bmp', b -> Bmp.parse(b), bmp -> {
				if( bmp == null || !built ) return;
				var t = Bmp2Tile.get('sel${idx + 1}', bmp, bmp.palette, -1);
				var cx = idx % COLS;
				var cy = Std.int(idx / COLS);
				var bm = new h2d.Bitmap(t, this);
				bm.x = GRID_X + cx * STEP_X + Std.int((THUMB_W - bmp.width) / 2);
				bm.y = GRID_Y + cy * STEP_Y;
				thumbs[idx] = bm;
			});
			Kd.loadText('Stage/Stage${p2(idx + 1)}_data.txt', t -> {
				if( t == null || !built ) return;
				var info = StageData.parseInfo(idx + 1, t);
				names[idx] = info.name;
				helps[idx] = info.help;
				if( idx == stageIdx ) updateLabels();
			});
		}
		cursorG = new h2d.Graphics(this);
		nameText = KFont.drawText(this, 16, 178, "");
		helpText = KFont.drawMulti(this, 16, 194, "");
		numText = KFont.drawText(this, 16, 226, "");
		updateLabels();
	}

	function p2(n:Int):String return StringTools.lpad(Std.string(n), "0", 2);

	function updateLabels() {
		if( cursorG != null ) {
			cursorG.clear();
			var cx = GRID_X + (stageIdx % COLS) * STEP_X - 2;
			var cy = GRID_Y + Std.int(stageIdx / COLS) * STEP_Y - 2;
			cursorG.lineStyle(1, 0xffffff, 1);
			cursorG.drawRect(cx, cy, THUMB_W + 3, THUMB_H + 3);
		}
		if( nameText != null ) {
			nameText.remove();
			nameText = KFont.drawText(this, 16, 178, names[stageIdx]);
			helpText.remove();
			helpText = KFont.drawMulti(this, 16, 194, helps[stageIdx] == "" ? "　" : helps[stageIdx]);
			numText.remove();
			// 原版: "ステージ　　" + 番号 (exe 0x4B1574); 数字用全角 (字体表无 ASCII)
			numText = KFont.drawText(this, 168, 10, "ステージ　" + KFont.fw(stageIdx + 1));
		}
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		// 移动音 (原版 sub_47336A L56649 垂直 / L56656 水平均播 Cursour)
		if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) {
			stageIdx = (stageIdx + 12) % 13;
			kd.res.SoundBank.playSe("Cursour");
			updateLabels();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
			stageIdx = (stageIdx + 1) % 13;
			kd.res.SoundBank.playSe("Cursour");
			updateLabels();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W) ) {
			stageIdx = (stageIdx + 13 - 5) % 13;
			kd.res.SoundBank.playSe("Cursour");
			updateLabels();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S) ) {
			stageIdx = (stageIdx + 5) % 13;
			kd.res.SoundBank.playSe("Cursour");
			updateLabels();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			// 确认音 (原版 L56666: 确认播 Click)
			kd.res.SoundBank.playSe("Click");
			game.stageId = stageIdx + 1;
			game.gotoBattle();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
			game.gotoCharSelect();
		}
	}
}
