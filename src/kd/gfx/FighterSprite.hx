package kd.gfx;

import kd.parsers.Bmp;
import kd.parsers.CharData;
import kd.parsers.CharGraphic;
import kd.parsers.Palette;
import kd.parsers.StageData;
import kd.parsers.TilePat;
import kd.parsers.Types;

/**
 * FighterSprite — 角色帧合成器 (对应 characterRenderer.ts 的渲染逻辑,
 * 即 KD.exe sub_4788FA / sub_478682 / sub_409096)。
 * 部件从 Body 图 sheet 切 8x8 子块; 翻转为 h2d.Tile.flipX/flipY 零拷贝。
 * 头部/五官按 frame.flags 与 FACE/HEAD 常量表合成; layer 控制在部件之下先画。
 */
class FighterSprite extends h2d.Object {

	// Face Pattern 表 (byte_4B0113 / byte_4B011F / byte_4B012A)
	static final FACE_WIDTHS = [0, 2, 2, 2, 2, 2, 1, 1, 2, 2];
	static final FACE_HEIGHTS = [0, 1, 1, 1, 1, 1, 2, 2, 1, 1];
	static final FACE_TILE_TABLE = [0, 0, 0, 1, 2, 3, 4, 5, 6, 3, 7, 8, 10, 9, 11, 12, 13, 14, 15, 3];
	// Head 模式表 (byte_4B012A[22..61] @ VA 0x4B0140): 每组 [tl,tr,bl,br] (1-based, 0=空)
	static final HEAD_TILE_TABLE = [
		[1, 2, 3, 4], [5, 6, 0, 0], [7, 8, 0, 0], [9, 10, 11, 12], [13, 14, 15, 16],
		[17, 18, 19, 20], [1, 2, 0, 0], [21, 22, 23, 24], [25, 26, 0, 0], [27, 28, 29, 30]
	];

	// 图集 sheet
	public var bodyTile:h2d.Tile;     // Body BMP (128x512, 调色板已应用)
	public var faceTile:h2d.Tile;     // Face.bmp (128x488, 内嵌调色板)
	public var headTile:h2d.Tile;     // Head.bmp (240x32, 队服调色板)
	public var patterns:Array<TilePattern>;

	// 池
	var partPool:Array<h2d.Bitmap> = [];
	var headPool:Array<h2d.Bitmap> = [];

	public var frameId:Int = -1;
	public var flipped:Bool = false; // 面朝右(false 朝右) — 语义: flipHorizontal 镜像
	public var faceId:Int = 0;
	public var headId:Int = 0;

	// 调试开关
	public var showBoxes:Bool = false;
	public var bodyBox:Null<{ l:Float, t:Float, r:Float, b:Float }> = null;
	public var hitBox:Null<{ l:Float, t:Float, r:Float, b:Float }> = null;

	var boxGfx:h2d.Graphics;

	var curFrame:CharGraphicFrame;

	/** 脚底阴影 (Shadow.bmp 16x4, 可空) */
	public var shadowGfx:Null<h2d.Bitmap> = null;

	public function setShadow(tile:h2d.Tile) {
		if( shadowGfx == null ) {
			shadowGfx = new h2d.Bitmap(tile, this);
		} else {
			shadowGfx.tile = tile;
		}
		shadowGfx.x = -8;
		shadowGfx.y = 0;
	}

	public function new(?parent:h2d.Object) {
		super(parent);
		// 预建头部位图 (最大 2x2), 保证 z 序恒在部件之下
		for( i in 0...4 ) {
			var nb = new h2d.Bitmap(null, this);
			nb.visible = false;
			headPool.push(nb);
		}
	}

	/** 释放池 (进入新场景时) */
	public function release() {
		for( b in partPool ) b.remove();
		for( b in headPool ) b.remove();
		partPool = [];
		headPool = [];
		frameId = -1;
		curFrame = null;
		if( boxGfx != null ) { boxGfx.remove(); boxGfx = null; }
	}

	public function setFrame(f:CharGraphicFrame) {
		if( f == null ) { clear(); return; }
		var keyChanged = frameId != f.id || flipped != flipped;
		curFrame = f;
		frameId = f.id;
		keyChanged = true; // 简化: 每帧重建 (数量小, 池化)

		// 2. 头/五官 — 必须先于部件分配 (heaps 子序即 z 序):
		// 原版 sub_4788FA 在 frame.layer 层先画头再叠部件 (viewer characterRenderer 同序)
		var hi = 0;
		renderHeadFace(f, (tile:h2d.Tile, x:Float, y:Float) -> {
			while( hi >= headPool.length ) {
				var nb = new h2d.Bitmap(null, this);
				headPool.push(nb);
			}
			var hb = headPool[hi++];
			hb.tile = tile;
			hb.x = x;
			hb.y = y;
			hb.visible = true;
		});

		while( hi < headPool.length ) {
			headPool[hi].visible = false;
			hi++;
		}

		// 1. 部件 (renderPart 逻辑, 叠在头部之上)
		var pi = 0;
		for( part in f.parts ) {
			if( part.tpIndex < 0 || part.tpIndex >= patterns.length ) continue;
			var pat = patterns[part.tpIndex];
			var pw = pat.width;
			var ph = pat.height;
			var partFlipX = part.flags1 != 0;
			var partFlipY = part.flags2 != 0;
			var effFlipX = flipped ? !partFlipX : partFlipX;
			var effFlipY = partFlipY;
			var baseX = flipped ? -part.offsetX - pw * 8 : part.offsetX;
			var baseY = part.offsetY;
			for( row in 0...ph ) {
				for( col in 0...pw ) {
					var rawTile = pat.tileIndices[row * pw + col];
					if( rawTile == 0 ) continue;
					var tileId = rawTile - 1;
					var srcCol = tileId % 16;
					var srcRow = Std.int(tileId / 16);
					var destCol = effFlipX ? pw - 1 - col : col;
					var destRow = effFlipY ? ph - 1 - row : row;
					var bmp = getPartBitmap(pi);
					var t = bodyTile.sub(srcCol * 8, srcRow * 8, 8, 8);
					if( effFlipX ) t.flipX();
					if( effFlipY ) t.flipY();
					bmp.tile = t;
					bmp.x = baseX + destCol * 8;
					bmp.y = baseY + destRow * 8;
					bmp.visible = true;
					pi++;
				}
			}
		}
		// 隐藏多余的部件池
		while( pi < partPool.length ) {
			partPool[pi].visible = false;
			pi++;
		}

		if( boxGfx != null ) boxGfx.remove();
		if( showBoxes ) {
			boxGfx = new h2d.Graphics(this);
			drawBoxes(boxGfx, f);
		}
	}

	public function clear() {
		for( b in partPool ) b.visible = false;
		for( b in headPool ) b.visible = false;
		curFrame = null;
		frameId = -1;
	}

	inline function getPartBitmap(i:Int):h2d.Bitmap {
		while( i >= partPool.length ) {
			var b = new h2d.Bitmap(null, this);
			b.visible = false;
			partPool.push(b);
		}
		return partPool[i];
	}

	/** 头部/五官合成回调式渲染 (emit 摆位) */
	function renderHeadFace(f:CharGraphicFrame, emit:(h2d.Tile, Float, Float)->Void) {
		if( f.parts.length == 0 ) return;
		var p0 = f.parts[0];
		var flagByte3 = f.flags.length > 3 ? f.flags[3] : 0;
		var frameHeadFlipX = (flagByte3 & 1) != 0;
		var frameHeadFlipY = (flagByte3 & 2) != 0;
		var effHeadFlipX = flipped ? !frameHeadFlipX : frameHeadFlipX;
		var effHeadFlipY = frameHeadFlipY;
		var activeFacePat = f.facePattern;
		var isSpecialHead = activeFacePat >= 0x80;
		var relOx = f.headOffsetX;
		var relOy = f.headOffsetY;

		// CASE A: 普通表情 (Face.bmp 内嵌调色板)
		if( faceTile != null && !isSpecialHead && activeFacePat > 0 && activeFacePat < FACE_WIDTHS.length ) {
			var pw = FACE_WIDTHS[activeFacePat];
			var ph = FACE_HEIGHTS[activeFacePat];
			var baseTileOffset = faceId * 16;
			var rawHeadX = p0.offsetX + relOx + (frameHeadFlipX && pw == 1 ? 8 : 0);
			var rawHeadY = p0.offsetY + relOy + (frameHeadFlipY && ph == 1 ? 8 : 0);
			var headBaseX = flipped ? (-rawHeadX - pw * 8) : rawHeadX;
			var headBaseY = rawHeadY;
			for( r in 0...ph ) {
				for( c in 0...pw ) {
					var tileTableIdx = 2 * activeFacePat + (r * pw + c);
					var relTileId = tileTableIdx < FACE_TILE_TABLE.length ? FACE_TILE_TABLE[tileTableIdx] : 0;
					var globalTileId = baseTileOffset + relTileId;
					var srcCol = globalTileId % 16;
					var srcRow = Std.int(globalTileId / 16);
					var destCol = effHeadFlipX ? pw - 1 - c : c;
					var destRow = effHeadFlipY ? ph - 1 - r : r;
					var t = faceTile.sub(srcCol * 8, srcRow * 8, 8, 8);
					if( effHeadFlipX ) t.flipX();
					if( effHeadFlipY ) t.flipY();
					emit(t, headBaseX + destCol * 8, headBaseY + destRow * 8);
				}
			}
		}
		// CASE B: 受击头 (Head.bmp, facePattern >= 0x80)
		else if( headTile != null && isSpecialHead ) {
			var rawIdx = Std.int(Math.max(0, activeFacePat - 128));
			var groupIdx = rawIdx % HEAD_TILE_TABLE.length;
			var tileRowIndices = HEAD_TILE_TABLE[groupIdx];
			var pw = 2;
			var ph = 2;
			var rawHeadX = p0.offsetX + relOx;
			var rawHeadY = p0.offsetY + relOy;
			var headBaseX = flipped ? (-rawHeadX - pw * 8) : rawHeadX;
			var headBaseY = rawHeadY;
			var headStyle = headId % 2;
			var bmpRowY = (headStyle * 2) * 8;
			for( r in 0...ph ) {
				var destRow = effHeadFlipY ? ph - 1 - r : r;
				var rowTiles = r == 0 ? [tileRowIndices[0], tileRowIndices[1]] : [tileRowIndices[2], tileRowIndices[3]];
				for( c in 0...pw ) {
					var rawTile = rowTiles[c];
					if( rawTile == 0 ) continue;
					var tileColIdx = rawTile - 1;
					var destCol = effHeadFlipX ? pw - 1 - c : c;
					var t = headTile.sub(tileColIdx * 8, bmpRowY, 8, 8);
					if( effHeadFlipX ) t.flipX();
					if( effHeadFlipY ) t.flipY();
					emit(t, headBaseX + destCol * 8, headBaseY + destRow * 8);
				}
			}
		}
	}

	function drawBoxes(g:h2d.Graphics, f:CharGraphicFrame) {
		g.clear();
		var db = f.damageBox;
		var hb = f.hitBox;
		if( flipped ) {
			db = { left: -db.right, top: db.top, right: -db.left, bottom: db.bottom };
			hb = { left: -hb.right, top: hb.top, right: -hb.left, bottom: hb.bottom };
		}
		var dW = db.right - db.left, dH = db.bottom - db.top;
		if( dW > 0 && dH > 0 ) {
			g.beginFill(0x40a0ff, 0.25);
			g.drawRect(db.left, db.top, dW, dH);
			g.endFill();
			g.lineStyle(1, 0x40a0ff, 1);
			g.drawRect(db.left, db.top, dW, dH);
		}
		var hW = hb.right - hb.left, hH = hb.bottom - hb.top;
		if( hW > 0 && hH > 0 ) {
			var isAttack = dW > 0;
			var col = isAttack ? 0xff4040 : 0x40ff60;
			g.beginFill(col, 0.3);
			g.drawRect(hb.left, hb.top, hW, hH);
			g.endFill();
			g.lineStyle(1, col, 1);
			g.drawRect(hb.left, hb.top, hW, hH);
		}
	}
}