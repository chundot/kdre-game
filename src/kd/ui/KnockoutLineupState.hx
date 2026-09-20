package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Palette;
import kd.parsers.Types.CharacterDef;
import kd.res.Assets;
import kd.core.KnockoutData;
import kd.core.KnockoutData.KnockoutTeam;

/**
 * 状态 23：かちぬきかくとう 出战选手选择与跑动离场动画 (严格复刻 KD.exe.c sub_46E35A / sub_46F18C 与原版图 3)。
 * - 顶部标题: 全屏宽 320×16 实心黑条，文字居中「N／Mかいせん　しゅつじょうする　せんしゅを　きめてください♥」
 * - 四象限展示各队选手：
 *   - 上方 152×16 黑底标题栏，左侧队名（无 1P/CPU 前缀），右侧选定出战队员头像槽 (18×14 橙底)
 *   - 下方 152×80 带框资料窗，第一行显示 姓名 + HP 当前/最大
 *   - 资料窗左下 25×44 橙色框：站立全身立绘（跑走后变为空白橙底框）
 *   - 资料窗右侧展示 5 项基本属性 (てわざ, なげわざ, ぶきなげ | あしわざ, ぶき)
 * - 独立起跑：CPU 队伍进场后稍作停留立即单独向左起跑离场；1P 队伍由玩家按 A 确认后单独向左起跑
 * - 原生朝左奔跑 (flipped = false)，每帧向左位移 4 像素，移出屏幕后全体等待 60 帧进入战斗
 */
class KnockoutLineupState extends h2d.Object {

	var game:kd.core.Game;
	var built = false;

	// 各队独立选人/跑动状态 (C +2612 每队已选槽数 / +2616 pad 号 / +2580 正在填的槽)
	var cursor:Array<Int> = [0, 0, 0, 0];          // 当前槽的候补光标
	var pickPos:Array<Int> = [0, 0, 0, 0];         // 正在填的槽号 (team.active.length 同义)
	var pads:Array<Null<kd.core.PlayerInput>> = [null, null, null, null];
	var teamRunning:Array<Bool> = [false, false, false, false];
	var runFinished:Array<Bool> = [false, false, false, false];
	var cpuStartDelay:Array<Int> = [0, 45, 75, 105];
	var teamRunTick:Array<Int> = [0, 0, 0, 0];
	var sprites:Array<Null<FighterSprite>> = [null, null, null, null];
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
		var title = '${d.playedCount + 1}／${d.gameCount}かいせん　しゅつじょうする　せんしゅを　きめてください♥';
		KFont.drawText(this, 12, 2, title);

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

		// 2. 下方资料窗 (152×80 带边框黑底窗口) — 基于 x0 对齐
		var winRoot = new h2d.Object(dyn);
		winRoot.x = x0;
		winRoot.y = y0 + 24;
		UiKit.menuWindowTiles(winRoot, 0, 0, 19, 10, false);

		if( chosenIdx < team.members.length ) {
			var mem = team.members[chosenIdx];
			var cDef = Assets.chars[mem.charId % Assets.chars.length];

			// 第一行：姓名与 HP (原版不显示流派文本)
			KFont.drawText(dyn, x0 + 8, y0 + 32, mem.name);
			var hpStr = "HP  " + pad3(mem.currentHp) + "／" + pad3(mem.maxHp);
			KFont.drawText(dyn, x0 + 64, y0 + 32, hpStr);

			// 资料窗左下橙色立绘框 (25×44 像素) — 由 charLayer 中的 FighterSprite 待机入驻
			var standBg = new h2d.Bitmap(h2d.Tile.fromColor(0xFFC67100, 25, 44), dyn);
			standBg.x = x0 + 3; standBg.y = y0 + 56;

			// 右侧展示 5 项基础能力值 (双列 3 行)
			var tp = mem.type;
			var pAdd = tp == 0 ? 5 : (tp == 1 ? 15 : 0);
			var kAdd = tp == 0 ? 5 : (tp == 2 ? 15 : 0);
			var tAdd = tp == 0 ? 5 : (tp == 3 ? 15 : 0);
			var punch = cDef.punch + pAdd;
			var kick = cDef.kick + kAdd;
			var thw = cDef.thw + tAdd;
			var weapon = cDef.weapon;
			var wt = cDef.wt;

			KFont.drawText(dyn, x0 + 30, y0 + 56, "てわざ");
			KFont.drawText(dyn, x0 + 64, y0 + 56, pad2(punch));
			KFont.drawText(dyn, x0 + 90, y0 + 56, "あしわざ");
			KFont.drawText(dyn, x0 + 124, y0 + 56, pad2(kick));

			KFont.drawText(dyn, x0 + 30, y0 + 70, "なげわざ");
			KFont.drawText(dyn, x0 + 64, y0 + 70, pad2(thw));
			KFont.drawText(dyn, x0 + 90, y0 + 70, "ぶき");
			KFont.drawText(dyn, x0 + 124, y0 + 70, pad2(weapon));

			KFont.drawText(dyn, x0 + 30, y0 + 84, "ぶきなげ");
			KFont.drawText(dyn, x0 + 64, y0 + 84, pad2(wt));
		}

		updateFighterSprite(t);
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
		if( chosenIdx >= team.members.length ) return;
		var mem = team.members[chosenIdx];
		var o = quadrantOrigin(t);

		var sp = sprites[t];
		if( sp == null ) {
			sp = new FighterSprite(charLayer);
			sprites[t] = sp;
		}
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

		if( !teamRunning[t] && !runFinished[t] ) {
			sp.x = o.x + 16;
			sp.y = o.y + 100;
			sp.visible = true;
			sp.setFrame(Assets.baseCg[0], false);
		}
	}

	function startTeamRun(t:Int) {
		if( teamRunning[t] || runFinished[t] ) return;
		teamRunning[t] = true;
		teamRunTick[t] = 0;
		var sp = sprites[t];
		if( sp != null ) {
			sp.setFrame(Assets.baseCg[7], false);
		}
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
		var plannedStage = d.stagePlan[d.playedCount];
		game.stageId = (plannedStage == 0) ? (Std.random(13) + 1) : plannedStage;
		game.gotoBattle();
	}

	public function tick() {
		if( !built || game.inTransition() ) return;

		// 1. CPU 队伍延迟起跑判定 (进场稍作停留即自动单独跑走)
		for( t in 0...4 ) {
			var team = game.knockout.teams[t];
			if( team.controller < 0 && !teamRunning[t] && !runFinished[t] ) {
				cpuStartDelay[t]--;
				if( cpuStartDelay[t] <= 0 ) {
					startTeamRun(t);
				}
			}
		}

		// 2. 推进所有正在奔跑中的角色
		for( t in 0...4 ) {
			if( teamRunning[t] ) {
				teamRunTick[t]++;
				var sp = sprites[t];
				if( sp != null ) {
					sp.x -= 4;
					var fIdx = (Std.int(teamRunTick[t] / 4) % 6) + 7;
					if( fIdx < Assets.baseCg.length ) {
						sp.setFrame(Assets.baseCg[fIdx], false); // 原生朝左奔跑
					}
					if( sp.x <= -32 ) {
						sp.visible = false;
						teamRunning[t] = false;
						runFinished[t] = true;
					}
				}
			}
		}

		// 3. 全体角色离屏后等待 60 帧进入战斗
		var allOut = true;
		for( t in 0...4 ) {
			if( !runFinished[t] ) {
				allOut = false;
				break;
			}
		}
		if( allOut ) {
			waitFrames++;
			if( waitFrames >= 60 ) {
				launch();
			}
			return;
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
			if( pad == null || teamRunning[t] || runFinished[t] ) continue;
			pad.sample();
			var team = game.knockout.teams[t];
			var mCount = team.members.length > 0 ? team.members.length : 6;

			if( pad.pressedLeft || pad.pressedRight ) {
				var dir = pad.pressedRight ? 1 : -1;
				// 跳过本队已选中的候补 (C sub_46E35A: 槽位 k != +2580 已选成员)
				var c = cursor[t];
				for( i in 0...mCount ) {
					c = (c + dir + mCount) % mCount;
					if( team.active.indexOf(c) < 0 ) break;
				}
				cursor[t] = c;
				se.playSe("Cursour");
				refresh();
			}

			if( pad.pressedA || pad.pressedStart ) {
				se.playSe("Click");
				team.active.push(cursor[t]);
				if( team.active.length >= need ) {
					startTeamRun(t);
				} else {
					// 下一槽: 光标落到首个未选候补
					var c = cursor[t];
					for( i in 0...mCount ) {
						c = (c + 1) % mCount;
						if( team.active.indexOf(c) < 0 ) break;
					}
					cursor[t] = c;
					pickPos[t] = team.active.length;
					refresh();
				}
			} else if( pad.pressedB ) {
				se.playSe("Click");
				if( team.active.length > 0 ) {
					// 撤销上一槽 (C +2612-1 回到上一选槽)
					cursor[t] = team.active.pop();
					pickPos[t] = team.active.length;
					refresh();
				} else {
					game.gotoKnockoutStagePlan();
				}
			}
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
