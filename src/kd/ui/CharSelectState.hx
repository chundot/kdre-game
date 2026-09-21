package kd.ui;

import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Palette;
import kd.res.Assets;
import kd.core.Config;

/**
 * CharSelectState — 角色选择界面 (复刻 KD.exe 状态 8: sub_448750 init / sub_447651 每帧 / sub_454469 槽位绘制)。
 * 按原版复刻 (KD.exe.c):
 * - 背景: sub_451EB5 砖块平铺 + 底部 y=200..240 黑;
 * - 顶部滚动说明行 (L39759-39764): 0x4B0944 文案, 每帧 +2540++, X = W*i - 滚动/2, W = 8*字数+16;
 * - 槽位网格 (sub_454469 L44422-44554): 2列×4行, cell = (160*(s/4), 56*(s%4));
 *   卡窗 (x+4,y+20) 152x48; 脸框 (x+8,y+40) 24x24 底 #C67100 + Face.bmp + CharSelBody 列 24*type;
 *   标签 (x+8,y+24): ＯＫ！(已确认) / nＰ (玩家) / ＣＰＵ; 姓名 (x+36,y+24); 流派 (x+84,y+24);
 *   ＨＰ (x+34,y+40)%3d(x+68) / てわざ (x+34,y+56) / あしわざ (x+96,y+40) / なげわざ (x+96,y+56);
 *   类型补正 (L44565-44599): type0→三项+5, 1→てわざ+15, 2→あしわざ+15, 3→なげわざ+15;
 * - 光标 "%d>" (L40097-40101) @ (160*(s/4), 56*(s%4)+24);
 * - 初始角色 (sub_448750 L40133-40157): 槽0=くにお(0), CPU 槽 = 4,8,12,1,5,9,13;
 * - 交互 (sub_447651): 左右=换角色 (同キャラたいせん OFF 时 sub_44E484 跳过已锁角色),
 *   上下=换かくとうタイプ (type+方向+4)%4 (L39847-39868); J=锁定 (+2588=1, 光标前进), K=解锁回退;
 *   全员锁定 → 状态 9 选关 (L40085-40096);
 * - 槽数 = game.participants (バトル 2..8 / サバイバル 1), 玩家数 = game.players。
 * C 三态卡片 / Select 轮盘 / Start 补选 / 每位玩家独立光标与键位。
 */
class CharSelectState extends h2d.Object {

	// 流派名表 byte_4B4664 (18B/项): 0 かくとうか / 1 マーシャルアーツ / 2 カンフー / 3 じゅうどうか / 4 タイガーマスク
	static final FIGHT_TYPES = ["かくとうか", "マーシャルアーツ", "カンフー", "じゅうどうか", "タイガーマスク"];
	// CPU 槽初始角色 (sub_448750 L40133-40157)
	static final CPU_INIT = [4, 8, 12, 1, 5, 9, 13];
	// 顶部滚动说明 (0x4B0944)
	static final MARQUEE = "キャラクターをせんたくしてください　<>でキャラへんこう　><でタイプへんこう　Ｃボタンでひょうじへんこう　ひっさつわざを　ひょうじちゅう　><で　かいせつひょうじ　セレクトでルーレットかいし　スタートで　けっていしていないキャラ　ランダムけってい";

	var game:kd.core.Game;
	var slotCount:Int = 4;
	var activeSlot:Int = 0;
	var playerSlots:Array<Int> = [];
	var pads:Array<kd.core.PlayerInput> = [];
	var displayModes:Array<Int> = [];
	var skillPages:Array<Int> = [];
	var roulette:Array<Int> = [];
	var slotTeams:Array<Int> = [];
	var physicalToLogical:Array<Int> = [];
	var logicalToPhysical:Array<Int> = [];
	var charIds:Array<Int> = [];
	var types:Array<Int> = [];     // +2580[slot]: かくとうタイプ 0..4
	var confirmed:Array<Bool> = []; // +2588[slot]: 0 未决 / 1 ＯＫ！
	var marqueeScroll = 0;         // +2540

	var slotsRoot:h2d.Object;
	var marqueeRoot:h2d.Object;
	var cursors:Array<h2d.Bitmap> = [];
	var tickCount = 0;
	var built = false;

	public function new(game:kd.core.Game) {
		super();
		this.game = game;
		// 槽数 = 参加人数 (byte_4B9985); 玩家数 = game.players (byte_4B9986)
		slotCount = game.participants;
		if( slotCount < 1 ) slotCount = 1;
		if( slotCount > 8 ) slotCount = 8;
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return;
		built = true;

		// 1. 背景: 砖块铺满整屏 (sub_454469 a2=-1 分支 L44428-44432, 无黑底)
		UiKit.menuBackground(this, true);

		// 2. 顶部说明带 320x16 + 滚动文字 (L44424-44425 / L39759-39764)
		var band = new h2d.Bitmap(h2d.Tile.fromColor(0xFF000000, 320, 16), this);
		band.y = 0;
		marqueeRoot = new h2d.Object(this);
		refreshMarquee(true);

		// 3. 初始角色 (sub_448750): 槽0=くにお, CPU 槽 4,8,12,1,5,9,13
		charIds = [];
		types = [];
		confirmed = [];
		var logicalTeams = game.resolveBattleTeams();
		physicalToLogical = [for( i in 0...slotCount ) i];
		physicalToLogical.sort(function(a, b) {
			var teamOrder = logicalTeams[a] - logicalTeams[b];
			return teamOrder != 0 ? teamOrder : a - b;
		});
		logicalToPhysical = [for( i in 0...slotCount ) 0];
		for( i in 0...slotCount ) {
			var logical = physicalToLogical[i];
			logicalToPhysical[logical] = i;
			slotTeams.push(logicalTeams[logical]);
			var c = logical < game.players ? 0 : CPU_INIT[(logical - game.players + CPU_INIT.length) % CPU_INIT.length];
			charIds.push(c % Assets.chars.length);
			types.push(Assets.chars[c % Assets.chars.length].typeId);
			confirmed.push(false);
			displayModes.push(0); skillPages.push(0); roulette.push(0);
		}
		activeSlot = 0;
		for( p in 0...Std.int(Math.max(1, Math.min(game.players, slotCount))) ) {
			playerSlots.push(logicalToPhysical[p]); pads.push(new kd.core.PlayerInput(p));
		}

		slotsRoot = new h2d.Object(this);
		refreshAllSlots();
	}

	/** 槽位 → cell 原点 (sub_454469): x=160*(s/4), y=56*(s%4) */
	static function slotCell(s:Int):{ x:Int, y:Int } {
		return { x: 160 * Std.int(s / 4), y: 56 * (s % 4) };
	}

	/** 物理卡片按队排列，控制者仍使用 Game 的人类前置逻辑编号。 */
	function slotPlayer(s:Int):Int {
		var logical = physicalToLogical[s];
		return logical < game.players ? logical : -1;
	}

	function refreshMarquee(rebuild:Bool) {
		if( marqueeRoot == null ) return;
		if( rebuild ) {
			marqueeRoot.removeChildren();
			var w = MARQUEE.length * 8 + 16; // v39 = 4*lstrlenA + 16 (SJIS 2B/字 → 8px/字)
			var n = Std.int(320 / w) + 2;
			for( i in 0...n ) {
				var t = KFont.drawText(marqueeRoot, w * i, 4, MARQUEE);
				t.x = w * i;
			}
			marqueeRoot.y = 0;
		}
		marqueeRoot.x = -Std.int(marqueeScroll / 2);
	}

	function refreshAllSlots() {
		if( slotsRoot == null ) return;
		slotsRoot.removeChildren();
		cursors = [];

		for( i in 0...slotCount ) {
			var cell = slotCell(i);
			var x = cell.x;
			var y = cell.y;

			var cId = charIds[i] % Assets.chars.length;
			var cData = Assets.chars[cId];
			var tp = types[i] % 5;
			var isOk = confirmed[i];

			// 1. 卡窗 152x48 @ (x+4, y+20) (L44443-44444)
			var cardBg = new h2d.Bitmap(h2d.Tile.fromColor(0xFF000000, 152, 48), slotsRoot);
			cardBg.x = x + 4;
			cardBg.y = y + 20;

			// 2. 脸框底色 24x24 #C67100 @ (x+8, y+40) (L44446-44448)
			var faceBg = new h2d.Bitmap(h2d.Tile.fromColor(0xffC67100, 24, 24), slotsRoot);
			faceBg.x = x + 8;
			faceBg.y = y + 40;

			// 3. 脸图标 Face.bmp @ (x+12, y+40) (L44476)
			drawFaceIcon(slotsRoot, cData.faceId, x + 12, y + 40);

			// 4. 流派剪影 CharSelBody 列 24*type @ (x+8, y+48), 调色板 = 槽位队伍色 (L44477-44485)
			drawSelBody(x + 8, y + 48, tp, i, cId);

			// 5. 标签 (x+8, y+24): ＯＫ！ / nＰ / ＣＰＵ (L44450-44465)
			var sp = slotPlayer(i);
			var tag = isOk ? "ＯＫ！" : (sp >= 0 ? KFont.fw(sp + 1) + "Ｐ" : "ＣＰＵ");
			KFont.drawText(slotsRoot, x + 8, y + 24, tag);

			if( displayModes[i] == 1 ) {
				var labels = ["ぶき", "すばやさ", "ぼうぎょ", "ぶきなげ", "ばね", "りばーす"];
				var values = [cData.weapon, cData.agl, cData.def, cData.wt, cData.jmp, cData.rev];
				for( n in 0...6 ) {
					var lx = n < 3 ? 34 : 96;
					var vx = n < 3 ? 68 : 132;
					KFont.drawText(slotsRoot, x + lx, y + 24 + 16 * (n % 3), labels[n]);
					KFont.drawHalf(slotsRoot, x + vx, y + 24 + 16 * (n % 3), StringTools.lpad(Std.string(values[n]), " ", 3));
				}
				continue;
			}
			if( displayModes[i] == 2 ) {
				var page = skillPages[i];
				if( page == 0 ) {
					for( n in 0...3 ) {
						var id = n < cData.specials.length ? cData.specials[n] : 0;
						KFont.drawText(slotsRoot, x + 36, y + 24 + n * 16, skillName(id));
					}
				} else {
					var id = page <= cData.specials.length ? cData.specials[page - 1] : 0;
					KFont.drawText(slotsRoot, x + 36, y + 24, skillName(id));
					KFont.drawMulti(slotsRoot, x + 36, y + 40, CharSelectHelp.description(id));
				}
				continue;
			}

			// 6. 姓名 (x+36,y+24) / 流派 (x+84,y+24) (L44470-44471)
			KFont.drawText(slotsRoot, x + 36, y + 24, cData.name);
			var fType = (tp < FIGHT_TYPES.length) ? FIGHT_TYPES[tp] : FIGHT_TYPES[0];
			KFont.drawText(slotsRoot, x + 84, y + 24, fType);

			// 7. 数值 (L44559-44601): ＨＰ/てわざ @x+34 值 @x+68; あしわざ/なげわざ @x+96 值 @x+132;
			//    %3d 左对齐画 (sub_47BC5A), タイプ补正: type0 三项+5 / 1 て+15 / 2 あし+15 / 3 なげ+15
			var pAdd = tp == 0 ? 5 : (tp == 1 ? 15 : 0);
			var kAdd = tp == 0 ? 5 : (tp == 2 ? 15 : 0);
			var tAdd = tp == 0 ? 5 : (tp == 3 ? 15 : 0);
			KFont.drawText(slotsRoot, x + 34, y + 40, "ＨＰ");
			KFont.drawText(slotsRoot, x + 68, y + 40, pad3(cData.hp));
			KFont.drawText(slotsRoot, x + 34, y + 56, "てわざ");
			KFont.drawText(slotsRoot, x + 68, y + 56, pad3(cData.punch + pAdd));
			KFont.drawText(slotsRoot, x + 96, y + 40, "あしわざ");
			KFont.drawText(slotsRoot, x + 132, y + 40, pad3(cData.kick + kAdd));
			KFont.drawText(slotsRoot, x + 96, y + 56, "なげわざ");
			KFont.drawText(slotsRoot, x + 132, y + 56, pad3(cData.thw + tAdd));
		}

		// 8. 玩家光标 "%d>" @ (160*(s/4), 56*(s%4)+24) (L40097-40101)
		for( p in 0...playerSlots.length ) {
			var s = playerCursorSlot(p);
			if( s >= 100 ) continue; // 泊位: 无处可去时隐藏 (L40051)
			var cell = slotCell(s);
			var bm = new h2d.Bitmap(KFont.playerCursorTile(p), slotsRoot);
			bm.x = cell.x;
			bm.y = cell.y + 24;
			cursors.push(bm);
		}
	}

	/** 玩家 p 当前编辑的槽位；100+原槽表示暂无可编辑槽的泊位。 */
	function playerCursorSlot(p:Int):Int {
		return playerSlots[p];
	}

	/** %3d 全角空位填充 (sub_47BC5A 数字绘制) */
	static function pad3(v:Int):String {
		var s = KFont.fw(v);
		return s.length >= 3 ? s : StringTools.lpad(s, "　", 3);
	}

	/** 流派剪影: CharSelBody 120x24 列 24*type，调色板取队号 (L44477-44485)。 */
	function drawSelBody(sx:Float, sy:Float, typeId:Int, slot:Int, cId:Int) {
		var bmp = Assets.charSelBody;
		if( bmp == null ) return;
		var palIdx = slotTeams[slot] % Assets.palettes.length;
		var pal = Assets.palettes[palIdx];
		var skin = Assets.skinColors.get(Assets.chars[cId].skinId);
		if( skin != null ) pal = Palette.applySkin(pal, skin);
		var t = Bmp2Tile.get('charselbody_p${palIdx}_s${Assets.chars[cId].skinId}', bmp, pal, 0);
		var col = typeId % 5;
		var sub = t.sub(col * 24, 0, 24, 16);
		var bm = new h2d.Bitmap(sub, slotsRoot);
		bm.x = sx;
		bm.y = sy;
	}

	/** 脸部图标: Face.bmp, 每角色 16 tile (sub_478682) */
	function drawFaceIcon(parent:h2d.Object, faceId:Int, fx:Float, fy:Float) {
		var faceBmp = Assets.faceBmp;
		if( faceBmp == null ) return;
		var faceTile = Bmp2Tile.get("face", faceBmp, faceBmp.palette, 0);
		var pat = FighterSprite.facePatternOf(faceId);
		for( c in 0...2 ) {
			var rel = FighterSprite.faceTileOf(pat, 0, c);
			var gid = faceId * 16 + rel;
			var col = gid % 16;
			var row = Std.int(gid / 16);
			var sub = faceTile.sub(col * 8, row * 8, 8, 8);
			var bm = new h2d.Bitmap(sub, parent);
			bm.x = fx + c * 8;
			bm.y = fy;
		}
	}

	/** 同キャラたいせん OFF 时换角色跳过已锁定槽位角色 (sub_44E484 / L42152-42171) */
	function findNextChar(from:Int, dir:Int):Int {
		var n = Assets.chars.length;
		var c = (from + dir + n) % n;
		var guard = 0;
		while( guard++ < n ) {
			if( Config.sameChar ) break;
			var used = false;
			for( k in 0...slotCount ) {
				if( k != activeSlot && confirmed[k] && charIds[k] == c ) used = true;
			}
			if( !used ) break;
			c = (c + dir + n) % n;
		}
		return c;
	}

	static function skillName(id:Int):String {
		if( id > 72 && (id < 128 || id > 140) ) return "？？？？";
		return (id >= 128 && id <= 140 ? "$1" : "") + kd.res.SpecialNames.nameOf(id);
	}

	function occupied(slot:Int, id:Int):Bool {
		if( Config.sameChar ) return false;
		for( k in 0...slotCount ) if( k != slot && confirmed[k] && charIds[k] == id ) return true;
		return false;
	}

	function randomize(slot:Int) {
		var id = Std.random(Assets.chars.length);
		for( n in 0...Assets.chars.length ) {
			if( !occupied(slot, id) ) break;
			id = (id + 1) % Assets.chars.length;
		}
		charIds[slot] = id;
		types[slot] = Config.randomMartialType ? Std.random(4) : Assets.chars[id].typeId;
	}

	/** 同队 CPU 由本队玩家选；1P 还可接管其它队的 CPU 槽。 */
	function moveCursor(player:Int, backwards:Bool) {
		var from = playerSlots[player];
		var parked = from >= 100;
		if( parked ) from -= 100;
		if( backwards ) confirmed[from] = false;
		// 原版 sub_4576F0 的人类起始槽是回退下限；B 不绕回本队末尾。
		if( backwards && !parked && from == logicalToPhysical[player] ) return;
		var next = -1;
		for( pass in 0...2 ) {
			if( pass == 1 && player != 0 ) break;
			for( step in 1...slotCount + 1 ) {
				var offset = backwards ? (parked ? 1 - step : -step) : step;
				var candidate = (from + offset + 2 * slotCount) % slotCount;
				var owner = slotPlayer(candidate);
				if( owner >= 0 && owner != player ) continue;
				if( !backwards && confirmed[candidate] ) continue;
				if( pass == 0 && slotTeams[candidate] != slotTeams[from] ) continue;
				var busy = false;
				for( p in 0...playerSlots.length ) if( p != player && playerSlots[p] == candidate ) busy = true;
				if( busy ) continue;
				next = candidate; break;
			}
			if( next >= 0 ) break;
		}
		if( next >= 0 ) {
			playerSlots[player] = next;
			if( backwards ) confirmed[next] = false;
		} else if( !backwards ) playerSlots[player] = from + 100;
	}

	public function tick() {
		tickCount++;
		var w = MARQUEE.length * 8 + 16;
		marqueeScroll = (marqueeScroll + 1) % (2 * w);
		if( !built || game.inTransition() ) return;
		refreshMarquee(false);
		var se = kd.res.SoundBank;
		var changed = false;
		var finishRandom = false;
		for( pad in pads ) pad.sample();
		if( kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) { game.gotoMenu(); return; }
		for( p in 0...pads.length ) {
			var pad = pads[p];
			var s = playerSlots[p];
			if( s < 100 && !confirmed[s] ) {
				activeSlot = s;
				var keys = Config.keyBindings[p];
				var horizontal = (kd.core.InputEdge.repeated(keys[3]) ? 1 : 0) - (kd.core.InputEdge.repeated(keys[2]) ? 1 : 0);
				var vertical = (kd.core.InputEdge.repeated(keys[1]) ? 1 : 0) - (kd.core.InputEdge.repeated(keys[0]) ? 1 : 0);
				if( roulette[s] > 0 ) {
					if( ++roulette[s] == 5 ) roulette[s] = 1;
					if( roulette[s] == 1 ) { randomize(s); changed = true; se.playSe("Cursour"); }
				} else if( horizontal != 0 ) {
					charIds[s] = findNextChar(charIds[s], horizontal);
					types[s] = Assets.chars[charIds[s]].typeId;
					skillPages[s] = 0;
					changed = true; se.playSe("Cursour");
				} else if( vertical != 0 ) {
					if( displayModes[s] == 2 ) skillPages[s] = (skillPages[s] + vertical + 4) % 4;
					else { var tp = types[s] + vertical; types[s] = tp < 0 ? 3 : tp >= 4 ? 0 : tp; }
					changed = true; se.playSe("Cursour");
				}
				if( pad.pressedA && !occupied(s, charIds[s]) ) {
					confirmed[s] = true; changed = true; se.playSe("Click");
				}
				if( pad.pressedC ) {
					displayModes[s] = (displayModes[s] + 1) % 3; skillPages[s] = 0;
					changed = true; se.playSe("Cursour");
				}
				if( pad.pressedSelect ) roulette[s] = roulette[s] == 0 ? 1 : 0;
				if( pad.pressedStart ) finishRandom = true;
			}
		}
		// C 第二遍分派回退/前进，避免同帧输入误落在刚转交的 CPU 槽。
		for( p in 0...pads.length ) {
			var s = playerSlots[p];
			if( pads[p].pressedB ) { moveCursor(p, true); changed = true; }
			else if( s < 100 && confirmed[s] ) { moveCursor(p, false); changed = true; }
		}
		if( finishRandom ) {
			for( s in 0...slotCount ) if( !confirmed[s] ) { randomize(s); confirmed[s] = true; }
			changed = true; se.playSe("Click");
		}
		if( changed ) refreshAllSlots();
		var all = true;
		for( locked in confirmed ) if( !locked ) all = false;
		if( all ) {
			applyToGame();
			if( game.mode == 0 || game.mode == 2 ) game.gotoStageSelect(); else game.gotoBattle();
		}
	}

	/** 将选人结果写回全部场内槽；生存模式只写玩家槽，CPU 由战斗装配。 */
	function applyToGame() {
		game.battleChars = [];
		game.battlePals = [];
		game.battleTypes = [];
		game.battleTeams = game.resolveBattleTeams();
		for( logical in 0...charIds.length ) {
			var s = logicalToPhysical[logical];
			game.battleChars.push(charIds[s] % Assets.chars.length);
			game.battlePals.push(slotTeams[s] % Assets.palettes.length);
			game.battleTypes.push(types[s]);
		}
		game.p1Char = game.battleChars[0];
		game.p1Pal = game.battlePals[0];
		game.p1Type = game.battleTypes[0];
		game.p2Cpu = game.players < 2;
		if( charIds.length > 1 ) {
			game.p2Char = game.battleChars[1];
			game.p2Pal = game.battlePals[1];
			game.p2Type = game.battleTypes[1];
		}
		if( game.mode == 2 ) game.p2Cpu = true;
	}
}

/** 原版 sub_47BD8E 解说：VA 4B4F88 / 4B5800，57B/条。 */
class CharSelectHelp {
	static final ACTIVE:Array<String> = [
		"キックがへんか",
		"パンチがへんか",
		"ちゃくちじにキック",
		"ちゃくちじにパンチ",
		"ダウンしたてきのあたまかあしの\\nちかくでキック",
		"ＤＪキックヒットじに\\nDOいがい",
		"ダッシュジャンプじにDO",
		"ジャンプかこうちゅうに\\nキック",
		"ジャンプかこうちゅうに\\nパンチ",
		"ガードがへんか",
		"ジャンプちゅうにキック",
		"ジャンプちゅうかＤＪちゅうに\\nキック",
		"なげがへんか",
		"ななめジャンプちゅうに\\nパンチ",
		"すいちょくジャンプちゅうに\\nパンチ",
		"パンチため",
		"ダッシュかＤＪちゅうに\\nパンチ",
		"ダッシュちゅうにパンチ",
		"ダッシュちゅうにまえ２かい",
		"こうげきをすんぜんでガード",
		"ぶきをもってパンチ",
		"ダッシュちゅうに\\nぶきをなげる",
		"ＤＪちゅうに\\nぶきをなげる",
		"ぼうをもってパンチ",
		"UP２かいのあとパンチ",
		"DO２かい",
		"たおれているキャラを\\nかついでキック",
		"くうちゅうにいるときに\\nDO＋パンチ",
		"くうちゅうにいるときに\\nDO＋パンチ＋キック",
		"かがんだときに\\nUP２かい",
		"ダッシュパンチか\\nＤＪパンチをヒットさせる",
		"ＤＪパンチヒットじに\\n十キーのまえ",
		"うまのりじにキック",
		"ダッシュジャンプ",
		"たおれているてきのあしのちかく\\nてきがわをむいてキック",
		"ダッシュちゅうかＤＪちゅうに\\nぶきをなげる",
		"ちゃくちじにパンチかキック\\n十キーでほうこうしてい",
		"ランダムでひっさつわざが\\nけっていされる"
	];
	static final PASSIVE:Array<String> = [
		"こうげきをくらっても\\nひるまなくなる",
		"こうげきをくらっても\\nひるまなくなる",
		"ＨＰのげんしょうで\\nこうげきりょくがあがる",
		"ＨＰのげんしょうで\\nぼうぎょりょくがあがる",
		"すばやさにボーナス",
		"ドッジボールのあつかいが\\nうまくなる",
		"にだんジャンプ\\nさらにばねにボーナス",
		"たまにぶきをなげたときの\\nダメージがあがる",
		"アイテムのこうかが２ばい",
		"かたてぶきをもっていても\\nガードできる",
		"ばくだんがかならず\\nばくはつする",
		"ガードボタンでおきあがるのを\\nおくらせられる",
		"みずのなかにいると\\nのうりょくがあがる"
	];
	public static function description(id:Int):String {
		if( id >= 128 && id <= 140 ) return PASSIVE[id - 128];
		var index = switch( id ) {
			case 1, 22, 46: 0;
			case 2, 18, 47: 1;
			case 3, 12: 2;
			case 4, 13, 15: 3;
			case 5: 4;
			case 6: 5;
			case 7: 6;
			case 8: 7;
			case 9: 8;
			case 10: 9;
			case 11: 10;
			case 14: 11;
			case 16, 27, 45, 55, 56, 57, 58, 59, 71: 12;
			case 17: 13;
			case 19: 14;
			case 20, 21: 15;
			case 23: 16;
			case 24, 53: 17;
			case 25, 54: 18;
			case 26: 19;
			case 28: 20;
			case 29, 31, 44, 49, 51, 61, 63, 65, 67: 21;
			case 30, 50, 52, 60, 62, 64, 66, 68, 69: 22;
			case 32, 33: 23;
			case 34: 24;
			case 35: 25;
			case 36: 26;
			case 37: 27;
			case 38: 28;
			case 39: 29;
			case 40: 30;
			case 41: 31;
			case 42: 32;
			case 43: 33;
			case 48: 34;
			case 70: 35;
			case 72: 36;
			case 255: 37;
			default: -1;
		};
		return index < 0 ? "" : ACTIVE[index];
	}
}
