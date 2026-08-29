package kd.ui;

/**
 * UiKit — 界面基础件: 系统字体 (FontBuilder, CJK 支持) + 文本/光标辅助。
 * 字符集为界面用到的全部字符 (56 角色日文名 + 中文界面文案 + ASCII)。
 */
class UiKit {

	public static var font:h2d.Font = null;

	/** 界面全部字符 (按需扩充) */
	public static final UI_CHARS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
		+ "ぁあぃいぅうぇえぉおかがきぎくぐけげこごさざしじすずせぜそぞただちぢっつづてでとど"
		+ "なにぬねのはばぱひびぴふぶぷへべぺほぼぽまみむめもゃやゅゆょよらりるれろゎわゐゑをん"
		+ "予選決勝標題菜単模式故事存七面楚歌勝抜対戦選人場景倒計時開始結束勝負続.、・〜〜＋－×※"
		+ "格闘家拳手功夫柔道虎面人熱血伝説体験版本作行動作受撃防御攻撃投擲把持技必殺回復復活道具"
		+ "武器音効音楽設定确定取消返回帮助说明键盘手柄玩家P1P2CPU队伍难度简单普通困难超难等级"
		+ "漢字仮名平仮名片仮名進退攻防技体気力尖角丸strip白熱灼熱爆炎烈風疾風旋風雷電氷結炎上"
		+ "凄腕挑発挑発挑発挑発冷静沉着豪快勇敢健闘激闘死闘熱闘激突轟音爆音響鳴轟隆隆々轟隆隆々"
		+ "試合結果判定勝利敗北優勝準優勝五勝三敗二勝一敗無敗全勝称号王者覇者帝王鬼将軍称号覇王"
		+ "置換復元初期化再実行速度設定音量設定振動設定中止終了再戦続行次へ戻るコマンド入力方法"
		+ "操作説明コンフィグセレクトスタートエンディングオープニングデモスタッフロールシナリオ"
		+ "特殊技大技小技連携合体技一発逆転一人勝ち全滅勝利条件敗北条件制限時間無制限ラウンド"
		+ "少しずつ読むに読む句読点感嘆符疑問符引用符括弧中点丸漢数字金額記号第話章節巻本頁頁面"
		+ "，「」！？・〜〜－＋×※　　　（）〔〕｛｝＜＞＝／＿｜｜‖〜〜〜〜〜〜〜〜〜～〜"
		+ "さらば青春の光陰矢の如し一生懸命一所懸命一蓮托生一意専心一心不乱一期一会一石二鳥一念発起"
		+ "こんにちはこんばんはおはようございますありがとうさようならはじめましてよろしくお願いします"
		+ "あめあがりのよぞらにきらめくほしひとつくらいつよいひかりいまもかがやいている"
		+ "さんまさんまさんまさんまやけたいのうみのかなしみよさんまさんまぎんなんこがれ"
		+ "らくがんらくがんらくがんしろいめしべのこもるうごき"
		+ "かるたかるたかるたふゆのひのいえにこもるうごき"
		+ " '.,-:()[]{}|_+-=*#%&!?$@~^\"\\/'　、。！？・：；＜＞「」『』（）＊−＋＝×／％＃＆＠";

	static var builtChars = "";

	public static function ensureFont(?extra:String = "") {
		if( font != null ) return;
		var chars = UI_CHARS + extra;
		font = hxd.res.FontBuilder.getFont("MS Gothic, Yu Gothic, SimHei, sans-serif", 19, {
			chars: chars,
			antiAliasing: false
		});
	}

	public static function text(s:String, x:Float, y:Float, ?parent:h2d.Object, ?color:Int = 0xFFFFFF, ?size:Int = 19):h2d.Text {
		ensureFont();
		var t = new h2d.Text(font, parent);
		t.text = s;
		t.x = x;
		t.y = y;
		t.textColor = color;
		t.scaleX = size / 19;
		t.scaleY = size / 19;
		t.alpha = 1;
		// 调试: 确保 glyph 材质不透明
		return t;
	}

	/** 简单光标块 (菜单项指示) */
	public static function cursor(parent:h2d.Object, x:Float, y:Float):h2d.Graphics {
		var g = new h2d.Graphics(parent);
		g.beginFill(0xffcc00, 0.9);
		g.drawRect(0, 0, 14, 4);
		g.endFill();
		g.x = x;
		g.y = y;
		return g;
	}

	/**
	 * 原版对话框窗口 (System01.bmp 皮肤: 黑底 + 内缩 1px 白线, 320x240 逻辑像素)。
	 * 复刻 sub_475630 窗口部件: 参数为 8px 图块单位 (x, y, w, h)。
	 * 素材就绪时按 9-slice 取用 System01.bmp 实际边框, 否则程序化等效绘制。
	 */
	public static function windowTiles(parent:h2d.Object, tx:Int, ty:Int, tw:Int, th:Int):h2d.Object {
		return menuWindowTiles(parent, tx, ty, tw, th, true);
	}

	public static var bgTileMap:Array<Array<Int>> = [
		for( c in 0...40 ) [for( r in 0...30 ) 0]
	];

	static var bgSnapshot:Array<Array<Int>> = null;

	/** 记录当前 bgTileMap (常驻窗口画完后调用), 供临时窗口关闭后恢复 */
	public static function saveBg() {
		bgSnapshot = [for( c in 0...40 ) bgTileMap[c].copy()];
	}

	/** 恢复到 saveBg 时的状态: 临时窗口的遮蔽标记 (10) 不残留, 重开的窗口投影才能重画 */
	public static function restoreBg() {
		if( bgSnapshot == null ) return;
		for( c in 0...40 ) bgTileMap[c] = bgSnapshot[c].copy();
	}

	/**
	 * 绘制原版菜单背景 (System04.bmp, 复刻 sub_451EB5):
	 * 1. 行 0..23 (y=0..191): 错位砖块平铺 KUNIO・RIKI 标志 (40x8, 8px 错位)
	 * 2. 行 24 (y=192..199): 分隔线 (System04 pattern 9)
	 * 3. 行 25..29 (y=200..239): 纯黑底色 (用于底部 2 行说明)
	 */
	/**
	 * 绘制原版菜单背景 (System04.bmp, 复刻 sub_451EB5):
	 * 1. 行 0..23 (y=0..191): 错位砖块平铺 KUNIO・RIKI 标志 (40x8, 8px 错位)
	 * 2. 行 24 (y=192..199): 分隔线 (System04 pattern 9)
	 * 3. 行 25..29 (y=200..239): 纯黑底色 (用于底部 2 行说明)
	 * fullBricks=true (状态 8 选人画面): 砖块铺满 y=0..239, 无分隔线与黑底 (sub_454469 a2=-1 分支 L44428-44432)。
	 */
	public static function menuBackground(parent:h2d.Object, fullBricks:Bool = false):h2d.Object {
		var root = new h2d.Object(parent);
		var sys4 = kd.res.Assets.system04;
		if( sys4 == null ) return root;

		var logo = sys4.sub(0, 0, 40, 8);
		// 24 行 40x8 图块, 对应 sub_451EB5
		var rows = fullBricks ? 30 : 24;
		for( r in 0...rows ) {
			var startX = 8 * ((r + 1) % 5) - 40;
			var x = startX;
			while( x < 320 ) {
				var b = new h2d.Bitmap(logo, root);
				b.x = x;
				b.y = r * 8;
				x += 40;
			}
			for( c in 0...40 ) {
				var offset = Std.int((c * 8 - startX) / 8) % 5;
				if( offset < 0 ) offset += 5;
				bgTileMap[c][r] = offset;
			}
		}
		if( fullBricks ) return root;

		// 行 24 (y=192): 分隔线 (Pattern 9: (32, 24, 8, 8))
		var div = sys4.sub(32, 24, 8, 8);
		for( c in 0...40 ) {
			var b = new h2d.Bitmap(div, root);
			b.x = c * 8;
			b.y = 192;
		}
		// 行 25..29 (y=200..240): 纯黑底色
		var black = new h2d.Bitmap(h2d.Tile.fromColor(0x000000, 320, 40, 1.0), root);
		black.x = 0;
		black.y = 200;
		for( r in 24...30 ) {
			for( c in 0...40 ) bgTileMap[c][r] = 10;
		}

		return root;
	}

	/**
	 * 绘制原版对话框窗口 (System04.bmp, 复刻 sub_452045):
	 * - 9-Slice 窗框 + 纯黑内部填充 (Pattern 0..8)
	 * - 1 格黑影 (右侧与下方, 使用 System04 Row 1 的 5 组 8x8 阴影切片)
	 * - 严格遵循 sub_452045: 仅当目标瓦片属于背景 (< 5) 时才绘制阴影，绝不遮挡窗口内部!
	 */
	public static function menuWindowTiles(parent:h2d.Object, tx:Int, ty:Int, tw:Int, th:Int, hasShadow:Bool = true):h2d.Object {
		var root = new h2d.Object(parent);
		var sys4 = kd.res.Assets.system04;
		if( sys4 == null ) {
			return window(parent, tx * 8, ty * 8, tw * 8, th * 8);
		}

		// 10 组 8x8 图块 (sub_49DA45 Pos 1823261)
		var pat0_black = sys4.sub(0, 16, 8, 8);
		var pat1_tl = sys4.sub(8, 16, 8, 8);
		var pat2_t = sys4.sub(16, 16, 8, 8);
		var pat3_tr = sys4.sub(24, 16, 8, 8);
		var pat4_l = sys4.sub(32, 16, 8, 8);
		var pat5_r = sys4.sub(0, 24, 8, 8);
		var pat6_bl = sys4.sub(8, 24, 8, 8);
		var pat7_b = sys4.sub(16, 24, 8, 8);
		var pat8_br = sys4.sub(24, 24, 8, 8);

		// 阴影 5 组切片 (y=8..15)
		var shadows = [
			for( k in 0...5 ) sys4.sub(k * 8, 8, 8, 8)
		];

		// 阴影 (右侧与下方, 仅在未被窗口遮挡的背景上绘制)
		if( hasShadow ) {
			// 右侧阴影 (从 ty+1 到 ty+th)
			var sc = tx + tw;
			if( sc < 40 ) {
				for( m in 0...th ) {
					var sr = ty + m + 1;
					if( sr < 24 && bgTileMap[sc][sr] < 5 ) {
						var sIdx = bgTileMap[sc][sr];
						var bm = new h2d.Bitmap(shadows[sIdx], root);
						bm.x = sc * 8;
						bm.y = sr * 8;
					}
				}
			}
			// 下方阴影 (从 tx+1 到 tx+tw)
			var sr = ty + th;
			if( sr < 24 ) {
				for( k in 0...tw ) {
					var sc = tx + k + 1;
					if( sc < 40 && bgTileMap[sc][sr] < 5 ) {
						var sIdx = bgTileMap[sc][sr];
						var bm = new h2d.Bitmap(shadows[sIdx], root);
						bm.x = sc * 8;
						bm.y = sr * 8;
					}
				}
			}
		}

		// 窗口主体并更新网格状态 (标记为已被窗口覆盖 >= 10, 阻止子窗口在其上绘制背景阴影)
		for( i in 0...th ) {
			for( j in 0...tw ) {
				var c = tx + j;
				var r = ty + i;
				if( c < 40 && r < 30 ) {
					bgTileMap[c][r] = 10;
				}

				var t:h2d.Tile;
				if( i == 0 && j == 0 ) t = pat1_tl;
				else if( i == 0 && j == tw - 1 ) t = pat3_tr;
				else if( i == th - 1 && j == 0 ) t = pat6_bl;
				else if( i == th - 1 && j == tw - 1 ) t = pat8_br;
				else if( i == 0 ) t = pat2_t;
				else if( i == th - 1 ) t = pat7_b;
				else if( j == 0 ) t = pat4_l;
				else if( j == tw - 1 ) t = pat5_r;
				else t = pat0_black;

				var bm = new h2d.Bitmap(t, root);
				bm.x = c * 8;
				bm.y = r * 8;
			}
		}

		return root;
	}

	public static function window(parent:h2d.Object, x:Float, y:Float, w:Float, h:Float):h2d.Object {
		var root = new h2d.Object(parent);
		root.x = x;
		root.y = y;
		var sys = kd.res.Assets.system01;
		if( sys != null && w >= 4 && h >= 4 ) {
			// 9-slice: System01 (320x64) 边框 = 1px 外边距 + 1px 白线; 角块 2x2 取自四角
			var B = 2;
			var tl = sys.sub(0, 0, B, B), tr = sys.sub(320 - B, 0, B, B);
			var bl = sys.sub(0, 64 - B, B, B), br = sys.sub(320 - B, 64 - B, B, B);
			// 边线取 sheet 中段 1px 线段, 拉伸到目标长度
			var top = sys.sub(160, 1, 1, 1), bot = sys.sub(160, 62, 1, 1);
			var left = sys.sub(1, 32, 1, 1), right = sys.sub(318, 32, 1, 1);
			inline function put(t:h2d.Tile, px:Float, py:Float, sx:Float, sy:Float) {
				var b = new h2d.Bitmap(t, root);
				b.x = px;
				b.y = py;
				b.scaleX = sx <= 0 ? 0.0001 : sx;
				b.scaleY = sy <= 0 ? 0.0001 : sy;
			}
			// 内部黑底 (修正参数顺序: color, w, h, alpha)
			var bg = new h2d.Bitmap(h2d.Tile.fromColor(0x000000, 1, 1, 1.0), root);
			bg.x = B;
			bg.y = B;
			bg.scaleX = w - B * 2;
			bg.scaleY = h - B * 2;

			put(tl, 0, 0, 1, 1);
			put(tr, w - B, 0, 1, 1);
			put(bl, 0, h - B, 1, 1);
			put(br, w - B, h - B, 1, 1);
			put(top, B, 0, w - B * 2, 1);
			put(bot, B, h - 1, w - B * 2, 1);
			put(left, 0, B, 1, h - B * 2);
			put(right, w - 1, B, 1, h - B * 2);
		} else {
			var g = new h2d.Graphics(root);
			g.beginFill(0x000000, 1);
			g.drawRect(0, 0, w, h);
			g.endFill();
			g.lineStyle(1, 0xffffff, 1);
			g.drawRect(1, 1, w - 2, h - 2);
		}
		return root;
	}
}