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
 * - ←→/A/D: 切人物; ↑↓/W/S: 切状态码; J/Enter: 播放/暂停; K/L: 单帧步进 ±;
 * - Q: 返回菜单; 数字 1..5 切流派图库 override (viewer typeOverride), 0 回自动;
 * - 单帧预览胶片条 (底部): 当前状态逐 tick 展开后按 (库号,帧号) 去重, 每个单帧渲染一枚
 *   0.5x 缩略图 (脚底锚点) + 帧号标签, 当前帧黄框高亮, 胶片条视窗跟随滚动;
 * - 单帧浏览模式 (&fr=<帧号>): 脱离状态序列, 大精灵直接显示指定图库帧, 胶片条切换为
 *   整个图库的单帧列表 (随 K/L/W/S 步进滚动); K/L ±1, W/S ±10;
 * - 画面: 左侧大倍率角色 (实际渲染 1x, 画布本身 320x240), 右侧状态码/帧号信息;
 * - URL 入口: ?anim=1 (Main.hx), 默认人物 0 (くにお); &fr=<帧号>&lib=<库号0..5> 进单帧浏览。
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
	var frameMode:Bool = false;  // 单帧浏览模式 (&fr=<帧号>): 脱离状态序列, 直接展示图库帧
	var frameBrowse:Int = 0;     // 单帧浏览模式当前帧号 (活动库内)

	var sp:FighterSprite;
	var infoRoot:h2d.Object;
	var built = false;

	// ---- 单帧预览胶片条 ----
	var stripRoot:h2d.Object;
	var stripSlots:Array<{ spec:Int, frame:Int }> = []; // 去重后的单帧列表 (库号,帧号)
	var stripXs:Array<Float> = [];                      // 各槽位左缘 x (stripRoot 内坐标)
	var stripGfx:h2d.Graphics;                          // 当前帧高亮框 (stripRoot 子级, 随内容滚动)
	var stripKey:String = "";                           // 重建缓存键 mode|char|pal|override|seq
	var scrollX:Float = 0;                              // 胶片条水平滚动量
	static inline var SLOT_W = 32;                      // 槽宽 (0.5x 缩略图最大 ~32px)
	static inline var STRIP_FEET = 228;                 // 缩略图脚底锚点 y
	static inline var STRIP_TOP = 198;                  // 高亮框顶 y

	public function new(game:kd.core.Game, ?startChar:Int, ?startSeq:Int, ?startTick:Int, ?startFrame:Int, ?startLib:Int) {
		super();
		this.game = game;
		if( startChar != null && startChar >= 0 && startChar < Assets.chars.length ) charId = startChar;
		if( startSeq != null && startSeq >= 1 ) seqIdx = startSeq - 1;
		if( startTick != null && startTick >= 0 ) {
			tickInSeq = startTick;
			playing = false;
		}
		if( startLib != null && startLib >= 1 && startLib <= 5 ) specOverride = startLib - 1;
		if( startFrame != null && startFrame >= 0 ) {
			frameMode = true;
			frameBrowse = startFrame;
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

		// 单帧预览胶片条 (底部)
		stripRoot = new h2d.Object(this);
		rebuildStrip();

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

	/** 活动图库 (单帧浏览模式用): specOverride 0..4 → 库号 1..5, -1 → 基础库 (库号 0) */
	function curLib() {
		var lib = specOverride + 1;
		return {
			lib: lib,
			cg: lib > 0 ? Assets.specCg[specOverride] : Assets.baseCg,
			tp: lib > 0 ? Assets.specTp[specOverride] : Assets.baseTp,
		};
	}

	/**
	 * 单帧预览胶片条: 状态模式 = 当前状态逐 tick 展开后按 (库号,帧号) 去重; 单帧浏览模式 =
	 * 整个活动图库的每帧一枚。每个单帧渲染 0.5x 缩略图 (脚底锚点) + 帧号标签; specOverride
	 * 时全部槽位按强制库渲染 (与 refreshFrame 同语义)。库/人物/调色板/状态未变时直接复用。
	 */
	function rebuildStrip() {
		if( stripRoot == null ) return;
		var key = '${frameMode ? 1 : 0}|${charId}|$palId|$specOverride|${frameMode ? 0 : seqIdx}';
		if( key == stripKey ) return;
		stripKey = key;
		stripRoot.removeChildren();
		stripGfx = new h2d.Graphics(stripRoot); // 高亮框垫底 (fill 不遮部件), 槽位后加在其上
		stripSlots = [];
		stripXs = [];
		scrollX = 0;
		if( frameMode ) {
			// 单帧浏览模式: 活动图库逐帧铺开 (含战斗中不可达的帧, 供任意单帧检视)
			var L = curLib();
			if( L.cg != null && L.tp != null )
				for( f in 0...L.cg.length ) makeSlot(specOverride + 1, f);
		} else {
			var seq = curSeq();
			// 展开 tick 总长: 含 hold 尾段 (totalOf 会排除 dur≥9000 的 hold, 但 hold 末帧
			// 是战斗中真实可达画面, 胶片条必须收录); 纯空表退化为 1 tick
			var total = 0;
			for( seg in seq.segs ) total += seg.dur;
			if( total <= 0 ) total = 1;
			var seen = new Map<Int, Bool>();
			for( t in 0...total ) {
				var pk = SeqTable.pickOf(seq, t);
				var spec = specOverride >= 0 ? specOverride + 1 : pk.spec;
				var f = pk.frame < 0 ? 0 : pk.frame;
				var k = spec * 100000 + f;
				if( seen.exists(k) ) continue;
				seen.set(k, true);
				makeSlot(spec, f);
			}
		}
		refreshStripCursor();
	}

	/** 构建一枚胶片条槽位 (0.5x 缩略图 + 帧号标签), push 进 stripSlots/stripXs */
	function makeSlot(spec:Int, f:Int) {
		var def = Assets.chars[charId];
		var x = stripSlots.length * SLOT_W + 4;
		var slot = new h2d.Object(stripRoot);
		var sp2 = new FighterSprite(slot);
		CharGfx.apply(sp2, def.typeId, palId, def.faceId, def.headId, def.skinId);
		if( spec > 0 ) {
			// 流派库槽位: Body0N + TilePat0N (与 applyGfx/refreshFrame 的配对一致, 库号=spec)
			var body = Assets.bodyBmps[spec - 1];
			if( body != null ) {
				var pal = Assets.palettes[palId];
				var skin = Assets.skinColors.get(def.skinId);
				if( skin != null ) pal = kd.parsers.Palette.applySkin(pal, skin);
				sp2.bodyTile = kd.gfx.Bmp2Tile.get('animv_body${spec - 1}_p$palId', body, pal, 0);
			}
		}
		var cg = spec > 0 ? Assets.specCg[spec - 1] : Assets.baseCg;
		var tp = spec > 0 ? Assets.specTp[spec - 1] : Assets.baseTp;
		sp2.patterns = tp;
		if( cg != null && tp != null && f < cg.length ) sp2.setFrame(cg[f], false);
		slot.scale(0.5);
		slot.x = x + SLOT_W / 2;
		slot.y = STRIP_FEET;
		KFont.drawText(stripRoot, x + 2, STRIP_FEET + 2, Std.string(f), 0, false, 0xB0B0B0);
		stripSlots.push({ spec: spec, frame: f });
		stripXs.push(x);
	}

	/** 当前显示单帧在胶片条中的槽位序号 (无匹配 = -1) */
	function curUniqueIdx():Int {
		if( frameMode ) {
			for( i in 0...stripSlots.length )
				if( stripSlots[i].frame == frameBrowse ) return i;
			return -1;
		}
		var pk = SeqTable.pickOf(curSeq(), tickInSeq);
		var spec = specOverride >= 0 ? specOverride + 1 : pk.spec;
		var f = pk.frame < 0 ? 0 : pk.frame;
		for( i in 0...stripSlots.length )
			if( stripSlots[i].spec == spec && stripSlots[i].frame == f ) return i;
		return -1;
	}

	/** 高亮当前单帧槽位 + 胶片条视窗跟随滚动 (当前槽退出 [8,280] 可视区时拖动) */
	function refreshStripCursor() {
		if( stripGfx == null ) return;
		stripGfx.clear();
		var i = curUniqueIdx();
		if( i < 0 ) return;
		var x = stripXs[i];
		var boxH = STRIP_FEET + 10 - STRIP_TOP;
		stripGfx.beginFill(0xFFFF40, 0.16);
		stripGfx.drawRect(x + 1, STRIP_TOP, SLOT_W - 2, boxH);
		stripGfx.endFill();
		stripGfx.lineStyle(1, 0xFFFF40, 0.8);
		stripGfx.drawRect(x + 0.5, STRIP_TOP + 0.5, SLOT_W - 1, boxH - 1);
		stripGfx.lineStyle();
		var totalW = stripXs[stripXs.length - 1] + SLOT_W + 4;
		var maxScroll = totalW > 320 ? totalW - 320 : 0;
		if( x < scrollX + 8 ) scrollX = x - 8;
		if( x > scrollX + 280 ) scrollX = x - 280;
		if( scrollX > maxScroll ) scrollX = maxScroll;
		if( scrollX < 0 ) scrollX = 0;
		stripRoot.x = -scrollX;
	}

	function redrawInfo() {
		infoRoot.removeChildren();
		var def = Assets.chars[charId];
		var y = 8;
		if( frameMode ) {
			// 单帧浏览模式: 帧号/图库信息, 无序列进度条
			var L = curLib();
			var max = L.cg == null ? 0 : L.cg.length - 1;
			var lines = [
				'CHAR ${charId + 1} ${def.name}',
				'FRAME $frameBrowse',
				'lib:${L.lib} $frameBrowse/$max',
				'K:+ L:- WS:±10',
				"AD:char 0-5:lib Q:out",
			];
			for( i in 0...lines.length ) {
				KFont.drawText(infoRoot, 188, y, lines[i], 0, false, i == 1 ? 0x00FF00 : 0xFFFFFF);
				y += i == 1 ? 14 : 10;
			}
			return;
		}
		var seq = curSeq();
		var frameId = frameShown < 0 ? 0 : frameShown;
		var ui = curUniqueIdx();
		var frameLine = 'frame:$frameId' + (ui >= 0 ? ' [${ui + 1}/${stripSlots.length}]' : '');
		var spec = specOverride >= 0 ? specOverride + 1 : SeqTable.pickOf(seq, tickInSeq).spec;
		var lines = [
			'CHAR ${charId + 1} ${def.name}',
			'STATE ${seq.aid}#${seqIdx + 1}',
			seq.name,
			(seq.loop ? "loop " : "once ") + 'spec:${spec}',
			frameLine,
			playing ? "J:stop K:+ L:-" : "J:play K:+ L:-",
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

	/** 单帧浏览模式: 大精灵直接显示活动图库第 frameBrowse 帧 (clamp 到库长) */
	function refreshFrameBrowse() {
		var L = curLib();
		if( L.cg == null || L.tp == null ) return;
		if( frameBrowse >= L.cg.length ) frameBrowse = L.cg.length - 1;
		if( frameBrowse < 0 ) frameBrowse = 0;
		frameShown = frameBrowse;
		sp.patterns = L.tp;
		sp.setFrame(L.cg[frameBrowse], false);
	}

	public function tick() {
		if( !built || game.inTransition() ) return;

		var dirtyInfo = false;

		// ←/→ 或 A/D: 切人物
		if( kd.core.UiInput.left() ) {
			charId = (charId + Assets.chars.length - 1) % Assets.chars.length;
			applyGfx(); dirtyInfo = true;
		}
		if( kd.core.UiInput.right() ) {
			charId = (charId + 1) % Assets.chars.length;
			applyGfx(); dirtyInfo = true;
		}
		// ↑/↓ 或 W/S: 状态模式 = 切状态码; 单帧模式 = 帧 ±10 快速步进
		if( frameMode ) {
			if( kd.core.UiInput.up() ) frameBrowse -= 10;
			if( kd.core.UiInput.down() ) frameBrowse += 10;
		} else {
			if( kd.core.UiInput.up() ) {
				seqIdx--; tickInSeq = 0; dirtyInfo = true;
			}
			if( kd.core.UiInput.down() ) {
				seqIdx++; tickInSeq = 0; dirtyInfo = true;
			}
		}
		// J/Enter: 播放暂停 (仅状态模式); K: 单帧步进 +1; L: 单帧步进 -1 (胶片条高亮跟随)
		if( !frameMode && kd.core.UiInput.ok() ) {
			playing = !playing; dirtyInfo = true;
		}
		if( kd.core.InputEdge.pressed(hxd.Key.K) ) {
			if( frameMode ) frameBrowse++; else tickInSeq++;
			dirtyInfo = true;
		}
		if( kd.core.InputEdge.pressed(hxd.Key.L) ) {
			if( frameMode ) frameBrowse--; else tickInSeq = tickInSeq > 0 ? tickInSeq - 1 : 0;
			dirtyInfo = true;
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
		rebuildStrip();
		if( frameMode ) refreshFrameBrowse(); else refreshFrame();
		refreshStripCursor();
		if( dirtyInfo || playing ) redrawInfo();
	}
}
