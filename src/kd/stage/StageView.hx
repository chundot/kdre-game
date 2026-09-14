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
	public var objSprites:Array<h2d.Bitmap> = [];
	public var objData:Null<StageObjData>;
	public var vm:Null<StageVm>;
	var objTile:h2d.Tile;
	var objTileOpaque:h2d.Tile;
	var objPatterns:Array<{ srcX:Int, srcY:Int, width:Int, height:Int, transp:Int }> = [];
	var tick = 0;
	public var battle:Null<kd.core.Battle> = null;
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
			if( objData != null ) map.etcData = objData.etcData;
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
		if( map != null && o != null ) map.etcData = o.etcData;
		if( o != null && o.bgmFileName != null ) {
			var b = o.bgmFileName;
			if( StringTools.endsWith(b.toLowerCase(), ".wav") ) b = b.substr(0, b.length - 4);
			kd.res.SoundBank.playBgm(b);
		}
		if( o != null ) {
			vm = new StageVm(o, map, function(se) {
				playObjSe(se);
			});
		}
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
			objTileOpaque = Bmp2Tile.get('obj_${p}_op', bmp, bmp.palette, -1);
			if( bmp != null ) {
				for( pat in o.patterns ) {
					var pw = pat.width < 0 ? bmp.width : pat.width;
					var ph = pat.height < 0 ? bmp.height : pat.height;
					if( pw < 1 ) pw = 1;
					if( ph < 1 ) ph = 1;
					var cols = Std.int((bmp.width - pat.srcX) / pw);
					if( cols < 1 ) cols = 1;
					var count = pat.numPatterns > 0 ? pat.numPatterns
						: cols * Std.int((bmp.height - pat.srcY) / ph);
					for( i in 0...count ) {
						objPatterns.push({
							srcX: pat.srcX + (i % cols) * pw,
							srcY: pat.srcY + Std.int(i / cols) * ph,
							width: pw,
							height: ph,
							transp: pat.transp
						});
					}
				}
			}
			for( i in 0...o.instances.length ) {
				var inst = o.instances[i];
				// 原版 2.5D: type == 2 为关卡前景机关, 挂入 charRoot 参与与角色的 Y 深度混排; 其余为背景物挂 objRoot
				var parent = (inst.type == 2 && charRoot != null) ? charRoot : objRoot;
				var b = new h2d.Bitmap(null, parent);
				b.visible = false;
				objSprites.push(b);
			}
			tickObjs(); // obj BMP 不在战斗开始资源计数内 (异步后到): seek/pause 冻结态也要立即可见
		});
	}
}

	static function playObjSe(se:String) {
		if( se == null || se == "" ) return;
		var n = StringTools.replace(se, "\\", "/");
		if( StringTools.endsWith(n.toLowerCase(), ".wav") ) n = n.substr(0, n.length - 4);
		var slash = n.lastIndexOf("/");
		if( slash >= 0 ) n = n.substr(slash + 1);
		kd.res.SoundBank.playSe(n);
	}

	function patTile(pat:{ srcX:Int, srcY:Int, width:Int, height:Int, transp:Int }):h2d.Tile {
		var src = (pat.transp < 0 && objTileOpaque != null) ? objTileOpaque : objTile;
		return src.sub(pat.srcX, pat.srcY, pat.width, pat.height);
	}

	/** 场景 + 物件动画更新 (30fps: 由外部按半频调用) */
	public function tickObjs() {
		tick++;
		if( vm != null ) {
			vm.update();
		}
		if( objRoot == null || objTile == null ) return;
		var total = objSprites.length;

		for( i in 0...objData.instances.length ) {
			if( i >= total ) break;
			var inst = objData.instances[i];
			var sp = objSprites[i];
			var animName = inst.animName;
			if( animName != null && StringTools.startsWith(animName, "*") ) animName = animName.substr(1);

			// ---- StageVm 位姿 (所有关卡; currentPat<0 为隐藏/未置帧) ----
			if( vm != null && i < vm.objects.length ) {
				var vmObj = vm.objects[i];
				var activePat = vmObj.currentPat;
				if( activePat < 0 || activePat >= objPatterns.length ) {
					sp.visible = false;
					continue;
				}
				var pat = objPatterns[activePat];
				sp.tile = patTile(pat);
				var dx = (vmObj.dx != 0) ? vmObj.dx : ((inst.extra != null && inst.extra.length > 0) ? inst.extra[0] : 0);
				var dy = (vmObj.dy != 0) ? vmObj.dy : ((inst.extra != null && inst.extra.length > 1) ? inst.extra[1] : 0);

				if( vmObj.flipX != 0 || vmObj.isFlipped ) {
					sp.scaleX = -1;
					sp.x = Math.floor(vmObj.x + dx + pat.width);
				} else {
					sp.scaleX = 1;
					sp.x = Math.floor(vmObj.x + dx);
				}
				sp.scaleY = (vmObj.flipY != 0) ? -1 : 1;
				if( sp.scaleY < 0 ) sp.y = Math.floor((inst.type == 2 && map != null)
					? map.anchorY() + vmObj.y - vmObj.z + dy + pat.height
					: vmObj.y - vmObj.z + dy + pat.height);
				else if( inst.type == 2 && map != null ) {
					sp.y = Math.floor(map.anchorY() + vmObj.y - vmObj.z + dy);
				} else {
					sp.y = Math.floor(vmObj.y - vmObj.z + dy);
				}
				sp.visible = true;
				continue;
			}

			// ---- 通用动画解析 (支持 Opcode 11 别名回退) ----
			var anim = objData.anims.get(animName);
			if( (anim == null || anim.length == 0) && objData.animAliases != null ) {
				var alias = objData.animAliases.get(animName);
				if( alias != null ) anim = objData.anims.get(alias);
			}
			if( anim == null || anim.length == 0 ) {
				sp.visible = false;
				continue;
			}

			var activePat = anim[0].patIndex;
			{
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
			if( activePat < 0 || activePat >= objPatterns.length ) {
				sp.visible = false;
				continue;
			}
			var pat = objPatterns[activePat];

			// 镜像翻转 (Opcode 12 / 右侧物件)
			var isFlipped = false;
			if( objData.animFlips != null && objData.animFlips.get(animName) == true ) isFlipped = true;
			if( animName.indexOf("RIGHT") >= 0 || animName == "LAVA_R" ) isFlipped = true;

			sp.tile = patTile(pat);
			var dx = (inst.extra != null && inst.extra.length > 0) ? inst.extra[0] : 0;
			var dy = (inst.extra != null && inst.extra.length > 1) ? inst.extra[1] : 0;

			if( isFlipped ) {
				sp.scaleX = -1;
				sp.x = Math.floor(inst.x + dx + pat.width);
			} else {
				sp.scaleX = 1;
				sp.x = Math.floor(inst.x + dx);
			}
			sp.scaleY = 1;

			if( inst.type == 2 && map != null ) {
				sp.y = Math.floor(map.anchorY() + inst.y - inst.z + dy);
			} else {
				sp.y = Math.floor(inst.y - inst.z + dy);
			}
			sp.visible = true;
		}
		for( i in total...objSprites.length ) objSprites[i].visible = false;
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