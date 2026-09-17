package kd.ui;

import kd.res.Assets;

/**
 * 状态 24：本场名次发表 — KK_Result1 演示驱动 (KK_Result1.bmp 底 + 应援 girl 标签动画)。
 * C sub_471CB4/颁奖段 (L55702-55722): 每名次第 → 队桶 CheerGirl_Palette%02d + girl 名次标签
 * (*1st/*2nd/*3rd/*Biri 或 #BIRI 自定义) + 台词行 + 名次奖分 (sub_470968 50*(5-r) ±girl特技1)。
 * 复刻: 名次 1→4 每 60 tick 揭晓一队; A 键加速; 全揭后 A 进下一场/最终发表。
 */
class KnockoutRoundResultState extends h2d.Object {
	var game:kd.core.Game;
	var demo:DemoPlayer;
	var overlay:h2d.Object;
	var built = false;

	var reveal = 0;            // 已揭晓名次数 0..4
	var revealTimer = 0;
	var pendingReveal = 0;     // 等待 actor 就绪后补发的名次

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		game.knockout.applyPlacement();
		demo = new DemoPlayer("KK_Result1", null, this);
		demo.allowSkip = false; // 名次揭晓由本状态驱动, 不按 A 跳完
		demo.loadAndStart();
		kd.res.SoundBank.playBgm("CheerGirls"); // 状态24 init L55593
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return; built = true;
		overlay = new h2d.Object(this);
		refreshOverlay();
	}

	function teamAtRank(rank:Int):Int {
		var d = game.knockout;
		for( t in 0...4 ) if( t < d.roundPlacement.length && d.roundPlacement[t] == rank ) return t;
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

	function revealRank(rank:Int) {
		var d = game.knockout;
		var t = teamAtRank(rank);
		if( t < 0 ) return;
		var g = d.girlDef(t);
		if( g == null || Assets.cheerGirlBody == null ) {
			demo.setActorHidden(0, true); // ＊＊＊＊ 队无 girl → 只出文字
		} else {
			// C L55713: 调色板按队桶 CheerGirl_Palette{team+1}; L55710-55715: 命令对象到名次标签
			var pal = t < Assets.cheerGirlPalettes.length && Assets.cheerGirlPalettes[t] != null
				? Assets.cheerGirlPalettes[t] : Assets.cheerGirlBody.palette;
			demo.setActorBody(0, Assets.cheerGirlBody, pal,
				Assets.cheerGirlFace);
			demo.commandLabel(0, rankLabel(t, rank));
		}
		// 台词: girl 的 MES[rank-1] (0=优胜氛围 … 3=垫底), 无则按名次通用
		var mes = g != null && g.mes.exists(rank - 1) ? g.mes.get(rank - 1) : null;
		if( mes != null ) {
			mes = StringTools.replace(mes, "$1", "");
			mes = StringTools.replace(mes, "¥TN[0]", d.teams[t].name);
		}
		refreshOverlay(mes);
	}

	function refreshOverlay(?mes:String) {
		if( !built ) return;
		overlay.removeChildren();
		var d = game.knockout;
		var y0 = 56;
		for( r in 1...reveal + 1 ) {
			var t = teamAtRank(r);
			if( t < 0 ) continue;
			KFont.drawText(overlay, 152, y0 + (r - 1) * 20,
				KFont.fw(r) + "い　" + d.teams[t].name
				+ "　" + KFont.fw(d.teams[t].score) + "Ｐ", 3);
		}
		if( mes != null && mes != "" )
			KFont.drawText(overlay, 160 - Std.int(mes.length * 8 / 2), 190, mes, 3);
		if( reveal >= 4 )
			KFont.drawText(overlay, 96, 214, d.isFinished() ? "Ａ：さいしゅうけっかへ" : "Ａ：つぎのしあいへ");
	}

	public function tick() {
		if( demo != null ) demo.tick();
		if( pendingReveal > 0 && demo != null && demo.actorCount > 0 ) {
			var r = pendingReveal; pendingReveal = 0;
			revealRank(r);
		}
		if( !built || game.inTransition() ) return;

		// 每 60 tick 揭晓下一名次 (C 颁奖段按 60 帧步进); A 立即推进
		var advance = kd.core.UiInput.ok();
		if( reveal < 4 ) {
			if( ++revealTimer >= 60 || advance ) {
				revealTimer = 0;
				reveal++;
				kd.res.SoundBank.playSe("Cheer&Whistle");
				if( demo != null && demo.actorCount > 0 ) revealRank(reveal);
				else pendingReveal = reveal;
				refreshOverlay();
			}
			return;
		}
		if( advance ) {
			kd.res.SoundBank.playSe("Click");
			if( game.knockout.isFinished() ) game.gotoKnockoutFinal(); else game.gotoKnockoutLineup();
		}
	}
}
