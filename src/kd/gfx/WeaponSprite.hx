package kd.gfx;

import kd.parsers.Types;
import kd.res.Assets;

/**
 * 场上武器绘制 (WeaponCG 帧 → WeaponTP 图案 → Weapon.bmp 8×8 切片合成)。
 * 对应 sub_490D23 (71031) 场上绘制 + sub_4788FA 被持插入。
 * 部件翻转/镜像语义与 FighterSprite.setFrame 同源 (sub_478C4C 59617-59620)。
 * 手部锚点已按 C 移植: 持有者当前 CharGraphic 帧 +11/+12(手x按朝向)/+13(手y)/+15(插层),
 * FighterSprite.syncHeldWeapon 逐帧重算 (sub_4967E4 case1 L73442-73455 同式)。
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
		if( shadowGfx == null ) {
			shadowGfx = new h2d.Bitmap(tile);
			addChildAt(shadowGfx, 0);
		} else {
			shadowGfx.tile = tile;
		}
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

	/** +71 驱动的 blit 色调 (sub_490D23 L71118-71154 → sub_49F638): 0 原色 / 1 加橙 / 3 混橙 / 4 实心橙 */
	var curFlashKind:Int = -1;
	var curFlashPhase:Int = -1;
	var flashMul = new h3d.Vector4(1, 1, 1, 1);
	var flashAdd:h3d.Vector = null;
	var flashMat:h3d.Matrix = null;
	static var flashAddSolid = new h3d.Vector(1, 125.0 / 255.0, 0); // RGB565 (31,15,0) → (255,125,0)
	static var flashAddHalf = new h3d.Vector(0.5, 62.5 / 255.0, 0);
	static var flashMatSolid:h3d.Matrix = null;

	static function solidOrangeMatrix():h3d.Matrix {
		if( flashMatSolid == null ) {
			flashMatSolid = new h3d.Matrix();
			flashMatSolid.colorSet(0xFF7D00); // (255,125,0) 实心橙剪影, 保留 alpha
		}
		return flashMatSolid;
	}

	function applyFlashTo(b:h2d.Bitmap) {
		// 必须 mutate 各 Bitmap 自带的 color Vector4: `b.color = shared` 换引用后
		// Heaps 仍按构造时那份 (1,1,1,1) 上传 → colorAdd 叠在原图上变成加白。
		b.color.set(flashMul.r, flashMul.g, flashMul.b, flashMul.a);
		b.colorAdd = flashAdd;
		b.colorMatrix = flashMat;
	}

	/**
	 * kind = 武器 +71: 0 关 / 1 シュート 4 相循环 (全局 tick>>1)%4 / 2 大炸弹实心橙。
	 * 非 colorkey 纹素: mode4 替换 (255,125,0)、mode1 加橙、mode3 (src+橙)/2。
	 */
	public function setFlash(kind:Int, battleTick:Int = 0) {
		var phase = kind == 1 ? ((battleTick >> 1) % 4) : 0;
		if( kind == curFlashKind && phase == curFlashPhase ) return;
		curFlashKind = kind;
		curFlashPhase = phase;
		var mode = 0;
		if( kind == 2 ) mode = 4;
		else if( kind == 1 ) switch( phase ) {
			case 1: mode = 4;
			case 2: mode = 1;
			case 3: mode = 3;
			default: mode = 0;
		}
		switch( mode ) {
			case 4: // 实心橙剪影 (colorSet 替换 RGB, 不走加色)
				flashMul.set(1, 1, 1, 1);
				flashAdd = null;
				flashMat = solidOrangeMatrix();
			case 1: // 源 + 橙
				flashMul.set(1, 1, 1, 1);
				flashAdd = flashAddSolid;
				flashMat = null;
			case 3: // (源+橙)/2
				flashMul.set(0.5, 0.5, 0.5, 1);
				flashAdd = flashAddHalf;
				flashMat = null;
			default:
				flashMul.set(1, 1, 1, 1);
				flashAdd = null;
				flashMat = null;
		}
		for( b in partPool ) applyFlashTo(b);
	}

	public function clear() {
		setFlash(0);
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
					applyFlashTo(bmp);
					bmp.visible = true;
				}
			}
		}
	}
}
