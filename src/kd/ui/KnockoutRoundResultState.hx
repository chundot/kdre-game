package kd.ui;

import kd.res.Assets;

/**
 * 状态 24：本场名次发表 — KK_Result1 演示驱动 (C sub_47082B init L55564 / sub_470C48 帧 L55652
 *   / sub_470968 绘制 L55597-55644)。
 * 每名次揭晓 (名次 1→4): 调色板队桶 CheerGirl_Palette%02d → actor 槽0 命令到名次标签
 *   (*1st/*2nd/*3rd/*Biri 或 #BIRI 自定义), 名次行按固定坐标绘制 + girl 名条 + 台词横幅。
 * 计时 (L55671-55682): +2540 帧计数 — 首揭 61t, 后每 241t; A 键 → +2540=240 立即推进;
 *   第 4 揭后再 241t 自动离场 (无按键提示)。台词走共享打字机横幅 (16,200) 288x32 4t/字。
 */
class KnockoutRoundResultState extends h2d.Object {
	var game:kd.core.Game;
	var demo:DemoPlayer;
	var overlay:h2d.Object;
	var built = false;
	var leaving = false;

	var reveal = 0;            // 已揭晓名次数 0..4
	var segTick = 0;           // 本揭晓相位帧计数 (C +2540)
	var pendingReveal = 0;     // 等待 actor 就绪后补发的名次
	var banner:h2d.Object = null;
	var bannerText = "";
	var bannerLen = 0;         // 打字机已显字符数
	var bannerWait = 0;        // \w[N] 停顿计数 (C sub_47F211)
	var bannerDelay = 4;
	var bannerSpeed = 4;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		game.knockout.applyPlacement();
		demo = new DemoPlayer("KK_Result1", null, this);
		demo.allowSkip = false; // 名次揭晓由本状态驱动, 不按 A 跳完
		demo.loadAndStart();
		kd.res.SoundBank.playBgm("CheerGirls"); // 状态24 init L55591-55593
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return; built = true;
		overlay = new h2d.Object(this);
		refreshOverlay();
	}

	function teamAtReveal(index:Int):Int {
		var d = game.knockout;
		var n = 0;
		for( rank in 1...5 ) for( t in 0...4 ) {
			if( t < d.roundPlacement.length && d.roundPlacement[t] == rank && ++n == index ) return t;
		}
		return -1;
	}

	function rankLabel(t:Int, rank:Int):String {
		var g = game.knockout.girlDef(t);
		return switch( rank ) {
			case 1: "1st";
			case 2: "2nd";
			case 3: "3rd";
			default: (g != null && g.biri != "" ? g.biri : "Biri"); // #BIRI 自定义垫底标签
		};
	}

	function revealRank(index:Int) {
		var d = game.knockout;
		var t = teamAtReveal(index);
		if( t < 0 ) return;
		var rank = d.roundPlacement[t];
		var g = d.girlDef(t);
		demo.setActorHidden(0, g == null || Assets.cheerGirlBody == null); // 队无 girl → 只出文字
		if( g != null && Assets.cheerGirlBody != null ) {
			// C L55707-55715: actor+80=girl 索引, 调色板队桶 CheerGirl_Palette{team+1}, 命令到名次标签
			var pal = t < Assets.cheerGirlPalettes.length && Assets.cheerGirlPalettes[t] != null
				? Assets.cheerGirlPalettes[t] : Assets.cheerGirlBody.palette;
			demo.setActorBody(0, Assets.cheerGirlBody, pal, Assets.cheerGirlFace, g.face);
			demo.commandLabel(0, rankLabel(t, rank));
		}
		// 台词: girl 的 MES[rank] (C sub_475DF0 rec+40+4*rank) → 打字机横幅
		var mes = g != null && g.mes.exists(rank - 1) ? g.mes.get(rank - 1) : null;
		setBanner(mes != null ? decodeMes(mes, d.teams[t].name) : "");
		refreshOverlay();
	}

	/** 台词转义: $1=♥, \TN[n]/¥TN[n]=队名, \w[N]=停顿保留入串,
	 *  \. / \| = 15/60 tick, \w/\W 等待，\s/\S 字速 (C L62710-62743)。 */
	function decodeMes(s:String, teamName:String):String {
		var out = "";
		var i = 0;
		while( i < s.length ) {
			var ch = s.charAt(i);
			if( ch == "$" && i + 1 < s.length && s.charAt(i + 1) == "1" ) { out += "♥"; i += 2; continue; }
			if( (ch == "\\" || ch == "¥") && i + 1 < s.length ) {
				var nx = s.charAt(i + 1);
				if( nx == "T" && s.substr(i, 3) == "\\TN" || s.substr(i, 3) == "¥TN" ) {
					var close = s.indexOf("]", i + 3);
					if( close > i + 3 && s.charAt(i + 3) == "[" ) {
						var n = Std.parseInt(s.substr(i + 4, close - i - 4));
						var tn = n != null && n > 0 && n <= 4 ? game.knockout.teams[n - 1].name : teamName;
						out += tn; i = close + 1; continue;
					}
				}
				if( nx == "." || nx == "|" ) { out += "\\" + nx; i += 2; continue; }
				// 等待/字速控制保留入串，在共享文字器同等时序消费。
				if( (nx == "w" || nx == "W" || nx == "s" || nx == "S") && i + 2 < s.length && s.charAt(i + 2) == "[" ) {
					var wclose = s.indexOf("]", i + 3);
					if( wclose > i + 3 ) { out += "\\" + s.substr(i + 1, wclose - i); i = wclose + 1; continue; }
				}
				if( nx == "N" && i + 2 < s.length && s.charAt(i + 2) == "[" ) {
					var close2 = s.indexOf("]", i + 3);
					i = close2 > i + 3 ? close2 + 1 : i + 2; continue;
				}
				if( nx == "n" ) { out += "\n"; i += 2; continue; }
			}
			out += ch; i++;
		}
		return out;
	}

	function setBanner(s:String) {
		bannerText = s; bannerLen = 0; bannerWait = 0;
		bannerDelay = 4; bannerSpeed = 4;
		if( banner != null ) { banner.remove(); banner = null; }
	}

	function tickBanner() {
		if( bannerWait > 0 && --bannerWait > 0 ) return;
		if( bannerDelay > 0 ) bannerDelay--;
		if( bannerDelay > 0 ) return;
		while( bannerLen < bannerText.length ) {
			var rest = bannerText.substr(bannerLen);
			var control = rest.length > 1 && rest.charAt(0) == "\\" ? rest.charAt(1) : "";
			if( (control == "w" || control == "W" || control == "s" || control == "S") && rest.charAt(2) == "[" ) {
				var end = rest.indexOf("]");
				if( end > 3 ) {
					var n = Std.parseInt(rest.substr(3, end - 3));
					bannerLen += end + 1;
					if( control == "s" || control == "S" ) {
						bannerSpeed = n != null && n >= 0 ? n : 4;
						continue;
					}
					bannerWait = n != null && n > 0 ? n : 0;
					if( bannerWait > 0 ) return;
					continue;
				}
			}
			if( control == "." || control == "|" ) {
				bannerLen += 2; bannerWait = control == "." ? 15 : 60; return;
			}
			var newline = rest.charAt(0) == "\n";
			bannerLen++;
			drawBanner();
			if( !newline ) {
				bannerDelay = bannerSpeed;
				if( bannerDelay > 0 ) return;
			}
		}
	}

	function drawBanner() {
		if( banner != null ) banner.remove();
		if( bannerText == "" ) return;
		banner = new h2d.Object(overlay);
		var g = new h2d.Graphics(banner);
		g.beginFill(0x000000); g.drawRect(16, 200, 288, 32); g.endFill();
		// 打字机: 字形格 (8*col, 16*row+8) → 屏 (16+8c, 208/224), 36 列换行 (sub_47F211 L62792-62804)
		var show = ~/\\[wWsS]\[-?\d+\]|\\[.|]/g.replace(bannerText.substr(0, bannerLen), "");
		var col = 0, row = 0, i = 0;
		while( i < show.length ) {
			var ch = show.charAt(i);
			if( ch == "\n" ) { col = 0; row++; i++; continue; }
			if( ++col >= 36 ) { col = 0; row++; }
			if( row > 1 ) break;
			KFont.drawText(banner, 16 + col * 8, 208 + row * 16, ch);
			i++;
		}
	}

	function refreshOverlay() {
		if( !built ) return;
		overlay.removeChildren();
		banner = null;
		var d = game.knockout;
		for( i in 1...reveal + 1 ) {
			var t = teamAtReveal(i);
			if( t < 0 ) continue;
			var r = d.roundPlacement[t];
			// C L55620-55621: 行取揭晓序号，显示实际名次；并列队也各占一行。
			var y = 88 + 24 * (i - 1);
			KFont.drawHalf(overlay, 152, y, Std.string(r));           // %d 半宽
			KFont.drawText(overlay, 160, y, "位");                   // 位 全角
			KFont.drawText(overlay, 176, y, d.teams[t].name);        // 队名
			KFont.drawHalf(overlay, 272, y + 8, KFont.half3(d.placementAward(t))); // %3d 名次奖分
			KFont.drawText(overlay, 296, y + 8, "Ｐ");               // Ｐ 全角
		}
		// girl 名条: 清条 (24,144,80,16) + 居中名 @y152 (L55638-55643: x=64-8*(len/4))
		var rt = reveal > 0 ? teamAtReveal(reveal) : -1;
		var g = rt >= 0 ? d.girlDef(rt) : null;
		if( g != null ) {
			var gg = new h2d.Graphics(overlay);
			gg.beginFill(0x000000); gg.drawRect(24, 144, 80, 16); gg.endFill();
			KFont.drawText(overlay, 64, 152, g.name, 4);
		}
		drawBanner();
	}

	public function tick() {
		if( demo != null ) demo.tick();
		if( pendingReveal > 0 && demo != null && demo.actorCount > 0 ) {
			var r = pendingReveal; pendingReveal = 0;
			revealRank(r);
		}
		if( !built ) return;

		// Shared C text semantics, independent from result-phase fast-forward.
		tickBanner();

		// 揭晓计时 (C L55671-55682): 首揭 61t, 后每 241t; A → 本相位计满 240
		if( !game.inTransition() && kd.core.UiInput.anyPlayerConfirm(game.knockout.playerCount) ) segTick = 240;
		segTick++;
		var limit = reveal == 0 ? 61 : 241;
		if( segTick < limit ) return;
		segTick = 0;
		if( reveal < 4 ) {
			reveal++;
			kd.res.SoundBank.playSe("Cheer&Whistle");
			if( demo != null && demo.actorCount > 0 ) revealRank(reveal);
			else pendingReveal = reveal;
			refreshOverlay();
			return;
		}
		// 第 4 揭后再 241t 自动离场 (C L55729-55740, 无按键提示)
		if( leaving ) return;
		leaving = true;
		kd.res.SoundBank.playSe("Click");
		if( game.knockout.isFinished() ) game.gotoKnockoutFinal(); else game.gotoKnockoutLineup();
	}
}
