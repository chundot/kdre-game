package kd.ui;

import kd.fighter.CharGfx;
import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.res.Assets;

/**
 * CharSelectState — 角色选择界面 (复刻 KD.exe 状态 4 / sub_454469 / sub_47482E)。
 * 完美对齐原版:
 * - 原版双列/四槽位布局 (sub_454469):
 *   左列 1P / 2P (Y=20, Y=76), 右列 CPU1 / CPU2 (Y=132, Y=188);
 *   每个槽位包含:
 *   1. 顶部栏: 玩家标识 (１Ｐ / ２Ｐ / ＣＰＵ / ＯＫ！), 角色姓名 (くにお/りき...), 格斗类型 (かくとう家/カンフー...);
 *   2. 头像框: 24x24 #C67100 底色框 + 原版五官/发型 (Face.bmp + Head.bmp);
 *   3. 状态数值: ＨＰ, てわざ, あしわざ, なげわざ (右对齐 3 位数);
 * - 左右键切换角色, 上下键切换队伍/调色板, J/Enter 锁定 (ＯＫ！), K/ESC 返回。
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
	var descRoot:h2d.Object;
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

		// 1. 菜单背景 (System04.bmp)
		UiKit.menuBackground(this);

		// 2. 标题窗口 "キャラクター　セレクト" (图块 10,1 / 20x3)
		UiKit.menuWindowTiles(this, 10, 1, 20, 3, true);
		KFont.drawText(this, 160, 14, "キャラクター　セレクト", 4);

		slotsRoot = new h2d.Object(this);
		previewRoot = new h2d.Object(this);

		refreshAllSlots();
		updateDesc();
	}

	function refreshAllSlots() {
		if( slotsRoot == null ) return;
		slotsRoot.removeChildren();

		for( i in 0...slotCount ) {
			var isLeft = (i < 2);
			var col = isLeft ? 0 : 1;
			var row = isLeft ? i : (i - 2);

			var x = 8 + col * 154;
			var y = 38 + row * 82;
			var w = 150;
			var h = 76;

			var cId = charIds[i] % Assets.chars.length;
			var palId = palIds[i] % 13;
			var cData = Assets.chars[cId];
			var isCur = (i == activeSlot);
			var isOk = confirmed[i];

			// 槽位外框 (纯黑底 + 1px 细线边框)
			var boxRoot = new h2d.Object(slotsRoot);
			var bg = h2d.Tile.fromColor(0xff000000, w, h);
			var bgBm = new h2d.Bitmap(bg, boxRoot);
			bgBm.x = x; bgBm.y = y;

			var g = new h2d.Graphics(boxRoot);
			g.lineStyle(1, isCur ? 0xffffff : 0x555555, 1);
			g.drawRect(x, y, w, h);

			// 1. 顶部栏 (Y = y + 4)
			var tag = isOk ? "ＯＫ！" : (i == 0 ? "１Ｐ" : (i == 1 && !game.p2Cpu ? "２Ｐ" : "ＣＰＵ"));
			KFont.drawText(boxRoot, x + 6, y + 6, tag, 0, false, isOk ? 0x00FF00 : 0xFFFFFF);
			KFont.drawText(boxRoot, x + 38, y + 6, cData.name);
			// 格斗类型 (かくとう家, カンフー, じゅうどう家等)
			var fType = (cData.typeId < FIGHT_TYPES.length) ? FIGHT_TYPES[cData.typeId] : "かくとう家";
			KFont.drawText(boxRoot, x + 96, y + 6, fType, 0, false, 0xFFFF88);

			// 2. 头像框 (24x24 #C67100 底色框)
			var faceBg = h2d.Tile.fromColor(0xffc67100, 24, 24);
			var faceBm = new h2d.Bitmap(faceBg, boxRoot);
			faceBm.x = x + 6; faceBm.y = y + 24;

			drawFaceIcon(boxRoot, cData.faceId, palId, x + 10, y + 28);

			// 3. 状态数值 (HP, てわざ, あしわざ, なげわざ)
			var sy = y + 24;
			KFont.drawText(boxRoot, x + 36, sy, "ＨＰ");
			KFont.drawRight(boxRoot, x + 88, sy, Std.string(cData.hp));

			KFont.drawText(boxRoot, x + 94, sy, "てわざ");
			KFont.drawRight(boxRoot, x + 144, sy, Std.string(cData.punch));

			KFont.drawText(boxRoot, x + 36, sy + 16, "あし");
			KFont.drawRight(boxRoot, x + 88, sy + 16, Std.string(cData.kick));

			KFont.drawText(boxRoot, x + 94, sy + 16, "なげ");
			KFont.drawRight(boxRoot, x + 144, sy + 16, Std.string(cData.thw));

			// 4. 颜色标识 (底栏)
			KFont.drawText(boxRoot, x + 36, sy + 32, 'カラー: /13');
		}

		refreshPreview();
	}

	function drawFaceIcon(parent:h2d.Object, faceId:Int, palId:Int, fx:Float, fy:Float) {
		var faceBmp = Assets.faceBmp;
		if( faceBmp == null ) return;
		var pal = Assets.palettes[palId % Assets.palettes.length];
		var faceTile = Bmp2Tile.get("face_" + palId, faceBmp, pal, 0);
		var sub = faceTile.sub(0, (faceId % 20) * 8, 16, 8);
		var bm = new h2d.Bitmap(sub, parent);
		bm.x = fx;
		bm.y = fy;
		bm.scaleX = 1;
		bm.scaleY = 2;
	}

	function refreshPreview() {
		if( previewRoot == null ) return;
		previewRoot.removeChildren();

		var cId = charIds[activeSlot] % Assets.chars.length;
		var palId = palIds[activeSlot] % 13;
		previewSprite = CharGfx.preview(cId, palId, previewRoot);
		previewSprite.x = 280;
		previewSprite.y = 200;
	}

	function updateDesc() {
		if( descRoot != null ) descRoot.remove();
		descRoot = KFont.drawMulti(this, 16, 208, "カーソルで　キャラ／カラーを　えらんでください\nＪボタンで　けってい　Ｋボタンで　もどる");
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;

		// 左右切换角色
		if( hxd.Key.isPressed(hxd.Key.LEFT) || hxd.Key.isPressed(hxd.Key.A) ) {
			if( !confirmed[activeSlot] ) {
				charIds[activeSlot] = (charIds[activeSlot] + Assets.chars.length - 1) % Assets.chars.length;
				refreshAllSlots();
			}
		}
		if( hxd.Key.isPressed(hxd.Key.RIGHT) || hxd.Key.isPressed(hxd.Key.D) ) {
			if( !confirmed[activeSlot] ) {
				charIds[activeSlot] = (charIds[activeSlot] + 1) % Assets.chars.length;
				refreshAllSlots();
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
				confirmed[activeSlot] = true;
				// 寻找下一个未锁定的槽位
				var next = -1;
				for( k in 0...slotCount ) {
					if( !confirmed[k] ) { next = k; break; }
				}
				if( next >= 0 ) {
					activeSlot = next;
					refreshAllSlots();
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
			} else if( activeSlot > 0 ) {
				activeSlot--;
				confirmed[activeSlot] = false;
				refreshAllSlots();
			} else {
				game.gotoMenu();
			}
		}
	}
}
