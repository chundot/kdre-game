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

	public function new(parent:h2d.Object) {
		super(parent);
		var bmp = Assets.weaponBmp;
		weaponTile = Bmp2Tile.get("weapon", bmp, bmp.palette, 0);
		patterns = Assets.weaponTp;
	}

	public function setFrameById(id:Int, flipH:Bool) {
		if( id == curFrameId && flipH == curFlip && visible ) return;
		curFrameId = id;
		curFlip = flipH;
		if( id < 0 || id >= Assets.weaponCg.length ) { clear(); return; }
		setFrame(Assets.weaponCg[id], flipH);
	}

	public function clear() {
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
			// 武器部件镜像对: 内存 8B 部件的 +3 恒 0 (加载器 ctor 清零无回填, sub_401B7C/401ED9) —
			// 朝右 x=0 (+164==1 取到 +3), 水平镜像全由 flipX 选择子承担: 盒范围不变、列序反排 + 格内
			// 8×8 像素镜像 (sub_48FB00 L70455-70505 / sub_49C541); 与角色本体 (角色加载器真取负回填
			// +12/+14, sub_47A55C 绕锚点换盒镜像) 语义不同, 勿混用。
			var baseX = flipH ? 0 : part.offsetX;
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
					while( pi >= partPool.length ) partPool.push(new h2d.Bitmap(null, this));
					var bmp = partPool[pi++];
					var t = weaponTile.sub(srcCol * 8, srcRow * 8, 8, 8);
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
					bmp.visible = true;
				}
			}
		}
	}
}
