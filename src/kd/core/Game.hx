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
	// ストーリーモード プレイにんずう (原版 +11968, 相位 8 写入)
	public var storyPlayerCount:Int = 1;
	public var p1Cpu:Bool = false;
	public var p2Cpu:Bool = false;
	public var winHistory:Array<Int> = []; // 每轮获胜队伍
	// ストーリーモード 流程 (原版状态 13/14/15): 编辑玩家序号 / 状态 14 相位 (-1=legacy)
	public var storyEditIdx:Int = 0;
	public var storySelectPhase:Int = -1;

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
		// 开局直接进入标题并播放开帘动画
		kd.res.SoundBank.playBgm("Title");
		var s = new TitleState(this);
		switchTo(s, () -> s.tick());
		transPhase = 1;
		transTick = 0;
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
			var s = new kd.ui.SaveSelectState(this);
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
			kd.res.SoundBank.playBgm("Menu");
			var s = new StageSelectState(this);
			switchTo(s, () -> s.tick());
		});
	}

	public function gotoBattle() {
		transitionTo(() -> {
			var n = StringTools.lpad(Std.string(stageId), "0", 2);
			kd.res.SoundBank.playBgm("Stage" + n);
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

	/** 调试状态直接安装 (不做转场): AnimViewerState 等工具界面用 */
	public function installState(obj:h2d.Object) {
		var s = obj;
		switchTo(s, () -> (cast s : kd.ui.AnimViewerState).tick());
	}

	public function gotoAnteroom(winTeam:Int) {
		lastRoundWinTeam = winTeam;
		if( winTeam >= 0 ) winHistory.push(winTeam);
		transitionTo(() -> {
			// 原版状态 19 init sub_45DC7E L48287-48290: +13044>=3 → Loser.wav 否则 Winner.wav,
			// sub_456D33 传 (1,0) = 循环 BGM (复刻无 +13044 败北计数, 按回合胜队近似)
			kd.res.SoundBank.playBgm(winTeam == 0 ? "Winner" : "Loser");
			var s = new kd.ui.AnteroomState(this);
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