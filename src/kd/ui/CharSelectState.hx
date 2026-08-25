package kd.ui;

import kd.fighter.CharGfx;
import kd.gfx.FighterSprite;
import kd.res.Assets;

/**
 * CharSelectState — 角色选择 (56 角色, 横排头像列表 + 立绘预览)。
 * 1P/2P 依次选择; CPU 第二人自动随机。
 */
class CharSelectState extends h2d.Object {

	var game:kd.core.Game;
	var sel = 0;             // 当前角色索引
	var palSel = 0;          // 队服色 0..12
	var typeSel = 0;         // 流派 0..4
	var player = 0;          // 正在选择: 0=1P, 1=2P
	var preview:FighterSprite;
	var previewRoot:h2d.Object;
	var nameText:h2d.Text;
	var statsText:h2d.Text;
	var infoText:h2d.Text;
	var selText:h2d.Text;
	var tickCount = 0;
	var autoPickTimer = -1;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;

		// 标题
		UiKit.text("=== キャラクター選択 ===", 150, 20, this, 0xffcc00, 24);

		previewRoot = new h2d.Object(this);
		previewRoot.x = 120;
		previewRoot.y = 110;
		refreshPreview();

		nameText = UiKit.text("", 380, 110, this, 0xffffff, 22);
		statsText = UiKit.text("", 380, 150, this, 0x9fd8ff, 17);
		infoText = UiKit.text("", 380, 280, this, 0xffcc88, 18);
		selText = UiKit.text("", 380, 320, this, 0x66ff66, 20);

		// 小头像列表 (名字列表)
		var cols = 4;
		var rows = 8;
		for( i in 0...Assets.chars.length ) {
			var c = i % cols;
			var r = Std.int(i / cols);
			var t = UiKit.text(Assets.chars[i].name, 30 + c * 80, 100 + r * 22, this, 0xcccccc, 16);
			t.alpha = 0.85;
		}
		updateLabels();
	}

	public function refreshPreview() {
		previewRoot.removeChildren();
		preview = CharGfx.preview(fromId(sel), palSel, previewRoot);
		preview.x = 64;
		preview.y = 120;
	}

	function fromId(i:Int):Int {
		return i % Assets.chars.length;
	}

	function updateLabels() {
		if( player == 0 ) selText.text = "1P 选择中 (J 确认 / 方向键移动)";
		else selText.text = "2P 选择中 (J 确认)";
		var c = Assets.chars[fromId(sel)];
		nameText.text = c.name + '  (${sel + 1}/${Assets.chars.length})';
		statsText.text = 'HP ${c.hp}  拳 ${c.punch}  腿 ${c.kick}  投 ${c.thw}  武 ${c.weapon}\n'
			+ '敏捷 ${c.agl}  跳 ${c.jmp}  防御 ${c.def}  队色 ${palSel + 1}/13';
		infoText.text = '风格: ${typeName(c.typeId)}  Skin ${c.skinId}';
	}

	static function typeName(t:Int):String {
		return switch( t ) {
			case 0: "格斗家";
			case 1: "拳击手";
			case 2: "功夫家";
			case 3: "柔道家";
			case 4: "虎面人";
			default: "?";
		}
	}

	public function tick() {
		tickCount++;

		// 左右切换角色
		var changed = false;
		if( hxd.Key.isPressed(hxd.Key.LEFT) || hxd.Key.isPressed(hxd.Key.A) ) {
			sel = (sel + Assets.chars.length - 1) % Assets.chars.length;
			changed = true;
		}
		if( hxd.Key.isPressed(hxd.Key.RIGHT) || hxd.Key.isPressed(hxd.Key.D) ) {
			sel = (sel + 1) % Assets.chars.length;
			changed = true;
		}
		if( hxd.Key.isPressed(hxd.Key.UP) || hxd.Key.isPressed(hxd.Key.W) ) {
			palSel = (palSel + 12) % 13;
			changed = true;
		}
		if( hxd.Key.isPressed(hxd.Key.DOWN) || hxd.Key.isPressed(hxd.Key.S) ) {
			palSel = (palSel + 1) % 13;
			changed = true;
		}
		if( changed ) {
			refreshPreview();
			updateLabels();
		}

		// 预览呼吸动画 (帧 0/4 交替)
		if( tickCount % 40 == 0 ) {
			CharGfx.setFrame(preview, tickCount % 80 == 0 ? 4 : 0);
		}

		// 确认
		var confirm = hxd.Key.isPressed(hxd.Key.J) || hxd.Key.isPressed(hxd.Key.ENTER);
		if( confirm ) {
			if( player == 0 ) {
				game.p1Char = fromId(sel);
				game.p1Pal = palSel;
				player = 1;
				if( game.p2Cpu ) {
					// CPU 自动随机
					game.p2Char = Std.int(Math.random() * Assets.chars.length);
					game.p2Pal = Std.int(Math.random() * 13);
					game.gotoStageSelect();
				} else {
					sel = 0;
					palSel = 0;
					refreshPreview();
					updateLabels();
				}
			} else {
				game.p2Char = fromId(sel);
				game.p2Pal = palSel;
				game.gotoStageSelect();
			}
		}
		// 取消
		if( hxd.Key.isPressed(hxd.Key.K) || hxd.Key.isPressed(hxd.Key.ESCAPE) ) {
			if( player == 1 && !game.p2Cpu ) {
				player = 0;
				refreshPreview();
				updateLabels();
			} else {
				game.gotoMenu();
			}
		}
	}
}