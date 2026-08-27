package kd.ui;

import kd.fighter.Fighter;
import kd.gfx.Bmp2Tile;
import kd.res.Assets;

/**
 * BattleHud — 原版战斗底部 HUD (严格复刻 KD.exe sub_443E80)。
 *
 * 核心素材映射 (sub_47C5F0 / sub_443E80):
 * - System01.bmp (320x64): 底部完整窗框 (x=0, y=176)
 * - System02.bmp (144x40):
 *   - (0, 0, 48, 8): 白/绿 HP 条
 *   - (48, 0, 48, 8): 橙色底色 HP 条 (空血/背景)
 *   - (96, 0, 48, 8): 紫色当前 HP 条
 *   - (0, 8, 16, 16): 脸部紫色底框
 *   - (48, 8, 16, 16): 正常表情
 *   - (64, 8, 16, 16): 受击表情
 *   - (80, 8, 16, 16): KO/濒死表情
 *   - (0..56, 24, 8, 8): 数字 1..8
 *   - (64, 24, 8, 8): 'P'
 *   - (72, 24, 24, 8): 'CPU' (24x8)
 *
 * 坐标公式 (sub_443E80):
 * - 槽位 i (0..7):
 *   - xLeft = 79 * (i % 4) + 8  (8, 87, 166, 245)
 *   - v28   = 28 * (i / 4) + 182 (182, 210)
 */
class BattleHud extends h2d.Object {

	var bgFrame:h2d.Bitmap;
	var hudRoot:h2d.Object;
	var fighters:Array<Fighter> = [];

	var hpFills:Array<h2d.Bitmap> = [];
	var hpBgs:Array<h2d.Bitmap> = [];
	var faceIcons:Array<h2d.Bitmap> = [];

	var koTextObj:h2d.Object;
	var koTimer = 0;

	public function new(?parent:h2d.Object) {
		super(parent);

		// 1. 底框 (System01.bmp, 320x64 @ Y=176)
		var sys1 = Assets.system01;
		if( sys1 != null ) {
			bgFrame = new h2d.Bitmap(sys1, this);
			bgFrame.x = 0;
			bgFrame.y = 176;
		} else {
			var g = new h2d.Graphics(this);
			g.beginFill(0x000000, 1.0);
			g.drawRect(0, 176, 320, 64);
			g.endFill();
			g.lineStyle(1, 0xFFFFFF, 1.0);
			g.moveTo(0, 176);
			g.lineTo(320, 176);
		}

		hudRoot = new h2d.Object(this);
	}

	public function setFighters(list:Array<Fighter>) {
		fighters = list;
		rebuild();
	}

	public function rebuild() {
		hudRoot.removeChildren();
		hpFills = [];
		hpBgs = [];
		faceIcons = [];

		var sys2 = Assets.system02;

		for( i in 0...fighters.length ) {
			if( i >= 8 ) break;
			var f = fighters[i];
			var xLeft = 79 * (i % 4) + 8;
			var v28 = 28 * Std.int(i / 4) + 182;

			var slotObj = new h2d.Object(hudRoot);

			// 1. 玩家标签 (1P..8P / CPU) - 使用 System02 图块
			if( sys2 != null ) {
				if( f.playerIdx < 0 ) {
					// CPU (72, 24, 24, 8)
					var cpuBm = new h2d.Bitmap(sys2.sub(72, 24, 24, 8), slotObj);
					cpuBm.x = xLeft;
					cpuBm.y = v28;
				} else {
					var pNum = f.playerIdx % 8;
					var numBm = new h2d.Bitmap(sys2.sub(pNum * 8, 24, 8, 8), slotObj);
					numBm.x = xLeft;
					numBm.y = v28;
					var pBm = new h2d.Bitmap(sys2.sub(64, 24, 8, 8), slotObj);
					pBm.x = xLeft + 8;
					pBm.y = v28;
				}
			} else {
				var tag = f.playerIdx >= 0 ? 'P' : 'CPU';
				KFont.drawText(slotObj, xLeft, v28, tag);
			}

			// 2. 角色名字 (KFont 绘制于 xLeft + 18, v28)
			KFont.drawText(slotObj, xLeft + 18, v28, f.name);

			// 3. 脸部底框 (System02 (0, 8, 16, 16) @ xLeft, v28 + 8)
			if( sys2 != null ) {
				var boxBm = new h2d.Bitmap(sys2.sub(0, 8, 16, 16), slotObj);
				boxBm.x = xLeft;
				boxBm.y = v28 + 8;
			}

			// 4. 头像五官 (Face.bmp 16x14 @ xLeft + 1, v28 + 9)
			var fid = f.charId < Assets.chars.length ? Assets.chars[f.charId].faceId : 0;
			if( Assets.faceBmp != null ) {
				var faceT = Bmp2Tile.get('face_hud_', Assets.faceBmp, Assets.faceBmp.palette, 0);
				var iconT = faceT.sub(0, fid * 16, 16, 14);
				var iconBm = new h2d.Bitmap(iconT, slotObj);
				iconBm.x = xLeft + 1;
				iconBm.y = v28 + 9;
				faceIcons.push(iconBm);
			} else if( sys2 != null ) {
				var iconBm = new h2d.Bitmap(sys2.sub(48, 8, 16, 16), slotObj);
				iconBm.x = xLeft;
				iconBm.y = v28 + 8;
				faceIcons.push(iconBm);
			}

			// 5. HP 条 (xLeft + 17, v28 + 10, 48x8)
			if( sys2 != null ) {
				// 橙色底色 (48, 0, 48, 8)
				var bgBm = new h2d.Bitmap(sys2.sub(48, 0, 48, 8), slotObj);
				bgBm.x = xLeft + 17;
				bgBm.y = v28 + 10;
				hpBgs.push(bgBm);

				// 紫色当前血量 (96, 0, 48, 8)
				var fillBm = new h2d.Bitmap(sys2.sub(96, 0, 48, 8), slotObj);
				fillBm.x = xLeft + 17;
				fillBm.y = v28 + 10;
				hpFills.push(fillBm);
			} else {
				var bgTile = h2d.Tile.fromColor(0xFFDE6E21, 48, 8);
				var bgBm = new h2d.Bitmap(bgTile, slotObj);
				bgBm.x = xLeft + 17;
				bgBm.y = v28 + 10;
				hpBgs.push(bgBm);

				var fillTile = h2d.Tile.fromColor(0xFF9E8CE6, 48, 8);
				var fillBm = new h2d.Bitmap(fillTile, slotObj);
				fillBm.x = xLeft + 17;
				fillBm.y = v28 + 10;
				hpFills.push(fillBm);
			}
		}
	}

	public function refresh(list:Array<Fighter>, ?screenXs:Array<Int>) {
		if( list.length != fighters.length ) {
			fighters = list;
			rebuild();
		}

		var sys2 = Assets.system02;

		for( i in 0...fighters.length ) {
			if( i >= hpFills.length ) break;
			var f = fighters[i];
			var pct = f.maxHp > 0 ? f.hp / f.maxHp : 0.0;
			if( pct < 0 ) pct = 0;
			if( pct > 1 ) pct = 1;

			var curW = Std.int(48 * pct);
			if( curW <= 0 ) {
				hpFills[i].visible = false;
			} else {
				hpFills[i].visible = true;
				if( sys2 != null ) {
					hpFills[i].tile = sys2.sub(96, 0, curW, 8);
				} else {
					hpFills[i].tile = h2d.Tile.fromColor(0xFF9E8CE6, curW, 8);
				}
			}

			// 受击/濒死状态切换表情
			if( i < faceIcons.length && sys2 != null ) {
				if( f.dead ) {
					faceIcons[i].tile = sys2.sub(80, 8, 16, 16);
					faceIcons[i].x = 79 * (i % 4) + 8;
					faceIcons[i].y = 28 * Std.int(i / 4) + 182 + 8;
				} else if( f.actionId >= 12 && f.actionId <= 16 ) {
					faceIcons[i].tile = sys2.sub(64, 8, 16, 16);
					faceIcons[i].x = 79 * (i % 4) + 8;
					faceIcons[i].y = 28 * Std.int(i / 4) + 182 + 8;
				}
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
