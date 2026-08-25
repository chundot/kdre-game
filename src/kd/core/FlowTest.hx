package kd.core;

/**
 * FlowTest — 界面流程自动推进 (URL 带 ?flow=1): 每 2 秒推进一个界面,
 * 依次 标题→菜单→选人→选场→战斗→…, 用于 headless 截图验证各状态渲染。
 */
class FlowTest {

	public static function run(game:Game) {
		trace('[FLOW] 自动流程演示开始');
		var steps = 0;
		var timer:haxe.Timer = null;
		timer = haxe.Timer.delay(() -> {
			steps++;
			trace('[FLOW] step $steps → gotoMenu');
			game.gotoMenu();
		}, 2000);

		var t2 = haxe.Timer.delay(() -> {
			steps++;
			trace('[FLOW] step $steps → gotoCharSelect');
			game.gotoCharSelect();
		}, 4000);
		var t3 = haxe.Timer.delay(() -> {
			steps++;
			trace('[FLOW] step $steps → gotoStageSelect');
			game.gotoStageSelect();
		}, 6000);
		var t4 = haxe.Timer.delay(() -> {
			steps++;
			trace('[FLOW] step $steps → gotoBattle (P1 vs CPU)');
			game.p2Cpu = true;
			game.p1Char = 0;
			game.p2Char = 1;
			game.p1Pal = 0;
			game.p2Pal = 1;
			game.gotoBattle();
		}, 8000);
		var t5 = haxe.Timer.delay(() -> {
			steps++;
			trace('[FLOW] step $steps → gotoResult(0)');
			game.gotoResult(0);
		}, 16000);
		var t6 = haxe.Timer.delay(() -> {
			steps++;
			trace('[FLOW] 完成');
		}, 18000);
	}
}