package kd.core;

import kd.ui.UiKit;
import kd.ui.TitleState;
import kd.ui.MenuState;
import kd.ui.CharSelectState;
import kd.ui.StageSelectState;
import kd.ui.BattleState;
import kd.ui.ResultState;
import kd.ui.DemoPlayer;

/**
 * Game — 外层状态机 (对应 KD.exe sub_443059 的 27 态调度)。
 * 复刻流程: 标题 → 菜单(模式) → 选人 → 选场 → 倒计时 → 战斗 → 结算 → 循环。
 */
class Game {

	public var app:hxd.App;
	public var root:h2d.Object;
	public var s2d:h2d.Scene;

	var stateObj:h2d.Object = null;
	var stateTick:Void->Void = null;

	// UI 切换黑幕动效 (复刻 KD.exe sub_4532F2 左右开合黑幕)
	var transPhase:Int = 0; // 0=None, 1=Opening (开帘), 2=Closing (关帘)
	var transTick:Int = 0;
	var transNext:Void->Void = null;
	var curtainRoot:h2d.Object;
	var curtainLeft:h2d.Bitmap;
	var curtainRight:h2d.Bitmap;

	// 跨状态数据
	public var mode:Int = 0;            // 0=对战 1=故事 2=生存 3=胜抜き 4=七面楚歌
	public var stageId:Int = 1;
	public var p1Char:Int = 0;
	public var p2Char:Int = 1;
	public var p1Pal:Int = 0;
	public var p2Pal:Int = 1;
	public var p1Type:Int = 0;
	public var p2Type:Int = 0;
	// バトルモード チームせってい (原版 byte_4B9985/86/87): 参加人数 2..8 / 玩家数 / CPU数
	public var participants:Int = 4;
	public var players:Int = 1;
	public var cpus:Int = 3;
	/** バトル向导跨状态数据：队容量/人类所属队，以及选人页写入的全部场内槽。 */
	public var battleTeamSizes:Array<Int> = [2, 2];
	public var battlePlayerTeams:Array<Int> = [0];
	public var battleChars:Array<Int> = [];
	public var battlePals:Array<Int> = [];
	public var battleTypes:Array<Int> = [];
	public var battleTeams:Array<Int> = [];
	/** 每个 Battle 槽的控制者：0..3=PlayerInput，-1=CPU。 */
	public var battleControllers:Array<Int> = [];
	public var battleHps:Array<Int> = [];
	public var battleWeapons:Array<Int> = [];    // かちぬき候补 +10 持武继承 (0=无, wtype+1)
	public var battleWeaponDurs:Array<Int> = []; // かちぬき候补 +11 耐久 (+190 低字节)
	public var knockout:KnockoutData = new KnockoutData();
	public var survivalDifficulty:Int = 0;
	public var survivalStreak:Int = 0;
	public var survivalNewRecord:Bool = false;
	// ストーリーモード プレイにんずう (原版 +11968, 相位 8 写入)
	public var storyPlayerCount:Int = 1;
	public var p1Cpu:Bool = false;
	public var p2Cpu:Bool = false;
	public var winHistory:Array<Int> = []; // 每轮获胜队伍
	// ストーリーモード 流程 (原版状态 13/14/15): 编辑玩家序号 / 状态 14 相位 (-1=legacy)
	public var storyEditIdx:Int = 0;
	public var storySelectPhase:Int = -1;

	/** 人数向导开始时恢复原版的两队顺序均分。 */
	public function resetBattleTeams() {
		var left = Std.int(participants / 2);
		battleTeamSizes = [left, participants - left];
		battlePlayerTeams = [];
		var p = 0;
		for( t in 0...battleTeamSizes.length ) {
			for( _ in 0...battleTeamSizes[t] ) {
				if( p >= players ) break;
				battlePlayerTeams.push(t);
				p++;
			}
		}
	}

	public function setBattleTeams(sizes:Array<Int>, humanTeams:Array<Int>) {
		battleTeamSizes = sizes.copy();
		battlePlayerTeams = humanTeams.copy();
	}

	/** 将人类所属队与队容量展开为全部 2..8 个场内槽的队伍号。 */
	public function resolveBattleTeams():Array<Int> {
		var sizes = battleTeamSizes.copy();
		var total = 0;
		for( size in sizes ) total += size;
		if( sizes.length < 2 || total != participants ) {
			var left = Std.int(participants / 2);
			sizes = [left, participants - left];
		}
		var remaining = sizes.copy();
		var out:Array<Int> = [];
		for( p in 0...players ) {
			var requested = p < battlePlayerTeams.length ? battlePlayerTeams[p] : -1;
			var team = requested >= 0 && requested < remaining.length && remaining[requested] > 0 ? requested : -1;
			if( team < 0 ) {
				for( t in 0...remaining.length ) if( team < 0 && remaining[t] > 0 ) team = t;
			}
			if( team < 0 ) team = 0;
			out.push(team);
			remaining[team]--;
		}
		while( out.length < participants ) {
			var team = -1;
			for( t in 0...remaining.length ) if( team < 0 && remaining[t] > 0 ) team = t;
			if( team < 0 ) team = out.length % sizes.length;
			out.push(team);
			remaining[team]--;
		}
		return out;
	}

	public function battleTeamHasPlayer(team:Int):Bool {
		for( p in 0...players ) if( p < battleTeams.length && battleTeams[p] == team ) return true;
		return false;
	}

	public function new(app:hxd.App) {
		this.app = app;
		s2d = app.s2d;
		root = new h2d.Object();
		s2d.addChild(root);

		// 黑幕图层位于顶层
		curtainRoot = new h2d.Object();
		s2d.addChild(curtainRoot);
		curtainLeft = new h2d.Bitmap(h2d.Tile.fromColor(0x000000, 1, 240, 1.0), curtainRoot);
		curtainRight = new h2d.Bitmap(h2d.Tile.fromColor(0x000000, 1, 240, 1.0), curtainRoot);
		curtainLeft.visible = false;
		curtainRight.visible = false;

		UiKit.ensureFont();
		// 原版开机 = 外层状态机状态 1: Demo\Opening.txt 开场演示 (sub_456FC8, 2003 白底卡 + 开幕动画)
		// → 完了/确认键跳过 (sub_476DC7) → sub_4571BB → 状态 2 标题 (docs/logic.md §6.1, resref §4)。
		// 调试 query (battle=/menu=/demo=/anim=/flow=) 保持旧直达路径, 不播开场
		var bootQ = #if js js.Browser.location.search #else "" #end;
		var debugBoot = bootQ.indexOf("battle=") >= 0 || bootQ.indexOf("menu=") >= 0
			|| bootQ.indexOf("demo=") >= 0 || bootQ.indexOf("anim=") >= 0 || bootQ.indexOf("flow=") >= 0
			|| bootQ.indexOf("anteroom=") >= 0 || bootQ.indexOf("savesel=") >= 0;
		if( debugBoot ) {
			kd.res.SoundBank.playBgm("Title");
			var s = new TitleState(this);
			switchTo(s, () -> s.tick());
			transPhase = 1;
			transTick = 0;
		} else {
			var p = new kd.ui.DemoPlayer("Opening");
			p.onDone = () -> gotoTitle();
			switchTo(p, () -> p.tick());
			p.loadAndStart();
			transPhase = 1;
			transTick = 0;
		}
	}

	public function inTransition():Bool return transPhase != 0;

	public function tick(dt:Float) {
		// 执行黑幕开合动效 (sub_4532F2)
		if( transPhase != 0 ) {
			var k = (transTick >= 3 && transTick <= 10) ? Std.int(transTick / 2) + 4 : (2 * transTick);
			if( transPhase == 2 ) {
				// 关帘: 左右两端黑条向中心汇聚
				var w = 20 * k;
				curtainLeft.visible = true;
				curtainRight.visible = true;
				curtainLeft.x = 0;
				curtainLeft.scaleX = w;
				curtainRight.x = 320 - w;
				curtainRight.scaleX = w;
				transTick++;
				if( transTick >= 10 ) {
					// 关帘完成，切换状态并启动开帘
					if( transNext != null ) {
						var cb = transNext;
						transNext = null;
						cb();
					}
					transPhase = 1;
					transTick = 0;
				}
			} else if( transPhase == 1 ) {
				// 开帘: 中心向两侧退开
				var leftW = 160 - 20 * k;
				if( leftW <= 0 ) {
					curtainLeft.visible = false;
					curtainRight.visible = false;
					transPhase = 0;
				} else {
					curtainLeft.visible = true;
					curtainRight.visible = true;
					curtainLeft.x = 0;
					curtainLeft.scaleX = leftW;
					curtainRight.x = 160 + 20 * k;
					curtainRight.scaleX = leftW;
					transTick++;
					if( transTick >= 10 ) {
						curtainLeft.visible = false;
						curtainRight.visible = false;
						transPhase = 0;
					}
				}
			}
		}

		if( stateTick != null ) stateTick();
	}

	public function switchTo(obj:h2d.Object, tick:Void->Void) {
		if( stateObj != null ) {
			var f = Reflect.field(stateObj, "cleanup");
			if( f != null ) Reflect.callMethod(stateObj, f, []);
			stateObj.remove();
		}
		stateObj = obj;
		stateTick = tick;
		root.addChild(stateObj);
	}

	/**
	 * 带原版左右黑幕动效的状态切换
	 */
	public function transitionTo(createNext:Void->Void) {
		if( transPhase == 2 ) return; // 正在关帘中
		transPhase = 2;
		transTick = 0;
		transNext = createNext;
	}

	// ---------- 状态转移 ----------

	public function gotoTitle() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Title");
			var s = new TitleState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoMenu() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new MenuState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoConfig() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new kd.ui.ConfigState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoSaveSelect() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new kd.ui.SaveSelectState(this, 0, false);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoStorySave(endingEntry:Bool) {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new kd.ui.SaveSelectState(this, 1, endingEntry);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoStoryConfig() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new kd.ui.StoryConfigState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoStoryCharSelect() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("CharSel");
			var s = new kd.ui.StoryCharSelectState(this);
			switchTo(s, () -> s.tick());
		});
	}

	/** 状态 13 オリジナルキャラエディット (sub_457930/sub_457F11) */
	public function gotoStoryEdit(editIdx:Int) {
		this.storyEditIdx = editIdx;
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new kd.ui.CharCreateState(this, editIdx);
			switchTo(s, () -> s.tick());
		});
	}

	/** 状态 15 くみあわせひょう (sub_45B8F5/sub_45BDE8) */
	public function gotoMatchup() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new kd.ui.MatchupState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoStoryResult(winTeam:Int) {
		lastRoundWinTeam = winTeam;
		transitionTo(() -> {
			kd.res.SoundBank.playBgm(winTeam == 0 ? "Winner" : "Loser");
			var s = new kd.ui.StoryResultState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoStoryRanking(viewOnly:Bool) {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new kd.ui.StoryRankingState(this, viewOnly);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoStoryLevelUp() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new kd.ui.StoryLevelUpState(this);
			switchTo(s, () -> s.tick());
		});
	}

	/** 调试: ?story=16|17|18 直接安装故事结算三状态 (跳过转场, 便于截图核对布局)。 */
	public function gotoDebugState(state:Int) {
		lastRoundWinTeam = 0;
		var install = () -> {
			kd.res.SoundBank.playBgm("Menu");
			switch( state ) {
				case 17:
					var s = new kd.ui.StoryRankingState(this, false);
					switchTo(s, () -> s.tick());
				case 18:
					var s = new kd.ui.StoryLevelUpState(this);
					switchTo(s, () -> s.tick());
				default:
					var s = new kd.ui.StoryResultState(this);
					switchTo(s, () -> s.tick());
			}
		};
		if( inTransition() ) { install(); return; }
		transitionTo(install);
	}

	static function demoBaseName(name:String):String {
		var n = StringTools.replace(name, "\\", "/");
		var slash = n.lastIndexOf("/");
		if( slash >= 0 ) n = n.substr(slash + 1);
		if( StringTools.endsWith(n.toLowerCase(), ".txt") ) n = n.substr(0, n.length - 4);
		return n;
	}

	/** 播放故事演示，并自动追随 NextDemoFileName 直到脚本链结束。 */
	public function playStoryDemo(name:String, onDone:Void->Void) {
		var base = demoBaseName(name);
		transitionTo(() -> {
			var p = new DemoPlayer(base, kd.core.StoryData.demoVars);
			p.onDone = onDone;
			p.onNextDemo = next -> playStoryDemo(demoBaseName(next), onDone);
			switchTo(p, () -> p.tick());
			p.loadAndStart();
		});
	}

	/** 18..20 回合直接进入 C 侧 setup1..4 特殊战，不再生成普通联赛抽签。 */
	public function startStoryFinalBattle(setup:Int) {
		kd.core.StoryData.prepareFinalBattle(setup);
		mode = 1;
		stageId = 8;
		p2Cpu = kd.core.StoryData.editMode != 2;
		gotoBattle();
	}

	function finishStoryEnding(demo:String) {
		playStoryDemo(demo, () -> {
			kd.core.StoryData.completeEnding();
			gotoStorySave(true);
		});
	}

	/** 状态12后的故事专用路由：联赛进16，最终章按胜负进入升级/演示/结局。 */
	public function resolveStoryBattle(winTeam:Int) {
		var S = kd.core.StoryData;
		if( S.round <= 17 ) {
			gotoStoryResult(winTeam);
			return;
		}
		if( winTeam != 0 ) {
			// 原版 sub_45DC7E L48268-48273: 若输给普通美铃 (finalSetup==3 且 BossType==1)，强制 pitCount=7 并退回第 17 回合
			if( S.round == 18 && S.finalSetup == 3 && S.finalBossTypes.length > 0 && S.finalBossTypes[0] == 1 ) {
				S.pitCount = 7;
				S.round = 17;
			}
			if( S.calculateExperience() ) gotoStoryLevelUp(); else gotoAnteroom(winTeam);
			return;
		}
		switch( S.round ) {
			case 18:
				var cBoss = S.finalBossTypes.length > 0 ? S.finalBossTypes[0] : 0;
				if( S.finalSetup == 3 && cBoss == 1 ) {
					playStoryDemo("Misuzu_End", () -> finishStoryEnding("Ending01"));
				} else {
					S.seedTigerDemoVars();
					playStoryDemo("TigerDemo03", () -> {
						if( S.demoVars[7] == 1 ) { S.round = 20; startStoryFinalBattle(4); }
						else if( S.demoVars[3] < 0 ) finishStoryEnding("Ending01");
						else { S.round = 19; startStoryFinalBattle(2); }
					});
				}
			case 19: finishStoryEnding("Ending01");
			case 20: finishStoryEnding("DD_EndDemo");
			default: gotoMenu();
		}
	}

	public function gotoCharCreate() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new kd.ui.CharCreateState(this, 0);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoCharSelect() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("CharSel");
			var s = new CharSelectState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoStageSelect() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("CharSel"); // 原版状态 9 init 播 CharSel.wav 循环 (L43281)
			var s = new StageSelectState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoKnockoutTeamSelect() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new kd.ui.KnockoutTeamSelectState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoKnockoutStagePlan() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("Menu");
			var s = new kd.ui.KnockoutStagePlanState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoKnockoutLineup() {
		transitionTo(() -> {
			kd.res.SoundBank.playBgm("undoukai_charsel"); // 状态23 init L54653
			var s = new kd.ui.KnockoutLineupState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoKnockoutRoundResult() {
		transitionTo(() -> {
			var s = new kd.ui.KnockoutRoundResultState(this); // BGM: CheerGirls (状态24 init L55593)
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoKnockoutFinal() {
		transitionTo(() -> {
			var s = new kd.ui.KnockoutFinalState(this); // BGM: 状态25 自管 (帧260 KK_Result1 → 帧500 KK_Result2)
			switchTo(s, () -> s.tick());
		});
	}

	public function playKnockoutEnd() {
		// 状态27入口 C 层直播 KK_End.wav 循环 (sub_473CFA L56844, a3=1); 脚本无 BgmFileName 声明
		kd.res.SoundBank.playBgm("KK_End");
		playStoryDemo("KK_End", () -> gotoTitle());
	}

	public function gotoBattle() {
		transitionTo(() -> {
			var n = StringTools.lpad(Std.string(stageId), "0", 2);
			// C sub_44508E L38879-38896: 故事模式 (+116==0 ↔ remake mode==1) 且
			// byte_4B9984 (=sub_462BA9 编成 setup 号直写, 复刻 StoryData.finalSetup) ∈{2,3,4}
			// → Boss02/Boss03/DoubleDragon.wav; 其余 (含 setup1) 一律舞台曲
			var bgm = "Stage" + n;
			if( mode == 1 ) {
				switch( kd.core.StoryData.finalSetup ) {
					case 2: bgm = "Boss02";
					case 3: bgm = "Boss03";
					case 4: bgm = "DoubleDragon";
					default:
				}
			}
			kd.res.SoundBank.playBgm(bgm);
			var s = new BattleState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoResult(winTeam:Int) {
		transitionTo(() -> {
			var s = new ResultState(this, winTeam);
			switchTo(s, () -> s.tick());
		});
	}

	// ---- 回合结算/准备室 (原版状态 18/19, sub_45DC7E/sub_45E773) ----
	public var lastRoundWinTeam:Int = 0;

	/** 调试状态直接安装 (不做转场): AnimViewerState / SaveSelectState 等工具界面用 */
	public function installState(obj:h2d.Object) {
		var s = obj;
		switchTo(s, () -> (cast s : Dynamic).tick());
	}

	/**
	 * 进准备室 (原版状态 19 init sub_45DC7E)。
	 * @param messages false = 从 きろく(20)/キャラステータス(14)/调试 进入 → +13101 恒 0, 跳过提示页直接菜单;
	 *                 true  = 从战斗结算链 (16/17/18) 进入 → 按回合数出提示页。
	 */
	public function gotoAnteroom(winTeam:Int, recordWin:Bool = true, ?messages:Bool = true) {
		lastRoundWinTeam = winTeam;
		if( recordWin && winTeam >= 0 ) winHistory.push(winTeam);
		transitionTo(() -> {
			// 原版 L48287-48290: +13044 >= 3 (玩家队名次 = 败退) → Loser.wav, 否则 Winner.wav。
			// 名次经存档持久化 (S.playerRank), 读档后同样正确。
			var rank = mode == 1 ? kd.core.StoryData.playerRoundRank() : (winTeam == 0 ? 1 : 3);
			kd.res.SoundBank.playBgm(rank >= 3 ? "Loser" : "Winner");
			var s = new kd.ui.AnteroomState(this, messages);
			switchTo(s, () -> s.tick());
		});
	}

	public var demoName = "Opening";

	public function gotoDemo(?name:String) {
		if( name != null ) demoName = name;
		transitionTo(() -> {
			var p = new DemoPlayer(demoName);
			p.onDone = () -> gotoTitle();
			switchTo(p, () -> p.tick());
			p.loadAndStart();
		});
	}
}
