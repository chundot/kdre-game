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
		// 背景条 (320 宽原生画面: 双条并排 140px)
		g.beginFill(0x000000, 0.6);
		g.drawRect(screenX, 4, 140, 10);
		g.endFill();
		g.lineStyle(1, 0xffffff, 0.8);
		g.drawRect(screenX, 4, 140, 10);
		bars.push(g);

		var t = new h2d.Text(hxd.res.DefaultFont.get(), this);
		t.text = f.name;
		t.x = screenX + 4;
		t.y = 16;
		t.scaleX = 0.5;
		t.scaleY = 0.5;
		labels.push(t);
	}

	public function refresh(fighters:Array<Fighter>, screenXs:Array<Int>) {
		var i = 0;
		for( f in fighters ) {
			if( i >= bars.length ) break;
			var g = bars[i];
			var pct = f.maxHp > 0 ? f.hp / f.maxHp : 0;
			if( pct < 0 ) pct = 0;
			g.clear();
			g.beginFill(0x000000, 0.6);
			g.drawRect(screenXs[i], 4, 140, 10);
			g.endFill();
			var col = pct > 0.3 ? 0x22cc44 : 0xcc2222;
			g.beginFill(col, 0.9);
			g.drawRect(screenXs[i] + 1, 5, (140 - 2) * pct, 8);
			g.endFill();
			g.lineStyle(1, 0xffffff, 0.8);
			g.drawRect(screenXs[i], 4, 140, 10);
			i++;
		}
	}

	public function showKo(name:String) {
		koText.text = name + " KO!";
		koText.x = 160 - koText.textWidth / 2;
		koText.y = 60;
		koTimer = 120;
	}

	override function sync(ctx:h2d.RenderContext) {
		super.sync(ctx);
	}
}