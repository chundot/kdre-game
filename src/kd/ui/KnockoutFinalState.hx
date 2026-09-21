package kd.ui;

import kd.res.Assets;

/**
 * 状态 25→26：最终发表。
 * 相位 0 = 个人表彰式 (sub_4710B5/sub_47188C): KK_Result2.bmp 绿板底, 五项奖惩逐项
 *   4×60 tick 揭晓 (奖名 → 队/成员名 → 点数入账 → 空拍), 第3项无 whistle (L56019);
 *   开场白/结束语打字机横幅 @(16,200) 288x32; BGM 帧260 KK_Result1 一声 + 帧500
 *   KK_Result2 循环; seg1-5 间 A 跳当前相位 (L55947); seg6 满540 → 相位1。
 * 相位 1 = 领奖台 (sub_471F33/sub_4724BD): KK_Result3 演示, 名次 4→1 逐段揭晓,
 *   前3名队候补0上演员 #(2+count) 走 *3rd/*2nd/*1st, 同分名次共享标签 (x 偏移);
	 *   开场/尾段信息打完后分别等 >120 / ≥300 tick；状态26不接受 A 快进。
 */
class KnockoutFinalState extends h2d.Object {
	var game:kd.core.Game;
	var demo:DemoPlayer;
	var overlay:h2d.Object;
	var built = false;
	var phase = 0;
	var leaving = false;

	// 相位0: 表彰式
	var awards:Array<{name:String, delta:Int, team:Int, member:Int}> = null;
	var seg = 0;              // 0 开场, 1..5 各奖, 6 收尾
	var segTick = 0;
	var lastPhase = -1;       // 已进入的 60 tick 相位
	var committed:Array<Bool> = [false, false, false, false, false];
	var banner = "";
	var bannerLen = 0;        // 打字机已消费字符 (4 tick/字)
	var bannerWait = 0;       // \w[N] 停顿计数 (C sub_47F211 控制码)
	var bannerDelay = 4;
	var bannerSpeed = 4;
	var bannerCompleteTicks = 0; // C text+552: only increments after the entire string finishes
	var bannerWin:h2d.Object = null;
	var bgmSting = false;
	var bgmLoop = false;

	// 相位1: 领奖台
	var podSeg = 0;           // 1..4 = 揭晓名次 4..1, 5 = 收尾信息
	var podTick = 0;
	var podActor = 2;         // 下一个领奖台演员槽 (C #(2+*+2528))
	var podTied:Array<Int> = [];
	var podRemaining = 0;
	var podAnnouncedRanks = 0;

	static inline var PHASE_TICKS = 60;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		awards = game.knockout.computeAwards();
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return; built = true;
		if( Assets.kkResult2 != null ) {
			var b = new h2d.Bitmap(Assets.kkResult2, this);
		} else {
			var g = new h2d.Graphics(this);
			g.beginFill(0x1A7A3A); g.drawRect(0, 0, 320, 240); g.endFill();
		}
		overlay = new h2d.Object(this);
		// C byte_4B3968: 开场横幅 (\n 换行, \w[60] 停 60 tick)
		setBanner("いじょうで　ぜんしあいが　しゅうりょうしました。\n\\w[60]つづいて　かくこじんしょうを　はっぴょういたします！");
	}

	function setBanner(s:String) {
		banner = StringTools.replace(StringTools.replace(s, "$1", "♥"), "\\n", "\n");
		bannerLen = 0; bannerWait = 0; bannerSpeed = 4; bannerDelay = 4; bannerCompleteTicks = 0;
	}

	function appendBanner(s:String) {
		banner += StringTools.replace(StringTools.replace(s, "$1", "♥"), "\\n", "\n");
		bannerDelay = bannerSpeed;
		bannerCompleteTicks = 0;
	}

	function tickBanner() {
		if( bannerWait > 0 && --bannerWait > 0 ) return;
		if( bannerDelay > 0 ) bannerDelay--;
		if( bannerDelay > 0 ) return;
		if( bannerLen >= banner.length ) { bannerCompleteTicks++; return; }
		// Zero-time controls (newline/speed) do not each consume a glyph interval.
		while( bannerLen < banner.length && !typeAdvance() ) {}
	}

	/** 推进打字机: \w[N] 控制码立即吃掉并停 N tick, 返回是否产生了可见推进。 */
	function typeAdvance():Bool {
		var rest = banner.substr(bannerLen);
		var control = rest.length > 1 && rest.charAt(0) == "\\" ? rest.charAt(1) : "";
		if( (control == "w" || control == "W" || control == "s" || control == "S") && rest.charAt(2) == "[" ) {
			var end = rest.indexOf("]");
			if( end > 3 ) {
				var n = Std.parseInt(rest.substr(3, end - 3));
				bannerLen += end + 1;
				if( control == "s" || control == "S" ) {
					bannerSpeed = n != null && n >= 0 ? n : 4;
					return false;
				}
				bannerWait = n != null && n > 0 ? n : 0;
				return bannerWait > 0;
			}
		}
		if( control == "." || control == "|" ) {
			bannerLen += 2; bannerWait = control == "." ? 15 : 60; return true;
		}
		var newline = rest.charAt(0) == "\n";
		bannerLen++;
		drawBanner();
		if( !newline ) bannerDelay = bannerSpeed;
		return !newline && bannerSpeed > 0;
	}

	function drawBanner() {
		if( bannerWin != null ) bannerWin.remove();
		bannerWin = new h2d.Object(overlay);
		var g = new h2d.Graphics(bannerWin);
		g.beginFill(0x000000); g.drawRect(16, 200, 288, 32); g.endFill();
		// C 62792-62802 increments column before drawing: columns 1..35, then 0 on next row.
		var show = ~/\\[wWsS]\[-?\d+\]|\\[.|]/g.replace(banner.substr(0, bannerLen), "");
		var col = 0, row = 0, i = 0;
		while( i < show.length ) {
			var ch = show.charAt(i);
			if( ch == "\n" ) { col = 0; row++; i++; continue; }
			if( ++col >= 36 ) { col = 0; row++; }
			if( row > 1 ) break;
			KFont.drawText(bannerWin, 16 + col * 8, 208 + row * 16, ch);
			i++;
		}
	}

	function awardRow(i:Int, stage:Int) {
		// C L55960-56026: y=52+28*(seg-1); 奖名(32,y) 全角, 队名(168,y), 成员名(168,y+12),
		// %4d (248,y+12) 半宽, 点(280,y+12)
		var a = awards[i], y = 52 + 28 * i;
		if( stage >= 0 ) KFont.drawText(overlay, 32, y, a.name);
		if( a.member < 0 ) return; // 空席: 仅奖名
		if( stage >= 1 ) {
			var team = game.knockout.teams[a.team];
			KFont.drawText(overlay, 168, y, team.name);
			KFont.drawText(overlay, 168, y + 12, team.members[a.member].name);
		}
		if( stage >= 2 ) {
			var v = a.delta;
			var s = (v < 0 ? "-" : " ") + (v < 0 ? -v : v);
			while( s.length < 4 ) s = " " + s;
			KFont.drawHalf(overlay, 248, y + 12, s);
			KFont.drawText(overlay, 280, y + 12, "点");
		}
	}

	function tickAwards() {
		segTick++;
		// Text advances separately in tickBanner, including during award pauses.
		// BGM: 帧260 KK_Result1 一声, 帧500 KK_Result2 循环 (L56029-56039)
		if( !bgmSting && seg == 0 && segTick >= 260 ) { bgmSting = true; kd.res.SoundBank.playBgm("KK_Result1", false); }
		if( !bgmLoop && segTick >= 500 ) {
			bgmLoop = true;
			kd.res.SoundBank.playBgm("KK_Result2");
			setBanner("");
			drawBanner();
			seg = 1; segTick = 0;
			return;
		}
		if( seg < 1 || seg > 5 ) {
			// seg6 收尾: 540 tick → 相位1 (L55954)
			if( seg == 6 && segTick >= 540 ) startPodiumPhase();
			return;
		}
		// C L56021-56038: 每奖先等60tick，再依次奖名/队名/点数，第240tick换奖。
		var p = Std.int(segTick / PHASE_TICKS) - 1;
		// seg1-5 间 A 跳到当前相位末 (L55947: +2540=60 = 相位计数器封顶)
		if( kd.core.UiInput.anyPlayerConfirm(game.knockout.playerCount) && p == lastPhase ) {
			segTick = (p + 2) * PHASE_TICKS;
			p = Std.int(segTick / PHASE_TICKS) - 1;
		}
		if( p < 0 ) return;
		if( p >= 3 ) {
			// 本奖完 → 下一项 / 收尾
			if( ++seg > 5 ) { seg = 6; setBanner("いじょうの　みなさん！　ほんとに　おめでとうございました！\n\\w[60]さぁ　つぎは　いよいよ　チームじゅんいの　はっぴょうです！"); drawBanner(); }
			segTick = 0; lastPhase = -1;
			return;
		}
		var i = seg - 1;
		if( p != lastPhase ) { // 相位边界 (C: 每 60 帧 +2580 步进)
			lastPhase = p;
			switch( p ) {
				case 0: awardRow(i, 0); // 奖名
				case 1: // 队名+成员名 + whistle (第3项ざんねん无 SE)
					awardRow(i, 1);
					if( awards[i].member >= 0 && i != 2 ) kd.res.SoundBank.playSe("Cheer&Whistle");
				case 2: // 点数 + 入账
					if( awards[i].member >= 0 && !committed[i] ) {
						committed[i] = true;
						game.knockout.teams[awards[i].team].score += awards[i].delta; // L56012 team+168 += v10
					}
					awardRow(i, 2);
					if( awards[i].member >= 0 && i != 2 ) kd.res.SoundBank.playSe("Cheer&Whistle");
				default:
			}
		}
	}

	function startPodiumPhase() {
		phase = 1;
		if( bannerWin != null ) { bannerWin.remove(); bannerWin = null; }
		overlay.removeChildren();
		removeChildren(); // 去掉 KK_Result2 底, 换演示
		demo = new DemoPlayer("KK_Result3", null, this);
		demo.allowSkip = false;
		demo.loadAndStart();
		// BGM 不换: KK_Result2.wav 循环跨状态 25→26 (C 无重载点)
		overlay = new h2d.Object(this);
		podSeg = 0; podTick = 0; podActor = 2;
		podTied = []; podRemaining = 0; podAnnouncedRanks = 0;
		setBanner("さぁ！　いよいよ　そうごう　じゅんいの　はっぴょうです！\\w[60]\\nあなたの　チームの　うんめいは！？");
		drawBanner();
	}

	/** C L56249-56293: skip empty ranks, introduce the rank, then reveal tied teams separately. */
	function beginPodiumRank() {
		var r = 5 - podSeg;
		podTied = [];
		while( r >= 1 ) {
			for( t in 0...4 ) if( game.knockout.rankOf(t) == r ) podTied.push(t);
			if( podTied.length > 0 ) break;
			r--;
		}
		podSeg = 5 - r;
		podRemaining = podTied.length;
		var prefix = podAnnouncedRanks == 0 ? "では…　" : (r == 1 ? "そして！　" : "");
		setBanner(prefix + (r == 1 ? "ゆうしょう！　" : "だい" + KFont.fw(r) + "位！　"));
		podAnnouncedRanks++;
		drawBanner();
	}

	/** C +2540==2: announce one team, or the closing comment after this tied rank. */
	function revealPodiumTeam() {
		var r = 5 - podSeg;
		var k = podTied.length - podRemaining;
		if( podRemaining == 0 ) {
			if( k == 2 || k == 4 ) setBanner("");
			appendBanner(k == 4
				? "なんと　ぜんチームが　どうてんゆうしょう！？　ありえねぇ～\\n\\w[60]…なにか　やってない？\\w[60]　まあ　いっか"
				: switch( r ) {
					case 1: "おめでと～";
					case 2: "バンザイ！";
					case 3: "やったね！";
					default: "ビリケツ　ビリケツ。　つぎは　ガンバレよぉ～";
				});
			drawBanner();
			return;
		}
		if( k == 1 ) appendBanner("そして！　");
		else if( k == 2 ) { setBanner(""); appendBanner("さらに！　"); }
		else if( k == 3 ) appendBanner("なんと！　");
		var t = podTied[k];
		if( k == 0 ) appendBanner(fwScore(game.knockout.teams[t].score) + "点！　");
		appendBanner(game.knockout.teams[t].name + (k == 3 ? "まで！？\\n" : "！！\\n"));
		drawBanner();
		if( r <= 3 ) enterPodiumActor(r, t, k, podTied.length);
	}

	function enterPodiumActor(r:Int, t:Int, k:Int, tiedCount:Int) {
		var d = game.knockout;
			if( podActor >= demo.actorCount ) return;
			var m0 = t < d.teams.length && d.teams[t].members.length > 0 ? d.teams[t].members[0] : null;
			var bodyIdx = m0 != null ? m0.type : 0; // member+4 体字节 → Body01..05 (C L56371)
			var body = bodyIdx >= 0 && bodyIdx < Assets.kkResult3Bodies.length
				? Assets.kkResult3Bodies[bodyIdx] : null;
			var cDef = m0 != null && m0.charId < Assets.chars.length ? Assets.chars[m0.charId] : null;
			if( body != null ) {
				// 队战士调色板 + SkinColor 覆盖 (C: NNpPalette{team+1631} + SkinColor[member0+19],
				// sub_4784EA/sub_485DFD L56378-56388) — 非啦啦队调色板
				var pal = m0 != null && m0.palette < Assets.palettes.length
					? Assets.palettes[m0.palette] : body.palette;
				var skin = cDef != null ? Assets.skinColors.get(cDef.skinId) : null;
				if( skin != null && pal != null ) pal = kd.parsers.Palette.applySkin(pal, skin);
				demo.setActorBody(podActor, body, pal);
				// 队长头: actor+80 = charId → Face/Head 正常合成 (sub_475DB0)
				if( cDef != null && Assets.faceBmp != null && Assets.headBmp != null && pal != null ) {
					demo.setActorHead(podActor, m0.charId,
						kd.gfx.Bmp2Tile.get('face', Assets.faceBmp, Assets.faceBmp.palette, 0),
						kd.gfx.Bmp2Tile.get('pod_head_${m0.palette}_${cDef.skinId}', Assets.headBmp, pal, 0),
						cDef.faceId, cDef.headId);
				}
			}
			// 并列 x 偏移 actor+140 (C L56371-56388): 并列数 v39 × 名次 v41 查表, 非对称
			var off = 0;
			if( tiedCount == 2 ) off = r == 2 ? 16 * k - 12 : 16 * k - 4;
			else if( tiedCount == 3 ) off = r == 1 ? 16 * k - 16 : 10 * k - 16;
			else if( tiedCount >= 4 ) off = 12 * k - 16;
			if( off != 0 ) demo.setActorOffset(podActor, off);
			demo.commandLabel(podActor, ["", "1st", "2nd", "3rd"][r]);
			podActor++;
	}

	/** C 领奖台横幅分数字段: 负号 + 全角数字 (word_4B3B98 = ０..９)。 */
	function fwScore(v:Int):String {
		var neg = v < 0; if( neg ) v = -v;
		var s = ""; do { s = KFont.fw(v % 10) + s; v = Std.int(v / 10); } while( v > 0 );
		return (neg ? "ー" : "") + s; // byte_4B3BC0: the original uses the long-vowel glyph
	}

	function tickPodium() {
		if( demo != null ) demo.tick();
		if( demo == null || demo.actorCount <= 2 ) return;
		if( podSeg == 0 ) {
			if( bannerCompleteTicks > 120 ) { podSeg = 1; podTick = 0; }
		} else if( podSeg <= 4 ) {
			if( podTick == 1 ) beginPodiumRank();
			else if( podTick == 2 ) revealPodiumTeam();
			var r = 5 - podSeg;
			// C L56438-56452: tied teams enter separately; 1/3-team final entries advance early.
			if( (r == 4 && bannerCompleteTicks >= 120)
				|| (podRemaining == 1 && podTied.length == 1 && podTick > 3)
				|| (podRemaining == 3 && podTied.length == 3 && podTick > 3)
				|| (podRemaining > 0 && podTick >= 241)
				|| (podRemaining == 0 && podTick > 420) ) {
				if( podRemaining > 0 ) { podRemaining--; podTick = 1; }
				else { podSeg++; podTick = 0; }
			}
		} else {
			if( podTick == 1 ) {
				setBanner("いじょうで　かちぬきかくとうを　おわります。\nみなさん　ほんとうに　おつかれさまでした$1");
				drawBanner();
			}
			if( bannerCompleteTicks >= 300 && !leaving ) {
				leaving = true;
				game.playKnockoutEnd();
			}
		}
		podTick++;
	}

	public function tick() {
		if( !built ) return;
		// C: award steps wait for the curtain; podium actors and all captions do not.
		if( phase == 0 ) {
			if( !game.inTransition() ) tickAwards();
		} else tickPodium();
		if( phase == 0 || (demo != null && demo.actorCount > 2) ) tickBanner();
	}
}
