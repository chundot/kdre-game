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
 * 取代 TestScene 成为可玩的对战入口。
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
	var mouse:kd.core.PlayerInput;
	var input1:kd.core.PlayerInput;
	var input2:kd.core.PlayerInput;
	var cpu1:Bool;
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
		f1.x = 120;
		f2.x = 340;
		f1.y = 176;
		f2.y = 176;
		f1.facing = 1;
		f2.facing = -1;

		battle.addFighter(f1, 0);
		battle.addFighter(f2, 1);
		battle.stage = stage;

		// 七面楚歌: 追加 CPU 同队 (team 1)
		var cpuLeader = f2;
		for( i in 0...extraCpus ) {
			var ci = Std.int(Math.random() * Assets.chars.length);
			var pi = Std.int(Math.random() * 13);
			var fc = makeFighter(ci, pi, 10 + i, null);
			fc.brain = new kd.fighter.CpuBrain(fc, 2);
			fc.x = 100 + Math.random() * (stage.stageW - 200 < 100 ? 200 : stage.stageW - 200);
			fc.y = 176;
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
			// 地图就绪后设置初始站位
			f1.x = 120;
			f2.x = stage.stageW - 120;
			battle.updateCamera();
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

		// HUD (仅显示 1P 与首位 CPU)
		hud = new BattleHud(root);
		hud.addFighter(f1, 0);
		hud.addFighter(f2, 1);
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

	/** 命中反馈: 火花一闪 + 伤害数字上浮 (DamageFont 8x8 数字, Effect01 火花) */
	function spawnHitFx(t:Fighter) {
		if( t.sprite == null ) return;
		var root = new h2d.Object(root);
		root.x = t.x - stage.scrollX;
		root.y = t.y - t.z - 56;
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


		// 逻辑 60fps 定步
		logicTick++;

		// StageMap 就绪后才开打 (倒计时期间 pauseLogic=true 仅渲染)
		if( !pauseLogic && stage.mapReady() ) {
			if( !cameraInit ) {
				cameraInit = true;
				trace('MAP READY: w=' + stage.stageW + ' f1x=' + battle.fighters[0].x + ' f2x=' + battle.fighters[1].x + ' f1aid=' + battle.fighters[0].actionId + ' brain=' + (battle.fighters[1].brain != null ? 'y' : 'n'));
				battle.updateCamera();
			}
			battle.tickBattle();
			stage.tickObjs();
		}
		// 卷动每帧应用 (倒计时期间也生效)
		stage.updateScroll();
		if( logicTick % 300 == 0 ) {
			var f1 = battle.fighters[0], f2 = battle.fighters[1];
			trace('T' + logicTick + ': f1 x=' + Std.int(f1.x) + ' aid=' + f1.actionId + ' hp=' + f1.hp + ' | f2 x=' + Std.int(f2.x) + ' aid=' + f2.actionId + ' hp=' + f2.hp + ' tick=' + battle.tick);
		}

		// 渲染同步: 每帧 (渲染 60fps, 逻辑 60fps)
		for( f in battle.fighters ) {
			f.resolveFrame();
			var sp = f.sprite;
			if( sp == null ) continue;
			sp.flipped = f.facing > 0; // 帧0原生朝左: 朝右时才镜像 (viewer 同源)
			var frame = f.currentFrame();
			if( frame != null && sp.frameId != f.frameId ) sp.setFrame(frame);
			sp.x = f.x;
			sp.y = f.y - f.z;
			// 影子 (脚底)
			if( sp.shadowGfx != null ) {
				sp.shadowGfx.x = f.x;
				sp.shadowGfx.y = f.y;
				sp.shadowGfx.alpha = Math.max(0.25, 1 - f.z / 160);
			}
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

	function loadMap():Null<kd.parsers.Types.StageMapData> {
		// 地图已由 StageView 加载; 这里通过 StageView 提供
		return stage.getMap();
	}

	public function dispose() {
		if( root != null ) root.remove();
	}
}