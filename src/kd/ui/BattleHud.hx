package kd.ui;

import kd.fighter.Fighter;
import kd.gfx.Bmp2Tile;
import kd.res.Assets;

/**
 * BattleHud — 原版战斗底部状态栏 (严格 1:1 复刻原版截屏 media_1787820764740.png)。
 *
 * 布局规范:
 * - 尺寸: 320x64 (Y=176..240), 纯黑背景 + 顶部 1px 白边框;
 * - 格局: 4 列 x 2 行 (最多支持 8 角色同屏显示);
 *   - 第 1 行: Y=180 (槽位 0..3: 1P/CPU1/CPU2/CPU3)
 *   - 第 2 行: Y=208 (槽位 4..7: CPU4/CPU5/CPU6/CPU7)
 * - 每格信息:
 *   - 第 1 行 (Y): 角色标签 (1P/2P/CPU) + 名字 (KFont 绘制, 如 "1P くにお", "CPU りき");
 *   - 第 2 行 (Y+12):
 *     - 左侧: 16x14 紫色底框 (#7155A0) + 1px 边框 + 头像五官;
 *     - 右侧: 52x6 双色血条 (橙色底色 #DE6E21 + 淡紫色血量 #9E8CE6)。
 */
class BattleHud extends h2d.Object {

	static final BAR_W = 54;
	static final BAR_H = 6;

	var bgGraphics:h2d.Graphics;
	var hudRoot:h2d.Object;
	var fighters:Array<Fighter> = [];

	// 8 槽位 UI 引用
	var slotRoots:Array<h2d.Object> = [];
	var hpFills:Array<h2d.Bitmap> = [];
	var hpBgs:Array<h2d.Bitmap> = [];
	var faceIcons:Array<h2d.Bitmap> = [];

	var koTextObj:h2d.Object;
	var koTimer = 0;

	public function new(?parent:h2d.Object) {
		super(parent);

		// 1. 底部 320x64 纯黑底色 + 顶部 1px 白边框
		bgGraphics = new h2d.Graphics(this);
		bgGraphics.beginFill(0x000000, 1.0);
		bgGraphics.drawRect(0, 176, 320, 64);
		bgGraphics.endFill();

		bgGraphics.lineStyle(1, 0xFFFFFF, 1.0);
		bgGraphics.moveTo(0, 176);
		bgGraphics.lineTo(320, 176);

		hudRoot = new h2d.Object(this);
	}

	public function reset() {
		fighters = [];
		slotRoots = [];
		hpFills = [];
		hpBgs = [];
		faceIcons = [];
		hudRoot.removeChildren();
	}

	public function addFighter(f:Fighter, slot:Int) {
		if( slot >= 8 ) return;
		fighters.push(f);
		rebuild();
	}

	public function setFighters(list:Array<Fighter>) {
		fighters = list;
		rebuild();
	}

	function rebuild() {
		hudRoot.removeChildren();
		slotRoots = [];
		hpFills = [];
		hpBgs = [];
		faceIcons = [];

		var colWidth = 78;
		var startX = 6;

		for( i in 0...fighters.length ) {
			if( i >= 8 ) break;
			var f = fighters[i];
			var col = i % 4;
			var row = Std.int(i / 4);

			var slotX = startX + col * colWidth;
			var slotY = 180 + row * 28;

			var slotObj = new h2d.Object(hudRoot);
			slotRoots.push(slotObj);

			// 1. 标签 + 名字 (KFont 绘制: e.g. "1P くにお", "CPU りき")
			var tag = f.playerIdx >= 0 ? 'P' : 'CPU';
			KFont.drawText(slotObj, slotX, slotY, ' ');

			// 2. 头像框 (X=slotX, Y=slotY+12, 16x14 紫色底框 #7155A0 + 1px 纯黑描边)
			var boxG = new h2d.Graphics(slotObj);
			boxG.beginFill(0x7155A0, 1.0);
			boxG.drawRect(slotX, slotY + 12, 16, 14);
			boxG.endFill();
			boxG.lineStyle(1, 0x000000, 1.0);
			boxG.drawRect(slotX, slotY + 12, 16, 14);

			// 头像切片 (Face.bmp 取该角色的常规正面脸)
			var fid = f.charId < Assets.chars.length ? Assets.chars[f.charId].faceId : 0;
			if( Assets.faceBmp != null ) {
				var faceT = Bmp2Tile.get('face_hud_$fid', Assets.faceBmp, Assets.faceBmp.palette, 0);
				// 取该角色脸部第 0, 1 两格 16x8
				var iconT = faceT.sub(0, fid * 16, 16, 14);
				var iconBm = new h2d.Bitmap(iconT, slotObj);
				iconBm.x = slotX;
				iconBm.y = slotY + 12;
				faceIcons.push(iconBm);
			}

			// 3. HP 条 (X=slotX+18, Y=slotY+16, 54x6)
			// 橙色空血背景 (#DE6E21)
			var bgTile = h2d.Tile.fromColor(0xFFDE6E21, BAR_W, BAR_H);
			var bgBm = new h2d.Bitmap(bgTile, slotObj);
			bgBm.x = slotX + 18;
			bgBm.y = slotY + 16;
			hpBgs.push(bgBm);

			// 淡紫色当前血量 (#9E8CE6)
			var fillTile = h2d.Tile.fromColor(0xFF9E8CE6, BAR_W, BAR_H);
			var fillBm = new h2d.Bitmap(fillTile, slotObj);
			fillBm.x = slotX + 18;
			fillBm.y = slotY + 16;
			hpFills.push(fillBm);
		}
	}

	public function refresh(list:Array<Fighter>, ?screenXs:Array<Int>) {
		if( list.length != fighters.length ) {
			fighters = list;
			rebuild();
		}

		for( i in 0...fighters.length ) {
			if( i >= hpFills.length ) break;
			var f = fighters[i];
			var pct = f.maxHp > 0 ? f.hp / f.maxHp : 0.0;
			if( pct < 0 ) pct = 0;
			if( pct > 1 ) pct = 1;

			var curW = Std.int(BAR_W * pct);
			if( curW <= 0 ) {
				hpFills[i].visible = false;
			} else {
				hpFills[i].visible = true;
				hpFills[i].tile = h2d.Tile.fromColor(0xFF9E8CE6, curW, BAR_H);
			}
		}

		if( koTimer > 0 ) {
			koTimer--;
			if( koTimer <= 0 && koTextObj != null ) {
				koTextObj.remove();
				koTextObj = null;
			}
		}
	}

	public function showKo(name:String) {
		if( koTextObj != null ) koTextObj.remove();
		koTextObj = new h2d.Object(this);
		KFont.drawText(koTextObj, 120, 60, name + " KO!");
		koTimer = 120;
	}
}
