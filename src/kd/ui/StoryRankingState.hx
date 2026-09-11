package kd.ui;

/**
 * 原版状态 17 ランキング (init `sub_45CBC2` L47691 / 帧 `sub_45CC4E` L47703 / 渲染 `sub_465102` L50966-51026)。
 *
 * - 标题窗 tile(5,1,30,3) → px(40,8) 240×24; 标题 "$1らんきんぐ　はっぴょう$1" 居中 @ (160,16) ($1 = ♥);
 * - 左右两块高面板 tile(18*i+3,5,16,18) → px(24,40)/(168,40) 各 128×144;
 * - 每块 4 行, 显示序 v14=0..7 列优先: colBase = 144*(v14/4), y = 32*(v14%4)+56;
 *   名次 "%2d" 半宽 @ (colBase+28,y) + 「位」@ (colBase+44,y) +
 *   队员「名＆名」@ (+56/+96/+104,y) (v9=colBase+32, 名=v9+24/+48+24, ＆=v9+64) +
 *   POINT "%3d POINT" 半宽 @ (colBase+56,y+12);
 * - 名次 = 1 + 严格大于它的队数 (同分同名次, sub_45FF40 L48993-49001);
 *   显示序 +13076 按名次→队号升序; 页数 = ceil(队数/4)、步进 4、clamp [0,页数-2];
 * - 玩家队 (id 0) 名字由帧闪烁补画 (tick/5%2, 坐标存 +2528/+2532);
 * - 页箭头 "<-"(24,108)/"->"(288,108) tick/5%2 闪烁; 底部 (16,208)/(16,224) 静态说明;
 * - 正常进入时确认后结算两名 profile 的经验 (sub_46287E → 状态 18 或 19); 回看 (+2562==1) 直接回 19。
 */
class StoryRankingState extends h2d.Object {
	var game:kd.core.Game;
	var viewOnly:Bool;
	var built = false;
	var page:Int = 0;
	var listRoot:h2d.Object;
	var leftArrow:h2d.Bitmap;
	var rightArrow:h2d.Bitmap;
	var tickCount = 0;
	/** 渲染时记录的玩家队名字闪烁坐标 (原 +2528/+2532)，未登记为 -1。 */
	var blinkX:Int = -1;
	var blinkY:Int = -1;

	public function new(game:kd.core.Game, viewOnly:Bool) {
		super();
		this.game = game;
		this.viewOnly = viewOnly;
		KFont.ensure(build);
	}

	function heroPairNames():Array<String> {
		var names = [];
		for( i in 0...2 ) {
			var p = kd.core.StoryData.profiles[i];
			if( p.baseCharId > 0 ) names.push(kd.res.Assets.chars[p.baseCharId - 1].name);
			else names.push(p.name != "" ? p.name : "ゆうしゃ");
		}
		return names;
	}

	function build() {
		if( built ) return;
		built = true;
		UiKit.menuBackground(this);
		UiKit.menuWindowTiles(this, 5, 1, 30, 3, true);
		KFont.drawText(this, 160, 16, "$1らんきんぐ　はっぴょう$1", 4);
		for( i in 0...2 ) UiKit.menuWindowTiles(this, 18 * i + 3, 5, 16, 18, true);
		leftArrow = new h2d.Bitmap(KFont.pairGlyphTile("<-"), this);
		rightArrow = new h2d.Bitmap(KFont.pairGlyphTile("->"), this);
		leftArrow.x = 24;
		leftArrow.y = 108;
		rightArrow.x = 288;
		rightArrow.y = 108;
		listRoot = new h2d.Object(this);
		KFont.drawText(this, 16, 208, "げんざいの　ランキングです");
		KFont.drawText(this, 16, 224, "ゆうしょうめざして　がんばってください");
		refresh();
	}

	/** 页数 = ceil(队数/4) (原 +2566, sub_45CBC2 L47697)。 */
	function pageCount():Int {
		var n = kd.core.StoryData.points.length;
		return Std.int((n + 3) / 4);
	}

	/** 页 clamp [0, 页数-2] (帧 L47740-47745: v5+2 > 页数 → v5 = 页数-2)。 */
	function pageMax():Int {
		var pc = pageCount();
		return pc < 2 ? 0 : pc - 2;
	}

	function refresh() {
		if( listRoot == null ) return;
		listRoot.removeChildren();
		blinkX = -1;
		blinkY = -1;
		var S = kd.core.StoryData;
		var n = S.points.length;
		if( page > pageMax() ) page = pageMax();
		if( page < 0 ) page = 0;
		var blink = (Std.int(tickCount / 5) % 2) == 0;
		var pc = pageCount();
		leftArrow.visible = page > 0 && blink;
		rightArrow.visible = page + 2 < pc && blink;
		// 显示序 = POINT 降序、同分按队号升序 (等价于 +13076 名次序)
		var order = [for( i in 0...n ) i];
		order.sort((a, b) -> S.points[a] == S.points[b] ? a - b : S.points[b] - S.points[a]);
		for( j in 0...8 ) {
			var t = j + 4 * page;
			if( t >= n ) break;
			var team = order[t];
			var colBase = 144 * Std.int(j / 4);
			var y = 32 * (j % 4) + 56;
			var rank = 1;
			for( p in S.points ) if( p > S.points[team] ) rank++;
			KFont.drawHalf(listRoot, colBase + 28, y, KFont.half2(rank));
			KFont.drawText(listRoot, colBase + 44, y, "位");
			if( team != 0 && S.teams.length > team && S.teams[team].length >= 2 ) {
				KFont.drawText(listRoot, colBase + 56, y, kd.res.Assets.chars[S.teams[team][0]].name);
				KFont.drawText(listRoot, colBase + 96, y, "＆");
				KFont.drawText(listRoot, colBase + 104, y, kd.res.Assets.chars[S.teams[team][1]].name);
			} else {
				// 玩家队 (team 0): 只记坐标, 名字由帧闪烁补画 (原 L51018-51021)
				blinkX = colBase + 56;
				blinkY = y;
			}
			KFont.drawHalf(listRoot, colBase + 56, y + 12, KFont.half3(S.points[team]) + " POINT");
		}
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;
		var moved = false;
		if( kd.core.UiInput.left() ) {
			if( page > 0 ) { page--; moved = true; }
		}
		if( kd.core.UiInput.right() ) {
			if( page < pageMax() ) { page++; moved = true; }
		}
		if( moved ) kd.res.SoundBank.playSe("Cursour");
		refresh();
		// 玩家队名字闪烁补画 (原帧 L47718-47725)
		if( (Std.int(tickCount / 5) % 2) == 0 && blinkX > 0 && blinkY > 0 ) {
			var names = heroPairNames();
			KFont.drawText(listRoot, blinkX, blinkY, names[0]);
			KFont.drawText(listRoot, blinkX + 40, blinkY, "＆");
			KFont.drawText(listRoot, blinkX + 48, blinkY, names[1]);
		}

		if( kd.core.UiInput.ok() ) {
			kd.res.SoundBank.playSe("Click");
			if( viewOnly ) game.gotoAnteroom(game.lastRoundWinTeam, false);
			else if( kd.core.StoryData.calculateExperience() ) game.gotoStoryLevelUp();
			else game.gotoAnteroom(game.lastRoundWinTeam);
		}
	}
}
