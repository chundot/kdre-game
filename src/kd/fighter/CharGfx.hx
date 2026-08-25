package kd.fighter;

import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Palette;
import kd.res.Assets;

/**
 * CharGfx — 角色渲染构建工具 (BattleScene/选人预览共用)。
 */
class CharGfx {

	/** 按 CharData 索引构建站立预览 FighterSprite (含头/五官/影子) */
	public static function preview(charId:Int, palIdx:Int, ?parent:h2d.Object):FighterSprite {
		var def = Assets.chars[charId];
		var sp = new FighterSprite(parent);
		apply(sp, def.typeId, palIdx, def.faceId, def.headId, def.skinId);
		setFrame(sp, 0);
		return sp;
	}

	/** 按流派/配色/肤色应用图集 */
	public static function apply(sp:FighterSprite, type:Int, palIdx:Int, faceId:Int, headId:Int, skinId:Int) {
		var A = Assets;
		var body = A.bodyBmps[type];
		if( body == null ) body = A.bodyBmps[0];
		var pal = A.palettes[palIdx];
		var skin = A.skinColors.get(skinId);
		if( skin != null ) pal = Palette.applySkin(pal, skin);

		sp.bodyTile = Bmp2Tile.get('body${type}_p$palIdx', body, pal, 0);
		sp.faceTile = Bmp2Tile.get('face', A.faceBmp, A.faceBmp.palette, 0);
		sp.headTile = Bmp2Tile.get('head_p$palIdx', A.headBmp, pal, 0);
		sp.patterns = A.baseTp;
		sp.faceId = faceId;
		sp.headId = headId;
	}

	public static function setFrame(sp:FighterSprite, frameId:Int) {
		var lib = sp.patterns == Assets.baseTp ? Assets.baseCg : Assets.baseCg;
		if( frameId < 0 || frameId >= lib.length ) frameId = 0;
		sp.setFrame(lib[frameId]);
	}

	/** 战斗中 Fighter 渲染绑定 */
	public static function bindFighter(f:Fighter, palIdx:Int) {
		var sp = f.sprite;
		if( sp == null ) return;
		var def = Assets.chars[f.charId];
		apply(sp, f.type, palIdx, def.faceId, def.headId, def.skinId);
	}
}