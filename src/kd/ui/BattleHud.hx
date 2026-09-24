package kd.ui;

import kd.fighter.Fighter;
import kd.gfx.Bmp2Tile;
import kd.res.Assets;

/**
 * BattleHud — 原版战斗底部 HUD (1:1 严格复刻 KD.exe sub_443E80, L38357-38622)。
 *
 * 每渲染帧全量重绘 (C 无状态); 槽位循环 i<8, L38407 = 槽位存在检查 (unknown_libname_7 0x426450)
 * 而非存活检查 — hp==0 / AID 78..80 角色的行仍完整绘制 (AID80 换无五官头像, 名次代替血条)。
 * mode==3 (生存) 只画槽 0 且底图换 System01_S (L38395-38403; System01_S.bmp 资源缺失, 退化 System01)。
 *
 * 坐标公式: xLeft = 79*(i%4)+8 (8/87/166/245), v28 = 28*(i/4)+182 (182/210)。
 * 绘制顺序 (L38411-38606): 标签 → 名字 → HP 条 → 库存数字 → 头像底框+五官 → 气条 → 状态文字。
 *
 * 素材 (sub_47C5F0 注册表):
 * - System01.bmp (320x64) @ (0,176): 底部窗框
 * - System02 (0,24) 8x8 ×11: 数字 1..8 (+0..+7) / 'Ｐ' (+8) / CPU 两块 (+9,+10)
 * - System02 (0,0)/(48,0)/(96,0) 48x8: HP 条白/橙/紫
 * - 底框条带 System02 (0,8,64,16) 按肤色组重映射调色板逐组注册 (sub_466A41 L51757-51800):
 *   普通 (+0,8) / 双截龙 (+16,8) / 坠穴 (+48,8); 美铃整块脸 (64,8,16,16) 只注册一份原调色板
 * - Face.bmp 每行 8px 一脸 16x8 (两个 8x8 cell), 不参与肤色重映射
 * - 气条 System02 (0,32) 48x8 ×2 (底/填充) + (96,32) 8x8 ×5 (标记+3..+6 等级字)
 *
 * HP 条逻辑 (L38469-38504, packed HP = u16 @ fighter+214, sub_474EB0):
 * - v25 = value/256 (库存, >0 时数字右对齐 x=xLeft+64-8*len, y=v28+10, sub_47B7ED ASCII 8x8);
 * - v26 = value%256: v26>=128 → 橙底全宽 + 紫条宽 48*(v26-128)/128 (v26==255 免橙底整宽紫);
 *   v26<128 → 底 (v25<=0 ? 白 : 紫) 全宽 + 橙条宽 48*v26/128。
 *
 * 头像三类 (L38505-38541 按优先级):
 *   bossType(+188)==1 美铃 → (64,8,16,16) 整块专用脸, 无五官;
 *   双截龙 (C: bodyType +195==4; remake 以 bossType 2/3 标记) → 底框 (16,8,16,16) + Face.bmp 行 23+(槽位&1) @ (xLeft, v28+9) 无 +1;
 *   消滅 (ActionID==80) → 底框 (48,8,16,16), 无五官 (优先级低于美铃/DD — 被击败的 boss/DD 保持原脸);
 *   普通 → 底框 (0,8,16,16) + Face.bmp 行 faceId @ (xLeft+1, v28+9)。
 * 头像整个战斗期间静态 (sub_420F74: +524 变身时钉死 +528 原脸), 无受击/低血换脸。
 *
 * 气条 (L38543-38564, 仅 DD 类 +188==2/3): 值 word +600 (0..300, Fighter.kiValue),
 *   底 (0,32,48,8) @ (xLeft+17, v28+18) + 填充宽 48*v/300 + 标记 (96,32,8,8) @ (xLeft+49, v28+14)
 *   + 等级字 (+3..+6)=(104..128,32) 按 v/100 选, @ (xLeft+57, v28+14)。
 */
class BattleHud extends h2d.Object {

	var bgFrame:h2d.Bitmap;
	var hudRoot:h2d.Object;
	var fighters:Array<Fighter> = [];

	/** C mode==3 (生存): 底图 System01_S + 仅画槽 0 (L38395-38403) */
	public var survivalMode:Bool = false;

	var hpFills:Array<h2d.Bitmap> = [];
	var hpBgs:Array<h2d.Bitmap> = [];
	var faceBases:Array<h2d.Bitmap> = [];
	var faceUppers:Array<h2d.Bitmap> = [];
	var slotObjs:Array<h2d.Object> = [];
	var baseTilesNormal:Array<h2d.Tile> = [];   // 各槽默认底框 (供坠穴态还原)

	// 库存数字 (v25>0 时血条右端内侧右对齐, L38497-38503) — 每槽独立对象
	var statOwners:Array<h2d.Object> = [];
	var stockTexts:Array<h2d.Object> = [];
	var stockShown:Array<Int> = [];

	// 名次显示 (L38448-38465): 标记非 0 且非生存 → 「N位」代替血条
	var rankTexts:Array<h2d.Object> = [];
	var rankShown:Array<Int> = [];

	// 气条 (DD, L38543-38564)
	var kiObjs:Array<h2d.Bitmap> = [];   // [base, fill, mark, lv] ×槽

	// 挑衅/回应气泡 (L38565-38574): 涂黑 (xLeft+16,v28+14)-(xLeft+64,v28+24) + 大字型 @ (xLeft+16,v28+16)
	var tauntBgs:Array<h2d.Graphics> = [];
	var tauntTexts:Array<h2d.Object> = [];
	var tauntIds:Array<Int> = [];

	static var TAUNT_PLAYER = ["", "あたまにのれ", "くみにこい", "やっぱやめ"];
	static var TAUNT_CPU = ["ＯＫ", "りょうかい", "ムリ", "ヤダ", "あわてんな", "わかってる"];

	// 生存统计块 (L38610-38619, C mode==3): 数字 %3d 变化时重画
	public var survivalCur:Int = 0;
	public var survivalBest:Int = 0;
	var survNumTexts:Array<h2d.Object> = [];
	var survNumShown:Array<Int> = [];

	/** 第四模式 (かちぬきかくとう): 底部绘制各槽积分 (L38434-38446) */
	public var knockoutMode:Bool = false;
	/** +2372 ShowPoint: 得点值 %2d 指示 (≤4 @(xLeft+48,v28+34) / >4 @(xLeft,v28+16), L38582-38605) */
	public var showPoint:Bool = false;
	/** +2504: >4 人时得分视图 — 战斗内 Select 键切换; 置位时得分顶替名次/血条块 (L38441) */
	public var scoreView:Bool = false;
	var scoreTexts:Array<h2d.Object> = [];
	var scoreShown:Array<Int> = [];
	var pointTexts:Array<h2d.Object> = [];
	var pointShown:Array<Int> = [];
	var pointBytes:Array<Int> = [];      // +16120 槽位: 最近得分增量低字节
	var pointTimers:Array<Int> = [];     // +16128 槽位: 60 帧显示计时

	public function new(?parent:h2d.Object) {
		super(parent);

		// 底框 (System01.bmp 320x64 @ (0,176); C mode==3 用 System01_S.bmp — 资源缺失退化)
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

	static function skinIdOf(f:Fighter):Int {
		var chars = Assets.chars;
		return f.charId >= 0 && f.charId < chars.length && chars[f.charId] != null ? chars[f.charId].skinId : 0;
	}

	public function rebuild() {
		hudRoot.removeChildren();
		hpFills = [];
		hpBgs = [];
		faceBases = [];
		faceUppers = [];
		slotObjs = [];
		baseTilesNormal = [];
		kiObjs = [];
		stockTexts = [];
		statOwners = [];
		stockShown = [];
		rankTexts = [];
		rankShown = [];
		tauntBgs = [];
		tauntTexts = [];
		tauntIds = [];
		survNumTexts = [];
		survNumShown = [];
		scoreTexts = [];
		scoreShown = [];

		var sys2 = Assets.system02;

		for( i in 0...fighters.length ) {
			if( i >= 8 ) break;
			if( survivalMode && i > 0 ) continue; // C mode==3 只画槽 0 (L38403)
			var f = fighters[i];
			var xLeft = 79 * (i % 4) + 8;
			var v28 = 28 * Std.int(i / 4) + 182;

			var slotObj = new h2d.Object(hudRoot);
			slotObjs.push(slotObj);

			var isMisuzu = f.bossType == 1;
			var isDD = f.bossType == 2 || f.bossType == 3;

			// 1. 标签 (L38411-38429): CPU 两块 (72,24)+(80,24) / 数字 (pNum*8,24) + 'Ｐ' (64,24)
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

			// 2. 名字 (xLeft+18, v28; C sub_47B91A 双字节字型)
			KFont.drawText(slotObj, xLeft + 18, v28, f.name);

			// 3. HP 条三层 (xLeft+17, v28+10, 48x8; 分支见 refresh)
			if( sys2 != null ) {
				var bgBm = new h2d.Bitmap(sys2.sub(48, 0, 48, 8), slotObj);
				bgBm.x = xLeft + 17;
				bgBm.y = v28 + 10;
				hpBgs.push(bgBm);

				var fillBm = new h2d.Bitmap(sys2.sub(96, 0, 48, 8), slotObj);
				fillBm.x = xLeft + 17;
				fillBm.y = v28 + 10;
				hpFills.push(fillBm);
			} else {
				var bgBm = new h2d.Bitmap(h2d.Tile.fromColor(0xFFDE6E21, 48, 8), slotObj);
				bgBm.x = xLeft + 17;
				bgBm.y = v28 + 10;
				hpBgs.push(bgBm);
				var fillBm = new h2d.Bitmap(h2d.Tile.fromColor(0xFF9E8CE6, 48, 8), slotObj);
				fillBm.x = xLeft + 17;
				fillBm.y = v28 + 10;
				hpFills.push(fillBm);
			}

			// C L38434-38503: 得分/库存先于头像和气条，动态重建文字也保持此层次。
			statOwners.push(new h2d.Object(slotObj));

			// 4. 头像底框 + 五官 (L38505-38541; 底框条带按肤色组重映射)
			var strip = Assets.system02SkinStrip(skinIdOf(f));
			if( sys2 != null && !isMisuzu ) {
				var baseBm = new h2d.Bitmap(strip.sub(isDD ? 16 : 0, 8, 16, 16), slotObj);
				baseBm.x = xLeft;
				baseBm.y = v28 + 8;
				faceBases.push(baseBm);
				baseTilesNormal.push(baseBm.tile);
			} else {
				if( sys2 != null && isMisuzu ) {
					// 美铃: 整块专用脸 (64,8,16,16) 原调色板, 无五官 (L38508-38512)
					var mzBm = new h2d.Bitmap(sys2.sub(64, 8, 16, 16), slotObj);
					mzBm.x = xLeft;
					mzBm.y = v28 + 8;
					faceBases.push(mzBm);
				} else {
					faceBases.push(null);
				}
				baseTilesNormal.push(null);
			}

			var fid = f.hudFaceId(); // sub_420F74: 变身中显示 +528 原脸
			if( isDD ) fid = 23 + (i & 1);
			if( Assets.faceBmp != null && !isMisuzu ) {
				var faceT = Bmp2Tile.get('face_hud_', Assets.faceBmp, Assets.faceBmp.palette, 0);
				var upperBm = new h2d.Bitmap(faceT.sub(0, fid * 8, 16, 8), slotObj);
				upperBm.x = isDD ? xLeft : xLeft + 1;
				upperBm.y = v28 + 9;
				faceUppers.push(upperBm);
			} else {
				faceUppers.push(null);
			}

			// 5. 气条 (L38543-38564, 仅 DD 类): 底/填充 @ (xLeft+17, v28+18), 标记/等级字 @ v28+14
			if( sys2 != null && isDD ) {
				var kiBase = new h2d.Bitmap(sys2.sub(0, 32, 48, 8), slotObj);
				kiBase.x = xLeft + 17;
				kiBase.y = v28 + 18;
				var kiFill = new h2d.Bitmap(sys2.sub(48, 32, 48, 8), slotObj);
				kiFill.x = xLeft + 17;
				kiFill.y = v28 + 18;
				var kiMark = new h2d.Bitmap(sys2.sub(96, 32, 8, 8), slotObj);
				kiMark.x = xLeft + 49;
				kiMark.y = v28 + 14;
				var kiLv = new h2d.Bitmap(sys2.sub(104, 32, 8, 8), slotObj);
				kiLv.x = xLeft + 57;
				kiLv.y = v28 + 14;
				kiObjs.push(kiBase);
				kiObjs.push(kiFill);
				kiObjs.push(kiMark);
				kiObjs.push(kiLv);
			} else {
				for( k in 0...4 ) kiObjs.push(null);
			}

			// 6. 挑衅/回应气泡底板 (C 槽内最后绘制; 文本见 refresh)
			var tb = new h2d.Graphics(slotObj);
			tb.beginFill(0x000000, 0.5); // sub_49EF70 uses 64 alpha levels: 0x20 / 64.
			tb.drawRect(xLeft + 16, v28 + 14, 48, 10);
			tb.endFill();
			tb.visible = false;
			tauntBgs.push(tb);
			tauntTexts.push(null);
			tauntIds.push(0);
		}

		// 生存统计块标签 (C mode==3 尾部 L38610-38619)
		if( survivalMode ) {
			KFont.drawText(hudRoot, 105, 190, "ただいまのきろく");
			KFont.drawText(hudRoot, 209, 190, "人");
			KFont.drawText(hudRoot, 105, 206, "さいこうきろく");
			KFont.drawText(hudRoot, 209, 206, "人");
		}

	}

	public function refresh(list:Array<Fighter>, ?screenXs:Array<Int>) {
		if( list.length != fighters.length ) {
			fighters = list;
			rebuild();
		}

		var sys2 = Assets.system02;
		var slotIdx = 0; // 实际建了对象的槽位下标 (生存模式下只有槽 0)

		for( i in 0...fighters.length ) {
			if( i >= 8 ) break;
			if( survivalMode && i > 0 ) continue;
			if( slotIdx >= hpFills.length ) break;
			var f = fighters[i];

			// 名次显示 (L38448-38465): 标记非 0 且非生存 → 「N位」代替血条; 该分支不画血条与库存数字
			// (C else-if 链)。>4 人 mode4 且 scoreView(+2504) 时得分顶替本行 → 名次/血条都不画。
			var many = knockoutMode && fighters.length > 4;
			var scoreBar = many && scoreView;
			var showRank = !survivalMode && !scoreBar && f.rankMarker > 0;
			var xLeft = 79 * (i % 4) + 8;
			var v28 = 28 * Std.int(i / 4) + 182;
			while( rankTexts.length <= slotIdx ) { rankTexts.push(null); rankShown.push(-9999999); }
			if( showRank ) {
				var rankKey = f.rankMarker * 1000000 + (f.score & 0xFFFFF);
				if( rankTexts[slotIdx] == null || rankShown[slotIdx] != rankKey ) {
					if( rankTexts[slotIdx] != null ) rankTexts[slotIdx].remove();
					var robj = new h2d.Object(hudRoot);
					if( many ) {
						// >4 名次分支 (L38455-38461): %d@xLeft+20 + 位@+28 + %3d@+40 + 点@+64 (y=v28+12)
						KFont.drawHalf(robj, xLeft + 20, v28 + 12, Std.string(f.rankMarker));
						KFont.drawText(robj, xLeft + 28, v28 + 12, "位");
						KFont.drawHalf(robj, xLeft + 40, v28 + 12, StringTools.lpad(Std.string(f.score), " ", 3));
						KFont.drawText(robj, xLeft + 64, v28 + 12, "点");
					} else {
						// ≤4 (L38461-38464): %d@xLeft+30 + 位@+38
						KFont.drawHalf(robj, xLeft + 30, v28 + 12, Std.string(f.rankMarker));
						KFont.drawText(robj, xLeft + 38, v28 + 12, "位");
					}
					rankTexts[slotIdx] = robj;
					rankShown[slotIdx] = rankKey;
				}
				rankTexts[slotIdx].visible = true;
			} else if( rankTexts[slotIdx] != null ) {
				rankTexts[slotIdx].visible = false;
			}

			// HP 条三分支 (L38469-38496; 名次分支/scoreView 时整块不画):
			//   v26>=128: 橙底全宽 (v26==255 免) + 紫条宽 48*(v26-128)/128;
			//   v26<128: 底 = v25<=0?白:紫 全宽 + 橙条宽 48*v26/128
			var value = f.packedHp();
			var v25 = value >> 8;
			var v26 = value & 0xFF;
			if( showRank || scoreBar ) {
				hpBgs[slotIdx].visible = false;
				hpFills[slotIdx].visible = false;
			} else if( sys2 != null ) {
				hpBgs[slotIdx].visible = true;
				if( v26 >= 128 ) {
					if( v26 < 255 ) hpBgs[slotIdx].tile = sys2.sub(48, 0, 48, 8);
					var w = v26 == 255 ? 48 : Std.int(48 * (v26 - 128) / 128);
					hpFills[slotIdx].visible = true;
					hpFills[slotIdx].tile = sys2.sub(96, 0, w, 8);
				} else {
					hpBgs[slotIdx].tile = sys2.sub(v25 <= 0 ? 0 : 96, 0, 48, 8);
					var w = Std.int(48 * v26 / 128);
					if( w <= 0 ) {
						hpFills[slotIdx].visible = false;
					} else {
						hpFills[slotIdx].visible = true;
						hpFills[slotIdx].tile = sys2.sub(48, 0, w, 8);
					}
				}
			} else {
				hpBgs[slotIdx].visible = true;
				var curW = Std.int(48 * (v26 / 255.0));
				if( curW <= 0 ) {
					hpFills[slotIdx].visible = false;
				} else {
					hpFills[slotIdx].visible = true;
					hpFills[slotIdx].tile = h2d.Tile.fromColor(0xFF9E8CE6, curW, 8);
				}
			}

			// 库存数字 (L38497-38503)：名次/得分视图不画，半宽右对齐。
			while( stockTexts.length <= slotIdx ) { stockTexts.push(null); stockShown.push(-1); }
			if( v25 > 0 && !showRank && !scoreBar ) {
				var s = Std.string(v25);
				if( stockTexts[slotIdx] == null || stockShown[slotIdx] != v25 ) {
					if( stockTexts[slotIdx] != null ) stockTexts[slotIdx].remove();
					stockTexts[slotIdx] = KFont.drawHalf(statOwners[slotIdx], 0, 0, s);
					stockShown[slotIdx] = v25;
				}
				var xLeft = 79 * (i % 4) + 8;
				var v28 = 28 * Std.int(i / 4) + 182;
				stockTexts[slotIdx].x = xLeft + 64 - 8 * s.length;
				stockTexts[slotIdx].y = v28 + 10;
				stockTexts[slotIdx].visible = true;
			} else if( stockTexts[slotIdx] != null ) {
				stockTexts[slotIdx].visible = false;
			}

			// 头像 (L38505-38541 优先级 美铃 > DD > 消滅 > 普通): 行永不隐藏 (L38407 = 槽位存在检查);
			// AID==80 换 (48,8) 无五官底框, DD/美铃优先级更高保持原脸; 78/79 死亡受身仍普通脸
			if( sys2 != null && faceBases[slotIdx] != null && f.bossType != 1 ) {
				var strip = Assets.system02SkinStrip(skinIdOf(f));
				if( f.actionId == 80 && f.bossType != 2 && f.bossType != 3 ) {
					faceBases[slotIdx].tile = strip.sub(48, 8, 16, 16);
					if( faceUppers[slotIdx] != null ) faceUppers[slotIdx].visible = false;
				} else {
					if( baseTilesNormal[slotIdx] != null ) faceBases[slotIdx].tile = baseTilesNormal[slotIdx];
					if( faceUppers[slotIdx] != null ) faceUppers[slotIdx].visible = true;
				}
			}

			// 气条 (L38543-38564): 填充宽 48*v/300, 等级字 (+3..+6) 按 v/100
			var kiBase = kiObjs[slotIdx * 4];
			if( kiBase != null ) {
				var showKi = f.rankMarker == 0;
				kiBase.visible = showKi;
				kiObjs[slotIdx * 4 + 2].visible = showKi;
				kiObjs[slotIdx * 4 + 3].visible = showKi;
				var ki = f.kiValue;
				if( ki < 0 ) ki = 0;
				if( ki > 300 ) ki = 300;
				var w = Std.int(48 * ki / 300);
				var kiFill = kiObjs[slotIdx * 4 + 1];
				if( !showKi || w <= 0 ) {
					kiFill.visible = false;
				} else {
					kiFill.visible = true;
					kiFill.tile = sys2.sub(48, 32, w, 8);
				}
				var lv = Std.int(ki / 100);
				if( lv > 3 ) lv = 3;
				kiObjs[slotIdx * 4 + 3].tile = sys2.sub(104 + lv * 8, 32, 8, 8);
			}

			// 挑衅/回应气泡 (L38565-38574): id 非 0 且计时中 → 涂黑底板 + 台词
			var tb = tauntBgs[slotIdx];
			if( tb != null ) {
				var tid = f.tauntTimer > 0 ? f.tauntId : 0;
				if( tid != 0 ) {
					if( tauntIds[slotIdx] != tid ) {
						if( tauntTexts[slotIdx] != null ) tauntTexts[slotIdx].remove();
						var s = tid < 128 ? TAUNT_PLAYER[tid] : TAUNT_CPU[tid - 128];
						tauntTexts[slotIdx] = KFont.drawText(hudRoot, 79 * (i % 4) + 24, 28 * Std.int(i / 4) + 198, s);
						tauntIds[slotIdx] = tid;
					}
					if( tauntTexts[slotIdx] != null ) tauntTexts[slotIdx].visible = true;
					tb.visible = true;
				} else {
					if( tauntTexts[slotIdx] != null ) tauntTexts[slotIdx].visible = false;
					tb.visible = false;
					tauntIds[slotIdx] = 0;
				}
			}

			// 第四模式得分 (C mode==4, sub_443E80 L38434-38465):
			//   ≤4: %3d@(xLeft+14,v28+34)+点@+38 — 独立恒显, 不挤占名次/血条;
			//   >4: scoreView(+2504) 时 %3d@(xLeft+33,v28+14)+点@+57 顶替名次/血条; 否则得分随名次分支。
			while( scoreTexts.length <= slotIdx ) { scoreTexts.push(null); scoreShown.push(-9999); }
			if( knockoutMode && (!many || scoreView) ) {
				var sc = f.score;
				if( scoreTexts[slotIdx] == null || scoreShown[slotIdx] != sc ) {
					if( scoreTexts[slotIdx] != null ) scoreTexts[slotIdx].remove();
					var sobj = new h2d.Object(statOwners[slotIdx]);
					var scStr = StringTools.lpad(Std.string(sc), " ", 3);
					if( !many ) {
						KFont.drawHalf(sobj, xLeft + 14, v28 + 34, scStr);
						KFont.drawText(sobj, xLeft + 38, v28 + 34, "点");
					} else {
						KFont.drawHalf(sobj, xLeft + 33, v28 + 14, scStr);
						KFont.drawText(sobj, xLeft + 57, v28 + 14, "点");
					}
					scoreTexts[slotIdx] = sobj;
					scoreShown[slotIdx] = sc;
				}
				scoreTexts[slotIdx].visible = true;
			} else if( scoreTexts[slotIdx] != null ) {
				scoreTexts[slotIdx].visible = false;
			}

			// ShowPoint (+2372, L38578-38605): +588 本tick得分增量非 0 → 存低字节(+16120)并复位 60 帧计时(+16128),
			//   计时内每帧 %2d 显示该增量 (≤4 @xLeft+48,v28+34 / >4 @xLeft,v28+16, 先清底 16×10 rect);
			//   变动 tick 且 !+2504 && +2372 → Cursour 音 (dword_4B99FC[0]=Sound\Cursour.wav L61495)。
			while( pointTexts.length <= slotIdx ) { pointTexts.push(null); pointShown.push(-9999); pointBytes.push(0); pointTimers.push(0); }
			if( knockoutMode ) {
				if( f.scoreDelta != 0 ) {
					var db = f.scoreDelta & 0xFF;
					if( db > 127 ) db -= 256;
					pointBytes[slotIdx] = db;
					pointTimers[slotIdx] = 60;
					if( showPoint && !scoreView ) kd.res.SoundBank.playSe("Cursour");
				}
				if( pointTimers[slotIdx] > 0 ) {
					pointTimers[slotIdx]--;
					var pb = pointBytes[slotIdx];
					if( showPoint ) {
						if( pointTexts[slotIdx] == null || pointShown[slotIdx] != pb ) {
							if( pointTexts[slotIdx] != null ) pointTexts[slotIdx].remove();
							var pobj = new h2d.Object(hudRoot);
							if( many ) {
								// >4: sub_49EF70 alpha 0x20 / 64 = 50% black, then text.
								var dim = new h2d.Bitmap(h2d.Tile.fromColor(0x000000, 16, 10, 0.5), pobj);
								dim.x = xLeft; dim.y = v28 + 14;
								KFont.drawHalf(pobj, xLeft, v28 + 16, StringTools.lpad(Std.string(pb), " ", 2));
							} else {
								KFont.drawHalf(pobj, xLeft + 48, v28 + 34, StringTools.lpad(Std.string(pb), " ", 2));
							}
							pointTexts[slotIdx] = pobj;
							pointShown[slotIdx] = pb;
						}
						pointTexts[slotIdx].visible = true;
					} else if( pointTexts[slotIdx] != null ) {
						pointTexts[slotIdx].visible = false;
					}
				} else if( pointTexts[slotIdx] != null ) {
					pointTexts[slotIdx].visible = false;
				}
			}

			slotIdx++;
		}

		// 生存统计数字 (L38610-38619): ただいまのきろく N 人 / さいこうきろく M 人
		if( survivalMode ) {
			setSurvNum(0, survivalCur, 190);
			setSurvNum(1, survivalBest, 206);
		}
	}

	function setSurvNum(k:Int, v:Int, y:Int) {
		while( survNumTexts.length <= k ) { survNumTexts.push(null); survNumShown.push(-1); }
		if( survNumShown[k] != v ) {
			if( survNumTexts[k] != null ) survNumTexts[k].remove();
			// C "%3d" 左对齐 @185: 1-2 位时数字右缘同样落在 201..209
			survNumTexts[k] = KFont.drawHalf(hudRoot, 185, y, KFont.half3(v));
			survNumShown[k] = v;
		}
	}
}
