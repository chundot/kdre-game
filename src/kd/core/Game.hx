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

	// 跨状态数据
	public var mode:Int = 0;            // 0=对战 1=故事 2=生存 3=胜抜き 4=七面楚歌
	public var stageId:Int = 1;
	public var p1Char:Int = 0;
	public var p2Char:Int = 1;
	public var p1Pal:Int = 0;
	public var p2Pal:Int = 1;
	public var p1Type:Int = 0;
	public var p2Type:Int = 0;
	public var p1Cpu:Bool = false;
	public var p2Cpu:Bool = false;
	public var winHistory:Array<Int> = []; // 每轮获胜队伍

	public function new(app:hxd.App) {
		this.app = app;
		s2d = app.s2d;
		root = new h2d.Object();
		s2d.addChild(root);
		UiKit.ensureFont();
		gotoTitle();
	}

	public function tick(dt:Float) {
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

	// ---------- 状态转移 ----------

	public function gotoTitle() {
		kd.res.SoundBank.playBgm("Title");
		var s = new TitleState(this);
		switchTo(s, () -> s.tick());
	}

	public function gotoMenu() {
		kd.res.SoundBank.playBgm("Menu");
		var s = new MenuState(this);
		switchTo(s, () -> s.tick());
	}

	public function gotoCharSelect() {
		kd.res.SoundBank.playBgm("CharSel");
		var s = new CharSelectState(this);
		switchTo(s, () -> s.tick());
	}

	public function gotoStageSelect() {
		kd.res.SoundBank.playBgm("Menu");
		var s = new StageSelectState(this);
		switchTo(s, () -> s.tick());
	}

	public function gotoBattle() {
		var n = StringTools.lpad(Std.string(stageId), "0", 2);
		kd.res.SoundBank.playBgm("Stage" + n);
		var s = new BattleState(this);
		switchTo(s, () -> s.tick());
	}

	public function gotoResult(winTeam:Int) {
		var s = new ResultState(this, winTeam);
		switchTo(s, () -> s.tick());
	}

	public var demoName = "Opening";

	public function gotoDemo(?name:String) {
		if( name != null ) demoName = name;
		var p = new DemoPlayer(demoName);
		p.onDone = () -> gotoTitle();
		switchTo(p, () -> p.tick());
		p.loadAndStart();
	}
}