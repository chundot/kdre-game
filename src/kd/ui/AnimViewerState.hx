package kd.ui;

import kd.fighter.CharGfx;
import kd.fighter.SeqTable;
import kd.gfx.FighterSprite;
import kd.res.Assets;

/**
 * AnimViewerState — 动画帧查看调试界面 (开发辅助, 类似 viewer/ 的人物动画检视器)。
 *
 * 功能 (参考 viewer/src/main.ts 人物页):
 * - 遍历 SeqTable.LIST 全部状态码 (ActionID), 按 tick 展开逐帧播放;
 * - ←→/A/D: 切人物; ↑↓/W/S: 切状态码; J/Enter: 播放/暂停; K: 单帧步进;
 * - Q: 返回菜单; 数字 1..5 切流派图库 override (viewer typeOverride), 0 回自动;
 * - 画面: 左侧大倍率角色 (实际渲染 1x, 画布本身 320x240), 右侧状态码/帧号信息;
 * - URL 入口: ?anim=1 (Main.hx), 默认人物 0 (くにお)。
 */
class AnimViewerState extends h2d.Object {

	var game:kd.core.Game;
	var charId:Int = 0;
	var palId:Int = 0;
	var seqIdx:Int = 0;      // SeqTable.LIST 索引
	var tickInSeq:Int = 0;   // 当前序列内 tick
	var playing:Bool = true;
	var specOverride:Int = -1; // -1=按 SeqDef.spec; 0..4 强制图库
	var frameShown:Int = -1;

	var sp:FighterSprite;
	var infoRoot:h2d.Object;
	var built = false;

	public function new(game:kd.core.Game, ?startChar:Int, ?startSeq:Int, ?startTick:Int) {
		super();
		this.game = game;
		if( startChar != null && startChar >= 0 && startChar < Assets.chars.length ) charId = startChar;
		if( startSeq != null && startSeq >= 1 ) seqIdx = startSeq - 1;
		if( startTick != null && startTick >= 0 ) {
			tickInSeq = startTick;
			playing = false;
		}
		KFont.ensure(() -> build());
	}

	function build() {
		if( built ) return;
		built = true;

		// 纯黑背景 (调试画面, 不用菜单砖块)
		var bg = new h2d.Bitmap(h2d.Tile.fromColor(0xFF202020, 320, 240), this);

		sp = new FighterSprite(this);
		sp.x = 90;
		sp.y = 190;
		applyGfx();

		// 底部地面参考线
		var ground = new h2d.Bitmap(h2d.Tile.fromColor(0xFF505050, 180, 1), this);
		ground.x = 0;
		ground.y = 190;

		infoRoot = new h2d.Object(this);
		redrawInfo();
	}

	function applyGfx() {
		var def = Assets.chars[charId];
		CharGfx.apply(sp, def.typeId, palId, def.faceId, def.headId, def.skinId);
		if( specOverride >= 0 ) {
			// 强制流派图库 (viewer typeOverride 等价): Body0N + CharGraphic0N/TilePat0N
			var body = Assets.bodyBmps[specOverride];
			if( body != null ) {
				var pal = Assets.palettes[palId];
				var skin = Assets.skinColors.get(def.skinId);
				if( skin != null ) pal = kd.parsers.Palette.applySkin(pal, skin);
				sp.bodyTile = kd.gfx.Bmp2Tile.get('animv_body${specOverride}_p$palId', body, pal, 0);
			}
		}
	}

	function curSeq() {
		SeqTable.get(0); // 触发 init
		if( seqIdx < 0 ) seqIdx = 0;
		if( seqIdx >= SeqTable.LIST.length ) seqIdx = SeqTable.LIST.length - 1;
		return SeqTable.LIST[seqIdx];
	}

	function redrawInfo() {
		infoRoot.removeChildren();
		var seq = curSeq();
		var def = Assets.chars[charId];
		var frameId = frameShown < 0 ? 0 : frameShown;
		var spec = specOverride >= 0 ? specOverride + 1 : SeqTable.pickOf(seq, tickInSeq).spec;
		var lines = [
			'CHAR ${charId + 1} ${def.name}',
			'STATE ${seq.aid}#${seqIdx + 1}',
			seq.name,
			(seq.loop ? "loop " : "once ") + 'spec:${spec}',
			'frame:${frameId}',
			playing ? "J:stop K:frame" : "J:play K:frame",
			"AD:char WS:state Q:out",
		];
		var y = 8;
		for( i in 0...lines.length ) {
			KFont.drawText(infoRoot, 188, y, lines[i], 0, false, i == 1 ? 0x00FF00 : 0xFFFFFF);
			y += i == 1 ? 14 : 10;
		}
		// 序列帧条 (当前帧高亮)
		var total = Std.int(Math.max(1, SeqTable.totalOf(seq)));
		var t = tickInSeq < total ? tickInSeq : total - 1;
		var barW = 126;
		var bar = new h2d.Bitmap(h2d.Tile.fromColor(0xFF404040, barW, 2), infoRoot);
		bar.x = 188;
		bar.y = y + 4;
		if( total > 0 ) {
			var pos = Std.int(t * barW / total);
			var cur = new h2d.Bitmap(h2d.Tile.fromColor(0xFFFFFF00, 2, 6), infoRoot);
			cur.x = 188 + pos;
			cur.y = y + 2;
		}
	}

	function refreshFrame() {
		var seq = curSeq();
		var pk = SeqTable.pickOf(seq, tickInSeq);
		var f = pk.frame;
		if( f < 0 ) f = 0;
		// spec 按段驱动切库: 混合 SO 状态 (如 AID58 TY0: 31/30@基础 → 11/12/13@流派) 逐段切换
		// specOverride 0..4 = 强制 Body01..05 + 对应库 CG01..05 (与 applyGfx 的 bodyBmps[specOverride] 对齐, 库号=override+1)
		var spec = specOverride >= 0 ? specOverride + 1 : pk.spec;
		var cg = spec > 0 ? Assets.specCg[spec - 1] : Assets.baseCg;
		var tp = spec > 0 ? Assets.specTp[spec - 1] : Assets.baseTp;
		// 状态中途翻转 (SeqDef.turns, C +424 toggle): ≤tick 翻转数奇偶 → 镜像 (166 旋转击后半程等)
		var flip = false;
		if( seq.turns.length > 0 ) {
			var n = 0;
			for( t in seq.turns ) if( t <= tickInSeq ) n++;
			flip = (n & 1) == 1;
		}
		if( cg != null && tp != null && f < cg.length ) {
			frameShown = f;
			sp.patterns = tp;
			sp.setFrame(cg[f], flip);
		}
	}

	public function tick() {
		if( !built || game.inTransition() ) return;

		var dirtyInfo = false;

		// ←/→ 或 A/D: 切人物
		if( kd.core.InputEdge.pressed(hxd.Key.LEFT) || kd.core.InputEdge.pressed(hxd.Key.A) ) {
			charId = (charId + Assets.chars.length - 1) % Assets.chars.length;
			applyGfx(); dirtyInfo = true;
		}
		if( kd.core.InputEdge.pressed(hxd.Key.RIGHT) || kd.core.InputEdge.pressed(hxd.Key.D) ) {
			charId = (charId + 1) % Assets.chars.length;
			applyGfx(); dirtyInfo = true;
		}
		// ↑/↓ 或 W/S: 切状态码
		if( kd.core.InputEdge.pressed(hxd.Key.UP) || kd.core.InputEdge.pressed(hxd.Key.W) ) {
			seqIdx--; tickInSeq = 0; dirtyInfo = true;
		}
		if( kd.core.InputEdge.pressed(hxd.Key.DOWN) || kd.core.InputEdge.pressed(hxd.Key.S) ) {
			seqIdx++; tickInSeq = 0; dirtyInfo = true;
		}
		// J/Enter: 播放暂停; K: 单帧步进
		if( kd.core.InputEdge.pressed(hxd.Key.J) || kd.core.InputEdge.pressed(hxd.Key.ENTER) ) {
			playing = !playing; dirtyInfo = true;
		}
		if( kd.core.InputEdge.pressed(hxd.Key.K) ) {
			tickInSeq++; dirtyInfo = true;
		}
		// 1..5 强制流派图库, 0 自动; </> 切调色板
		for( n in 0...6 ) {
			if( kd.core.InputEdge.pressed(hxd.Key.NUMBER_0 + n) ) {
				specOverride = n == 0 ? -1 : n - 1;
				applyGfx(); dirtyInfo = true;
			}
		}
		if( kd.core.InputEdge.pressed(hxd.Key.QWERTY_PERIOD) ) {
			palId = (palId + 13 - 1) % 13; applyGfx(); dirtyInfo = true;
		}
		if( kd.core.InputEdge.pressed(hxd.Key.QWERTY_SLASH) ) {
			palId = (palId + 1) % 13; applyGfx(); dirtyInfo = true;
		}
		// Q: 回菜单
		if( kd.core.InputEdge.pressed(hxd.Key.Q) || kd.core.InputEdge.pressed(hxd.Key.ESCAPE) ) {
			game.gotoMenu();
			return;
		}

		if( playing ) tickInSeq++;
		refreshFrame();
		if( dirtyInfo || playing ) redrawInfo();
	}
}
