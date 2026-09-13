package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Palette;
import kd.res.Assets;
import kd.core.Config;
import kd.core.KnockoutData;

/**
 * 状态 22：かちぬきかくとう 四象限组队与选人界面 (sub_46881A / sub_46B8AE)。
 * 严格复刻原版 2×2 网格布局（图 4）：
 * - 4 个象限对应 Team 1（左上）、Team 2（左下）、Team 3（右上）、Team 4（右下）；
 * - 每队顶栏包含 6 个队员槽方块（高亮当前队员）与右侧就绪状态方块；
 * - 未编辑队伍居中显示「チームエディットしますか？ する / しない」；
 * - 编辑队伍展示全身像素立绘、姓名、流派及 10 项能力面板。
 */
class KnockoutTeamSelectState extends h2d.Object {

	static final FIGHT_TYPES = ["かくとうか", "マーシャルアーツ", "カンフー", "じゅうどうか", "タイガーマスク"];

	public static final CHEER_GIRLS:Array<{ name:String, faceId:Int, help:Array<String> }> = [
		{ name: "ももぞの", faceId: 0, help: ["てわざ　あしわざ　なげわざ", "ぶき　ぶきなげ　それぞれ＋５"] },
		{ name: "まみ",     faceId: 1, help: ["てわざ＋１０　りばーす＋１０"] },
		{ name: "あいはら", faceId: 2, help: ["あしわざ＋１０　すばやさ＋１０"] },
		{ name: "きりしま", faceId: 3, help: ["なげわざ＋１０　ぼうぎょ＋１０"] },
		{ name: "はせべ",   faceId: 4, help: ["すべての　のうりょくち＋１０", "しかし　しあいごに　えられる", "とくてんが　へる"] },
	];

	var game:kd.core.Game;
	var built = false;
	var dyn:h2d.Object;
	var advancing = false;

	// 4 队状态: 0 = 提示 "チームエディットしますか？", 1 = 选队员(0..5)/啦啦队(6), 2 = 选队服颜色, 3 = 就绪 (Ready), 4 = 预设队伍切换
	var teamState:Array<Int> = [0, 0, 0, 0];
	var promptSel:Array<Int> = [0, 0, 0, 0];   // 0 = する, 1 = しない
	var memberSlot:Array<Int> = [0, 0, 0, 0];  // 当前编辑/浏览槽 (0..5 队员, 6 啦啦队, 7 概览)
	var presetIdx:Array<Int> = [0, 0, 0, 0];   // 预设队伍索引 (0..8)
	var fromPreset:Array<Bool> = [false, false, false, false]; // 是否来自预设队伍
	var editCharId:Array<Int> = [0, 0, 0, 0];  // 当前编辑槽预览的角色 ID
	var editType:Array<Int> = [0, 0, 0, 0];    // 当前编辑槽预览的职业流派 (0..4)
	var editCheerId:Array<Int> = [0, 0, 0, 0]; // 当前队伍预览的啦啦队 ID (0..4)
	var editPalette:Array<Int> = [0, 1, 2, 3]; // 当前队伍预览的队服调色板 (0..3)
	var uniformSlot:Array<Int> = [0, 0, 0, 0]; // 选队服时预览的队员槽位 (0..5)
	var activeTeam:Int = 0;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return;
		built = true;

		// 1. 底图: RIKI KUNIO 花纹
		UiKit.menuBackground(this);

		// 2. 默认四队全空 (0 人)，全空黑框
		if( game.knockout.teams.length < 4 ) game.knockout.resetSession();
		for( t in 0...4 ) {
			game.knockout.teams[t].members = [];
			game.knockout.teams[t].cheer = -1;
			game.knockout.teams[t].palette = t;
		}

		activeTeam = 0;
		teamState = [0, 0, 0, 0];
		promptSel = [0, 0, 0, 0];
		memberSlot = [0, 0, 0, 0];
		presetIdx = [0, 1, 2, 3];
		fromPreset = [false, false, false, false];
		editCharId = [0, 0, 0, 0];
		editType = [0, 0, 0, 0];
		editCheerId = [0, 0, 0, 0];
		editPalette = [0, 1, 2, 3];
		uniformSlot = [0, 0, 0, 0];
		if( Assets.chars != null && Assets.chars.length > 0 ) {
			for( t in 0...4 ) {
				editType[t] = Assets.chars[0].typeId;
			}
		}

		dyn = new h2d.Object(this);
		refresh();
	}

	function applyPresetToTeam(t:Int, pIdx:Int) {
		if( t < 0 || t >= 4 ) return;
		var preset = KnockoutData.PRESET_TEAMS[pIdx % KnockoutData.PRESET_TEAMS.length];
		var team = game.knockout.teams[t];
		team.name = preset.name;
		team.palette = t;
		team.cheer = switch( preset.cheer ) {
			case "ももぞの": 0;
			case "まみ": 1;
			case "あいはら": 2;
			case "きりしま": 3;
			case "はせべ": 4;
			default: -1;
		};
		team.members = [];
		for( mName in preset.members ) {
			var cId = KnockoutData.findCharIdByName(mName);
			var cDef = Assets.chars != null && cId < Assets.chars.length ? Assets.chars[cId] : null;
			var m = new KnockoutMember();
			m.charId = cId;
			m.name = cDef != null ? cDef.name : mName;
			m.type = cDef != null ? cDef.typeId : 0;
			m.palette = team.palette;
			m.currentHp = cDef != null ? cDef.hp : 200;
			m.maxHp = m.currentHp;
			team.members.push(m);
		}
	}

	/** 4 个象限原点坐标 (KD.exe.c:sub_46B8AE L53788-53789) */
	static function quadrantOrigin(t:Int):{ x:Int, y:Int } {
		var qx = 160 * Std.int(t / 2) + 4; // 0,1 左侧 (x=4); 2,3 右侧 (x=164)
		var qy = 120 * (t % 2) + 4;        // 0,2 上方 (y=4); 1,3 下方 (y=124)
		return { x: qx, y: qy };
	}

	function refresh() {
		dyn.removeChildren();

		for( t in 0...4 ) {
			renderQuadrant(t);
		}
	}

	function renderQuadrant(t:Int) {
		var o = quadrantOrigin(t);
		var x0 = o.x;
		var y0 = o.y;
		var team = game.knockout.teams[t];
		var isCurrent = (t == activeTeam);
		var isEditing = (teamState[t] == 1);

		// 1. 顶栏 6 个候补队员槽 (KD.exe.c L53790 xLeft, yTop, 121x19 整体黑底, 保留右侧 1 像素黑边)
		var bgBar = new h2d.Bitmap(h2d.Tile.fromColor(0xFF000000, 121, 19), dyn);
		bgBar.x = x0; bgBar.y = y0;

		for( j in 0...6 ) {
			var bx = x0 + 20 * j;
			var by = y0;
			// 边框高亮：只要未就绪 (teamState != 3)，当前选中的槽位 (0..5) 绘制白框；
			// 未配置队伍初始 memberSlot[t] == 0，因此默认在 slot 0 绘制白框！
			var isSel = (teamState[t] != 3 && memberSlot[t] == j);

			if( j < team.members.length ) {
				var m = team.members[j];
				var cDef = Assets.chars[m.charId % Assets.chars.length];
				// 橙底 (19x17)
				var fbg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 19, 17), dyn);
				fbg.x = bx + 1; fbg.y = by + 1;
				// 干净半身胸像：16x8 面部 + 19x8 道服领口切片 (KD.exe.c L54098 v105 = v33 + 3 = bx + 4 居中对齐)
				drawFaceIcon(dyn, cDef.faceId, bx + 4, by + 2);
				drawSelBodyCollar(dyn, bx + 1, by + 10, m.type, team.palette, m.charId);

				// 重复角色显示 16x16 红叉 (KD.exe.c L54116)
				if( !game.knockout.sameChar && isDuplicateSlot(t, j, m.charId) ) {
					if( Assets.cheerGirlSelect != null ) {
						var cross = new h2d.Bitmap(Assets.cheerGirlSelect.sub(0, 24, 16, 16), dyn);
						cross.x = bx + 2; cross.y = by + 2;
					}
				}
			}

			if( isSel ) {
				drawBoxOutline(dyn, bx - 1, by - 1, 21, 20, 0xFFFFFFFF);
			}
		}

		// 2. 顶栏右侧啦啦队女孩方块 (xLeft + 131, yTop, 21x19) (KD.exe.c L54122-54158)
		var sx = x0 + 131;
		var sy = y0;
		var sbg = new h2d.Bitmap(h2d.Tile.fromColor(0xFF000000, 21, 19), dyn);
		sbg.x = sx; sbg.y = sy;
		var cheerToShow = team.cheer;
		if( cheerToShow < 0 && isCurrent && teamState[t] == 1 && memberSlot[t] == 6 ) {
			cheerToShow = editCheerId[t];
		}
		if( cheerToShow >= 0 && cheerToShow < CHEER_GIRLS.length ) {
			var ch = CHEER_GIRLS[cheerToShow];
			// 橙底 19x17 (xLeft + 132, yTop + 1)
			var cfbg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 19, 17), dyn);
			cfbg.x = sx + 1; cfbg.y = sy + 1;
			// 领口 CheerGirl_Select (0, 0, 16, 9) at (xLeft + 133, yTop + 9), 水平翻转 (v107 = 1)
			if( Assets.cheerGirlSelect != null ) {
				var collar = new h2d.Bitmap(Assets.cheerGirlSelect.sub(0, 0, 16, 9), dyn);
				collar.scaleX = -1;
				collar.x = sx + 2 + 16;
				collar.y = sy + 9;
			}
			// 脸部/发型 CheerGirl_Face (6, 16 * faceId, 19, 16) at (xLeft + 132, yTop + 1), 水平翻转 (v107 = 1)
			if( Assets.cheerGirlFace != null ) {
				var face = new h2d.Bitmap(Assets.cheerGirlFace.sub(6, 16 * ch.faceId, 19, 16), dyn);
				face.scaleX = -1;
				face.x = sx + 1 + 19;
				face.y = sy + 1;
			}
			// 重复红叉 (若 !sameChar 且被其它队占用)
			if( !game.knockout.sameChar && isCheerOccupied(cheerToShow, t) ) {
				if( Assets.cheerGirlSelect != null ) {
					var cross = new h2d.Bitmap(Assets.cheerGirlSelect.sub(0, 24, 16, 16), dyn);
					cross.x = sx + 2; cross.y = sy + 2;
				}
			}
		}
		// 边框高亮：选啦啦队时显示白框
		if( teamState[t] != 3 && memberSlot[t] == 6 ) {
			drawBoxOutline(dyn, sx - 1, sy - 1, 22, 20, 0xFFFFFFFF);
		}

		// 3. 下方大框 (xLeft, yTop + 22, 152x90) — 基于 x0 对齐，右边缘精确齐平啦啦队小方块 (X=155/315)
		var winRoot = new h2d.Object(dyn);
		winRoot.x = x0;
		winRoot.y = y0 + 22;
		UiKit.menuWindowTiles(winRoot, 0, 0, 19, 11, false);

		// 4. 根据队伍状态呈现内容
		if( teamState[t] == 0 ) {
			// 提示问句：チームエディットしますか？
			KFont.drawText(dyn, x0 + 16, y0 + 38, "チームエディットしますか？");
			KFont.drawText(dyn, x0 + 64, y0 + 58, "する");
			KFont.drawText(dyn, x0 + 64, y0 + 74, "しない");

			if( isCurrent ) {
				var curTile = (team.controller >= 0) ? KFont.playerCursorTile(team.controller) : KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8);
				var cur = new h2d.Bitmap(curTile, dyn);
				cur.x = x0 + 52;
				cur.y = y0 + 58 + promptSel[t] * 16;
			}
		} else if( teamState[t] == 1 ) {
			if( memberSlot[t] < 6 ) {
				// 选队员 (0..5)
				var cId = editCharId[t];
				var tp = editType[t] % 5;
				var cDef = Assets.chars[cId % Assets.chars.length];

				// ① 顶部行: 1> くにお　　かくとうか
				var curTag = (team.controller >= 0) ? (team.controller + 1) + ">" : " >";
				KFont.drawText(dyn, x0 + 6, y0 + 26, curTag + cDef.name);
				var fType = (tp < FIGHT_TYPES.length) ? FIGHT_TYPES[tp] : FIGHT_TYPES[0];
				KFont.drawText(dyn, x0 + 66, y0 + 26, fType);

				// ② 左侧立绘框 (28x40 底色 #C67100, 整体左移至 x0 + 4, y0 + 42)
				var px = x0 + 4;
				var py = y0 + 42;
				var pbg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 28, 40), dyn);
				pbg.x = px; pbg.y = py;
				drawFaceIcon(dyn, cDef.faceId, px + 6, py + 4);
				drawSelBodyFull(dyn, px + 2, py + 12, tp, team.palette, cId);

				// 若已被占用且 !sameChar，立绘上叠加 24x24 红叉 (KD.exe.c L53869)
				if( !game.knockout.sameChar && isOccupied(cId, t) ) {
					if( Assets.cheerGirlSelect != null ) {
						var cross = new h2d.Bitmap(Assets.cheerGirlSelect.sub(16, 24, 24, 24), dyn);
						cross.x = px + 2;
						cross.y = py + 8;
					}
				}

				// ③ 右侧 10 项能力面板 (双列整体左移, 与右侧边框保持 14px 间距)
				var pAdd = tp == 0 ? 5 : (tp == 1 ? 15 : 0);
				var kAdd = tp == 0 ? 5 : (tp == 2 ? 15 : 0);
				var tAdd = tp == 0 ? 5 : (tp == 3 ? 15 : 0);

				// 左列 (x0 + 34, 数值在 x0 + 62)
				KFont.drawText(dyn, x0 + 34, y0 + 38, "HP");
				KFont.drawText(dyn, x0 + 62, y0 + 38, pad3(cDef.hp));
				KFont.drawText(dyn, x0 + 34, y0 + 50, "てわざ");
				KFont.drawText(dyn, x0 + 66, y0 + 50, pad2(cDef.punch + pAdd));
				KFont.drawText(dyn, x0 + 34, y0 + 62, "ぶき");
				KFont.drawText(dyn, x0 + 66, y0 + 62, pad2(cDef.weapon));
				KFont.drawText(dyn, x0 + 34, y0 + 74, "ぼうぎょ");
				KFont.drawText(dyn, x0 + 66, y0 + 74, pad2(cDef.def));
				KFont.drawText(dyn, x0 + 34, y0 + 86, "ばね");
				KFont.drawText(dyn, x0 + 66, y0 + 86, pad2(cDef.jmp));

				// 右列 (x0 + 88, 数值在 x0 + 122)
				KFont.drawText(dyn, x0 + 88, y0 + 38, "あしわざ");
				KFont.drawText(dyn, x0 + 122, y0 + 38, pad2(cDef.kick + kAdd));
				KFont.drawText(dyn, x0 + 88, y0 + 50, "なげわざ");
				KFont.drawText(dyn, x0 + 122, y0 + 50, pad2(cDef.thw + tAdd));
				KFont.drawText(dyn, x0 + 88, y0 + 62, "ぶきなげ");
				KFont.drawText(dyn, x0 + 122, y0 + 62, pad2(cDef.wt));
				KFont.drawText(dyn, x0 + 88, y0 + 74, "すばやさ");
				KFont.drawText(dyn, x0 + 122, y0 + 74, pad2(cDef.agl));
				KFont.drawText(dyn, x0 + 88, y0 + 86, "りばーす");
				KFont.drawText(dyn, x0 + 122, y0 + 86, pad2(cDef.rev));
			} else {
				// 选啦啦队女孩 (KD.exe.c L53840-53889)
				var cId = editCheerId[t];
				var cheer = CHEER_GIRLS[cId % CHEER_GIRLS.length];
				var curTag = (team.controller >= 0) ? (team.controller + 1) + ">" : " >";
				KFont.drawText(dyn, x0 + 6, y0 + 26, curTag + cheer.name);
				KFont.drawText(dyn, x0 + 68, y0 + 26, "チアガール");

				// 左侧半身立绘
				var px = x0 + 4;
				var py = y0 + 42;
				var pbg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 28, 40), dyn);
				pbg.x = px; pbg.y = py;
				if( Assets.cheerGirlSelect != null ) {
					var collar = new h2d.Bitmap(Assets.cheerGirlSelect.sub(0, 0, 16, 24), dyn);
					collar.x = px + 6; collar.y = py + 8;
				}
				if( Assets.cheerGirlFace != null ) {
					var face = new h2d.Bitmap(Assets.cheerGirlFace.sub(0, 16 * cheer.faceId, 32, 16), dyn);
					face.x = px - 2; face.y = py;
				}
				if( Assets.cheerGirlSelect != null ) {
					var p1 = new h2d.Bitmap(Assets.cheerGirlSelect.sub(16 * team.palette + 18, 0, 14, 16), dyn);
					p1.x = px + 2; p1.y = py + 12;
					var p2 = new h2d.Bitmap(Assets.cheerGirlSelect.sub(16 * team.palette + 24, 0, 8, 16), dyn);
					p2.x = px + 21; p2.y = py + 12;
				}
				if( !game.knockout.sameChar && isCheerOccupied(cId, t) ) {
					if( Assets.cheerGirlSelect != null ) {
						var cross = new h2d.Bitmap(Assets.cheerGirlSelect.sub(16, 24, 24, 24), dyn);
						cross.x = px + 2; cross.y = py + 8;
					}
				}

				// 右侧支援效果描述
				for( m in 0...cheer.help.length ) {
					KFont.drawText(dyn, x0 + 34, y0 + 44 + m * 14, cheer.help[m]);
				}
			}
		} else if( teamState[t] == 2 ) {
			// 选队服颜色 (KD.exe.c L54040-54070)
			var pal = editPalette[t];
			KFont.drawText(dyn, x0 + 6, y0 + 26, "ユニフォーム");
			var numStr = " " + (pal + 1) + "/ 4";
			KFont.drawText(dyn, x0 + 88, y0 + 26, numStr);

			// 左侧展示当前队员身穿该队服效果
			var px = x0 + 4;
			var py = y0 + 42;
			var pbg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 28, 40), dyn);
			pbg.x = px; pbg.y = py;
			var uSlot = uniformSlot[t];
			if( uSlot < team.members.length ) {
				var mem = team.members[uSlot];
				var cDef = Assets.chars[mem.charId % Assets.chars.length];
				drawFaceIcon(dyn, cDef.faceId, px + 6, py + 4);
				drawSelBodyFull(dyn, px + 2, py + 12, mem.type, pal, mem.charId);
			}

			// 右侧文字
			if( isPaletteOccupied(pal, t) ) {
				KFont.drawText(dyn, x0 + 36, y0 + 48, "ほかのチームと");
				KFont.drawText(dyn, x0 + 36, y0 + 64, "おなじいろです");
			} else {
				KFont.drawText(dyn, x0 + 36, y0 + 48, "チームカラー");
				KFont.drawText(dyn, x0 + 36, y0 + 68, "Ａで　けってい");
			}
		} else if( teamState[t] == 4 ) {
			// 预设队伍切换模式 (KD.exe.c sub_46881A L53890-53898)
			if( memberSlot[t] < 6 && memberSlot[t] < team.members.length ) {
				// 检视队员 (0..5)
				var m = team.members[memberSlot[t]];
				var cDef = Assets.chars[m.charId % Assets.chars.length];
				var curTag = (team.controller >= 0) ? (team.controller + 1) + ">" : " >";
				KFont.drawText(dyn, x0 + 6, y0 + 26, curTag + cDef.name);
				var fType = (m.type < FIGHT_TYPES.length) ? FIGHT_TYPES[m.type] : FIGHT_TYPES[0];
				KFont.drawText(dyn, x0 + 66, y0 + 26, fType);

				var px = x0 + 4;
				var py = y0 + 42;
				var pbg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 28, 40), dyn);
				pbg.x = px; pbg.y = py;
				drawFaceIcon(dyn, cDef.faceId, px + 6, py + 4);
				drawSelBodyFull(dyn, px + 2, py + 12, m.type, team.palette, m.charId);

				if( !game.knockout.sameChar && isDuplicateSlot(t, memberSlot[t], m.charId) ) {
					if( Assets.cheerGirlSelect != null ) {
						var cross = new h2d.Bitmap(Assets.cheerGirlSelect.sub(16, 24, 24, 24), dyn);
						cross.x = px + 2;
						cross.y = py + 8;
					}
				}

				var tp = m.type % 5;
				var pAdd = tp == 0 ? 5 : (tp == 1 ? 15 : 0);
				var kAdd = tp == 0 ? 5 : (tp == 2 ? 15 : 0);
				var tAdd = tp == 0 ? 5 : (tp == 3 ? 15 : 0);

				KFont.drawText(dyn, x0 + 34, y0 + 38, "HP");
				KFont.drawText(dyn, x0 + 62, y0 + 38, pad3(cDef.hp));
				KFont.drawText(dyn, x0 + 34, y0 + 50, "てわざ");
				KFont.drawText(dyn, x0 + 66, y0 + 50, pad2(cDef.punch + pAdd));
				KFont.drawText(dyn, x0 + 34, y0 + 62, "ぶき");
				KFont.drawText(dyn, x0 + 66, y0 + 62, pad2(cDef.weapon));
				KFont.drawText(dyn, x0 + 34, y0 + 74, "ぼうぎょ");
				KFont.drawText(dyn, x0 + 66, y0 + 74, pad2(cDef.def));
				KFont.drawText(dyn, x0 + 34, y0 + 86, "ばね");
				KFont.drawText(dyn, x0 + 66, y0 + 86, pad2(cDef.jmp));

				KFont.drawText(dyn, x0 + 88, y0 + 38, "あしわざ");
				KFont.drawText(dyn, x0 + 122, y0 + 38, pad2(cDef.kick + kAdd));
				KFont.drawText(dyn, x0 + 88, y0 + 50, "なげわざ");
				KFont.drawText(dyn, x0 + 122, y0 + 50, pad2(cDef.thw + tAdd));
				KFont.drawText(dyn, x0 + 88, y0 + 62, "ぶきなげ");
				KFont.drawText(dyn, x0 + 122, y0 + 62, pad2(cDef.wt));
				KFont.drawText(dyn, x0 + 88, y0 + 74, "すばやさ");
				KFont.drawText(dyn, x0 + 122, y0 + 74, pad2(cDef.agl));
				KFont.drawText(dyn, x0 + 88, y0 + 86, "りばーす");
				KFont.drawText(dyn, x0 + 122, y0 + 86, pad2(cDef.rev));
			} else if( memberSlot[t] == 6 ) {
				// 检视啦啦队
				if( team.cheer >= 0 && team.cheer < CHEER_GIRLS.length ) {
					var ch = CHEER_GIRLS[team.cheer];
					var curTag = (team.controller >= 0) ? (team.controller + 1) + ">" : " >";
					KFont.drawText(dyn, x0 + 6, y0 + 26, curTag + ch.name);
					KFont.drawText(dyn, x0 + 68, y0 + 26, "チアガール");

					var px = x0 + 4;
					var py = y0 + 42;
					var pbg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 28, 40), dyn);
					pbg.x = px; pbg.y = py;
					if( Assets.cheerGirlSelect != null ) {
						var collar = new h2d.Bitmap(Assets.cheerGirlSelect.sub(0, 0, 16, 24), dyn);
						collar.x = px + 6; collar.y = py + 8;
					}
					if( Assets.cheerGirlFace != null ) {
						var face = new h2d.Bitmap(Assets.cheerGirlFace.sub(0, 16 * ch.faceId, 32, 16), dyn);
						face.x = px - 2; face.y = py;
					}
					if( Assets.cheerGirlSelect != null ) {
						var p1 = new h2d.Bitmap(Assets.cheerGirlSelect.sub(16 * team.palette + 18, 0, 14, 16), dyn);
						p1.x = px + 2; p1.y = py + 12;
						var p2 = new h2d.Bitmap(Assets.cheerGirlSelect.sub(16 * team.palette + 24, 0, 8, 16), dyn);
						p2.x = px + 21; p2.y = py + 12;
					}
					for( m in 0...ch.help.length ) {
						KFont.drawText(dyn, x0 + 34, y0 + 44 + m * 14, ch.help[m]);
					}
				} else {
					KFont.drawText(dyn, x0 + 6, y0 + 26, "チアガール");
					KFont.drawText(dyn, x0 + 36, y0 + 58, "チアガールなし");
				}
			} else {
				// 概览文案 (KD.exe.c L53890-53898)
				KFont.drawText(dyn, x0 + 8, y0 + 32, "チームを　えらんで　ください♥");
				KFont.drawText(dyn, x0 + 8, y0 + 48, "◆でチームをせんたく");
				KFont.drawText(dyn, x0 + 8, y0 + 64, "◀▶でステータスが　かくにんできます");
				KFont.drawText(dyn, x0 + 16, y0 + 84, "▸ " + team.name);
			}
		} else {
			// 就绪态 (Ready / OK)
			KFont.drawText(dyn, x0 + 36, y0 + 46, "ＴＥＡＭ " + KFont.fw(t + 1));
			KFont.drawText(dyn, x0 + 52, y0 + 66, "ＯＫ！", 0, false, 0x00FF00);
		}
	}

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

	function drawSelBodyCollar(parent:h2d.Object, sx:Float, sy:Float, typeId:Int, palIdx:Int, cId:Int) {
		var bmp = Assets.charSelBody;
		if( bmp == null ) return;
		var pal = Assets.palettes[palIdx % Assets.palettes.length];
		var skin = Assets.skinColors.get(Assets.chars[cId].skinId);
		if( skin != null ) pal = Palette.applySkin(pal, skin);
		var t = Bmp2Tile.get('charselbody_collar_p${palIdx}_s${Assets.chars[cId].skinId}', bmp, pal, 0);
		var col = typeId % 5;
		var sub = t.sub(col * 24 + 1, 0, 19, 8);
		var bm = new h2d.Bitmap(sub, parent);
		bm.x = sx;
		bm.y = sy;
	}

	/** 检查角色 cId 是否已被其它队伍或当前队伍之前槽位占用 (KD.exe.c sub_46D516) */
	function isOccupied(cId:Int, currentTeam:Int):Bool {
		if( game.knockout.sameChar ) return false;
		for( ot in 0...4 ) {
			var oTeam = game.knockout.teams[ot];
			if( oTeam == null ) continue;
			if( ot == currentTeam ) {
				var limit = memberSlot[ot];
				for( s in 0...limit ) {
					if( s < oTeam.members.length && oTeam.members[s].charId == cId ) return true;
				}
			} else {
				if( teamState[ot] >= 1 ) {
					for( m in oTeam.members ) {
						if( m.charId == cId ) return true;
					}
				}
			}
		}
		return false;
	}

	/** 检查啦啦队是否已被其它队伍占用 */
	function isCheerOccupied(cheerId:Int, currentTeam:Int):Bool {
		if( game.knockout.sameChar ) return false;
		for( ot in 0...4 ) {
			if( ot == currentTeam ) continue;
			var oTeam = game.knockout.teams[ot];
			if( oTeam == null ) continue;
			if( teamState[ot] >= 2 && oTeam.cheer == cheerId ) return true;
		}
		return false;
	}

	/** 检查队服调色板是否已被其它队伍占用 */
	function isPaletteOccupied(palId:Int, currentTeam:Int):Bool {
		for( ot in 0...4 ) {
			if( ot == currentTeam ) continue;
			var oTeam = game.knockout.teams[ot];
			if( oTeam == null ) continue;
			if( teamState[ot] >= 3 && oTeam.palette == palId ) return true;
		}
		return false;
	}

	/** 检查槽位角色是否重复 (KD.exe.c sub_46D48E) */
	function isDuplicateSlot(currentTeam:Int, slotIdx:Int, cId:Int):Bool {
		for( ot in 0...4 ) {
			var oTeam = game.knockout.teams[ot];
			if( oTeam == null ) continue;
			for( s in 0...oTeam.members.length ) {
				if( ot == currentTeam && s == slotIdx ) continue;
				if( oTeam.members[s].charId == cId ) return true;
			}
		}
		return false;
	}

	function buildOccupiedMap():Map<Int, Bool> {
		var occ = new Map<Int, Bool>();
		if( game.knockout.sameChar ) return occ;
		for( ot in 0...4 ) {
			if( teamState[ot] >= 1 ) {
				for( m in game.knockout.teams[ot].members ) {
					occ.set(m.charId, true);
				}
			}
		}
		return occ;
	}

	function drawSelBodyFull(parent:h2d.Object, sx:Float, sy:Float, typeId:Int, palIdx:Int, cId:Int) {
		var bmp = Assets.charSelBody;
		if( bmp == null ) return;
		var pal = Assets.palettes[palIdx % Assets.palettes.length];
		var skin = Assets.skinColors.get(Assets.chars[cId].skinId);
		if( skin != null ) pal = Palette.applySkin(pal, skin);
		var t = Bmp2Tile.get('charselbody_full_p${palIdx}_s${Assets.chars[cId].skinId}', bmp, pal, 0);
		var col = typeId % 5;
		var sub = t.sub(col * 24, 0, 24, 24);
		var bm = new h2d.Bitmap(sub, parent);
		bm.x = sx;
		bm.y = sy;
	}

	function drawBoxOutline(parent:h2d.Object, x:Float, y:Float, w:Float, h:Float, color:Int) {
		var g = new h2d.Graphics(parent);
		g.lineStyle(1, color);
		g.drawRect(x, y, w, h);
	}

	static function pad2(v:Int):String {
		var s = Std.string(v);
		return s.length >= 2 ? s : " " + s;
	}

	static function pad3(v:Int):String {
		var s = Std.string(v);
		if( s.length >= 3 ) return s;
		if( s.length == 2 ) return " " + s;
		return "  " + s;
	}

	function nextTeam() {
		if( advancing ) return;
		var allReady = true;
		for( t in 0...4 ) {
			if( teamState[t] < 3 ) {
				activeTeam = t;
				allReady = false;
				break;
			}
		}
		refresh();
		if( allReady ) {
			advancing = true;
			kd.res.SoundBank.playSe("Click");
			haxe.Timer.delay(() -> {
				game.gotoKnockoutStagePlan();
			}, 300);
		}
	}

	public function tick() {
		if( !built || game.inTransition() || advancing ) return;

		var ok = kd.core.UiInput.ok();
		var cancel = kd.core.UiInput.cancel();
		var up = kd.core.UiInput.up();
		var down = kd.core.UiInput.down();
		var left = kd.core.UiInput.left();
		var right = kd.core.UiInput.right();
		var start = kd.core.UiInput.start();
		var se = kd.res.SoundBank;

		// START 键：一键填充并就绪全部队伍
		if( start ) {
			if( advancing ) return;
			advancing = true;
			for( t in 0...4 ) {
				if( teamState[t] < 3 ) {
					var occ = buildOccupiedMap();
					game.knockout.loadPresetTeam(t, t, occ);
					teamState[t] = 3;
				}
			}
			se.playSe("Click");
			game.gotoKnockoutStagePlan();
			return;
		}

		if( activeTeam < 4 ) {
			var t = activeTeam;
			var st = teamState[t];

			if( st == 0 ) {
				// 提示阶段 (する / しない)
				if( up || down ) {
					promptSel[t] = (promptSel[t] + 1) % 2;
					se.playSe("Cursour");
					refresh();
				}
				if( ok ) {
					se.playSe("Click");
					if( promptSel[t] == 1 ) {
						// しない: 进入预设队伍切换模式 (KD.exe.c sub_46881A L53076)
						teamState[t] = 4;
						presetIdx[t] = t;
						memberSlot[t] = 7;
						fromPreset[t] = true;
						applyPresetToTeam(t, presetIdx[t]);
						refresh();
					} else {
						// する: 进队员编辑
						teamState[t] = 1;
						memberSlot[t] = 0;
						fromPreset[t] = false;
						editCharId[t] = 0;
						editType[t] = (Assets.chars != null && Assets.chars.length > 0) ? Assets.chars[0].typeId : 0;
						refresh();
					}
				} else if( cancel ) {
					se.playSe("Click");
					if( activeTeam > 0 ) {
						activeTeam--;
						teamState[activeTeam] = 0;
						game.knockout.teams[activeTeam].members = [];
						game.knockout.teams[activeTeam].cheer = -1;
						refresh();
					} else {
						game.gotoMenu();
					}
				}
			} else if( st == 1 ) {
				if( memberSlot[t] < 6 ) {
					// 选队员 (0..5)
					if( left || right ) {
						var dir = right ? 1 : -1;
						editCharId[t] = (editCharId[t] + dir + Assets.chars.length) % Assets.chars.length;
						var def = Assets.chars[editCharId[t]];
						// 选人时流派默认跟随角色的原职业
						editType[t] = def.typeId;
						se.playSe("Cursour");
						refresh();
					}
					if( up || down ) {
						var dir = down ? 1 : 4;
						editType[t] = (editType[t] + dir) % 5;
						se.playSe("Cursour");
						refresh();
					}
					if( ok ) {
						var cId = editCharId[t];
						if( !game.knockout.sameChar && isOccupied(cId, t) ) {
							// 已被占用，禁止选取，播放错误音效 (Hit01)
							se.playSe("Hit01");
							return;
						}
						se.playSe("Click");
						var cDef = Assets.chars[cId];
						var m = new KnockoutMember();
						m.charId = cId;
						m.name = cDef.name;
						m.type = editType[t];
						m.palette = game.knockout.teams[t].palette;
						m.currentHp = cDef.hp;
						m.maxHp = cDef.hp;
						if( memberSlot[t] < game.knockout.teams[t].members.length ) {
							game.knockout.teams[t].members[memberSlot[t]] = m;
						} else {
							game.knockout.teams[t].members.push(m);
						}
						memberSlot[t]++;
						if( memberSlot[t] >= 6 ) {
							// 选满 6 名队员后流转到选啦啦队女孩阶段
							editCheerId[t] = 0;
							refresh();
						} else {
							// 选下一人：不重置为第1人，保留当前角色位置
							editType[t] = (Assets.chars != null && editCharId[t] < Assets.chars.length) ? Assets.chars[editCharId[t]].typeId : 0;
							refresh();
						}
					} else if( cancel ) {
						se.playSe("Click");
						if( memberSlot[t] > 0 ) {
							memberSlot[t]--;
							var popped = game.knockout.teams[t].members.pop();
							if( popped != null ) {
								editCharId[t] = popped.charId;
								editType[t] = popped.type;
							}
							refresh();
						} else {
							game.knockout.teams[t].members = [];
							teamState[t] = 0;
							refresh();
						}
					}
				} else {
					// 选啦啦队女孩 (memberSlot == 6)
					if( left || right || up || down ) {
						var dir = (right || down) ? 1 : -1;
						editCheerId[t] = (editCheerId[t] + dir + CHEER_GIRLS.length) % CHEER_GIRLS.length;
						se.playSe("Cursour");
						refresh();
					}
					if( ok ) {
						var chId = editCheerId[t];
						if( !game.knockout.sameChar && isCheerOccupied(chId, t) ) {
							se.playSe("Hit01");
							return;
						}
						se.playSe("Click");
						game.knockout.teams[t].cheer = chId;
						teamState[t] = 2; // 进入选队服颜色阶段
						editPalette[t] = t;
						uniformSlot[t] = 0;
						game.knockout.teams[t].palette = editPalette[t];
						for( m in game.knockout.teams[t].members ) m.palette = editPalette[t];
						refresh();
					} else if( cancel ) {
						se.playSe("Click");
						if( fromPreset[t] ) {
							// 若来自预设队伍补选啦啦队，取消退回预设队伍浏览 (memberSlot 7)
							teamState[t] = 4;
							memberSlot[t] = 7;
							applyPresetToTeam(t, presetIdx[t]);
							refresh();
						} else {
							memberSlot[t] = 5; // 退回第 6 名队员
							var popped = game.knockout.teams[t].members.pop();
							if( popped != null ) {
								editCharId[t] = popped.charId;
								editType[t] = popped.type;
							}
							refresh();
						}
					}
				}
			} else if( st == 2 ) {
				// 选队服颜色阶段
				if( left || right ) {
					var dir = right ? 1 : -1;
					editPalette[t] = (editPalette[t] + dir + 4) % 4;
					game.knockout.teams[t].palette = editPalette[t];
					for( m in game.knockout.teams[t].members ) m.palette = editPalette[t];
					se.playSe("Cursour");
					refresh();
				}
				if( up || down ) {
					var dir = down ? 1 : -1;
					var mCount = game.knockout.teams[t].members.length;
					if( mCount > 0 ) {
						uniformSlot[t] = (uniformSlot[t] + dir + mCount) % mCount;
						se.playSe("Cursour");
						refresh();
					}
				}
				if( ok ) {
					var pal = editPalette[t];
					if( isPaletteOccupied(pal, t) ) {
						se.playSe("Hit01");
						return;
					}
					se.playSe("Click");
					game.knockout.teams[t].palette = pal;
					for( m in game.knockout.teams[t].members ) m.palette = pal;
					teamState[t] = 3; // 就绪态 (Ready)
					nextTeam();
				} else if( cancel ) {
					se.playSe("Click");
					var presetCheer = fromPreset[t] ? KnockoutData.PRESET_TEAMS[presetIdx[t] % KnockoutData.PRESET_TEAMS.length].cheer : "";
					if( fromPreset[t] && presetCheer != "＊＊＊＊" ) {
						// 预设队伍原本就有啦啦队，退回预设队伍浏览
						teamState[t] = 4;
						memberSlot[t] = 7;
						refresh();
					} else {
						teamState[t] = 1;
						memberSlot[t] = 6; // 退回啦啦队选择
						game.knockout.teams[t].cheer = -1;
						refresh();
					}
				}
			} else if( st == 4 ) {
				// 预设队伍切换模式 (KD.exe.c sub_46881A L53217-53265)
				if( up || down ) {
					var dir = down ? 1 : -1;
					presetIdx[t] = (presetIdx[t] + dir + KnockoutData.PRESET_TEAMS.length) % KnockoutData.PRESET_TEAMS.length;
					memberSlot[t] = 7;
					applyPresetToTeam(t, presetIdx[t]);
					se.playSe("Cursour");
					refresh();
				}
				if( left || right ) {
					var dir = right ? 1 : -1;
					memberSlot[t] = (memberSlot[t] + dir + 8) % 8;
					se.playSe("Cursour");
					refresh();
				}
				if( ok ) {
					se.playSe("Click");
					var team = game.knockout.teams[t];
					if( team.cheer < 0 ) {
						// 无啦啦队的预设队伍 (格斗一/二/双虎/外人): 进入手动选择啦啦队
						teamState[t] = 1;
						memberSlot[t] = 6;
						editCheerId[t] = 0;
						refresh();
					} else {
						// 有啦啦队的预设队伍: 进入队服颜色选择
						teamState[t] = 2;
						uniformSlot[t] = 0;
						editPalette[t] = t;
						game.knockout.teams[t].palette = editPalette[t];
						for( m in game.knockout.teams[t].members ) m.palette = editPalette[t];
						refresh();
					}
				} else if( cancel ) {
					se.playSe("Click");
					teamState[t] = 0;
					memberSlot[t] = 0;
					promptSel[t] = 1;
					game.knockout.teams[t].members = [];
					game.knockout.teams[t].cheer = -1;
					refresh();
				}
			} else {
				// 就绪态 (teamState == 3)
				if( cancel ) {
					se.playSe("Click");
					teamState[t] = 2; // 退回队服颜色选择
					refresh();
				}
			}
		}
	}
}
