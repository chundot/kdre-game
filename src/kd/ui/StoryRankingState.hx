package kd.ui;

/**
 * 原版状态17：ランキング (init sub_45CBC2 / 帧 sub_45CC4E / 渲染 sub_465102 L50966-51026)。
 * - 标题窗 tile(5,1,30,3) → px(40,8) 240×24; 标题 "$1らんきんぐ　はっぴょう$1" 居中 @ (160,16) ($1 = ♥);
 * - 左右两块高面板 tile(3,5,16,18)/(21,5,16,18) → px(24,40)/(168,40) 各 128×144;
 * - 每块 4 行, 显示序 j=0..7 (列优先): colBase = 144*(j/4), y = 32*(j%4)+56;
 *   名次 "%2d" 半宽 @ (colBase+28,y) + 「位」@ (colBase+44,y) + 队员「名＆名」@ (+56/+96/+104,y) +
 *   POINT "%3d POINT" 半宽 @ (colBase+56,y+12); 玩家队(0) 名字由帧闪烁补画 (tick/5%2);
 * - 名次 +13060 = 1+严格大于数 (同分同名次); 显示序按名次→队号; 页宽 8、步进 4, 页 clamp [0, ceil(n/4)-2];
 * - 页箭头 "<-"(24,108) / "->"(288,108) 闪烁; 底部 (16,208)/(16,224) 静态说明两行;
 * - 正常进入时确认后结算两名 profile 的经验 (sub_46287E → 18 或 19); 回看 (+2562==1) 直接回 19。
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
		UiKit.menuWindowTiles(this, 3, 5, 16, 18, true);
		UiKit.menuWindowTiles(this, 21, 5, 16, 18, true);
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

	function pageMax():Int {
		var n = kd.core.StoryData.points.length;
		return Std.int((n + 3) / 4) - 2; // +2566 = ceil(n/4), 页 clamp [0, 页数-2] (sub_45CBC2/45CC4E)
	}

	function refresh() {
		if( listRoot == null ) return;
		listRoot.removeChildren();
		var S = kd.core.StoryData;
		var n = S.points.length;
		if( page > pageMax() ) page = pageMax();
		if( page < 0 ) page = 0;
		var blink = (Std.int(tickCount / 5) % 2) == 0;
		leftArrow.visible = page > 0 && blink;
		rightArrow.visible = 4 * (page + 1) < n && blink;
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
			} else if( blink ) {
				// 玩家队 (team 0): 名字由帧闪烁补画 (sub_45CC4E)
				var names = heroPairNames();
				KFont.drawText(listRoot, colBase + 56, y, names[0]);
				KFont.drawText(listRoot, colBase + 96, y, "＆");
				KFont.drawText(listRoot, colBase + 104, y, names[1]);
			}
			KFont.drawHalf(listRoot, colBase + 56, y + 12, KFont.half3(S.points[team]) + " POINT");
		}
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;
		var moved = false;
		if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) {
			if( page > 0 ) { page--; moved = true; }
		}
		if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
			if( page < pageMax() ) { page++; moved = true; }
		}
		if( moved ) kd.res.SoundBank.playSe("Cursour");
		refresh();

		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			kd.res.SoundBank.playSe("Click");
			if( viewOnly ) game.gotoAnteroom(game.lastRoundWinTeam, false);
			else if( kd.core.StoryData.calculateExperience() ) game.gotoStoryLevelUp();
			else game.gotoAnteroom(game.lastRoundWinTeam);
		}
	}
}
