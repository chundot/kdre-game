package kd.ui;

import kd.fighter.Aids;
import kd.fighter.Fighter;

/**
 * BattleState — 复刻原版状态 10 准备态 (sub_44E5BA)。
 *
 * 原版行为 (逆向确认):
 * - 120 tick 准备期: tick 1..60 显示 READY? 切片、61..120 显示 FIGHT!! 切片,
 *   均以 tick/10%2 闪烁, 绘制于 (124,68) (System03 72x40 切片);
 * - 准备期内玩家**已可操作**: 双方照常跑完整战斗模拟 (sub_402C05→sub_4126CE);
 * - 120 tick 后进入战斗 (状态 11), 呼语消失;
 * - HUD 每 tick 绘制; 角色开局分立两侧面向中心 (出生记录由流程层写入)。
 * KO 后原版进入状态 12 回合结束序列 (WIN 文本 + 240 tick 后选项菜单),
 * 复刻版用等价的 WIN 文本阶段 (160,168 闪烁) 后转 Anteroom 结算画面。
 */
class BattleState extends h2d.Object {

	static inline var READY_LEN = 120;   // 原版准备期 120 tick
	static inline var WIN_LEN = 240;     // 原版状态12 结算窗口
	var readyLen:Int = READY_LEN;

	var game:kd.core.Game;
	var battle:kd.core.BattleScene;
	var phase:Int = 0;   // 0=准备, 1=战斗, 2=WIN 等待
	var readyTick:Int = 0;
	var holdReady:Bool = false;  // ?readyhold=1: 定住 READY? 亮相位 (截图/自动化用)
	var holdWin:Bool = false;    // ?winhold=1: 定住 WIN 文本相位
	var winTick:Int = 0;
	var callout:h2d.Bitmap = null;
	var calloutTile:h2d.Tile = null;
	var winText:h2d.Object = null;
	var winVeil:h2d.Graphics = null;
	var winTeam = 0;
	var winBgm = "Win";
	var keepReplayOnCleanup = false;
	var knockoutRecorded = false;
	var endMenuRoot:h2d.Object = null;
	var endMenuCursor:h2d.Bitmap = null;
	var endMenuSel:Int = 0;
	static final END_MENU_ITEMS = [
		"コンティニュー",
		"ステージセレクト",
		"キャラクターセレクト",
		"タイトルへもどる"
	];
	static final REPLAY_MENU_ITEMS = ["タイトルへもどる", "さいしょからさいせい"];

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		// System03 已随 Assets.loadAll 预载, 进入战斗即可用
		calloutTile = kd.res.Assets.system03;

		battle = new kd.core.BattleScene(game.stageId, game.p1Char, game.p2Char, game.p1Pal, game.p2Pal, game.p2Cpu);
		#if js
		var m = new EReg("seek=([0-9]+)", "");
		if( m.match(js.Browser.location.search) ) battle.seekTicks = Std.parseInt(m.matched(1));
		var ready = new EReg("ready=([0-9]+)", "");
		if( ready.match(js.Browser.location.search) ) readyLen = Std.parseInt(ready.matched(1));
		#end
		battle.mode = game.mode;
		battle.rosterChars = game.battleChars.copy();
		battle.rosterPals = game.battlePals.copy();
		battle.rosterTypes = game.battleTypes.copy();
		battle.rosterTeams = game.battleTeams.copy();
		battle.rosterPlayers = game.players;
		battle.rosterControllers = game.mode == 3 ? game.battleControllers.copy() : [];
		battle.rosterHps = game.mode == 3 ? game.battleHps.copy() : [];
		battle.rosterWeapons = game.mode == 3 ? game.battleWeapons.copy() : [];
		battle.rosterDurs = game.mode == 3 ? game.battleWeaponDurs.copy() : [];
		battle.rosterFriendlyFire = game.mode == 3 && game.knockout.friendlyFire;
		battle.rosterShowPoint = game.mode == 3 && game.knockout.showPoint;
		battle.knockout = game.mode == 3 ? game.knockout : null;
		battle.survivalDifficulty = game.survivalDifficulty;
		// F4 回放 (C dword_4B9974): 编成快照直灌 + provider 输入; F3 (4B9978): 录制臂旗
		battle.game = game;
		if( game.replayMode && game.pendingReplay != null ) battle.replay = game.pendingReplay;
		#if js
		if( js.Browser.location.search.indexOf("readyhold=1") >= 0 ) holdReady = true;
		if( js.Browser.location.search.indexOf("winhold=1") >= 0 ) holdWin = true;
		#end
		battle.start(game.app);
		// 原版准备态不暂停模拟: 玩家可操作
		battle.pauseLogic = false;
		#if js
		// ?dbg=1: 暴露 Game 手柄 (组队/模式逻辑验证用; BattleScene 侧另有 window.kdbg)
		if( js.Browser.location.search.indexOf("dbg=1") >= 0 )
			Reflect.setField(js.Browser.window, "kdgame", game);
		#end
	}

	/** 呼语切片显示 (READY?=0 / FIGHT!!=1), 位置 (124,68) 同 sub_44E5BA */
	function showCallout(row:Int, visible:Bool) {
		if( calloutTile == null ) return;
		if( callout == null ) {
			callout = new h2d.Bitmap(calloutTile, battle.root);
			callout.x = 124;
			callout.y = 68;
		}
		callout.tile = calloutTile.sub(0, row * 40, 72, 40);
		callout.visible = visible;
	}

	/**
	 * 原版状态 12 的 WIN 文本 (sub_44B5EF, L41330-41375): 居中闪烁 @(160,168)。
	 * 文案分支 (L41353-41372), 其中:
	 *   v22 = 胜者的**槽位号** (fighter +184, 由 sub_475030 在开战时写入; 见 L38844/L57457)
	 *   v23 = 胜队的**参战人数** (this + 队伍槽 + 2546, L38827-38842 每个出战者 ++; 见 L41196)
	 *   分支:
	 *     +116==0 (mode 0, 1P vs CPU): CPU 胜 → "YOUR TEAM LOSE" ; 否则 "YOUR TEAM WIN!!"
	 *     +116!=0: CPU 侧 → v23==1 ? "CPU WIN!!"      : "CPU TEAM WIN!!"
	 *              玩家侧 → v23==1 ? "%dP WIN!!"      : "%dP TEAM WIN!!"
	 * 即「TEAM WIN」只在**该队参战人数 >1** 时出现, 与存活人数无关;
	 * 故事模式队伍固定 2 人, 故始终显示「1P TEAM WIN!!」而非「1P WIN!!」。
	 */
	function showWinText(team:Int) {
		if( winText != null ) return;
		if( game.mode == 2 ) {
			var newRecord = battle.survivalStreak > kd.core.Config.survivalRecords[game.survivalDifficulty];
			winBgm = newRecord ? "Win" : "Lose";
			if( !game.replayMode ) {
				game.survivalStreak = battle.survivalStreak;
				game.survivalNewRecord = newRecord;
				if( newRecord ) {
					winText = new h2d.Object(battle.root);
					KFont.drawText(winText, 140, 224, "きろくこうしん！！");
					winText.visible = false;
				}
			}
			return;
		}
		var teamCnt = team >= 0 ? battle.battle.teamSize(team) : 0; // 原版 v23
		var slot = 0;
		var firstFighter:Fighter = null;
		for( f in battle.battle.fighters ) {
			if( f.team == team ) {
				if( firstFighter == null ) firstFighter = f;
				if( f.playerIdx >= 0 ) { slot = f.playerIdx; break; }
			}
		}
		var cpuSide = false;
		if( team >= 0 ) {
			cpuSide = game.mode == 1
				? (team != 0)
				: (game.battleTeams.length > 0 ? !game.battleTeamHasPlayer(team) : (firstFighter == null || firstFighter.playerIdx < 0));
		}
		var msg:String;
		if( team < 0 ) msg = "DRAW GAME";
		else if( firstFighter != null && firstFighter.bossType == 1 ) {
			msg = "MISUZU WIN";
		} else if( game.mode == 1 ) {
			// 故事模式 (mode 1)
			msg = cpuSide ? "YOUR TEAM LOSE" : "YOUR TEAM WIN";
		} else {
			// 对战模式 (mode 0) / 胜抜き (mode 3) / 七面楚歌 (mode 4)
			// KD.exe.c sub_44B63F L41355-41369:
			// 胜队参战人数 == 1 → %dP WIN!! / CPU WIN!!
			// 胜队参战人数 > 1  → %dP TEAM WIN!! / CPU TEAM WIN!!
			if( cpuSide ) {
				msg = teamCnt <= 1 ? "CPU WIN!!" : "CPU TEAM WIN!!";
			} else {
				msg = (slot + 1) + "P " + (teamCnt <= 1 ? "WIN!!" : "TEAM WIN!!");
			}
		}

		// 结算压暗 (sub_44B5EF L41322-41325): (0,168,320,10) 黑条在文字下方
		if( game.mode != 2 ) {
			winVeil = new h2d.Graphics(battle.root);
			winVeil.beginFill(0x000000, 1.0);
			winVeil.drawRect(0, 168, 320, 10);
			winVeil.endFill();
		}
		winText = new h2d.Object(battle.root);
		KFont.drawHalf(winText, 160, 169, msg, 2);
		winText.visible = false;

		// 胜利 / 失败 BGM (KD.exe.c L41202-41219)
		if( team < 0 || firstFighter == null || firstFighter.playerIdx < 0 ) {
			// C L41209-41216: 失败曲检查固定角色槽2，文字则检查胜队首成员。
			winBgm = battle.battle.fighters.length > 2 && battle.battle.fighters[2].bossType == 1
				? "Lose_misuzu" : "Lose";
		} else {
			winBgm = "Win";
		}
	}

	// 本地控制独立于角色模拟采样，暂停/低速帧也能恢复；回放仍使用本地按键。
	var prevStarts:Array<Bool> = [];
	var prevSelect = false;
	var prevF1 = false;

	function pollBattleKeys():Bool {
		var kb = kd.core.Config.keyBindings[0];
		var sel = hxd.Key.isDown(kb[9]);
		var f1 = hxd.Key.isDown(hxd.Key.F1);
		var active = phase == 1 && !battle.battle.finished;
		var toggle = false;
		// Start归本场玩家控制，故事不能使用其他模式遗留的人数；录像亦保留其玩家数。
		var activePlayers = game.replayMode && battle.replay != null ? battle.replay.providerCount
			: (game.mode == 1 && !game.replayMode ? kd.core.StoryData.editMode : game.players);
		var players = Std.int(Math.min(kd.core.Config.keyBindings.length, Math.max(1, activePlayers)));
		for( p in 0...players ) {
			var st = hxd.Key.isDown(kd.core.Config.keyBindings[p][10]);
			if( active && st && prevStarts[p] != true ) toggle = true;
			prevStarts[p] = st;
		}
		if( active && sel && !prevSelect && battle.pauseLogic ) battle.pauseStepRequested = true;
		if( game.replayMode && f1 && !prevF1 ) game.gotoTitle();
		prevSelect = sel; prevF1 = f1;
		return toggle;
	}

	public function tick() {
		// 原版状态 10 / 状态 12: 准备期与结算期封锁人类与CPU输入设备
		kd.core.Battle.inputLock = (phase == 0 || phase >= 2 || battle.battle.victoryPending || battle.battle.finished);
		var togglePause = pollBattleKeys();
		if( phase == 0 ) {
			readyTick++;
			if( holdReady ) readyTick = 20; // 定在 READY? 亮相位 (20/10=2 偶数亮)
			// READY?(前60) / FIGHT!!(后60), tick/10 闪烁
			var blink = Std.int(readyTick / 10) % 2 == 0;
			showCallout(readyTick <= 60 ? 0 : 1, blink);
			if( readyTick >= readyLen ) {
				phase = 1;
				if( callout != null ) callout.visible = false;
				for( f in battle.battle.fighters ) {
					if( f.actionId == Aids.READY ) f.setState(Aids.IDLE);
				}
			}
		} else if( phase == 2 ) {
			winTick++;
			if( holdWin ) winTick = 15; // 定在 WIN 亮相位 (15/10=1 奇数亮)
			if( winTick == 25 ) kd.res.SoundBank.playBgm(winBgm, false);
			if( winText != null ) winText.visible = Std.int(winTick / 10) % 2 == 1;
			if( winTick >= WIN_LEN ) {
				if( winVeil != null ) winVeil.visible = false;
				if( winText != null ) winText.visible = false;
				// 回放不提交模式进度/纪录，结束后仍保留战场并显示专用菜单。
				if( game.replayMode ) {
					phase = 4;
					showEndMenu();
					return;
				}
				if( game.mode == 2 ) {
					game.survivalStreak = battle.survivalStreak;
					var d = game.survivalDifficulty;
					game.survivalNewRecord = game.survivalStreak > kd.core.Config.survivalRecords[d];
					if( game.survivalNewRecord ) {
						kd.core.Config.survivalRecords[d] = game.survivalStreak;
						kd.core.Config.save();
					}
					// C L41277→41322: 第240tick提交纪录后同帧重绘，不能多等一次模拟。
					battle.hud.survivalCur = game.survivalStreak;
					battle.hud.survivalBest = kd.core.Config.survivalRecords[d];
					battle.hud.refresh(battle.battle.fighters, null);
				}
				if( game.mode == 0 || game.mode == 2 || game.mode == 4 ) {
					phase = 4;
					showEndMenu();
					return;
				}
				phase = 3;
				switch( game.mode ) {
					case 1:
						kd.core.StoryData.captureHeldWeapons(battle.battle.fighters);
						game.resolveStoryBattle(winTeam);
					case 3:
						if( !knockoutRecorded ) {
							var placement = game.knockout.placementFromBattle(winTeam, battle.battle.elimOrder);
							game.knockout.recordRound(placement, battle.battle.fighters);
							knockoutRecorded = true;
						}
						game.gotoKnockoutRoundResult();
					default: game.gotoMenu();
				}
			}
		} else if( phase == 4 ) {
			battle.tick(1 / 60, false);
			var count = game.replayMode ? REPLAY_MENU_ITEMS.length : END_MENU_ITEMS.length;
			var delta = (kd.core.UiInput.down() ? 1 : 0) - (kd.core.UiInput.up() ? 1 : 0);
			if( delta != 0 ) {
				endMenuSel = (endMenuSel + count + delta) % count;
				kd.res.SoundBank.playSe("Cursour");
				updateEndMenuCursor();
			}
			if( kd.core.UiInput.confirm() ) {
				kd.res.SoundBank.playSe("Click");
				if( game.replayMode ) {
					if( endMenuSel == 0 ) game.gotoTitle();
					else if( battle.replay != null ) {
						keepReplayOnCleanup = true;
						if( !game.restartReplay(battle.replay) ) keepReplayOnCleanup = false;
					}
					return;
				}
				switch( endMenuSel ) {
					case 0: game.gotoBattle();
					case 1: game.gotoStageSelect();
					case 2:
						if( game.mode == 2 ) { game.participants = game.players = 1; game.cpus = 0; }
						game.gotoCharSelect();
					case 3: game.gotoTitle();
				}
			}
			return;
		}

		battle.tick(1 / 60, phase == 1);
		// C L41053-41061 在本帧模拟/绘制后切换暂停，不吞恢复键也不多跑步进帧。
		if( togglePause && phase == 1 && !battle.battle.finished ) {
			battle.setBattlePaused(!battle.pauseLogic);
			kd.res.SoundBank.playSe("Click");
		}

		// 战斗结束 → WIN 文本阶段 (原版状态 12 前段)
		if( phase == 1 && battle.battle.finished ) {
			battle.setBattlePaused(false);
			phase = 2;
			winTick = 0;
			winTeam = battle.battle.winnerTeam;
			showWinText(winTeam);
			// 故事模式战斗结束只保存名次/表现；状态16确认时才提交积分。
			if( game.mode == 1 && kd.core.StoryData.battles.length > 0 ) {
				kd.core.StoryData.captureBattleResult(winTeam, battle.battle.elimOrder, battle.battle.fighters);
			}
		}
	}

	function showEndMenu() {
		if( endMenuRoot != null ) return;
		endMenuRoot = new h2d.Object(battle.root);
		var bg = new h2d.Graphics(endMenuRoot);
		var items = game.replayMode ? REPLAY_MENU_ITEMS : END_MENU_ITEMS;
		bg.beginFill(0x000000, 1.0);
		bg.drawRect(100, 60, 108, 8 + 16 * items.length);
		bg.endFill();

		for( i in 0...items.length ) {
			KFont.drawText(endMenuRoot, 120, 68 + i * 16, items[i]);
		}
		endMenuCursor = new h2d.Bitmap(KFont.pairGlyphTile(">>"), endMenuRoot);
		updateEndMenuCursor();
	}

	function updateEndMenuCursor() {
		if( endMenuCursor != null ) {
			endMenuCursor.x = 108;
			endMenuCursor.y = 68 + endMenuSel * 16;
		}
	}

	public function cleanup() {
		// F3 录像收尾 (C sub_484175 close): 冲刷流→Replay.bin; F4 回放状态复位
		if( game != null ) {
			game.finishRecording();
			if( !keepReplayOnCleanup ) {
				game.replayMode = false;
				game.pendingReplay = null;
			}
		}
		if( endMenuRoot != null ) {
			endMenuRoot.remove();
			endMenuRoot = null;
		}
		if( battle != null ) battle.dispose();
	}
}
