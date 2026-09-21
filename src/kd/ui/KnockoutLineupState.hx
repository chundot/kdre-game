package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Palette;
import kd.parsers.Types.CharacterDef;
import kd.res.Assets;
import kd.core.KnockoutData;
import kd.ui.CharSelectState.CharSelectHelp;
import kd.core.KnockoutData.KnockoutTeam;

/**
 * 状态 23：かちぬきかくとう 出战选手选择与跑动离场动画 (严格复刻 KD.exe.c sub_46E35A / sub_46F18C 与原版图 3)。
 * - 顶部标题: 全屏宽 320×16 实心黑条，文字居中「N／Mかいせん　しゅつじょうする　せんしゅを　きめてください♥」
 * - 四象限展示各队选手：
 *   - 上方 152×16 黑底标题栏，左侧队名（无 1P/CPU 前缀），右侧选定出战队员头像槽 (18×14 橙底)
 *   - 下方 152×80 带框资料窗，第一行显示 姓名 + HP 当前/最大
 *   - 资料窗左下 25×44 橙色框：站立全身立绘（跑走后变为空白橙底框）
 *   - 资料窗右侧展示 5 项基本属性 (てわざ, なげわざ, ぶきなげ | あしわざ, ぶき)
 * - 逐名起跑：CPU 首名立即出发，第二名等首名离屏；人类每次 A 确认即对应成员向左起跑
 * - 原生朝左奔跑 (flipped = false)，每帧向左位移 4 像素，移出屏幕后全体等待 60 帧进入战斗
 */
class KnockoutLineupState extends h2d.Object {

	var game:kd.core.Game;
	var built = false;

	// 各队独立选人/跑动状态 (C +2612 每队已选槽数 / +2616 pad 号 / +2580 正在填的槽)
	var infoPage:Array<Int> = [0, 0, 0, 0];
	var skillCursor:Array<Int> = [0, 0, 0, 0];
	var cursor:Array<Int> = [0, 0, 0, 0];          // 当前槽的候补光标
	var pickPos:Array<Int> = [0, 0, 0, 0];         // 正在填的槽号 (team.active.length 同义)
	var pads:Array<Null<kd.core.PlayerInput>> = [null, null, null, null];
	var teamRunning:Array<Bool> = [false, false, false, false];
	var runFinished:Array<Bool> = [false, false, false, false];
	var runPhases:Array<Array<Int>> = [[], [], [], []]; // C +2588: 1 departing, 2 offscreen, 3 complete
	var teamRunTick:Array<Int> = [0, 0, 0, 0];
	var sprites:Array<Null<FighterSprite>> = [null, null, null, null];
	var runners:Array<Array<FighterSprite>> = [[], [], [], []];
	var returning:Array<Bool> = [false, false, false, false];
	var returnNeedsSnap:Array<Bool> = [false, false, false, false];
	var waitFrames:Int = 0;

	var dyn:h2d.Object;
	var charLayer:h2d.Object;

	/** 队 pad = 第一人类槽 (controller; controller2 仅战斗内接管第二出战位, 选人由第一槽完成 — C 同)。 */
	static inline function teamPad(team:KnockoutTeam):Int return team.controller;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		var d = game.knockout;
		d.prepareLineup(); // CPU 队预填 active; 人类队留空逐槽手选
		for( t in 0...4 ) {
			var team = d.teams[t];
			if( teamPad(team) >= 0 ) {
				pads[t] = new kd.core.PlayerInput(teamPad(team));
				cursor[t] = 0;
				pickPos[t] = 0;
			}
			teamRunning[t] = false;
			runFinished[t] = false;
			teamRunTick[t] = 0;
			sprites[t] = null;
		}
		kd.res.SoundBank.playBgm("undoukai_charsel"); // 状态23 init L54653
		KFont.ensure(() -> build());
	}

	static function quadrantOrigin(t:Int):{ x:Int, y:Int } {
		// C sub_46F18C L55108: x=160*(t/2)+4, y=112*(t%2)+20
		return { x: 160 * Std.int(t / 2) + 4, y: 112 * (t % 2) + 20 };
	}

	function build() {
		if( built ) return;
		built = true;

		// 1. 底图 (粉红棋盘格)
		UiKit.menuBackground(this);

		// 2. 顶部标题条：(0, 0, 320, 16) 实心纯黑无边框矩形
		var topBar = new h2d.Bitmap(h2d.Tile.fromColor(0xFF000000, 320, 16), this);
		topBar.x = 0; topBar.y = 0;
		var d = game.knockout;
		var titleX = kd.core.Config.fpsDisplay ? 24 : 8;
		KFont.drawHalf(this, titleX, 2, '${d.playedCount + 1}/${d.gameCount}');
		KFont.drawText(this, titleX + 24, 2, "かいせん");
		KFont.drawText(this, titleX + 72, 2, "しゅつじょうする　せんしゅを　きめてください$1");

		dyn = new h2d.Object(this);
		charLayer = new h2d.Object(this);
		refresh();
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
		var isHuman = teamPad(team) >= 0;
		var isRunningOrOut = teamRunning[t] || runFinished[t];
		var picking = isHuman && !isRunningOrOut;
		var chosenIdx = picking ? cursor[t] : (team.active.length > 0 ? team.active[0] : getBestMemberIdx(t));

		// 1. 上方标题栏 (152×16 实心黑底)
		var titleBg = new h2d.Bitmap(h2d.Tile.fromColor(0xFF000000, 152, 16), dyn);
		titleBg.x = x0; titleBg.y = y0;

		// 左侧队名 (原版无 1P/CPU 前缀)
		KFont.drawText(dyn, x0 + 8, y0 + 4, team.name);

		// 右侧出战头像: Single 1 槽 / Tag 2 槽 18×16 @ x+114+19m (sub_46F18C L55114-55141)
		var slots = game.knockout.isTag ? 2 : 1;
		for( m in 0...slots ) {
			var bx = x0 + 114 + 19 * m;
			var by = y0;
			var abg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 18, 16), dyn);
			abg.x = bx; abg.y = by;
			// 已确认槽 → active[m]; 正在填的槽 → 光标候补; 其余空槽
			var idx = m < team.active.length ? team.active[m]
				: (picking && m == pickPos[t] ? cursor[t] : -1);
			if( idx >= 0 && idx < team.members.length ) {
				var mem = team.members[idx];
				var cDef = Assets.chars[mem.charId % Assets.chars.length];
				drawFaceIcon(dyn, cDef.faceId, bx + 1, by + 1);
				drawSelBodyCollar(dyn, bx + 1, by + 9, mem.type, team.palette, mem.charId);
			}
			if( picking && m == pickPos[t] ) {
				drawBoxOutline(dyn, bx - 1, by - 1, 20, 18, 0xFFFFFFFF);
			}
		}

		// C55123: a plain black panel, with no frame over the rightmost digits.
		var panel = new h2d.Bitmap(h2d.Tile.fromColor(0x000000, 152, 80), dyn);
		panel.x = x0;
		panel.y = y0 + 24;

		if( chosenIdx < team.members.length ) {
			var mem = team.members[chosenIdx];
			var cDef = Assets.chars[mem.charId % Assets.chars.length];

			// 第一行：姓名与 HP (原版不显示流派文本)
			KFont.drawText(dyn, x0 + 8, y0 + 32, mem.name);
			KFont.drawHalf(dyn, x0 + 64, y0 + 32, "HP " + pad3(mem.currentHp) + "/" + pad3(mem.maxHp));
			var standBg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 25, 44), dyn);
			standBg.x = x0 + 3; standBg.y = y0 + 56;
			if( infoPage[t] == 2 ) {
				var skills = lineupSkills(t, cDef.specials);
				if( skillCursor[t] == 0 ) {
					for( n in 0...3 ) KFont.drawText(dyn, x0 + 32, y0 + 56 + n * 16, skillName(skills[n]));
				} else {
					var id = skills[skillCursor[t] - 1];
					KFont.drawText(dyn, x0 + 32, y0 + 56, skillName(id));
					KFont.drawMulti(dyn, x0 + 32, y0 + 72, CharSelectHelp.description(id));
				}
			} else {
				var values = [cDef.punch, cDef.kick, cDef.thw, cDef.weapon, cDef.wt, cDef.def, cDef.agl, cDef.jmp, cDef.rev];
				var statusIds = [1, 2, 3, 4, 5, 9, 6, 7, 8];
				for( n in 0...9 ) values[n] += game.knockout.girlStatus(t, statusIds[n]);
				switch( mem.type ) {
					case 0: for( n in 0...3 ) values[n] += 5;
					case 1: values[0] += 15;
					case 2: values[1] += 15;
					case 3: values[2] += 15;
					default:
				}
				var labels = ["てわざ", "あしわざ", "なげわざ", "ぶき", "ぶきなげ", "ぼうぎょ", "すばやさ", "ばね", "りばーす"];
				var first = infoPage[t] * 5;
				var count = infoPage[t] == 0 ? 5 : 4;
				for( n in 0...count ) {
					var x = x0 + 32 + (n % 2) * 64, y = y0 + 56 + Std.int(n / 2) * 16;
					KFont.drawText(dyn, x, y, labels[first + n]);
					KFont.drawHalf(dyn, x + 32, y, pad3(Std.int(Math.max(1, values[first + n]))));
				}
			}
		} else if( chosenIdx == 6 ) {
			drawCheer(t, x0, y0);
		}

		updateFighterSprite(t);
	}

	// C sub_47744C: duplicate or mutually exclusive techniques share one slot.
	static function conflicts(a:Int, b:Int):Bool {
		if( a == 255 || b == 255 ) return false;
		if( a == b ) return true;
		var groups = [[3,12,72], [4,13,15,72], [16,27,45,55,56,57,58,59,71], [25,54],
			[29,31,44,49,51,61,63,65,67,70], [30,50,52,60,62,64,66,68,69,70]];
		for( g in groups ) if( g.indexOf(a) >= 0 && g.indexOf(b) >= 0 ) return true;
		var lo = Std.int(Math.min(a,b)), hi = Std.int(Math.max(a,b));
		return switch( lo ) {
			case 1: hi == 22 || hi == 46;
			case 2: hi == 18 || hi == 47;
			case 6,11: hi == 14 || hi == 22;
			case 7: hi == 37;
			case 8,14: hi == 22;
			case 17: hi == 41;
			case 18: hi == 47;
			case 20: hi == 21;
			case 22: hi == 46;
			case 23: hi == 24 || hi == 40 || hi == 41 || hi == 53;
			case 24: hi == 40 || hi == 53;
			case 32: hi == 33;
			case 40: hi == 41 || hi == 53;
			default: false;
		};
	}
	function lineupSkills(t:Int, base:Array<Int>):Array<Int> {
		var result = [for( n in 0...3 ) n < base.length ? base[n] : 0];
		var girl = game.knockout.girlDef(t);
		if( girl != null ) for( id in girl.spMoves ) {
			if( id == 0 ) continue;
			var n = 0;
			while( n < 3 && result[n] != 0 && !conflicts(result[n], id) ) n++;
			if( n == 3 ) break;
			if( result[n] == 0 ) result[n] = id;
		}
		return result;
	}
	static function skillName(id:Int):String {
		if( id > 72 && (id < 128 || id > 140) ) return "？？？？";
		return (id >= 128 && id <= 140 ? "$1" : "") + kd.res.SpecialNames.nameOf(id);
	}
	function drawCheer(t:Int, x:Float, y:Float) {
		var g = game.knockout.girlDef(t);
		if( g == null ) return;
		KFont.drawText(dyn, x + 8, y + 28, g.name);
		KFont.drawText(dyn, x + 72, y + 28, "おうえんガール");
		for( n in 0...5 ) if( g.help.exists(n) ) KFont.drawText(dyn, x + 32, y + 44 + 12 * n, g.help.get(n));
		if( Assets.cheerGirlSelect != null ) {
			var body = new h2d.Bitmap(Assets.cheerGirlSelect.sub(0, 0, 16, 24), dyn);
			body.x = x + 8; body.y = y + 72;
		}
		if( Assets.cheerGirlFace != null ) {
			var face = new h2d.Bitmap(Assets.cheerGirlFace.sub(0, 16 * g.face, 32, 16), dyn);
			face.x = x; face.y = y + 64;
		}
		if( Assets.cheerGirlSelect != null ) {
			var left = new h2d.Bitmap(Assets.cheerGirlSelect.sub(16 * t + 16, 0, 16, 16), dyn);
			left.x = x; left.y = y + 76;
			var right = new h2d.Bitmap(Assets.cheerGirlSelect.sub(16 * t + 24, 0, 8, 16), dyn);
			right.x = x + 21; right.y = y + 76;
		}
	}

	function getBestMemberIdx(t:Int):Int {
		var team = game.knockout.teams[t];
		if( team.members.length == 0 ) return 0;
		var bestIdx = 0;
		var bestHp = -9999;
		for( i in 0...team.members.length ) {
			if( team.members[i].currentHp > bestHp ) {
				bestHp = team.members[i].currentHp;
				bestIdx = i;
			}
		}
		return bestIdx;
	}

	function updateFighterSprite(t:Int) {
		var team = game.knockout.teams[t];
		var picking = teamPad(team) >= 0 && !teamRunning[t] && !runFinished[t];
		var chosenIdx = picking ? cursor[t] : (team.active.length > 0 ? team.active[0] : getBestMemberIdx(t));
		if( chosenIdx >= team.members.length ) {
			if( sprites[t] != null ) sprites[t].visible = false;
			return;
		}
		var mem = team.members[chosenIdx];
		var o = quadrantOrigin(t);

		var sp = sprites[t];
		if( sp == null ) {
			sp = new FighterSprite(charLayer);
			sprites[t] = sp;
		}
		configureSprite(sp, t, chosenIdx);
		sp.visible = !teamRunning[t] && !runFinished[t] && team.active.indexOf(chosenIdx) < 0;
		if( sp.visible && !returning[t] ) {
			sp.x = o.x + 16;
			sp.y = o.y + 96;
			sp.setFrame(Assets.baseCg[0], false);
		}
	}

	function configureSprite(sp:FighterSprite, t:Int, memberIdx:Int) {
		var team = game.knockout.teams[t];
		var mem = team.members[memberIdx];
		var def = (Assets.chars != null && mem.charId < Assets.chars.length) ? Assets.chars[mem.charId] : null;
		if( def == null ) return;
		var body = Assets.bodyBmps[mem.type % 5];
		var pal = Assets.palettes[team.palette % Assets.palettes.length];
		var skin = Assets.skinColors.get(def.skinId);
		if( skin != null ) pal = Palette.applySkin(pal, skin);

		sp.bodyTile = Bmp2Tile.get('lineup_b${mem.type % 5}_p${team.palette}_s${def.skinId}', body, pal, 0);
		sp.faceTile = Bmp2Tile.get('face', Assets.faceBmp, Assets.faceBmp.palette, 0);
		sp.headTile = Bmp2Tile.get('lineup_head_p${team.palette}_s${def.skinId}', Assets.headBmp, pal, 0);
		sp.patterns = Assets.baseTp;
		sp.faceId = def.faceId;
		sp.headId = def.headId;
		sp.flipped = false;
	}

	function startMemberRun(t:Int, memberIdx:Int) {
		// C reuses the slot object even when A interrupts its state-4 return.
		var sp = sprites[t];
		var reusePosition = sp != null && (returning[t] || returnNeedsSnap[t] || sp.visible);
		if( sp == null ) sp = new FighterSprite(charLayer);
		sprites[t] = null;
		returning[t] = false;
		returnNeedsSnap[t] = false;
		configureSprite(sp, t, memberIdx);
		var o = quadrantOrigin(t);
		if( !reusePosition ) sp.x = o.x + 16;
		sp.y = o.y + 96;
		sp.visible = true;
		sp.setFrame(Assets.baseCg[7], false);
		runners[t].push(sp);
		runPhases[t].push(1);
	}

	function startTeamRun(t:Int) {
		if( teamRunning[t] || runFinished[t] ) return;
		teamRunning[t] = true;
		teamRunTick[t] = 0;
		var active = game.knockout.teams[t].active;
		if( runners[t].length == 0 && active.length > 0 ) startMemberRun(t, active[0]);
		refresh();
	}

	function launch() {
		var d = game.knockout;
		var need = d.isTag ? 2 : 1;
		for( t in 0...4 ) {
			var team = d.teams[t];
			var ids = [for( i in 0...team.members.length ) i];
			ids.sort(function(a, b) return team.members[b].currentHp - team.members[a].currentHp);
			for( mi in ids ) {
				if( team.active.length < need && team.active.indexOf(mi) < 0 ) {
					team.active.push(mi);
				}
			}
		}
		var r = d.buildBattleRoster();
		game.battleChars = r.chars;
		game.battlePals = r.pals;
		game.battleTypes = r.types;
		game.battleTeams = r.teamIds;
		game.battleControllers = r.controllers;
		game.battleHps = r.hps;
		game.battleWeapons = r.weapons;
		game.battleWeaponDurs = r.weaponDurs;
		game.participants = r.chars.length;

		// 场地处理：若预设为 0 (随机) 则随机抽取 1..13
		var plannedStage = d.playedCount < d.stagePlan.length ? d.stagePlan[d.playedCount] : 0;
		game.stageId = (plannedStage == 0) ? (Std.random(kd.res.Assets.STAGE_COUNT) + 1) : plannedStage;
		game.gotoBattle();
	}

	public function tick() {
		if( !built || game.inTransition() ) return;

		// C54742: CPU second slot starts in the first runner's phase 2.
		for( t in 0...4 ) {
			var team = game.knockout.teams[t];
			if( team.controller < 0 ) {
				if( !teamRunning[t] && !runFinished[t] ) startTeamRun(t);
				else if( runners[t].length == 1 && team.active.length > 1 && runPhases[t][0] == 2 ) startMemberRun(t, team.active[1]);
			}
		}
		// 4. 人类选人: 各人类队独立 pad (C +2616 每队槽0的手柄), tag 由同一 pad 逐槽选满 need 人
		if( kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
			kd.res.SoundBank.playSe("Click");
			game.gotoKnockoutStagePlan();
			return;
		}
		var need = game.knockout.isTag ? 2 : 1;
		var se = kd.res.SoundBank;
		for( t in 0...4 ) {
			var pad = pads[t];
			if( pad == null ) continue;
			pad.sample();
			var team = game.knockout.teams[t];
			var mCount = team.members.length > 0 ? team.members.length : 6;
			if( pad.pressedB && !(pad.pressedA && cursor[t] < 6 && team.active.length < need) ) {
				if( team.active.length == 0 ) continue;
				se.playSe("Click");
				cursor[t] = team.active.pop();
				pickPos[t] = team.active.length;
				teamRunning[t] = false; runFinished[t] = false; waitFrames = 0;
				if( sprites[t] != null ) sprites[t].remove();
				var sp = runners[t].pop();
				runPhases[t].pop();
				returnNeedsSnap[t] = false;
				sprites[t] = sp;
				if( sp != null ) {
					sp.visible = true; returning[t] = true;
				}
				refresh();
				continue;
			}
			if( team.active.length >= need ) continue;


			if( pad.pressedA && cursor[t] < 6 ) {
				if( cursor[t] >= team.members.length || team.active.indexOf(cursor[t]) >= 0 ) continue;
				se.playSe("Click");
				team.active.push(cursor[t]);
				startMemberRun(t, cursor[t]);
				if( team.active.length >= need ) {
					startTeamRun(t);
				} else {
					// C L54781-54784: 第二槽继承当前候补；重复确认被拒绝。
					pickPos[t] = team.active.length;
					refresh();
				}
			} else if( pad.pressedC ) {
				infoPage[t] = (infoPage[t] + 1) % 3; skillCursor[t] = 0;
				se.playSe("Cursour"); refresh();
			} else {
				var h = (pad.pressedRight ? 1 : 0) - (pad.pressedLeft ? 1 : 0);
				var v = (pad.pressedDown ? 1 : 0) - (pad.pressedUp ? 1 : 0);
				if( h != 0 ) {
					cursor[t] = (cursor[t] + h + 7) % 7; skillCursor[t] = 0;
					se.playSe("Cursour"); refresh();
				} else if( v != 0 && infoPage[t] == 2 ) {
					skillCursor[t] = (skillCursor[t] + v + 4) % 4;
					se.playSe("Cursour"); refresh();
				}
			}
		}
		// C54860-54898: input before movement, including the intermediate offscreen phase.
		for( t in 0...4 ) {
			teamRunTick[t]++;
			var fIdx = (Std.int(teamRunTick[t] / 4) % 6) + 7;
			for( i in 0...runners[t].length ) {
				var sp = runners[t][i];
				switch( runPhases[t][i] ) {
					case 1:
						if( sp.x <= -32 ) runPhases[t][i] = 2;
						sp.x -= 4;
						sp.setFrame(Assets.baseCg[fIdx], false);
					case 2: runPhases[t][i] = 3;
					case 3: sp.x = 340;
				}
				sp.visible = runPhases[t][i] == 1;
			}
			if( returning[t] && sprites[t] != null ) {
				var sp = sprites[t];
				var targetX = quadrantOrigin(t).x + 16;
				if( cursor[t] >= 6 || game.knockout.teams[t].active.indexOf(cursor[t]) >= 0 ) targetX += 320;
				if( sp.x - targetX <= 5 ) { returning[t] = false; returnNeedsSnap[t] = true; }
				sp.x -= 5;
				sp.setFrame(Assets.baseCg[fIdx], false);
			} else if( returnNeedsSnap[t] ) {
				returnNeedsSnap[t] = false;
				updateFighterSprite(t);
			}
			var active = game.knockout.teams[t].active;
			var allDone = active.length >= need && runners[t].length == active.length;
			for( phase in runPhases[t] ) if( phase != 3 ) allDone = false;
			runFinished[t] = allDone;
			teamRunning[t] = active.length >= need && !allDone;
		}
		// C54920-54942: all slot phases must be 3, then the 61st consecutive tick launches.
		var allOut = true;
		for( t in 0...4 ) if( !runFinished[t] ) allOut = false;
		if( allOut ) {
			waitFrames++;
			if( waitFrames > 60 ) launch();
		} else waitFrames = 0;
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
		var sub = t.sub(col * 24 + 4, 0, 16, 6);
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
}
