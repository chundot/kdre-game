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
		return window(parent, tx * 8, ty * 8, tw * 8, th * 8);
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
			put(tl, 0, 0, 1, 1);
			put(tr, w - B, 0, 1, 1);
			put(bl, 0, h - B, 1, 1);
			put(br, w - B, h - B, 1, 1);
			put(top, B, 0, w - B * 2, 1);
			put(bot, B, h - 1, w - B * 2, 1);
			put(left, 0, B, 1, h - B * 2);
			put(right, w - 1, B, 1, h - B * 2);
			// 内部黑底
			var bg = new h2d.Bitmap(h2d.Tile.fromColor(1, 1, 0xff000000), root);
			bg.x = B;
			bg.y = B;
			bg.scaleX = w - B * 2;
			bg.scaleY = h - B * 2;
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