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

		// 光标落点 = 上次使用的槽 (原版 sub_461335 L49410: +2528 = +13124)
		sel = kd.core.StoryData.lastSaveSlot;
		if( sel < 0 || sel > 5 ) sel = 0;

		renderSlots();

		// 3. 光标
		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), this);
		refreshCursor();

		// 4. 底部说明
		refreshDescription();
	}

	/** E: 槽内容按原版 Save%02d.dat 逐字节导出下载 (二进制兼容 KD.exe) */
	function exportSlot() {
		var b = kd.core.StoryData.slotBytes(sel);
		if( b == null ) return;
		#if js
		var blob = new js.html.Blob([b.getData()], { type: "application/octet-stream" });
		var url = js.html.URL.createObjectURL(blob);
		var a = js.Browser.document.createAnchorElement();
		a.href = url;
		a.download = "Save0" + sel + ".dat";
		a.click();
		js.html.URL.revokeObjectURL(url);
		#end
		kd.res.SoundBank.playSe("Click");
	}

	/** I: 从文件选原版 .dat 导入当前槽 (SaveDat.parse 校验头) */
	function importSlot() {
		#if js
		var targetSlot = sel;
		var inp = js.Browser.document.createInputElement();
		inp.type = "file";
		inp.accept = ".dat";
		inp.onchange = function(_) {
			var f = inp.files != null && inp.files.length > 0 ? inp.files[0] : null;
			if( f == null ) return;
			var r = new js.html.FileReader();
			r.onload = function(_) {
				var ok = kd.core.StoryData.importBytes(targetSlot, haxe.io.Bytes.ofData(cast r.result));
				if( ok ) { kd.res.SoundBank.playSe("Click"); renderSlots(); }
			};
			r.readAsArrayBuffer(f);
		};
		inp.click();
		#end
	}

	/**
	 * 六槽绘制 (原版 sub_461335 L49413-49461)。
	 * 保存完成后 C 会**再次调用本段**(L49531 `sub_461335(this)`) 立即刷出新内容 —— 复刻同样重绘。
	 */
	function renderSlots() {
		if( slotsRoot == null ) return;
		slotsRoot.removeChildren();

		// 2. 绘制 6 个独立窗口 (sub_461335: 19*(i/3)+1, 7*(i%3)+1, 18, 6)
		//    槽内布局 (v10=8*tileX, v9=8*tileY):
		//      "NO%d"       @ (v10+16, v9+8)   (半宽 sub_47B7ED)
		//      名字1        @ (v10+48, v9+8)   ＆ @ (v10+88, v9+8)   名字2 @ (v10+96, v9+8)
		//      "%2d"+かいせん@ (v10+8, v9+20)/(v10+24, v9+20)
		//      "%2dPOINT"   @ (v10+8, v9+32)
		//      LV%2d ×2     @ (v10+88, v9+20)/(v10+88, v9+32)
		//    空槽: "ファイルがありません" @ (v10+48, v9+8)
		//    回合分支 (L49430-49446): 存档回合 v14=round-1; 0 → 「はじめから」,
		//      <0x11 → "%2d"(v14+1) + 「かいせん」, >=0x11 → 「さいしゅうけっせん」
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
			KFont.drawHalf(slotsRoot, x + 16, y + 8, "NO" + (i + 1), 0);
			if( data == null ) {
				KFont.drawText(slotsRoot, x + 48, y + 8, "ファイルがありません");
			} else {
				var pp:Array<Dynamic> = cast Reflect.field(data, "profiles");
				var names:Array<String> = [];
				var levels:Array<Int> = [];
				for( p in 0...2 ) {
					var prof = pp != null && p < pp.length ? pp[p] : null;
					names.push(prof == null ? "-----" : Std.string(Reflect.field(prof, "name")));
					levels.push(prof == null ? 1 : Std.int(Reflect.field(prof, "level")));
				}
				KFont.drawText(slotsRoot, x + 48, y + 8, names[0]);
				KFont.drawText(slotsRoot, x + 88, y + 8, "＆");
				KFont.drawText(slotsRoot, x + 96, y + 8, names[1]);
				// 第几回大会 + かいせん
				var round = Std.int(Reflect.field(data, "round"));
				if( round == 0 ) {
					KFont.drawText(slotsRoot, x + 8, y + 20, "はじめから");
				} else if( round < 17 ) {
					KFont.drawHalf(slotsRoot, x + 8, y + 20, KFont.half2(round + 1), 0);
					KFont.drawText(slotsRoot, x + 24, y + 20, "かいせん");
				} else {
					KFont.drawText(slotsRoot, x + 8, y + 20, "さいしゅうけっせん");
				}
				// 玩家队累计点数 (%2d POINT)，不包含其他队伍。
				var pts:Array<Dynamic> = Reflect.hasField(data, "points") ? (cast Reflect.field(data, "points") : Array<Dynamic>) : null;
				var point = 0;
				if( pts != null && pts.length > 0 ) point = Std.int(pts[0]);
				KFont.drawHalf(slotsRoot, x + 8, y + 32, KFont.half2(point) + "POINT", 0);
				// 两人等级 (半宽 "LV%2d")
				KFont.drawHalf(slotsRoot, x + 88, y + 20, "LV" + KFont.half2(levels[0]), 0);
				KFont.drawHalf(slotsRoot, x + 88, y + 32, "LV" + KFont.half2(levels[1]), 0);
			}
		}
	}

	function drawFileShortcuts() {
		var keys = kd.core.Config.keyBindings[0];
		var hints:Array<String> = [];
		if( keys == null || keys.indexOf(hxd.Key.E) < 0 ) hints.push("E:EXPORT .DAT");
		if( keys == null || keys.indexOf(hxd.Key.I) < 0 ) hints.push("I:IMPORT");
		if( hints.length > 0 ) KFont.drawHalf(descRoot, 160, 224, hints.join("  "), 0);
	}

	function refreshDescription() {
		if( descRoot != null ) descRoot.remove();
		descRoot = new h2d.Object(this);
		switch( mode ) {
			case 0:
				KFont.drawText(descRoot, 16, 208, "よみこむ　ファイルを　えらんでください");
				drawFileShortcuts();
			case 2:
				// byte_4B2F38 @(16,208) + byte_4B2F64 @(16,224) (全角空白×5 + いいよ！ + ×2 + だめだ！)
				KFont.drawText(descRoot, 16, 208, "ほんとうに　きろくして　よろしいですか？");
				KFont.drawText(descRoot, 16, 224, "　　　　　いいよ！　　だめだ！");
				// 确认光标 ">>" @ (48*sel+44, 224) (主帧 L49608)
				var bm = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), descRoot);
				bm.x = 48 * (confirmYes ? 0 : 1) + 44;
				bm.y = 224;
			case 3:
				// byte_4B2F84 @(16,208)，$1为原版心形字形。
				KFont.drawText(descRoot, 16, 208, "ばっちり　きろく　しました$1");
			default:
				// mode 1 与覆盖确认取消后 (byte_4B2FA4) 同文案
				KFont.drawText(descRoot, 16, 208, "きろくする　ファイルを　えらんでください");
				drawFileShortcuts();
		}
	}

	function refreshCursor() {
		if( cursorIcon == null ) return;
		// 原版 sub_4617E5 L49605: sub_47B91A(152*(+2528/3)+12, 56*(+2528%3)+16, ">>")
		// 注意: 152/56 是槽间距像素 (窗口 tile 19x7 → 19*8=152 / 7*8=56),
		// 光标不用 v10/v9 (那是文本基准, 含 +8 边框), 因此不能再加窗口内沿偏移。
		var col = Std.int(sel / 3);
		var row = sel % 3;
		cursorIcon.x = 152 * col + 12;
		cursorIcon.y = 56 * row + 16;
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		var ok = kd.core.UiInput.confirm();
		var cancel = kd.core.UiInput.cancelButton();

		if( mode == 3 ) {
			if( ok ) finishSave();
			return;
		}
		if( mode == 2 ) {
			if( (kd.core.UiInput.playerDirection(0, 3) ? 1 : 0) - (kd.core.UiInput.playerDirection(0, 2) ? 1 : 0) != 0 ) {
				confirmYes = !confirmYes;
				kd.res.SoundBank.playSe("Cursour");
				refreshDescription();
			}
			if( ok ) {
				kd.res.SoundBank.playSe("Click");
				if( confirmYes ) {
					kd.core.StoryData.saveSlot(sel);
					renderSlots();
					mode = 3;
				} else mode = 1;
				refreshDescription();
			} else if( cancel ) { mode = 1; refreshDescription(); }
			return;
		}

		// E/I = .dat 导出/导入 (复刻扩展, 原版无此键; 槽内容即原版二进制)
		// 玩家改键优先，扩展快捷键不能截走原版按钮或方向。
		var keys = kd.core.Config.keyBindings[0];
		if( (keys == null || keys.indexOf(hxd.Key.E) < 0) && kd.core.InputEdge.pressed(hxd.Key.E) ) { exportSlot(); return; }
		if( (keys == null || keys.indexOf(hxd.Key.I) < 0) && kd.core.InputEdge.pressed(hxd.Key.I) ) { importSlot(); return; }

		// C L49496-49504: opposite directions cancel; horizontal takes priority.
		var horizontal = (kd.core.UiInput.playerDirection(0, 3) ? 1 : 0) - (kd.core.UiInput.playerDirection(0, 2) ? 1 : 0);
		var vertical = (kd.core.UiInput.playerDirection(0, 1) ? 1 : 0) - (kd.core.UiInput.playerDirection(0, 0) ? 1 : 0);
		if( horizontal != 0 ) {
			sel = (sel + 3) % 6;
		} else if( vertical != 0 ) {
			sel = Std.int(sel / 3) * 3 + (sel % 3 + 3 + vertical) % 3;
		}
		if( horizontal != 0 || vertical != 0 ) {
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
					var p0 = kd.core.StoryData.profiles[0];
					var p1 = kd.core.StoryData.profiles[1];
					if( p0 != null && p0.baseCharId > 0 ) game.p1Char = p0.baseCharId - 1;
					if( p1 != null && p1.baseCharId > 0 ) game.p2Char = p1.baseCharId - 1;
					if( kd.core.StoryData.round == 0 ) game.gotoStoryConfig(true);
					else game.gotoAnteroom(-1, false, false);
				}
			} else {
				mode = 2;
				confirmYes = true;
				refreshDescription();
			}
		}

		if( !ok && cancel ) {
			if( mode == 0 ) game.gotoMenu();
			else if( endingEntry ) game.gotoTitle();
			else game.gotoAnteroom(game.lastRoundWinTeam, false, false);
		}
	}

	function finishSave() {
		kd.res.SoundBank.playSe("Click");
		if( endingEntry ) game.gotoTitle();
		else game.gotoAnteroom(game.lastRoundWinTeam, false, false);
	}
}
