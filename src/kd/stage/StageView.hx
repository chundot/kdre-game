package kd.stage;

import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Bmp;
import kd.parsers.StageData;
import kd.parsers.Types;
import kd.res.Assets;
import kd.res.Kd;

/**
 * StageView — 战斗场景视图。
 * 背景 BMP (整图滚动) + 机关物件动画 (#INIT/#PUT/#MOVE, 30fps tick,
 * ScreenY = BaseY + Y + Z) + 角色 FighterSprite 列表 + 脚底阴影。
 */
class StageView {

	public var root:h2d.Object;
	public var stageId:Int;
	public var stageW:Int = 0;
	public var stageH:Int = 176;
	public var scrollX:Float = 0;

	var bgBitmap:h2d.Bitmap;
	var objRoot:h2d.Object;
	var objSprites:Array<h2d.Bitmap> = [];
	var objData:Null<StageObjData>;
	var objTile:h2d.Tile;
	var objPatterns:Array<{ srcX:Int, srcY:Int, width:Int, height:Int }> = [];
	var tick = 0;
	public var map:Null<StageMap>;
	public var shadowTile:h2d.Tile;
	public var charRoot:h2d.Object;
	public function addCharSprite(sp:kd.gfx.FighterSprite) {
		if( charRoot == null ) {
			charRoot = new h2d.Object(root);
		}
		charRoot.addChild(sp);
	}

	public function setMap(d:StageMapData) {
		if( map == null ) map = new StageMap(d, stageW);
		else map.data = d;
	}

	public function getMap():Null<StageMapData> {
		return map == null ? null : map.data;
	}

	public function mapReady():Bool {
		return map != null && map.data != null;
	}

	/** 每格 8px 的地形参考线 (调试) */

	public function new(stageId:Int, scrollX:Float = 0) {
		this.stageId = stageId;
		this.scrollX = scrollX;
		root = new h2d.Object();
		// 176px 高舞台占据 320x240 画面的上部 0..176, 底部 176..240 为 BattleHud 状态栏
		root.y = 0;
	}

	public function load(parent:h2d.Object, onDone:Void->Void) {
		parent.addChild(root);
		var n = StringTools.lpad(Std.string(stageId), "0", 2);

		var remain = 4;
		var done = function() {
			remain--;
			if( remain <= 0 ) {
				if( onDone != null ) onDone();
			}
		};

		// 背景
		Kd.load('Stage/Stage$n.bmp', b -> Bmp.parse(b), bmp -> {
			stageW = bmp.width;
			stageH = bmp.height;
			this.map = new StageMap(null, stageW);
			var tile = Bmp2Tile.get('stage$n', bmp, bmp.palette, -1);
			bgBitmap = new h2d.Bitmap(tile, root);
			// 角色容器可能先于异步背景挂入 (BattleScene 构造即 addCharSprite),
			// 背景必须强制置于最底层, 否则盖住全部角色
			root.addChildAt(bgBitmap, 0);
			done();
		});

		// 地形碰撞
		Kd.load('Stage/Stage$n.dat', b -> StageData.parseMap(b), d -> {
			if( map == null ) map = new StageMap(d, stageW);
			else map.data = d;
			done();
		});

		// 物件
		Kd.loadText('Stage/Stage${n}_Obj.txt', t -> {
			setupObjs(t == null ? null : StageData.parseObj(t));
			done();
		});

		// 影子 (计入完成计数: 否则 onDone 先于影子到达, BattleScene 的 setShadow 永远不执行)
		Kd.load("Graphic/Shadow.bmp", b -> Bmp.parse(b), bmp -> {
			if( bmp != null ) shadowTile = Bmp2Tile.get("shadow", bmp, bmp.palette, 0);
			done();
		});
	}

	function setupObjs(o:Null<StageObjData>) {
		objData = o;
		if( o == null || o.patterns.length == 0 && o.instances.length == 0 ) return;
		// 层序: 背景(0) < 物件 < 角色 (重挂 charRoot 置顶)
		objRoot = new h2d.Object(root);
		if( charRoot != null ) root.addChild(charRoot);

	// EntryPat 帧展开需 BMP 宽高 (num=−1 → 自动 行×列, 固定数也到右缘换行; sub_49D318 L76059-76162),
	// 统一在 BMP 到达后展开 — tickObjs 以 objTile 为门, 展开同拍完成无窗口。
	// 旧实现 num=−1 只注册帧 0 → 场景2电网左柱冻在蓝弧帧、右柱帧 3..5 越界永不可见 (2026-09 勘误)
	if( o.bmpPath != null ) {
		var p = StringTools.replace(o.bmpPath, "\\", "/");
		Kd.load(p, b -> Bmp.parse(b), bmp -> {
			objTile = Bmp2Tile.get('obj_$p', bmp, bmp.palette, 0);
			if( bmp != null ) {
				for( pat in o.patterns ) {
					var cols = Std.int(bmp.width / pat.width);
					if( cols < 1 ) cols = 1;
					var count = pat.numPatterns > 0 ? pat.numPatterns
						: cols * Std.int(bmp.height / pat.height); // num=−1: 行×列自动
					for( i in 0...count ) {
						objPatterns.push({
							srcX: pat.srcX + (i % cols) * pat.width,
							srcY: pat.srcY + Std.int(i / cols) * pat.height,
							width: pat.width,
							height: pat.height
						});
					}
				}
			}
			for( i in 0...o.instances.length ) {
				var b = new h2d.Bitmap(null, objRoot);
				b.visible = false;
				objSprites.push(b);
			}
			tickObjs(); // obj BMP 不在战斗开始资源计数内 (异步后到): seek/pause 冻结态也要立即可见
		});
	}
}

	/** Stage 10 传送带 1440 ticks 变速周期 (Stage10_Obj.txt *MAIN/*ADD/*DEC) */
	public static function stage10Cycle(tTick:Int):{ tier:Int, bonus:Int, v0:Int } {
		var t = tTick % 1440;
		var tier = 0;
		if( t < 180 ) tier = 0;
		else if( t < 360 ) tier = 1;
		else if( t < 540 ) tier = 2;
		else if( t < 720 ) tier = 3;
		else if( t < 900 ) tier = 2;
		else if( t < 1080 ) tier = 1;
		else tier = 0;

		var bonus = tier * 50;
		var v0 = 16 >> tier;
		return { tier: tier, bonus: bonus, v0: v0 };
	}

	/** 场景 + 物件动画更新 (30fps: 由外部按半频调用) */
	public function tickObjs() {
		tick++;
		if( stageId == 10 && map != null ) {
			map.stage10Dynamic = true;
			var cyc = stage10Cycle(tick);
			map.stage10BonusVx = cyc.bonus;
			map.stage10BonusVy = cyc.bonus;
		}
		if( objRoot == null || objTile == null ) return;
		var total = objSprites.length;
		var used = 0;
		for( i in 0...objData.instances.length ) {
			if( i >= total ) break;
			var inst = objData.instances[i];
			var anim = objData.anims.get(inst.animName);
			if( anim == null || anim.length == 0 ) continue;
			var activePat = anim[0].patIndex;
			if( stageId == 10 && inst.animName != null && inst.animName.indexOf("BELTCOMBEYOR") >= 0 ) {
				var cyc = stage10Cycle(tick);
				var frameIdx = Std.int(tick / cyc.v0) % anim.length;
				activePat = anim[frameIdx].patIndex;
			} else {
				var totalDur = 0;
				for( f in anim ) totalDur += f.durationTicks;
				if( totalDur <= 0 ) totalDur = 1;
				var cur = tick % totalDur;
				var acc = 0;
				for( f in anim ) {
					acc += f.durationTicks;
					if( cur < acc ) { activePat = f.patIndex; break; }
				}
			}
			if( activePat < 0 || activePat >= objPatterns.length ) continue;
			var pat = objPatterns[activePat];
			var sp = objSprites[i];
			if( stageId == 12 && (inst.animName == "*BALL" || inst.animName == "*DUMMY" || (inst.x == 0 && inst.y == 0)) ) {
				sp.visible = false;
				continue;
			}
			sp.tile = objTile.sub(pat.srcX, pat.srcY, pat.width, pat.height);
			// 世界系坐标 (sub_48977D ScreenX=X-ScrollX): 滚动由 objRoot 统一施加 (updateScroll),
			// 此处再减 scrollX 即双重滚动, 物件以 2 倍滚速漂移
			sp.x = Math.floor(inst.x);
			sp.y = inst.y + inst.z;
			sp.visible = true;
			used++;
		}
		for( i in used...total ) objSprites[i].visible = false;
		objRoot.x = -Math.floor(scrollX);
	}

	/** 背景滚动 (Pixel Perfect: 应用时取整, 相机内部仍平滑插值) */
	public function updateScroll() {
		var sx = Math.floor(scrollX);
		if( bgBitmap != null ) {
			bgBitmap.x = -sx;
		}
		if( objRoot != null ) objRoot.x = -sx;
		if( charRoot != null ) charRoot.x = -sx;
	}

	public function charGfx(f:kd.fighter.Fighter):FighterSprite {
		return f.sprite;
	}
}