package kd.ui;

/**
 * MatchupState — くみあわせひょう (复刻 KD.exe 状态 15: init sub_45B8F5 / 帧 sub_45BDE8 / 渲染 sub_45B98A L47250-47317)。
 * 布局 (sub_45B98A):
 * - 标题窗 tile(5,1,30,3) → px(40,8) 240×24; 标题 "$1だい　　かいせん$1　くみあわせ　ひょう" @ (80,16)
 *   ($1 = ♥ 字形), 回合数 "%2d" 半宽叠画在「だい」后的留白 @ (104,16);
 * - 面板 = 每场一块: いちどに==2 → 3 块 tile(5,6+6i,30,5) → px(40,48+48i) 240×40 (1 行条目);
 *   3/4 队 → 2 块 tile(5,6+9i,30,8) → px(40,48+72i) 240×64 (2 行条目);
 * - 条目 (j 队): x = 112*(j%2)+56, 名 y = 面板顶+28*(j/2)+12; 「名＆名」= 名@x + ＆@x+40 + 名@x+48;
 *   POINT "%3d POINT" 半宽 @ (x+16, 名y+10); "ＶＳ" @ (148, 面板顶+28) (1 行面板时 y=顶+12);
 * - 玩家队条目名由帧闪烁补画 (tick/5%2, L47339-47347); POINT 常显;
 * - ↑↓ 字形 199/200 @ (156,48)/(156,172) 闪烁滚动 (Cursour SE); 确认 (Click) → sub_45C064 装配 → 状态 11;
 * - 底部 (16,208)「たいせん　あいては　こうなりました」/ (16,224)「それでは　がんばってください」。
 */
class MatchupState extends h2d.Object {

	static final ARROW_UP = 199;   // ▲ (字形 198 是 "ＶＳ" 二字对)
	static final ARROW_DOWN = 200; // ▼

	var game:kd.core.Game;
	var listRoot:h2d.Object;
	var panelRoot:h2d.Object;
	var upArrow:h2d.Bitmap;
	var downArrow:h2d.Bitmap;
	var scrollOffset:Int = 0;
	var built = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		// 首次构建完成章抽签，battleIdx指向玩家所在场。
		KFont.ensure(() -> build());
	}

	/** 面板高瓦片数 (いちどに==2 → 5 / 其余 8, sub_45B98A) */
	function panelTiles():Int return kd.core.StoryData.battleTeams == 2 ? 5 : 8;

	/** 同屏面板数 */
	function visCount():Int return kd.core.StoryData.battleTeams == 2 ? 3 : 2;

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
		// 原版在状态15首次绘制前完成抽签，开帘时即可显示对阵。
		if( kd.core.StoryData.battles.length == 0 ) kd.core.StoryData.newChapter();

		UiKit.menuBackground(this);

		// 标题窗 (40,8) 240×24; ♥だい○○かいせん♥ くみあわせ ひょう @ (80,16), 回合数半宽 @ (104,16)
		UiKit.menuWindowTiles(this, 5, 1, 30, 3, true);
		KFont.drawText(this, 80, 16, "$1だい　　かいせん$1　くみあわせ　ひょう");
		KFont.drawHalf(this, 104, 16, KFont.half2(kd.core.StoryData.round));

		// 面板窗 (静态): 每场一块, y=48+(高+1瓦片)*8*i
		panelRoot = new h2d.Object(this);
		var ph = panelTiles();
		for( i in 0...visCount() )
			UiKit.menuWindowTiles(panelRoot, 5, 6 + (ph + 1) * i, 30, ph, true);

		upArrow = new h2d.Bitmap(KFont.glyphTile(ARROW_UP), this);
		downArrow = new h2d.Bitmap(KFont.glyphTile(ARROW_DOWN), this);
		upArrow.x = 156;
		downArrow.x = 156;
		upArrow.y = 48;
		downArrow.y = 172;

		listRoot = new h2d.Object(this);
		// 底部说明 (静态, 只画一次; 黑底区 y200..240)
		KFont.drawText(this, 16, 208, "たいせん　あいては　こうなりました");
		KFont.drawText(this, 16, 224, "それでは　がんばってください");
		refreshList();
	}

	function refreshList() {
		if( listRoot == null ) return;
		listRoot.removeChildren();
		var S = kd.core.StoryData;
		var bs = S.battles;
		var vis = visCount();
		var ph = panelTiles();
		var blink = (Std.int(game.uiFrame / 5) % 2) == 0;
		upArrow.visible = (scrollOffset > 0) && blink;
		downArrow.visible = (scrollOffset + vis < bs.length) && blink;

		for( i in 0...vis ) {
			var idx = scrollOffset + i;
			if( idx >= bs.length ) break;
			var top = 48 + (ph + 1) * 8 * i;
			var g = bs[idx];
			var isHero = idx == S.battleIdx;
			for( s in 0...g.length ) {
				var teamIdx = g[s];
				var x = 112 * (s % 2) + 56;           // 56 / 168 (sub_45B98A 条目列)
				var y = top + 28 * Std.int(s / 2) + 12;
				var mem = S.teams[teamIdx];
				var heroBlock = isHero && teamIdx == 0;
				// 玩家队名字组由闪烁层绘制 (原版 L47339-47347); POINT 常显
				if( !heroBlock ) {
					KFont.drawText(listRoot, x, y, matchName(mem[0]));
					KFont.drawText(listRoot, x + 40, y, "＆");
					KFont.drawText(listRoot, x + 48, y, matchName(mem[1]));
				} else if( blink ) {
					var names = heroPairNames();
					KFont.drawText(listRoot, x, y, names[0]);
					KFont.drawText(listRoot, x + 40, y, "＆");
					KFont.drawText(listRoot, x + 48, y, names[1]);
				}
				KFont.drawHalf(listRoot, x + 16, y + 10, KFont.half3(S.points[teamIdx]) + " POINT");
			}
			KFont.drawText(listRoot, 148, top + 4 * ph - 4, "ＶＳ"); // v11+4*v14-4: 8 瓦片→顶+28 / 5 瓦片→顶+16
		}
	}

	/** 确认 → sub_45C064 装配: 玩家所在场全队 / 舞台 → 状态 11 开战 */
	function startBattle() {
		var S = kd.core.StoryData;
		if( S.battles.length == 0 ) { game.gotoMenu(); return; }
		game.mode = 1;
		if( kd.res.Assets.STAGE_COUNT <= 8 ) {
			game.stageId = S.round == 17 ? 7 : (S.round - 1) % 6 + 1;
		} else {
			game.stageId = Std.random(kd.res.Assets.STAGE_COUNT - 1) + 1;
			if( game.stageId > 7 ) game.stageId++;
		}
		game.p2Cpu = true;
		var p0 = S.profiles[0];
		// 自创角色: 合成 CharacterDef 注入战斗 (sub_41D84A); 基础角色: 走 roster
		S.playerDef = p0.created ? p0.toDef() : null;
		game.p1Char = p0.baseCharId > 0 ? p0.baseCharId - 1 : 0;
		// 准备室记录 1 = 槽 1 同伴 (C 准备室只画 manager+11816/+11892 两条玩家侧记录, sub_45DC7E
		// L48228-48240 — 旧写 bl[1] 敌队第一人是错的, 结算画面会显示敌人)
		game.p2Char = S.profiles[1].baseCharId > 0 ? S.profiles[1].baseCharId - 1 : 0;
		game.p1Pal = 0;
		game.p2Pal = 1;
		game.gotoBattle();
	}

	public function tick() {
		if( !built ) return;
		if( game.inTransition() ) { refreshList(); return; }
		var S = kd.core.StoryData;

		if( S.round > 20 ) {
			game.gotoMenu();
			return;
		}

		var bs = S.battles;
		var vis = visCount();
		var delta = (kd.core.UiInput.playerDirection(0, 1) ? 1 : 0) - (kd.core.UiInput.playerDirection(0, 0) ? 1 : 0);
		if( delta != 0 ) {
			scrollOffset = Std.int(Math.max(0, Math.min(Math.max(0, bs.length - vis), scrollOffset + delta)));
			kd.res.SoundBank.playSe("Cursour");
		}
		// 闪烁层每 tick 重画
		refreshList();

		if( kd.core.UiInput.confirm() ) {
			kd.res.SoundBank.playSe("Click");
			startBattle();
		}
	}
}
