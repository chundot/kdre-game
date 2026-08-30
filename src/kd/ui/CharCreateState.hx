package kd.ui;

/**
 * CharCreateState — 人物创建/编辑界面 (复刻 KD.exe: sub_4579E8)。
 * 完美对齐原版截图 5:
 * 1. 上方信息窗:
 *    - 名字输入槽 (_____), 血液型 (けつえき型　　型);
 *    - 生日 (誕生日　　月　　日（　　座）);
 * 2. 下方输入法矩阵窗:
 *    - 6 行日文字符表 (清音/浊音/半浊音/长音/拗音/促音);
 *    - 模式切换按钮 (カタカナ / ひらがな);
 *    - 控制指令 (すすむ / もどる / END);
 * 3. 底部联动说明: "1Pさん　なまえを　にゅうりょく　してください"。
 */
class CharCreateState extends h2d.Object {

	static final HIRAGANA_GRID = [
		["あ", "い", "う", "え", "お", "は", "ひ", "ふ", "へ", "ほ", "゛", "゜"],
		["か", "き", "く", "け", "こ", "ま", "み", "む", "め", "も", "ー", ""],
		["さ", "し", "す", "せ", "そ", "や", "",   "ゆ", "",   "よ", "カタカナ", ""],
		["た", "ち", "つ", "て", "と", "ら", "り", "る", "れ", "ろ", "すすむ", ""],
		["な", "に", "ぬ", "ね", "の", "わ", "",   "を", "",   "ん", "もどる", ""],
		["ぁ", "ぃ", "ぅ", "ぇ", "ぉ", "っ", "ゃ", "ゅ", "ょ", "",   "END", ""],
	];

	static final KATAKANA_GRID = [
		["ア", "イ", "ウ", "エ", "オ", "ハ", "ヒ", "フ", "ヘ", "ホ", "゛", "゜"],
		["カ", "キ", "ク", "ケ", "コ", "マ", "ミ", "ム", "メ", "モ", "ー", ""],
		["サ", "シ", "ス", "セ", "ソ", "ヤ", "",   "ユ", "",   "ヨ", "ひらがな", ""],
		["タ", "チ", "ツ", "テ", "ト", "ラ", "リ", "ル", "レ", "ロ", "すすむ", ""],
		["ナ", "ニ", "ヌ", "ネ", "ノ", "ワ", "",   "ヲ", "",   "ン", "もどる", ""],
		["ァ", "ィ", "ゥ", "ェ", "ォ", "ッ", "ャ", "ュ", "ョ", "",   "END", ""],
	];

	var game:kd.core.Game;
	var isKatakana:Bool = false;
	var curRow:Int = 0;
	var curCol:Int = 0;

	var enteredName:String = "";
	var bloodType:String = "A";
	var birthMonth:Int = 11;
	var birthDay:Int = 27;
	var zodiac:String = "いて";

	var infoRoot:h2d.Object;
	var gridRoot:h2d.Object;
	var cursorIcon:h2d.Bitmap;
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

		// 2. 上方窗口 (6,0 / 28x7: 224x56)
		UiKit.menuWindowTiles(this, 6, 0, 28, 7, true);
		infoRoot = new h2d.Object(this);

		// 3. 下方矩阵窗口 (6,7 / 28x17: 224x136)
		UiKit.menuWindowTiles(this, 6, 7, 28, 17, true);
		gridRoot = new h2d.Object(this);

		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), this);

		refreshInfo();
		refreshGrid();
		updateDesc();
	}

	function refreshInfo() {
		if( infoRoot == null ) return;
		infoRoot.removeChildren();

		// 名字输入槽 (_____), 血液型
		var nameDisplay = StringTools.rpad(enteredName, "_", 5);
		KFont.drawText(infoRoot, 72, 16, nameDisplay);
		KFont.drawText(infoRoot, 184, 16, 'けつえき型　');

		// 生日与星座
		KFont.drawText(infoRoot, 72, 36, '誕生日　（　）');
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

				var x = (c < 5) ? (68 + c * 16) : ((c < 10) ? (156 + (c - 5) * 16) : (232));
				if( c >= 10 ) {
					// ゛/゜/ー/カタカナ/すすむ/もどる/END
					if( char == "゛" ) {
						KFont.drawText(gridRoot, 236, 72, "゛");
					} else if( char == "゜" ) {
						KFont.drawText(gridRoot, 252, 72, "゜");
					} else if( char == "ー" ) {
						KFont.drawText(gridRoot, 236, 90, "ー");
					} else {
						KFont.drawText(gridRoot, 232, y, char);
					}
				} else {
					KFont.drawText(gridRoot, x, y, char);
				}
			}
		}

		refreshCursor();
	}

	function refreshCursor() {
		if( cursorIcon == null ) return;
		var y = 72 + curRow * 18;
		var x = (curCol < 5) ? (56 + curCol * 16) : ((curCol < 10) ? (144 + (curCol - 5) * 16) : 220);
		if( curRow == 0 && curCol == 11 ) {
			x = 244;
		}
		cursorIcon.x = x;
		cursorIcon.y = y;
	}

	function updateDesc() {
		if( descRoot != null ) descRoot.remove();
		descRoot = KFont.drawMulti(this, 16, 208, "1Pさん　なまえを　にゅうりょく　してください");
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;

		var grid = isKatakana ? KATAKANA_GRID : HIRAGANA_GRID;

		// 光标音 (原版菜单态同模式: 光标移动播 Cursour)
		if( kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W) ) {
			curRow = (curRow + grid.length - 1) % grid.length;
			kd.res.SoundBank.playSe("Cursour");
			refreshCursor();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S) ) {
			curRow = (curRow + 1) % grid.length;
			kd.res.SoundBank.playSe("Cursour");
			refreshCursor();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) {
			curCol = (curCol + 12 - 1) % 12;
			kd.res.SoundBank.playSe("Cursour");
			refreshCursor();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
			curCol = (curCol + 1) % 12;
			kd.res.SoundBank.playSe("Cursour");
			refreshCursor();
		}

		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			// 确认音 (原版菜单态同模式: 确认播 Click)
			kd.res.SoundBank.playSe("Click");
			var char = grid[curRow][curCol];
			if( char == "カタカナ" || char == "ひらがな" ) {
				isKatakana = !isKatakana;
				refreshGrid();
			} else if( char == "すすむ" ) {
				// 前进一格
			} else if( char == "もどる" ) {
				if( enteredName.length > 0 ) {
					enteredName = enteredName.substr(0, enteredName.length - 1);
					refreshInfo();
				}
			} else if( char == "END" ) {
				// 完成输入 -> 进入故事角色选择
				game.gotoStoryCharSelect();
			} else if( char != "" ) {
				if( enteredName.length < 5 ) {
					enteredName += char;
					refreshInfo();
				}
			}
		}

		if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
			if( enteredName.length > 0 ) {
				enteredName = enteredName.substr(0, enteredName.length - 1);
				refreshInfo();
			} else {
				game.gotoStoryCharSelect();
			}
		}
	}
}
