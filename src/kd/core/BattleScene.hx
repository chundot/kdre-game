package kd.core;

import kd.fighter.Aids;
import kd.fighter.Fighter;
import kd.gfx.Bmp2Tile;
import kd.gfx.FighterSprite;
import kd.parsers.Palette;
import kd.res.Assets;
import kd.ui.BattleHud;

/**
 * BattleScene — 战斗装配: 场景 + 双方角色 + HUD + 逻辑 tick (60Hz)。
 * 渲染投影 (sub_48977D): footLocalY = anchorY + (wy + wz)/100,
 * 影子钉在当前纵深行的真实地面高度上, 与角色腾空高度无关。
 */
class BattleScene {

	public var root:h2d.Object;
	public var battle:Battle;
	public var stage:kd.stage.StageView;
	public var hud:BattleHud;

	var stageId:Int;
	var p1CharId:Int = 0;
	var p2CharId:Int = 1;
	var p1Pal:Int = 0;
	var p2Pal:Int = 1;
	var logicTick = 0;
	var input1:kd.core.PlayerInput;
	var input2:kd.core.PlayerInput;
	var cpu2:Bool;

	var koShown = false;
	var finishTimer = 0;
	var cameraInit = false;
	public var onDone:(Int)->Void = null;
	public var pauseLogic:Bool = false;

	public var seekTicks = 0;   // ?seek=N: 载入后同步推进的 tick 数 (调试)
	public var mode:Int = 0;    // 0=对战 1=故事 2=生存 3=胜抜き 4=七面楚歌
	public var extraCpus = 0;   // 七面楚歌: 追加 CPU 数

	public function new(stageId:Int, p1:Int, p2:Int, pal1:Int, pal2:Int, cpu2:Bool = false, vision:Bool = true) {
		this.stageId = stageId;
		p1CharId = p1;
		p2CharId = p2;
		p1Pal = pal1;
		p2Pal = pal2;
		this.cpu2 = cpu2;
		root = new h2d.Object();
		battle = new Battle();
	}

	public function start(app:hxd.App) {
		app.s2d.addChild(root);

		// 输入
		input1 = new kd.core.PlayerInput(0);
		input2 = new kd.core.PlayerInput(1);

		// 场景 (先建: makeFighter 需要挂载角色精灵)
		stage = new kd.stage.StageView(stageId);

		// 角色
		var f1 = makeFighter(p1CharId, p1Pal, 0, input1);
		var f2 = makeFighter(p2CharId, p2Pal, 1, cpu2 ? input2 : input2);
		if( cpu2 ) {
			f2.brain = new kd.fighter.CpuBrain(f2, 2);
		}
		f1.facing = 1;
		f2.facing = -1;

		battle.addFighter(f1, 0);
		battle.addFighter(f2, 1);
		battle.stage = stage;
		battle.placeFighter(f1, 120);
		battle.placeFighter(f2, stage.stageW > 0 ? stage.stageW - 120 : 340);

		// 七面楚歌: 追加 CPU 同队 (team 1)
		for( i in 0...extraCpus ) {
			var ci = Std.int(Math.random() * Assets.chars.length);
			var pi = Std.int(Math.random() * 13);
			var fc = makeFighter(ci, pi, 10 + i, null);
			fc.brain = new kd.fighter.CpuBrain(fc, 2);
			fc.facing = fc.x < f1.x ? 1 : -1;
			battle.addFighter(fc, 1);
		}

		// 生存模式: KO 后车轮续战
		if( mode == 2 ) {
			battle.respawnMode = true;
		}
		stage.load(root, () -> {
			// 相机可视窗口 = 屏幕宽 320 (原版逻辑屏), 窄场景取场景宽
			battle.viewW = stage.stageW < 320 ? stage.stageW : 320;
			battle.map = stage.map;
			// 地图就绪后设置初始站位 (落到所在纵深的真实地面高度)
			battle.placeFighter(f1, 100);
			battle.placeFighter(f2, stage.stageW > 0 ? stage.stageW - 100 : 340);
			for( i in 0...extraCpus ) {
				var fc = battle.fighters[2 + i];
				battle.placeFighter(fc, Std.int(140 + (i * 35) % ((stage.stageW > 240 ? stage.stageW : 400) - 180)));
			}
			// 赋予脚底真实地面阴影
			if( stage.shadowTile != null ) {
				for( f in battle.fighters ) {
					if( f.sprite != null ) f.sprite.setShadow(stage.shadowTile);
				}
			}
			battle.updateCamera();
			hud.setFighters(battle.fighters);
			// ?seek=N: 载入后同步推进 N tick (自动化截图用)
			#if js
			if( seekTicks > 0 ) {
				pauseLogic = false;
				for( i in 0...seekTicks ) tick(1 / 60);
			}
			#end
		});

		// 战斗回调
		battle.onHit = (atk, tgt) -> spawnHitFx(tgt);
		battle.onKo = f -> {
			trace('KO: ${f.name}');
			hud.showKo(f.name);
			koShown = true;
		};
		battle.onFinish = team -> {
			trace('战斗结束: 队伍 $team 胜');
			finishTimer = 90;
		};

		// 底部 4x2 战斗 HUD (复刻原版 media_1787820764740.png)
		hud = new BattleHud(root);
		hud.setFighters(battle.fighters);
	}

	function makeFighter(charId:Int, palIdx:Int, idx:Int, input:Null<kd.core.PlayerInput>):Fighter {
		var def = Assets.chars[charId];
		var f = new Fighter();
		f.playerIdx = idx;
		f.input = input;
		f.setChar(def, charId);
		f.facing = idx == 0 ? 1 : -1;

		// 渲染
		var sp = new FighterSprite(root);
		f.sprite = sp;
		spObject(f, sp, palIdx);
		// 挂到 stage world 容器 (由 StageView 提供世界坐标空间)
		stage.addCharSprite(sp);
		return f;
	}

	// ---- 渲染细节: 根据角色流派选择图库与资源 ----
	function spObject(f:Fighter, sp:FighterSprite, palIdx:Int) {
		var A = Assets;
		var body = A.bodyBmps[f.type]; // Body01..05 (type 0..4)
		if( body == null ) body = A.bodyBmps[0];
		var pal = A.palettes[palIdx];
		var skin = A.skinColors.get(f.charId < A.chars.length ? A.chars[f.charId].skinId : 0);
		if( skin != null ) pal = Palette.applySkin(pal, skin);

		sp.bodyTile = Bmp2Tile.get('body${f.type}_p$palIdx', body, pal, 0);
		sp.faceTile = Bmp2Tile.get('face', A.faceBmp, A.faceBmp.palette, 0);
		sp.headTile = Bmp2Tile.get('head_p$palIdx', A.headBmp, pal, 0);
		sp.patterns = A.baseTp;
		sp.faceId = A.chars[f.charId].faceId;
		sp.headId = A.chars[f.charId].headId;
	}

	// ---- 打击表现: 伤害数字 (DamageFont) + 火花 (Effect01) ----
	var popups:Array<{ obj:h2d.Object, t:Int }> = [];

	/** 命中反馈: 火花一闪 + 伤害数字上浮 */
	function spawnHitFx(t:Fighter) {
		if( t.sprite == null ) return;
		if( !Config.damageDisplay ) return; // ダメージひょうじ OFF
		var sx = t.sprite.x;
		var sy = t.sprite.y;
		var root = new h2d.Object(root);
		root.x = sx;
		root.y = sy - 56;
		if( Assets.effect01 != null ) {
			var sp = new h2d.Bitmap(Assets.effect01.sub(16, 0, 16, 16), root);
			sp.x = -8;
		}
		if( Assets.damageFont != null ) {
			var n = t.lastDamage;
			if( n <= 0 ) n = 1;
			var digits = Std.string(n);
			for( i in 0...digits.length ) {
				var d = digits.charCodeAt(i) - "0".code;
				if( d < 0 || d > 9 ) continue;
				var b = new h2d.Bitmap(Assets.damageFont.sub(d * 8, 0, 8, 8), root);
				b.x = -digits.length * 4 + i * 8;
			}
		}
		popups.push({ obj: root, t: 0 });
	}

	/** 角色脚底渲染 Y (stage 局部坐标): anchorY + (wy + wz)/100 */
	function footY(f:Fighter):Float {
		var a = battle.map != null ? battle.map.anchorY() : 32;
		return a + (f.wy + f.wz) / 100.0;
	}

	public function tick(dt:Float) {
		if( stage == null ) return;

		// 打击弹出物生命周期 (40 tick: 上浮 + 淡出)
		var i = 0;
		while( i < popups.length ) {
			var p = popups[i];
			p.t++;
			p.obj.y -= 0.5;
			p.obj.alpha = p.t > 24 ? (40 - p.t) / 16 : 1;
			if( p.t >= 40 ) {
				p.obj.remove();
				popups.splice(i, 1);
			} else i++;
		}

		logicTick++;

		// 地图注入 (异步载入完成后一次性)
		if( battle.map == null && stage.mapReady() ) battle.map = stage.map;

		// 逻辑 60fps 定步
		if( !pauseLogic ) {
			if( !cameraInit && stage.mapReady() ) {
				cameraInit = true;
				battle.updateCamera();
			}
			battle.tickBattle();
			stage.tickObjs();
		}
		// 卷动每帧应用 (倒计时期间也生效)
		stage.updateScroll();

		// 渲染同步: 投影公式 sub_48977D (ScreenX=X-scroll, ScreenY=base+Y+Z)
		// 纵深遮挡: 原版 sub_44325C 按 wy 升序统一排序绘制 (wy 大 = 靠近镜头 = 后画在上)
		var sorted = battle.fighters.copy();
		sorted.sort(function(a, b) {
			if( a.wy != b.wy ) return a.wy < b.wy ? -1 : 1;
			return a.playerIdx < b.playerIdx ? -1 : 1;
		});
		for( f in sorted ) {
			f.resolveFrame();
			var sp = f.sprite;
			var wantFlip = f.facing > 0; // 帧0原生朝左: 朝右时才镜像 (viewer 同源)
			var frame = f.currentFrame();
			var pats = f.currentPatterns();
			if( frame != null && (sp.frameId != f.frameId || sp.flipped != wantFlip || sp.patterns != pats) ) {
				sp.patterns = pats; // 切库必须连切片表一起换 (specTp/misuzuTp/ddTp)
				sp.setFrame(frame, wantFlip);
			}
			// Pixel Perfect: 锚点取整, 避免 8x8 切片落在半像素上产生细线缝隙
			sp.x = Math.floor(f.wx / 100);
			sp.y = Math.floor(footY(f));
			// 影子钉在该纵深行的地面高度上 (与身体腾空无关, sub_40230C)
			if( sp.shadowGfx != null ) {
				var gy:Null<Int> = null;
				if( battle.map != null && battle.map.data != null )
					gy = battle.map.groundPx(Std.int(f.wx / 100), Std.int(f.wy / 100));
				if( gy == null || gy == kd.stage.StageMap.PIT || gy == kd.stage.StageMap.WALL ) gy = f.groundRefPx;
				sp.shadowGfx.x = Math.floor(f.wx / 100);
				sp.shadowGfx.y = Math.floor((battle.map != null ? battle.map.anchorY() : 32) + f.wy / 100.0 - gy);
				var lift = f.airborne ? Math.max(0, f.liftPx()) : 0;
				sp.shadowGfx.alpha = Math.max(0.25, 1 - lift / 160);
			}
		}
		// 绘制顺序按纵深重排 (addChild 移到顶层: wy 最小者最先画 = 最远)
		if( stage != null && stage.charRoot != null ) {
			for( f in sorted )
				if( f.sprite != null && f.sprite.parent == stage.charRoot ) stage.charRoot.addChild(f.sprite);
		}
		hud.refresh(battle.fighters, null);

		// 结束处理
		if( finishTimer > 0 ) {
			finishTimer--;
			if( finishTimer <= 0 ) {
				if( onDone != null ) onDone(battle.winnerTeam);
			}
		}
	}

	public function dispose() {
		if( root != null ) root.remove();
	}
}
