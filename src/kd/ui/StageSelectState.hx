package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.parsers.Bmp;
import kd.parsers.StageData;
import kd.res.Kd;

/**
 * StageSelectState — 场地选择 (复刻 KD.exe 状态 9: init sub_451AF1 L43190 / 帧 sub_452368 L43497)。
 * 「?」随机 + 13 关 = 14 项单行水平轮盘 (非网格): 缩略图 32x32, 可视裁剪窗 (88,112)-(232,144),
 * 选中项恒居中央槽位, 左右 = 8 帧×8px 横滑后 ±1, 上下 = 回弹动画中点 ±10 (L43683-43712)。
 * 背景 = System04 砖排平铺 (UiKit.menuBackground = sub_451EB5); 双黑窗 = sub_452045:
 * 标题窗 (10,2,20,4) / 主窗 (7,8,27,12)。名称行 = 选中项 #NAME (居中 y94);
 * 底部黑带 = 静态 #HELP (24,208) — PC 版无滚动字幕。无取消键 (原版唯一出口为确认, L43724)。
 */
class StageSelectState extends h2d.Object {

	static final ITEMS = 14;         // 0 = 「?」随机, 1..13 = Stage01..13 (sub_467BBB 实盘 13)
	static final SLOT_STEP = 64;     // 缩略图槽间距 px (x = 80 + 64*i, L43594)
	static final SLIDE_FRAMES = 8;   // 横滑 8 帧 × 8px
	static final BOUNCE_FRAMES = 8;  // 纵向回弹 8 帧, 中点 (t==4) 换项 ±10

	var game:kd.core.Game;
	var selected = 0;
	var thumbs:Array<h2d.Bitmap> = [];  // [item] → 32x32 缩略图
	var names:Array<String> = [];
	var helps:Array<String> = [];
	var strip:h2d.Mask;                 // 缩略图裁剪带
	var nameObj:h2d.Object;
	var helpObj:h2d.Object;
	var slideDir = 0;
	var slideT = 0;
	var bounceDir = 0;
	var bounceT = 0;
	var built = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return;
		built = true;

		// 背景: System04 砖排平铺 + y192 分隔行 + y200..240 黑带 (sub_451EB5 a3=1)
		UiKit.menuBackground(this);

		// 双黑窗 (init L43279-43280): 标题窗 x80..240/y16..48, 主窗 x56..272/y64..160
		UiKit.menuWindowTiles(this, 10, 2, 20, 4, true);
		UiKit.menuWindowTiles(this, 7, 8, 27, 12, true);
		KFont.drawText(this, 160, 28, "ステージ　セレクト", 4); // 0x4B1550

		// 「?」随机图块 = Graphic/StageSelect.bmp 的第 2 枚 32x32 (tile1, L43642; tile0=缺图回退底板)
		Kd.load("Graphic/StageSelect.bmp", b -> Bmp.parse(b), bmp -> {
			if( bmp == null || !built ) return;
			var t = Bmp2Tile.get("stagesel_q", bmp, bmp.palette, -1);
			placeThumb(0, new h2d.Bitmap(t.sub(32, 0, 32, 32)));
		});

		names[0] = "ランダム";                                  // 0x4B1564
		helps[0] = "ランダムで　ステージが　せんたくされ";        // 0x4B158C
		for( i in 1...ITEMS ) {
			var idx = i;
			names[idx] = "ステージ　" + KFont.fw(idx);           // data.txt 未载入时的回退名 (0x4B1574+番号)
			helps[idx] = "";
			Kd.load('Stage/Stage${p2(idx)}_Select.bmp', b -> Bmp.parse(b), bmp -> {
				if( bmp == null || !built ) return;
				var t = Bmp2Tile.get('sel${idx}', bmp, bmp.palette, -1);
				placeThumb(idx, new h2d.Bitmap(t));
			});
			Kd.loadText('Stage/Stage${p2(idx)}_data.txt', t -> {
				if( t == null || !built ) return;
				var info = StageData.parseInfo(idx, t);
				names[idx] = info.name;
				helps[idx] = info.help;
				if( idx == selected ) updateLabels();
			});
		}

		strip = new h2d.Mask(144, 32, this); // 裁剪窗 (88,112)-(232,144) (L43644-43666)
		strip.x = 88;
		strip.y = 112;
		nameObj = KFont.drawText(this, 160, 94, "", 4);
		helpObj = KFont.drawMulti(this, 24, 208, "");
		updateLabels();
	}

	function p2(n:Int):String return StringTools.lpad(Std.string(n), "0", 2);

	function placeThumb(item:Int, bm:h2d.Bitmap) {
		thumbs[item] = bm;
		if( strip != null ) {
			strip.addChild(bm);
			renderStrip();
		}
	}

	/** 槽 i (0..3) = 项 selected+i−1 (mod 14); x = 80+64i−slide, y = 112−bounce (L43589-43668)。
	 *  其余缩略图必须隐藏: 它们留在旧槽位/默认坐标会被 mask 裁剪窗误渲染成幽灵框。 */
	function renderStrip() {
		if( strip == null ) return;
		for( bm in thumbs ) if( bm != null ) bm.visible = false;
		for( i in 0...4 ) {
			var item = ((selected + i - 1) % ITEMS + ITEMS) % ITEMS;
			var bm = thumbs[item];
			if( bm == null ) continue;
			bm.visible = true;
			bm.x = 80 + i * SLOT_STEP - slideOffset() - 88; // mask 局部坐标
			bm.y = -bounceOffset();
		}
	}

	inline function slideOffset():Int return slideDir * slideT * 8;

	/** 纵向回弹三角波 0→32→0 (|2532| 0→4→0, 单位 8px); 下 = 带上移 */
	function bounceOffset():Int {
		if( bounceT <= 0 ) return 0;
		var amp = bounceT <= 4 ? bounceT * 8 : (BOUNCE_FRAMES - bounceT) * 8;
		return bounceDir * amp;
	}

	function updateLabels() {
		if( nameObj != null ) {
			nameObj.remove();
			nameObj = KFont.drawText(this, 160, 94, names[selected], 4); // (160−2*len, 94) 居中
			helpObj.remove();
			helpObj = KFont.drawMulti(this, 24, 208, helps[selected] == "" ? "　" : helps[selected]);
		}
		renderStrip();
	}

	public function tick() {
		if( !built || game.inTransition() ) return;

		// 动画进行中不接受输入 (C 转场/动画期同样封锁)
		if( slideT > 0 ) {
			slideT++;
			if( slideT >= SLIDE_FRAMES ) {
				selected = ((selected + slideDir) % ITEMS + ITEMS) % ITEMS;
				slideDir = 0;
				slideT = 0;
				updateLabels();
			} else renderStrip();
			return;
		}
		if( bounceT > 0 ) {
			bounceT++;
			if( bounceT == 4 ) { // 中点换项 ±10 (L43702-43712)
				selected = ((selected + 10 * bounceDir) % ITEMS + ITEMS) % ITEMS;
				updateLabels();
			}
			if( bounceT >= BOUNCE_FRAMES ) {
				bounceDir = 0;
				bounceT = 0;
				updateLabels();
			} else renderStrip();
			return;
		}

		if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) {
			slideDir = -1; slideT = 1;
			kd.res.SoundBank.playSe("Cursour"); // L43525/43532
			renderStrip();
		} else if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
			slideDir = 1; slideT = 1;
			kd.res.SoundBank.playSe("Cursour");
			renderStrip();
		} else if( kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W) ) {
			bounceDir = -1; bounceT = 1;
			kd.res.SoundBank.playSe("Cursour");
			renderStrip();
		} else if( kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S) ) {
			bounceDir = 1; bounceT = 1;
			kd.res.SoundBank.playSe("Cursour");
			renderStrip();
		} else if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			// 确认 (L43724: 播 Click → 状态 11); 「?」= 0 → 战斗装载随机 1..13 (sub_44508E L38877)
			kd.res.SoundBank.playSe("Click");
			game.stageId = selected == 0 ? Std.random(13) + 1 : selected;
			game.gotoBattle();
		}
		// 原版无取消键 (sub_452368 不查 btn1)
	}
}
