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

	var game:kd.core.Game;
	var built = false;
	var dyn:h2d.Object;

	// 4 队状态: 0 = 提示 "チームエディットしますか？", 1 = 编辑队员, 2 = 就绪 (Ready)
	var teamState:Array<Int> = [0, 0, 0, 0];
	var promptSel:Array<Int> = [0, 0, 0, 0];   // 0 = する, 1 = しない
	var memberSlot:Array<Int> = [0, 0, 0, 0];  // 当前编辑的队员槽 (0..5)
	var editCharId:Array<Int> = [0, 0, 0, 0];  // 当前编辑槽预览的角色 ID
	var editType:Array<Int> = [0, 0, 0, 0];    // 当前编辑槽预览的职业流派 (0..4)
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
		}

		activeTeam = 0;
		teamState = [0, 0, 0, 0];
		promptSel = [0, 0, 0, 0];
		memberSlot = [0, 0, 0, 0];
		editCharId = [0, 0, 0, 0];
		editType = [0, 0, 0, 0];
		if( Assets.chars != null && Assets.chars.length > 0 ) {
			for( t in 0...4 ) {
				editType[t] = Assets.chars[0].typeId;
			}
		}

		dyn = new h2d.Object(this);
		refresh();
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

		// 1. 顶栏 6 个候补队员小方块 (xLeft + 20*j, yTop, 20x19)
		for( j in 0...6 ) {
			var bx = x0 + 20 * j;
			var by = y0;
			var isSel = (isCurrent && isEditing && memberSlot[t] == j);

			// 底框黑底
			var bg = new h2d.Bitmap(h2d.Tile.fromColor(0xFF000000, 20, 19), dyn);
			bg.x = bx; bg.y = by;

			if( j < team.members.length ) {
				var m = team.members[j];
				var cDef = Assets.chars[m.charId % Assets.chars.length];
				// 橙底 (19x17)
				var fbg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 19, 17), dyn);
				fbg.x = bx + 1; fbg.y = by + 1;
				// 干净半身胸像：16x8 面部 + 19x8 道服领口切片
				drawFaceIcon(dyn, cDef.faceId, bx + 3, by + 2);
				drawSelBodyCollar(dyn, bx + 1, by + 10, m.type, t, m.charId);

				// 重复角色显示 16x16 红叉 (KD.exe.c L54116)
				if( !game.knockout.sameChar && isDuplicateSlot(t, j, m.charId) ) {
					if( Assets.cheerGirlSelect != null ) {
						var cross = new h2d.Bitmap(Assets.cheerGirlSelect.sub(0, 24, 16, 16), dyn);
						cross.x = bx + 2; cross.y = by + 2;
					}
				}
			}

			// 边框高亮
			if( isSel ) {
				drawBoxOutline(dyn, bx - 1, by - 1, 21, 20, 0xFFFFFFFF);
			} else {
				drawBoxOutline(dyn, bx, by, 20, 19, 0xFF505050);
			}
		}

		// 2. 顶栏右侧队伍状态方块 (xLeft + 131, yTop, 21x19)
		var sx = x0 + 131;
		var sy = y0;
		var sbg = new h2d.Bitmap(h2d.Tile.fromColor(0xFF000000, 21, 19), dyn);
		sbg.x = sx; sbg.y = sy;
		drawBoxOutline(dyn, sx, sy, 21, 19, 0xFF505050);
		if( teamState[t] == 2 ) {
			KFont.drawText(dyn, sx + 2, sy + 6, "OK", 0, false, 0x00FF00);
		} else if( team.controller >= 0 ) {
			KFont.drawText(dyn, sx + 2, sy + 6, (team.controller + 1) + "P");
		} else {
			KFont.drawText(dyn, sx + 1, sy + 6, "CP");
		}

		// 3. 下方大框 (xLeft, yTop + 22, 152x90)
		UiKit.menuWindowTiles(dyn, Std.int(x0 / 8), Std.int((y0 + 22) / 8), 19, 11, false);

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
			// 编辑模式 (图 4 左上)
			var cId = editCharId[t];
			var tp = editType[t] % 5;
			var cDef = Assets.chars[cId % Assets.chars.length];

			// ① 顶部行: 1> くにお　　かくとうか
			var curTag = (team.controller >= 0) ? (team.controller + 1) + ">" : " >";
			KFont.drawText(dyn, x0 + 4, y0 + 26, curTag + cDef.name);
			var fType = (tp < FIGHT_TYPES.length) ? FIGHT_TYPES[tp] : FIGHT_TYPES[0];
			KFont.drawText(dyn, x0 + 68, y0 + 26, fType);

			// ② 左侧立绘框 (28x44 底色 #C67100)
			var px = x0 + 8;
			var py = y0 + 40;
			var pbg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 28, 44), dyn);
			pbg.x = px; pbg.y = py;
			drawFaceIcon(dyn, cDef.faceId, px + 6, py + 4);
			drawSelBodyFull(dyn, px + 2, py + 12, tp, t, cId);

			// 若已被占用且 !sameChar，立绘上叠加 24x24 红叉 (KD.exe.c L53869)
			if( !game.knockout.sameChar && isOccupied(cId, t) ) {
				if( Assets.cheerGirlSelect != null ) {
					var cross = new h2d.Bitmap(Assets.cheerGirlSelect.sub(16, 24, 24, 24), dyn);
					cross.x = px + 2;
					cross.y = py + 10;
				}
			}

			// ③ 右侧 10 项能力面板 (双列)
			var pAdd = tp == 0 ? 5 : (tp == 1 ? 15 : 0);
			var kAdd = tp == 0 ? 5 : (tp == 2 ? 15 : 0);
			var tAdd = tp == 0 ? 5 : (tp == 3 ? 15 : 0);

			// 左列 (x0 + 38)
			KFont.drawText(dyn, x0 + 38, y0 + 38, "HP");
			KFont.drawText(dyn, x0 + 68, y0 + 38, pad3(cDef.hp));
			KFont.drawText(dyn, x0 + 38, y0 + 50, "てわざ");
			KFont.drawText(dyn, x0 + 72, y0 + 50, pad2(cDef.punch + pAdd));
			KFont.drawText(dyn, x0 + 38, y0 + 62, "ぶき");
			KFont.drawText(dyn, x0 + 72, y0 + 62, pad2(cDef.weapon));
			KFont.drawText(dyn, x0 + 38, y0 + 74, "ぼうぎょ");
			KFont.drawText(dyn, x0 + 72, y0 + 74, pad2(cDef.def));
			KFont.drawText(dyn, x0 + 38, y0 + 86, "ばね");
			KFont.drawText(dyn, x0 + 72, y0 + 86, pad2(cDef.jmp));

			// 右列 (x0 + 94)
			KFont.drawText(dyn, x0 + 94, y0 + 38, "あしわざ");
			KFont.drawText(dyn, x0 + 132, y0 + 38, pad2(cDef.kick + kAdd));
			KFont.drawText(dyn, x0 + 94, y0 + 50, "なげわざ");
			KFont.drawText(dyn, x0 + 132, y0 + 50, pad2(cDef.thw + tAdd));
			KFont.drawText(dyn, x0 + 94, y0 + 62, "ぶきなげ");
			KFont.drawText(dyn, x0 + 132, y0 + 62, pad2(cDef.wt));
			KFont.drawText(dyn, x0 + 94, y0 + 74, "すばやさ");
			KFont.drawText(dyn, x0 + 132, y0 + 74, pad2(cDef.agl));
			KFont.drawText(dyn, x0 + 94, y0 + 86, "りばーす");
			KFont.drawText(dyn, x0 + 132, y0 + 86, pad2(cDef.rev));
		} else {
			// 就绪态 (Ready)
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
				if( teamState[ot] == 2 || teamState[ot] == 1 ) {
					for( m in oTeam.members ) {
						if( m.charId == cId ) return true;
					}
				}
			}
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
			if( teamState[ot] == 2 ) {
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
		var allReady = true;
		for( t in 0...4 ) {
			if( teamState[t] < 2 ) {
				activeTeam = t;
				allReady = false;
				break;
			}
		}
		refresh();
		if( allReady ) {
			kd.res.SoundBank.playSe("Click");
			haxe.Timer.delay(() -> {
				game.gotoKnockoutStagePlan();
			}, 300);
		}
	}

	public function tick() {
		if( !built || game.inTransition() ) return;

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
			for( t in 0...4 ) {
				if( teamState[t] < 2 ) {
					var occ = buildOccupiedMap();
					game.knockout.loadPresetTeam(t, t, occ);
					teamState[t] = 2;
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
						// しない: 从预设中加载队伍并置就绪 (KD.exe.c sub_46881A)
						var occ = buildOccupiedMap();
						game.knockout.loadPresetTeam(t, t, occ);
						teamState[t] = 2;
						nextTeam();
					} else {
						// する: 进队员编辑
						teamState[t] = 1;
						memberSlot[t] = 0;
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
						refresh();
					} else {
						game.gotoMenu();
					}
				}
			} else if( st == 1 ) {
				// 队员编辑阶段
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
					var dir = down ? 1 : 3;
					editType[t] = (editType[t] + dir) % 4;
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
						teamState[t] = 2;
						nextTeam();
					} else {
						editCharId[t] = 0;
						editType[t] = (Assets.chars != null && Assets.chars.length > 0) ? Assets.chars[0].typeId : 0;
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
				nextTeam();
			}
		}
	}
}
