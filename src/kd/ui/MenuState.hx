package kd.ui;

/**
 * MenuState — 模式选择菜单 (复刻 KD.exe 状态 3: sub_44C3D6 / sub_44C60C / sub_453B85)。
 * 完美对齐原版截图 1:
 * - 窗口 1: 标题 "モードセレクト" (14,2 / 11x4);
 * - 窗口 2: 项目列表 (13,8 / 14x12), 5 项垂直完美居中 (Y=76..140);
 * - 多级分支弹出窗口同时同屏展示:
 *   - 一级子窗: [はじめから / つづきから]
 *   - 二级子窗: [▶ 1P / 2P] (位于一级子窗右侧，两个子窗并存展示)
 * - 底部联动多级说明文字。
 */
class MenuState extends h2d.Object {

	static final ITEMS = ["ストーリーモード", "バトルモード", "サバイバルモード", "かちぬきかくとう", "コンフィグ"];
	static final DESCS = [
		"５しゅるいの　なんいどから\nえらぶことが　できます",
		"バトルに　さんかする　さいだいにんずうと\nプレイヤーと　ＣＰＵの　にんずうを　きめてください",
		"さいごの　ひとりに　なるまで\nたたかうモードです",
		"ただ　ひたすらに　たたかいつづける\nモードです",
		"せっていを　へんこうすることが\nできます",
	];

	static final SUB_STORY_1 = ["はじめから", "つづきから"];
	static final SUB_PLAYERS = ["１Ｐ", "２Ｐ"];
	static final SUB_SURVIVAL = ["VERY EASY", "EASY", "NORMAL", "HARD", "VERY HARD"];

	var game:kd.core.Game;
	var sel = 0;
	var itemRoot:h2d.Object;
	var cursorIcon:h2d.Bitmap;
	var descRoot:h2d.Object;

	// 多级子窗口
	var branch1Root:h2d.Object = null;
	var branch1Sel:Int = 0;
	var branch1Cursor:h2d.Bitmap;

	var branch2Root:h2d.Object = null;
	var branch2Sel:Int = 0;
	var branch2Cursor:h2d.Bitmap;

	var activeBranchLevel:Int = 0; // 0=主菜单, 1=分支1, 2=分支2
	var tickCount = 0;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(() -> build());
	}

	function build() {
		if( itemRoot != null ) return;

		// 1. 原版菜单背景 (System04.bmp)
		UiKit.menuBackground(this);

		// 2. 窗口 1: 标题 (图块 14,2 / 11x4)
		UiKit.menuWindowTiles(this, 14, 2, 11, 4, true);
		KFont.drawText(this, 112 + 44, 16 + 12, "モードセレクト", 4);

		// 3. 窗口 2: 项目列表 (图块 13,8 / 14x12)
		UiKit.menuWindowTiles(this, 13, 8, 14, 12, true);
		itemRoot = new h2d.Object(this);
		for( i in 0...ITEMS.length )
			KFont.drawText(itemRoot, 128, 76 + i * 16, ITEMS[i]);

		// 4. 光标: 54 号实心三角箭头 (>>)
		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), this);
		cursorIcon.x = 114;
		cursorIcon.y = 76;
		cursorIcon.visible = true;

		updateDesc();
	}

	function updateDesc() {
		if( descRoot != null ) descRoot.remove();
		if( activeBranchLevel == 0 ) {
			descRoot = KFont.drawMulti(this, 16, 208, DESCS[sel]);
			if( cursorIcon != null ) cursorIcon.y = 76 + sel * 16;
		} else if( activeBranchLevel == 1 ) {
			if( sel == 0 ) {
				descRoot = KFont.drawMulti(this, 16, 208, "さいしょから　はじめるのか　つづきから　はじめるのか　えらんでください");
			} else if( sel == 1 ) {
				descRoot = KFont.drawMulti(this, 16, 208, "バトルに　さんかする　さいだいにんずうと\nプレイヤーと　ＣＰＵの　にんずうを　きめてください");
			} else if( sel == 2 ) {
				descRoot = KFont.drawMulti(this, 16, 208, "５しゅるいの　なんいどから　えらぶことが　できます");
			}
		} else if( activeBranchLevel == 2 ) {
			descRoot = KFont.drawMulti(this, 16, 208, "プレイにんずうを　えらんでください");
		}
	}

	function openBranch1() {
		activeBranchLevel = 1;
		branch1Sel = 0;
		if( branch1Root != null ) branch1Root.remove();
		if( branch2Root != null ) { branch2Root.remove(); branch2Root = null; }

		branch1Root = new h2d.Object(this);
		var items = (sel == 0) ? SUB_STORY_1 : ((sel == 1) ? SUB_PLAYERS : SUB_SURVIVAL);
		var tx = 20;
		var ty = (sel == 2) ? 7 : 8;
		var tw = (sel == 2) ? 14 : 10;
		var th = (sel == 2) ? 11 : 6;

		UiKit.menuWindowTiles(branch1Root, tx, ty, tw, th, true);
		var startY = ty * 8 + 12;
		for( i in 0...items.length ) {
			KFont.drawText(branch1Root, tx * 8 + 24, startY + i * 16, items[i]);
		}

		branch1Cursor = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), branch1Root);
		branch1Cursor.x = tx * 8 + 12;
		branch1Cursor.y = startY;

		updateDesc();
	}

	function openBranch2() {
		activeBranchLevel = 2;
		branch2Sel = 0;
		if( branch2Root != null ) branch2Root.remove();
		branch2Root = new h2d.Object(this);

		// 原版截图 1: 二级子窗位于一级子窗右侧 (tx=26, ty=8, tw=7, th=6)
		var tx = 26;
		var ty = 8;
		var tw = 7;
		var th = 6;

		UiKit.menuWindowTiles(branch2Root, tx, ty, tw, th, true);
		var startY = ty * 8 + 12;
		for( i in 0...SUB_PLAYERS.length ) {
			KFont.drawText(branch2Root, tx * 8 + 24, startY + i * 16, SUB_PLAYERS[i]);
		}

		branch2Cursor = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), branch2Root);
		branch2Cursor.x = tx * 8 + 12;
		branch2Cursor.y = startY;

		updateDesc();
	}

	function closeBranch2() {
		activeBranchLevel = 1;
		if( branch2Root != null ) { branch2Root.remove(); branch2Root = null; }
		updateDesc();
	}

	function closeAllBranches() {
		activeBranchLevel = 0;
		if( branch2Root != null ) { branch2Root.remove(); branch2Root = null; }
		if( branch1Root != null ) { branch1Root.remove(); branch1Root = null; }
		updateDesc();
	}

	public function tick() {
		tickCount++;
		if( KFont.sheet == null || itemRoot == null || game.inTransition() ) return;

		if( activeBranchLevel == 2 ) {
			if( hxd.Key.isPressed(hxd.Key.UP) || hxd.Key.isPressed(hxd.Key.W) ) {
				branch2Sel = (branch2Sel + SUB_PLAYERS.length - 1) % SUB_PLAYERS.length;
				branch2Cursor.y = 8 * 8 + 12 + branch2Sel * 16;
			}
			if( hxd.Key.isPressed(hxd.Key.DOWN) || hxd.Key.isPressed(hxd.Key.S) ) {
				branch2Sel = (branch2Sel + 1) % SUB_PLAYERS.length;
				branch2Cursor.y = 8 * 8 + 12 + branch2Sel * 16;
			}
			if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
				game.mode = 1; // 故事模式
				game.p2Cpu = (branch2Sel == 0);
				closeAllBranches();
				game.gotoStoryConfig();
				return;
			}
			if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
				closeBranch2();
				return;
			}
			return;
		}

		if( activeBranchLevel == 1 ) {
			var items = (sel == 0) ? SUB_STORY_1 : ((sel == 1) ? SUB_PLAYERS : SUB_SURVIVAL);
			var ty = (sel == 2) ? 7 : 8;

			if( hxd.Key.isPressed(hxd.Key.UP) || hxd.Key.isPressed(hxd.Key.W) ) {
				branch1Sel = (branch1Sel + items.length - 1) % items.length;
				branch1Cursor.y = ty * 8 + 12 + branch1Sel * 16;
			}
			if( hxd.Key.isPressed(hxd.Key.DOWN) || hxd.Key.isPressed(hxd.Key.S) ) {
				branch1Sel = (branch1Sel + 1) % items.length;
				branch1Cursor.y = ty * 8 + 12 + branch1Sel * 16;
			}

			if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
				if( sel == 0 ) {
					// 故事模式
					if( branch1Sel == 0 ) {
						// はじめから -> 展开二级人数子窗 (图 1)
						openBranch2();
					} else {
						// つづきから -> 读档界面 (图 2)
						closeAllBranches();
						game.gotoSaveSelect();
					}
				} else if( sel == 1 ) {
					// 对战模式人数
					game.mode = 0;
					game.p2Cpu = (branch1Sel == 0);
					closeAllBranches();
					game.gotoCharSelect();
				} else if( sel == 2 ) {
					// 生存模式难度
					game.mode = 2;
					game.p2Cpu = true;
					closeAllBranches();
					game.gotoStoryCharSelect();
				}
				return;
			}

			if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
				closeAllBranches();
				return;
			}
			return;
		}

		// 主菜单移动
		if( hxd.Key.isPressed(hxd.Key.UP) || hxd.Key.isPressed(hxd.Key.W) ) {
			sel = (sel + ITEMS.length - 1) % ITEMS.length;
			updateDesc();
		}
		if( hxd.Key.isPressed(hxd.Key.DOWN) || hxd.Key.isPressed(hxd.Key.S) ) {
			sel = (sel + 1) % ITEMS.length;
			updateDesc();
		}
		if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
			switch( sel ) {
				case 0, 1, 2:
					openBranch1();
				case 3: // かちぬきかくとう
					game.mode = (hxd.Key.isDown(hxd.Key.L) || hxd.Key.isDown(hxd.Key.C)) ? 4 : 3;
					game.p2Cpu = true;
					game.gotoStoryCharSelect();
				case 4: // コンフィグ
					game.gotoConfig();
			}
		}
	}
}
