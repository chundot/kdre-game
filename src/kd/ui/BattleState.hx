package kd.ui;

import kd.core.BattleScene;
import kd.gfx.Bmp2Tile;
import kd.parsers.Bmp;
import kd.res.Kd;

/**
 * BattleState — 战斗状态 (复刻原版开战呼语)。
 * System03.bmp (72x120) = 三段呼语切片: READY? / FIGHT!! / WIN!!
 * (原版战斗画面无文字倒计时, 用呼语图块)。
 */
class BattleState extends h2d.Object {

	static inline var COUNTDOWN = 120; // 2 秒 (60fps)

	var game:kd.core.Game;
	var battle:BattleScene;
	var phase:Int = 0;   // 0=READY?, 1=战斗, 2=WIN!! 等待
	var countdown:Int;
	var callout:h2d.Bitmap = null;
	var calloutTile:h2d.Tile = null;
	var wantCallout = -1; // 期望显示的呼语行 (素材未就绪时挂起, 就绪后自动补显)
	var ended = false;
	var winTeam = 0;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		// ?fast=1: 自动化截图用短倒计时
		countdown = COUNTDOWN;
		#if js
		if( js.Browser.location.search.indexOf("fast=1") >= 0 ) countdown = 12;
		#end
		Kd.load("Graphic/System03.bmp", b -> Bmp.parse(b), bmp -> {
			if( bmp != null ) calloutTile = Bmp2Tile.get("sys03", bmp, bmp.palette, 0);
		});

		battle = new BattleScene(game.stageId, game.p1Char, game.p2Char, game.p1Pal, game.p2Pal, game.p2Cpu);
		#if js
		var m = new EReg("seek=([0-9]+)", "");
		if( m.match(js.Browser.location.search) ) battle.seekTicks = Std.parseInt(m.matched(1));
		#end
		battle.mode = game.mode;
		if( game.mode == 4 ) battle.extraCpus = 6; // 七面楚歌: 1P + 7 CPU
		battle.start(game.app);
		battle.pauseLogic = true;
	}

	function showCallout(row:Int) {
		wantCallout = row;
		if( calloutTile == null ) return; // 素材未就绪: tick 中自动补显
		if( callout == null ) {
			callout = new h2d.Bitmap(calloutTile, this);
			callout.x = Std.int((320 - 72) / 2);
			callout.y = 88;
		}
		callout.tile = calloutTile.sub(0, row * 40, 72, 40);
		callout.visible = true;
	}

	public function tick() {
		// System03 异步就绪后补显挂起的呼语
		if( wantCallout >= 0 && calloutTile != null && (callout == null || !callout.visible) ) {
			var row = wantCallout;
			wantCallout = -1;
			showCallout(row);
		}
		if( phase == 0 ) {
			countdown--;
			// READY? 闪烁
			if( callout != null ) callout.visible = (countdown / 20) % 2 < 1;
			if( countdown == 60 ) showCallout(0);
			if( countdown <= 0 ) {
				phase = 1;
				showCallout(1); // FIGHT!!
				haxe.Timer.delay(() -> {
					if( callout != null && phase == 1 ) callout.visible = false;
				}, 700);
				battle.pauseLogic = false;
				battle.onDone = team -> {
					phase = 2;
					ended = true;
					winTeam = team;
					showCallout(2); // WIN!!
					haxe.Timer.delay(() -> {
						if( phase == 2 ) game.gotoResult(team);
					}, 1500);
				};
			}
		}
		// 每帧渲染同步 (pauseLogic=true 时仅同步精灵不推进逻辑,
		// 原版 READY? 阶段双方已站场显示)
		battle.tick(1 / 60);
		// 提前跳过倒计时
		if( phase == 0 && (hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER)) ) {
			countdown = 0;
		}
	}

	public function cleanup() {
		if( battle != null ) battle.dispose();
	}
}
