package kd.ui;

import kd.core.Config;

/**
 * MenuState — 模式选择菜单 (复刻 KD.exe 状态 3: sub_44C3D6 / sub_44C60C / sub_453B85, 相位机 +2562)。
 * 按原版相位结构复刻 (KD.exe.c 行号见各相位注释):
 * - 相位 0 主菜单: 窗 (13,8,13,12), 5 项 @ x=128, y=76..140, 光标 ">>" @ x=116 (L41510/63240);
 *   确认: 0 ストーリー→相位7 (L41606); 1 バトル→(L按住=七面楚歌, L41617-41619)
 *   默认人数 4/1/3 (L41624-41626) →相位1; 2 サバイバル→相位2; 3 かちぬき→mode3/4 (原版相位10, 复刻近似);
 *   4 コンフィグ→状态5 (L41644-41645);
 * - 相位 1 人数行 (窗 tile(10,14,19,6), sub_4851A0/sub_485510): 表头「にんずう　プレイヤー　　ＣＰＵ」
 *   @(96,128), 三组 %d人 @ (104/152/200,144), 光标 ">>" @ (48*列+92,144); 左右=列循环,
 *   上下=改数 (人数 2..8, CPU=人数-玩家 互补, sub_4851F7); 确认→相位3, 取消→相位0;
 * - 相位 3 バトル子菜单 (tile(11,11,17,8), L41677-41679): キャラせんたくへ/チームせってい/そのほかのせってい
 *   @ x=120, y=100/116/132, 光标 x=108; 确认 0→选人(状态8) L41750, 1→相位4, 2→相位6; 取消→相位1;
 * - 相位 4 チームせってい (tile(5,14,28,8), sub_48F050/sub_48F3C5): 「チームすう」@(56,128),
 *   队数 @(72,152), 各队人数 @ (104+20i,152) 间画 VS, 光标「↓」@y142; Σ各队==人数 才可确认,
 *   否则显示「にんずうが　あまっています。」(L70291); ≥2玩家原版进相位5 所属チーム (复刻: 自动分配);
 * - 相位 6 そのほかのせってい (tile(8,9,23,10), sub_401000): 6 项即时生效设置窗;
 * - 相位 2 サバイバル难度 (tile(23,8,15,14), sub_485750): なんいど/きろく 5 档, 确认后人数 1/1/0 → 选人;
 * - 相位 7/8 ストーリー [はじめから/つづきから] (窗 tile(20,8) w10 h6) → [１Ｐ/２Ｐ] (窗 tile(26,8) w7 h6):
 *   はじめから→相位8; つづきから→きろく读档 (状态20, L41899-41901); １Ｐ/２Ｐ→状态4 故事配置 (L41929-41933)。
 * SE: 窗口部件轮询统一播 Cursour (移动/改值) / Click (确认) — sub_480227 L63153。
 */
class MenuState extends h2d.Object {

	static final ITEMS = ["ストーリーモード", "バトルモード", "サバイバルモード", "かちぬきかくとう", "コンフィグ"];
	// 相位 0 各项说明 (sub_453B85 L44186-44220 原文)
	static final DESCS = [
		"げんざい　こうじちゅうです",
		"さいごの　ひとりに　なるまで　たたかうモードです\nＣボタンを　おしながら　けっていすると　ななめんそかモードに　なります",
		"ただ　ひたすらに　たたかいつづける　モードです\n５しゅるいの　なんいどから　えらぶことが　できます",
		"チームで　ふくすうかい　たたかい　さいしゅうてきな　とくてんで\nゆうしょうチームが　けっていする　モードです",
		"せっていを　へんこうすることが　できます",
	];

	static final SUB_STORY = ["はじめから", "つづきから"];
	static final SUB_PLAYERS = ["１Ｐ", "２Ｐ"];
	static final SUB_BATTLE = ["キャラせんたくへ", "チームせってい", "そのほかのせってい"];
	// サバイバル难度 5 档 (0xB6D6C.., 右侧纪录 = manager+11380+4i, 复刻无存档恒 0)
	static final DIFFS = ["ちょやさ", "やさしい", "ふつう", "むずかしい", "ちょむず"];
	// そのほかのせってい 6 项 (0xB0060..0xB0104)
	static final OTHER_ITEMS = ["アイテムのしゅつげん", "みかたどうしのあたりはんてい", "がったいわざのしよう", "ぶきのかず", "ちけいダメージ", "そくしちけい"];
	static final KNOCKOUT_ITEMS = [
		"たいせんかいすう",
		"たいせんけいしき",
		"プレイヤーにんずう",
		"アイテムのしよう",
		"ぶきのこすう",
		"とくてんのひょうじ",
		"ちけいダメージ",
		"そくしちけい"
	];
	// 相位 11 かちぬき菜单 (sub_480F30 L63579, tile(9,10,21,10) 4 项)
	static final KNOCKOUT_MENU = ["キャラせんたくへ", "がったいわざ", "みかたあたり", "しょぞくチーム"];

	var game:kd.core.Game;
	var sel = 0;
	var itemRoot:h2d.Object;
	var cursorIcon:h2d.Bitmap;
	var descRoot:h2d.Object;

	// 相位机 (原版 +2562): 0 主菜单 / 1 人数 / 2 难度 / 3 バトル子菜单 / 4 チーム / 6 そのほか / 7 ストーリー / 8 １Ｐ２Ｐ
	var phase:Int = 0;

	// 相位 1: 人数行
	var numCol = 0;
	var numRoot:h2d.Object;
	var numCursor:h2d.Bitmap;
	var numTexts:Array<h2d.Object> = [];

	// 相位 2: 难度
	var diffSel = 0;
	var diffRoot:h2d.Object;
	var diffCursor:h2d.Bitmap;

	// 相位 3: バトル子菜单
	var subSel = 0;
	var subRoot:h2d.Object;
	var subCursor:h2d.Bitmap;

	// 相位 4: チームせってい
	var teamCount = 2;
	var teamSizes:Array<Int> = [2, 2];
	var teamCol = 0;
	var teamPhysicalOrder:Array<Int> = []; // C byte_4B9988: physical -> logical participant.
	var teamRoot:h2d.Object;
	var teamDyn:h2d.Object; // 动态内容 (refreshTeamWindow 只清这里, 保留窗框)
	var teamCursor:h2d.Bitmap;
	var teamWarn:h2d.Object = null;

	// 相位 5: 所属チーム (sub_48E990/sub_48ECDE, 窗 tile(3,13,32,9))
	var teamAssign:Array<Int> = []; // 玩家 i → 队 (原版 this+36+玩家号)
	var assignSel = 0;
	var assignRoot:h2d.Object;
	var assignCursor:h2d.Bitmap;

	// 相位 6: そのほか
	var otherSel = 0;
	var otherScroll = 0;
	var otherRoot:h2d.Object;
	var otherDyn:h2d.Object;
	var otherCursor:h2d.Bitmap;
	var otherUpArrow:h2d.Bitmap;
	var otherDownArrow:h2d.Bitmap;
	var otherTexts:Array<h2d.Object> = [];

	// 相位 7/8: ストーリー分支 (窗 tile(20,8) / tile(26,8))
	var storySel = 0;
	var storyRoot:h2d.Object;
	var storyCursor:h2d.Bitmap;
	var playerSel = 0;
	var playerRoot:h2d.Object;
	var playerCursor:h2d.Bitmap;

	// 相位 10/11/12: 勝抜き基本/追加设置与 tag 玩家队伍分配
	var knockoutRoot:h2d.Object;
	var knockoutDyn:h2d.Object;
	var knockoutCursor:h2d.Bitmap;
	var knockoutUpArrow:h2d.Bitmap;
	var knockoutDownArrow:h2d.Bitmap;
	var knockoutSel = 0;
	var knockoutScroll = 0;
	var knockoutAdvancedSel = 0;
	var knockoutAssignSel = 0;
	var knockoutPlayerTeams:Array<Int> = [0, 1, 2, 3, 0, 1, 2, 3];

	var tickCount = 0;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(() -> build());
	}

	function build() {
		if( itemRoot != null ) return;

		UiKit.menuBackground(this);

		// 标题窗 (14,2,11,4) L41505-41507; 文字左对齐 @x=128 (窗内水平居中: 128-112=200-184=16)
		UiKit.menuWindowTiles(this, 14, 2, 11, 4, true);
		KFont.drawText(this, 128, 28, "モードセレクト");

		// 主菜单窗 (13,8,13,12) L41510-41511
		UiKit.menuWindowTiles(this, 13, 8, 13, 12, true);
		itemRoot = new h2d.Object(this);
		for( i in 0...ITEMS.length )
			KFont.drawText(itemRoot, 128, 76 + i * 16, ITEMS[i]);

		// 光标 ">>" @ x=116 (sub_4805DF: 项目X-12)
		cursorIcon = new h2d.Bitmap(glyphTile(54), this);
		cursorIcon.x = 116;
		cursorIcon.y = 76;
		cursorIcon.visible = true;

		// 常驻窗口 (标题+主菜单) 画完后记录 bgTileMap 基准
		UiKit.saveBg();

		updateDesc();
	}

	/** 字形索引 → 8x8 tile (Font00.bmp 16 列) */
	public static function glyphTile(g:Int):h2d.Tile {
		return KFont.sheet.sub(8 * (g % 16), 8 * Std.int(g / 16), 8, 8);
	}

	static var cursorTileCache:h2d.Tile = null;
	static function cursorTile():h2d.Tile {
		if( cursorTileCache == null ) cursorTileCache = glyphTile(54);
		return cursorTileCache;
	}

	static var downArrowTileCache:h2d.Tile = null;
	static function downArrowTile():h2d.Tile {
		if( downArrowTileCache == null ) downArrowTileCache = glyphTile(KFont.GLYPHS.indexOf(0x2193));
		return downArrowTileCache;
	}

	function clearPhaseWindows() {
		UiKit.restoreBg(); // 先恢复遮蔽标记, 重开的窗口投影才能完整重画
		for( r in [numRoot, diffRoot, subRoot, teamRoot, assignRoot, otherRoot, storyRoot, playerRoot, knockoutRoot] )
			if( r != null ) r.remove();
		numRoot = diffRoot = subRoot = teamRoot = assignRoot = otherRoot = storyRoot = playerRoot = knockoutRoot = null;
		storyCursor = null;
		playerCursor = null;
		if( teamWarn != null ) { teamWarn.remove(); teamWarn = null; }
	}

	function updateDesc() {
		if( descRoot != null ) descRoot.remove();
		var text:String = switch( phase ) {
			case 0: DESCS[sel];
			case 1: "バトルに　さんかする　さいだいにんずうと\nプレイヤーと　ＣＰＵの　にんずうを　きめてください"; // 0xB1770/0xB179C
			case 2: "なんいどを　えらんで　ください"; // 0xB17D0
			case 3: switch( subSel ) {
				case 0: "すべての　せっていを　しゅうりょうして\nキャラクターせんたくへ　すすみます"; // 0xB17F0/0xB1818
				case 1: "チームにんずうや　プレイヤーの　しょぞくするチームを　せっていします"; // 0xB183C
				default: "アイテムのうむや　みかたどうしの　あたりはんていを　せっていします"; // 0xB1884
			}
			case 4: "チームのかずと　それぞれの　チームのにんずうを　きめてください。"; // 0xB18C8
			case 5: "かくプレイヤーが　しょぞくする　チームを　きめてください。\n><で　プレイヤーを　せんたくして　<>で　チームいどう"; // 0xB190C/0xB1948
			case 6: switch( otherSel ) {
				case 0: "てきを　たおしたときに　アイテムが　しゅつげんするかどうか　せっていします"; // 0xB1980
				case 1: "おなじチームの　キャラに　こうげきが　あたるかどうかを　せっていします\nＯＮにすると　こうげきが　あたるように　なります"; // 0xB19CC/0xB1A14
				case 2: "がったいわざを　しようするか　しないかを　せっていします"; // 0xB1A48
				case 3: "しようする　ぶきのかずを　せっていします"; // 0xB1A84
				case 4: "ちけいからの　ダメージを　うけるかどうかを　せっていします"; // 0xB1AB0
				default: "そくしするちけいを　ゆうこうにするかどうかを　せっていします"; // 0xB1AEC
			}
			case 7: "さいしょから　はじめるのか　つづきから　はじめるのか　えらんでください"; // 0xB1B2C
			case 8: "プレイにんずうを　えらんでください"; // 0xB1B74
			case 10: switch( knockoutSel ) {
				case 0: "たたかうかいすうを　せっていします";
				case 1: "１チーム１人の　シングルマッチか\n１チーム２人の　タッグマッチかを　せっていします";
				case 2: "プレイヤーの　にんずうを　せっていします\nのこりは　ＣＰＵが　たんとうします";
				case 3: "キャラが　たおされたあとに\nアイテムが　しゅつげんするかを　せっていします";
				case 4: "しようする　ぶきの　かずを　せっていします";
				case 5: "とくてんが　ふえたり　へったりしたときに\nその　すうちを　ひょうじするか　しないかを　せっていします";
				case 6: "ちけいからの　ダメージを　うけるかどうかを　せっていします";
				default: "そくしするちけいを　ゆうこうにするかどうかを　せっていします\nげんてんにすると　そくしはしませんが　てんすうが　ひかれます";
			}
			case 11: switch( knockoutAdvancedSel ) {
				case 0: "せんしゅせんたくに　すすみます";
				case 1: "がったいわざを　しようするか　しないかを　せっていします";
				case 2: "おなじチームの　キャラに　こうげきが　あたるかどうかを　せっていします";
				default: game.knockout.playerCount >= 2
					? "プレイヤーが　たんとうする　チームを　えらんでください"
					: "プレイヤーが　２にんいじょうのとき　チームを　わりあてできます";
			}
			case 12: "プレイヤーが　たんとうする　チームを　えらんでください";
			default: "";
		}
		if( text == "" ) return;
		descRoot = KFont.drawMulti(this, 16, 208, text);
	}

	// ---------- 相位窗口构建 ----------

	/** 相位 1: 人数行 (sub_485510) */
	function openNumWindow() {
		numRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(numRoot, 10, 14, 19, 6, true);
		KFont.drawText(numRoot, 96, 128, "にんずう　プレイヤー　　ＣＰＵ");
		numTexts = [];
		for( c in 0...3 )
			numTexts.push(null);
		numCursor = new h2d.Bitmap(cursorTile(), numRoot);
		numCursor.y = 144;
		refreshNumWindow();
	}

	function refreshNumWindow() {
		var vals = [game.participants, game.players, game.cpus];
		for( c in 0...3 ) {
			if( numTexts[c] != null ) numTexts[c].remove();
			numTexts[c] = KFont.drawText(numRoot, 104 + c * 48, 144, KFont.fw(vals[c]) + "人");
		}
		if( numCursor != null ) numCursor.x = 48 * numCol + 92;
	}

	/** 相位 2: サバイバル难度 (sub_4857A7) */
	function openDiffWindow() {
		diffRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(diffRoot, 23, 8, 15, 14, true);
		KFont.drawText(diffRoot, 208, 74, "なんいど　　　きろく");
		for( i in 0...DIFFS.length ) {
			KFont.drawText(diffRoot, 208, 94 + i * 16, DIFFS[i]);
			KFont.drawHalf(diffRoot, 256, 94 + i * 16, KFont.half3(Config.survivalRecords[i]));
			KFont.drawText(diffRoot, 280, 94 + i * 16, "人");
		}
		diffCursor = new h2d.Bitmap(cursorTile(), diffRoot);
		diffCursor.x = 196;
		diffCursor.y = 94 + diffSel * 16;
	}

	/** 相位 3: バトル子菜单 */
	function openSubWindow() {
		subRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(subRoot, 11, 11, 17, 8, true);
		for( i in 0...SUB_BATTLE.length )
			KFont.drawText(subRoot, 120, 100 + i * 16, SUB_BATTLE[i]);
		subCursor = new h2d.Bitmap(cursorTile(), subRoot);
		subCursor.x = 108;
		subCursor.y = 100 + subSel * 16;
	}

	/** 相位 4: チームせってい (sub_48F3C5) */
	/** C sub_4575B4: old physical slots are classified using the edited capacity boundaries. */
	function commitCapacityTeams() {
		var humanTeams = [for( p in 0...game.players ) 0];
		var physical = 0;
		for( t in 0...teamSizes.length ) for( _ in 0...teamSizes[t] ) {
			var logical = physical < teamPhysicalOrder.length ? teamPhysicalOrder[physical] : physical;
			if( logical < game.players ) humanTeams[logical] = t;
			physical++;
		}
		game.setBattleTeams(teamSizes, humanTeams);
	}

	/** C L41827-41846: accepted assignment packs each team's humans before its CPUs. */
	function rebuildTeamPhysicalOrder() {
		var logicalTeams = game.resolveBattleTeams();
		teamPhysicalOrder = [];
		for( t in 0...teamCount ) for( i in 0...logicalTeams.length )
			if( logicalTeams[i] == t ) teamPhysicalOrder.push(i);
	}

	function openTeamWindow() {
		teamRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(teamRoot, 5, 14, 28, 8, true);
		teamDyn = new h2d.Object(teamRoot);
		refreshTeamWindow();
	}

	function refreshTeamWindow() {
		if( teamDyn != null ) teamDyn.removeChildren();
		KFont.drawText(teamDyn, 56, 128, "チームすう");
		KFont.drawText(teamDyn, 72, 152, KFont.fw(teamCount));
		for( i in 0...teamCount ) {
			if( i > 0 ) KFont.drawText(teamDyn, 104 + 20 * i - 12, 152, "VS");
			KFont.drawText(teamDyn, 104 + 20 * i, 152, KFont.fw(teamSizes[i]));
		}
		teamCursor = new h2d.Bitmap(downArrowTile(), teamDyn);
		teamCursor.x = teamCol == 0 ? 72 : 104 + 20 * (teamCol - 1);
		teamCursor.y = 142;
	}

	/** 相位 5: 所属チーム (sub_48ECDE, 窗 tile(3,13,32,9)=px(24,104,256,72))
	 *  队容量行 Y=120, X = 40 + (224/队数)*i + (224/队数)/2 - 4, 队间 VS;
	 *  玩家行 "1P".."NP" Y=136+8*row, X = 24*(idx%cols) + (224/队数)*队 + (224/队数)/2 + 40 - 12*cols; 光标 ">>"。 */
	function openAssignWindow() {
		// 初始分配 (sub_48EC62): 按队容量依次塞入
		teamAssign = [];
		for( p in 0...game.players ) teamAssign.push(0);
		var pi = 0;
		for( t in 0...teamCount ) {
			var filled = 0;
			while( pi < game.players && filled < teamSizes[t] ) { teamAssign[pi] = t; pi++; filled++; }
		}
		assignSel = 0;
		assignRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(assignRoot, 3, 13, 32, 9, true);
		refreshAssignWindow();
	}

	function refreshAssignWindow() {
		assignRoot.removeChildren();
		var step = Std.int(224 / teamCount);
		for( t in 0...teamCount ) {
			if( t > 0 ) KFont.drawText(assignRoot, 40 + step * t - 12, 120, "VS");
			KFont.drawText(assignRoot, 40 + step * t + Std.int(step / 2) - 4, 120, KFont.fw(teamSizes[t]));
		}
		var cols = Std.int(step / 24); if( cols < 1 ) cols = 1;
		var perRow = cols * teamCount;
		for( p in 0...game.players ) {
			var t = teamAssign[p];
			var px = 24 * (p % cols) + step * t + Std.int(step / 2) + 40 - 12 * cols;
			var py = 136 + 8 * Std.int(p / perRow);
			KFont.drawText(assignRoot, px, py, (p + 1) + "P");
		}
		var cx = 24 * (assignSel % cols) + step * teamAssign[assignSel] + Std.int(step / 2) + 40 - 12 * cols;
		var cy = 136 + 8 * Std.int(assignSel / perRow);
		assignCursor = new h2d.Bitmap(cursorTile(), assignRoot);
		assignCursor.x = cx - 12;
		assignCursor.y = cy;
	}

	/** 相位 6: そのほかのせってい (sub_401000, 首行 Y=84, 4 行可见需滚动, 光标 X=76, 滚动箭头 @156) */
	function openOtherWindow() {
		otherRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(otherRoot, 8, 9, 23, 10, true);
		otherDyn = new h2d.Object(otherRoot);
		otherUpArrow = new h2d.Bitmap(KFont.glyphTile(199), otherRoot);
		otherUpArrow.x = 156;
		otherUpArrow.y = 72;
		otherDownArrow = new h2d.Bitmap(KFont.glyphTile(200), otherRoot);
		otherDownArrow.x = 156;
		otherDownArrow.y = 141;
		otherScroll = 0;
		otherCursor = new h2d.Bitmap(cursorTile(), otherRoot);
		refreshOtherWindow();
	}

	/** そのほか 6 项当前显示串 (sub_401000 L9449-9455: ＯＦＦ/ＯＮ・なし/あり・%d) */
	function otherValueText(i:Int):String {
		if( i == 3 ) return KFont.fw(Config.weaponCount);
		if( i == 4 ) return Config.terrainDamage ? "あり" : "なし";
		if( i == 5 ) return Config.deathTerrain ? "あり" : "なし";
		var on = switch( i ) {
			case 0: Config.itemSpawn;
			case 1: Config.friendlyFire;
			default: Config.comboMove;
		};
		return on ? "ＯＮ" : "ＯＦＦ";
	}

	function refreshOtherWindow() {
		if( otherDyn != null ) otherDyn.removeChildren();
		for( i in 0...OTHER_ITEMS.length ) {
			var row = i - otherScroll;
			if( row < 0 || row > 3 ) continue;
			KFont.drawText(otherDyn, 88, 84 + row * 16, OTHER_ITEMS[i]);
			KFont.drawText(otherDyn, 216, 84 + row * 16, otherValueText(i));
		}
		// 光标与滚动箭头 (sub_4805DF/sub_480737: X=76, ↑@(156,72) ↓@(156,141) 按 tick/5%2 闪烁)
		if( otherCursor != null ) {
			otherCursor.x = 76;
			otherCursor.y = 84 + (otherSel - otherScroll) * 16;
			otherCursor.visible = otherSel >= otherScroll && otherSel <= otherScroll + 3;
		}
	}

	/** 相位 7: ストーリー [はじめから/つづきから] (L41607-41612, 窗 tile(20,8) w10 h6) */
	function openStoryWindow() {
		storyRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(storyRoot, 20, 8, 10, 6, true);
		for( i in 0...SUB_STORY.length )
			KFont.drawText(storyRoot, 184, 76 + i * 16, SUB_STORY[i]);
		storyCursor = new h2d.Bitmap(cursorTile(), storyRoot);
		storyCursor.x = 172;
		storyCursor.y = 76 + storySel * 16;
	}

	/** 相位 8: [１Ｐ/２Ｐ] (L41912-41913, 窗 tile(26,8) w7 h6) */
	function openPlayerWindow() {
		playerRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(playerRoot, 26, 8, 7, 6, true);
		for( i in 0...SUB_PLAYERS.length )
			KFont.drawText(playerRoot, 232, 76 + i * 16, SUB_PLAYERS[i]);
		playerCursor = new h2d.Bitmap(cursorTile(), playerRoot);
		playerCursor.x = 220;
		playerCursor.y = 76 + playerSel * 16;
	}

	function onOff(v:Bool):String return v ? "ＯＮ" : "ＯＦＦ";

	function knockoutValueText(i:Int):String {
		var d = game.knockout;
		return switch( i ) {
			case 0: KFont.fw(d.gameCount);
			case 1: d.isTag ? "タッグ" : "シングル";
			case 2: KFont.fw(d.playerCount);
			case 3: d.item ? "ON" : "OFF";
			case 4: KFont.fw(d.weaponCount);
			case 5: d.showPoint ? "あり" : "なし";
			case 6: d.groundDamage ? "あり" : "なし";
			default: switch( d.deathTerrainMode ) {
				case 0: "あり";
				case 1: "なし";
				default: "げんてん";
			};
		};
	}

	function openKnockoutBasic() {
		knockoutRoot = new h2d.Object(this);
		// C: 主 5 项列表关掉、标题窗保留；只亮数值窗 tile(10,8,19,14)
		UiKit.menuWindowTiles(knockoutRoot, 10, 8, 19, 14, true);
		knockoutDyn = new h2d.Object(knockoutRoot);
		knockoutUpArrow = new h2d.Bitmap(KFont.glyphTile(199), knockoutRoot);
		knockoutUpArrow.x = 156;
		knockoutUpArrow.y = 64;
		knockoutDownArrow = new h2d.Bitmap(KFont.glyphTile(200), knockoutRoot);
		knockoutDownArrow.x = 156;
		knockoutDownArrow.y = 165;
		knockoutCursor = new h2d.Bitmap(cursorTile(), knockoutRoot);
		knockoutScroll = 0;
		refreshKnockoutBasic();
	}

	function refreshKnockoutBasic() {
		if( knockoutDyn != null ) knockoutDyn.removeChildren();
		for( i in 0...KNOCKOUT_ITEMS.length ) {
			var row = i - knockoutScroll;
			if( row < 0 || row > 5 ) continue;
			KFont.drawText(knockoutDyn, 104, 76 + row * 16, KNOCKOUT_ITEMS[i]);
			KFont.drawText(knockoutDyn, 192, 76 + row * 16, knockoutValueText(i));
		}
		if( knockoutCursor != null ) {
			knockoutCursor.x = 92;
			knockoutCursor.y = 76 + (knockoutSel - knockoutScroll) * 16;
			knockoutCursor.visible = knockoutSel >= knockoutScroll && knockoutSel <= knockoutScroll + 5;
		}
		updateDesc();
	}

	function openKnockoutAdvanced() {
		knockoutRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(knockoutRoot, 9, 10, 21, 10, true);
		refreshKnockoutAdvanced();
	}

	function refreshKnockoutAdvanced() {
		knockoutRoot.removeChildren();
		UiKit.menuWindowTiles(knockoutRoot, 9, 10, 21, 10, true);
		var d = game.knockout;
		var vals = [
			"",
			d.combine ? "あり" : "なし",
			d.friendlyFire ? "あたる" : "あたらない",
			""
		];
		for( i in 0...KNOCKOUT_MENU.length ) {
			KFont.drawText(knockoutRoot, 88, 92 + i * 16, KNOCKOUT_MENU[i]);
			if( vals[i] != "" ) KFont.drawText(knockoutRoot, 184, 92 + i * 16, vals[i]);
		}
		knockoutCursor = new h2d.Bitmap(cursorTile(), knockoutRoot);
		knockoutCursor.x = 76;
		knockoutCursor.y = 92 + knockoutAdvancedSel * 16;
	}

	function openKnockoutAssign() {
		knockoutRoot = new h2d.Object(this);
		UiKit.menuWindowTiles(knockoutRoot, 3, 13, 32, 9, true);
		refreshKnockoutAssign();
	}

	function refreshKnockoutAssign() {
		knockoutRoot.removeChildren();
		UiKit.menuWindowTiles(knockoutRoot, 3, 13, 32, 9, true);
		KFont.drawText(knockoutRoot, 160, 112, "プレイヤー　チーム", 4);
		for( p in 0...game.knockout.playerCount )
			KFont.drawText(knockoutRoot, 48, 136 + p * 8, KFont.fw(p + 1) + "Ｐ　　　　" + KFont.fw(knockoutPlayerTeams[p] + 1));
		knockoutCursor = new h2d.Bitmap(cursorTile(), knockoutRoot);
		knockoutCursor.x = 36;
		knockoutCursor.y = 136 + knockoutAssignSel * 8;
	}

	// ---------- 相位切换 ----------

	function gotoPhase(p:Int) {
		phase = p;
		if( p == 8 && storyRoot != null ) {
			// 原版: はじめから确认后 [１Ｐ/２Ｐ] 窗叠加在 [はじめから] 窗上, 三窗同屏; 仅活动窗显示光标
			if( storyCursor != null ) storyCursor.visible = false;
			openPlayerWindow();
		} else if( p == 7 && storyRoot != null ) {
			// 从相位 8 取消返回: 销毁 1P/2P 窗, 恢复 [はじめから] 窗光标
			if( playerRoot != null ) {
				playerRoot.remove();
				playerRoot = null;
				playerCursor = null;
			}
			if( storyCursor != null ) storyCursor.visible = true;
		} else {
			clearPhaseWindows();
			switch( p ) {
				case 1: openNumWindow();
				case 2: openDiffWindow();
				case 3: openSubWindow();
				case 4: openTeamWindow();
				case 5: openAssignWindow();
				case 6: openOtherWindow();
				case 7: openStoryWindow();
				case 8: openPlayerWindow();
				case 10: openKnockoutBasic();
				case 11: openKnockoutAdvanced();
				case 12: openKnockoutAssign();
			}
		}
		cursorIcon.visible = p == 0;
		updateDesc();
	}

	function closeAll() {
		phase = 0;
		clearPhaseWindows();
		cursorIcon.visible = true;
		updateDesc();
	}

	function applyKnockoutConfig() {
		var d = game.knockout;
		Config.kkGameNum = d.gameCount;
		Config.kkIsTag = d.isTag;
		Config.kkPlayerNum = d.playerCount;
		Config.kkUseItem = d.item;
		Config.kkWeaponNum = d.weaponCount;
		Config.kkShowPoint = d.showPoint;
		Config.kkGroundDamage = d.groundDamage;
		Config.kkBlackHole = d.deathTerrainMode;
		Config.kkCombine = d.combine;
		Config.kkHitSameTeam = d.friendlyFire;
		Config.itemSpawn = d.item;
		Config.weaponCount = d.weaponCount;
		Config.terrainDamage = d.groundDamage;
		Config.deathTerrainMode = d.deathTerrainMode;
		Config.comboMove = d.combine;
		Config.friendlyFire = d.friendlyFire;
		Config.save();
	}

	function beginKnockout() {
		var d = game.knockout;
		applyKnockoutConfig();
		d.resetSession();
		d.configureControllers(knockoutPlayerTeams);
		game.mode = 3;
		game.participants = d.isTag ? 8 : 4;
		game.players = d.playerCount;
		game.cpus = game.participants - game.players;
		closeAll();
		game.gotoKnockoutTeamSelect();
	}

	// ---------- 主循环 ----------

	public function tick() {
		tickCount++;
		if( KFont.sheet == null || itemRoot == null || game.inTransition() ) return;

		if( phase == 6 && otherUpArrow != null && otherDownArrow != null ) {
			var blink = (Std.int(game.uiFrame / 5) % 2) == 0;
			otherUpArrow.visible = (otherScroll > 0) && blink;
			otherDownArrow.visible = (otherScroll < OTHER_ITEMS.length - 4) && blink;
		}
		if( phase == 10 && knockoutUpArrow != null && knockoutDownArrow != null ) {
			var blink = (Std.int(game.uiFrame / 5) % 2) == 0;
			knockoutUpArrow.visible = (knockoutScroll > 0) && blink;
			knockoutDownArrow.visible = (knockoutScroll + 6 < KNOCKOUT_ITEMS.length) && blink;
		}

		var up = kd.core.UiInput.playerDirection(0, 0);
		var down = kd.core.UiInput.playerDirection(0, 1);
		var left = kd.core.UiInput.playerDirection(0, 2);
		var right = kd.core.UiInput.playerDirection(0, 3);
		var ok = kd.core.UiInput.confirm();
		var cancel = kd.core.UiInput.cancelButton();
		var se = kd.res.SoundBank;
		// 原控件先计算方向差，再按各自的输入优先级只处理一个操作。
		if( up && down ) up = down = false;
		if( left && right ) left = right = false;
		switch( phase ) {
			case 2: // 生存难度：垂直 > A > B，水平无操作。
				left = right = false;
				if( up || down ) ok = cancel = false;
				else if( ok ) cancel = false;
			case 4, 5, 12: // 队伍/所属：水平 > 垂直 > A > B。
				if( left || right ) { up = down = ok = cancel = false; }
				else if( up || down ) ok = cancel = false;
				else if( ok ) cancel = false;
			default: // 通用窗口与人数控件：A > B > 水平 > 垂直。
				if( ok ) { cancel = up = down = left = right = false; }
				else if( cancel ) up = down = left = right = false;
				else if( left || right ) up = down = false;
		}
		if( (phase == 0 || phase == 3 || phase == 7 || phase == 8) && (left || right) ) se.playSe("Cursour");

		switch( phase ) {
			case 0: // 主菜单
				if( up || down ) {
					sel = (sel + (down ? 1 : ITEMS.length - 1)) % ITEMS.length;
					cursorIcon.y = 76 + sel * 16; // 光标随项目移动 (sub_4805DF)
					se.playSe("Cursour");
					updateDesc();
				}
				if( ok ) {
					se.playSe("Click");
					switch( sel ) {
						case 0: gotoPhase(7);
						case 1:
							// 按住1P绑定C确认进入七面楚歌 (L41617-41619)。
							var keys = kd.core.Config.keyBindings[0];
							game.mode = keys != null && keys.length > 6 && hxd.Key.isDown(keys[6]) ? 4 : 0;
							game.participants = 4; game.players = 1; game.cpus = 3;
							game.resetBattleTeams();
							numCol = 0;
							gotoPhase(1);
						case 2:
							diffSel = 0;
							gotoPhase(2);
						case 3:
							// 原版相位 10/11/12 → 状态 22，不再借用故事选人。
							game.knockout.resetDefaults();
							knockoutSel = knockoutAdvancedSel = knockoutAssignSel = 0;
							knockoutPlayerTeams = [for( p in 0...8 ) p % 4];
							gotoPhase(10);
						default:
							closeAll();
							game.gotoConfig();
					}
				}

			case 1: // 人数行 (sub_4851F7: 左右列循环, 上下改数, CPU=人数-玩家)
				if( left || right ) {
					numCol = (numCol + (right ? 1 : 2)) % 3;
					se.playSe("Cursour");
					refreshNumWindow();
				}
				var dir = (down ? 1 : 0) - (up ? 1 : 0);
				if( dir != 0 ) {
					// col0 同步规则 (L65608-65622): 优先改 CPU 数, CPU 触界才改玩家数
					var minP = game.mode == 4 ? 1 : 0;   // 七面楚歌强制 ≥1 玩家
					var cpuMin = game.mode == 4 ? 1 : 0; // 快速对战(七面) CPU 1..7, 普通 0..8
					var cpuMax = game.mode == 4 ? 7 : 8;
					if( numCol == 0 ) {
						var v = game.participants + dir;
						if( v >= 2 && v <= 8 ) {
							game.participants = v;
							if( (dir >= 0 || game.cpus <= cpuMin) && (dir <= 0 || game.cpus >= cpuMax) )
								game.players += dir;
							else
								game.cpus += dir;
							if( game.players > game.participants - cpuMin ) game.players = game.participants - cpuMin;
							if( game.players < minP ) game.players = minP;
							game.cpus = game.participants - game.players;
						}
					} else if( numCol == 1 ) {
						var v = game.players + dir;
						if( v >= minP && v <= game.participants ) {
							game.players = v;
							game.cpus = game.participants - v;
						}
					} else {
						var v = game.cpus + dir;
						if( v >= cpuMin && v <= game.participants - minP ) {
							game.cpus = v;
							game.players = game.participants - v;
						}
					}
					se.playSe("Cursour");
					refreshNumWindow();
				}
				if( ok ) {
					se.playSe("Click");
					subSel = 0;
					if( game.mode == 4 ) {
						// C 快速対戦 (+116==2) L41661-41674: 人数相位确认即直连开战,
						// 两队 {玩家数,CPU数} + 道具/同队伤害/合体技强制关 (战斗侧按 mode4 门控)
						game.setBattleTeams([game.players, game.cpus], [for( p in 0...game.players ) 0]);
						closeAll();
						game.gotoCharSelect();
					} else {
						// C L41682-41687: a fresh number confirmation starts with one fighter per team.
						game.resetBattleTeams();
						teamSizes = game.battleTeamSizes.copy();
						teamCount = teamSizes.length;
						teamCol = 0;
						teamPhysicalOrder = [for( i in 0...game.participants ) i];
						gotoPhase(3);
					}
				}
				else if( cancel ) gotoPhase(0);

			case 2: // サバイバル难度 (sub_485955)
				if( up || down ) {
					diffSel = (diffSel + (down ? 1 : DIFFS.length - 1)) % DIFFS.length;
					diffCursor.y = 94 + diffSel * 16;
					se.playSe("Cursour");
				}
				if( ok ) {
					se.playSe("Click");
					// L41708-41720: 难度确定, 人数 1/1/1 → 选人画面
					game.mode = 2;
					game.survivalDifficulty = diffSel;
					game.survivalStreak = 0;
					game.survivalNewRecord = false;
					game.p2Cpu = true;
					game.participants = 1; game.players = 1; game.cpus = 0;
					closeAll();
					game.gotoCharSelect();
				} else if( cancel ) gotoPhase(0);

			case 3: // バトル子菜单 (L41739-41777)
				if( up || down ) {
					subSel = (subSel + (down ? 1 : SUB_BATTLE.length - 1)) % SUB_BATTLE.length;
					subCursor.y = 100 + subSel * 16;
					se.playSe("Cursour");
					updateDesc();
				}
				if( ok ) {
					se.playSe("Click");
					if( subSel == 0 ) {
						closeAll();
						game.gotoCharSelect();
					} else if( subSel == 1 ) gotoPhase(4);
					else gotoPhase(6);
				} else if( cancel ) { numCol = 0; gotoPhase(1); }

			case 4: // チームせってい (sub_48F0A7)
				if( left || right ) {
					teamCol = (teamCol + (right ? 1 : teamCount)) % (teamCount + 1);
					se.playSe("Cursour");
					refreshTeamWindow();
				}
				var dir = (down ? 1 : 0) - (up ? 1 : 0);
				if( dir != 0 ) {
					if( teamCol == 0 ) {
						var v = teamCount + dir;
						if( v >= 2 && v <= game.participants ) {
							teamCount = v;
							// 均分 (L65251-65270): base + 前余数队 +1
							teamSizes = [];
							var base = Std.int(game.participants / v), rem = game.participants % v;
							for( i in 0...v ) teamSizes.push(base + (i < rem ? 1 : 0));
						}
					} else {
						var i = teamCol - 1;
						var v = teamSizes[i] + dir;
						var total = 0;
						for( k in 0...teamSizes.length ) if( k != i ) total += teamSizes[k];
						if( v >= 1 && total + v <= game.participants ) teamSizes[i] = v;
					}
					se.playSe("Cursour");
					refreshTeamWindow();
				}
				if( ok || cancel ) {
					if( ok ) se.playSe("Click"); // C L70275-70291: before capacity validation.
					var sum = 0;
					for( size in teamSizes ) sum += size;
					if( sum != game.participants ) {
						if( teamWarn != null ) teamWarn.remove();
						teamWarn = KFont.drawText(this, 16, 224, "にんずうが　あまっています。");
					} else if( ok ) {
						// C L41806-41819: A resets the physical order before player assignment.
						teamPhysicalOrder = [for( i in 0...game.participants ) i];
						if( game.players >= 2 ) gotoPhase(5);
						else { commitCapacityTeams(); subSel = 1; gotoPhase(3); }
					} else {
						commitCapacityTeams(); // C L41788-41789: B retains physical order.
						subSel = 1;
						gotoPhase(3);
					}
				}

			case 5: // 所属チーム (sub_48E9E7: 左右改所属, 上下换玩家; 确认检查各队人数 ≤ 容量)
				if( left || right ) {
					var dir2 = right ? 1 : teamCount - 1;
					teamAssign[assignSel] = (teamAssign[assignSel] + dir2) % teamCount;
					se.playSe("Cursour");
					refreshAssignWindow();
				}
				if( up || down ) {
					assignSel = (assignSel + (down ? 1 : game.players - 1)) % game.players;
					se.playSe("Cursour");
					refreshAssignWindow();
				}
				if( ok ) {
					se.playSe("Click"); // C L70028-70031: even when the assignment is rejected.
					var counts = [for( t in 0...teamCount ) 0];
					for( a in teamAssign ) counts[a]++;
					var over = false;
					for( t in 0...teamCount ) if( counts[t] > teamSizes[t] ) over = true;
					if( !over ) {
						game.setBattleTeams(teamSizes, teamAssign);
						rebuildTeamPhysicalOrder();
						subSel = 1;
						gotoPhase(3);
					}
				} else if( cancel ) gotoPhase(4); // Keep capacities and column when reopening.

			case 6: // そのほかのせってい (sub_401135: 值即时写回 Config; 4 行可见需滚动)
				if( up || down ) {
					otherSel = (otherSel + (down ? 1 : OTHER_ITEMS.length - 1)) % OTHER_ITEMS.length;
					if( otherSel < otherScroll ) otherScroll = otherSel;
					else if( otherSel > otherScroll + 3 ) otherScroll = otherSel - 3;
					se.playSe("Cursour");
					refreshOtherWindow();
					updateDesc();
				}
				if( left || right ) {
					switch( otherSel ) {
						case 0: Config.itemSpawn = !Config.itemSpawn;
						case 1: Config.friendlyFire = !Config.friendlyFire;
						case 2: Config.comboMove = !Config.comboMove;
						case 3:
							var v = Config.weaponCount + (right ? 1 : -1);
							if( v >= 0 && v <= 8 ) Config.weaponCount = v;
						case 4: Config.terrainDamage = !Config.terrainDamage;
						default: Config.deathTerrain = !Config.deathTerrain;
					}
					Config.save(); // 原版退出时落 KD.ini; 复刻即时持久化防刷新丢失
					se.playSe("Cursour");
					refreshOtherWindow();
				}
				if( ok ) { se.playSe("Click"); subSel = 2; gotoPhase(3); }
				else if( cancel ) { subSel = 2; gotoPhase(3); }

			case 7: // ストーリー [はじめから/つづきから]
				if( up || down ) {
					sel = 0;
					storySel = (storySel + (down ? 1 : SUB_STORY.length - 1)) % SUB_STORY.length;
					if( storyCursor != null ) storyCursor.y = 76 + storySel * 16;
					se.playSe("Cursour");
				}
				if( ok ) {
					se.playSe("Click");
					if( storySel == 0 ) {
						kd.core.StoryData.preserveMetaOnReset = false;
						gotoPhase(8);
					}
					else {
						// つづきから → きろく读档 (状态 20, L41899-41901)
						closeAll();
						game.gotoSaveSelect();
					}
				} else if( cancel ) gotoPhase(0);

			case 8: // １Ｐ/２Ｐ
				if( up || down ) {
					playerSel = (playerSel + (down ? 1 : SUB_PLAYERS.length - 1)) % SUB_PLAYERS.length;
					if( playerCursor != null ) playerCursor.y = 76 + playerSel * 16;
					se.playSe("Cursour");
				}
				if( ok ) {
					se.playSe("Click");
					// L41929-41933: +11968=人数 → 状态 4 ストーリーコンフィグ (保持三窗同屏进黑幕转场, 不提前关闭分支UI)
					game.storyPlayerCount = playerSel + 1;
					game.mode = 1;
					game.p2Cpu = playerSel == 0;
					game.gotoStoryConfig();
				} else if( cancel ) gotoPhase(7);

			case 10: // 勝抜き基本设置 (8项滚动)
				if( up || down ) {
					if( down ) {
						knockoutSel++;
						if( knockoutSel >= KNOCKOUT_ITEMS.length ) knockoutSel = 0;
					} else {
						knockoutSel--;
						if( knockoutSel < 0 ) knockoutSel = KNOCKOUT_ITEMS.length - 1;
					}
					if( knockoutSel < knockoutScroll ) knockoutScroll = knockoutSel;
					else if( knockoutSel >= knockoutScroll + 6 ) knockoutScroll = knockoutSel - 6 + 1;
					se.playSe("Cursour"); refreshKnockoutBasic();
				}
				if( left || right ) {
					var d = game.knockout;
					var dir3 = right ? 1 : -1;
					switch( knockoutSel ) {
						case 0: d.gameCount = (d.gameCount - 1 + dir3 + 9) % 9 + 1;
						case 1:
							d.isTag = !d.isTag;
							var maxP = d.isTag ? 8 : 4;
							if( d.playerCount > maxP ) d.playerCount = maxP;
						case 2:
							var maxP = d.isTag ? 8 : 4;
							d.playerCount = (d.playerCount - 1 + dir3 + maxP) % maxP + 1;
						case 3: d.item = !d.item;
						case 4: d.weaponCount = (d.weaponCount + dir3 + 9) % 9;
						case 5: d.showPoint = !d.showPoint;
						case 6: d.groundDamage = !d.groundDamage;
						case 7: d.deathTerrainMode = (d.deathTerrainMode + dir3 + 3) % 3;
					}
					se.playSe("Cursour"); refreshKnockoutBasic();
				}
				if( ok ) {
					se.playSe("Click");
					if( game.knockout.isTag ) gotoPhase(11);
					else beginKnockout();
				} else if( cancel ) gotoPhase(0);

			case 11: // かちぬき菜单 (sub_480F30/sub_44C60C case 0xB): 0 キャラせんたくへ→组队 / 1 合体开关 / 2 友伤开关 / 3 所属チーム
				if( up || down ) {
					knockoutAdvancedSel = (knockoutAdvancedSel + (down ? 1 : 3)) % 4;
					se.playSe("Cursour"); refreshKnockoutAdvanced();
				}
				if( left || right ) {
					var d = game.knockout;
					switch( knockoutAdvancedSel ) {
						case 1: d.combine = !d.combine;
						case 2: d.friendlyFire = !d.friendlyFire;
						default:
					}
					se.playSe("Cursour");
					if( knockoutAdvancedSel == 1 || knockoutAdvancedSel == 2 ) refreshKnockoutAdvanced();
				}
				// 原版 sub_480227: button0 仅响铃返回 1, 不在控件内翻转开关 — 1/2 行确认无动作 (L51520-51530)
				if( ok ) {
					se.playSe("Click");
					switch( knockoutAdvancedSel ) {
						case 0: beginKnockout();           // キャラせんたくへ → 状态22 组队
						case 3:                            // 所属チーム → 相位12 (≥2 玩家)
							if( game.knockout.playerCount >= 2 ) gotoPhase(12);
							else updateDesc();
						default:                           // がったいわざ/みかたあたり 行: 确认无操作
					}
				} else if( cancel ) gotoPhase(10);

			case 12: // tag 玩家所属队（同队上限 = tag 槽位 2; C byte_4B9988 双槽制）
				var pc = game.knockout.playerCount;
				if( pc > knockoutPlayerTeams.length ) knockoutPlayerTeams = [for( p in 0...pc ) p % 4];
				if( up || down ) {
					knockoutAssignSel = (knockoutAssignSel + (down ? 1 : pc - 1)) % pc;
					se.playSe("Cursour"); refreshKnockoutAssign();
				}
				if( left || right ) {
					knockoutPlayerTeams[knockoutAssignSel] = (knockoutPlayerTeams[knockoutAssignSel] + (right ? 1 : 3)) % 4;
					se.playSe("Cursour"); refreshKnockoutAssign();
				}
				if( ok ) {
					// 确认前校验: 单队人类数 ≤ 槽位 (tag 2) — 超出仍播放 Click 并留在本屏
					var need = game.knockout.isTag ? 2 : 1;
					var counts = [0, 0, 0, 0];
					var overflow = false;
					for( p in 0...pc ) {
						var t = knockoutPlayerTeams[p];
						if( t >= 0 && t < 4 && ++counts[t] > need ) overflow = true;
					}
					se.playSe("Click");
					if( !overflow ) gotoPhase(11);
				}
				else if( cancel ) gotoPhase(11);
		}
	}
}
