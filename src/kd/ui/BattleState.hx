package kd.ui;

import kd.core.BattleScene;

/**
 * BattleState — 战斗状态 (倒计时 3-2-1 → 战斗 → 结束回结算)。
 */
class BattleState extends h2d.Object {

	static inline var COUNTDOWN = 120; // 2 秒 (60fps)

	var game:kd.core.Game;
	var battle:BattleScene;
	var phase:Int = 0;   // 0=倒计时, 1=战斗, 2=结束等待
	var countdown = COUNTDOWN;
	var countText:h2d.Text;
	var infoText:h2d.Text;
	var ended = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;

		// 倒计时文本
		countText = UiKit.text("", 276, 160, this, 0xffcc00, 60);
		infoText = UiKit.text("", 100, 300, this, 0x9fd8ff, 20);
		countText.text = "3";
		infoText.text = "";

		battle = new BattleScene(game.stageId, game.p1Char, game.p2Char, game.p1Pal, game.p2Pal, game.p2Cpu);
		battle.mode = game.mode;
		if( game.mode == 4 ) battle.extraCpus = 6; // 七面楚歌: 1P + 7 CPU
		battle.start(game.app);
		// 战斗期间倒计时 HUD 之上? 正序: 先倒计时后战斗
		battle.pauseLogic = true;
	}

	public function tick() {
		if( phase == 0 ) {
			countdown--;
			var n = Std.int(countdown / 40) + 1;
			countText.text = n > 3 ? "" : Std.string(n);
			if( countdown <= 0 ) {
				phase = 1;
				countText.text = "FIGHT!";
				battle.pauseLogic = false;
				battle.onDone = team -> {
					phase = 2;
					ended = true;
					haxe.Timer.delay(() -> {
						if( phase == 2 ) game.gotoResult(team);
					}, 1500);
				};
			}
		}
		if( phase >= 1 && !ended ) {
			battle.tick(1 / 60);
		}
		if( phase == 2 ) {
			// 等待跳转
		}
		// 提前跳过倒计时
		if( phase == 0 && (hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER)) ) {
			countdown = 0;
		}
	}

	public function cleanup() {
		if( battle != null ) battle.dispose();
	}
}