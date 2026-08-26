package kd.ui;

/**
 * MenuState — 模式选择菜单 (复刻 KD.exe 状态 3: sub_44C3D6 / sub_44C60C / sub_453B85)。
 * 完美对齐原版:
 * - 窗口 1 标题 "モードセレクト": 图块 (14,2) 11x4;
 * - 窗口 2 项目列表: 图块 (13,8) 14x12, 选项在窗口内垂直居中 (Y=76..140, 上下各 12px 留白);
 * - 各主选项的多级分支子菜单 (sub_44C60C):
 *   1. ストーリーモード (故事模式):
 *      -> [はじめから / つづきから]
 *      -> 若选择 はじめから: [１Ｐ / ２Ｐ]
 *   2. バトルモード (对战模式):
 *      -> [１Ｐ / ２Ｐ]
 *   3. サバイバルモード (生存模式):
 *      -> [VERY EASY / EASY / NORMAL / HARD / VERY HARD]
 *   4. かちぬきかくとう (淘汰擂台赛):
 *      -> (按住 C 键决定可进入七面楚歌模式)
 *   5. コンフィグ: 进入设置界面 (ConfigState)
 * - 底部原版两行说明文字联动。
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

	// 子菜单数据
	static final SUB_STORY_1 = ["はじめから", "つづきから"];
	static final SUB_PLAYERS = ["１Ｐ", "２Ｐ"];
	static final SUB_SURVIVAL = ["VERY EASY", "EASY", "NORMAL", "HARD", "VERY HARD"];

	var game:kd.core.Game;
	var sel = 0;
	var itemRoot:h2d.Object;
	var cursorIcon:h2d.Bitmap;
	var descRoot:h2d.Object;

	// 子菜单状态
	var subRoot:h2d.Object = null;
	var subMenuType:Int = 0; // 0=无, 1=故事选择1(开始/继续), 2=故事人数(1P/2P), 3=对战人数, 4=生存难度
	var subSel:Int = 0;
	var subCursor:h2d.Bitmap;
	var subItemsRoot:h2d.Object;

	var tickCount = 0;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(() -> build());
	}

	function build() {
		if( itemRoot != null ) return;

		// 1. 原版菜单背景 (System04.bmp: 错位平铺 + 分隔线 + 底部黑底)
		UiKit.menuBackground(this);

		// 2. 窗口 1: 标题 (图块 14,2 / 11x4, 纯黑内部 + 阴影)
		UiKit.menuWindowTiles(this, 14, 2, 11, 4, true);
		KFont.drawText(this, 112 + 44, 16 + 12, "モードセレクト", 4);

		// 3. 窗口 2: 项目列表 (图块 13,8 / 14x12, 纯黑内部 + 阴影)
		UiKit.menuWindowTiles(this, 13, 8, 14, 12, true);
		itemRoot = new h2d.Object(this);
		// 垂直居中: 窗口 Y=64..160(96px), 5项每项16px(80px), 起始 Y=76, 上下留白恰好各 12px!
		for( i in 0...ITEMS.length )
			KFont.drawText(itemRoot, 128, 76 + i * 16, ITEMS[i]);

		// 4. 光标: 54 号实心三角箭头 (>>), 常亮不闪烁
		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), this);
		cursorIcon.x = 114;
		cursorIcon.y = 76;
		cursorIcon.visible = true;

		updateDesc();
	}

	function updateDesc() {
		if( descRoot != null ) descRoot.remove();
		if( subMenuType == 0 ) {
			descRoot = KFont.drawMulti(this, 16, 208, DESCS[sel]);
			if( cursorIcon != null ) cursorIcon.y = 76 + sel * 16;
		} else if( subMenuType == 1 ) {
			descRoot = KFont.drawMulti(this, 16, 208, "さいしょから　はじめるのか　つづきから　はじめるのか　えらんでください");
		} else if( subMenuType == 2 ) {
			descRoot = KFont.drawMulti(this, 16, 208, "プレイにんずうを　えらんでください");
		} else if( subMenuType == 3 ) {
			descRoot = KFont.drawMulti(this, 16, 208, "バトルに　さんかする　さいだいにんずうと\nプレイヤーと　ＣＰＵの　にんずうを　きめてください");
		} else if( subMenuType == 4 ) {
			descRoot = KFont.drawMulti(this, 16, 208, "５しゅるいの　なんいどから　えらぶことが　できます");
		}
	}

	function showSubMenu(type:Int) {
		subMenuType = type;
		subSel = 0;
		if( subRoot != null ) subRoot.remove();
		subRoot = new h2d.Object(this);

		var items:Array<String> = [];
		var tx = 20;
		var ty = 8;
		var tw = 12;
		var th = 7;

		switch( type ) {
			case 1:
				items = SUB_STORY_1;
				tx = 20; ty = 8; tw = 12; th = 7;
			case 2:
				items = SUB_PLAYERS;
				tx = 20; ty = 8; tw = 8; th = 7;
			case 3:
				items = SUB_PLAYERS;
				tx = 20; ty = 8; tw = 8; th = 7;
			case 4:
				items = SUB_SURVIVAL;
				tx = 20; ty = 7; tw = 14; th = 11;
			default:
				return;
		}

		UiKit.menuWindowTiles(subRoot, tx, ty, tw, th, true);
		subItemsRoot = new h2d.Object(subRoot);

		var startY = ty * 8 + 12;
		for( i in 0...items.length ) {
			KFont.drawText(subItemsRoot, tx * 8 + 24, startY + i * 16, items[i]);
		}

		subCursor = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), subRoot);
		subCursor.x = tx * 8 + 12;
		subCursor.y = startY;

		updateDesc();
	}

	function refreshSubMenuCursor() {
		if( subCursor == null ) return;
		var ty = (subMenuType == 4) ? 7 : 8;
		var startY = ty * 8 + 12;
		subCursor.y = startY + subSel * 16;
	}

	function closeSubMenu() {
		subMenuType = 0;
		if( subRoot != null ) { subRoot.remove(); subRoot = null; }
		updateDesc();
	}

	public function tick() {
		tickCount++;
		if( KFont.sheet == null || itemRoot == null || game.inTransition() ) return;

		if( subMenuType > 0 ) {
			var count = switch( subMenuType ) {
				case 1: SUB_STORY_1.length;
				case 2, 3: SUB_PLAYERS.length;
				case 4: SUB_SURVIVAL.length;
				default: 1;
			};

			if( hxd.Key.isPressed(hxd.Key.UP) || hxd.Key.isPressed(hxd.Key.W) ) {
				subSel = (subSel + count - 1) % count;
				refreshSubMenuCursor();
			}
			if( hxd.Key.isPressed(hxd.Key.DOWN) || hxd.Key.isPressed(hxd.Key.S) ) {
				subSel = (subSel + 1) % count;
				refreshSubMenuCursor();
			}

			if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
				if( subMenuType == 1 ) {
					if( subSel == 0 ) {
						// はじめから -> 选择人数
						showSubMenu(2);
					} else {
						// つづきから
						game.mode = 1;
						game.p2Cpu = true;
						closeSubMenu();
						game.gotoCharSelect();
					}
				} else if( subMenuType == 2 ) {
					// 故事模式选择 1P / 2P
					game.mode = 1;
					game.p2Cpu = (subSel == 0);
					closeSubMenu();
					game.gotoCharSelect();
				} else if( subMenuType == 3 ) {
					// 对战模式选择 1P / 2P
					game.mode = 0;
					game.p2Cpu = (subSel == 0);
					closeSubMenu();
					game.gotoCharSelect();
				} else if( subMenuType == 4 ) {
					// 生存模式选择难度
					game.mode = 2;
					game.p2Cpu = true;
					closeSubMenu();
					game.gotoCharSelect();
				}
				return;
			}

			if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
				if( subMenuType == 2 ) {
					showSubMenu(1);
				} else {
					closeSubMenu();
				}
				return;
			}
			return;
		}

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
				case 0: // ストーリーモード
					showSubMenu(1);
				case 1: // バトルモード
					showSubMenu(3);
				case 2: // サバイバルモード
					showSubMenu(4);
				case 3: // かちぬきかくとう (原版: Ｃ押しながら決定で七面楚歌 -> 复刻映射 L/C)
					game.mode = (hxd.Key.isDown(hxd.Key.L) || hxd.Key.isDown(hxd.Key.C)) ? 4 : 3;
					game.p2Cpu = true;
					game.gotoCharSelect();
				case 4: // コンフィグ
					game.gotoConfig();
				default:
			}
		}
	}
}
