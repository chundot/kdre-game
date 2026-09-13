package kd.ui;

/**
 * 原版状态 16 しあいけっか/POINT (init `sub_45C3AF` L47476 / 帧 `sub_45C809` L47595 /
 * 渲染 `sub_464C88` L50888-50960，2026-09 逐行核对)。
 *
 * - 标题窗 tile(5,1,30,3) → px(40,8) 240×24; 标题 "$1けっか　はっぴょう$1" 居中 @ (160,16);
 * - 面板 = **每场一块** (最多 2): tile(18*i+3,5,16,18) → px(144i+24,40) 128×144;
 *   当前页组号 group = i + +2564 (页起点), ←/→ 翻页 clamp [0, 组数-2];
 * - 组内行 j: y = (128/组队数)*j + 56;
 *   玩家组按名次排 (rank 1 在前), 其它组 init 时随机打乱显示序;
 *   名次 "%d" 半宽 @ (144i+32,y) + 「位」@ (144i+40,y) + "+%d POINT" 半宽 @ (144i+56,y+12);
 *   得分 = 2 人组 4-2*(rank-1), 其余 4-(rank-1);
 * - 非玩家队两名队员名 @ (144i+56,y)/(144i+104,y) + 「＆」@ (144i+96,y);
 *   玩家队 (id 0) 名字由帧闪烁补画 (tick/5%2, 坐标由渲染存进 +2528/+2532);
 * - 页箭头 "<-"(24,108)/"->"(288,108) 同步闪烁; 底部 (16,208)/(16,224) 静态说明;
 * - 确认时统一提交本回合所有场次 POINT (帧 L47648-47665), 无「つぎへ」提示。
 */
class StoryResultState extends h2d.Object {

	var game:kd.core.Game;
	var built = false;
	var tickCount = 0;
	var page:Int = 0;
	var listRoot:h2d.Object;
	var leftArrow:h2d.Bitmap;
	var rightArrow:h2d.Bitmap;
	/** 渲染时记录的玩家队名字闪烁坐标 (原 +2528/+2532)，未登记为 -1。 */
	var blinkX:Int = -1;
	var blinkY:Int = -1;
	/** 每场显示序: displayOrder[bi][j] = 该场第 j 个显示位的队 id (原 +13010)。 */
	var displayOrder:Array<Array<Int>> = [];

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		KFont.ensure(build);
	}

	function teamName(team:Int):String {
		var S = kd.core.StoryData;
		if( team < 0 || team >= S.teams.length || S.teams[team].length < 1 ) return "";
		return kd.res.Assets.chars[S.teams[team][0]].name;
	}

	/**
	 * init 序 (sub_45C3AF L47534-47585):
	 * - 玩家所在场: 按 +13044 名次升序装显示序 (名次 1 → 第一行);
	 * - 其它场: 显示序随机打乱 (CPU 场无实战名次)。
	 */
	function initOrder() {
		var S = kd.core.StoryData;
		displayOrder = [];
		for( bi in 0...S.battles.length ) {
			var g = S.battles[bi];
			var n = g.length;
			var slots:Array<Int> = [];
			if( bi == S.battleIdx ) {
				// 玩家场: rank 1 排最前 (名次 = resultRanks[bi][槽])
				var ranks = bi < S.resultRanks.length ? S.resultRanks[bi] : null;
				var idx = [for( s in 0...n ) s];
				idx.sort((a, b) -> {
					var ra = ranks != null && a < ranks.length ? ranks[a] : a + 1;
					var rb = ranks != null && b < ranks.length ? ranks[b] : b + 1;
					return ra == rb ? a - b : ra - rb;
				});
				for( s in idx ) slots.push(g[s]);
			} else {
				for( s in 0...n ) slots.push(g[s]);
				for( i in 0...n ) {
					var j = Std.int(Math.random() * n);
					var t = slots[i]; slots[i] = slots[j]; slots[j] = t;
				}
			}
			displayOrder.push(slots);
		}
	}

	/** 本场第 j 队的名次 (1-based；玩家场用实战名次, 其它场用显示序+1)。 */
	function rankOf(bi:Int, slot:Int, team:Int):Int {
		var S = kd.core.StoryData;
		if( bi == S.battleIdx && bi < S.resultRanks.length ) {
			var ranks = S.resultRanks[bi];
			if( slot < ranks.length ) return ranks[slot];
		}
		return slot + 1;
	}

	/** POINT 增量: 2 人组 4-2*(rank-1), 其余 4-(rank-1) (sub_464C88 L50933-50937 / sub_45C809 L47659)。 */
	static function gainOf(rank:Int, teamCount:Int):Int {
		return teamCount == 2 ? 4 - 2 * (rank - 1) : 4 - (rank - 1);
	}

	function pageMax():Int {
		var n = kd.core.StoryData.battles.length;
		return n < 2 ? 0 : n - 2; // clamp [0, 组数-2]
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
		initOrder();
		UiKit.menuBackground(this);
		UiKit.menuWindowTiles(this, 5, 1, 30, 3, true);
		KFont.drawText(this, 160, 16, "$1けっか　はっぴょう$1", 4);
		// 面板: 每场一块, 最多 2 块 (sub_464C88 L50915-50920)
		var panels = Std.int(Math.min(2, kd.core.StoryData.battles.length));
		for( i in 0...panels ) UiKit.menuWindowTiles(this, 18 * i + 3, 5, 16, 18, true);
		leftArrow = new h2d.Bitmap(KFont.pairGlyphTile("<-"), this);
		rightArrow = new h2d.Bitmap(KFont.pairGlyphTile("->"), this);
		leftArrow.x = 24;
		leftArrow.y = 108;
		rightArrow.x = 288;
		rightArrow.y = 108;
		listRoot = new h2d.Object(this);
		KFont.drawText(this, 16, 208, "しあいの　けっかは　こうなりました");
		KFont.drawText(this, 16, 224, "おつかれさまでした");
		refresh();
	}

	function refresh() {
		if( listRoot == null ) return;
		listRoot.removeChildren();
		blinkX = -1;
		blinkY = -1;
		var S = kd.core.StoryData;
		var n = S.battles.length;
		if( page > pageMax() ) page = pageMax();
		if( page < 0 ) page = 0;
		var blink = (Std.int(tickCount / 5) % 2) == 0;
		leftArrow.visible = page > 0 && blink;
		rightArrow.visible = page + 2 < n && blink;

		var panels = Std.int(Math.min(2, n));
		for( i in 0...panels ) {
			var bi = i + page;
			if( bi >= n ) break;
			var g = S.battles[bi];
			var order = bi < displayOrder.length ? displayOrder[bi] : g;
			var rows = Std.int(Math.max(1, g.length));
			var v15 = Std.int(128 / rows);
			var col = 144 * i;
			for( j in 0...order.length ) {
				var team = order[j];
				var y = v15 * j + 56;
				var rank = rankOf(bi, j, team);
				KFont.drawHalf(listRoot, col + 32, y, Std.string(rank));
				KFont.drawText(listRoot, col + 40, y, "位");
				KFont.drawHalf(listRoot, col + 56, y + 12, "+" + Std.string(gainOf(rank, rows)) + " POINT");
				if( team != 0 && S.teams.length > team && S.teams[team].length >= 2 ) {
					KFont.drawText(listRoot, col + 56, y, kd.res.Assets.chars[S.teams[team][0]].name);
					KFont.drawText(listRoot, col + 96, y, "＆");
					KFont.drawText(listRoot, col + 104, y, kd.res.Assets.chars[S.teams[team][1]].name);
				} else {
					// 玩家队: 只记坐标, 名字交给帧闪烁补画 (原 L50951-50955)
					blinkX = col + 56;
					blinkY = y;
				}
			}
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
		// 玩家队名字闪烁补画 (原帧 L47615-47623)
		if( (Std.int(tickCount / 5) % 2) == 0 && blinkX >= 0 && blinkY >= 0 ) {
			var names = heroPairNames();
			KFont.drawText(listRoot, blinkX, blinkY, names[0]);
			KFont.drawText(listRoot, blinkX + 40, blinkY, "＆");
			KFont.drawText(listRoot, blinkX + 48, blinkY, names[1]);
		}
		if( kd.core.UiInput.ok() ) {
			kd.res.SoundBank.playSe("Click");
			kd.core.StoryData.commitRoundPoints();
			if( kd.core.StoryData.round <= 15 && kd.core.StoryData.round % 5 == 0 ) {
				kd.core.StoryData.seedTigerDemo01Vars();
				game.playStoryDemo("TigerDemo01", () -> game.gotoStoryRanking(false));
			} else
				game.gotoStoryRanking(false);
		}
	}
}
