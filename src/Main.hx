package;

import kd.res.Assets;
import kd.ui.KFont;

class Main extends hxd.App {

	var game:kd.core.Game;

	override function init() {
		super.init();
		hxd.Window.getInstance().title = "熱血格闘伝説 PC Remake (heaps.io)";
		kd.core.Config.load();
		// 原版 KD.ini 兼容读 (C sub_450FF8): /KD/KD.ini 存在则打底应用, localStorage 改动优先
		kd.res.Kd.loadText("KD.ini", t -> { if( t != null ) kd.core.Config.loadIni(t); }, true);
		#if js
			js.Syntax.code("window.__cfg = {0}", kd.core.Config); // 调试句柄
			js.Syntax.code("window.__key = {0}", hxd.Key);        // 调试句柄: 键状态 (keyPressed)
		js.Syntax.code("window.__kf = {0}", kd.ui.KFont);     // 调试句柄
		js.Syntax.code("window.__sb = {0}", kd.res.SoundBank); // 调试句柄: 音频
		js.Syntax.code("window.__snd = {0}", hxd.snd.Manager.get()); // 调试句柄: 混音器
		js.Syntax.code("window.__sd = {0}", kd.core.StoryData); // 调试句柄: 故事数据
		js.Syntax.code("window.__rp = {0}", kd.parsers.ReplayFile); // 调试句柄: 回放文件解析
		js.Syntax.code("window.__b64 = {0}", haxe.crypto.Base64);   // 调试句柄: b64 编解码
		// F1-F4 拦截浏览器默认动作 (F3=查找栏等) — 原版键位: F3 录像 / F4 回放 / F1 退标题
		js.Syntax.code("window.addEventListener('keydown', function(e){ if(e.keyCode>=112 && e.keyCode<=115) e.preventDefault(); }, true)");
		#end
		// 320x240 原生逻辑分辨率: canvas 像素缓冲区固定 320x240, 由 CSS/GPU 执行点对点整数倍缩放
		s2d.scaleMode = Stretch(320, 240);

		Assets.onLoaded = () -> {
			#if js
			if( js.Browser.location.search.indexOf("autotest") >= 0 ) {
				kd.core.AutoTest.seven = js.Browser.location.search.indexOf("seven") >= 0;
				kd.core.AutoTest.run();
				return;
			}
			if( js.Browser.location.search.indexOf("jumptest=1") >= 0 ) {
				kd.core.JumpTest.run();
				return;
			}
			if( js.Browser.location.search.indexOf("downprobe=1") >= 0 ) {
				kd.core.DeathDownProbe.run();
				return;
			}
			#end
			game = new kd.core.Game(this);
			#if js
			// 调试钩子: 浏览器控制台/自动化可只读检查运行时状态
			js.Syntax.code("window.__kd = {0}", game);
			var q = js.Browser.location.search;
			if( q.indexOf("demo=") >= 0 ) {
				var m = ~/demo=([a-zA-Z0-9_]+)/;
				var name = "Opening";
				if( m.match(q) ) name = m.matched(1);
				game.gotoDemo(name);
				return;
			}
			if( q.indexOf("menu=1") >= 0 ) {
				game.gotoMenu();
				return;
			}
			if( q.indexOf("knockout_team=1") >= 0 ) {
				game.mode = 3;
				var s = new kd.ui.KnockoutTeamSelectState(game);
				game.switchTo(s, () -> s.tick());
				if( q.indexOf("test_preset=1") >= 0 ) {
					kd.ui.KFont.ensure(() -> {
						@:privateAccess s.promptSel[0] = 1;
						var occ = @:privateAccess s.buildOccupiedMap();
						game.knockout.loadPresetTeam(0, 0, occ);
						@:privateAccess s.teamState[0] = 3;
						@:privateAccess s.activeTeam = 1;
						@:privateAccess s.teamState[1] = 1;
						@:privateAccess s.memberSlot[1] = 0;
						@:privateAccess s.editCharId[1] = 0;
						@:privateAccess s.editType[1] = (kd.res.Assets.chars != null && kd.res.Assets.chars.length > 0) ? kd.res.Assets.chars[0].typeId : 0;
						@:privateAccess s.refresh();
					});
				}
				if( q.indexOf("test_cheer=1") >= 0 ) {
					kd.ui.KFont.ensure(() -> {
						@:privateAccess s.promptSel[0] = 1;
						var occ = @:privateAccess s.buildOccupiedMap();
						game.knockout.loadPresetTeam(0, 0, occ);
						@:privateAccess s.teamState[0] = 3;
						@:privateAccess s.activeTeam = 1;
						@:privateAccess s.teamState[1] = 1;
						@:privateAccess s.memberSlot[1] = 6;
						@:privateAccess s.editCheerId[1] = 0;
						@:privateAccess s.refresh();
					});
				}
				if( q.indexOf("test_preset_browse=1") >= 0 ) {
					kd.ui.KFont.ensure(() -> {
						@:privateAccess s.teamState[0] = 4;
						@:privateAccess s.memberSlot[0] = 7;
						@:privateAccess s.presetIdx[0] = 0;
						@:privateAccess s.applyPresetToTeam(0, 0);
						@:privateAccess s.refresh();
					});
				}
				if( q.indexOf("test_uniform=1") >= 0 ) {
					kd.ui.KFont.ensure(() -> {
						@:privateAccess s.promptSel[0] = 1;
						var occ = @:privateAccess s.buildOccupiedMap();
						game.knockout.loadPresetTeam(0, 0, occ);
						@:privateAccess s.teamState[0] = 3;
						@:privateAccess s.activeTeam = 1;
						game.knockout.loadPresetTeam(1, 1, occ);
						@:privateAccess s.teamState[1] = 2;
						@:privateAccess s.editPalette[1] = 1;
						@:privateAccess s.uniformSlot[1] = 0;
						@:privateAccess s.refresh();
					});
				}
				return;
			}
			if( q.indexOf("knockout_plan=1") >= 0 ) {
				game.mode = 3;
				game.knockout.resetDefaults();
				var s = new kd.ui.KnockoutStagePlanState(game);
				game.switchTo(s, () -> s.tick());
				return;
			}
			if( q.indexOf("knockout_lineup=1") >= 0 ) {
				game.mode = 3;
				game.knockout.resetDefaults();
				for( t in 0...4 ) game.knockout.loadPresetTeam(t, t, null);
				game.knockout.stagePlan = [1, 2, 3];
				var s = new kd.ui.KnockoutLineupState(game);
				game.switchTo(s, () -> s.tick());
				return;
			}
			if( q.indexOf("knockout_battle=1") >= 0 ) {
				game.mode = 3;
				game.knockout.resetDefaults();
				for( t in 0...4 ) game.knockout.loadPresetTeam(t, t, null);
				game.knockout.stagePlan = [1, 2, 3];
				for( t in 0...4 ) game.knockout.teams[t].active = [0];
				var r = game.knockout.buildBattleRoster();
				game.battleChars = r.chars;
				game.battlePals = r.pals;
				game.battleTypes = r.types;
				game.battleTeams = r.teamIds;
				game.battleControllers = r.controllers;
				game.battleHps = r.hps;
				game.battleWeapons = r.weapons;
				game.battleWeaponDurs = r.weaponDurs;
				game.participants = r.chars.length;
				game.stageId = 1;
				game.gotoBattle();
				return;
			}
			if( q.indexOf("knockout_result=1") >= 0 ) {
				// 调试: 直进状态 24 (KK_Result1 名次发表) — 预设四队 + 伪造名次
				game.mode = 3;
				game.knockout.resetDefaults();
				for( t in 0...4 ) game.knockout.loadPresetTeam(t, t, null);
				game.knockout.roundPlacement = [1, 2, 3, 4];
				game.knockout.stagePlan = [for( i in 0...game.knockout.gameCount ) 1];
				game.knockout.playedCount = 1;
				game.gotoKnockoutRoundResult();
				return;
			}
			if( q.indexOf("knockout_final=1") >= 0 ) {
				// 调试: 直进状态 25/26 (KK_Result3 领奖台) — 预设四队 + 伪造总分
				game.mode = 3;
				game.knockout.resetDefaults();
				for( t in 0...4 ) game.knockout.loadPresetTeam(t, t, null);
				for( t in 0...4 ) game.knockout.teams[t].score = (4 - t) * 200;
				game.knockout.playedCount = game.knockout.gameCount;
				game.gotoKnockoutFinal();
				return;
			}
			if( q.indexOf("test_victory=1") >= 0 ) {
				game.mode = 3;
				game.knockout.resetDefaults();
				for( t in 0...4 ) game.knockout.loadPresetTeam(t, t, null);
				for( t in 0...4 ) game.knockout.teams[t].active = [0];
				var r = game.knockout.buildBattleRoster();
				game.battleChars = r.chars;
				game.battlePals = r.pals;
				game.battleTypes = r.types;
				game.battleTeams = r.teamIds;
				game.battleControllers = r.controllers;
				game.battleHps = r.hps;
				game.battleWeapons = r.weapons;
				game.battleWeaponDurs = r.weaponDurs;
				game.participants = r.chars.length;
				game.stageId = 1;
				game.gotoBattle();
				haxe.Timer.delay(() -> {
					var bs = Std.downcast(@:privateAccess game.stateObj, kd.ui.BattleState);
					if( bs != null ) {
						var bScene = @:privateAccess bs.battle;
						if( bScene != null && bScene.battle != null ) {
							for( f in bScene.battle.fighters ) {
								if( f.team != 0 ) f.setState(kd.fighter.Aids.DEAD_GONE);
							}
							bScene.battle.checkFinish();
						}
					}
				}, 1200);
				return;
			}
			if( q.indexOf("knockout_settings=1") >= 0 ) {
				var ms = new kd.ui.MenuState(game);
				game.switchTo(ms, () -> ms.tick());
				kd.ui.KFont.ensure(() -> {
					@:privateAccess ms.gotoPhase(10);
					if( q.indexOf("scrolled=1") >= 0 ) {
						@:privateAccess ms.knockoutSel = 3;
						@:privateAccess ms.knockoutScroll = 1;
						@:privateAccess ms.refreshKnockoutBasic();
					}
				});
				return;
			}
			if( q.indexOf("story_config=1") >= 0 ) {
				game.gotoStoryConfig();
				return;
			}
			if( q.indexOf("story=") >= 0 ) {
				// 调试: &story=16|17|18 直接进故事结算/ランキング/レベルアップ; &dt=2|3|4 每场队数
				var mS = ~/[?&]story=([0-9]+)/;
				if( mS.match(q) ) {
					var per = 4;
					var mD = ~/[?&]dt=([0-9]+)/;
					if( mD.match(q) ) per = Std.parseInt(mD.matched(1));
					var tn = 8;
					var mT = ~/[?&]teams=([0-9]+)/;
					if( mT.match(q) ) tn = Std.parseInt(mT.matched(1));
					kd.core.StoryDebug.setup(Std.parseInt(mS.matched(1)), per, tn);
					game.gotoDebugState(Std.parseInt(mS.matched(1)));
					return;
				}
			}
			if( q.indexOf("anteroom=1") >= 0 ) {
				// 调试: &anteroom=1 直接进准备室 (可加 &phase=0|1|2 覆盖故事状态)
				kd.core.StoryDebug.setupAnteroom();
				game.mode = 1;
				var mp = ~/[?&]phase=([0-9]+)/;
				game.storySelectPhase = mp.match(q) ? Std.parseInt(mp.matched(1)) : 2;
				if( q.indexOf("anteroom=1") >= 0 && q.indexOf("charstatus=1") >= 0 ) {
					game.storyEditIdx = 0;
					game.gotoStoryCharSelect();
					return;
				}
				if( q.indexOf("anteroom=1") >= 0 && q.indexOf("confirm=1") >= 0 ) {
					// 调试: &confirm=1 直接进 try用キャラ 确认子状态 (+2566=1)
					game.storySelectPhase = 3;
					game.storyEditIdx = 0;
					game.gotoStoryCharSelect();
					kd.core.StoryDebug.forceCharSelectConfirm = true;
					return;
				}
				game.gotoAnteroom(0, false, false);
				return;
			}
			if( q.indexOf("story_partner=1") >= 0 ) {
				kd.core.StoryDebug.setupAnteroom();
				game.mode = 1;
				game.storySelectPhase = 1;
				game.storyEditIdx = 0;
				if( q.indexOf("confirm=1") >= 0 ) kd.core.StoryDebug.forceCharSelectConfirm = true;
				game.gotoStoryCharSelect();
				return;
			}
			if( q.indexOf("savesel=1") >= 0 ) {
				// 调试: &savesel=1 存档槽界面 (mode=0 读档 / 1 存档)
				kd.core.StoryDebug.setupAnteroom();
				var mm2 = ~/[?&]smode=([0-9]+)/;
				var sm = mm2.match(q) ? Std.parseInt(mm2.matched(1)) : 0;
				var ss = new kd.ui.SaveSelectState(game, sm, false);
				game.installState(ss);
				return;
			}
			if( q.indexOf("battle=1") >= 0 ) {
				// 调试: 跳过菜单直接进战斗 (P1 vs CPU, Stage01)
				game.mode = 0;
				game.p1Char = 0;
				game.p2Char = 1;
				game.p1Pal = 0;
				game.p2Pal = 1;
				game.p2Cpu = true;
				// &stage=N: 指定场地 (调试地图读取/伤害地面)
				var ms = ~/[?&]stage=([0-9]+)/;
				if( ms.match(q) ) game.stageId = Std.parseInt(ms.matched(1));
				// &mode=N: 强制子模式 (2=生存 — 验证 HUD 生存统计块/仅槽0)
				var mm = ~/[?&]mode=([0-9]+)/;
				if( mm.match(q) ) game.mode = Std.parseInt(mm.matched(1));
				game.gotoBattle();
				return;
			}
			if( q.indexOf("anim=") >= 0 ) {
				// 调试: 动画帧查看器 (?anim=1 或 ?anim=<人物号>; &st=<序列序号1起> &tk=<tick并暂停>;
				// &fr=<帧号>[&lib=<库号0..5>] = 单帧浏览模式: 大精灵直接显示该图库帧, 脱离状态序列)
				var startChar = 0;
				var m2 = ~/anim=([0-9]+)/;
				if( m2.match(q) ) startChar = Std.parseInt(m2.matched(1)) - 1;
				var startSeq = 0;
				var m3 = ~/[?&]st=([0-9]+)/;
				if( m3.match(q) ) startSeq = Std.parseInt(m3.matched(1));
				var startTick = -1;
				var m4 = ~/[?&]tk=([0-9]+)/;
				if( m4.match(q) ) startTick = Std.parseInt(m4.matched(1));
				var startFrame = -1;
				var m5 = ~/[?&]fr=([0-9]+)/;
				if( m5.match(q) ) startFrame = Std.parseInt(m5.matched(1));
				var startLib = 0;
				var m6 = ~/[?&]lib=([0-9]+)/;
				if( m6.match(q) ) startLib = Std.parseInt(m6.matched(1));
				var viewer = new kd.ui.AnimViewerState(game, startChar, startSeq, startTick, startFrame, startLib);
				game.installState(viewer);
				return;
			}
			if( q.indexOf("flow=1") >= 0 ) {
				kd.core.FlowTest.run(game);
			}
			#end
		};
		// 资源加载失败屏: 默认字体绘制 (KFont 依赖的字体资源可能同样失败), 黑底列出缺失文件
		Assets.onLoadFail = files -> {
			var o = new h2d.Object(s2d);
			var bg = new h2d.Graphics(o);
			bg.beginFill(0x000000);
			bg.drawRect(0, 0, 320, 240);
			bg.endFill();
			var title = new h2d.Text(hxd.res.DefaultFont.get(), o);
			title.scale(0.5);
			title.x = 8; title.y = 8;
			title.textColor = 0xFF6060;
			title.text = "ASSET LOAD FAILED";
			var list = new h2d.Text(hxd.res.DefaultFont.get(), o);
			list.scale(0.5);
			list.x = 8; list.y = 24;
			list.textColor = 0xFFFFFF;
			list.text = files.slice(0, 8).join("\n") + (files.length > 8 ? "\n..." : "");
			var hint = new h2d.Text(hxd.res.DefaultFont.get(), o);
			hint.scale(0.5);
			hint.x = 8; hint.y = 214;
			hint.textColor = 0xB0B0B0;
			hint.text = "serve via http://localhost:1234/game/ (not file://)";
		};
		Assets.loadAll();
	}

	override function onResize() {
		super.onResize();
		if( s2d != null ) {
			s2d.scaleMode = Stretch(320, 240);
			s2d.checkResize();
		}
	}

	override function update(dt:Float) {
		super.update(dt);
		kd.core.InputEdge.init(); // 渲染帧层捕获按键沿 (逻辑 tick 与渲染帧解耦后必须缓冲)
		// 逻辑固定 60Hz 定步: 用真实时间戳累积 (hxd.Timer.dt 是 0.95 平滑 EMA, 不反映真实间隔),
		// 与显示刷新率无关 (144Hz 屏不再整体加速)。
		// 菜单/演出固定60Hz；GameSpeed仅在战斗逻辑内按原版跳帧。
		var now = haxe.Timer.stamp();
		var realDt = lastStamp <= 0 ? 1 / 60 : now - lastStamp;
		lastStamp = now;
		speedAcc += realDt * 60;
		if( speedAcc > 2 ) speedAcc = 2; // 卡顿后不追帧, 避免一帧内多次 tick 重放输入
		var outputFrame = speedAcc >= 1;
		if( outputFrame ) {
			speedAcc -= 1;
			if( game != null ) {
				game.advanceUiFrame(); // Once per output dispatch; skipped battle simulation still advances UI time.
				game.tick(dt);
			}
			kd.core.InputEdge.endTick();
			kd.core.UiInput.endTick(); // 手柄沿/连发基线刷新
		}
		updateFps(realDt, outputFrame);
	}

	// ---- FPS 表示 (コンフィグ ＦＰＳのひょうじ) ----
	var speedAcc:Float = 0;
	var lastStamp:Float = 0;
	var fpsAcc:Float = 0;
	var fpsFrames:Int = 0;
	var fpsValue:Int = 0;
	var fpsShown:Int = -1;
	var fpsObj:h2d.Object = null;

	function updateFps(dt:Float, outputFrame:Bool) {
		// C L62003-62016: count output dispatches regardless of ShowFPS,
		// then publish the count after strictly more than one second (no averaging).
		fpsAcc += dt;
		if( outputFrame ) {
			fpsFrames++;
			if( fpsAcc > 1 ) {
				fpsValue = fpsFrames;
				fpsFrames = 0;
				fpsAcc = 0;
			}
		}
		if( !kd.core.Config.fpsDisplay ) {
			if( fpsObj != null ) { fpsObj.remove(); fpsObj = null; }
			fpsShown = -1;
			return;
		}
		if( fpsObj != null && fpsShown == fpsValue ) return;
		KFont.ensure(() -> {
			if( !kd.core.Config.fpsDisplay ) return;
			if( fpsObj != null ) fpsObj.remove();
			// sub_47BC5A uses Font00 digits (ASCII code+15), not Font01 drawHalf.
			fpsObj = KFont.drawText(s2d, 0, 0, KFont.fw(fpsValue));
			fpsShown = fpsValue;
		});
	}

	static function main() {
		new Main();
	}
}
