package kd.ui;

/**
 * MenuState — 模式选择菜单 (对应原版 5 模式 + 设置)。
 */
class MenuState extends h2d.Object {

	static final ITEMS = [
		"对战模式  (バトルゲーム)",
		"故事模式  (ストーリー)",
		"生存模式  (サバイバル)",
		"勝抜き格闘  (かちぬき)",
		"七面楚歌  (しちめんそか)",
		"键位设置  (コンフィグ)",
		"演示播放  (デモ)"
	];
	static final DESCS = [
		"自由设定人数与条件的对战",
		"原创角色挑战格斗大会, 自动成长",
		"车轮战, 目标 100 人斩",
		"多队积分联赛",
		"隐藏模式: 1 对 7 群殴",
		"查看/修改按键 (默认: P1 方向键+J拳K踢L防)"
	];

	var game:kd.core.Game;
	var sel = 0;
	var cursor:h2d.Graphics;
	var desc:h2d.Text;
	var prevKey = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;

		var title = UiKit.text("=== モード選択 ===", 120, 40, this, 0xffcc00, 24);
		for( i in 0...ITEMS.length ) {
			UiKit.text(ITEMS[i], 130, 130 + i * 34, this, 0xffffff, 20);
		}
		cursor = UiKit.cursor(this, 100, 136);
		desc = UiKit.text("", 130, 130 + ITEMS.length * 34 + 20, this, 0x9fd8ff, 18);
		updateDesc();
	}

	function updateDesc() {
		desc.text = DESCS[sel];
		cursor.y = 136 + sel * 34;
	}

	public function tick() {
		// 上下
		if( hxd.Key.isPressed(hxd.Key.UP) || hxd.Key.isPressed(hxd.Key.W) ) {
			sel = (sel + ITEMS.length - 1) % ITEMS.length;
			updateDesc();
		}
		if( hxd.Key.isPressed(hxd.Key.DOWN) || hxd.Key.isPressed(hxd.Key.S) ) {
			sel = (sel + 1) % ITEMS.length;
			updateDesc();
		}
		// 确认
		if( hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER) ) {
			switch( sel ) {
				case 0: // 对战
					game.mode = 0;
					game.p2Cpu = false;
					game.gotoCharSelect();
				case 1: // 故事
					game.mode = 1;
					game.p2Cpu = true;
					game.gotoCharSelect();
				case 2: // 生存
					game.mode = 2;
					game.p2Cpu = true;
					game.gotoCharSelect();
				case 3: // 勝抜き
					game.mode = 3;
					game.p2Cpu = true;
					game.gotoCharSelect();
				case 4: // 七面楚歌 (隐藏模式直接进入)
					game.mode = 4;
					game.p2Cpu = true;
					game.gotoCharSelect();
				case 5: // 键位设置
					showHelp();
				case 6: // 演示
					game.gotoDemo();
				default:
			}
		}
		if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
			game.gotoTitle();
		}
	}

	var helpShown = false;

	function showHelp() {
		helpShown = !helpShown;
		if( helpShown ) {
			desc.text = "P1: 方向键↑↓←→  J=拳(确认)  K=踢(取消)  L=防御  Enter=开始\n"
				+ "P2: WASD  F=拳  G=踢  H=防御  Shift=开始\n"
				+ "A+B=跳  A+C=投  双击方向=冲刺  (按 K 返回)";
		} else {
			updateDesc();
		}
	}
}