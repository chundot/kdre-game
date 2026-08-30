package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Palette;
import kd.res.Assets;

/**
 * StoryCharSelectState — 故事模式专属人物选择界面 (复刻原版状态 14, sub_459DE1/sub_45AB5E/渲染 sub_459E91)。
 * 按原版 C 源码复刻:
 * 1. 左上头像框 (sub_452045 3,1,7,7 = px(24,8) 56x56; 内填 (28,12) 48x48 #C57100, L46601-46608):
 *    两层 1:1 合成 (L46687-46699) — CharSelBody 整格 24x24 (列=24*タイプ) @ (40,28) +
 *    Face.bmp 脸上半条 16x8 @ (44,20) (sub_47900E mode1);
 * 2. 右上信息框 (13,1,24x7 = px(104,8)): LV / 流派名;
 * 3. 左下数值框 (1,9,21x14 = px(8,72)): 10 项能力双列 (20/100, 84+20i);
 * 4. 右下必杀技框 (23,9,15x11 = px(184,72)): ひっさつ　わざ + 3 技;
 * 5. 底部说明 (16,208)。
 */
class StoryCharSelectState extends h2d.Object {

	static final FIGHT_TYPES = ["かくとうか", "マーシャルアーツ", "カンフー", "じゅうどうか", "タイガーマスク"];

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

		// 角色立像: 两层合成 (sub_459E91 L46687-46699) —
		// 下层身体: CharSelBody 整格 24x24 (源 (24*タイプ,0)) @ (40,28); 上层脸: Face.bmp 16x8 上半条 @ (44,20)
		refreshPreview(previewRoot, curCharId, c.typeId, palId);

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

	/** 左上框内立像两层合成 (sub_459E91 L46687-46699):
	 *  身体 = CharSelBody 24x24 整格 (24*タイプ 列) @ (40,28), 调色板 = 角色肤色重映射;
	 *  脸 = Face.bmp 脸 CG 上半条 16x8 (2x1 瓦片) @ (44,20)。 */
	function refreshPreview(parent:h2d.Object, charId:Int, typeId:Int, palId:Int) {
		var c = Assets.chars[charId % Assets.chars.length];

		// 下层: 身体整格 24x24 (列 = 24*type; 原版 CharSelBody 120x24 = 5 列 24x24)
		var body = Assets.charSelBody;
		if( body != null ) {
			var pal = Assets.palettes[palId % Assets.palettes.length];
			var skin = Assets.skinColors.get(c.skinId);
			if( skin != null ) pal = Palette.applySkin(pal, skin);
			var t = Bmp2Tile.get('charselbody_p${palId % Assets.palettes.length}', body, pal, 0);
			var col = typeId % 5;
			var bm = new h2d.Bitmap(t.sub(col * 24, 0, 24, 24), parent);
			bm.x = 40;
			bm.y = 28;
		}

		// 上层: 脸上半条 16x8 (sub_478682 mode1: 2 列 x 1 行 8px 瓦片)
		var faceBmp = Assets.faceBmp;
		if( faceBmp != null ) {
			var faceTile = Bmp2Tile.get("face", faceBmp, faceBmp.palette, 0);
			var pat = FighterSprite.facePatternOf(c.faceId);
			for( cx in 0...2 ) {
				var rel = FighterSprite.faceTileOf(pat, 0, cx);
				var gid = c.faceId * 16 + rel;
				var sub = faceTile.sub((gid % 16) * 8, Std.int(gid / 16) * 8, 8, 8);
				var bm = new h2d.Bitmap(sub, parent);
				bm.x = 44 + cx * 8;
				bm.y = 20;
			}
		}
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;

		// 换角色音 (原版选人态 L39820/39845: 角色切换播 Cursour)
		if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) {
			if( currentSelectingPlayer == 0 ) {
				p1CharId = (p1CharId + Assets.chars.length - 1) % Assets.chars.length;
			} else {
				p2CharId = (p2CharId + Assets.chars.length - 1) % Assets.chars.length;
			}
			kd.res.SoundBank.playSe("Cursour");
			refresh();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
			if( currentSelectingPlayer == 0 ) {
				p1CharId = (p1CharId + 1) % Assets.chars.length;
			} else {
				p2CharId = (p2CharId + 1) % Assets.chars.length;
			}
			kd.res.SoundBank.playSe("Cursour");
			refresh();
		}

		// 确认键 J / ENTER
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			// 确认音 (原版 L39874: 锁定播 Click)
			kd.res.SoundBank.playSe("Click");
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
		if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
			if( currentSelectingPlayer == 1 ) {
				currentSelectingPlayer = 0;
				refresh();
			} else {
				game.gotoStoryConfig();
			}
		}
	}
}
