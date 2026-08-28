package kd.ui;

import kd.fighter.Fighter;
import kd.gfx.Bmp2Tile;
import kd.res.Assets;

/**
 * BattleHud — 原版战斗底部 HUD (1:1 严格复刻 KD.exe sub_443E80)。
 *
 * 核心素材映射 (sub_47C5F0 / sub_443E80):
 * - System01.bmp (320x64): 底部完整窗框 (x=0, y=176)
 * - System02.bmp (144x40):
 *   - (0, 0, 48, 8): 白色底层 HP 条 (低于 50% 时的底色 / 空血底)
 *   - (48, 0, 48, 8): 橙色中层 HP 条 (高于 50% 时的底色 / 低于 50% 时的当前血量)
 *   - (96, 0, 48, 8): 紫色顶层 HP 条 (高于 50% 时的当前血量)
 *   - 头像底框 (16x16, y=8..23, L38505-38541 三类按优先级):
 *     - bossType==1 美铃: (64, 8, 16, 16) 整块专用脸, 不叠 Face.bmp
 *     - bossType 2/3 双截龙: (16, 8, 16, 16) 底框 + Face.bmp 23+(槽&1) 行 (DD 专用脸)
 *     - 普通角色: (0, 8, 16, 16) 底框 + Face.bmp faceId 行
 *     - (48, 8, 16, 16): 坠穴态 (ActionID==80, 无五官)
 *   - 标签 (y=24..31):
 *     - (0..56, 24, 8, 8): 数字 1..8
 *     - (64, 24, 8, 8): 'P'
 *     - (72, 24)+(80, 24) 各 8x8: 'CPU' 两块共 16px
 *
 * 头像拼接机制:
 * - Face.bmp 每帧为 16x8 (包含眉毛/眼睛/发际);
 * - 底座由 System02.bmp (16x16) 提供紫色底框与下半部的嘴唇/下巴/衣领;
 * - sub_443E80 规定: Face.bmp 叠加在 (xLeft + 1, v28 + 9), 完美居中并与嘴巴无缝对齐!
 * - 头像整个战斗期间静态 (sub_420F74 变身时钉死原脸), 无受击/低血量换脸。
 *
 * 血条逻辑 (sub_443E80 L38469-38504, packed HP = sub_474EB0 u16 @ fighter+214):
 * - v25 = value/256 (库存, >0 时血条右侧 (xLeft+64, v28+10) 右对齐显示数字);
 * - v26 = value%256 (当前血量 0..255 标度, sub_41D61F 初始 = min(255, maxHp));
 * - v26 >= 128: 先铺橙色条 (+2, 全宽), 再叠紫色条 (+3, 宽 48*(v26-128)/128);
 *   v26 == 255 时只画全宽紫色 (48x8);
 * - v26 < 128: 底为 v25<=0 ? 白色 (+1) : 紫色 (+3), 全宽; 再叠橙色 (+2, 宽 48*v26/128)。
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
	var faceBases:Array<h2d.Bitmap> = [];
	var faceUppers:Array<h2d.Bitmap> = [];
	var slotObjs:Array<h2d.Object> = [];
	var baseTilesNormal:Array<h2d.Tile> = [];   // 各槽默认底框 (供坠穴态还原)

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
		faceBases = [];
		faceUppers = [];
		slotObjs = [];
		baseTilesNormal = [];

		var sys2 = Assets.system02;

		for( i in 0...fighters.length ) {
			if( i >= 8 ) break;
			var f = fighters[i];
			var xLeft = 79 * (i % 4) + 8;
			var v28 = 28 * Std.int(i / 4) + 182;

			var slotObj = new h2d.Object(hudRoot);
			slotObjs.push(slotObj);

			// 1. 玩家/CPU 标签: 真人 = 数字1..8+'Ｐ', CPU = 两块 (72,24)+(80,24) 共 16px (L38411-38427)
			var isCpu = f.brain != null || f.playerIdx < 0;
			if( sys2 != null ) {
				if( isCpu ) {
					var cpuBm = new h2d.Bitmap(sys2.sub(72, 24, 8, 8), slotObj);
					cpuBm.x = xLeft;
					cpuBm.y = v28;
					var cpuBm2 = new h2d.Bitmap(sys2.sub(80, 24, 8, 8), slotObj);
					cpuBm2.x = xLeft + 8;
					cpuBm2.y = v28;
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
				var tag = isCpu ? 'CPU' : 'P';
				KFont.drawText(slotObj, xLeft, v28, tag);
			}

			// 2. 角色名字 (KFont 绘制于 xLeft + 18, v28)
			KFont.drawText(slotObj, xLeft + 18, v28, f.name);

			// 3. 头像底框 (L38505-38541 三类, 按优先级):
			//    bossType==1 美铃 → 整块 (64,8,16,16) 无五官;
			//    bossType 2/3 双截龙 → (16,8,16,16) + Face.bmp 23+(槽&1) 行;
			//    普通角色 → (0,8,16,16) + Face.bmp faceId 行
			var baseTile:h2d.Tile = null;
			var isMisuzu = f.bossType == 1;
			var isDD = f.bossType == 2 || f.bossType == 3;
			if( sys2 != null && !isMisuzu ) {
				baseTile = sys2.sub(isDD ? 16 : 0, 8, 16, 16);
			}

			if( sys2 != null && baseTile != null ) {
				var baseBm = new h2d.Bitmap(baseTile, slotObj);
				baseBm.x = xLeft;
				baseBm.y = v28 + 8;
				faceBases.push(baseBm);
				baseTilesNormal.push(baseTile);
			} else {
				faceBases.push(null);
				baseTilesNormal.push(null);
			}

			// 4. 头像五官 (Face.bmp 16x8): 普通 @(xLeft+1, v28+9) 行=faceId;
			//    DD @ (xLeft, v28+9) 行 = 23+(槽位&1); 美铃无五官
			var fid = f.charId < Assets.chars.length ? Assets.chars[f.charId].faceId : 0;
			if( isDD ) fid = 23 + (i & 1);
			if( Assets.faceBmp != null && !isMisuzu ) {
				var faceT = Bmp2Tile.get('face_hud_', Assets.faceBmp, Assets.faceBmp.palette, 0);
				var iconT = faceT.sub(0, fid * 8, 16, 8);
				var upperBm = new h2d.Bitmap(iconT, slotObj);
				upperBm.x = isDD ? xLeft : xLeft + 1;
				upperBm.y = v28 + 9;
				faceUppers.push(upperBm);
			} else {
				faceUppers.push(null);
			}

			// 5. 三层 HP 条 (xLeft + 17, v28 + 10, 48x8)
			if( sys2 != null ) {
				// 底层条 (Orange / White)
				var bgBm = new h2d.Bitmap(sys2.sub(48, 0, 48, 8), slotObj);
				bgBm.x = xLeft + 17;
				bgBm.y = v28 + 10;
				hpBgs.push(bgBm);

				// 顶层条 (Purple / Orange)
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

			// sub_443E80 packed HP 分支 (严格复刻):
			//   v25 = value/256 (库存), v26 = value%256 (当前血量 0..255)
			//   v26 >= 128: 橙色底 (+2, 全宽) + 紫色顶条 (+3, 48*(v26-128)/128); v26==255 时全宽紫色
			//   v26 <  128: v25<=0 ? 白色底 (+1) : 紫色底 (+3), 全宽 + 橙色条 (+2, 48*v26/128)
			//   v25 > 0: 血条右侧 (xLeft+64, v28+10 右对齐) 显示库存数字
			var value = f.packedHp();
			var v25 = value >> 8;
			var v26 = value & 0xFF;
			if( sys2 != null ) {
				if( v26 >= 128 ) {
					if( v26 < 255 ) hpBgs[i].tile = sys2.sub(48, 0, 48, 8);
					var w = v26 == 255 ? 48 : Std.int(48 * (v26 - 128) / 128);
					hpFills[i].visible = true;
					hpFills[i].tile = sys2.sub(96, 0, w, 8);
				} else {
					hpBgs[i].tile = sys2.sub(v25 <= 0 ? 0 : 96, 0, 48, 8);
					var w = Std.int(48 * v26 / 128);
					if( w <= 0 ) {
						hpFills[i].visible = false;
					} else {
						hpFills[i].visible = true;
						hpFills[i].tile = sys2.sub(48, 0, w, 8);
					}
				}
			} else {
				var pct = v26 / 255.0;
				var curW = Std.int(48 * pct);
				if( curW <= 0 ) {
					hpFills[i].visible = false;
				} else {
					hpFills[i].visible = true;
					hpFills[i].tile = h2d.Tile.fromColor(0xFF9E8CE6, curW, 8);
				}
			}

			// 头像状态 (L38505-38541 严格对齐): 原版无"受击/濒死换脸" —
			// 唯二动态: 坠穴 (ActionID==80) 底框换 (48,8) 且无五官; KO → 整槽消失 (L38409)
			if( i < faceBases.length && sys2 != null && faceBases[i] != null ) {
				var isPit = f.actionId == 80;
				if( isPit ) {
					faceBases[i].tile = sys2.sub(48, 8, 16, 16);
					if( i < faceUppers.length && faceUppers[i] != null ) faceUppers[i].visible = false;
				} else {
					if( baseTilesNormal[i] != null ) faceBases[i].tile = baseTilesNormal[i];
					if( i < faceUppers.length && faceUppers[i] != null && f.bossType != 1 ) faceUppers[i].visible = !f.dead;
				}
			}
			// KO: 整槽隐藏 (存活检查 unknown_libname_7 L38409)
			if( i < slotObjs.length ) slotObjs[i].visible = !f.dead;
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
