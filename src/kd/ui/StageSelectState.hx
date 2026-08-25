package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.parsers.Bmp;
import kd.parsers.StageData;
import kd.res.Kd;

/**
 * StageSelectState — 场地选择 (13 关: 左右切换 + 缩略图 + 名称/解说)。
 */
class StageSelectState extends h2d.Object {

	static final STAGE_INFO:Array<String> = [
		"ノーマルステージ",
		"ヒーローショー",
		"ステージ倉庫",
		"溶岩工場",
		"廃ビル",
		"工事現場",
		"神殿",
		"ビーチ",
		"オフィス",
		"夜の倉庫",
		"沙漠",
		"雪山",
		"火山"
	];

	var game:kd.core.Game;
	var stageIdx = 0;
	var thumb:h2d.Bitmap;
	var nameText:h2d.Text;
	var helpText:h2d.Text;
	var selText:h2d.Text;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;

		UiKit.text("=== ステージ選択 ===", 150, 20, this, 0xffcc00, 24);

		thumb = new h2d.Bitmap(null, this);
		thumb.x = 120;
		thumb.y = 90;

		nameText = UiKit.text("", 150, 330, this, 0xffffff, 22);
		helpText = UiKit.text("", 150, 365, this, 0x9fd8ff, 18);
		selText = UiKit.text("", 150, 400, this, 0xffcc88, 18);

		loadThumb();
		updateLabels();
	}

	function num(n:Int):String return StringTools.lpad(Std.string(n), "0", 2);

	function loadThumb() {
		var idx = stageIdx + 1;
		Kd.load('Stage/Stage${num(idx)}_Select.bmp', b -> Bmp.parse(b), bmp -> {
			if( bmp == null ) return;
			var t = Bmp2Tile.get('sel$idx', bmp, bmp.palette, -1);
			thumb.tile = t;
			thumb.scaleX = 2;
			thumb.scaleY = 2;
		});
	}

	function updateLabels() {
		var idx = stageIdx + 1;
		nameText.text = 'Stage ${num(idx)} — ${STAGE_INFO[stageIdx]}';
		helpText.text = '← → 切换场地   (从 Stage01 开始实装 13 关)';
		selText.text = '${idx} / 13   J 确定   K 返回';
	}

	public function tick() {
		if( hxd.Key.isPressed(hxd.Key.LEFT) || hxd.Key.isPressed(hxd.Key.A) ) {
			stageIdx = (stageIdx + 12) % 13;
			loadThumb();
			updateLabels();
		}
		if( hxd.Key.isPressed(hxd.Key.RIGHT) || hxd.Key.isPressed(hxd.Key.D) ) {
			stageIdx = (stageIdx + 1) % 13;
			loadThumb();
			updateLabels();
		}
		if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
			game.stageId = stageIdx + 1;
			game.gotoBattle();
		}
		if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
			game.gotoCharSelect();
		}
	}
}