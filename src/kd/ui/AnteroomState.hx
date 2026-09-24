package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Palette;
import kd.parsers.Types;
import kd.res.Assets;
import kd.res.Kd;

/**
 * AnteroomState — 回合结算/准备室 (原版状态 19, sub_45DC7E/sub_45E773)。
 *
 * 逆向要点 (KD.exe.c):
 * - 布局 sub_45E15F(this,0): 标题窗 (9,3,22x14) + 副题窗 (11,1,18x4) + 标题文字
 *   `しゅつじょうせんしゅ　ひかえしつ` 居中 @ (160-2*len,20) + Anteroom.bmp (110x78 @ 104,48)
 *   + 菜单窗 (8,18,24x5);
 * - 菜单 2x2 (strings @ VA 0x4B2B6C):
 *   0 つぎのしあい @ (96,152)   1 ステータス @ (168,152)
 *   2 ランキング @ (96,168)     3 きろく @ (168,168);
 *   可见性 (sub_45E15F): i==0 恒显, i==1 需 +2566, i==2 需 +2568, i==3 恒显;
 *   (+2566=0 当 story 章节号==0x11 且进度>1; +2568=0 当章节号>=0x11, sub_45DC7E L48214-48220)
 * - 光标 ">>" @ (72*(sel%2)+86, 16*(sel/2)+152) (sub_45E773 L48640);
 *   左右输入仅换列: sel=(sel+dir+2)%2+2*(sel/2); 上下输入仅换行: sel=(sel+2*dir+4)%4;
 *   sel==2 不可选时回 0, sel==0 不可选时回 1 (L48544-48547);
 * - 确认分派 (sub_45E773 L48569-587): 0→次战(状态15), 1→ステータス(状态14),
 *   2→ランキング(状态17), 3→きろく(状态20);
 * - 角色动作状态 +13100 (sub_45DC7E L48244-48256): 持武器→4; (玩家队名次<3 且同场队伍>2) 或
 *   名次==1(刚胜) → rand()%3+1 (1/2/3); 名次≥3 → rand()%4+100 (100..103);
 *   人物 = 玩家侧两条 76B 记录 (manager+11816/+11892 = 槽0玩家+槽1同伴), 只画玩家侧 (L48228-48240);
 * - 渲染 (sub_45E773): 帧选择 = AnteroomCG[152字节/帧 基址 + (dword_4B93B0/5 或 /10 或 /3 或 /12)
 *   摆动位决定 ±1 帧]; 站位 case1/3/4: (144,112)/(176,112) flip=i==1;
 *   case2: (152,112)/(167,112) + 第二组摆人; case0x64/0x67: (160,112±3);
 *   case1/3 帧 152*(sway+0/5), case2 帧 152*(sway+2)+第二组 608, case4 帧 152*(sway+13),
 *   case100 帧 152*(sway+9-2*(i==1)), case101 帧 152*(sway+11), case102 帧 152*(sway+15)。
 */
class AnteroomState extends h2d.Object {

	// 菜单文案 = exe VA 0x4B2B6C 起原始 Shift-JIS 字符串
	static final MENU = ["つぎのしあい", "ステータス", "ランキング", "きろく"];
	// 标题 = VA 0x4B2B30, lstrlen=32 SJIS 字节 (16 全角字) → x = 160-32 = 96
	static inline var TITLE = "しゅつじょうせんしゅ　ひかえしつ";
	static inline var CURSOR_STR = ">>";

	var game:kd.core.Game;
	var tickCount = 0;
	var promptArrow:h2d.Object;
	var sel = 0;
	var sp1:FighterSprite;
	var sp2:FighterSprite;
	var sp3:FighterSprite; // case2 第二组摆人 (同一对记录的另一姿态, C +13104 基址复用 L48677-48689)
	var sp4:FighterSprite;
	var menuRoot:h2d.Object;
	var cursor:h2d.Bitmap;
	var loaded = 0;
	var total = 2;
	var banner:h2d.Object;
	// +2566 (つぎのしあい可选) / +2568 (ランキング可选) — 故事章节控制, 默认 1
	var nextAvail = 1;
	var rankAvail = 1;
	// +13100 动作状态 (1/2/3=日常, 4=持械, 100..103=败者/终章)
	var actState = 1;
	// +13112 动画基址 (AnteroomCG 内帧摆动锚点): 0..N-152
	var animBase = 0;
	// +13101 提示集 (0=无提示, 直接进菜单; 1..4 = 胜/负/败者复活的提示页)
	var msgSet = 0;
	// +2564 提示页号 (0=菜单模式, 1..3=提示页)
	var msgPage = 0;
	// 联赛顺位 (+13060[0]; 用于提示集 1/2 的分支)
	var standing = 1;

	public function new(game:kd.core.Game, ?messages:Bool = true) {
		super();
		this.game = game;
		if( game.mode == 1 ) {
			var S = kd.core.StoryData;
			rankAvail = S.round < 17 ? 1 : 0;
			standing = leagueStanding();
			// 原版 sub_45DC7E L48214-48218: 第 17 回合非第 1 名时, 禁用次战选项 (+2566=0), 初始光标强制移到状态 (sel=1)
			if( S.round == 17 && standing > 1 ) {
				nextAvail = 0;
				sel = 1;
			}
		}

		// +13100 分派 (sub_45DC7E L48244-48255): either player holding a weapon selects pose 4.
		// 否则 (玩家队名次 +13044 < 3 且 同场队伍数 +11812 > 2) 或 名次==1 → rand%3+1 (庆祝 1/2/3);
		// 名次>=3 (本章败退) → rand%4+100 (100..103 败者/终章姿势)。
		// 名次取自 +13044[0]：本场刚打完 = resultRanks；读档后 = 存档恢复的 playerRank；0 = 未知/未开打。
		var initializePose = game.mode != 1 || kd.core.StoryData.anteroomPose == 0;
		if( initializePose ) {
			var rank = 0;
			var teams = 2;
			if( game.mode == 1 ) {
				var S = kd.core.StoryData;
				rank = S.playerRoundRank();
				teams = S.battleTeams; // +11812 = いちどにたたかうチームすう (2..4)
			}
			var isWinner = (rank <= 0 || rank == 1 || (rank < 3 && teams > 2));
			actState = isWinner ? Std.int(Math.random() * 3) + 1 : Std.int(Math.random() * 4) + 100;
			if( game.mode == 1 && (kd.core.StoryData.heldWeapons[0] != 0 || kd.core.StoryData.heldWeapons[1] != 0) )
				actState = 4;
			if( actState > 103 || (actState > 4 && actState < 100) ) actState = 1;
			if( game.mode == 1 ) kd.core.StoryData.anteroomPose = actState;
		} else actState = kd.core.StoryData.anteroomPose;

		// +13101 提示集 (sub_45DC7E L48257-48279): 仅当上一状态 (+112) 不是 きろく(20)/コンフィグ(4) 时才置位。
		// 回合 17: 联赛顺位 ==1 → 1 (「つぎは　さいごの　しあいだ！」) 否则 → 2 (「のがしてしまった…」);
		// 回合 >17: 上一场是美铃 (BossType 1) → 4, 否则 → 3。提示集非 0 时页号从第 1 页开始。
		if( initializePose && messages && game.mode == 1 ) {
			var S = kd.core.StoryData;
			if( S.round == 17 ) {
				// 原版 sub_45DC7E L48268-48273: 若刚从普通美铃战败回退 (finalSetup==3), 播放提示集 4
				if( S.finalSetup == 3 ) msgSet = 4;
				else msgSet = standing == 1 ? 1 : 2;
			} else if( S.round > 17 ) msgSet = (S.finalSetup == 3) ? 4 : 3;
		}
		msgPage = msgSet != 0 ? 1 : 0;
		// 帧基址随 tick 摆动在渲染时计算 (dword_4B93B0 = 全局 tick)

		// 原版 sub_45E15F(-1) 全量重绘 = sub_451EB5(1,1) 洋红背景 + 各子窗
		UiKit.menuBackground(this);
		// 上部菜单/标题窗 + Anteroom.bmp (110x78 @ x=104,y=48)
		UiKit.menuWindowTiles(this, 9, 3, 22, 14, true);
		UiKit.menuWindowTiles(this, 11, 1, 18, 4, true);
		// 标题 @ (160-lstrlenA, 20): lstrlen 按 SJIS 字节计=32 (全角=2字节/字) → x=96 (L48415)
		KFont.drawText(this, 160 - 4 * TITLE.length, 20, TITLE, 0);
		if( Assets.anteroomBmp != null ) {
			var t = Bmp2Tile.get("anteroom", Assets.anteroomBmp, Assets.anteroomBmp.palette, -1);
			var bg = new h2d.Bitmap(t, this);
			bg.x = 104;
			bg.y = 48;
		}

		// 底部文案 (sub_45E15F(this,1)): 页模式按 msgSet/msgPage, 菜单模式按 sel 提示
		banner = new h2d.Object(this);
		KFont.ensure(() -> refreshBanner());

		// 双方身体贴图 (AnteroomBody%02d.bmp, 文件号 = 流派 TYPE+1); 第二组摆人共用同一贴图。
		// 角色取自 profile (manager +11816/+11892), 而非 game.p1Char/p2Char —— 读档后后者是陈旧值。
		loadBody(profileDef(0), 0, sp -> {
			sp1 = sp;
			if( sp != null ) sp3 = cloneBody(profileDef(0), 0);
			onLoaded();
		});
		loadBody(profileDef(1), 1, sp -> {
			sp2 = sp;
			if( sp != null ) sp4 = cloneBody(profileDef(1), 1);
			onLoaded();
		});

		// 2x2 菜单窗 + 选项 (sub_45E15F L48431/48451-48455)
		UiKit.menuWindowTiles(this, 8, 18, 24, 5, true);
		menuRoot = new h2d.Object(this);
		KFont.ensure(() -> {
			for( i in 0...4 ) {
				// 原版 sub_45E15F L48451-48455:
				// i==0 (次战) 由 nextAvail 控制; i==2 (排行) 由 rankAvail 控制; i==1 (状态) 与 i==3 (记录) 恒显
				var show = (i == 0 ? nextAvail != 0 : (i == 2 ? rankAvail != 0 : true));
				if( !show ) continue;
				KFont.drawText(menuRoot, 72 * (i % 2) + 96, 16 * Std.int(i / 2) + 152, MENU[i]);
			}
			// 光标 ">>" @ (72*(sel%2)+86, 16*(sel/2)+152) (sub_45E773 L48640)
			cursor = new h2d.Bitmap(KFont.sheet.sub(8 * (54 % 16), 8 * Std.int(54 / 16), 8, 8), menuRoot);
			refreshCursor();
		});
	}

	/** 玩家侧两名角色定义 (原版 sub_45DC7E L48230-48239: manager + 11816 + 76*i 的 76B 档案) */
	function profileDef(i:Int):CharacterDef {
		if( game.mode == 1 ) {
			var p = kd.core.StoryData.profiles[i];
			// profile+18 (baseCharId) > 0 → 选了基础角色, 直接用 CharData; 否则为自创 (用 profile 生成值)
			if( p.baseCharId > 0 && p.baseCharId <= Assets.chars.length ) return Assets.chars[p.baseCharId - 1];
			return p.toDef();
		}
		return Assets.chars[(i == 0 ? game.p1Char : game.p2Char) % Assets.chars.length];
	}

	/** 联赛顺位 (+13060[0]): 比玩家点数高的队数 + 1 */
	function leagueStanding():Int {
		var S = kd.core.StoryData;
		var r = 1;
		if( S.points.length > 0 ) for( p in S.points ) if( p > S.points[0] ) r++;
		return r;
	}

	/**
	 * 底部文案 (sub_45E15F(this,1) 的 switch 分支):
	 * - msgPage != 0: 提示页 (msgSet 1..4, 见 refreshBanner 的表);
	 * - msgPage == 0: 菜单提示, 按 sel 取 byte_4B2D84/4B2DA0/4B2DD0/4B2E00。
	 */
	function refreshBanner() {
		if( banner == null ) return;
		banner.removeChildren();
		var lines = msgPage != 0 ? msgPageLines() : menuHintLines();
		for( l in lines ) KFont.drawText(banner, 16, l.y, l.s, 0);
		promptArrow = KFont.drawText(banner, 156, 232, "↓");
		updatePromptArrow();
	}

	function updatePromptArrow() {
		if( promptArrow != null ) promptArrow.visible = msgPage != 0 && Std.int(game.uiFrame / 5) % 2 == 0;
	}

	function msgPageLines():Array<{ y:Int, s:String }> {
		var out:Array<{ y:Int, s:String }> = [];
		var p = msgPage;
		switch( msgSet ) {
			case 1: // 回合 17 且联赛顺位 1: 最终战前夕
				if( p == 1 ) out.push({ y: 208, s: "つぎは　さいごの　しあいだ！" });
				else if( p == 2 ) {
					out.push({ y: 208, s: "きみたちが　やられるか、それとも　このしあいに　しょうりするかは" });
					out.push({ y: 224, s: "きみたち　しだいだ…" });
				} else out.push({ y: 208, s: "ゆうしょうを　めざし　がんばってくれ！！" });
			case 2: // 回合 17 且已无望优胜
				if( p == 1 ) out.push({ y: 208, s: "きみたちは　おしくも　ゆうしょうを　のがしてしまった…" });
				else out.push({ y: 208, s: "データをきろくし　さいチャレンジしてくれ！" });
			case 3: // 回合 >17 落败
				if( p == 1 ) out.push({ y: 208, s: "まけてしまった　きみたちに　もういちど　チャンスを　あたえよう" });
				else out.push({ y: 208, s: "このチャンスを　いかして　ぜったいに　かちぬいてくれ！" });
			case 4: // 回合 >17 美铃结局
				if( p == 1 ) out.push({ y: 208, s: "みすずは　まんぞくしたのか　かえっていった。" });
				else out.push({ y: 208, s: "きを　とりなおして　チャンピオンに　ちょうせんだ！" });
			default:
		}
		return out;
	}

	function menuHintLines():Array<{ y:Int, s:String }> {
		var s = switch( sel ) {
			case 1: "キャラの　ステータスを　みることが　できます";
			case 2: "げんざいの　ランキングを　かくにん　できます";
			case 3: "データを　きろくすることが　できます";
			default: "つぎのしあいに　すすみます";
		}
		return [{ y: 208, s: s }];
	}

	/**
	 * 身体贴图 (原版 sub_45DC7E L48230-48233):
	 * 文件号 = `_GetRuntimeOwnsLifetime(profile) + 1`，该函数即 profile+16 = **TYPE (流派)**，
	 * `>=4 → 0`，故文件 = 01..04。此前误用肤色 Skin(part) 作文件名；Skin 只用于 L48234-48235
	 * `sub_478523(文件, 0, profile+26)` 的调色板 SkinColor 覆盖。
	 */
	function loadBody(def:CharacterDef, playerIdx:Int, done:Null<FighterSprite>->Void) {
		var n = (def.typeId % 4) + 1;
		var cached = Assets.anteroomBodyBmp.get(n);
		if( cached != null ) {
			done(makeSprite(cached, def, playerIdx));
			return;
		}
		Kd.load('Graphic/AnteroomBody${StringTools.lpad(Std.string(n), "0", 2)}.bmp', b -> kd.parsers.Bmp.parse(b), bmp -> {
			if( bmp != null ) Assets.anteroomBodyBmp.set(n, bmp);
			done(bmp != null ? makeSprite(bmp, def, playerIdx) : null);
		});
	}

	/** 第二组摆人 (case2 专用): 从已缓存 bmp 再造一个精灵 (Assets.anteroomBodyBmp 已由首次 loadBody 填充) */
	function cloneBody(def:CharacterDef, playerIdx:Int):FighterSprite {
		var bmp = Assets.anteroomBodyBmp.get((def.typeId % 4) + 1);
		if( bmp == null ) return null;
		return makeSprite(bmp, def, playerIdx);
	}

	function makeSprite(bmp:kd.parsers.Types.BMPImage, def:CharacterDef, playerIdx:Int):FighterSprite {
		var sp = new FighterSprite(this);
		// 调色板 (sub_478523(File,0,skinId) L48235): a2 写死 0 → **两人均 01pPalette.bin**,
		// 再叠加 SkinColor(profile+26 = Skin) 覆盖, 透明索引 0 — 衣色一致, 仅肤/发色分;
		// (playerIdx 不参与调色: 旧码按 playerIdx 换板致 2P 衣色不同, 用户实机报告)
		var pal = Palette.clone(Assets.palettes[0]);
		var skin = Assets.skinColors.get(def.skinId);
		if( skin != null ) pal = Palette.applySkin(pal, skin);
		// 缓存键含 身体图(typeId) 与 调色板(skinId); 队伍色恒 01p 不进键
		sp.bodyTile = Bmp2Tile.get('antrbody${def.typeId % 4}_p0_${def.skinId}', bmp, pal, 0);
		sp.faceTile = Bmp2Tile.get('face', Assets.faceBmp, Assets.faceBmp.palette, 0);
		sp.headTile = Bmp2Tile.get('head_p0_${def.skinId}', Assets.headBmp, pal, 0);
		sp.patterns = Assets.anteroomTp;
		sp.faceId = def.faceId;
		sp.headId = def.headId;
		return sp;
	}

	function onLoaded() {
		loaded++;
		if( loaded < total ) return;
		if( sp1 != null ) setup(sp1, profileDef(0), 1);
		if( sp2 != null ) setup(sp2, profileDef(1), -1);
		if( sp3 != null ) setup(sp3, profileDef(0), 1);
		if( sp4 != null ) setup(sp4, profileDef(1), -1);
	}

	function setup(sp:FighterSprite, def:CharacterDef, facing:Int) {
		sp.faceId = def.faceId;
		sp.headId = def.headId;
		sp.flipped = facing > 0;
	}

	function refreshCursor() {
		if( cursor == null ) return;
		cursor.x = 72 * (sel % 2) + 86;
		cursor.y = 16 * Std.int(sel / 2) + 152;
		// 提示页模式下菜单/h光标不显示 (原版 sub_45E773 仅 +2564==0 时处理菜单)
		cursor.visible = msgPage == 0;
		if( menuRoot != null ) menuRoot.visible = msgPage == 0;
	}

	/** 菜单可用性 (sub_45E15F L48453): sel==0 需 nextAvail, sel==2 需 rankAvail, 1 与 3 恒可用 */
	function selectable(i:Int):Bool {
		return (i == 0 ? nextAvail != 0 : (i == 2 ? rankAvail != 0 : true));
	}

	/**
	 * 帧选择 (sub_45E773 case 分支语义):
	 * dword_4B93B0(全局 tick) 除数依 case 而定, 摆动位 (>5 或 %2) 决定 +0/+1 帧;
	 * 帧偏移基址 +13112 (0) 上叠加 152*case偏移。
	 */
	function frameFor(idx:Int):Int {
		var n = Assets.anteroomCg.length;
		if( n == 0 ) return 0;
		var t = game.uiFrame;
		var f:Int;
		var swayTick:Int;
		switch( actState ) {
			case 1: swayTick = Std.int(t / 2); f = (swayTick % 10 > 5 ? 1 : 0) + 0; // 帧 152*sway
			case 2: swayTick = Std.int(t / 10); f = (swayTick % 2) + 2;             // 帧 152*(sway+2)
			case 3: swayTick = Std.int(t / 2); f = (swayTick % 10 > 5 ? 1 : 0) + 5; // 帧 152*(sway+5)
			case 4: swayTick = Std.int(t / 2); f = (swayTick % 10 > 5 ? 1 : 0) + 13;// 帧 152*(sway+13)
			case 100: swayTick = Std.int(t / 2); f = (swayTick % 10 > 5 ? 1 : 0) + (idx == 1 ? 7 : 9); // 9-2*(i==1)
			case 101: swayTick = Std.int(t / 3); f = (swayTick % 10 > 5 ? 1 : 0) + 11;
			case 102: swayTick = Std.int(t / 12); f = (swayTick % 2) + 15;
			case 103: swayTick = Std.int(t / 2); f = (swayTick % 10 > 5 ? 1 : 0) + (idx == 0 ? 7 : 9); // 1P 败者 7/8, 2P 胜者 9/10
			default: swayTick = Std.int(t / 2); f = (swayTick % 10 > 5 ? 1 : 0) + 0;
		}
		// 152 字节/帧: AnteroomCG 帧 = 摆动选择帧号 (原版 v39 = char*基址偏移, 除以帧尺寸 152 得帧号)
		f = f % n;
		return f >= 0 ? f : 0;
	}

	public function tick() {
		tickCount++;

		// 角色渲染 (sub_45E773 case): 站位依 +13100
		renderPair();
		updatePromptArrow();

		if( game.inTransition() ) return;

		// 提示页 (sub_45E773 L48548-48565: +2564 != 0 时 A 只翻页, 菜单不处理)
		if( msgPage != 0 ) {
			if( kd.core.UiInput.confirm() ) {
				kd.res.SoundBank.playSe("Click");
				msgPage++;
				if( msgPage == 4 && msgSet == 1 ) msgPage = 0;                                // 3 页后进菜单
				else if( msgPage == 3 && (msgSet == 2 || msgSet == 3 || msgSet == 4) ) msgPage = 0; // 2 页后进菜单
				refreshBanner();
				refreshCursor();
			}
			return;
		}

		// 2x2 菜单导航 (sub_45E773 L48533-48549):
		// 左右输入仅换列, 上下输入仅换行; 不可选项回跳
		var left = kd.core.UiInput.playerDirection(0, 2);
		var right = kd.core.UiInput.playerDirection(0, 3);
		var up = kd.core.UiInput.playerDirection(0, 0);
		var down = kd.core.UiInput.playerDirection(0, 1);
		var hdir = (right ? 1 : 0) - (left ? 1 : 0);
		var vdir = (down ? 1 : 0) - (up ? 1 : 0);
		if( hdir != 0 ) {
			sel = (sel + hdir + 2) % 2 + 2 * Std.int(sel / 2);
			kd.res.SoundBank.playSe("Cursour");
		} else if( vdir != 0 ) {
			sel = (sel + 2 * vdir + 4) % 4;
			kd.res.SoundBank.playSe("Cursour");
		}
		if( sel == 2 && rankAvail == 0 ) sel = 0;
		if( sel == 0 && nextAvail == 0 ) sel = 1;
		refreshCursor();
		refreshBanner();

		if( kd.core.UiInput.confirm() ) {
			// 确认音 (sub_45E773 L48553: sub_476DC7(0,0) 即播 Click, 先于菜单分派)
			kd.res.SoundBank.playSe("Click");
			// 确认分派 (sub_45E773 L48569-587): 0 次战 / 1 ステータス / 2 ランキング / 3 きろく
				switch( sel ) {
				case 0:
					if( nextAvail == 0 ) return;
					if( game.mode == 1 ) {
						var S = kd.core.StoryData;
						if( S.round < 17 ) {
							S.round++;
							S.battles = [];
							S.resultRanks = [];
							S.resultCommitted = false;
							game.gotoMatchup();
						} else if( S.round == 17 ) {
							game.playStoryDemo("TigerDemo02", () -> {
								S.round = 18;
								game.startStoryFinalBattle(S.pitCount > 6 ? 1 : 3);
							});
						} else if( S.round == 18 ) game.startStoryFinalBattle(1);
						else if( S.round == 19 ) game.startStoryFinalBattle(2);
						else if( S.round == 20 ) game.startStoryFinalBattle(4);
						else game.gotoMenu();
					} else game.gotoBattle();
				// ステータス → 状态 14 相位 2 (准备室属性确认; sub_45E773 L48573:
				// +108=14, +2562=2, +2516=2, +2564=0)
				case 1:
					if( game.mode == 1 ) {
						game.storyEditIdx = 0;
						game.storySelectPhase = 2;
						game.gotoStoryCharSelect();
					} else game.gotoCharSelect();
				case 2: if( game.mode == 1 ) game.gotoStoryRanking(true); else game.gotoStageSelect();
				default: if( game.mode == 1 ) game.gotoStorySave(false); else game.gotoTitle();
			}
		}
		if( kd.core.UiInput.cancel() ) {
			if( game.mode != 1 ) game.gotoTitle();
		}
}

	/** 双人渲染 (sub_45E773 各 case 站位) */
	function renderPair() {
		var n = Assets.anteroomCg.length;
		if( n == 0 ) return;
		if( sp3 != null ) sp3.visible = (actState == 2);
		if( sp4 != null ) sp4.visible = (actState == 2);
		switch( actState ) {
			case 2:
				// case 2 (L48661-48689): 主组 x=15j+152, flip=(j==0), 帧 152*((tick/10)%2+2) 交替;
				// 第二组 (同一对记录的另一姿态) x=168-17j, y=112+2*((tick/10)%2) 上下摆动,
				// 帧 = 基址+608 固定 (= 4 帧), flip=(j==1), 后画盖在主组上
				if( sp1 != null ) place(sp1, game.p1Char, 0, 152, 112, true, frameFor(0));
				if( sp2 != null ) place(sp2, game.p2Char, 1, 167, 112, false, frameFor(1));
				var sway2 = 112 + 2 * (Std.int(game.uiFrame / 10) % 2);
				if( sp3 != null ) place(sp3, game.p1Char, 0, 168, sway2, false, 4 % n);
				if( sp4 != null ) place(sp4, game.p2Char, 1, 151, sway2, true, 4 % n);
			case 100:
				// case 0x64 (L48725-48743): (160, 112-3*n), flip=(n==0); 1P(n=0) 112 胜者在前, 2P(n=1) 109 败者在后
				if( sp1 != null ) place(sp1, game.p1Char, 0, 160, 112, true, frameFor(0));
				if( sp2 != null ) place(sp2, game.p2Char, 1, 160, 109, false, frameFor(1));
			case 102:
				// case 0x66 (L48761-48777): jj=0..1, (32jj+144, 112), flip=(jj==0)
				// 1P(jj=0) flip=true, 2P(jj=1) flip=false
				if( sp1 != null ) place(sp1, game.p1Char, 0, 144, 112, true, frameFor(0));
				if( sp2 != null ) place(sp2, game.p2Char, 1, 176, 112, false, frameFor(1));
			case 103:
				// case 103 (L48780-48800): kk=0..1, (160, 112-3*kk), flip=(kk==0)
				// kk=0: 2P(v5=1) 112 胜者在前 flip=true; kk=1: 1P(v5=0) 109 败者在后 flip=false
				if( sp2 != null ) place(sp2, game.p2Char, 1, 160, 112, true, frameFor(1));
				if( sp1 != null ) place(sp1, game.p1Char, 0, 160, 109, false, frameFor(0));
			default:
				// case 1/3/4/101: (144,112)/(176,112) flip=i==1
				if( sp1 != null ) place(sp1, game.p1Char, 0, 144, 112, false, frameFor(0));
				if( sp2 != null ) place(sp2, game.p2Char, 1, 176, 112, true, frameFor(1));
		}
	}

	function place(sp:FighterSprite, charId:Int, idx:Int, x:Int, y:Int, flip:Bool, f:Int) {
		sp.visible = true;
		sp.x = x;
		sp.y = y;
		var weaponId = game.mode == 1 && actState == 4 && (sp == sp1 || sp == sp2)
			? kd.core.StoryData.heldWeapons[idx] : 0;
		sp.setPreviewFrame(Assets.anteroomCg[f], flip, weaponId);
	}
}
