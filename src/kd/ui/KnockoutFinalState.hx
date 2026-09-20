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
 *   尾段信息 ≥300 tick 或确认 → KK_End。
 */
class KnockoutFinalState extends h2d.Object {
	var game:kd.core.Game;
	var demo:DemoPlayer;
	var overlay:h2d.Object;
	var built = false;
	var phase = 0;

	// 相位0: 表彰式
	var awards:Array<{name:String, delta:Int, team:Int, member:Int}> = null;
	var seg = 0;              // 0 开场, 1..5 各奖, 6 收尾
	var segTick = 0;
	var lastPhase = -1;       // 已进入的 60 tick 相位
	var committed:Array<Bool> = [false, false, false, false, false];
	var banner = "";
	var bannerLen = 0;        // 打字机已消费字符 (4 tick/字)
	var bannerWait = 0;       // \w[N] 停顿计数 (C sub_47F98B 控制码)
	var bannerWin:h2d.Object = null;
	var bgmSting = false;
	var bgmLoop = false;

	// 相位1: 领奖台
	var podSeg = 0;           // 1..4 = 揭晓名次 4..1, 5 = 收尾信息
	var podTick = 0;
	var podActor = 2;         // 下一个领奖台演员槽 (C #(2+*+2528))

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
		banner = s; bannerLen = 0; bannerWait = 0;
	}

	/** 推进打字机: \w[N] 控制码立即吃掉并停 N tick, 返回是否产生了可见推进。 */
	function typeAdvance():Bool {
		var rest = banner.substr(bannerLen);
		if( StringTools.startsWith(rest, "\\w[") ) {
			var end = rest.indexOf("]");
			if( end > 3 ) {
				var n = Std.parseInt(rest.substr(3, end - 3));
				bannerLen += end + 1;
				bannerWait += n != null ? n : 0;
				drawBanner();
				return true;
			}
		}
		bannerLen++;
		drawBanner();
		return true;
	}

	function drawBanner() {
		if( bannerWin != null ) bannerWin.remove();
		bannerWin = new h2d.Object(overlay);
		var g = new h2d.Graphics(bannerWin);
		g.beginFill(0x000000); g.drawRect(16, 200, 288, 32); g.endFill();
		g.lineStyle(1, 0xFFFFFF); g.drawRect(16, 200, 288, 32); g.lineStyle();
		// 打字机横幅 (sub_47F211): 字形格 (8*col, 16*row+8), 36 列换行 → (24,208)/(24,224)
		var show = ~/\\w\[\d+\]/g.replace(banner.substr(0, bannerLen), "");
		var col = 0, row = 0, i = 0;
		while( i < show.length ) {
			var ch = show.charAt(i);
			if( ch == "\n" ) { col = 0; row++; i++; continue; }
			if( col >= 36 ) { col = 0; row++; }
			if( row > 1 ) break;
			KFont.drawText(bannerWin, 24 + col * 8, 208 + row * 16, ch);
			col++; i++;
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
		// 打字机 4 帧/字 (sub_47F98B); \w[N] 停 N tick
		if( bannerWait > 0 ) bannerWait--;
		else if( bannerLen < banner.length && segTick % 4 == 0 ) typeAdvance();
		// BGM: 帧260 KK_Result1 一声, 帧500 KK_Result2 循环 (L56029-56039)
		if( !bgmSting && seg == 0 && segTick >= 260 ) { bgmSting = true; kd.res.SoundBank.playBgm("KK_Result1", false); }
		if( !bgmLoop && segTick >= 500 ) {
			bgmLoop = true;
			kd.res.SoundBank.playBgm("KK_Result2");
			seg = 1; segTick = 0;
			return;
		}
		if( seg < 1 || seg > 5 ) {
			// seg6 收尾: 540 tick → 相位1 (L55954)
			if( seg == 6 && segTick >= 540 ) startPodiumPhase();
			return;
		}
		var p = Std.int(segTick / PHASE_TICKS); // 0..3
		// seg1-5 间 A 跳到当前相位末 (L55947: +2540=60 = 相位计数器封顶)
		if( kd.core.UiInput.ok() ) segTick = (p + 1) * PHASE_TICKS;
		if( p > 3 ) {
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
				default: // p==3 空拍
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
		setBanner("");
		drawBanner();
	}

	/** 领奖台揭晓名次 r (4→1, C sub_4724BD L56245-56472): 竞赛名次同分共享 — 该名次全部队
	 *  逐队入横幅 (队名+全角分); ≤3 名队候补0 上演员槽 2+ (体 = member0 体字节→Body01..05,
	 *  同名次并列给 +140 x 偏移); 命令标签 *3rd/*2nd/*1st。 */
	function revealPodiumRank(r:Int) {
		var d = game.knockout;
		var tied:Array<Int> = [];
		for( t in 0...4 ) if( d.rankOf(t) == r ) tied.push(t);
		if( tied.length == 0 ) return; // 空名次跳过 (C while-loop L56252-56258)
		// 横幅: 名次 + 队名 + 分 (全角数字, L56317-56357)
		var s = KFont.fw(r) + "位";
		for( k in 0...tied.length ) {
			var t = tied[k];
			s += (k == 0 ? "　" : "　・　") + d.teams[t].name + "　" + fwScore(d.teams[t].score) + "Ｐ";
		}
		setBanner(s);
		if( r > 3 ) return; // 4位无演员 (L56366: v41≤3 才上演员)
		for( k in 0...tied.length ) {
			var t = tied[k];
			if( podActor >= demo.actorCount ) break;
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
			if( tied.length == 2 ) off = r == 2 ? 16 * k - 12 : 16 * k - 4;
			else if( tied.length == 3 ) off = r == 1 ? 16 * k - 16 : 10 * k - 16;
			else if( tied.length >= 4 ) off = 12 * k - 16;
			if( off != 0 ) demo.setActorOffset(podActor, off);
			demo.commandLabel(podActor, ["", "1st", "2nd", "3rd"][r]);
			podActor++;
		}
	}

	/** C 领奖台横幅分数字段: 负号 + 全角数字 (word_4B3B98 = ０..９)。 */
	function fwScore(v:Int):String {
		var neg = v < 0; if( neg ) v = -v;
		var s = ""; do { s = KFont.fw(v % 10) + s; v = Std.int(v / 10); } while( v > 0 );
		return (neg ? "−" : "") + s;
	}

	function tickPodium() {
		if( demo != null ) demo.tick();
		if( podSeg == 0 && demo != null && demo.actorCount > 2 ) { podSeg = 1; podTick = 0; }
		if( podSeg < 1 ) return;
		podTick++;
		if( bannerWait > 0 ) bannerWait--;
		else if( bannerLen < banner.length && podTick % 4 == 0 ) typeAdvance();
		var advance = kd.core.UiInput.ok();
		if( podSeg <= 4 ) {
			if( podTick == 1 ) revealPodiumRank(5 - podSeg); // seg1→4位 … seg4→1位
			// C L56434-56453: 各名次子步后 t>420 → 下一名次; 空名次快过
			var r = 5 - podSeg, any = false;
			for( t in 0...4 ) if( game.knockout.rankOf(t) == r ) any = true;
			var hold = any ? 420 : 30;
			if( podTick >= hold || advance ) {
				podTick = 0;
				if( ++podSeg > 4 ) setBanner("いじょうで　かちぬきかくとうを　おわります。\nみなさん　ほんとうに　おつかれさまでした");
			}
			return;
		}
		// seg5 收尾: ≥300 tick 或确认 → KK_End (L56234)
		if( podTick >= 300 || advance ) {
			kd.res.SoundBank.playSe("Click");
			game.playKnockoutEnd();
		}
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		if( phase == 0 ) tickAwards(); else tickPodium();
	}
}
