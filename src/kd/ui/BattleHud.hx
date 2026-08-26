package kd.ui;

import kd.fighter.Fighter;
import kd.res.Assets;

/**
 * BattleHUD — 战斗 HUD (System02.bmp 原版素材)。
 * 每格: 脸图标 16x16 (y=8..23, 三态: 正常/受击/濒死) + １-８Ｐ/ＣＰＵ 标签 (y=24..31)
 * + HP 条 48x8 (y=0..7 三段配色: 白>60% / 橙>30% / 紫)。
 * 原版战斗画面本身无 HUD, 此处按 System02 素材构成调试用状态条。
 */
class BattleHud extends h2d.Object {

	static inline var BAR_W = 48;

	var slots:Array<Null<h2d.Object>> = [null, null];
	var icons:Array<h2d.Bitmap> = [];
	var bars:Array<h2d.Bitmap> = [];
	var koText:h2d.Text;
	var koTimer = 0;

	public function new(?parent:h2d.Object) {
		super(parent);
		koText = new h2d.Text(hxd.res.DefaultFont.get(), this);
		koText.text = "";
		koText.textAlign = Center;
	}

	public function addFighter(f:Fighter, slot:Int) {
		if( slot > 1 || slots[slot] != null ) return;
		var sys = Assets.system02;
		var root = new h2d.Object(this);
		var right = slot == 1;
		// 布局: [脸图标 16][标签 ≤24][HP 条 48] 共 ≤90px
		var barX = 40;
		var totalW = barX + BAR_W;
		root.x = right ? 320 - 6 - totalW : 6;
		root.y = 4;
		if( sys != null ) {
			var icon = new h2d.Bitmap(sys.sub(48, 8, 16, 16), root);
			icon.x = 0;
			icon.y = 0;
			icons.push(icon);
			// 标签: １Ｐ/２Ｐ (数字 y=24 行 x=i*8, Ｐ x=64) / ＣＰＵ (x=72, 24px)
			var isCpu = f.brain != null;
			if( isCpu ) {
				var lb = new h2d.Bitmap(sys.sub(72, 24, 24, 8), root);
				lb.x = 16;
				lb.y = 4;
			} else {
				var d = f.playerIdx >= 0 && f.playerIdx < 8 ? f.playerIdx : 0;
				var l1 = new h2d.Bitmap(sys.sub(d * 8, 24, 8, 8), root);
				l1.x = 16;
				l1.y = 4;
				var l2 = new h2d.Bitmap(sys.sub(64, 24, 8, 8), root);
				l2.x = 24;
				l2.y = 4;
			}
			var bar = new h2d.Bitmap(sys.sub(0, 0, BAR_W, 8), root);
			bar.x = barX;
			bar.y = 4;
			bars.push(bar);
		} else {
			var g = new h2d.Graphics(root);
			g.beginFill(0x000000, 0.6);
			g.drawRect(0, 0, totalW, 16);
			g.endFill();
			var bar = new h2d.Bitmap(h2d.Tile.fromColor(BAR_W, 8, 0xff22cc44), root);
			bar.x = barX;
			bar.y = 4;
			bars.push(bar);
		}
		// 名字 (调试用小字)
		var t = new h2d.Text(hxd.res.DefaultFont.get(), root);
		t.text = f.name;
		t.x = barX;
		t.y = 13;
		t.scaleX = 0.5;
		t.scaleY = 0.5;
		slots[slot] = root;
	}

	public function refresh(fighters:Array<Fighter>, screenXs:Array<Int>) {
		var sys = Assets.system02;
		for( i in 0...slots.length ) {
			if( slots[i] == null || i >= fighters.length ) continue;
			var f = fighters[i];
			var pct = f.maxHp > 0 ? f.hp / f.maxHp : 0;
			if( pct < 0 ) pct = 0;
			var bar = bars[i];
			if( sys != null ) {
				// HP 条配色: 白 (>60%) / 橙 (>30%) / 紫, 取 System02 y=0 行三段
				var cx = pct > 0.6 ? 0 : (pct > 0.3 ? 48 : 96);
				bar.tile = sys.sub(cx, 0, Std.int(BAR_W * pct), 8);
				// 脸图标三态
				if( i < icons.length ) {
					var ix = pct > 0.6 ? 48 : (pct > 0.3 ? 64 : 80);
					icons[i].tile = sys.sub(ix, 8, 16, 16);
				}
			} else {
				bar.tile = h2d.Tile.fromColor(Std.int(BAR_W * pct), 8, pct > 0.3 ? 0xff22cc44 : 0xffcc2222);
			}
		}
		if( koTimer > 0 ) {
			koTimer--;
			if( koTimer == 0 ) koText.text = "";
		}
	}

	public function showKo(name:String) {
		koText.text = name + " KO!";
		koText.x = 160 - koText.textWidth / 2;
		koText.y = 60;
		koTimer = 120;
	}
}
