package kd.ui;

import kd.fighter.CharGfx;
import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Palette;
import kd.res.Assets;

/**
 * CharSelectState — 角色选择界面 (复刻 KD.exe 状态 8, sub_448750 / sub_454469 / sub_456D33)。
 * 完美对齐原版:
 * - 背景: System04 砖块平铺 24 行 (sub_451EB5), 底部 y=200..240 纯黑;
 * - 槽位 (sub_454469): 每卡 160x56, col = 160*(n/4), row = 56*(n%4)+20;
 *   卡内: (8,20) 24x24 脸部框 (底色 #C67100, sub_49FFEC(0xC6,0x71,0));
 *   标签 (8,24): ＯＫ！/１Ｐ/２Ｐ..ＮＰ/ＣＰＵ (byte_4B1F1C/4B1F2C);
 *   姓名 (36,24): CharData.txt 第 1 字段; 格斗类型 (84,24): byte_4B4664[18*type];
 *   数值 (34..96, 40/56): ＨＰ / てわざ / あしわざ / なげわざ (%3d 右对齐);
 * - 底部预览 (sub_456D33 描述区): 大头像 + 全身站立像 (战斗姿态 frame 0);
 * - 导航: 左右切角色, 上下切调色板, J 锁定, K 取消。
 */
class CharSelectState extends h2d.Object {

	static final FIGHT_TYPES = ["かくとう家", "カンフー", "じゅうどう家", "マーシャル", "プロレス"];

	var game:kd.core.Game;
	var slotCount:Int = 4;
	var activeSlot:Int = 0;
	var charIds:Array<Int> = [0, 1, 2, 3];
	var palIds:Array<Int> = [0, 1, 2, 3];
	var confirmed:Array<Bool> = [false, false, false, false];

	var slotsRoot:h2d.Object;
	var previewRoot:h2d.Object;
	var previewSprite:FighterSprite;
	var tickCount = 0;
	var built = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		// 故事模式 2 槽位 (主角+搭档), 对战模式 4 槽位
		slotCount = (game.mode == 1) ? 2 : 4;
		if( game.mode == 0 && game.p2Cpu ) {
			// 单人对战: 1P vs CPU
			charIds = [game.p1Char, 1, 2, 3];
			palIds = [game.p1Pal, 1, 2, 3];
		}
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return;
		built = true;

		// 1. 菜单背景 (System04 砖块平铺 + 底部黑, sub_451EB5)
		UiKit.menuBackground(this);

		slotsRoot = new h2d.Object(this);
		previewRoot = new h2d.Object(this);

		refreshAllSlots();
		updateDesc();
	}

	/** 槽位 → 卡片原点 (sub_454469): col=160*(n/4), row=56*(n%4)+20 */
	static function slotPos(n:Int):{ x:Int, y:Int } {
		return { x: 160 * Std.int(n / 4), y: 56 * (n % 4) + 20 };
	}

	function refreshAllSlots() {
		if( slotsRoot == null ) return;
		slotsRoot.removeChildren();

		for( i in 0...slotCount ) {
			var pos = slotPos(i);
			var x = pos.x;
			var y = pos.y;

			var cId = charIds[i] % Assets.chars.length;
			var palId = palIds[i] % 13;
			var cData = Assets.chars[cId];
			var isOk = confirmed[i];

			// 1. 卡片黑底 152x48 @ (+4,+0) (sub_4A02E9 黑填充 L44444)
			var cardBg = new h2d.Bitmap(h2d.Tile.fromColor(0xFF000000, 152, 48), slotsRoot);
			cardBg.x = x + 4;
			cardBg.y = y;

			// 2. 脸部框底色: 24x24 #C67100 @ (+8,+20) (sub_49FFEC(0xC6,0x71,0) L44448)
			var faceBg = new h2d.Bitmap(h2d.Tile.fromColor(0xffC67100, 24, 24), slotsRoot);
			faceBg.x = x + 8;
			faceBg.y = y + 20;

			// 3. 脸部图标 16x8 @ (+12,+20) (sub_47900E L44476)
			drawFaceIcon(slotsRoot, cData.faceId, x + 12, y + 20);

			// 4. 标签 (8,+4): ＯＫ！ / ＣＰＵ / %dＰ (L44453-44464)
			var tag = isOk ? "ＯＫ！" : (i == 0 ? "１Ｐ" : (i == 1 ? (game.p2Cpu ? "ＣＰＵ" : "２Ｐ") : "ＣＰＵ"));
			KFont.drawText(slotsRoot, x + 8, y + 4, tag, 0, false, isOk ? 0x00FF00 : 0xFFFFFF);

			// 5. 姓名 (36,+4) — CharData 第 1 字段; 格斗类型 (84,+4) (L44470-44471)
			KFont.drawText(slotsRoot, x + 36, y + 4, cData.name);
			var fType = (cData.typeId < FIGHT_TYPES.length) ? FIGHT_TYPES[cData.typeId] : "かくとう家";
			KFont.drawText(slotsRoot, x + 84, y + 4, fType);

			// 6. 流派剪影 CharSelBody 24x16 @ (+8,+28) 列=24*type, 01p 调色板着色 (L44483-44485)
			drawSelBody(x + 8, y + 28, cData.typeId, palId);

			// 7. 数值 (L44559-44601): ＨＰ(34,+20)→(68,+20), てわざ(34,+36)→(68,+36),
			//    あしわざ(96,+20)→(132,+20), なげわざ(96,+36)→(132,+36); 2580 流派加成
			var pAdd = cData.typeId == 0 ? 5 : (cData.typeId == 1 ? 15 : 0);
			var kAdd = cData.typeId == 0 ? 5 : (cData.typeId == 2 ? 15 : 0);
			var tAdd = cData.typeId == 0 ? 5 : (cData.typeId == 3 ? 15 : 0);
			KFont.drawText(slotsRoot, x + 34, y + 20, "ＨＰ");
			KFont.drawRight(slotsRoot, x + 68 + 8, y + 20, Std.string(cData.hp));
			KFont.drawText(slotsRoot, x + 34, y + 36, "てわざ");
			KFont.drawRight(slotsRoot, x + 68 + 8, y + 36, Std.string(cData.punch + pAdd));
			KFont.drawText(slotsRoot, x + 96, y + 20, "あしわざ");
			KFont.drawRight(slotsRoot, x + 132 + 8, y + 20, Std.string(cData.kick + kAdd));
			KFont.drawText(slotsRoot, x + 96, y + 36, "なげわざ");
			KFont.drawRight(slotsRoot, x + 132 + 8, y + 36, Std.string(cData.thw + tAdd));
		}

		refreshPreview();
	}

	/** 流派剪影: CharSelBody.bmp 120x24 (5 行x8 列 24x16 姿势), 调色板 = 当前 palId (sub_47C427 8 套 / sub_485E5A 重映射) */
	function drawSelBody(sx:Float, sy:Float, typeId:Int, palId:Int) {
		var bmp = Assets.charSelBody;
		if( bmp == null ) return;
		var pal = Assets.palettes[palId];
		var skin = Assets.skinColors.get(Assets.chars[charIds[activeSlot] % Assets.chars.length].skinId);
		if( skin != null ) pal = Palette.applySkin(pal, skin);
		var t = Bmp2Tile.get('charselbody_p$palId', bmp, pal, 0);
		var col = typeId % 5; // 图 120px = 5 列 24px (24*type 上限 3+1 列, 复刻按 5 列布局取模防越界)
		var row = 0;
		var sub = t.sub(col * 24, row, 24, 16);
		var bm = new h2d.Bitmap(sub, slotsRoot);
		bm.x = sx;
		bm.y = sy;
	}

	/** 脸部图标: Face.bmp, 每角色 16 tile (sub_478682: tile = faceId*16 + FACE_TILE_TABLE, 16 tile/行) */	function drawFaceIcon(parent:h2d.Object, faceId:Int, fx:Float, fy:Float) {
		var faceBmp = Assets.faceBmp;
		if( faceBmp == null ) return;
		// Face.bmp 用自身内嵌调色板 (sub_478682: faceTile 透明 0)
		var faceTile = Bmp2Tile.get("face", faceBmp, faceBmp.palette, 0);
		// 普通 pattern 宽 2 高 1: 上半 tile = FACE_TILE_TABLE[2*pat+0], 下半 = [2*pat+1]? 实为 2x1: 左右两块
		// FACE_WIDTHS=2, FACE_HEIGHTS=1 → tileTableIdx = 2*pat + (0*2+c)
		var pat = FighterSprite.facePatternOf(faceId);
		var pw = 2;
		for( c in 0...pw ) {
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

	function refreshPreview() {
		if( previewRoot == null ) return;
		previewRoot.removeChildren();

		var cId = charIds[activeSlot] % Assets.chars.length;
		var palId = palIds[activeSlot] % 13;
		// 战斗姿态: frame 0 = 待机站立 (sub_47482E 初始化 ActionID=4/3 → 帧 0)
		previewSprite = CharGfx.preview(cId, palId, previewRoot);
		previewSprite.x = 250;
		previewSprite.y = 195;
	}

	function updateDesc() {
		var cId = charIds[activeSlot] % Assets.chars.length;
		var cData = Assets.chars[cId];
		var fType = (cData.typeId < FIGHT_TYPES.length) ? FIGHT_TYPES[cData.typeId] : "かくとう家";
		if( descRoot != null ) descRoot.remove();
		// 说明放右半空置区 (卡槽只在 x=0..160 列, sub_456D33 描述区等价位置), 避免与卡 4 数值重叠
		descRoot = KFont.drawMulti(this, 170, 24,
			cData.name + "\n" + fType + "\nＨＰ" + KFont.fw(cData.hp) + "\n\n←→ キャラ\n↑↓ カラー\nＪ けってい\nＫ もどる");
	}

	var descRoot:h2d.Object;

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;

		// 左右切换角色
		if( hxd.Key.isPressed(hxd.Key.LEFT) || hxd.Key.isPressed(hxd.Key.A) ) {
			if( !confirmed[activeSlot] ) {
				charIds[activeSlot] = (charIds[activeSlot] + Assets.chars.length - 1) % Assets.chars.length;
				refreshAllSlots();
				updateDesc();
			}
		}
		if( hxd.Key.isPressed(hxd.Key.RIGHT) || hxd.Key.isPressed(hxd.Key.D) ) {
			if( !confirmed[activeSlot] ) {
				charIds[activeSlot] = (charIds[activeSlot] + 1) % Assets.chars.length;
				refreshAllSlots();
				updateDesc();
			}
		}

		// 上下切换调色板
		if( hxd.Key.isPressed(hxd.Key.UP) || hxd.Key.isPressed(hxd.Key.W) ) {
			if( !confirmed[activeSlot] ) {
				palIds[activeSlot] = (palIds[activeSlot] + 13 - 1) % 13;
				refreshAllSlots();
			}
		}
		if( hxd.Key.isPressed(hxd.Key.DOWN) || hxd.Key.isPressed(hxd.Key.S) ) {
			if( !confirmed[activeSlot] ) {
				palIds[activeSlot] = (palIds[activeSlot] + 1) % 13;
				refreshAllSlots();
			}
		}

		// 确认键 (锁定当前槽位，全部锁定后进战斗或选关)
		if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
			if( !confirmed[activeSlot] ) {
				// おなじキャラたいせん OFF 时: 不许与其他已锁定槽位重复
				var dup = false;
				if( !kd.core.Config.sameChar ) {
					for( k in 0...slotCount ) {
						if( k != activeSlot && confirmed[k] && charIds[k] == charIds[activeSlot] ) dup = true;
					}
				}
				if( dup ) return;
				confirmed[activeSlot] = true;
				// 寻找下一个未锁定的槽位
				var next = -1;
				for( k in 0...slotCount ) {
					if( !confirmed[k] ) { next = k; break; }
				}
				if( next >= 0 ) {
					activeSlot = next;
					refreshAllSlots();
					updateDesc();
				} else {
					// 全部就绪 -> 进关卡选择或直接开战
					game.p1Char = charIds[0];
					game.p1Pal = palIds[0];
					if( slotCount > 1 ) {
						game.p2Char = charIds[1];
						game.p2Pal = palIds[1];
					}
					if( game.mode == 0 ) {
						game.gotoStageSelect();
					} else {
						game.stageId = 1;
						game.gotoBattle();
					}
				}
			}
		}

		// 取消键
		if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
			if( confirmed[activeSlot] ) {
				confirmed[activeSlot] = false;
				refreshAllSlots();
				updateDesc();
			} else if( activeSlot > 0 ) {
				activeSlot--;
				confirmed[activeSlot] = false;
				refreshAllSlots();
				updateDesc();
			} else {
				game.gotoMenu();
			}
		}
	}
}
