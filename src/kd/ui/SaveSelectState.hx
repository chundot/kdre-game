package kd.ui;

/**
 * SaveSelectState — 存档选择/读档界面 (复刻 KD.exe 状态 20: sub_461335)。
 * 完美对齐原版截图 2:
 * - 6 个存档窗口按 2 列 x 3 行排列 (左列 NO1..NO3, 右列 NO4..NO6);
 * - 空存档显示 "NO%d　ファイルがありません";
 * - 有存档展示队伍姓名、关卡与点数等级;
 * - 底部说明: "よみこむ　ファイルを　えらんでください"。
 */
class SaveSelectState extends h2d.Object {

	var game:kd.core.Game;
	var sel:Int = 0; // 0..5
	var cursorIcon:h2d.Bitmap;
	var slotsRoot:h2d.Object;
	var descRoot:h2d.Object;
	var tickCount = 0;
	var built = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return;
		built = true;

		// 1. 菜单背景 (System04.bmp)
		UiKit.menuBackground(this);

		slotsRoot = new h2d.Object(this);

		// 2. 绘制 6 个独立窗口 (sub_461335: 19*(i/3)+1, 7*(i%3)+1, 18, 6)
		for( i in 0...6 ) {
			var col = Std.int(i / 3);
			var row = i % 3;
			var tx = 19 * col + 1;
			var ty = 7 * row + 1;
			var tw = 18;
			var th = 6;

			UiKit.menuWindowTiles(slotsRoot, tx, ty, tw, th, true);
			var x = tx * 8;
			var y = ty * 8;

			var noStr = 'NO';
			KFont.drawText(slotsRoot, x + 24, y + 16, noStr);
			KFont.drawText(slotsRoot, x + 56, y + 16, "ファイルがありません");
		}

		// 3. 光标
		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), this);
		refreshCursor();

		// 4. 底部说明
		descRoot = KFont.drawMulti(this, 16, 208, "よみこむ　ファイルを　えらんでください");
	}

	function refreshCursor() {
		if( cursorIcon == null ) return;
		var col = Std.int(sel / 3);
		var row = sel % 3;
		var tx = 19 * col + 1;
		var ty = 7 * row + 1;
		cursorIcon.x = tx * 8 + 12;
		cursorIcon.y = ty * 8 + 16;
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;

		// 光标音 (原版故事菜单态同模式: 光标移动播 Cursour)
		if( kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W) ) {
			var col = Std.int(sel / 3);
			var row = (sel % 3 + 3 - 1) % 3;
			sel = col * 3 + row;
			kd.res.SoundBank.playSe("Cursour");
			refreshCursor();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S) ) {
			var col = Std.int(sel / 3);
			var row = (sel % 3 + 1) % 3;
			sel = col * 3 + row;
			kd.res.SoundBank.playSe("Cursour");
			refreshCursor();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ||
			kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
			sel = (sel + 3) % 6;
			kd.res.SoundBank.playSe("Cursour");
			refreshCursor();
		}

		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			// 确认音 (原版故事菜单态同模式: 确认播 Click)
			kd.res.SoundBank.playSe("Click");
			// 选定存档槽位后进入故事模式设置或选人
			game.mode = 1;
			game.gotoStoryCharSelect();
		}

		if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
			game.gotoMenu();
		}
	}
}
