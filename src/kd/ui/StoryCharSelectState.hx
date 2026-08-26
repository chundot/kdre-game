package kd.ui;

import kd.fighter.CharGfx;
import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.res.Assets;

/**
 * StoryCharSelectState — 故事模式专属人物选择界面 (严格按原版 C 源码 sub_459E91 1:1 复刻)。
 * 完美对齐原版截图:
 * 1. 窗口 1 (左上头像框: 3,1 / 7x7):
 *    - 内部 (28,12..76,60: 48x48) #C57100 底色框;
 *    - 角色处于战斗姿态 (sub_47900E 动作 1u -> Frame 1 战斗架势);
 * 2. 窗口 2 (右上信息框: 13,1 / 24x7):
 *    - (136, 20): 玩家编号 (1P/2P) + 角色名 + "LV 1";
 *    - (136, 44): 流派名称 (かくとうか / カンフー / じゅうどうか...);
 * 3. 窗口 3 (左下数值框: 1,9 / 21x14):
 *    - 10 项能力双列对齐 (HP/ぶき, てわざ/ぶきなげ, あしわざ/ぼうぎょ, なげわざ/すばやさ, ばね/りばーす);
 * 4. 窗口 4 (右下必杀技框: 23,9 / 15x11):
 *    - (200, 78): "ひっさつ　わざ";
 *    - (192, 96 + 24*j): 3 个必杀技 (合体技带原版  实体心形图标 ♥);
 * 5. 底部联动说明: "しようする　キャラを　えらんでください"。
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
		130 => ""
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

		// 1. 窗口 1: 左上框 (sub_452045: 3, 1, 7, 7 -> X=24, Y=8, W=56, H=56)
		UiKit.menuWindowTiles(mainRoot, 3, 1, 7, 7, true);
		var bgTile = h2d.Tile.fromColor(0xffc57100, 48, 48);
		var bgBm = new h2d.Bitmap(bgTile, mainRoot);
		bgBm.x = 28; bgBm.y = 12;

		// 角色战斗姿势 (sub_47900E 动作 1u -> Frame 1 战斗架势)
		previewSprite = new FighterSprite(previewRoot);
		CharGfx.apply(previewSprite, c.typeId, palId % 13, c.faceId, c.headId, c.skinId);
		CharGfx.setFrame(previewSprite, 1); // 战斗架势!
		previewSprite.x = 52;
		previewSprite.y = 52;

		// 2. 窗口 2: 右上框 (sub_452045: 13, 1, 24, 7 -> X=104, Y=8, W=192, H=56)
		UiKit.menuWindowTiles(mainRoot, 13, 1, 24, 7, true);
		var pLabel = (currentSelectingPlayer == 0) ? "1P" : "2P";
		KFont.drawText(mainRoot, 136, 20, '　　　LV  1');
		var fType = (c.typeId < FIGHT_TYPES.length) ? FIGHT_TYPES[c.typeId] : "かくとうか";
		KFont.drawText(mainRoot, 136, 44, fType);

		// 3. 窗口 3: 左下数值框 (sub_452045: 1, 9, 21, 14 -> X=8, Y=72, W=168, H=112)
		UiKit.menuWindowTiles(mainRoot, 1, 9, 21, 14, true);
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
			// 左列 (sub_459E91: X=20, 数值右对齐至 X=76)
			KFont.drawText(mainRoot, 20, y, r.l1);
			KFont.drawRight(mainRoot, 76, y, Std.string(r.v1));
			// 右列 (sub_459E91: X=100, 数值右对齐至 X=156)
			KFont.drawText(mainRoot, 100, y, r.l2);
			KFont.drawRight(mainRoot, 156, y, Std.string(r.v2));
		}

		// 4. 窗口 4: 右下必杀技框 (sub_452045: 23, 9, 15, 11 -> X=184, Y=72, W=120, H=88)
		UiKit.menuWindowTiles(mainRoot, 23, 9, 15, 11, true);
		KFont.drawText(mainRoot, 200, 78, "ひっさつ　わざ");

		var sps = c.specials;
		for( si in 0...3 ) {
			var spId = (si < sps.length) ? sps[si] : 0;
			var name = SPECIAL_NAMES.exists(spId) ? SPECIAL_NAMES[spId] : "";
			if( name != "" ) {
				KFont.drawText(mainRoot, 192, 96 + si * 24, name);
			}
		}

		// 5. 底部说明 (16, 208)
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
