package kd.ui;

import kd.core.StoryData.StoryProfile;

/**
 * CharCreateState — オリジナルキャラエディット (复刻 KD.exe 状态 13: init sub_457930 / 帧 sub_457F11)。
 *
 * 行光标机 (+2566, 进入时 =4):
 *   行 0 名字假名矩阵 (byte_4B0710: ひらがな/カタカナ 6 行, 右列 ゛゜ー/切换/すすむ/もどる/END);
 *   行 1 誕生日 (月 1..12, 日按月长环绕; 「（　座）」= 星座 12 段 L46125-46209);
 *   行 2 けつえき型 (Ａ/Ｂ/ＡＢ/Ｏ, profile+15);
 *   行 3 これで　いいですか？ いいよ！/だめだ！ (いいよ → sub_45948C 生成数值 → 状态 14);
 *   行 4 %dPさん　オリジナルの　キャラを　エディットしますか？ します/しません (しません → 状态 14 相位 3)。
 * 多人: 2P 模式逐人编辑 (1P → 2P); 1P 模式编完后由 1P 选 CPU 同伴 (状态 14 相位 1)。
 */
class CharCreateState extends h2d.Object {

	static final HIRAGANA_GRID = [
		["あ", "い", "う", "え", "お", "は", "ひ", "ふ", "へ", "ほ", "゛", "゜"],
		["か", "き", "く", "け", "こ", "ま", "み", "む", "め", "も", "ー", ""],
		["さ", "し", "す", "せ", "そ", "や", "",   "ゆ", "",   "よ", "カタカナ", ""],
		["た", "ち", "つ", "て", "と", "ら", "り", "る", "れ", "ろ", "すすむ", ""],
		["な", "に", "ぬ", "ね", "の", "わ", "",   "を", "",   "ん", "もどる", ""],
		["ぁ", "ぃ", "ぅ", "ぇ", "ぉ", "っ", "ゃ", "ゅ", "ょ", "",   "ＥＮＤ", ""],
	];

	static final KATAKANA_GRID = [
		["ア", "イ", "ウ", "エ", "オ", "ハ", "ヒ", "フ", "ヘ", "ホ", "゛", "゜"],
		["カ", "キ", "ク", "ケ", "コ", "マ", "ミ", "ム", "メ", "モ", "ー", ""],
		["サ", "シ", "ス", "セ", "ソ", "ヤ", "",   "ユ", "",   "ヨ", "ひらがな", ""],
		["タ", "チ", "ツ", "テ", "ト", "ラ", "リ", "ル", "レ", "ロ", "すすむ", ""],
		["ナ", "ニ", "ヌ", "ネ", "ノ", "ワ", "",   "ヲ", "",   "ン", "もどる", ""],
		["ァ", "ィ", "ゥ", "ェ", "ォ", "ッ", "ャ", "ュ", "ョ", "",   "ＥＮＤ", ""],
	];

	static final BLOODS = ["Ａ", "Ｂ", "ＡＢ", "Ｏ"];

	var game:kd.core.Game;
	var editIdx:Int = 0;
	var row:Int = 4;              // +2566 行光标 (进入时 =4)
	var promptSel:Int = 0;        // します/しません
	var confirmSel:Int = 0;       // いいよ！/だめだ！
	var bloodSel:Int = 0;
	var isKatakana:Bool = false;
	var curRow:Int = 0;
	var curCol:Int = 0;

	var infoRoot:h2d.Object;
	var gridRoot:h2d.Object;
	var cursorIcon:h2d.Bitmap;
	var playerCursor:h2d.Bitmap;
	var descRoot:h2d.Object;
	var choiceRoot:h2d.Object;
	var dateSel:Int = 0;          // 誕生日副光标 +2528: 0=月 1=日 (最后调整的方向)
	var tickCount = 0;
	var built = false;

	public function new(game:kd.core.Game, editIdx:Int) {
		super();
		this.game = game;
		this.editIdx = editIdx;
		row = 4;
		KFont.ensure(() -> build());
	}

	function profile():kd.core.StoryProfile {
		return kd.core.StoryData.profiles[editIdx];
	}

	function build() {
		if( built ) return;
		built = true;

		UiKit.menuBackground(this);

		// 上窗 (6,0 / 28x7): 名字 / けつえき型 / 誕生日
		UiKit.menuWindowTiles(this, 6, 0, 28, 7, true);
		infoRoot = new h2d.Object(this);

		// 下窗 (6,7 / 28x17): 假名矩阵
		UiKit.menuWindowTiles(this, 6, 7, 28, 17, true);
		gridRoot = new h2d.Object(this);

		cursorIcon = new h2d.Bitmap(KFont.pairGlyphTile(">>"), this);
		playerCursor = new h2d.Bitmap(KFont.playerCursorTile(editIdx), this);

		refreshInfo();
		refreshGrid();
		refreshChoices();
	}

	function refreshInfo() {
		if( infoRoot == null ) return;
		infoRoot.removeChildren();
		var p = profile();
		// 名字本体 @(72,16) 每帧重画不闪 (L46103)
		if( p.name != "" ) KFont.drawText(infoRoot, 72, 16, p.name);
		// 名字占位横线 5 格 @(72+8n, 22) 常亮; 相位0光标格按 (tick/2)%2 闪烁隐藏 (L46104-46109)
		for( i in 0...5 ) {
			if( row == 0 && i == p.name.length && (Std.int(tickCount / 2) % 2) == 0 ) continue;
			KFont.drawText(infoRoot, 72 + i * 8, 22, "ー");
		}
		// けつえき型: 标签 @(184,16) 值 @(224,24) 型 @(240,24); 相位2以 (tick/2)%4 规则闪烁 (L46212-46234)
		KFont.drawText(infoRoot, 184, 16, "けつえき型");
		if( !(row == 2 && (Std.int(tickCount / 2) % 4) == 0) ) KFont.drawText(infoRoot, 224, 24, BLOODS[p.blood]);
		KFont.drawText(infoRoot, 240, 24, "型");
		// 誕生日: 值 @(120,40)/(144,40) 月/日标签 @(136,40)/(160,40);
		// 相位1 仅当前副光标 (月/日) 以 (tick/2)%4 规则闪烁, 另一个常亮 (L46110-46124)
		KFont.drawText(infoRoot, 72, 40, "誕生日");
		if( !(row == 1 && dateSel == 0 && (Std.int(tickCount / 2) % 4) == 0) )
			KFont.drawText(infoRoot, 120, 40, KFont.fw(p.month));
		KFont.drawText(infoRoot, 136, 40, "月");
		if( !(row == 1 && dateSel == 1 && (Std.int(tickCount / 2) % 4) == 0) )
			KFont.drawText(infoRoot, 144, 40, KFont.fw(p.day));
		KFont.drawText(infoRoot, 160, 40, "日");
		KFont.drawText(infoRoot, 192, 40, "（" + kd.core.StoryData.zodiac(p.month, p.day) + "座）");
		// 行选择高亮: 血型/生日行在对应文本下画光标
		cursorIcon.visible = row == 0;
	}

	function refreshGrid() {
		if( gridRoot == null ) return;
		gridRoot.removeChildren();
		var grid = isKatakana ? KATAKANA_GRID : HIRAGANA_GRID;
		for( r in 0...grid.length ) {
			var y = 72 + r * 18;
			for( c in 0...grid[r].length ) {
				var char = grid[r][c];
				if( char == "" ) continue;
				var x = (c < 5) ? (68 + c * 16) : ((c < 10) ? (156 + (c - 5) * 16) : (c == 11 ? 248 : 232));
				KFont.drawText(gridRoot, x, y, char);
			}
		}
		refreshCursor();
	}

	function refreshCursor() {
		if( cursorIcon == null ) return;
		var y = 72 + curRow * 18;
		var x = (curCol < 5) ? (56 + curCol * 16) : ((curCol < 10) ? (144 + (curCol - 5) * 16) : 220);
		cursorIcon.x = x;
		cursorIcon.y = y;
	}

	/** 底部行: 行 4 = エディット提示, 行 3 = 确认, 其余 = 说明 */
	function refreshChoices() {
		if( choiceRoot != null ) choiceRoot.remove();
		choiceRoot = new h2d.Object(this);
		var p = profile();
		if( row == 4 ) {
			KFont.drawText(choiceRoot, 16, 208, (editIdx + 1) + "Ｐさん　オリジナルの　キャラを　エディットしますか？");
			KFont.drawText(choiceRoot, 124, 224, "します");
			KFont.drawText(choiceRoot, 172, 224, "しません");
			cursorIcon.visible = false;
			playerCursor.x = (promptSel == 0 ? 112 : 160);
			playerCursor.y = 224;
			playerCursor.visible = true;
		} else if( row == 3 ) {
			KFont.drawText(choiceRoot, 96, 208, "これで　いいですか？");
			KFont.drawText(choiceRoot, 124, 224, "いいよ！");
			KFont.drawText(choiceRoot, 172, 224, "だめだ！");
			cursorIcon.visible = false;
			playerCursor.x = (confirmSel == 0 ? 112 : 160);
			playerCursor.y = 224;
			playerCursor.visible = true;
		} else {
			playerCursor.visible = false;
			cursorIcon.visible = row == 0;
			var msg = row == 0 ? "なまえを　にゅうりょく　してください"
				: row == 1 ? "せいたんびを　せってい　してください"
				: "けつえきがたを　せってい　してください";
			KFont.drawText(choiceRoot, 16, 208, (editIdx + 1) + "Ｐさん　" + msg);
		}
		if( descRoot != null ) descRoot.remove();
	}

	function setRow(r:Int) {
		row = r;
		if( r == 1 ) dateSel = 0; // 誕生日从月开始
		refreshInfo();
		refreshGrid();
		refreshChoices();
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;
		// 名字横线/血型/月日的闪烁相位每帧重画 (原版 sub_457F11 末段 46096-46264 每帧重绘)
		if( row >= 0 && row <= 2 ) refreshInfo();

		var grid = isKatakana ? KATAKANA_GRID : HIRAGANA_GRID;
		var se = kd.res.SoundBank;

		var up = kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W);
		var down = kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S);
		var left = kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A);
		var right = kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D);
		var ok = kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER);
		var cancel = kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE);

		if( row == 4 ) {
			// エディットしますか？ します/しません
			if( left || right ) {
				promptSel = (promptSel + 1) % 2;
				se.playSe("Cursour");
				refreshChoices();
			}
			if( ok ) {
				se.playSe("Click");
				if( promptSel == 0 ) {
					setRow(0); // します → 名字矩阵
				} else {
					// しません → 状态 14 相位 3 (しようするキャラ選択)
					profile().created = false;
					game.storySelectPhase = 3;
					game.gotoStoryCharSelect();
				}
			} else if( cancel ) {
				game.gotoStoryConfig();
			}
			return;
		}

		if( row == 0 ) {
			// 名字假名矩阵
			if( up ) { curRow = (curRow + grid.length - 1) % grid.length; se.playSe("Cursour"); refreshCursor(); }
			if( down ) { curRow = (curRow + 1) % grid.length; se.playSe("Cursour"); refreshCursor(); }
			if( left ) { curCol = (curCol + 12 - 1) % 12; se.playSe("Cursour"); refreshCursor(); }
			if( right ) { curCol = (curCol + 1) % 12; se.playSe("Cursour"); refreshCursor(); }
			if( ok ) {
				var char = grid[curRow][curCol];
				if( char == "カタカナ" || char == "ひらがな" ) {
					isKatakana = !isKatakana;
					se.playSe("Click");
					refreshGrid();
				} else if( char == "すすむ" ) {
					se.playSe("Cursour");
				} else if( char == "もどる" ) {
					if( profile().name.length > 0 ) {
						profile().name = profile().name.substr(0, profile().name.length - 1);
						se.playSe("Cursour");
						refreshInfo();
					}
				} else if( char == "ＥＮＤ" ) {
					se.playSe("Click");
					setRow(1); // → 誕生日
				} else if( char != "" ) {
					if( profile().name.length < 5 ) {
						profile().name += char;
						se.playSe("Click");
						refreshInfo();
					}
				}
			}
			if( down && curRow == grid.length - 1 && !ok ) {}
			if( cancel && (kd.core.InputEdge.pressed(hxd.Key.K)) ) {
				if( profile().name.length > 0 ) {
					profile().name = profile().name.substr(0, profile().name.length - 1);
					refreshInfo();
				} else {
					setRow(4);
				}
			}
			return;
		}

		if( row == 1 ) {
			// 誕生日: 上下键调数值, 先月 (dateSel=0) 后日 (dateSel=1), J 推进; 月 1..12, 日按月长环绕
			var p = profile();
			if( up || down ) {
				var d = (down ? 1 : -1);
				if( dateSel == 0 ) {
					p.month = (p.month + 12 + d - 1) % 12 + 1;
					if( p.day > kd.core.StoryData.daysInMonth(p.month) ) p.day = kd.core.StoryData.daysInMonth(p.month);
				} else {
					var n = kd.core.StoryData.daysInMonth(p.month);
					p.day = (p.day + n + d - 1) % n + 1;
				}
				se.playSe("Cursour");
				refreshInfo();
			}
			if( ok ) {
				if( dateSel == 0 ) {
					dateSel = 1; // 月确定 → 调日
					se.playSe("Click");
					refreshInfo();
				} else {
					dateSel = 0;
					se.playSe("Click");
					setRow(2);
				}
			}
			if( cancel ) {
				if( dateSel == 1 ) {
					dateSel = 0;
					se.playSe("Cursour");
					refreshInfo();
				} else {
					setRow(0);
				}
			}
			return;
		}

		if( row == 2 ) {
			// けつえき型
			if( left || right ) {
				bloodSel = (bloodSel + BLOODS.length + (right ? 1 : -1)) % BLOODS.length;
				profile().blood = bloodSel;
				se.playSe("Cursour");
				refreshInfo();
			}
			if( ok ) { se.playSe("Click"); setRow(3); }
			if( cancel ) setRow(1);
			return;
		}

		if( row == 3 ) {
			// これで　いいですか？
			if( left || right ) {
				confirmSel = (confirmSel + 1) % 2;
				se.playSe("Cursour");
				refreshChoices();
			}
			if( ok ) {
				if( confirmSel == 0 ) {
					// いいよ！ → sub_45948C 生成数值 → 状态 14 相位 0 (ステータス確認)
					se.playSe("Click");
					kd.core.StoryData.generate(profile());
					game.storySelectPhase = 0;
					game.storyEditIdx = editIdx;
					game.gotoStoryCharSelect();
				} else {
					// だめだ！ → 回名字
					se.playSe("Cursour");
					setRow(0);
				}
			} else if( cancel ) {
				setRow(2);
			}
			return;
		}
	}
}
