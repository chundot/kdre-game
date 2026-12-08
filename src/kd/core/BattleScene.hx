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
	var itemsRoot:h2d.Object = null;              // KO 掉落道具层 (挂 charRoot 下, 角色绘制其上)
	var itemSprites:Array<h2d.Bitmap> = [];
	var weaponSprites:Array<kd.gfx.WeaponSprite> = [];
	var fxRoot:h2d.Object = null;
	var floorFlashGfx:h2d.Graphics = null;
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
	public var onDone:(Int)->Void = null;
	public var pauseLogic:Bool = false;
	public var pauseStepRequested:Bool = false;
	/** C +2504: Start 暂停同时切换勝抜き多人得分栏，Select 仅在暂停中步进。 */
	public function setBattlePaused(value:Bool) {
		pauseLogic = value;
		if( hud != null ) hud.scoreView = value;
		kd.res.SoundBank.setBgmPaused(value);
	}
	/** ?debugbox=1: 判定框调试覆盖 (攻击框红 / 受击框绿; 与 detectAttacks 同源) */
	public var debugBox:Bool = false;
	var debugGfx:h2d.Graphics = null;
	var combineRoot:h2d.Object = null; // 合体技 QTE 时窗条 (sub_43EEE5 特效槽绘制)

	/** 故事编成的出生队列 (地图载入后按 sub_452E9A 落位) */
	var pendingSpawn:Array<{ f:Fighter, slot:Int }> = [];

	public var seekTicks = 0;   // ?seek=N: 载入后同步推进的 tick 数 (调试)
	// mode 转发内层 battle.mode — 单一数据源 (C +116 单字节): BattleState 写 battle.mode=game.mode
	// 时实际落内层; 合体门 findCombinePartner/inviteCombine/startCombineLift 与 f.battle.mode
	// 读的都是内层 — 外壳若自带字段会与内层脱钩 (生存 mode2 外壳=2 内层=0 → 合体门全失效)
	public var mode(get, set):Int; // 0=对战 1=故事 2=生存 3=胜抜き 4=七面楚歌
	function get_mode() return battle.mode;
	function set_mode(v:Int) { battle.mode = v; return v; }
	public var extraCpus = 0;   // 七面楚歌: 追加 CPU 数
	public var rosterChars:Array<Int> = [];
	public var rosterPals:Array<Int> = [];
	public var rosterTypes:Array<Int> = [];
	public var rosterTeams:Array<Int> = [];
	public var rosterPlayers:Int = 1;
	public var rosterControllers:Array<Int> = [];
	public var rosterHps:Array<Int> = [];
	public var rosterWeapons:Array<Int> = [];    // かちぬき +10 持武继承 (0=无, wtype+1)
	public var rosterDurs:Array<Int> = [];       // かちぬき +11 raw power low byte (legacy name)
	public var rosterFriendlyFire:Bool = false;
	public var rosterShowPoint:Bool = false;   // かちぬき ShowPoint → HUD +2372 %2d 指示
	public var knockout:kd.core.KnockoutData = null; // mode==3: 应援注入/得点用会话数据
	public var survivalDifficulty:Int = 0;
	public var survivalStreak:Int = 0;
	public var game:kd.core.Game = null;                 // F3/F4: 录制臂旗/回放文件源
	public var replay:kd.parsers.ReplayFile = null;      // 非 null = F4 回放编成

	public function new(stageId:Int, p1:Int, p2:Int, pal1:Int, pal2:Int, cpu2:Bool = false, vision:Bool = true) {
		this.stageId = stageId;
		p1CharId = p1;
		p2CharId = p2;
		p1Pal = pal1;
		p2Pal = pal2;
		this.cpu2 = cpu2;
		root = new h2d.Object();
		battle = new Battle();
		#if js
		debugBox = js.Browser.location.search.indexOf("debugbox") >= 0;
		#end
	}

	public function start(app:hxd.App) {
		app.s2d.addChild(root);
		#if js
		if( js.Browser.location.search.indexOf("probe") >= 0 )
			js.Syntax.code("window.__kdBattle = {0}", { scene: this, battle: battle }); // 调试: 控制台读战斗状态
		#end

		// RNG 种子 (C dword_4B9980): 回放=文件种子, 录制/普通=新种 — 战斗域 rand 全走 Rnd
		if( replay != null ) Rnd.init(replay.seed);
		else Rnd.initRandom();

		// 输入
		input1 = new kd.core.PlayerInput(0);
		input2 = new kd.core.PlayerInput(1);

		// 场景 (先建: makeFighter 需要挂载角色精灵)
		stage = new kd.stage.StageView(stageId);
		stage.battle = battle;
		battle.stage = stage;

		// 故事模式: 该场 = いちどにたたかうチームすう×2 人同屏 (原版 byte_4B9985 = 2×队伍数, sub_45C064 L47414)
		var storyMulti = mode == 1 && kd.core.StoryData.battles.length > 0;
		if( mode == 1 && replay == null ) {
			battle.weaponCountOverride = kd.core.StoryData.weaponCount;
			battle.comboMoveOverride = kd.core.StoryData.combineMove;
			battle.terrainDamageOverride = kd.core.StoryData.groundDamage;
			battle.deathTerrainModeOverride = kd.core.StoryData.instantKillGround ? 0 : 1;
		}
		var battleMulti = (mode == 0 || mode == 3 || mode == 4) && rosterChars.length > 1;
		var survivalMulti = mode == 2;
		// C 快速対戦 (mode 4) 与生存 (mode 2): 道具/同队伤害/合体技强制关 (L41661-41674/L41713)
		if( mode == 2 || mode == 4 ) {
			battle.weaponCountOverride = 0;
			battle.comboMoveOverride = false; // byte_4B99C8=0 本体强关 (非仅靠各门拦 mode)
		}
		// 勝抜き: 单场规则走 Battle overrides, 不写全局 Config (避免污染普通对战/故事模式)
		if( mode == 3 && knockout != null && replay == null ) knockout.applyBattleRules(battle);
		battle.friendlyFire = replay != null ? kd.core.Config.friendlyFire : (storyMulti ? kd.core.StoryData.friendlyFire
			: (mode == 3 ? rosterFriendlyFire : (mode != 4 && battleMulti && kd.core.Config.friendlyFire)));

		var f1:Fighter = null;
		var f2:Fighter = null;
		pendingSpawn = [];
		if( replay != null ) {
			buildReplayFighters(); // F4: 编成快照直灌, 绕过编成向导 (C sub_44508E 回放支)
		} else if( storyMulti ) {
			buildStoryFighters();
		} else if( battleMulti ) {
			buildBattleFighters();
		} else if( survivalMulti ) {
			buildSurvivalFighters();
		} else {
			// 角色
			f1 = makeFighter(p1CharId, p1Pal, 0, input1);
			f2 = makeFighter(p2CharId, p2Pal, 1, cpu2 ? input2 : input2);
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

			// 七面楚歌: 追加 CPU 同队 (team 1); C mode4 调色板 = 队伍字节+1 (39157-39160 else 支) → 02p
			for( i in 0...extraCpus ) {
				var ci = Rnd.n(Std.int(Assets.chars.length));
				var pi = 1;
				var fc = makeFighter(ci, pi, 10 + i, null);
				fc.brain = new kd.fighter.CpuBrain(fc, 2);
				fc.facing = fc.x < f1.x ? 1 : -1;
				battle.addFighter(fc, 1);
			}
		}

		// 原版 sub_41BF1D: 开局所有角色进入状态 0 (Aids.READY 待机准备态)
		if( mode == 1 && replay == null ) {
			for( i in 0...2 ) {
				var id = kd.core.StoryData.heldWeapons[i];
				if( id > 0 && i < battle.fighters.length )
					battle.equipWeapon(battle.fighters[i], id - 1, kd.core.StoryData.heldWeapons[i + 2]);
			}
		}
		for( f in battle.fighters ) {
			f.setStateHard(Aids.READY);
		}

		// F3 录像挂接 (C sub_483B1D 开档点 = 编成完成后): 头字段+编成快照+RLE 流
		if( game != null && game.recordArmed && replay == null ) {
			var rp = captureReplayHeader();
			game.beginRecording(rp);
			battle.recorder = game.recorder;
			// recProvOf[槽位] = provider 号 (providerMap 的逆映射)
			battle.recProvOf = [];
			for( s in 0...battle.fighters.length ) battle.recProvOf.push(rp.providerMap.indexOf(s));
		}

		if( survivalMulti ) {
			battle.survivalMode = true;
			battle.survivalDifficulty = survivalDifficulty;
			battle.onSurvivalWin = streak -> {
				survivalStreak = streak;
				var heal = Std.int(streak / 10);
				var player = battle.fighters[0];
				player.hp = Std.int(Math.min(255, player.hp + heal));
				refreshSurvivalCpuScale();
			};
			battle.onSurvivalRespawn = f -> rerollSurvivalCpu(f);
		}
		stage.load(root, () -> {
			// 相机可视窗口 = 屏幕宽 320 (原版逻辑屏), 窄场景取场景宽
			battle.viewW = stage.stageW < 320 ? stage.stageW : 320;
			battle.map = stage.map;
			battle.stage = stage;
			battle.initWeapons(); // 布武器 (sub_4647F2/4654DA: UseWeaponNum 槽, 随机类型/威力/格子, fall=1 直接躺地)
			// 镜头初值居中 (sub_488CCB L67274: scroll = 场宽/2−160); 原版先定镜头再出生,
			// 角色按屏幕锚点相对镜头落位 (sub_452E9A 锚点 → sub_48655E screen→world)
			battle.initCamera();
			// 地图就绪后设置初始站位 (落到所在纵深的真实地面高度)
			if( storyMulti || battleMulti || survivalMulti || replay != null ) {
				for( ps in pendingSpawn ) {
					var pos = storySpawnPos(ps.slot, battle.fighters.length);
					battle.placeFighterRow(ps.f, pos.x + battle.cameraX, pos.row);
					ps.f.facing = pos.facing;
				}
			} else {
				battle.placeFighter(f1, 100);
				battle.placeFighter(f2, stage.stageW > 0 ? stage.stageW - 100 : 340);
				for( i in 0...extraCpus ) {
					var fc = battle.fighters[2 + i];
					battle.placeFighter(fc, Std.int(140 + (i * 35) % ((stage.stageW > 240 ? stage.stageW : 400) - 180)));
				}
			}
			// 赋予脚底真实地面阴影
			if( stage.shadowTile != null ) {
				for( f in battle.fighters ) {
					if( f.sprite != null ) f.sprite.setShadow(stage.shadowTile);
				}
			}
			#if js
			// HUD 调试: &boss=1|2 强制 bossType (美铃/双截龙专用脸), &ki=N 强制气条值
			var q = js.Browser.location.search;
			var mb = ~/[?&]boss=([0-9]+)/;
			if( mb.match(q) && battle.fighters.length > 0 ) {
				battle.fighters[0].bossType = Std.parseInt(mb.matched(1));
				battle.fighters[0].applyBossBonus();
			}
			var mk = ~/[?&]ki=([0-9]+)/;
			if( mk.match(q) && battle.fighters.length > 0 ) battle.fighters[0].kiValue = Std.parseInt(mk.matched(1));
			var mst = ~/[?&]stock=([0-9]+)/;
			// HP word 模型: 库存 = word/256 → 注入 hp = N*256+200 (当前血 200)
			if( mst.match(q) && battle.fighters.length > 0 ) battle.fighters[0].hp = Std.parseInt(mst.matched(1)) * 256 + 200;
			var mt = ~/[?&]taunt=([0-9]+)/;
			if( mt.match(q) && battle.fighters.length > 0 ) battle.fighters[0].taunt(Std.parseInt(mt.matched(1)));
			// ?dbg=1: 暴露逐 tick 驱动手柄 (window.kdbg = {scene, battle}) — 实机验证/自动化用
			if( js.Browser.location.search.indexOf("dbg=1") >= 0 )
				Reflect.setField(js.Browser.window, "kdbg", { scene: this, battle: battle });
			#end
			hud.survivalMode = battle.survivalMode; // C mode==3: System01_S 底 + 仅槽 0 (sub_443E80 L38403)
			hud.setFighters(battle.fighters);
			// ?seek=N: 载入后同步推进 N tick (自动化截图用); &pause=1: seek 后冻结逻辑 (瞬态 HUD 验证)
			#if js
			if( js.Browser.location.search.indexOf("pause=1") >= 0 ) setBattlePaused(true);
			if( seekTicks > 0 ) {
				pauseLogic = false;
				for( i in 0...seekTicks ) tick(1 / 60, false); // 批量推进不吃 GameSpeed 节流
				if( js.Browser.location.search.indexOf("pause=1") >= 0 ) setBattlePaused(true);
			}
			#end
		});

		// 战斗回调
		// 伤害数字挂 onHurt = Fighter 侧每次实扣血恰好一次 (hurtFull/防御削血/scriptDamage/地形);
		// 旧接线挂的 onHit 回调无任何触发点 → 实战永不弹出, 且 applyHit 尾部代发曾致双触发
		// (2026-09 E2E 勘误)
		battle.onHurt = tgt -> spawnHitFx(tgt);
		battle.onKo = f -> {
			trace('KO: ${f.name}');
			koShown = true;
			// 原版 KO 无横幅: HUD 行保留 (L38407 = 槽位存在检查), AID80 换无五官头像 + 名次代替血条
		};
		if( mode == 1 ) battle.onFall = f -> { if( f.team == 0 ) kd.core.StoryData.pitCount++; };
		battle.onFinish = team -> {
			trace('战斗结束: 队伍 $team 胜');
			if( onDone != null ) onDone(team);
		};

		// 底部 4x2 战斗 HUD (复刻原版 media_1787820764740.png)
		hud = new BattleHud(root);
		if( mode == 3 ) { hud.knockoutMode = true; hud.showPoint = rosterShowPoint; }
		hud.setFighters(battle.fighters);
	}

	/** バトル向导生成的 2..8 人编成。玩家槽在前，其余槽接 CPU。 */
	function buildBattleFighters() {
		for( s in 0...rosterChars.length ) {
			var controller = s < rosterControllers.length ? rosterControllers[s]
				: ((mode == 0 || mode == 4) && s < rosterPlayers ? s : -1);
			var isHuman = controller >= 0 && controller < kd.core.Config.keyBindings.length;
			var input = isHuman ? new kd.core.PlayerInput(controller) : null;
			var charId = rosterChars[s] % Assets.chars.length;
			// 调色板索引 = +193 队伍桶序号 (0 基): Assets.palettes[0]=01pPalette.bin (C 侧 +194=+193+1
			// 是 1 基文件号, 20337 直接拼 NNpPalette.bin — 2026-09 勘误: 旧代码把文件号当索引用 → 玩家队错穿 02p);
			// 対戦 (C mode1) 队伏字节 = 0 基桶 (39156); 快速対戦/生存 (C mode2/3) = nn>=人类数 ? 人类数 : 0 (38957-38962)。
			// Skin 列只作 +498 SkinColor 覆盖键 (spObject 内 applySkin), 与底色调色板文件无关
			// C +116==4 勝抜き: +2612[槽] = 队记录 +238 色字节 (kk_team.txt 色列/编成屏选色, L39134-39136)
			// → +194 = +2612+1 → 调色板文件 (L39153-39156) — 复刻经 rosterPals[s] = m.palette = team.palette 传入。
			// L38957-38962 人类0/CPU 桶是 mode 2/3 快速対战/生存，不是かちぬき。
			var pal = mode == 4 ? (isHuman ? 0 : rosterPlayers)
				: (mode == 3 && s < rosterPals.length ? rosterPals[s]
				: (s < rosterTeams.length ? rosterTeams[s] : s));
			var f = makeFighter(charId, pal, s, input);
			if( isHuman ) f.playerIdx = controller;
			if( s < rosterTypes.length ) applyFightType(f, rosterTypes[s], pal);
			var girlHp = 0;
			if( mode == 3 && knockout != null ) {
				// C L38965-39017: mode==4 (かちぬき) sub_41D84A 之后按队桶应援 girl 注入
				var tIdx = s < rosterTeams.length ? rosterTeams[s] : s;
				girlHp = applyCheerGirl(f, tIdx);
			}
			if( mode == 3 && s < rosterHps.length )
				f.hp = Std.int(Math.min(f.maxHp, Math.max(0, rosterHps[s] + girlHp)));
			// C +10/+11: weapon type+1 and raw power byte (no scaling).
			if( mode == 3 && s < rosterWeapons.length && rosterWeapons[s] > 0 )
				battle.equipWeapon(f, rosterWeapons[s] - 1,
					s < rosterDurs.length ? rosterDurs[s] : 0);
			if( !isHuman ) {
				f.playerIdx = -1;
				f.brain = new kd.fighter.CpuBrain(f, survivalDifficulty + 1);
			}
			var team = s < rosterTeams.length ? rosterTeams[s] : s;
			battle.addFighter(f, team);
			pendingSpawn.push({ f: f, slot: s });
		}
		battle.stage = stage;
	}

	/**
	 * F4 回放编成 (C sub_44508E 回放支): 编成快照直灌, 绕过全部选人/组队向导。
	 * 快照字段 = sub_422C3A 读侧 50B; provider 槽位接 ReplayInput, 其余槽 CPU 重算。
	 */
	function buildReplayFighters() {
		var rp = replay;
		var A = Assets;
		for( s in 0...rp.slotCount ) {
			var snap = s < rp.fighters.length ? rp.fighters[s] : new kd.parsers.ReplayFile.ReplayFighter();
			// 脸/头/特技表 = CharData 权威数据 (快照不携带); charId 越界钳 0 (C 读侧同门)
			var cid = snap.charId >= 0 && snap.charId < A.chars.length ? snap.charId : 0;
			var base = A.chars.length > 0 ? A.chars[cid] : null;
			var st = snap.stats;
			inline function st_(i:Int):Int return i < st.length ? st[i] : 0;
			// stats 盘序 (sub_4231E6): [0]+496等级 [1]+500最大HP [2]+214当前HP
			//   [3..7]拳/踢/投/武器/武投 [8]敏 [9]跳 [10]りばーす(+518) [11]ぼうぎょ(+512)
			var def:kd.parsers.Types.CharacterDef = {
				name: snap.name,
				faceId: base != null ? base.faceId : 0,
				headId: snap.headGrp,           // 快照 +192 = CharData rec+18 (对战=headId)
				skinId: snap.skinId,
				typeId: snap.type,
				hp: st_(1) > 0 ? st_(1) : st_(2),
				punch: st_(3), kick: st_(4), thw: st_(5), weapon: st_(6), wt: st_(7),
				agl: st_(8), jmp: st_(9), rev: st_(10), def: st_(11),
				specials: snap.specials.copy()  // 快照自带 +520..522 (CharData 列15..17)
			};
			var f = new Fighter();
			f.setChar(def, cid, false); // 快照数值已定稿, 不重复流派补正
			f.level = st_(0);           // +496 真等级 (快照 +192 是 headGrp 非等级)
			f.bossType = snap.bossType;
			f.team = snap.team;
			var hpv = st_(2) > 0 ? st_(2) : 0;
			if( hpv > 0 ) f.hp = Std.int(Math.min(f.maxHp, hpv)); // +214 当前HP (v<=2 缺省→满血)
			var pi = rp.providerMap.indexOf(s);
			if( pi >= 0 && pi < rp.providers.length ) {
				f.playerIdx = pi;
				f.input = new kd.core.PlayerInput.ReplayInput(pi, rp.providers[pi]);
			} else {
				f.playerIdx = -1;
				var cpuDiff = (rp.mode == 0 || rp.mode == 3) ? rp.difficulty + 1 : 2;
			f.brain = new kd.fighter.CpuBrain(f, cpuDiff);
			}
			var sp = new FighterSprite(root);
			f.sprite = sp;
			spObject(f, sp, snap.palette);
			stage.addCharSprite(sp);
			battle.addFighter(f, snap.team);
			pendingSpawn.push({ f: f, slot: s });
			// 槽位初始武器 (byte_4B999B/A3, wtype+1 编码)
			if( s < rp.slotWeapons.length && rp.slotWeapons[s] > 0 )
				battle.equipWeapon(f, rp.slotWeapons[s] - 1,
					s < rp.slotWeaponParams.length ? rp.slotWeaponParams[s] : 0);
		}
		for( p in rp.providers ) p.prefetch(); // sub_484F5F 首条目预载
		battle.stage = stage;
	}

	/** F3 录制头+编成快照捕获 (C sub_483B1D 写侧字段序; byte_4B9988 = 人类槽位表) */
	function captureReplayHeader():kd.parsers.ReplayFile {
		var rp = new kd.parsers.ReplayFile();
		rp.seed = Rnd.seed;
		rp.slotCount = battle.fighters.length;
		var maxTeam = 0;
		for( f in battle.fighters ) if( f.team > maxTeam ) maxTeam = f.team;
		rp.teamCount = maxTeam + 1;
		for( s in 0...battle.fighters.length ) {
			var f = battle.fighters[s];
			if( f.playerIdx >= 0 && f.brain == null && f.input != null
				&& !Std.isOfType(f.input, kd.core.PlayerInput.ReplayInput) )
				rp.providerMap.push(s);
		}
		rp.mode = kd.core.Game.MODE_TO_C[mode];
		rp.setup = mode == 1 ? kd.core.StoryData.finalSetup : 0;
		rp.difficulty = mode == 2 ? survivalDifficulty : (mode == 1 ? kd.core.StoryData.difficulty : 0);
		rp.stage = stageId;
		rp.weaponCount = battle.weaponCount;
		rp.weaponProbs = kd.core.Config.weaponPoints.copy();
		rp.flags = [
			battle.comboMove ? 1 : 0,
			kd.core.Config.hitStop ? 1 : 0,
			kd.core.Config.attackButtonGuard ? 1 : 0,
			battle.itemSpawn ? 1 : 0,
			battle.friendlyFire ? 1 : 0,
			kd.core.Config.sameChar ? 1 : 0
		];
		// 队色表 (C sub_485160 +2612): 勝抜き=rosterPals, 其余模式=队首成员调色板桶
		for( t in 0...8 ) {
			var pal = t;
			if( mode == 3 && t < rosterPals.length ) pal = rosterPals[t];
			else {
				for( f in battle.fighters ) if( f.team == t ) { pal = f.palette; break; }
			}
			rp.teamPals[t] = pal;
		}
		// Snapshot actual starting equipment, including story and knockout inheritance.
		for( s in 0...8 ) {
			var w = s < battle.fighters.length ? battle.fighters[s].heldWeapon : null;
			rp.slotWeapons[s] = w == null ? 0 : w.wtype + 1;
			rp.slotWeaponParams[s] = w == null ? 0 : w.power & 0xFF;
		}
		for( f in battle.fighters ) {
			var sf = new kd.parsers.ReplayFile.ReplayFighter();
			sf.name = f.name;
			sf.charId = f.charId;
			sf.headGrp = f.headId;         // +192 (对战路径 = CharData rec+18 headId)
			sf.skinId = f.skinId;
			sf.type = f.type;
			// C 写序 (sub_4231E6): +496等级 +500最大HP +214当前HP +502..510攻防五连 +514敏 +516跳 +518りばーす +512ぼうぎょ
			sf.stats = [f.level, f.maxHp, f.hp, f.punch, f.kick, f.thw, f.weapon, f.wt,
				f.agl, f.jmp, f.rev, f.defense];
			sf.specials = [f.specials.length > 0 ? f.specials[0] : 0,
				f.specials.length > 1 ? f.specials[1] : 0,
				f.specials.length > 2 ? f.specials[2] : 0];
			sf.team = f.team;
			sf.palette = f.palette;
			sf.charId2 = f.charId;         // +186 charId 复本
			sf.bossType = f.bossType;
			sf.profile = f.hasProfile ? 1 : 0; // +168 故事档案来源标记
			rp.fighters.push(sf);
		}
		return rp;
	}

	/** C sub_43EE02 链 (L38969-39017): 队桶应援 girl → 十项状态加算 (特技2含上轮名次修正) + SP_MOVE 授技。
	 *  idx: 0=maxHp(sub_41EBBC), 1..9 = punch/kick/thw/weapon/wt/agl/jmp/rev/defense
	 *  (setter 钳制 [1,65535], L21238-21263)。返回 HP 修正量供候补残血叠加。 */
	function applyCheerGirl(f:Fighter, tIdx:Int):Int {
		var g = knockout != null ? knockout.girlDef(tIdx) : null;
		if( g == null ) return 0;
		var hp = knockout.girlStatus(tIdx, 0);
		f.maxHp = Std.int(Math.max(1, Math.min(0xFFFF, f.maxHp + hp)));
		var s = knockout.girlStatus;
		f.punch   = clampStat(f.punch   + s(tIdx, 1));
		f.kick    = clampStat(f.kick    + s(tIdx, 2));
		f.thw     = clampStat(f.thw     + s(tIdx, 3));
		f.weapon  = clampStat(f.weapon  + s(tIdx, 4));
		f.wt      = clampStat(f.wt      + s(tIdx, 5));
		f.agl     = clampStat(f.agl     + s(tIdx, 6));
		f.jmp     = clampStat(f.jmp     + s(tIdx, 7));
		f.rev     = clampStat(f.rev     + s(tIdx, 8));
		f.defense = clampStat(f.defense + s(tIdx, 9));
		// SP_MOVE 授技 (sub_475090 读 +28..30 → +520..522 空槽; 已有同技跳过, 满 3 停)
		for( m in g.spMoves ) {
			if( f.specials.length >= 3 ) break;
			if( m > 0 && f.specials.indexOf(m) < 0 ) f.specials.push(m);
		}
		return hp;
	}

	static inline function clampStat(v:Int):Int return v < 1 ? 1 : (v > 0xFFFF ? 0xFFFF : v);

	function applyFightType(f:Fighter, type:Int, pal:Int) {
		f.type = type % 5;
		switch( f.type ) {
			case 0: f.punch += 5; f.kick += 5; f.thw += 5;
			case 1: f.punch += 15;
			case 2: f.kick += 15;
			case 3: f.thw += 15;
			default:
		}
		spObject(f, f.sprite, pal);
	}

	/** サバイバル开局固定 8 槽：玩家槽0，对 CPU 槽1..7。 */
	function buildSurvivalFighters() {
		var playerChar = rosterChars.length > 0 ? rosterChars[0] : p1CharId;
		// 生存 (C mode3) 调色板: 玩家 01p (nn=0<人类数), CPU 02p (nn>=1 → +193=人类数, 38959-38962)
		var p1Pal = 0;
		var f1 = makeFighter(playerChar % Assets.chars.length, p1Pal, 0, input1);
		if( rosterTypes.length > 0 ) applyFightType(f1, rosterTypes[0], p1Pal);
		battle.addFighter(f1, 0);
		pendingSpawn.push({ f: f1, slot: 0 });
		for( s in 1...8 ) {
			var charId = randomSurvivalChar(null);
			var pal = 1; // 生存 CPU = 02p (C 38959-38962: +193=人类数)
			var f = makeFighter(charId, pal, s, null);
			f.playerIdx = -1;
			f.brain = new kd.fighter.CpuBrain(f, survivalDifficulty + 1);
			applySurvivalScale(f, true);
			battle.addFighter(f, 1);
			pendingSpawn.push({ f: f, slot: s });
		}
		battle.stage = stage;
	}

	function survivalMultiplier():Int {
		var d = survivalDifficulty;
		if( d < 0 ) d = 0;
		if( d > 4 ) d = 4;
		var coeff = [5, 8, 10, 12, 15][d];
		return coeff * Std.int((survivalStreak + 10) / 10);
	}

	static inline function scaledStat(base:Int, multiplier:Int, divisor:Int):Int {
		var value = Std.int(base * multiplier / divisor);
		return value < 1 ? 1 : (value > 255 ? 255 : value);
	}

	function applySurvivalScale(f:Fighter, restoreHp:Bool) {
		var def = Assets.chars[f.charId];
		var m = survivalMultiplier();
		// sub_41D61F (L20733): 最大 HP 按 +11400/200 缩放;
		// 攻防 6 项 (+502/504/506/508/510/512) 按 +11400/100 同倍缩放 (钳 1..255, 故事模式不参与);
		// +514 敏 sub_41CA5F/+516 跳 sub_41D067/+518 反 无生存倍率 (getter 内无 mode==3 支) — 不缩
		f.maxHp = scaledStat(def.hp, m, 200);
		if( restoreHp ) f.hp = f.maxHp;
		f.punch = scaledStat(def.punch, m, 100);
		f.kick = scaledStat(def.kick, m, 100);
		f.thw = scaledStat(def.thw, m, 100);
		f.weapon = scaledStat(def.weapon, m, 100);
		f.wt = scaledStat(def.wt, m, 100);
		f.defense = scaledStat(def.def, m, 100);
	}

	function refreshSurvivalCpuScale() {
		for( f in battle.fighters ) if( f.team == 1 ) applySurvivalScale(f, false);
	}

	function randomSurvivalChar(exclude:Fighter):Int {
		var fallback = Rnd.n(Std.int(Assets.chars.length));
		if( kd.core.Config.sameChar ) return fallback;
		for( _ in 0...(Assets.chars.length * 2) ) {
			var candidate = Rnd.n(Std.int(Assets.chars.length));
			var used = false;
			for( f in battle.fighters )
				if( f != exclude && !f.gone() && f.charId == candidate ) used = true;
			if( !used ) return candidate;
		}
		return fallback;
	}

	function rerollSurvivalCpu(f:Fighter) {
		var slot = battle.fighters.indexOf(f);
		var charId = randomSurvivalChar(f);
		f.setChar(Assets.chars[charId], charId);
		f.playerIdx = -1;
		applySurvivalScale(f, true);
		if( f.brain != null ) f.brain.resetForNewChar();
		// +177/+176 由 revive() 的 1 入场待机态接管 (L20763-20768): 120 tick 不可行动且闪烁, 出口同灭
		spObject(f, f.sprite, 1); // 生存 CPU = 02p (C 38959-38962: +193=人类数); SkinColor 覆盖键仍随 Skin 列
	}

	function makeFighter(charId:Int, palIdx:Int, idx:Int, input:Null<kd.core.PlayerInput>):Fighter {
		var def = Assets.chars[charId];
		var f = new Fighter();
		f.playerIdx = idx;
		f.input = input;
		// 故事模式自创角色: profile 数值直灌 (原版 sub_41D84A 经 +168 从 +11816 profile 装配; 不做流派补正)
		if( mode == 1 && idx == 0 && kd.core.StoryData.playerDef != null ) {
			f.setChar(kd.core.StoryData.playerDef, charId, false);
			f.hasProfile = true;   // C +168
		} else {
			f.setChar(def, charId);
		}
		f.facing = idx == 0 ? 1 : -1;

		// 渲染
		var sp = new FighterSprite(root);
		f.sprite = sp;
		spObject(f, sp, palIdx);
		// 挂到 stage world 容器 (由 StageView 提供世界坐标空间)
		stage.addCharSprite(sp);
		return f;
	}

	/**
	 * 故事编成 (原版 sub_44508E L38897-39050): 每队恒 2 人, 队伍号 = 场内槽位;
	 * 槽 < 玩家数(byte_4B9986) 为人类: 1P 模式槽 0=玩家、槽 1=CPU 同伴; 2P 模式槽 1 由 P2 操作;
	 * 玩家队用 profile 数值 (sub_41D84A 档案直灌), CPU 队 = 档案值 + 章节等级成长。
	 */
	function buildStoryFighters() {
		var S = kd.core.StoryData;
		if( S.finalSetup > 0 ) {
			buildFinalStoryFighters();
			return;
		}
		var bl = S.battles[S.battleIdx];
		for( s in 0...bl.length ) {
			var teamIdx = bl[s];
			for( m in 0...2 ) {
				var slot = s * 2 + m;
				var f = new Fighter();
				var def:kd.parsers.Types.CharacterDef;
				var cid:Int;
				if( teamIdx == 0 ) {
					var p = S.profiles[m];
					// profile 已保存永久成长后的实值；原版直灌，不再按 LV 二次放大。
					def = p.toDef();
					cid = p.baseCharId > 0 ? p.baseCharId - 1 : 0;
					f.hasProfile = true;   // C +168
				} else {
					cid = S.teams[teamIdx][m];
					def = S.cpuDef(cid);
				}
				f.setChar(def, cid);
				if( s == 0 && m == 0 ) {
					f.playerIdx = 0;
					f.input = input1;
				} else if( s == 0 && m == 1 && S.editMode == 2 ) {
					f.playerIdx = 1;
					f.input = input2;
				} else {
					f.playerIdx = -1;
					f.brain = new kd.fighter.CpuBrain(f, S.difficulty + 1);
				}
				f.team = s;
				var sp = new FighterSprite(root);
				f.sprite = sp;
				// 故事模式调色板索引 = 队伍桶序号 (0 基, 2026-09 勘误: C 侧 +194=+193+1 是 1 基文件号,
				// +193 = sub_4575B4 队伍桶序号由 38919 写入; Assets.palettes[0]=01p → 玩家队 01p 白,
				// 三支敌队 02p/03p/04p — 旧代码把文件号当索引 s+1 → 玩家队错穿 02p 棕色)。
				// Skin 列只决定 +498 SkinColor 覆盖键 (spObject 内 applySkin), 与底色调色板文件无关
				spObject(f, sp, s);
				stage.addCharSprite(sp);
				battle.addFighter(f, s);
				pendingSpawn.push({ f: f, slot: slot });
			}
		}
		battle.stage = stage;
	}

	/** 最终章 setup1..4：玩家固定两人，敌方为 1/2/4 人且统一属于队伍 1。 */
	function buildFinalStoryFighters() {
		var S = kd.core.StoryData;
		for( m in 0...2 ) {
			var p = S.profiles[m];
			var cid = p.baseCharId > 0 ? p.baseCharId - 1 : 0;
			var f = new Fighter();
			f.setChar(p.toDef(), cid);
			f.hasProfile = true;   // C +168
			if( m == 0 ) { f.playerIdx = 0; f.input = input1; }
			else if( S.editMode == 2 ) { f.playerIdx = 1; f.input = input2; }
			else { f.playerIdx = -1; f.brain = new kd.fighter.CpuBrain(f, S.difficulty + 1); }
			f.team = 0;
			var sp = new FighterSprite(root);
			f.sprite = sp;
			spObject(f, sp, 0); // 最终战玩家队 = 队伍桶 0 → 01p (C 38919/20331)
			stage.addCharSprite(sp);
			battle.addFighter(f, 0);
			pendingSpawn.push({ f: f, slot: m });
		}
		for( e in 0...S.finalCharIds.length ) {
			var cid = S.finalCharIds[e];
			var def = S.cpuDef(cid);
			if( e < S.finalTypes.length ) def.typeId = S.finalTypes[e];
			var f = new Fighter();
			f.setChar(def, cid);
			var cBoss = e < S.finalBossTypes.length ? S.finalBossTypes[e] : 0;
			f.bossType = S.finalDisplayBossType(cBoss);
			f.applyBossBonus(); // BT3/4 → P/K/T+20, 防+10 (sub_41D84A 20922-20928)
			f.playerIdx = -1;
			f.brain = new kd.fighter.CpuBrain(f, S.difficulty + 1);
			f.team = 1;
			var sp = new FighterSprite(root);
			f.sprite = sp;
			spObject(f, sp, 1); // 最终战敌人统一队伍 1 → 02p (C 38919/20331)
			stage.addCharSprite(sp);
			battle.addFighter(f, 1);
			pendingSpawn.push({ f: f, slot: 2 + e });
		}
		battle.stage = stage;
	}

	/**
	 * 出生点 (sub_452E9A L43776-43882): 同队相邻 (2i/2i+1), 偶槽/奇槽各占一个纵深行,
	 * 偶槽 x=160×(i/2)+80 等, 前半槽面向右、后半槽面向左。
	 */
	static function storySpawnPos(slot:Int, n:Int):{ x:Int, row:Int, facing:Int } {
		if( n <= 2 ) return { x: slot == 0 ? 80 : 240, row: 0, facing: slot == 0 ? 1 : -1 };
		var even = slot % 2 == 0;
		var i2 = Std.int(slot / 2);
		var x = n <= 4 ? (even ? 160 * i2 + 80 : 128 * i2 + 96)
			: n <= 6 ? (even ? 112 * i2 + 48 : 96 * i2 + 64)
			: (even ? 80 * i2 + 32 : 72 * i2 + 44);
		// 朝向分割 (L43810-43881): 2/3-4 人 slot<2, 5-6 人 slot<3 (i≤2), 7-8 人 slot<4
		return { x: x, row: even ? 1 : 2, facing: slot < (n <= 4 ? 2 : (n <= 6 ? 3 : 4)) ? 1 : -1 };
	}

	// ---- 渲染细节: 根据角色流派选择图库与资源 ----
	function spObject(f:Fighter, sp:FighterSprite, palIdx:Int) {
		var A = Assets;
		f.palette = palIdx; // +194 快照源
		if( f.bossType > 0 ) {
			var bossBody = f.bossType == 1 ? A.misuzuBmp : A.ddBmp;
			if( bossBody != null ) sp.bodyTile = Bmp2Tile.get(f.bossType == 1 ? "boss_misuzu" : "boss_dd", bossBody, bossBody.palette, 0);
			sp.faceTile = null;
			sp.headTile = null;
			sp.patterns = f.bossType == 1 ? A.misuzuTp : A.ddTp;
			sp.faceId = 0;
			sp.headId = 0;
			return;
		}
		var body = A.bodyBmps[f.type]; // Body01..05 (type 0..4)
		if( body == null ) body = A.bodyBmps[0];
		var pal = A.palettes[palIdx];
		var skin = A.skinColors.get(f.charId < A.chars.length ? A.chars[f.charId].skinId : 0);
		if( skin != null ) pal = Palette.applySkin(pal, skin);

		sp.bodyTile = Bmp2Tile.get('body${f.type}_p$palIdx', body, pal, 0);
		sp.faceTile = Bmp2Tile.get('face', A.faceBmp, A.faceBmp.palette, 0);
		sp.headTile = Bmp2Tile.get('head_p$palIdx', A.headBmp, pal, 0);
		sp.patterns = A.baseTp;
		sp.faceId = f.faceId;   // 自创角色带 profile 脸 (sub_459E91 脸条同源)
		sp.headId = f.headId;
	}

	// ---- 打击表现: 伤害数字 (DamageFont) + 火花 (Effect01) ----
	// 弹出物每帧锚定被击者 (C 结构 +12=角色指针, sub_43F1F8 绘制时取当前投影坐标)
	var popups:Array<{ obj:h2d.Object, t:Int, f:Fighter, cells:Int }> = [];

	// ---- 手动快进 (sub_448929 L41063-41116): 全人类角色 AID==80 时解锁 (回放门 dword_4B9974 复刻无);
	// 步长 +2488 init=100 钳 [10,900], <100 ±10 / ≥100 ±100; 每帧 +2492+=步长, 每 ≥100 跑 1 逻辑 tick (L40294-40303)
	public var speedStep:Int = 100;
	var speedAccum:Int = 0;
	var speedRepL:Int = 0;
	var speedRepR:Int = 0;
	var speedOverlay:h2d.Object = null;
	public static var globalFrame:Int = 0;

	/** 拾取消息号 → Effect01 文字格行表 (sub_41E5C9 v11 映射 L21059-21189; 格 15..27 = 32×8 文字条, 2026-09 逐像素破译) */
	public static final PICKUP_FX_ROWS:Array<Array<Array<Int>>> = [
		[], // 0 无 (复活 21)
		[], // 1 命中闪光 (非拾取)
		[[20, 15]],           // 2 DEF Up!!
		[[21, 15]],           // 3 AGL Up!!
		[[21, 16], [18, 15]], // 4 AGL Down!! / KICK Up!!
		[[18, 15]],           // 5 KICK Up!!
		[[17, 15]],           // 6 PUNCH Up!!
		[[19, 15]],           // 7 THROW Up!!
		[[22, 15]],           // 8 HP Up!!
		[[22, 16]],           // 9 HP Down!!
		[[23]],               // 10 MUTEKI
		[[24, 15]],           // 11 WEAPON Up!!
		[[24, 19, 15]],       // 12 WEAPON THROW Up!!
		[[25, 26, 15]],       // 13 ALL ATTACK Up!!
		[[27, 15]],           // 14 JUMP Up!!
		[[25, 15]],           // 15 ALL Up!!
		[[25, 16]],           // 16 ALL Down!!
	];

	/** Effect01 格号 → 源矩形 (资源注册 L61295-61336: 8×8×8 横排换行 / 16×16×2 / 8×8×3 / 8×8×2 / 32×8×13 竖排) */
	public static function effectCellRect(c:Int):{ x:Int, y:Int, w:Int, h:Int } {
		if( c <= 7 ) return { x: (c % 4) * 8, y: Std.int(c / 4) * 8, w: 8, h: 8 };
		if( c <= 9 ) return { x: (c - 8) * 16, y: 16, w: 16, h: 16 };
		if( c <= 12 ) return { x: (c - 10) * 8, y: 32, w: 8, h: 8 };
		if( c <= 14 ) return { x: (c - 13) * 8, y: 40, w: 8, h: 8 };
		return { x: 0, y: 48 + (c - 15) * 8, w: 32, h: 8 };
	}

	/** 八向表 (sub_441DB3 type17/19 共用: x∈{−10,−7,0,7,10,7,0,−7}/y∈{0,−7,−10,−7,0,7,10,7}) */
	public static final FX8DX = [-10, -7, 0, 7, 10, 7, 0, -7];
	public static final FX8DY = [0, -7, -10, -7, 0, 7, 10, 7];

	/** 特效格绘制 (sub_49AB05 = 左上锚 blit: 弹字 −12/爆气条 −20 均手写预居中,
	 *  type1/17 的 age0 −4/−4 即 C 把格心对到偏移点; v42=param 翻转 L37703-37706) */
	public static function drawFxCell(parent:h2d.Object, cell:Int, cx:Float, cy:Float, flipX:Bool, flipY:Bool) {
		var rc = effectCellRect(cell);
		var b = new h2d.Bitmap(Assets.effect01.sub(rc.x, rc.y, rc.w, rc.h), parent);
		b.scaleX = flipX ? -1 : 1;
		b.scaleY = flipY ? -1 : 1;
		b.x = flipX ? cx + rc.w : cx;
		b.y = flipY ? cy + rc.h : cy;
	}

	/** 2×2 镜像块 (type19 后段 L37599-37630: 四象限左上 = v16−size·(k%2==0)/v15−size·(k>=2? 1:0),
	 *  翻右列/下行) — 块域 [cx−size, cx+size) */
	public static function drawFxMirror(parent:h2d.Object, cell:Int, cx:Float, cy:Float, size:Int) {
		drawFxCell(parent, cell, cx - size, cy - size, false, false);
		drawFxCell(parent, cell, cx, cy - size, true, false);
		drawFxCell(parent, cell, cx - size, cy, false, true);
		drawFxCell(parent, cell, cx, cy, true, true);
	}

	/**
	 * 命中反馈 (sub_446744 生成门 = 实扣血>0, L39281-39305; ini 门 [Config] PutDamage
	 * dword_4B99F0 L43016 → Config.damageDisplay):
	 *   伤害数字 sub_43F1F8 (L35997-36046): 每位 8x8 = DamageFont 值*8 格, x=屏幕x−12 起 8px 进位,
	 *   "%2d" 右对齐 (前导空格只进位不画)。
	 * 2026-09 勘误: 普通命中**无火花** — Effect01 类型 1 (命中闪光) 只由招式 91 升龙连打
	 * (case 0x5B, L30417-30456) 与 92 地面连砸 (case 0x5C, L30575-30648) 的脚本点生成,
	 * 受击反应/命中管线内没有任何火花写点 (sub_4561A5 全部 12 调用点核查)。
	 */
	function spawnHitFx(t:Fighter) {
		if( t.sprite == null || stage == null ) return;
		var showDigits = Config.damageDisplay;
		var root = new h2d.Object(stage.charRoot); // 世界容器: 与角色同卷动 (挂屏幕层 = 卷动大偏移)
		var cells = 2; // %2d 最小宽 2
		if( showDigits && Assets.damageFont != null ) {
			var n = t.lastDamage;
			if( n <= 0 ) n = 1;
			var digits = Std.string(n);
			if( digits.length > cells ) cells = digits.length;
			var pad = cells - digits.length;
			for( i in 0...digits.length ) {
				var d = digits.charCodeAt(i) - "0".code;
				if( d < 0 || d > 9 ) continue;
				var b = new h2d.Bitmap(Assets.damageFont.sub(d * 8, 0, 8, 8), root);
				b.x = (pad + i) * 8; // −12 已含在 root.x (旧代码双加 → 数字偏远 12px, C L36016/36034 只减一次)
			}
		}
		root.x = Math.floor(t.wx / 100) - 12;
		root.y = footY(t) - 32;
		popups.push({ obj: root, t: 0, f: t, cells: cells });
	}

	/** FRAME:/SPEED:% 叠加层 (L41106-41116): ASCII @ (0, yTop)/(0, yTop+8), 0x20 黑底;
	 *  yTop=8 当 FPS 表示开 (dword_4B99F4 推断为该旗标) */
	function drawSpeedOverlay() {
		var yTop = Config.fpsDisplay ? 8 : 0;
		if( speedOverlay == null ) speedOverlay = new h2d.Object(root);
		speedOverlay.visible = true;
		speedOverlay.y = yTop;
		speedOverlay.removeChildren();
		var bg = new h2d.Graphics(speedOverlay);
		bg.beginFill(0x000000, 0x20 / 255.0);
		bg.drawRect(0, 0, 8 * ("FRAME:" + globalFrame).length, 8);
		bg.drawRect(0, 8, 80, 8);
		bg.endFill();
		kd.ui.KFont.drawText(speedOverlay, 0, 0, "FRAME:" + globalFrame);
		kd.ui.KFont.drawText(speedOverlay, 0, 8, "SPEED:" + StringTools.lpad(Std.string(speedStep), " ", 3) + "%");
	}

	/** 角色脚底渲染 Y (stage 局部坐标): anchorY + (wy + wz)/100 */
	function footY(f:Fighter):Float {
		var a = battle.map != null ? battle.map.anchorY() : 32;
		return a + (f.wy + f.wz) / 100.0;
	}

	public function tick(dt:Float, applyConfigSpeed:Bool = true) {
		if( stage == null ) return;

		logicTick++;

		// 地图注入 (异步载入完成后一次性)
		if( battle.map == null && stage.mapReady() ) battle.map = stage.map;

		globalFrame++;

		// ---- 手动快进控制 (L41063-41116): 1P 左右键 ±步长, FRAME/SPEED% 叠加层 ----
		// 回放中 provider 槽不算本地人类 → 快进控制恒启用 (C 回放=本地无活人同门)
		var allHumansDown = true;
		for( f in battle.fighters )
			if( f.brain == null && f.playerIdx >= 0 && !Std.isOfType(f.input, kd.core.PlayerInput.ReplayInput)
				&& f.actionId != Aids.DEAD_GONE ) allHumansDown = false;
		if( allHumansDown ) {
			// 方向键连发 (sub_477F0C 59089-59100): 计数==1 首按即发, 阈值 10 起每 4 帧连发
			var v118 = 0;
			if( hxd.Key.isDown(Config.keyBindings[0][2]) ) {
				speedRepL++;
				if( speedRepL == 1 || (speedRepL >= 10 && (speedRepL - 10) % 4 == 0) ) v118--;
			} else speedRepL = 0;
			if( hxd.Key.isDown(Config.keyBindings[0][3]) ) {
				speedRepR++;
				if( speedRepR == 1 || (speedRepR >= 10 && (speedRepR - 10) % 4 == 0) ) v118++;
			} else speedRepR = 0;
			if( v118 != 0 ) {
				kd.res.SoundBank.playSe("Cursour"); // dword_4B99FC[0] (L41086)
				if( v118 + speedStep <= 100 ) {
					if( v118 + speedStep < 100 ) speedStep += 10 * v118;
				} else speedStep += 100 * v118;
				if( speedStep < 10 ) speedStep = 10;
				if( speedStep > 900 ) speedStep = 900;
			}
			drawSpeedOverlay();
		} else {
			speedRepL = 0;
			speedRepR = 0;
			if( speedOverlay != null ) speedOverlay.visible = false;
		}

		// 逻辑 60fps 定步 (快进步长一帧多跑/隔帧跑: +2492 += +2488, 每 ≥100 跑 1 tick, L40294-40303)
		var stepped = 0; // 本渲染帧跑过的逻辑 tick 数 — 弹出物计时随逻辑拍 (L40919-40925 每 tick ++frame)
		var singleStep = pauseLogic && pauseStepRequested;
		pauseStepRequested = false;
		speedAccum += speedStep;
		while( speedAccum >= 100 ) {
			speedAccum -= 100;
			if( pauseLogic && !singleStep ) continue;
			var divisor = Config.speedIndex % Config.SPEEDS.length + 1;
			if( !singleStep && applyConfigSpeed && divisor > 1 && globalFrame % divisor == 0 ) continue;
			battle.tickBattle();
			stage.tickObjs();
			stepped++;
			singleStep = false; // 一次 Select 步进只放行一个逻辑 tick
		}

		// 打击弹出物 (sub_43F1F8 L35997-36046): 生成后存活 25 帧(0..24)无淡出直接删除, 每帧重锚被击者投影;
		// x = 屏幕x−12 钳 [0,320−8len] (世界系 +scroll), y = 脚底投影 −32−frame/2 钳 ≥0 (每帧上浮 0.5px);
		// 计时消费 stepped, 必须在逻辑循环之后 (旧代码置于循环前 → p.t 恒 0: 永不消失/火花常亮/多层叠画, 2026-09 勘误)
		var i = 0;
		while( i < popups.length ) {
			var p = popups[i];
			p.t += stepped;
			if( p.t > 24 || stage.charRoot == null ) {
				p.obj.remove();
				popups.splice(i, 1);
				continue;
			}
			var scrollPx = Math.floor(stage.scrollX);
			var px = Math.floor(p.f.wx / 100) - 12;
			if( px < scrollPx ) px = scrollPx;
			if( px > scrollPx + 320 - 8 * p.cells ) px = scrollPx + 320 - 8 * p.cells;
			p.obj.x = px;
			var py = footY(p.f) - 32 - Std.int(p.t / 2);
			if( py < 0 ) py = 0;
			p.obj.y = py;
			i++;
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
			// 消滅态不绘制 (sub_40230C 10110: +428==80 影子+本体全跳)
			if( f.actionId == Aids.DEAD_GONE ) {
				if( f.sprite != null ) f.sprite.visible = false;
				continue;
			}
			// +176=1 (85 跟随者/蓄力 ph4-5): C 只跳本体绘制、影子常显 (sub_40230C 10151) — 走 applyBlink 非整 sprite.visible
			f.resolveFrame();
			var sp = f.sprite;
			// 80 消滅写过 sprite.visible=false — 复活/待机出消滅态须恢复根可见性 (applyBlink 只切子部件不触根)
			if( sp != null && !sp.visible ) sp.visible = true;
			var wantFlip = f.facing > 0; // 帧0原生朝左: 朝右时才镜像 (viewer 同源)
			var frame = f.currentFrame();
			var pats = f.currentPatterns();
			// 95 变身换脸: C +190 渲染脸随变身改写 — 精灵逐帧同步 (boss 精灵 faceTile=null 自动无作用)
			if( sp != null ) sp.faceId = f.faceId;
			if( frame != null && (sp.frameId != f.frameId || sp.flipped != wantFlip || sp.patterns != pats || sp.drawOmit != f.drawOmit) ) {
				sp.drawOmit = f.drawOmit;
				sp.patterns = pats; // 切库必须连切片表一起换 (specTp/misuzuTp/ddTp)
				sp.setFrame(frame, wantFlip);
			}
			// 78/79 死亡受身闪烁 (+176=tick/5%2, 15860/10151) 与 无敌生成极速闪烁 (+176=tick/2%2, 20768)
			var deadBlink = (f.actionId == Aids.DEAD_PRONE || f.actionId == Aids.DEAD_SUPINE) && Std.int(f.animTick / 5) % 2 == 1;
			// +177 无敌与 +176 闪烁是独立标志: 生成保护期才闪 (L20764-20768),
			// 85 合体无敌/反击飞行/S39 全程无敌但无 +176 → 不闪
			var invulnBlink = f.invuln > 0 && f.invulnBlink && Std.int(battle.tick / 2) % 2 == 1;
			sp.applyBlink(deadBlink || invulnBlink || f.combineHidden);
			// 被持武器: 角色精灵内按当前帧姿势类/手部锚点插层绘制 (sub_40230C 10186-10197)
			sp.syncHeldWeapon(f);
			// Pixel Perfect: 锚点取整, 避免 8x8 切片落在半像素上产生细线缝隙
			sp.x = Math.floor(f.wx / 100);
			// +475 命中停顿抖动 (sub_40230C 10112-10113/10279-10280): 仅绘制期 x±1px (按朝向), 画后还原不落坐标
			if( f.hitSlide && f.hitStop > 0 && (f.hitStop & 1) == 0 ) sp.x += f.facing > 0 ? 1 : -1;
			sp.y = Math.floor(footY(f));
			// 影子钉在该纵深行的地面高度上 (与身体腾空无关, sub_40230C)。
			// shadowGfx 是精灵子节点: 世界坐标必须换算成相对精灵的局部坐标,
			// 否则腾空时影子跟着身体一起上移 (精灵 y 抬升 lift)。
			if( sp.shadowGfx != null ) {
				var xPx = Std.int(f.wx / 100);
				var yPx = Std.int(f.wy / 100);
				var shadowVisible = battle.map != null && battle.map.data != null
					&& battle.map.shadowVisibleAt(xPx, yPx, f.airborne, battle.tick, f.playerIdx);
				sp.shadowGfx.visible = shadowVisible;
				sp.shadowGfx.alpha = 1;
				if( shadowVisible ) {
					var worldX = Math.floor(f.wx / 100);
					var worldY = battle.map.shadowWorldY(xPx, yPx, f.groundRefPx);
					sp.shadowGfx.x = worldX - sp.x - 8; // Shadow.bmp 宽 16px，以脚点居中
					sp.shadowGfx.y = worldY - sp.y;
				}
			}
		}
		// 合体技 QTE 时窗条 (sub_43EEE5 L35842-35862): 属主屏位 +(−20,+2) 钳 [0,280]×[0,168] 处画
		// System02 条格 dword_4B91E4=(104,8,40,8) + 游标格 +1=(136,16,8,8) 于 条x+phase/10−4
		// (相位 0..400 三角往返; 命中窗 phase∈[130,270] 不可见 — C 原版无窗区填色)
		if( stage != null && stage.charRoot != null && Assets.system02 != null ) {
			if( combineRoot == null ) combineRoot = new h2d.Object(stage.charRoot);
			stage.charRoot.addChild(combineRoot); // 每帧置顶 = C 特效画在斗士之上
			combineRoot.removeChildren();
			var scx = Math.floor(stage.scrollX);
			for( f in battle.fighters ) {
				if( f.combineAura < 0 || f.gone() ) continue;
				var sx = Math.floor(f.wx / 100) - scx - 20;      // 屏位 x (C slot+8)
				if( sx < 0 ) sx = 0 else if( sx > 280 ) sx = 280;
				var sy = Math.floor(footY(f)) + 2;               // 屏位 y (C slot+12, 无纵卷)
				if( sy < 0 ) sy = 0 else if( sy > 168 ) sy = 168;
				var bar = new h2d.Bitmap(Assets.system02.sub(104, 8, 40, 8), combineRoot);
				bar.x = sx + scx; bar.y = sy;
				var cur = new h2d.Bitmap(Assets.system02.sub(136, 16, 8, 8), combineRoot);
				cur.x = sx + scx + Std.int(f.combineAura / 10) - 4; cur.y = sy;
			}
		}
		// 拾取文字条 (特效池绘制 sub_441DB3 文字支 37709-37745): Effect01 28 格, 消息→文字格组合表;
		// 属主跟随 (0,-24) 每 3tick 上浮 1px, 60tick (L37390-37400); C 绘序 = 角色 → 弹字 → 特效文字条
		// (L41041-41049), 本块先挂 charRoot, 最终置顶在末尾角色/弹字重排之后统一补 addChild
		if( battle.fx.length > 0 && Assets.effect01 != null && stage != null && stage.charRoot != null ) {
			if( fxRoot == null ) fxRoot = new h2d.Object(stage.charRoot);
			stage.charRoot.addChild(fxRoot); // 每帧重挂顶层 = C 特效画在斗士之上
			fxRoot.removeChildren();

			for( e in battle.fx ) {
				// 基位 (sub_441DB3 L37505-37515): 有主=属主屏位+偏移每帧重投影; 无主=世界x(扣镜头由charRoot承担)/屏y
				var bx:Float, by:Float;
				if( e.owner != null ) { bx = Math.floor(e.owner.wx / 100) + e.x; by = footY(e.owner) + e.y; }
				else { bx = e.x; by = e.y; }
				switch( e.type ) {
				case 1: // 命中闪光: 格 (age-1)/2 ∈ 0..2 (L37315-37329/37703), param 翻转
					var c = Std.int((e.age - 1) / 2); if( c < 0 ) c = 0; if( c > 2 ) c = 2;
					drawFxCell(fxRoot, c, bx, by, e.param != 0, false);
				case 17: // 起身爆气环: 格3, 偶 age 跳绘 (+32=age%2==0 抑绘); age>55 八向爆散 (L37525-37586)
					if( e.age % 2 == 0 ) continue;
					if( e.age <= 55 ) drawFxCell(fxRoot, 3, bx, by, e.param != 0, false);
					else {
						// 八向爆散 (L37530-37585): 偏移 = 方向表×(age−50)/150; ≥65 换式 方向×(age−65)/400+方向/10;
						// 翻转继承入场写值 (v42=param, v43=0 — 循环内不重写)
						var k = e.age < 65 ? (e.age - 50) / 15.0 : (e.age - 65) / 40.0 + 1.0;
						for( d in 0...8 )
							drawFxCell(fxRoot, 3, bx + FX8DX[d] * k, by + FX8DY[d] * k, e.param != 0, false);
					}
				case 18: // 翻滚留痕: 格 4+age/8 ∈ 4..6, param 翻转 (L37355-37363/37703)
					drawFxCell(fxRoot, 4 + Std.int(e.age / 8), bx, by, e.param != 0, false);
				case 19: // 超必杀入场 (L37587-37676): <15 八向收缩环 → 格3 → 格7/8/9 镜像块
					if( e.age < 15 ) {
						// 收缩环 (L37634-37674): 基位 −4/−4, 偏移 = (char)dir×v20/10 整数截断, 翻转 = dir>0
						var v20 = 32 - Std.int(e.age * e.age / 7);
						for( d in 0...8 ) {
							var dx = FX8DX[d], dy = FX8DY[d];
							var ax = dx < 0 ? -dx : dx;
							var c = ax == 10 ? 10 : ax == 7 ? 12 : 11;
							drawFxCell(fxRoot, c, bx - 4 + Std.int(dx * v20 / 10), by - 4 + Std.int(dy * v20 / 10), dx > 0, dy > 0);
						}
					} else if( e.age < 19 ) drawFxCell(fxRoot, 3, bx - 4, by - 4, false, false);
					else if( e.age < 23 ) drawFxMirror(fxRoot, 7, bx, by, 8);
					else if( e.age < 27 ) drawFxMirror(fxRoot, 8, bx, by, 16);
					else drawFxMirror(fxRoot, 9, bx, by, 16);
				case 20: // 水花碎片 (L37677-37702): 双流相位 5n+age, 左右镜像, 抛物线, 格13/14
					if( e.age <= 12 || logicTick % 2 == 0 ) {
						for( n in 0...2 ) {
							var v7 = 5 * n + e.age;
							if( v7 > 20 ) continue;
							var cell = v7 <= 10 ? 13 : 14;
							var dx = Std.int(v7 / (3 - n)) + 2;
							var dy = Std.int((5 * v7 - 100) * v7 / 100) - 4 - 4 * n;
							drawFxCell(fxRoot, cell, bx - dx - 4, by + dy, false, false);
							drawFxCell(fxRoot, cell, bx + dx - 4, by + dy, true, false);
						}
					}
				default: // 文字条 2..16 (PICKUP_FX_ROWS; age%3 上浮, 60tick)
					var rows = e.type > 0 && e.type < PICKUP_FX_ROWS.length ? PICKUP_FX_ROWS[e.type] : null;
					if( rows == null || rows.length == 0 || e.owner == null ) continue;
					var ay = by - Std.int(e.age / 3);
					for( r in 0...rows.length ) {
						var cells = rows[r];
						var curX = bx - (cells.length == 1 ? 16 : (cells.length >= 3 ? 36 : 24));
						var rowY = r == 0 ? ay : ay - 8 * r;
						for( ci in 0...cells.length ) {
							var c = cells[ci];
							var rc = effectCellRect(c);
							var b = new h2d.Bitmap(Assets.effect01.sub(rc.x, rc.y, rc.w, rc.h), fxRoot);
							b.x = curX;
							b.y = rowY;
							curX += (c == 24 ? 32 : 24);
						}
					}
				}
			}
		} else if( fxRoot != null ) {
			fxRoot.removeChildren();
		}
		// 道具绘制 (sub_47F0B1 62591-62596): tile = Item.bmp 第 type−1 格 (16×16×16 列);
		// 世界位 = (x−8, anchorY+y−16−z), 无影子; ≥300 起闪烁 (sub_47F04A)
		if( battle.items.length > 0 && Assets.itemBmp != null && stage != null && stage.charRoot != null && battle.map != null ) {
			if( itemsRoot == null || itemsRoot.parent != stage.charRoot ) itemsRoot = new h2d.Object(stage.charRoot);
			var base = Bmp2Tile.get("item", Assets.itemBmp, Assets.itemBmp.palette, 0);
			while( itemSprites.length < battle.items.length ) itemSprites.push(new h2d.Bitmap(itemsRoot));
			for( i in 0...itemSprites.length ) {
				var b = itemSprites[i];
				if( i >= battle.items.length ) { b.visible = false; continue; }
				var it = battle.items[i];
				b.tile = base.sub((it.type - 1) % 16 * 16, Std.int((it.type - 1) / 16) * 16, 16, 16);
				b.x = Math.floor(it.x) - 8;
				b.y = Math.floor(battle.map.anchorY() + it.y - 16 - it.z);
				b.visible = it.age < 300 || Std.int(it.age / 4) % 2 == 0;
			}
		} else if( itemSprites.length > 0 ) {
			for( b in itemSprites ) b.visible = false;
		}
		// 武器绘制 (sub_490D23 71031): WeaponCG 帧合成 + 影子 (L71100-71117); 被持武器由角色精灵内插层跟手
		// (FighterSprite.syncHeldWeapon 帧记录 +11/+13 手部锚点)
		if( battle.weapons.length > 0 && Assets.weaponBmp != null && stage != null && stage.charRoot != null && battle.map != null ) {
			while( weaponSprites.length < battle.weapons.length ) {
				var nws = new kd.gfx.WeaponSprite(stage.charRoot);
				if( stage.shadowTile != null ) nws.setShadow(stage.shadowTile);
				weaponSprites.push(nws);
			}
			var way = battle.map.anchorY();
			for( i in 0...weaponSprites.length ) {
				var ws = weaponSprites[i];
				if( i >= battle.weapons.length ) { ws.visible = false; continue; }
				var w = battle.weapons[i];
				if( !w.active || w.state == kd.core.WeaponEnt.RESPAWN ) { ws.visible = false; continue; }
				if( w.isFactoryBall && stage != null && stage.stageId == 12 ) { ws.visible = false; continue; }
				if( w.state == kd.core.WeaponEnt.HELD ) { ws.visible = false; continue; } // 被持: 角色精灵内插层绘制 (sub_44325C 38147 排除)
				if( ws.parent != stage.charRoot ) stage.charRoot.addChild(ws);
				var px:Float = w.x / 100.0;
				var py:Float = way + (w.y + w.z + w.splitOffY) / 100.0;
				ws.x = Math.floor(px);
				ws.y = Math.floor(py);
				ws.visible = !w.blink || Std.int(logicTick / 4) % 2 == 0;
				ws.setFlash(w.flashKind, battle.tick);
				ws.drawOmit = w.drawOmit;
				ws.setFrameById(w.frame + w.variant, w.dir == 1); // +164: 0=左 1=右; dat 为左向基准, 朝右镜像
				// 武器影子 (sub_490D23 L71100-71117): 非被持状态统一判定 = 格影子模式 1/2 (隔帧仅全局偶帧)
				// 且 (+172 空中且离地 或 格 bit3 强制); 屏幕位 = (武器屏幕x−8, 落点地面投影 y)
				if( ws.shadowGfx != null ) {
					var wxPx = Std.int(w.x / 100);
					var wyPx = Std.int(w.y / 100);
					var gy = battle.map.groundPx(wxPx, wyPx);
					var air = gy >= 0 && gy < Std.int(-w.z / 100);
					var svis = battle.map.shadowVisibleAt(wxPx, wyPx, air, battle.tick, 0);
					ws.shadowGfx.visible = svis;
					if( svis ) {
						var sworldX = Math.floor(w.x / 100.0);
						var sworldY = battle.map.shadowWorldY(wxPx, wyPx, 0);
						ws.shadowGfx.x = sworldX - ws.x - 8; // Shadow.bmp 宽 16px, 落点居中
						ws.shadowGfx.y = sworldY - ws.y;
					}
				}
			}
		} else if( weaponSprites.length > 0 ) {
			for( ws in weaponSprites ) ws.visible = false;
		}
		// 绘制顺序按纵深重排 (sub_44325C 38147): 角色与非被持武器统一按地面 wy 升序排序绘制 (wy 最小者最先画 = 最远; 靠近镜头者后画在上)
		if( stage != null && stage.charRoot != null ) {
			var depthList:Array<{ y:Float, obj:h2d.Object }> = [];
			for( f in sorted ) {
				if( f.sprite != null && f.sprite.parent == stage.charRoot ) {
					var sortY:Float = f.wy;
					if( f.steppedBy != null ) sortY -= 10000; // 被踩者在下层 (防遮挡, wy 单位为 100/px)
					else if( f.carriedBy != null ) sortY = f.carriedBy.wy + 50; // 头顶被举者在搬运者上方绘制
					else if( f.mountTarget != null || f.actionId == Aids.STOMP_STAND || f.actionId == Aids.ACTION_STOMP_RAPID || f.actionId == Aids.STOMP_HIT || f.actionId == Aids.MOUNT_JUMP ) sortY += 10000; // 骑乘者在上层
					// C +223 受害渲染层 = 攻层±1 (wy 平局决胜, 释放转 44/46 后残留 — 倒地受害仍画在攻方身后):
					// 59 = 攻-1 (骑乘段 46..49 = 攻+1); 60 TY1 = 攻+1, TY0/3 = 攻-1, TY2 tick<20 = 攻+1 其后 = 攻-1
					else {
						if( f.heldBy != null && f.actionId == Aids.HELD_AIR )
							f.layerOfs = (f.heldBy.bossType == 1 && f.animTick >= 46 && f.animTick <= 49) ? 1 : -1;
						else if( f.heldBy != null && f.actionId == Aids.HELD_GROUND )
							f.layerOfs = f.stateArg1 == 1 ? 1 : (f.stateArg1 == 2 ? (f.animTick < 20 ? 1 : -1) : -1);
						sortY += f.layerOfs;
					}
					depthList.push({ y: sortY, obj: f.sprite });
				}
			}
			for( i in 0...battle.weapons.length ) {
				if( i < weaponSprites.length ) {
					var w = battle.weapons[i];
					var ws = weaponSprites[i];
					if( w.active && w.state != kd.core.WeaponEnt.HELD && ws.visible && ws.parent == stage.charRoot ) {
						depthList.push({ y: w.y, obj: ws });
					}
				}
			}
			// 原版 2.5D 深度遮挡 (sub_44325C L38189-38220): PUT type==2 前景机关按 live PosY 混排
			if( stage.objData != null && stage.objSprites != null ) {
				for( i in 0...stage.objData.instances.length ) {
					if( i < stage.objSprites.length ) {
						var inst = stage.objData.instances[i];
						var sp = stage.objSprites[i];
						if( inst.type == 2 && sp.visible && sp.parent == stage.charRoot ) {
							var realY = inst.y * 100.0;
							if( stage.vm != null && i < stage.vm.objects.length )
								realY = stage.vm.objects[i].depthY();
							depthList.push({ y: realY, obj: sp });
						}
					}
				}
			}
			depthList.sort(function(a, b) {
				if( a.y != b.y ) return a.y < b.y ? -1 : 1;
				return 0;
			});
			for( item in depthList )
				stage.charRoot.addChild(item.obj);
			// 伤害数字/火花最后置顶 (C sub_43F1F8 绘制门 L41040-41046 在角色绘制循环之后:
			// 旧实现重挂在角色置顶重排之前 → 数字被角色遮挡、火花"只在特定情况"可见, 2026-09 勘误)
			for( p in popups )
				if( p.obj.parent == stage.charRoot ) stage.charRoot.addChild(p.obj);
			// 拾取文字条最后置顶 (C 特效池整批绘制于 L41048-41049, 在角色 pass 41040 与弹字 41041-41047
			// 之后 — 文字条恒在角色/道具/弹字之上; 旧实现被后续角色 addChild 压回 → 被角色遮挡)
			if( fxRoot != null && fxRoot.parent == stage.charRoot ) stage.charRoot.addChild(fxRoot);
			if( combineRoot != null && combineRoot.parent == stage.charRoot ) stage.charRoot.addChild(combineRoot);
			// 判定框调试覆盖: 攻击框红 / 受击框绿 (脚点原点, y 向下为正 — 与 attackBox/hurtBox 同源)
			if( debugBox ) {
				if( debugGfx == null ) debugGfx = new h2d.Graphics(stage.charRoot);
				stage.charRoot.addChild(debugGfx);
				debugGfx.clear();
				for( f in battle.fighters ) {
					if( f.gone() ) continue;
					var fy = footY(f);
					// attackBox/hurtBox 的 t/b 已含 -zPx (判定空间=各自地面线), 覆盖层再减回 wz 只留帧局部偏移
					var zOff = f.wz / 100.0;
					var ab = f.attackBox();
					if( ab != null ) {
						debugGfx.lineStyle(1, 0xFF3030, 0.9);
						debugGfx.drawRect(ab.l, fy + ab.t - zOff, ab.r - ab.l, ab.b - ab.t);
					}
					var hb = f.hurtBox();
					if( hb != null ) {
						debugGfx.lineStyle(1, 0x30FF30, 0.9);
						debugGfx.drawRect(hb.l, fy + hb.t - zOff, hb.r - hb.l, hb.b - hb.t);
					}
				}
			}
		}
		// 伤害线白闪 (sub_451A0A / 绘 L41011-41028): 320×176, C 为 (tick/2)&1 → 先黑后白
		if( battle.floorFlash != 0 ) {
			if( floorFlashGfx == null ) floorFlashGfx = new h2d.Graphics();
			// 原版层序: 填背景 → 绘角色 (L41017/L41040)。stage.root 0=bg, 1=obj, 2=char → 插到 1
			if( floorFlashGfx.parent != stage.root ) stage.root.addChildAt(floorFlashGfx, 1);
			floorFlashGfx.x = Math.floor(stage.scrollX); // 抵消舞台滚动, 固定屏幕坐标 (HUD 不受影响)
			floorFlashGfx.clear();
			var on = Battle.floorFlashWhite(battle.floorFlashTick);
			floorFlashGfx.beginFill(on ? 0xFFFFFF : 0x000000, 1);
			floorFlashGfx.drawRect(0, 0, 320, 176);
			floorFlashGfx.endFill();
			floorFlashGfx.visible = true;
			// C L41028: 渲染帧侧再 ++ 一次 (逻辑侧 Battle.updateFx 已 ++), 阈值 4
			battle.floorFlashTick++;
			if( battle.floorFlashTick >= 4 ) { battle.floorFlash = 0; battle.floorFlashTick = 0; }
		} else if( floorFlashGfx != null ) {
			floorFlashGfx.visible = false;
		}
		hud.survivalCur = battle.survivalStreak; // 生存统计块 (C mode==3, HUD L38610-38619)
		if( mode == 2 ) hud.survivalBest = Config.survivalRecords[Std.int(Math.min(survivalDifficulty, Config.survivalRecords.length - 1))];
		hud.refresh(battle.fighters, null);
	}

	public function dispose() {
		kd.res.SoundBank.setBgmPaused(false);
		if( root != null ) root.remove();
	}
}
