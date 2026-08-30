package kd.ui;

import kd.gfx.FighterSprite;
import kd.gfx.Bmp2Tile;
import kd.parsers.Bmp;
import kd.parsers.CharData;
import kd.parsers.Palette;
import kd.parsers.StageData;
import kd.parsers.Types;
import kd.res.Assets;
import kd.res.Kd;

/**
 * 冒烟测试场景: 加载完成后展示
 * 1. Stage 01 背景 + 地图格
 * 2. 1 号角色站立帧 (含头/五官合成, 可翻转)
 * 用于阶段 1 验收与调试; 后续替换为正式战斗场景。
 */
class TestScene {

	public var root:h2d.Object;
	var fighter:FighterSprite;
	var tickCount = 0;
	var frameSelect = 0;
	var stageTile:h2d.Tile;

	public function new(app:hxd.App) {
		root = new h2d.Object();
		var s2d = app.s2d;
		s2d.addChild(root);

		// 背景: Stage01.bmp
		Kd.load("Stage/Stage01.bmp", b -> Bmp.parse(b), bmp -> {
			stageTile = Bmp2Tile.get("stage01", bmp, bmp.palette, -1);
			trace('Stage01 bg: ${bmp.width}x${bmp.height}, palette=${bmp.palette == null ? "null" : "ok"}');
			var bg = new h2d.Bitmap(stageTile, root);
			bg.x = Std.int((320 - bmp.width) / 2);
			bg.y = 140;
		});
		Kd.load("Stage/Stage01.dat", b -> StageData.parseMap(b), map -> {
			trace('Stage01 map: v${map.version} ${map.widthInTiles}x${map.heightInTiles} 格, ${map.damageFloors.length} 伤害线');
		});
		Kd.loadText("Stage/Stage01_Obj.txt", t -> {
			var o = StageData.parseObj(t);
			trace('Stage01 Obj: ${o.patterns.length} 模式, ${o.instances.length} 实例, anims=${Lambda.count(o.anims)}');
		});

		// 角色: くにお (id 0), 格斗家, 调色板 01p
		fighter = new FighterSprite(root);
		fighter.x = 320;
		fighter.y = 300;
		buildFighter();
		showFrame(0);

		// 调试信息
		var info = new h2d.Text(hxd.res.DefaultFont.get(), root);
		info.text = "KD heaps.io remake — 阶段1 冒烟\n角色数: " + Assets.chars.length;
		info.x = 8;
		info.y = 8;

		trace('冒烟完成: 角色 ${Assets.chars.length}, 调色板 ${Assets.palettes.length}, 基础帧 ${Assets.baseCg.length}, 图案 ${Assets.baseTp.length}');
	}

	function buildFighter() {
		var body = Assets.bodyBmps[0];
		var pal = Assets.palettes[0];
		var skin = Assets.skinColors.get(0);
		if( skin != null ) pal = Palette.applySkin(pal, skin);
		fighter.bodyTile = Bmp2Tile.get("b1p1", body, pal, 0);
		// Face: 内嵌调色板
		fighter.faceTile = Bmp2Tile.get("face", Assets.faceBmp, Assets.faceBmp.palette, 0);
		fighter.headTile = Bmp2Tile.get("head", Assets.headBmp, pal, 0);
		fighter.patterns = Assets.baseTp;
		fighter.faceId = 0;
		fighter.headId = 0;
	}

	function showFrame(i:Int) {
		if( i < 0 || i >= Assets.baseCg.length ) return;
		frameSelect = i;
		fighter.setFrame(Assets.baseCg[frameSelect]);
	}

	public function tick(dt:Float) {
		tickCount++;
		if( fighter == null || fighter.patterns == null ) return;

		if( hxd.Key.isDown(hxd.Key.UP) ) {
			if( tickCount % 4 == 0 ) showFrame(frameSelect + 1);
		}
		if( hxd.Key.isDown(hxd.Key.DOWN) ) {
			if( tickCount % 4 == 0 ) showFrame(frameSelect - 1);
		}
		if( kd.core.InputEdge.pressed(hxd.Key.LEFT) ) fighter.flipped = !fighter.flipped;
		fighter.x = 320;
		fighter.y = 300;
	}
}
