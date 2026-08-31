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
	var mode:Int; // 0=读档, 1=保存选槽, 2=覆盖确认, 3=保存完成
	var endingEntry:Bool;
	var confirmYes = true;

	public function new(game:kd.core.Game, mode:Int = 0, endingEntry:Bool = false) {
		super();
		this.game = game;
		this.mode = mode;
		this.endingEntry = endingEntry;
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

			var data = kd.core.StoryData.saveSummary(i);
			KFont.drawText(slotsRoot, x + 24, y + 8, "NO" + KFont.fw(i + 1));
			if( data == null ) {
				KFont.drawText(slotsRoot, x + 40, y + 24, "ファイルがありません");
			} else {
				var pp:Array<Dynamic> = cast Reflect.field(data, "profiles");
				for( p in 0...2 ) {
					var prof = pp != null && p < pp.length ? pp[p] : null;
					var name = prof == null ? "-----" : Std.string(Reflect.field(prof, "name"));
					var lv = prof == null ? 1 : Std.int(Reflect.field(prof, "level"));
					KFont.drawText(slotsRoot, x + 16 + p * 72, y + 24, name);
					KFont.drawText(slotsRoot, x + 16 + p * 72, y + 36, "LV" + KFont.fw(lv));
				}
				var round = Std.int(Reflect.field(data, "round"));
				var chapter = round == 0 ? "はじめから" : (round >= 17 ? "さいしゅうけっせん" : "だい" + KFont.fw(round + 1) + "かいせん");
				KFont.drawText(slotsRoot, x + 72, y + 8, chapter);
			}
		}

		// 3. 光标
		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), this);
		refreshCursor();

		// 4. 底部说明
		refreshDescription();
	}

	function refreshDescription() {
		if( descRoot != null ) descRoot.remove();
		var msg = switch( mode ) {
			case 0: "よみこむ　ファイルを　えらんでください";
			case 1: "きろくする　ファイルを　えらんでください";
			case 2: "うわがきしても　いいですか？\n　" + (confirmYes ? "1>" : "　") + "いいよ！　" + (!confirmYes ? "1>" : "　") + "だめだ！";
			default: "ばっちり　きろく　しました\nＡボタンで　つぎへ";
		};
		descRoot = KFont.drawMulti(this, 16, 208, msg);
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
		var ok = kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER);
		var cancel = kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE);

		if( mode == 3 ) {
			if( ok ) finishSave();
			return;
		}
		if( mode == 2 ) {
			if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A)
				|| kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
				confirmYes = !confirmYes;
				kd.res.SoundBank.playSe("Cursour");
				refreshDescription();
			}
			if( ok ) {
				kd.res.SoundBank.playSe("Click");
				if( confirmYes ) {
					kd.core.StoryData.saveSlot(sel);
					mode = 3;
				} else mode = 1;
				refreshDescription();
			} else if( cancel ) { mode = 1; refreshDescription(); }
			return;
		}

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

		if( ok ) {
			// 确认音 (原版故事菜单态同模式: 确认播 Click)
			kd.res.SoundBank.playSe("Click");
			if( mode == 0 ) {
				if( kd.core.StoryData.loadSlot(sel) ) {
					game.mode = 1;
					game.storyPlayerCount = kd.core.StoryData.editMode <= 0 ? 1 : kd.core.StoryData.editMode;
					game.p2Cpu = game.storyPlayerCount == 1;
					if( kd.core.StoryData.round == 0 ) game.gotoStoryConfig();
					else game.gotoAnteroom(-1, false);
				}
			} else {
				mode = 2;
				confirmYes = true;
				refreshDescription();
			}
		}

		if( cancel ) {
			if( mode == 0 ) game.gotoMenu();
			else if( endingEntry ) game.gotoTitle();
			else game.gotoAnteroom(game.lastRoundWinTeam, false);
		}
	}

	function finishSave() {
		kd.res.SoundBank.playSe("Click");
		if( endingEntry ) game.gotoTitle();
		else game.gotoAnteroom(game.lastRoundWinTeam, false);
	}
}
