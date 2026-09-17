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
	var bannerLen = 0;        // 打字机已显字符 (4 tick/字)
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
		setBanner("こじんひょうしょうしきを　おこないます");
	}

	function setBanner(s:String) {
		banner = s; bannerLen = 0;
	}

	function drawBanner() {
		if( bannerWin != null ) bannerWin.remove();
		bannerWin = new h2d.Object(overlay);
		var g = new h2d.Graphics(bannerWin);
		g.beginFill(0x000000); g.drawRect(16, 200, 288, 32); g.endFill();
		g.lineStyle(1, 0xFFFFFF); g.drawRect(16, 200, 288, 32); g.lineStyle();
		var show = banner.substr(0, bannerLen);
		if( show != "" ) KFont.drawText(bannerWin, 24, 208, show, 3);
	}

	function awardRow(i:Int, stage:Int) {
		// C L55960-56026: y=52+28*(seg-1); 奖名(32,y), 队名(168,y), 成员名(168,y+12),
		// %4d 点(248,y+12), 点(280,y+12)
		var a = awards[i], y = 52 + 28 * i;
		if( stage >= 0 ) KFont.drawText(overlay, 32, y, a.name, 3);
		if( a.member < 0 ) return; // 空席: 仅奖名
		if( stage >= 1 ) {
			var team = game.knockout.teams[a.team];
			KFont.drawText(overlay, 168, y, team.name, 3);
			KFont.drawText(overlay, 168, y + 12, team.members[a.member].name, 3);
		}
		if( stage >= 2 ) {
			var v = a.delta;
			var s = (v < 0 ? "-" : " ") + (v < 0 ? -v : v);
			while( s.length < 4 ) s = " " + s;
			KFont.drawText(overlay, 248, y + 12, s, 3);
			KFont.drawText(overlay, 280, y + 12, "点", 3);
		}
	}

	function tickAwards() {
		segTick++;
		// 打字机 4 帧/字 (sub_47F98B)
		if( bannerLen < banner.length && segTick % 4 == 0 ) { bannerLen++; drawBanner(); }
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
			if( ++seg > 5 ) { seg = 6; setBanner("いじょうで　しょうしきを　おわります"); drawBanner(); }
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

	/** 领奖台揭晓名次 r (4→1): ≤3 名队候补0 上演员 podActor++, 走对应标签 (C L56389-56420)。 */
	function revealPodiumRank(r:Int) {
		var d = game.knockout, rank = d.overallRank();
		var t = r <= rank.length ? rank[r - 1] : -1;
		if( t >= 0 ) setBanner(KFont.fw(r) + "い　" + d.teams[t].name + "　" + KFont.fw(d.teams[t].score) + "Ｐ");
		if( t < 0 || r > 3 ) return;
		var g = d.girlDef(t);
		var body = g != null && g.face >= 0 && g.face < Assets.kkResult3Bodies.length
			? Assets.kkResult3Bodies[g.face] : null;
		if( podActor < demo.actorCount ) {
			if( body != null ) {
				var pal = t < Assets.cheerGirlPalettes.length && Assets.cheerGirlPalettes[t] != null
					? Assets.cheerGirlPalettes[t] : body.palette;
				demo.setActorBody(podActor, body, pal);
			}
			// 无 girl 队仍上演员 (保留默认 Body01 外观 — C 领奖台恒有对象)
			demo.commandLabel(podActor, ["", "1st", "2nd", "3rd"][r]);
			podActor++;
		}
		kd.res.SoundBank.playSe("Cheer&Whistle");
	}

	function tickPodium() {
		if( demo != null ) demo.tick();
		if( podSeg == 0 && demo != null && demo.actorCount > 2 ) { podSeg = 1; podTick = 0; }
		if( podSeg < 1 ) return;
		podTick++;
		if( bannerLen < banner.length && podTick % 4 == 0 ) { bannerLen++; drawBanner(); }
		var advance = kd.core.UiInput.ok();
		if( podSeg <= 4 ) {
			if( podTick == 1 ) revealPodiumRank(5 - podSeg); // seg1→4位 … seg4→1位
			if( podTick >= 150 || advance ) { podTick = 0; if( ++podSeg > 4 ) setBanner("さいしゅう　けっか　はっぴょう　しゅうりょう"); }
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
