package kd.ui;

/** 状态 23：每场选择上场候补，CPU 默认取当前 HP 最高者。 */
class KnockoutLineupState extends h2d.Object {
	var game:kd.core.Game;
	var built = false;
	var humanTeams:Array<Int> = [];
	var humanPos = 0;
	var memberCursor = 0;
	var dyn:h2d.Object;

	public function new(game:kd.core.Game) {
		super(); this.game = game;
		game.knockout.prepareLineup();
		for( t in 0...4 ) if( game.knockout.teams[t].controller >= 0 ) humanTeams.push(t);
		for( t in humanTeams ) game.knockout.teams[t].active = [];
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return; built = true;
		UiKit.menuBackground(this);
		UiKit.menuWindowTiles(this, 5, 1, 30, 3, true);
		KFont.drawText(this, 160, 10, "しゅつじょう　メンバー", 4);
		dyn = new h2d.Object(this); refresh();
	}

	function currentTeam():Int return humanPos < humanTeams.length ? humanTeams[humanPos] : -1;

	function refresh() {
		dyn.removeChildren();
		var d = game.knockout;
		KFont.drawText(dyn, 24, 38, "しあい " + KFont.fw(d.playedCount + 1) + "／" + KFont.fw(d.gameCount)
			+ "　ステージ " + KFont.fw(d.stagePlan[d.playedCount]));
		for( t in 0...4 ) {
			var y = 62 + t * 32;
			var mark = t == currentTeam() ? "＞" : " ";
			KFont.drawText(dyn, 24, y, mark + "ＴＥＡＭ " + KFont.fw(t + 1));
			var line = "";
			for( mi in 0...d.teams[t].members.length ) {
				var m = d.teams[t].members[mi];
				var chosen = d.teams[t].active.indexOf(mi) >= 0 ? "＊" : (t == currentTeam() && mi == memberCursor ? "＞" : " ");
				line += chosen + KFont.fw(mi + 1) + " ";
			}
			KFont.drawText(dyn, 104, y, line);
			var hp = "";
			for( mi in 0...d.teams[t].members.length ) hp += KFont.fw(d.teams[t].members[mi].currentHp) + " ";
			KFont.drawText(dyn, 40, y + 14, hp);
		}
		KFont.drawText(dyn, 16, 202, "Ａ：メンバーけってい　Ｂ：もどる　ＳＴＡＲＴ：おまかせ");
	}

	function launch() {
		var d = game.knockout;
		// 未选择完的人类队也按 HP 自动补足。
		var need = d.isTag ? 2 : 1;
		for( t in 0...4 ) {
			var team = d.teams[t];
			var ids = [for( i in 0...team.members.length ) i];
			ids.sort(function(a, b) return team.members[b].currentHp - team.members[a].currentHp);
			for( mi in ids ) if( team.active.length < need && team.active.indexOf(mi) < 0 ) team.active.push(mi);
		}
		var r = d.buildBattleRoster();
		game.battleChars = r.chars;
		game.battlePals = r.pals;
		game.battleTypes = r.types;
		game.battleTeams = r.teamIds;
		game.battleControllers = r.controllers;
		game.battleHps = r.hps;
		game.participants = r.chars.length;
		game.stageId = d.stagePlan[d.playedCount];
		game.gotoBattle();
	}

	public function tick() {
		if( !built || game.inTransition() ) return;
		var left = kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A);
		var right = kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D);
		var up = kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W);
		var down = kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S);
		var ok = kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER);
		var cancel = kd.core.InputEdge.pressed(hxd.Key.K) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE);
		var start = kd.core.InputEdge.pressed(hxd.Key.SPACE) || kd.core.InputEdge.pressed(hxd.Key.SHIFT);
		if( start ) { kd.res.SoundBank.playSe("Click"); launch(); return; }
		if( left || up || right || down ) {
			var dir = (left || up) ? -1 : 1;
			memberCursor = (memberCursor + dir + 6) % 6;
			kd.res.SoundBank.playSe("Cursour"); refresh();
		}
		if( ok && currentTeam() >= 0 ) {
			var d = game.knockout, team = d.teams[currentTeam()];
			if( team.active.indexOf(memberCursor) < 0 ) {
				team.active.push(memberCursor); kd.res.SoundBank.playSe("Click");
				if( team.active.length >= (d.isTag ? 2 : 1) ) {
					humanPos++; memberCursor = 0;
					if( humanPos >= humanTeams.length ) { launch(); return; }
				}
				refresh();
			}
		} else if( cancel ) {
			if( currentTeam() >= 0 && game.knockout.teams[currentTeam()].active.length > 0 ) {
				game.knockout.teams[currentTeam()].active.pop(); refresh();
			} else if( humanPos > 0 ) {
				humanPos--; var team = game.knockout.teams[currentTeam()];
				if( team.active.length > 0 ) team.active.pop(); refresh();
			} else game.gotoKnockoutStagePlan();
		}
	}
}
