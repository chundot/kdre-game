package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.parsers.Bmp;
import kd.parsers.StageData;
import kd.res.Assets;
import kd.res.Kd;

/**
 * 状态 21：かちぬきかくとう 地图选择 (严格复刻 KD.exe.c sub_4737C8 L56708-56830 与图 2)。
 * - 顶部标题窗 (14, 0, 12, 3): 「ステージセレクト」
 * - 左侧轮次窗 (1, 4, 18, 2*rounds+1): 列表展示 1..N 回战，光标指示当前轮，已选显示场地名
 * - 右侧预览窗 (20, 4, 19, 10):
 *   - 选关中: 显示关卡名称与 32x32 缩略图（0 为 StageSelect.bmp 问号块，1..13 为各关预览图）
 *   - 全选完: 显示「ＥＮＤ」与「Ａボタンでおわる」
 * - 底部说明 (24, 208): 0 显示「ランダムで　ステージが　せんたくされます」，1..13 显示各关说明
 */
class KnockoutStagePlanState extends h2d.Object {

	static final ITEMS = 14; // 0 = ランダム, 1..13 = Stage01..13
	var game:kd.core.Game;
	var built = false;
	var stageIdx = 0;
	var locked = 0;
	var thumbs:Array<h2d.Tile> = [];
	var names:Array<String> = [];
	var helps:Array<String> = [];
	var dyn:h2d.Object;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		locked = game.knockout.stagePlan.length;
		if( locked > 0 ) stageIdx = game.knockout.stagePlan[locked - 1];
		KFont.ensure(() -> build());
	}

	function p2(n:Int):String return StringTools.lpad(Std.string(n), "0", 2);

	function build() {
		if( built ) return;
		built = true;

		// 1. 底图
		UiKit.menuBackground(this);

		// 2. 顶部标题窗 (14, 0, 12, 3) (KD.exe.c L56725)
		UiKit.menuWindowTiles(this, 14, 0, 12, 3, false);
		KFont.drawText(this, 128, 8, "ステージセレクト");

		names[0] = "ランダム";
		helps[0] = "ランダムで　ステージが　せんたくされます";

		// 预载 StageSelect.bmp 问号
		if( Assets.stageSelectTile != null ) {
			thumbs[0] = Assets.stageSelectTile.sub(32, 0, 32, 32);
		} else {
			Kd.load("Graphic/StageSelect.bmp", b -> Bmp.parse(b), bmp -> {
				if( bmp != null ) {
					var t = Bmp2Tile.get("stageselect", bmp, bmp.palette, 0);
					thumbs[0] = t.sub(32, 0, 32, 32);
					if( stageIdx == 0 ) refresh();
				}
			});
		}

		for( i in 1...ITEMS ) {
			var idx = i;
			names[idx] = "ステージ　" + KFont.fw(idx);
			helps[idx] = "";
			Kd.load('Stage/Stage${p2(idx)}_Select.bmp', b -> Bmp.parse(b), bmp -> {
				if( bmp == null ) return;
				var t = Bmp2Tile.get('sel${idx}', bmp, bmp.palette, -1);
				thumbs[idx] = t;
				if( idx == stageIdx ) refresh();
			});
			Kd.loadText('Stage/Stage${p2(idx)}_data.txt', t -> {
				if( t == null ) return;
				var info = StageData.parseInfo(idx, t);
				names[idx] = info.name;
				helps[idx] = info.help;
				if( idx == stageIdx ) refresh();
			});
		}

		dyn = new h2d.Object(this);
		refresh();
	}

	function refresh() {
		dyn.removeChildren();
		var d = game.knockout;
		var rounds = d.gameCount;

		// 1. 左侧窗口: (1, 4, 18, 2 * rounds + 1) (KD.exe.c L56727)
		UiKit.menuWindowTiles(dyn, 1, 4, 18, 2 * rounds + 1, false);
		for( i in 0...rounds ) {
			var y = 16 * i + 40;
			if( i == locked ) {
				// 当前待选轮次显示光标 (KD.exe.c L56733 asc_4B3D68 = ">>" -> glyph 54)
				KFont.drawText(dyn, 16, y, ">>");
			} else {
				KFont.drawText(dyn, 16, y, Std.string(i + 1));
			}

			if( i < locked ) {
				// 已确定的轮次显示关卡名称 (KD.exe.c L56742-56762)
				var st = d.stagePlan[i];
				var sName = (st >= 0 && st < names.length) ? names[st] : "ランダム";
				KFont.drawText(dyn, 32, y, sName);
			}
		}

		// 2. 右侧窗口: (20, 4, 19, 10) (KD.exe.c L56765)
		UiKit.menuWindowTiles(dyn, 20, 4, 19, 10, false);
		if( locked >= rounds ) {
			// 全部轮次选满 (KD.exe.c L56768-56769)
			KFont.drawText(dyn, 188, 52, "ＥＮＤ");
			KFont.drawText(dyn, 168, 80, "Ａボタンでおわる");
		} else {
			// 关卡名称居中 (KD.exe.c L56795)
			var curName = (stageIdx >= 0 && stageIdx < names.length) ? names[stageIdx] : "ランダム";
			var len = curName.length;
			KFont.drawText(dyn, 236 - 4 * len, 40, curName);

			// 32x32 缩略图 (KD.exe.c L56801-56814)
			var tile = thumbs[stageIdx];
			if( tile != null ) {
				var bm = new h2d.Bitmap(tile, dyn);
				bm.x = 220;
				bm.y = 64;
			}
		}

		// 3. 底部说明文字 (KD.exe.c L56822-56827)
		if( locked < rounds ) {
			var h = (stageIdx >= 0 && stageIdx < helps.length) ? helps[stageIdx] : "";
			if( h != "" ) {
				KFont.drawText(dyn, 24, 208, h);
			}
		}
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		var d = game.knockout;
		var rounds = d.gameCount;

		var left = kd.core.UiInput.left();
		var right = kd.core.UiInput.right();
		var up = kd.core.UiInput.up();
		var down = kd.core.UiInput.down();
		var ok = kd.core.UiInput.ok();
		var cancel = kd.core.UiInput.cancel();
		var start = kd.core.UiInput.start();
		var se = kd.res.SoundBank;

		// START：剩余格立刻 rand 填入并跳过 END 进 23 (sub_47336A L56686-56694:
		// rand() % (stageCount+1) → 0..13, 含 0=ランダム — 战斗中再当场抽实号)
		if( start && locked < rounds ) {
			while( d.stagePlan.length < rounds ) {
				d.stagePlan.push(Std.random(14));
			}
			locked = rounds;
			se.playSe("Click");
			game.gotoKnockoutLineup();
			return;
		}

		if( locked < rounds ) {
			if( left ) {
				stageIdx = (stageIdx - 1 + ITEMS) % ITEMS;
				se.playSe("Cursour");
				refresh();
			} else if( right ) {
				stageIdx = (stageIdx + 1) % ITEMS;
				se.playSe("Cursour");
				refresh();
			} else if( up ) {
				stageIdx = (stageIdx - 10 + ITEMS * 2) % ITEMS;
				se.playSe("Cursour");
				refresh();
			} else if( down ) {
				stageIdx = (stageIdx + 10) % ITEMS;
				se.playSe("Cursour");
				refresh();
			}

			if( ok ) {
				se.playSe("Click");
				d.stagePlan.push(stageIdx);
				locked++;
				refresh();
			} else if( cancel ) {
				se.playSe("Click");
				if( locked > 0 ) {
					locked--;
					stageIdx = d.stagePlan.pop();
					refresh();
				}
				// C: locked==0 时 cancel 不回状态 22
			}
		} else {
			// 全部轮次已选满，处于 END 确认阶段
			if( ok ) {
				se.playSe("Click");
				game.gotoKnockoutLineup();
			} else if( cancel ) {
				se.playSe("Click");
				locked--;
				stageIdx = d.stagePlan.pop();
				refresh();
			}
		}
	}
}
