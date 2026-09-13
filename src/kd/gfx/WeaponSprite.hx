package kd.gfx;

import kd.parsers.Types;
import kd.res.Assets;

/**
 * 场上武器绘制 (WeaponCG 帧 → WeaponTP 图案 → Weapon.bmp 8×8 切片合成)。
 * 对应 sub_490D23 (71031) 场上绘制 + sub_4788FA 被持插入。
 * 部件翻转/镜像语义与 FighterSprite.setFrame 同源 (sub_478C4C 59617-59620)。
 * 手部锚点精确值待细节核对 — 被持武器的定位暂由 BattleScene 按持有者近似。
 */
class WeaponSprite extends h2d.Object {
	var partPool:Array<h2d.Bitmap> = [];
	var weaponTile:h2d.Tile;
	var patterns:Array<TilePattern>;
	var curFrameId:Int = -1;
	var curFlip:Bool = false;
	var curOmit:Int = -1;
	public var drawOmit:Int = 0; // 水面浸入截断像素 (底部削去 drawOmit 像素)

	/** 影子切片 (Shadow.bmp 16×4, sub_490D23 L71100-71117 与角色同源; 需在首次 setFrame 前挂载以保持垫底) */
	public var shadowGfx:Null<h2d.Bitmap> = null;

	public function setShadow(tile:h2d.Tile) {
		if( shadowGfx == null ) shadowGfx = new h2d.Bitmap(tile, this);
		else shadowGfx.tile = tile;
		shadowGfx.x = -8;
		shadowGfx.y = 0;
	}

	public function new(parent:h2d.Object) {
		super(parent);
		var bmp = Assets.weaponBmp;
		weaponTile = Bmp2Tile.get("weapon", bmp, bmp.palette, 0);
		patterns = Assets.weaponTp;
	}

	public function setFrameById(id:Int, flipH:Bool) {
		if( id == curFrameId && flipH == curFlip && curOmit == drawOmit && visible ) return;
		curFrameId = id;
		curFlip = flipH;
		curOmit = drawOmit;
		if( id < 0 || id >= Assets.weaponCg.length ) { clear(); return; }
		setFrame(Assets.weaponCg[id], flipH);
	}

	var curFlash:Bool = false;

	public function setFlash(white:Bool) {
		if( white == curFlash ) return;
		curFlash = white;
		var add = white ? new h3d.Vector(1, 1, 1) : null;
		for( b in partPool ) b.colorAdd = add;
	}

	public function clear() {
		setFlash(false);
		for( b in partPool ) b.visible = false;
		curFrameId = -1;
	}

	public function setFrame(f:CharGraphicFrame, flipH:Bool) {
		for( b in partPool ) b.visible = false;
		var pi = 0;
		for( part in f.parts ) {
			if( part.tpIndex < 0 || part.tpIndex >= patterns.length ) continue;
			var pat = patterns[part.tpIndex];
			var pw = pat.width;
			var ph = pat.height;
			var partFlipX = part.flags1 != 0;
			var partFlipY = part.flags2 != 0;
			var effFlipX = flipH ? !partFlipX : partFlipX;
			var effFlipY = partFlipY;
			// 武器部件镜像对: 文件 6B 只落 +0/+1/+2/+4/+6/+7 (sub_401ED9), +3/+5 由装载期展开趟
			// sub_47C5F0 L61606-61608 写入: +3 = −(+2) − 8×图案宽格, +5 = −(+4) − 8×高格 (与角色
			// 手锚点 +12=−(+11) 的 sub_47A55C 展开同构)。绘制 sub_490D23 L71193 按朝向 +164 选
			// +2(左=原值) 或 +3(右=镜像盒沿) → 朝右 = 绕锚点镜像盒, 盒内列序反排 (sub_48FB00) —
			// 与角色本体 (sub_478C4C) 同式, 勿改成"盒不动仅列反"。
			var baseX = flipH ? -part.offsetX - pw * 8 : part.offsetX;
			var baseY = part.offsetY;
			for( row in 0...ph ) {
				for( col in 0...pw ) {
					var rawTile = pat.tileIndices[row * pw + col];
					if( rawTile == 0 || rawTile > 1000 ) continue;
					var tileId = rawTile - 1;
					var srcCol = tileId % 16;
					var srcRow = Std.int(tileId / 16);
					var destCol = effFlipX ? pw - 1 - col : col;
					var destRow = effFlipY ? ph - 1 - row : row;
					var tileTop = baseY + destRow * 8;
					var tileBottom = tileTop + 8;
					var cutFromBottom = (drawOmit > 0) ? Std.int(tileBottom - (-drawOmit)) : 0;
					if( cutFromBottom >= 8 ) continue;
					var drawH = (cutFromBottom > 0) ? (8 - cutFromBottom) : 8;
					while( pi >= partPool.length ) partPool.push(new h2d.Bitmap(null, this));
					var bmp = partPool[pi++];
					var t = weaponTile.sub(srcCol * 8, srcRow * 8, 8, drawH);
					if( effFlipX ) {
						t.flipX();
						t.dx += t.width;
					}
					if( effFlipY ) {
						t.flipY();
						t.dy += t.height;
					}
					bmp.tile = t;
					bmp.x = baseX + destCol * 8;
					bmp.y = baseY + destRow * 8;
					bmp.colorAdd = curFlash ? new h3d.Vector(1, 1, 1) : null;
					bmp.visible = true;
				}
			}
		}
	}
}
