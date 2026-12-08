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
	public static final FACE_WIDTHS = [0, 2, 2, 2, 2, 2, 1, 1, 2, 2];
	public static final FACE_HEIGHTS = [0, 1, 1, 1, 1, 1, 2, 2, 1, 1];
	public static final FACE_TILE_TABLE = [0, 0, 0, 1, 2, 3, 4, 5, 6, 3, 7, 8, 10, 9, 11, 12, 13, 14, 15, 3];

	/** 脸 pattern id (选人界面用: pattern 1 = 普通正面脸) */
	public static function facePatternOf(faceId:Int):Int {
		return 1;
	}

	/** 脸 tile 表项 (FACE_TILE_TABLE[2*pattern + r*pw + c]) */
	public static function faceTileOf(pattern:Int, r:Int, c:Int):Int {
		var idx = 2 * pattern + (r * 2 + c);
		return idx < FACE_TILE_TABLE.length ? FACE_TILE_TABLE[idx] : 0;
	}
	// Head 模式表 (byte_4B012A[22..61] @ VA 0x4B0140): 每组 [tl,tr,bl,br] (1-based, 0=空)
	static final HEAD_TILE_TABLE = [
		[1, 2, 3, 4], [5, 6, 0, 0], [7, 8, 0, 0], [9, 10, 11, 12], [13, 14, 15, 16],
		[17, 18, 19, 20], [1, 2, 0, 0], [21, 22, 23, 24], [25, 26, 0, 0], [27, 28, 29, 30]
	];

	// 图集 sheet
	public var bodyTile:h2d.Tile;     // Body BMP (128x512, 调色板已应用)
	public var faceTile:h2d.Tile;     // Face.bmp (128x488, 内嵌调色板)
	public var headTile:h2d.Tile;     // Head.bmp (240x32, 队服调色板)
	/** CG 颜面模式 (LoadCharGraphic flag=1 → renderRec+25, sub_478607 L59254-59271):
	 *  面图按 32×16 格整张取 — 源矩形 ((facePattern-1)*32, faceId*16, 32, 16);
	 *  faceId = girl.face 行号 (actor+80 → CheerGirlData 记录 +16)。 */
	public var cgFace:Bool = false;
	public var patterns:Array<TilePattern>;

	// 池
	var partPool:Array<h2d.Bitmap> = [];
	var headPool:Array<h2d.Bitmap> = [];
	/** 被持武器 (子节点, 在当前帧 weaponLayer 处插层合成 — C sub_40230C 10186-10197) */
	var weaponSpr:kd.gfx.WeaponSprite = null;
	var previewWeaponId:Int = -1;

	public var frameId:Int = -1;
	public var flipped:Bool = false; // 面朝右(false 朝右) — 语义: flipHorizontal 镜像
	public var faceId:Int = 0;
	public var headId:Int = 0;
	public var drawOmit:Int = 0;     // 水面浸入截断像素 (底部削去 drawOmit 像素)

	// 调试开关
	public var showBoxes:Bool = false;
	public var bodyBox:Null<{ l:Float, t:Float, r:Float, b:Float }> = null;
	public var hitBox:Null<{ l:Float, t:Float, r:Float, b:Float }> = null;

	var boxGfx:h2d.Graphics;

	var curFrame:CharGraphicFrame;
	/** 当前帧记录只读访问 (WeaponEnt.throwFrom 手部锚点等) */
	public function frame():Null<CharGraphicFrame> return curFrame;

	/** 脚底阴影 (Shadow.bmp 16x4, 可空) */
	public var shadowGfx:Null<h2d.Bitmap> = null;

	public function setShadow(tile:h2d.Tile) {
		if( shadowGfx == null ) {
			shadowGfx = new h2d.Bitmap(tile);
			addChildAt(shadowGfx, 0);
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

	/** 本体闪烁态 (+176 渲染语义, sub_40230C 10151: 本体隔帧跳绘, 影子在其之前常显) */
	public var blinkHide:Bool = false;

	/** 78/79 死亡受身闪烁 (15860: +176=tick/5%2) — hide=true 隐藏本体切片; false 重建可见性 */
	public function applyBlink(hide:Bool) {
		blinkHide = hide;
		if( hide ) {
			for( b in partPool ) b.visible = false;
			for( b in headPool ) b.visible = false;
			if( weaponSpr != null ) weaponSpr.visible = false;
		} else if( curFrame != null ) {
			setFrame(curFrame, flipped); // setFrame 全量重建切片可见性
		}
	}

	/**
	 * 被持武器每帧同步 (C 绘制侧 sub_498F3D 每次 draw 重算 +20):
	 * 帧号 = 持械姿势表 dword_4B7180[11×存储类型 + 姿势类(当前帧记录 +10)];
	 * 锚点 = 帧记录 +11/+13 (dat 为左向基准, 朝右取负 — 加载器镜像对 L60238-60241);
	 * 相对角色原点 (x=手部横偏, y=手部纵偏), 无旋转 — WeaponCG 只有 flipX/flipY。
	 */
	public function syncHeldWeapon(f:kd.fighter.Fighter) {
		if( weaponSpr == null ) weaponSpr = new kd.gfx.WeaponSprite(this);
		var w = f.heldWeapon;
		if( blinkHide || w == null || !f.holdWeapon || curFrame == null ) {
			if( weaponSpr.visible ) weaponSpr.visible = false;
			return;
		}
		if( curFrame.poseClass == 0 ) { // 姿势类 0 该帧不画武器 (sub_40230C 10188 门)
			if( weaponSpr.visible ) weaponSpr.visible = false;
			return;
		}
		var right = f.facing > 0; // +424: 0=左 1=右 (docs L152)
		weaponSpr.visible = true;
		// 锚点 (sub_4967E4 case1 L73443-73448 / sub_498F3D L74525-74530):
		// w+96 = 100×pair[+424] + 持有者x → 朝右用 +12(=−手x), 朝左用 +11;
		// w+104 = 100×+13 + 持有者z → 手y 恒用索引 0 (+14 从不被消费, 不随朝向翻转);
		// 投影 screenY = 镜头y + (w+100 + w+104)/100 = 脚点screenY + 手y (正=向下)。
		weaponSpr.x = right ? -curFrame.handX : curFrame.handX;
		weaponSpr.y = curFrame.handY;
		var flashTick = f.battle != null ? f.battle.tick : 0;
		weaponSpr.setFlash(w.flashKind, flashTick);
		weaponSpr.setFrameById(kd.core.WeaponEnt.heldFrame(w.wtype, curFrame.poseClass), right);
	}

	/** UI actor composition with a 1-based weapon id (0 = empty hands). */
	public function setPreviewFrame(f:CharGraphicFrame, flipH:Bool = false, weaponId:Int = 0) {
		var changed = curFrame != f || flipped != flipH || previewWeaponId != weaponId;
		previewWeaponId = weaponId;
		if( weaponId <= 0 || f == null || f.poseClass == 0 ) {
			if( weaponSpr != null ) weaponSpr.visible = false;
		} else {
			if( weaponSpr == null ) weaponSpr = new kd.gfx.WeaponSprite(this);
			weaponSpr.visible = true;
			weaponSpr.x = flipH ? -f.handX : f.handX;
			weaponSpr.y = f.handY;
			weaponSpr.setFlash(0, 0);
			weaponSpr.setFrameById(kd.core.WeaponEnt.heldFrame(weaponId - 1, f.poseClass), flipH);
		}
		if( changed ) setFrame(f, flipH);
	}

	public function setFrame(f:CharGraphicFrame, flipH:Bool = false) {
		if( f == null ) { clear(); return; }
		flipped = flipH;
		curFrame = f;
		frameId = f.id;

		// 隐藏已有位图
		for( b in partPool ) b.visible = false;
		for( b in headPool ) b.visible = false;

		var pi = 0;
		var hi = 0;

		// 1. 准备头部位图切片
		var headBitmaps:Array<{ t:h2d.Tile, x:Float, y:Float, fl:Int }> = [];
		renderHeadFace(f, (tile:h2d.Tile, x:Float, y:Float, fl:Int) -> {
			headBitmaps.push({ t: tile, x: x, y: y, fl: fl });
		});

		inline function emitHead() {
			for( hb in headBitmaps ) {
				var ht = hb.t;
				var hh = Std.int(ht.height);
				// 水面浸入截断同 emitPart (sub_48FB00: 颜面/头部瓦片同样从底部削去
				// drawOmit 像素 — 卧倒姿势颜面近水线时不再浮在水面上)
				var cutFromBottom = (drawOmit > 0) ? Std.int(hb.y + hh - (-drawOmit)) : 0;
				if( cutFromBottom >= hh ) continue; // 完全没入水中
				if( cutFromBottom > 0 ) ht = cropTileBottom(ht, cutFromBottom, hb.fl);
				while( hi >= headPool.length ) {
					var nb = new h2d.Bitmap(null, this);
					headPool.push(nb);
				}
				var b = headPool[hi++];
				b.tile = ht;
				b.x = hb.x;
				b.y = hb.y;
				b.visible = true;
				// 确保子对象在容器内的层次
				addChild(b);
			}
		}

		inline function emitPart(part:FramePart) {
			if( part.tpIndex < 0 || part.tpIndex >= patterns.length ) return;
			var pat = patterns[part.tpIndex];
			var pw = pat.width;
			var ph = pat.height;
			var partFlipX = part.flags1 != 0;
			var partFlipY = part.flags2 != 0;
			// effFlipX = 部件翻转 XOR 整体翻转 (sub_478C4C L59617-59620)
			var effFlipX = flipped ? !partFlipX : partFlipX;
			var effFlipY = partFlipY;
			// flip 语义 (viewer characterRenderer.renderPart 同源): 整体翻转时部件包围盒绕锚点
			// X=0 镜像 → baseX = -offsetX - pw*8, 落在 [-offsetX-pw*8, -offsetX); 盒内仍按
			// effFlipX 反序排列 (destCol = pw-1-col)。
			var baseX = flipped ? -part.offsetX - pw * 8 : part.offsetX;
			var baseY = part.offsetY;
			for( row in 0...ph ) {
				for( col in 0...pw ) {
					var rawTile = pat.tileIndices[row * pw + col];
					// 0 或越界脏数据 = 空切片 (viewer characterRenderer 同: rawTile==0 || >1000 跳过)
					if( rawTile == 0 || rawTile > 1000 ) continue;
					var tileId = rawTile - 1;
					var srcCol = tileId % 16;
					var srcRow = Std.int(tileId / 16);
					var destCol = effFlipX ? pw - 1 - col : col;
					var destRow = effFlipY ? ph - 1 - row : row;
					var tileTop = baseY + destRow * 8;
					var tileBottom = tileTop + 8;
					// 水面浸入截断 (sub_48FB00 L70441-70497: 从底部削去 drawOmit 像素)
					var cutFromBottom = (drawOmit > 0) ? Std.int(tileBottom - (-drawOmit)) : 0;
					if( cutFromBottom >= 8 ) continue; // 瓦片完全没入水中
					var drawH = (cutFromBottom > 0) ? (8 - cutFromBottom) : 8;
					var bmp = getPartBitmap(pi++);
					var t = bodyTile.sub(srcCol * 8, srcRow * 8, 8, drawH);
					if( effFlipX ) {
						t.flipX();
						t.dx += t.width; // Tile.flipX 同时改 dx；格子位置已在 destCol 中镜像
					}
					if( effFlipY ) {
						t.flipY();
						t.dy += t.height;
					}
					bmp.tile = t;
					bmp.x = baseX + destCol * 8;
					bmp.y = tileTop;
					bmp.visible = true;
					addChild(bmp);
				}
			}
		}

	// Layer 驱动的分层合成 (sub_4788FA / characterRenderer.ts)
	var targetHeadLayer = f.layer;
	var totalLayers = Std.int(Math.max(f.parts.length, targetHeadLayer + 1));
	// 被持武器插入层 (帧记录 +15, sub_475EB0==i; ≥部件数 → 最前)
	var wl = (weaponSpr != null && weaponSpr.visible && f.weaponLayer >= 0) ? f.weaponLayer : -1;
	if( wl > f.parts.length ) wl = f.parts.length;
	for( i in 0...totalLayers ) {
		if( i == targetHeadLayer ) {
			emitHead();
		}
		if( i == wl ) addChild(weaponSpr); // C: head, weapon, then this body part.
		if( i < f.parts.length ) {
			emitPart(f.parts[i]);
		}
	}
	if( wl >= totalLayers && weaponSpr != null && weaponSpr.visible ) addChild(weaponSpr);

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

	/** 水面截断: 从瓦片绘制底边削去 cutPx (fl: 1=flipX, 2=flipY — flipY 时底边=源顶行) */
	public static function cropTileBottom(ht:h2d.Tile, cutPx:Int, fl:Int):h2d.Tile {
		var tfx = (fl & 1) != 0, tfy = (fl & 2) != 0;
		var nt = tfy ? ht.sub(0, cutPx, ht.width, Std.int(ht.height) - cutPx)
			: ht.sub(0, 0, ht.width, Std.int(ht.height) - cutPx);
		if( tfx ) nt.flipX();
		if( tfy ) nt.flipY();
		// flipX/flipY 已把 dx/dy 写成 -(h−c) — 按原偏移还原 (原码 flip 后 +=height 同理归零)
		nt.dx = ht.dx;
		nt.dy = ht.dy;
		return nt;
	}

	inline function getPartBitmap(i:Int):h2d.Bitmap {
		while( i >= partPool.length ) {
			var b = new h2d.Bitmap(null, this);
			b.visible = false;
			partPool.push(b);
		}
		return partPool[i];
	}

	/** 头部/五官合成 (忠实移植 characterRenderer.ts); emit 末参 = 翻转标志位 (1=flipX, 2=flipY) */
	function renderHeadFace(f:CharGraphicFrame, emit:(h2d.Tile, Float, Float, Int)->Void) {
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

		// CASE CG: 演示库颜面 (sub_478607) — facePattern 为列 (1..), faceId 为行; 整格 32×16
		if( faceTile != null && cgFace && !isSpecialHead && activeFacePat > 0 ) {
			var rawHeadX = p0.offsetX + relOx;
			var rawHeadY = p0.offsetY + relOy;
			var headBaseX = flipped ? -rawHeadX - 32 : rawHeadX;
			var t = faceTile.sub((activeFacePat - 1) * 32, faceId * 16, 32, 16);
			if( effHeadFlipX ) {
				t.flipX();
				t.dx += t.width;
			}
			if( effHeadFlipY ) {
				t.flipY();
				t.dy += t.height;
			}
			emit(t, headBaseX, rawHeadY, (effHeadFlipX ? 1 : 0) | (effHeadFlipY ? 2 : 0));
			return;
		}
		// CASE A: 普通表情 (Face.bmp 内嵌调色板)
		if( faceTile != null && !isSpecialHead && activeFacePat > 0 && activeFacePat < FACE_WIDTHS.length ) {
			var pw = FACE_WIDTHS[activeFacePat];
			var ph = FACE_HEIGHTS[activeFacePat];
			var baseTileOffset = faceId * 16;
			var rawHeadX = p0.offsetX + relOx + (frameHeadFlipX && pw == 1 ? 8 : 0);
			var rawHeadY = p0.offsetY + relOy + (frameHeadFlipY && ph == 1 ? 8 : 0);
			// flip 时脸部包围盒同样绕锚点镜像 (viewer renderHeadOrFace 同源)
			var headBaseX = flipped ? -rawHeadX - pw * 8 : rawHeadX;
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
					if( effHeadFlipX ) {
						t.flipX();
						t.dx += t.width;
					}
					if( effHeadFlipY ) {
						t.flipY();
						t.dy += t.height;
					}
					emit(t, headBaseX + destCol * 8, headBaseY + destRow * 8, (effHeadFlipX ? 1 : 0) | (effHeadFlipY ? 2 : 0));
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
			// 受击头 flip 时包围盒同样绕锚点镜像 (viewer 同源)
			var headBaseX = flipped ? -rawHeadX - pw * 8 : rawHeadX;
			var headBaseY = rawHeadY;
			// Head.bmp = 4 条 8px 条带, 源 Y = 8×HEAD (sub_4680EF L52428): 0=经典乱发 1=头带 2=光头/短发 3=特殊受损
			var bmpRowY = (headId < 0 ? 0 : (headId > 3 ? 3 : headId)) * 8;
			for( r in 0...ph ) {
				var destRow = effHeadFlipY ? ph - 1 - r : r;
				var rowTiles = r == 0 ? [tileRowIndices[0], tileRowIndices[1]] : [tileRowIndices[2], tileRowIndices[3]];
				for( c in 0...pw ) {
					var rawTile = rowTiles[c];
					if( rawTile == 0 ) continue;
					var tileColIdx = rawTile - 1;
					var destCol = effHeadFlipX ? pw - 1 - c : c;
					// Head.bmp 单行布局: [tl tr bl br] 水平排列, 上/下半由列对区分 → 源 Y 恒为 bmpRowY
					var t = headTile.sub(tileColIdx * 8, bmpRowY, 8, 8);
					if( effHeadFlipX ) {
						t.flipX();
						t.dx += t.width;
					}
					if( effHeadFlipY ) {
						t.flipY();
						t.dy += t.height;
					}
					emit(t, headBaseX + destCol * 8, headBaseY + destRow * 8, (effHeadFlipX ? 1 : 0) | (effHeadFlipY ? 2 : 0));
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
