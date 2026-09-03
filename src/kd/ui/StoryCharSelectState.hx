package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Palette;
import kd.parsers.Types;
import kd.res.Assets;

/**
 * StoryCharSelectState — 状态 14 (init sub_459DE1 / 帧 sub_45AB5E / 渲染 sub_459E91) 相位机:
 *   相位 0 ステータス確認 (自创数值确认, いいです/いやです; いやです → 13 重编);
 *   相位 1 パートナー選択 (1P 模式选 CPU 同伴, L46917-46952);
 *   相位 3 しようするキャラ選択 (しません 路径: 从 roster 选基础角色, 跳过 16..21 号 L46884-46897);
 *   相位 -1 = 复刻旧路径 (かちぬき等直入选人 → 战斗)。
 * 完了 → 状态 15 くみあわせひょう。
 * 布局 (sub_459E91): 左上 CharSelBody+Face 合成立像 / 右上 %dP+名字+LV%2d @(136/168/224,20) + 流派 @(144,44) /
 * 左下 10 项数值 (标签 x=20/100, 值 "%4d" x=52/132, y=84+20i) / 右下必杀技 3 行 (192, 96+24i)。
 * roster 浏览显示 sub_45B346 档案值 (HP×825/1000 + 流派补正 + りばーす=8×列/10)。
 */
class StoryCharSelectState extends h2d.Object {

	static final FIGHT_TYPES = ["かくとうか", "マーシャルアーツ", "カンフー", "じゅうどうか", "タイガーマスク"];

	var game:kd.core.Game;
	var currentSelectingPlayer:Int = 0; // legacy 相位用
	var p1CharId:Int = 0;
	var p2CharId:Int = 4;
	var browseId:Int = 0;               // 相位 1/3 的 roster 浏览
	var confirmSel:Int = 0;             // 相位 0: いいです/いやです

	var mainRoot:h2d.Object;
	var previewRoot:h2d.Object;
	var descRoot:h2d.Object;
	var tickCount = 0;
	var built = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		browseId = 0;
		confirmSel = 0;
		KFont.ensure(() -> {
			normalizeBrowse();
			build();
		});
	}

	/** 当前显示的角色定义: 相位 0 = 自创 profile, 相位 1/3 = roster 档案值预览, legacy = 双选 */
	function sourceDef():{ def:CharacterDef, palId:Int } {
		var phase = game.storySelectPhase;
		if( phase == 0 ) {
			return { def: kd.core.StoryData.profiles[kd.core.StoryData.editIdx].toDef(), palId: game.p1Pal };
		}
		if( phase == 1 || phase == 3 ) {
			return { def: kd.core.StoryData.previewDef(browseId % Assets.chars.length), palId: game.p1Pal };
		}
		var id = (currentSelectingPlayer == 0) ? p1CharId : p2CharId;
		return { def: Assets.chars[id % Assets.chars.length], palId: (currentSelectingPlayer == 0) ? game.p1Pal : game.p2Pal };
	}

	/**
	 * roster 浏览跳过 16..21 号 + profile0 已选角色 (原版 L46884-46898:
	 * do-while 双条件 — Boss 段与 sub_475850(+11816)-1, 即玩家已选 ID 不再出现在后续扫描;
	 * 2P 第二人因此不可能等于第一人, 1P 同伴不可能等于本人)。
	 */
	function stepBrowse(dir:Int) {
		var n = Assets.chars.length;
		var taken = kd.core.StoryData.profiles[0].baseCharId; // +18 编码: >0=已选(角色 ID+1)
		do {
			browseId = (browseId + n + dir) % n;
		} while( browseId >= 16 && browseId <= 21 || (taken > 0 && browseId == taken - 1) );
	}

	/** 进入相位 1/3 时光标避让已选角色 (原版 L46546-46549 的通用化) */
	function normalizeBrowse() {
		var taken = kd.core.StoryData.profiles[0].baseCharId;
		if( taken > 0 && browseId == taken - 1 ) stepBrowse(1);
	}

	function build() {
		if( built ) return;
		built = true;

		UiKit.menuBackground(this);

		mainRoot = new h2d.Object(this);
		previewRoot = new h2d.Object(this);
		refresh();
	}

	function refresh() {
		if( mainRoot == null ) return;
		mainRoot.removeChildren();
		if( previewRoot != null ) previewRoot.removeChildren();

		var src = sourceDef();
		var c = src.def;
		var palId = src.palId;
		var phase = game.storySelectPhase;

		// 1. 窗口 1: 左上框 (sub_452045: 3, 1, 7, 7)
		UiKit.menuWindowTiles(mainRoot, 3, 1, 7, 7, true);
		var bgTile = h2d.Tile.fromColor(0xffc57100, 48, 48);
		var bgBm = new h2d.Bitmap(bgTile, mainRoot);
		bgBm.x = 28; bgBm.y = 12;

		refreshPreview(previewRoot, c, palId);

		// 2. 窗口 2: 右上框 (13, 1, 24, 7): %dP/CPU @(136,20) 名字 @(168,20) LV%2d @(224,20) 流派 @(144,44)
		UiKit.menuWindowTiles(mainRoot, 13, 1, 24, 7, true);
		var profileLv = (phase == 0) ? kd.core.StoryData.profiles[kd.core.StoryData.editIdx].level : 1;
		var tag = (phase == 1) ? "CPU" : (kd.core.StoryData.editIdx + 1) + "P";
		KFont.drawText(mainRoot, 136, 20, tag);
		KFont.drawText(mainRoot, 168, 20, c.name);
		KFont.drawText(mainRoot, 224, 20, "LV" + KFont.fw(profileLv));
		var typeId = c.typeId;
		var fType = (typeId < FIGHT_TYPES.length) ? FIGHT_TYPES[typeId] : "かくとうか";
		KFont.drawText(mainRoot, 144, 44, fType);

		// 3. 窗口 3: 左下数值框 (1, 9, 21, 14): 标签 x=20/100, 值 "%4d" 右缘 x=84/164, y=84+20i (L46600-46790)
		UiKit.menuWindowTiles(mainRoot, 1, 9, 21, 14, true);
		var statRows = [
			{ l1: "ＨＰ", v1: c.hp, l2: "ぶき", v2: c.weapon },
			{ l1: "てわざ", v1: c.punch, l2: "ぶきなげ", v2: c.wt },
			{ l1: "あしわざ", v1: c.kick, l2: "ぼうぎょ", v2: c.def },
			{ l1: "なげわざ", v1: c.thw, l2: "すばやさ", v2: c.agl },
			{ l1: "ばね", v1: c.jmp, l2: "りばーす", v2: c.rev },
		];
		for( ri in 0...statRows.length ) {
			var r = statRows[ri];
			var y = 84 + ri * 20;
			KFont.drawText(mainRoot, 20, y, r.l1);
			KFont.drawRight(mainRoot, 84, y, Std.string(r.v1));
			KFont.drawText(mainRoot, 100, y, r.l2);
			KFont.drawRight(mainRoot, 164, y, Std.string(r.v2));
		}

		// 4. 窗口 4: 右下必杀技框 (23, 9, 15, 11): 3 行 @(192, 96+24i) (L46766-46783);
		//    id0=なし, 特殊技 (128..) 名称带 ♥ 前缀 (原 "$1" 字形)
		UiKit.menuWindowTiles(mainRoot, 23, 9, 15, 11, true);
		KFont.drawText(mainRoot, 200, 78, "ひっさつ　わざ");

		var sps = c.specials;
		for( si in 0...3 ) {
			var spId = (si < sps.length) ? sps[si] : 0;
			var y = 96 + si * 24;
			if( kd.res.SpecialNames.isPassive(spId) ) {
				drawHeart(mainRoot, 192, y);
				KFont.drawText(mainRoot, 200, y, kd.res.SpecialNames.nameOf(spId));
			} else {
				KFont.drawText(mainRoot, 192, y, kd.res.SpecialNames.nameOf(spId));
			}
		}

		// 5. 底部说明/选择行 (16, 208)
		if( descRoot != null ) descRoot.remove();
		var prompt = switch( phase ) {
			case 0:
				var nm = kd.core.StoryData.profiles[kd.core.StoryData.editIdx].name;
				(nm != "" ? nm + "さんの　ステータスです" : "ステータスです") + "\nいいです　　　いやです";
			case 1: "パートナーを　えらんでください";
			case 3: "しようする　キャラを　えらんでください";
			default: (currentSelectingPlayer == 0) ? "しようする　キャラを　えらんでください" : "パートナーを　えらんでください";
		};
		descRoot = KFont.drawMulti(this, 16, 208, prompt);
	}

	/** 左上框内立像两层合成 (sub_459E91 L46687-46699) */
	function refreshPreview(parent:h2d.Object, c:CharacterDef, palId:Int) {
		// 下层: 身体整格 24x24 (列 = 24*type; 原版 CharSelBody 120x24 = 5 列 24x24)
		var body = Assets.charSelBody;
		if( body != null ) {
			var pal = Assets.palettes[palId % Assets.palettes.length];
			var skin = Assets.skinColors.get(c.skinId);
			if( skin != null ) pal = Palette.applySkin(pal, skin);
			var t = Bmp2Tile.get('charselbody_p${palId % Assets.palettes.length}', body, pal, 0);
			var col = c.typeId % 5;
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

	/** ♥ 前缀 (原 "$1" 字形 = 8x8 心形; KFont 字表无对应格, 按原版形状逐像素绘制) */
	function drawHeart(parent:h2d.Object, x:Float, y:Float) {
		var g = new h2d.Graphics(parent);
		g.beginFill(0xF8B8C8);
		var rows = [
			[0, 1, 1, 0, 1, 1, 0],
			[1, 1, 1, 1, 1, 1, 1],
			[1, 1, 1, 1, 1, 1, 1],
			[0, 1, 1, 1, 1, 1, 0],
			[0, 0, 1, 1, 1, 0, 0],
			[0, 0, 0, 1, 0, 0, 0],
		];
		for( r in 0...rows.length )
			for( cx in 0...7 )
				if( rows[r][cx] == 1 ) g.drawRect(x + cx, y + 1 + r, 1, 1);
		g.endFill();
	}

	/** 相位 0 いいです 后的流程: 下一玩家编辑 / 1P 同伴选择 / くみあわせひょう */
	function nextFlow() {
		if( kd.core.StoryData.editIdx + 1 < kd.core.StoryData.editMode ) {
			kd.core.StoryData.editIdx++;
			game.gotoStoryEdit(kd.core.StoryData.editIdx);
		} else if( kd.core.StoryData.editMode == 1 ) {
			game.storySelectPhase = 1;
			browseId = 0;
			confirmSel = 0;
			normalizeBrowse();
			refresh();
		} else {
			game.gotoMatchup();
		}
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;
		var phase = game.storySelectPhase;
		var se = kd.res.SoundBank;

		if( phase == 0 ) {
			// ステータス確認: いいです/いやです
			if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.RIGHT)
				|| kd.core.InputEdge.pressed(hxd.Key.A) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
				confirmSel = (confirmSel + 1) % 2;
				se.playSe("Cursour");
				refresh();
			}
			if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
				se.playSe("Click");
				if( confirmSel == 0 ) {
					nextFlow();
				} else {
					// いやです → 状态 13 重编 (L47024-47058)
					game.gotoStoryEdit(kd.core.StoryData.editIdx);
				}
			}
			if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
				game.gotoStoryEdit(kd.core.StoryData.editIdx);
			}
			return;
		}

		if( phase == 1 || phase == 3 ) {
			// roster 浏览
			if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) {
				stepBrowse(-1);
				se.playSe("Cursour");
				refresh();
			}
			if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
				stepBrowse(1);
				se.playSe("Cursour");
				refresh();
			}
			if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
				se.playSe("Click");
				if( phase == 1 ) {
					// パートナー → profile1 (sub_475730 记 id+1) → 状态 15
					kd.core.StoryData.fromBase(kd.core.StoryData.profiles[1], browseId);
					game.gotoMatchup();
				} else {
					// しようするキャラ → profile[editIdx] → 下一人 / 同伴 / くみあわせ
					kd.core.StoryData.fromBase(kd.core.StoryData.profiles[kd.core.StoryData.editIdx], browseId);
					nextFlow();
					if( game.storySelectPhase == 3 ) browseId = 0;
				}
			}
			if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
				game.gotoStoryEdit(kd.core.StoryData.editIdx);
			}
			return;
		}

		// ---------- legacy 相位 (-1): かちぬき等直入 ----------
		if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) {
			if( currentSelectingPlayer == 0 ) {
				p1CharId = (p1CharId + Assets.chars.length - 1) % Assets.chars.length;
			} else {
				p2CharId = (p2CharId + Assets.chars.length - 1) % Assets.chars.length;
			}
			se.playSe("Cursour");
			refresh();
		}
		if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
			if( currentSelectingPlayer == 0 ) {
				p1CharId = (p1CharId + 1) % Assets.chars.length;
			} else {
				p2CharId = (p2CharId + 1) % Assets.chars.length;
			}
			se.playSe("Cursour");
			refresh();
		}

		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			se.playSe("Click");
			if( currentSelectingPlayer == 0 && !game.p2Cpu ) {
				currentSelectingPlayer = 1;
				refresh();
			} else {
				game.p1Char = p1CharId;
				game.p2Char = p2CharId;
				game.stageId = 1;
				game.gotoBattle();
			}
		}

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
