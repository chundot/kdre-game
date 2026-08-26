package kd.ui;

/**
 * MenuState — 模式选择菜单 (复刻 KD.exe 状态 3: sub_44C3D6 / sub_44C60C / sub_453B85)。
 * 布局与文字取自原版:
 * - 窗口 1 "モードセレクト": 图块 (14,2) 11x4 (sub_475630(this+15644,...));
 * - 窗口 2 项目列表: 图块 (13,8) 13x12, 项目 = exe 内字符串表 0x4B0BB4..:
 *   ストーリーモード / バトルモード / サバイバルモード / かちぬきかくとう / コンフィグ;
 * - 底部 (16,208)/(16,224) 两行说明 (sub_453B85, 字符串 0x4B1770..)。
 */
class MenuState extends h2d.Object {

	static final ITEMS = ["ストーリーモード", "バトルモード", "サバイバルモード", "かちぬきかくとう", "コンフィグ"];
	// 各项目 2 行说明 (原版 exe 字符串: 0x4B16A0 / 0x4B1770+0x4B179C / 0x4B15F4 / 0x4B1670 / 0x4B1744)
	static final DESCS = [
		"５しゅるいの　なんいどから\nえらぶことが　できます",
		"バトルに　さんかする　さいだいにんずうと\nプレイヤーと　ＣＰＵの　にんずうを　きめてください",
		"さいごの　ひとりに　なるまで\nたたかうモードです",
		"ただ　ひたすらに　たたかいつづける\nモードです",
		"せっていを　へんこうすることが\nできます",
	];
	// コンフィグ页 (操作说明; 仅用原版字体表内字形)
	static final CONFIG_LINES = [
		"1>: カーソルキー　Ｊパンチ　Ｋキック",
		"　　Ｌガード　Ｅｎｔｅｒスタート",
		"2>: ＷＡＳＤ　Ｆパンチ　Ｇキック　Ｈガード",
		"Ａ＋Ｂジャンプ　Ａ＋Ｃつかむ",
		"ダッシュ　=　２回押し",
	];

	var game:kd.core.Game;
	var sel = 0;
	var itemRoot:h2d.Object;
	var cursorIcon:h2d.Bitmap;
	var descRoot:h2d.Object;
	var configRoot:h2d.Object = null;
	var inConfig = false;
	var tickCount = 0;
	var sys4Tile:h2d.Tile = null;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(() -> build());
	}

	function build() {
		if( itemRoot != null ) return;
		sys4Tile = kd.res.Assets.system04;
		// 背景: System04 KUNIO・RIKI 标志块 (0,0,40,16 两行交替) 平铺,
		// 底部 32px 留黑为说明区 (原版菜单背景, C 代码以 (0,0,40,8) 载入 System04)
		var sys4 = kd.res.Assets.system04;
		if( sys4 != null ) {
			var logo = sys4.sub(0, 0, 40, 16);
			var bg = new h2d.Object(this);
			for( ry in 0...13 )
				for( cx in 0...8 ) {
					var b = new h2d.Bitmap(logo, bg);
					b.x = cx * 40;
					b.y = ry * 16;
				}
		}
		// 窗口 1: 标题 (图块 14,2 / 11x4)
		UiKit.windowTiles(this, 14, 2, 11, 4);
		KFont.drawText(this, 112 + 44, 16 + 12, "モードセレクト", 4);
		// 窗口 2: 项目列表 (图块 13,8 / 13x12)
		UiKit.windowTiles(this, 13, 8, 13, 12);
		itemRoot = new h2d.Object(this);
		for( i in 0...ITEMS.length )
			KFont.drawText(itemRoot, 112, 72 + i * 16, ITEMS[i]);
		// 光标: 字体表 -> 箭头字形 (与原版 ▶ 一致), 闪烁
		cursorIcon = new h2d.Bitmap(KFont.sheet.sub(8 * (184 % 16), 8 * Std.int(184 / 16), 8, 8), this);
		cursorIcon.x = 100;
		cursorIcon.y = 72;
		updateDesc();
	}

	function updateDesc() {
		if( descRoot != null ) descRoot.remove();
		descRoot = KFont.drawMulti(this, 16, 208, DESCS[sel]);
		if( cursorIcon != null ) cursorIcon.y = 72 + sel * 16;
	}

	function showConfig() {
		destroyConfig();
		configRoot = new h2d.Object(this);
		UiKit.windowTiles(configRoot, 4, 4, 32, 18);
		KFont.drawText(configRoot, 32, 12, "コンフィグ", 4);
		for( i in 0...CONFIG_LINES.length )
			KFont.drawText(configRoot, 16, 40 + i * 16, CONFIG_LINES[i]);
		KFont.drawText(configRoot, 16, 160, "Ｋ/ＥＳＣ　もどる");
	}

	function destroyConfig() {
		if( configRoot != null ) { configRoot.remove(); configRoot = null; }
	}

	public function tick() {
		tickCount++;
		if( KFont.sheet == null || itemRoot == null ) return;
		if( inConfig ) {
			if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE)
				|| hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
				inConfig = false;
				destroyConfig();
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
		cursorIcon.visible = (tickCount / 24) % 2 < 1;
		if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
			switch( sel ) {
				case 0: // ストーリーモード
					game.mode = 1;
					game.p2Cpu = true;
					game.gotoCharSelect();
				case 1: // バトルモード
					game.mode = 0;
					game.p2Cpu = false;
					game.gotoCharSelect();
				case 2: // サバイバルモード
					game.mode = 2;
					game.p2Cpu = true;
					game.gotoCharSelect();
				case 3: // かちぬきかくとう (原版: Ｃ押しながら決定で七面楚歌 → 复刻映射 L)
					game.mode = hxd.Key.isDown(hxd.Key.L) ? 4 : 3;
					game.p2Cpu = true;
					game.gotoCharSelect();
				case 4: // コンフィグ
					inConfig = true;
					showConfig();
				default:
			}
		}
		if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
			game.gotoTitle();
		}
	}
}
