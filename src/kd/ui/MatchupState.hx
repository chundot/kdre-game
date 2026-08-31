package kd.ui;

/**
 * MatchupState — くみあわせひょう (复刻 KD.exe 状态 15: init sub_45B8F5 / 帧 sub_45BDE8 / 渲染 sub_45B98A)。
 * 每章对战表: 一行 = 一场比赛 = いちどにたたかうチームすう (2..4) 支队伍, 每队 2 名成员;
 * 2 队场画「成员＆成员 ＶＳ 成员＆成员」, 3-4 队场因窗宽所限每队只画 1 号成员 (复刻简化);
 * 玩家所在场的玩家队名字按 tick/5%2 闪烁 (L47339-47347); 每队名下显示 POINT;
 * ↑↓ 滚动 (Cursour SE), 确认 → sub_45C064 装配 → 状态 11 开战 (Click SE)。
 */
class MatchupState extends h2d.Object {

	static final ARROW_UP = 198;
	static final ARROW_DOWN = 200;

	var game:kd.core.Game;
	var listRoot:h2d.Object;
	var heroRoot:h2d.Object;
	var upArrow:h2d.Bitmap;
	var downArrow:h2d.Bitmap;
	var scrollOffset:Int = 0;
	var tickCount = 0;
	var built = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		// 章抽签在首个 tick 进行 (battleIdx 指向玩家所在场); 16 章打完回模式菜单
		KFont.ensure(() -> build());
	}

	function heroPairNames():Array<String> {
		// 玩家队名 = profile 名字 (自创) 或基础角色名 (点阵字体无 ASCII, 禁用英文回退)
		var names = [];
		for( i in 0...2 ) {
			var p = kd.core.StoryData.profiles[i];
			if( p.baseCharId > 0 ) names.push(kd.res.Assets.chars[p.baseCharId - 1].name);
			else names.push(p.name != "" ? p.name : "ゆうしゃ");
		}
		return names;
	}

	function matchName(id:Int):String {
		return kd.res.Assets.chars[id % kd.res.Assets.chars.length].name;
	}

	function build() {
		if( built ) return;
		built = true;

		UiKit.menuBackground(this);

		// 标题窗 (5,1 / 30x3): 「だい○かいせん　くみあわせ　ひょう」 单串居中 (数字嵌在だい/かいせん之间)
		UiKit.menuWindowTiles(this, 5, 1, 30, 3, true);
		KFont.drawText(this, 160, 16, "だい" + KFont.fw(kd.core.StoryData.round) + "かいせん　くみあわせ　ひょう", 4);

		UiKit.menuWindowTiles(this, 4, 5, 32, 16, true);

		upArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (ARROW_UP % 16), 8 * Std.int(ARROW_UP / 16), 8, 8), this);
		downArrow = new h2d.Bitmap(KFont.sheet.sub(8 * (ARROW_DOWN % 16), 8 * Std.int(ARROW_DOWN / 16), 8, 8), this);
		upArrow.x = 156;
		downArrow.x = 156;

		listRoot = new h2d.Object(this);
		heroRoot = new h2d.Object(this);
		// 底部说明 (静态, 只画一次)
		KFont.drawText(this, 16, 192, "たいせん　あいては　こうなりました");
		KFont.drawText(this, 16, 208, "それでは　がんばってください");
		refreshList();
	}

	/** 每场队伍块 x 坐标与 ＶＳ 分隔位置 (窗内沿 x≈40..248) */
	static function layout(n:Int):{ xs:Array<Int>, vs:Array<Int> } {
		return switch( n ) {
			case 2: { xs: [40, 176], vs: [152] };
			case 3: { xs: [40, 116, 192], vs: [92, 168] };
			default: { xs: [40, 94, 148, 202], vs: [76, 130, 184] };
		};
	}

	function refreshList() {
		if( listRoot == null ) return;
		listRoot.removeChildren();
		var S = kd.core.StoryData;
		var bs = S.battles;
		var blink = (Std.int(tickCount / 5) % 2) == 0;
		upArrow.visible = (scrollOffset > 0) && blink;
		downArrow.visible = (scrollOffset < bs.length - 3) && blink;

		// 每场占 40px 两行 (名字行 + POINT 行), 可见 3 场
		for( i in 0...3 ) {
			var idx = scrollOffset + i;
			if( idx >= bs.length ) break;
			var y = 52 + i * 40;
			var g = bs[idx];
			var isHero = idx == S.battleIdx;
			var lay = layout(g.length);
			for( s in 0...g.length ) {
				var teamIdx = g[s];
				var x = lay.xs[s];
				var mem = S.teams[teamIdx];
				var heroBlock = isHero && teamIdx == 0;
				// 玩家队名字组由闪烁层绘制 (原版 L47339-47347)
				if( !heroBlock ) {
					KFont.drawText(listRoot, x, y, matchName(mem[0]));
					if( g.length == 2 ) {
						KFont.drawText(listRoot, x + 48, y, "＆");
						KFont.drawText(listRoot, x + 64, y, matchName(mem[1]));
					}
				}
				// POINT (每队名下一行)
				if( g.length == 2 ) KFont.drawText(listRoot, x, y + 12, KFont.fw(S.points[teamIdx]) + "　ＰＯＩＮＴ");
				else KFont.drawText(listRoot, x, y + 12, KFont.fw(S.points[teamIdx]));
			}
			for( vi in 0...lay.vs.length ) KFont.drawText(listRoot, lay.vs[vi], y, "ＶＳ");

			// 玩家队闪烁层 (tick/5%2)
			if( isHero && blink ) {
				var names = heroPairNames();
				var hi = 0;
				for( s in 0...g.length ) {
					if( g[s] != 0 ) continue;
					var x = lay.xs[s];
					KFont.drawText(heroRoot, x, y, names[0]);
					if( g.length == 2 ) {
						KFont.drawText(heroRoot, x + 48, y, "＆");
						KFont.drawText(heroRoot, x + 64, y, names[1]);
					}
					hi++;
				}
			}
		}
	}

	/** 确认 → sub_45C064 装配: 玩家所在场全队 / 舞台 → 状态 11 开战 */
	function startBattle() {
		var S = kd.core.StoryData;
		if( S.battles.length == 0 ) { game.gotoMenu(); return; }
		game.mode = 1;
		game.stageId = S.round == 17 ? 7 : (S.round >= 18 ? 8 : (S.round - 1) % 6 + 1);
		game.p2Cpu = true;
		var p0 = S.profiles[0];
		// 自创角色: 合成 CharacterDef 注入战斗 (sub_41D84A); 基础角色: 走 roster
		S.playerDef = p0.created ? p0.toDef() : null;
		game.p1Char = p0.baseCharId > 0 ? p0.baseCharId - 1 : 0;
		var bl = S.battles[S.battleIdx];
		game.p2Char = bl.length > 1 ? S.teams[bl[1]][0] : 1;
		game.p1Pal = 0;
		game.p2Pal = 1;
		game.gotoBattle();
	}

	public function tick() {
		tickCount++;
		if( !built || game.inTransition() ) return;
		var S = kd.core.StoryData;

		if( S.round > 20 ) {
			game.gotoMenu();
			return;
		}

		// 章未抽签 (首入 / 上一场结算后) → 抽签
		if( S.battles.length == 0 ) S.newChapter();

		var bs = S.battles;
		var moved = false;
		if( kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W) ) {
			if( scrollOffset > 0 ) { scrollOffset--; moved = true; }
		}
		if( kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S) ) {
			if( scrollOffset < bs.length - 3 ) { scrollOffset++; moved = true; }
		}
		if( moved ) kd.res.SoundBank.playSe("Cursour");
		// 闪烁层每 tick 重画
		refreshList();

		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			kd.res.SoundBank.playSe("Click");
			startBattle();
		}
	}
}
