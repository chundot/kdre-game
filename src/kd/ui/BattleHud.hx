package kd.ui;

import kd.fighter.Fighter;

/**
 * BattleHUD — 简易战斗 HUD: 双方血条 + 队名 + KO 横幅。
 * (原版战斗刻意无 HUD, 这里为复刻模式流程保留极简血条供调试; 阶段5可隐藏)
 */
class BattleHud extends h2d.Object {

	var bars:Array<h2d.Graphics> = [];
	var labels:Array<h2d.Text> = [];
	var koText:h2d.Text;
	var koTimer = 0;

	public function new(?parent:h2d.Object) {
		super(parent);
		koText = new h2d.Text(hxd.res.DefaultFont.get(), this);
		koText.text = "";
		koText.textAlign = Center;
	}

	public function addFighter(f:Fighter, screenX:Int) {
		var g = new h2d.Graphics(this);
		// 背景条
		g.beginFill(0x000000, 0.6);
		g.drawRect(screenX, 8, 260, 14);
		g.endFill();
		g.lineStyle(1, 0xffffff, 0.8);
		g.drawRect(screenX, 8, 260, 14);
		bars.push(g);

		var t = new h2d.Text(hxd.res.DefaultFont.get(), this);
		t.text = f.name;
		t.x = screenX + 4;
		t.y = 24;
		labels.push(t);
	}

	public function refresh(fighters:Array<Fighter>, screenXs:Array<Int>) {
		var i = 0;
		for( f in fighters ) {
			if( i >= bars.length ) break;
			var g = bars[i];
			var pct = f.maxHp > 0 ? f.hp / f.maxHp : 0;
			if( pct < 0 ) pct = 0;
			// 重画填充 (清除旧矩形顶部)
			// 简单: 用矩形 13 高的区域重绘
			g.clear();
			g.beginFill(0x000000, 0.6);
			g.drawRect(screenXs[i], 8, 260, 14);
			g.endFill();
			var col = pct > 0.3 ? 0x22cc44 : 0xcc2222;
			g.beginFill(col, 0.9);
			g.drawRect(screenXs[i] + 1, 9, (260 - 2) * pct, 12);
			g.endFill();
			g.lineStyle(1, 0xffffff, 0.8);
			g.drawRect(screenXs[i], 8, 260, 14);
			i++;
		}
	}

	public function showKo(name:String) {
		koText.text = name + " KO!";
		koText.x = 320 - koText.textWidth / 2;
		koText.y = 100;
		koTimer = 120;
	}

	override function sync(ctx:h2d.RenderContext) {
		super.sync(ctx);
	}
}