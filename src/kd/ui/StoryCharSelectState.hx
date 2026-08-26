package kd.ui;

import kd.fighter.CharGfx;
import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.res.Assets;

/**
 * StoryCharSelectState — 故事模式专属人物选择界面 (复刻 KD.exe 状态 4: sub_459E91)。
 * 完美对齐原版截图 4:
 * 1. 左上窗口: #C67100 棕黄底框 + 全身角色站立像素预览;
 * 2. 右上窗口: 玩家编号 (1P/2P), 角色姓名 (くにお/りき...), 等级 (LV 1), 格斗类型 (かくとうか...);
 * 3. 左下窗口: 10 项完整属性双列展示 (HP/ぶき, てわざ/ぶきなげ, あしわざ/ぼうぎょ, なげわざ/すばやさ, ばね/りばーす);
 * 4. 右下窗口: "ひっさつ　わざ" + 3 个必杀技名称 (如 マッハキックⅡ, ひのたまスパイク, ♥ねっけつこうは);
 * 5. 底部原版联动: "しようする　キャラを　えらんでください"。
 */
class StoryCharSelectState extends h2d.Object {

	static final FIGHT_TYPES = ["かくとうか", "カンフー", "じゅうどうか", "マーシャル", "プロレス"];

	static final SPECIAL_NAMES:Map<Int, String> = [
		0 => "",
		1 => "マッハキック",
		2 => "マッハパンチ",
		3 => "ばくれつきゃく",
		4 => "スピンアタック",
		5 => "マッハふみふみ",
		6 => "トルネードアタック",
		7 => "ハイスピンキック",
		8 => "ジャイアントスイング",
		9 => "ハリケーンクラッシュ",
		10 => "ローリングクラッシュ",
		16 => "パイルドライバー",
		23 => "マッハチョップ",
		27 => "ひのたまスパイク",
		45 => "ばくだんパンチ",
		46 => "マッハキックⅡ",
		47 => "マッハパンチⅡ",
		130 => "♥ねっけつこうは"
	];

	var game:kd.core.Game;
	var currentSelectingPlayer:Int = 0; // 0=1P, 1=2P
	var p1CharId:Int = 0;
	var p2CharId:Int = 4; // 默认搭档りき

	var mainRoot:h2d.Object;
	var previewRoot:h2d.Object;
	var previewSprite:FighterSprite;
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

		mainRoot = new h2d.Object(this);
		previewRoot = new h2d.Object(this);

		refresh();
	}

	function refresh() {
		if( mainRoot == null ) return;
		mainRoot.removeChildren();
		if( previewRoot != null ) previewRoot.removeChildren();

		var curCharId = (currentSelectingPlayer == 0) ? p1CharId : p2CharId;
		var c = Assets.chars[curCharId % Assets.chars.length];
		var palId = (currentSelectingPlayer == 0) ? game.p1Pal : game.p2Pal;

		// 1. 左上窗口 (2,1 / 9x8: 72x64)
		UiKit.menuWindowTiles(mainRoot, 2, 1, 9, 8, true);
		var bgTile = h2d.Tile.fromColor(0xffc67100, 56, 48);
		var bgBm = new h2d.Bitmap(bgTile, mainRoot);
		bgBm.x = 24; bgBm.y = 16;

		// 角色全身站姿预览
		previewSprite = CharGfx.preview(curCharId % Assets.chars.length, palId % 13, previewRoot);
		previewSprite.x = 52;
		previewSprite.y = 52;

		// 2. 右上窗口 (11,1 / 27x8: 216x64)
		UiKit.menuWindowTiles(mainRoot, 11, 1, 27, 8, true);
		var pLabel = (currentSelectingPlayer == 0) ? "1P" : "2P";
		KFont.drawText(mainRoot, 108, 24, '　　　LV 1');
		var fType = (c.typeId < FIGHT_TYPES.length) ? FIGHT_TYPES[c.typeId] : "かくとうか";
		KFont.drawText(mainRoot, 108, 48, fType);

		// 3. 左下窗口 - 10项属性双列 (1,9 / 19x16: 152x128)
		UiKit.menuWindowTiles(mainRoot, 1, 9, 19, 16, true);
		var statRows = [
			{ l1: "HP", v1: c.hp, l2: "ぶき", v2: c.weapon },
			{ l1: "てわざ", v1: c.punch, l2: "ぶきなげ", v2: c.wt },
			{ l1: "あしわざ", v1: c.kick, l2: "ぼうぎょ", v2: c.def },
			{ l1: "なげわざ", v1: c.thw, l2: "すばやさ", v2: c.agl },
			{ l1: "ばね", v1: c.jmp, l2: "りばーす", v2: c.rev },
		];
		for( ri in 0...statRows.length ) {
			var r = statRows[ri];
			var y = 84 + ri * 20;
			// 左列 (X=16..84)
			KFont.drawText(mainRoot, 16, y, r.l1);
			KFont.drawRight(mainRoot, 84, y, Std.string(r.v1));
			// 右列 (X=92..152)
			KFont.drawText(mainRoot, 92, y, r.l2);
			KFont.drawRight(mainRoot, 152, y, Std.string(r.v2));
		}

		// 4. 右下窗口 - 必杀技列表 (20,9 / 19x16: 152x128)
		UiKit.menuWindowTiles(mainRoot, 20, 9, 19, 16, true);
		KFont.drawText(mainRoot, 180, 84, "ひっさつ　わざ");

		var sps = c.specials;
		for( si in 0...3 ) {
			var spId = (si < sps.length) ? sps[si] : 0;
			var name = SPECIAL_NAMES.exists(spId) ? SPECIAL_NAMES[spId] : "";
			if( name != "" ) {
				KFont.drawText(mainRoot, 172, 108 + si * 24, name);
			}
		}

		// 5. 底部说明
		if( descRoot != null ) descRoot.remove();
		var prompt = (currentSelectingPlayer == 0) ? "しようする　キャラを　えらんでください" : "パートナーを　えらんでください";
		descRoot = KFont.drawMulti(this, 16, 208, prompt);
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;

		if( hxd.Key.isPressed(hxd.Key.LEFT) || hxd.Key.isPressed(hxd.Key.A) ) {
			if( currentSelectingPlayer == 0 ) {
				p1CharId = (p1CharId + Assets.chars.length - 1) % Assets.chars.length;
			} else {
				p2CharId = (p2CharId + Assets.chars.length - 1) % Assets.chars.length;
			}
			refresh();
		}
		if( hxd.Key.isPressed(hxd.Key.RIGHT) || hxd.Key.isPressed(hxd.Key.D) ) {
			if( currentSelectingPlayer == 0 ) {
				p1CharId = (p1CharId + 1) % Assets.chars.length;
			} else {
				p2CharId = (p2CharId + 1) % Assets.chars.length;
			}
			refresh();
		}

		// 确认键 J / ENTER
		if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
			if( currentSelectingPlayer == 0 && !game.p2Cpu ) {
				// 双人故事模式: 继续选择 2P 搭档
				currentSelectingPlayer = 1;
				refresh();
			} else {
				// 选人完成 -> 启动关卡战斗
				game.p1Char = p1CharId;
				game.p2Char = p2CharId;
				game.stageId = 1;
				game.gotoBattle();
			}
		}

		// 返回键 K / ESC
		if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
			if( currentSelectingPlayer == 1 ) {
				currentSelectingPlayer = 0;
				refresh();
			} else {
				game.gotoStoryConfig();
			}
		}
	}
}
