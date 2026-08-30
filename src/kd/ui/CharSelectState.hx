package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Palette;
import kd.res.Assets;
import kd.core.Config;

/**
 * CharSelectState — 角色选择界面 (复刻 KD.exe 状态 8: sub_448750 init / sub_447651 每帧 / sub_454469 槽位绘制)。
 * 按原版复刻 (KD.exe.c):
 * - 背景: sub_451EB5 砖块平铺 + 底部 y=200..240 黑;
 * - 顶部滚动说明行 (L39759-39764): 0x4B0944 文案, 每帧 +2540++, X = W*i - 滚动/2, W = 8*字数+16;
 * - 槽位网格 (sub_454469 L44422-44554): 2列×4行, cell = (160*(s/4), 56*(s%4));
 *   卡窗 (x+4,y+20) 152x48; 脸框 (x+8,y+40) 24x24 底 #C67100 + Face.bmp + CharSelBody 列 24*type;
 *   标签 (x+8,y+24): ＯＫ！(已确认) / nＰ (玩家) / ＣＰＵ; 姓名 (x+36,y+24); 流派 (x+84,y+24);
 *   ＨＰ (x+34,y+40)%3d(x+68) / てわざ (x+34,y+56) / あしわざ (x+96,y+40) / なげわざ (x+96,y+56);
 *   类型补正 (L44565-44599): type0→三项+5, 1→てわざ+15, 2→あしわざ+15, 3→なげわざ+15;
 * - 光标 "%d>" (L40097-40101) @ (160*(s/4), 56*(s%4)+24);
 * - 初始角色 (sub_448750 L40133-40157): 槽0=くにお(0), CPU 槽 = 4,8,12,1,5,9,13;
 * - 交互 (sub_447651): 左右=换角色 (同キャラたいせん OFF 时 sub_44E484 跳过已锁角色),
 *   上下=换かくとうタイプ (type+方向+4)%4 (L39847-39868); J=锁定 (+2588=1, 光标前进), K=解锁回退;
 *   全员锁定 → 状态 9 选关 (L40085-40096);
 * - 槽数 = game.participants (バトル 2..8 / サバイバル 1), 玩家数 = game.players。
 * 未复刻: Ｃボタン表示切换 (能力一览/必杀技列表)、セレクト轮盘、スタート一括随机。
 */
class CharSelectState extends h2d.Object {

	// 流派名表 byte_4B4664 (18B/项): 0 かくとうか / 1 マーシャルアーツ / 2 カンフー / 3 じゅうどうか / 4 タイガーマスク
	static final FIGHT_TYPES = ["かくとうか", "マーシャルアーツ", "カンフー", "じゅうどうか", "タイガーマスク"];
	// CPU 槽初始角色 (sub_448750 L40133-40157)
	static final CPU_INIT = [4, 8, 12, 1, 5, 9, 13];
	// 顶部滚动说明 (0x4B0944)
	static final MARQUEE = "キャラクターをせんたくしてください　<>でキャラへんこう　><でタイプへんこう　Ｃボタンでひょうじへんこう　ひっさつわざを　ひょうじちゅう　><で　かいせつひょうじ　セレクトでルーレットかいし　スタートで　けっていしていないキャラ　ランダムけってい";

	var game:kd.core.Game;
	var slotCount:Int = 4;
	var activeSlot:Int = 0;
	var charIds:Array<Int> = [];
	var types:Array<Int> = [];     // +2580[slot]: かくとうタイプ 0..4
	var confirmed:Array<Bool> = []; // +2588[slot]: 0 未决 / 1 ＯＫ！
	var marqueeScroll = 0;         // +2540

	var slotsRoot:h2d.Object;
	var marqueeRoot:h2d.Object;
	var cursors:Array<h2d.Bitmap> = [];
	var tickCount = 0;
	var built = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		// 槽数 = 参加人数 (byte_4B9985); 玩家数 = game.players (byte_4B9986)
		slotCount = game.participants;
		if( slotCount < 1 ) slotCount = 1;
		if( slotCount > 8 ) slotCount = 8;
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return;
		built = true;

		// 1. 背景: 砖块铺满整屏 (sub_454469 a2=-1 分支 L44428-44432, 无黑底)
		UiKit.menuBackground(this, true);

		// 2. 顶部说明带 320x16 + 滚动文字 (L44424-44425 / L39759-39764)
		var band = new h2d.Bitmap(h2d.Tile.fromColor(0xFF000000, 320, 16), this);
		band.y = 0;
		marqueeRoot = new h2d.Object(this);
		refreshMarquee(true);

		// 3. 初始角色 (sub_448750): 槽0=くにお, CPU 槽 4,8,12,1,5,9,13
		charIds = [];
		types = [];
		confirmed = [];
		for( i in 0...slotCount ) {
			var c = i == 0 ? 0 : CPU_INIT[i - 1];
			charIds.push(c % Assets.chars.length);
			types.push(Assets.chars[c % Assets.chars.length].typeId);
			confirmed.push(false);
		}
		activeSlot = 0;

		slotsRoot = new h2d.Object(this);
		refreshAllSlots();
	}

	/** 槽位 → cell 原点 (sub_454469): x=160*(s/4), y=56*(s%4) */
	static function slotCell(s:Int):{ x:Int, y:Int } {
		return { x: 160 * Std.int(s / 4), y: 56 * (s % 4) };
	}

	/** 槽位玩家映射 (byte_4B9988): 前 players 个槽 = 人类玩家, 其余 CPU; -1 = CPU */
	function slotPlayer(s:Int):Int {
		return s < game.players ? s : -1;
	}

	function refreshMarquee(rebuild:Bool) {
		if( marqueeRoot == null ) return;
		if( rebuild ) {
			marqueeRoot.removeChildren();
			var w = MARQUEE.length * 8 + 16; // v39 = 4*lstrlenA + 16 (SJIS 2B/字 → 8px/字)
			var n = Std.int(320 / w) + 2;
			for( i in 0...n ) {
				var t = KFont.drawText(marqueeRoot, w * i, 4, MARQUEE);
				t.x = w * i;
			}
			marqueeRoot.y = 0;
		}
		marqueeRoot.x = -Std.int(marqueeScroll / 2);
	}

	function refreshAllSlots() {
		if( slotsRoot == null ) return;
		slotsRoot.removeChildren();
		cursors = [];

		for( i in 0...slotCount ) {
			var cell = slotCell(i);
			var x = cell.x;
			var y = cell.y;

			var cId = charIds[i] % Assets.chars.length;
			var cData = Assets.chars[cId];
			var tp = types[i] % 5;
			var isOk = confirmed[i];

			// 1. 卡窗 152x48 @ (x+4, y+20) (L44443-44444)
			var cardBg = new h2d.Bitmap(h2d.Tile.fromColor(0xFF000000, 152, 48), slotsRoot);
			cardBg.x = x + 4;
			cardBg.y = y + 20;

			// 2. 脸框底色 24x24 #C67100 @ (x+8, y+40) (L44446-44448)
			var faceBg = new h2d.Bitmap(h2d.Tile.fromColor(0xffC67100, 24, 24), slotsRoot);
			faceBg.x = x + 8;
			faceBg.y = y + 40;

			// 3. 脸图标 Face.bmp @ (x+12, y+40) (L44476)
			drawFaceIcon(slotsRoot, cData.faceId, x + 12, y + 40);

			// 4. 流派剪影 CharSelBody 列 24*type @ (x+8, y+48), 调色板 = 槽位队伍色 (L44477-44485)
			drawSelBody(x + 8, y + 48, tp, i, cId);

			// 5. 标签 (x+8, y+24): ＯＫ！ / nＰ / ＣＰＵ (L44450-44465)
			var sp = slotPlayer(i);
			var tag = isOk ? "ＯＫ！" : (sp >= 0 ? KFont.fw(sp + 1) + "Ｐ" : "ＣＰＵ");
			KFont.drawText(slotsRoot, x + 8, y + 24, tag, 0, false, isOk ? 0x00FF00 : 0xFFFFFF);

			// 6. 姓名 (x+36,y+24) / 流派 (x+84,y+24) (L44470-44471)
			KFont.drawText(slotsRoot, x + 36, y + 24, cData.name);
			var fType = (tp < FIGHT_TYPES.length) ? FIGHT_TYPES[tp] : FIGHT_TYPES[0];
			KFont.drawText(slotsRoot, x + 84, y + 24, fType);

			// 7. 数值 (L44559-44601): ＨＰ/てわざ @x+34 值 @x+68; あしわざ/なげわざ @x+96 值 @x+132;
			//    %3d 左对齐画 (sub_47BC5A), タイプ补正: type0 三项+5 / 1 て+15 / 2 あし+15 / 3 なげ+15
			var pAdd = tp == 0 ? 5 : (tp == 1 ? 15 : 0);
			var kAdd = tp == 0 ? 5 : (tp == 2 ? 15 : 0);
			var tAdd = tp == 0 ? 5 : (tp == 3 ? 15 : 0);
			KFont.drawText(slotsRoot, x + 34, y + 40, "ＨＰ");
			KFont.drawText(slotsRoot, x + 68, y + 40, pad3(cData.hp));
			KFont.drawText(slotsRoot, x + 34, y + 56, "てわざ");
			KFont.drawText(slotsRoot, x + 68, y + 56, pad3(cData.punch + pAdd));
			KFont.drawText(slotsRoot, x + 96, y + 40, "あしわざ");
			KFont.drawText(slotsRoot, x + 132, y + 40, pad3(cData.kick + kAdd));
			KFont.drawText(slotsRoot, x + 96, y + 56, "なげわざ");
			KFont.drawText(slotsRoot, x + 132, y + 56, pad3(cData.thw + tAdd));
		}

		// 8. 玩家光标 "%d>" @ (160*(s/4), 56*(s%4)+24) (L40097-40101)
		for( p in 0...game.players ) {
			var s = playerCursorSlot(p);
			if( s >= 100 ) continue; // 泊位: 无处可去时隐藏 (L40051)
			var cell = slotCell(s);
			var bm = new h2d.Bitmap(glyphPairTile((p + 1) + ">"), slotsRoot);
			bm.x = cell.x;
			bm.y = cell.y + 24;
			cursors.push(bm);
		}
	}

	/** 玩家 p 当前编辑的槽位 (复刻顺序流: 玩家依次编辑未决槽) */
	function playerCursorSlot(p:Int):Int {
		if( p == 0 ) return activeSlot;
		return 100;
	}

	/** ASCII 二字对字形 tile (KFont GLYPH_PAIRS: "1>".."8>" 等) */
	static var pairCache = new Map<String, h2d.Tile>();
	function glyphPairTile(s:String):h2d.Tile {
		if( pairCache.exists(s) ) return pairCache.get(s);
		var t = glyphTileOf(KFont.pairGlyph(s));
		pairCache.set(s, t);
		return t;
	}

	/** %3d 全角空位填充 (sub_47BC5A 数字绘制) */
	static function pad3(v:Int):String {
		var s = KFont.fw(v);
		return s.length >= 3 ? s : StringTools.lpad(s, "　", 3);
	}

	static function glyphTileOf(g:Int):h2d.Tile {
		return KFont.sheet.sub(8 * (g % 16), 8 * Std.int(g / 16), 8, 8);
	}

	/** 流派剪影: CharSelBody 120x24 列 24*type, 调色板 = 槽位队伍色 8*slot (L44477-44485) */
	function drawSelBody(sx:Float, sy:Float, typeId:Int, slot:Int, cId:Int) {
		var bmp = Assets.charSelBody;
		if( bmp == null ) return;
		var palIdx = slot % Assets.palettes.length;
		var pal = Assets.palettes[palIdx];
		var skin = Assets.skinColors.get(Assets.chars[cId].skinId);
		if( skin != null ) pal = Palette.applySkin(pal, skin);
		var t = Bmp2Tile.get('charselbody_p$palIdx', bmp, pal, 0);
		var col = typeId % 5;
		var sub = t.sub(col * 24, 0, 24, 16);
		var bm = new h2d.Bitmap(sub, slotsRoot);
		bm.x = sx;
		bm.y = sy;
	}

	/** 脸部图标: Face.bmp, 每角色 16 tile (sub_478682) */
	function drawFaceIcon(parent:h2d.Object, faceId:Int, fx:Float, fy:Float) {
		var faceBmp = Assets.faceBmp;
		if( faceBmp == null ) return;
		var faceTile = Bmp2Tile.get("face", faceBmp, faceBmp.palette, 0);
		var pat = FighterSprite.facePatternOf(faceId);
		for( c in 0...2 ) {
			var rel = FighterSprite.faceTileOf(pat, 0, c);
			var gid = faceId * 16 + rel;
			var col = gid % 16;
			var row = Std.int(gid / 16);
			var sub = faceTile.sub(col * 8, row * 8, 8, 8);
			var bm = new h2d.Bitmap(sub, parent);
			bm.x = fx + c * 8;
			bm.y = fy;
		}
	}

	/** 同キャラたいせん OFF 时换角色跳过已锁定槽位角色 (sub_44E484 / L42152-42171) */
	function findNextChar(from:Int, dir:Int):Int {
		var n = Assets.chars.length;
		var c = (from + dir + n) % n;
		var guard = 0;
		while( guard++ < n ) {
			if( Config.sameChar ) break;
			var used = false;
			for( k in 0...slotCount ) {
				if( k != activeSlot && confirmed[k] && charIds[k] == c ) used = true;
			}
			if( !used ) break;
			c = (c + dir + n) % n;
		}
		return c;
	}

	public function tick() {
		tickCount++;
		// 滚动说明行 (L39764: 每帧 +1, 周期 2*W)
		var w = MARQUEE.length * 8 + 16;
		marqueeScroll++;
		if( marqueeScroll >= 2 * w ) marqueeScroll = 0;
		refreshMarquee(false);

		if( !built || game.inTransition() ) return;
		var se = kd.res.SoundBank;

		// 左右=换角色 (L39820/39845: Cursour)
		if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) {
			if( !confirmed[activeSlot] ) {
				charIds[activeSlot] = findNextChar(charIds[activeSlot], -1);
				types[activeSlot] = Assets.chars[charIds[activeSlot]].typeId;
				se.playSe("Cursour");
				refreshAllSlots();
			}
		}
		if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
			if( !confirmed[activeSlot] ) {
				charIds[activeSlot] = findNextChar(charIds[activeSlot], 1);
				types[activeSlot] = Assets.chars[charIds[activeSlot]].typeId;
				se.playSe("Cursour");
				refreshAllSlots();
			}
		}

		// 上下=换かくとうタイプ (L39847-39868: (type+方向+4)%4, Cursour)
		if( kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W) ) {
			if( !confirmed[activeSlot] ) {
				types[activeSlot] = (types[activeSlot] + 3) % 4;
				se.playSe("Cursour");
				refreshAllSlots();
			}
		}
		if( kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S) ) {
			if( !confirmed[activeSlot] ) {
				types[activeSlot] = (types[activeSlot] + 1) % 4;
				se.playSe("Cursour");
				refreshAllSlots();
			}
		}

		// J=锁定 (+2588=1, 光标前进到下一个未决槽; L39872-39874: Click)
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			if( !confirmed[activeSlot] ) {
				confirmed[activeSlot] = true;
				se.playSe("Click");
				var next = -1;
				for( k in 0...slotCount ) {
					if( !confirmed[k] ) { next = k; break; }
				}
				if( next >= 0 ) {
					activeSlot = next;
					refreshAllSlots();
				} else {
					// 全员锁定 → 状态 9 选关 (L40085-40096)
					applyToGame();
					if( game.mode == 0 || game.mode == 2 ) game.gotoStageSelect();
					else game.gotoBattle();
				}
			}
		}

		// K=解锁回退 (L39903/40059-40063: 无 SE; 复刻: 槽0 未决时退回菜单便于操作)
		if( kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
			if( confirmed[activeSlot] ) {
				confirmed[activeSlot] = false;
				refreshAllSlots();
			} else if( activeSlot > 0 ) {
				activeSlot--;
				confirmed[activeSlot] = false;
				refreshAllSlots();
			} else {
				game.gotoMenu();
			}
		}
	}

	/** 结果写回 Game: 1P=槽0, 2P/CPU=槽1 (バトル); サバイバル仅槽0 */
	function applyToGame() {
		game.p1Char = charIds[0] % Assets.chars.length;
		game.p1Pal = 0;
		game.p1Type = types[0];
		game.p2Cpu = game.players < 2;
		if( charIds.length > 1 ) {
			game.p2Char = charIds[1] % Assets.chars.length;
			game.p2Pal = 1;
			game.p2Type = types[1];
		}
		if( game.mode == 2 ) game.p2Cpu = true;
	}
}
