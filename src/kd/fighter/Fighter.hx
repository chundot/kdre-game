package kd.fighter;

import kd.fighter.Aids;
import kd.fighter.SeqTable;

/**
 * Fighter — 战斗个体 (对应 KD.exe 角色对象, 612B 结构的关键字段)。
 * 状态机: ActionID 驱动, 帧号由 SeqTable(aid, tick) 决定,
 * 流派专属库 (spec) / Boss 重映射 (SpCharGraphic) 在 getFrame 解析。
 */
class Fighter {

	public var battle:kd.core.Battle;

	// ---- 状态机字段 (C 偏移) ----
	public var actionId:Int = Aids.IDLE;       // +428
	public var subActionId:Int = 0;            // +432
	public var animTick:Int = 0;               // +444
	public var frameId:Int = 0;                // +204 (计算结果)
	public var specialOverlay:Bool = false;    // +212 (0=基础库, 1=流派专属库)
	public var type:Int = 0;                   // +195 流派 0..4
	public var bossType:Int = 0;               // +188 (0=普通, 1=美铃, 2=双截龙)
	public var holdPartner:Null<Fighter> = null; // +288 背负/举起
	public var holdWeapon:Bool = false;        // +480 持械

	// ---- 物理 ----
	public var x:Float;                        // 世界 X (px)
	public var y:Float;                        // 世界 Y (px), 地面基准
	public var z:Float = 0;                    // 垂直高度偏移 (px)
	public var vx:Float = 0;
	public var vy:Float = 0;                   // 垂直速度 (向下正)
	public var vz:Float = 0;
	public var lastDamage:Int = 0;              // 最近一次实伤 (伤害数字弹出用)
	public var facing:Int = 1;                 // 1 右 / -1 左
	public var onGround:Bool = true;

	// ---- 战斗属性 ----
	public var hp:Int;
	public var maxHp:Int;
	public var punch:Int = 0;
	public var kick:Int = 0;
	public var thw:Int = 0;
	public var agl:Int = 0;
	public var jmp:Int = 0;
	public var rev:Int = 0;
	public var def:Int = 0;
	public var name:String;
	public var charId:Int;                     // CharData 索引
	public var team:Int = 0;                   // 队伍
	public var playerIdx:Int = -1;             // -1 = CPU

	// ---- 运行时状态 ----
	public var dead:Bool = false;
	public var hitStop:Int = 0;                // 命中停顿
	public var invuln:Int = 0;                 // 无敌帧
	public var dashBuf:Int = 0;                // 冲刺缓冲
	public var guardHits:Int = 0;              // 防御累计 (8 发破防)
	public var koTick:Int = 0;

	// ---- 输入 ----
	public var input:kd.core.PlayerInput;
	public var brain:Null<CpuBrain> = null;

	// 输出
	public var sprite:kd.gfx.FighterSprite = null;
	public var flipped:Bool = false;           // 渲染朝向 (facing<0)
	public var shadowAlpha:Float = 1;

	public function new() {
	}

	public function setChar(def:kd.parsers.Types.CharacterDef, idx:Int) {
		name = def.name;
		charId = idx;
		type = def.typeId;
		maxHp = def.hp;
		hp = def.hp;
		punch = def.punch;
		kick = def.kick;
		thw = def.thw;
		agl = def.agl;
		jmp = def.jmp;
		rev = def.rev;
		defense = def.def;
	}

	public var defense:Int = 0;

	// ================= 状态机主循环 (每逻辑帧 1 tick) =================

	public function tick() {
		if( dead ) return;
		if( hitStop > 0 ) { hitStop--; return; }
		animTick++;
		if( brain != null ) {
			if( input == null ) input = new kd.core.PlayerInput(-1);
			brain.tick();
		}
		if( invuln > 0 ) invuln--;

		switch( actionId ) {
			case Aids.IDLE, Aids.IDLE_WINK, Aids.IDLE_LOOK:
				if( input != null ) handleMoveInput(true);
				if( animTick > 240 ) animTick = 0;
			case Aids.WALK:
				if( input != null ) handleMoveInput(true);
			case Aids.DASH:
				if( input != null ) handleMoveInput(false);
				vx = 3.2 * facing;
				// 冲刺中可跳/攻
				if( input != null && input.pressedA && input.bDown ) jumpStart();
				else if( input != null && input.pressedA ) attack(123);
				else if( input != null && input.pressedB ) attack(124);
			case Aids.TAKEOFF:
				if( animTick >= 16 ) { setState(Aids.AIR); }
			case Aids.AIR:
				applyGravity();
				if( input != null ) applyAirControl();
				if( vy >= 0 && y - z >= localGroundY() ) {
					// 落到脚下局部地表 (2.5D: 可能是高台/斜坡)
					y = localGroundY();
					z = 0;
					vy = 0;
					onGround = true;
					setState(Aids.LAND);
					battle.onLand(this);
				}
			case Aids.LAND:
				vx *= 0.8;
				if( animTick >= 34 ) setState(Aids.IDLE);
			case Aids.GUARD:
				if( !input.cDown ) setState(Aids.IDLE);
				handleMoveInput(true);
			case Aids.HIT1, Aids.HIT2, Aids.KNOCKBACK_L, Aids.HIT_BEND, Aids.HIT_GUARD, Aids.S40:
				if( animTick >= 10 ) setState(Aids.IDLE);
			case Aids.BLOWBACK_START, Aids.LAUNCH_L, Aids.LAUNCH, Aids.LAUNCH_ARC, Aids.LAUNCH_HEAVY, Aids.BLOWBACK, Aids.FALL, Aids.S39, Aids.S41:
				applyGravity();
				if( vy >= 0 && y - z >= localGroundY() ) {
					// 落地 → 滚地 (落点贴合局部地表)
					y = localGroundY();
					z = 0;
					vy = 0;
					onGround = true;
					var landRoll = [Aids.ROLL1, Aids.ROLL2, Aids.ROLL6][Std.int(Math.abs(vx) / 2) % 3];
					setState(landRoll);
				}
			case Aids.ROLL1, Aids.ROLL2, Aids.ROLL3, Aids.ROLL4, Aids.ROLL5, Aids.ROLL6, Aids.ROLL_SLAM, Aids.SPIN_DOWN, Aids.SPIN_LAUNCH, Aids.SPIN_LAUNCH_BOSS:
				if( animTick >= 32 ) setState(Aids.IDLE);
			case Aids.SHOCK1, Aids.SHOCK2:
				if( animTick >= 30 ) setState(Aids.IDLE);
			case Aids.HELD_FRONT, Aids.HELD_SIDE, Aids.HELD_BEHIND, Aids.HELD_SIDE2:
				// 被抱住 — 位置随抓取者
			case Aids.GRAB1, Aids.GRAB2:
				if( animTick >= 26 ) setState(Aids.IDLE);
			case Aids.THROW_HOLDON:
				if( animTick >= 56 ) setState(Aids.IDLE);
			case Aids.THROWN_F, Aids.THROWN_B:
				if( animTick >= 21 ) setState(Aids.DOWN);
			case Aids.CAROUSEL, Aids.HIT_HEAVY:
				if( animTick >= 48 ) setState(Aids.IDLE);
			case Aids.DOWN, Aids.DOWN2:
				if( animTick >= 16 ) {
					// 起身 (可快速起身: 连打 A)
					if( input.pressedA || input.pressedB ) setState(Aids.IDLE);
					else if( animTick >= 60 ) setState(Aids.IDLE);
				}
			default:
				if( actionId >= 123 && actionId <= 143 ) {
					var total = SeqTable.total(actionId);
					if( animTick >= total ) setState(Aids.IDLE);
				} else {
					setState(Aids.IDLE);
				}
		}
	}

	function handleMoveInput(canAttack:Bool) {
		var l = input.left, r = input.right;
		vx = 0;
		// 2.5D 纵向移动: ↑↓ 在地板层级间移动 (每列 8px 一级, 由 Battle 地形贴合校正)
		if( input.up && !input.down ) {
			y -= 1.2;
			setWalkState();
		} else if( input.down && !input.up ) {
			y += 1.2;
			setWalkState();
		}
		if( l && !r ) {
			// 冲刺检测: 双击
			if( input.dashed ) { setState(Aids.DASH); return; }
			facing = -1;
			vx = -1.4;
			setWalkState();
		} else if( r && !l ) {
			if( input.dashed ) { setState(Aids.DASH); return; }
			facing = 1;
			vx = 1.4;
			setWalkState();
		} else {
			if( actionId == Aids.WALK ) setState(Aids.IDLE);
			else if( actionId != Aids.IDLE ) setState(Aids.IDLE);
		}

		// 跳: A+B
		if( input.pressedA && input.bDown ) jumpStart();
		else if( input.pressedB && input.aDown ) jumpStart();
		else if( input.pressedA && !input.bDown ) attack(123);
		else if( input.pressedB && !input.aDown ) attack(124);
		else if( input.pressedC ) setState(Aids.GUARD);
		// 投: A+C
		if( input.pressedA && input.cDown ) grab();
		else if( input.pressedC && input.aDown ) grab();
	}

	inline function setWalkState() {
		if( actionId != Aids.WALK ) setState(Aids.WALK);
	}

	public function jumpStart() {
		setState(Aids.TAKEOFF);
		vy = -jumpPower();
		onGround = false;
		kd.res.SoundBank.playSe("Jump");
	}

	public function jumpPower():Float {
		// 按跳跃力属性: 45..90 → 速度 (按住调高)
		var p = 11.0 + jmp / 18.0;
		return p;
	}

	public function attack(aid:Int) {
		if( actionId == Aids.GUARD ) return;
		if( actionId >= 123 && actionId <= 143 ) return; // 攻击中
		setState(aid);
		kd.res.SoundBank.playSe("Karaburi");
	}

	public function grab() {
		var target = battle.findGrabTarget(this);
		if( target == null ) {
			kd.res.SoundBank.playSe("Karaburi");
			return;
		}
		kd.res.SoundBank.playSe("Tsukami");
		setState(Aids.GRAB1);
		target.setState(Aids.HELD_FRONT);
		target.heldBy = this;
		holding = target;
	}

	public var heldBy:Null<Fighter> = null;
	public var holding:Null<Fighter> = null;

	public function applyGravity() {
		// 不在 0 处钳制: 落点由局部地表 (2.5D 地形) 决定, 见 localGroundY
		if( z > 0 || vy > 0 ) {
			vy += 0.45;
			z -= vy;
		}
	}

	/** 脚下 x 处局部地表世界 Y (2.5D: 平台/斜坡随 x 变化; 无地图时为基准 176) */
	public function localGroundY():Float {
		var st = battle != null ? battle.stage : null;
		if( st != null && st.mapReady() && st.map != null )
			return st.map.groundYNear(x, y - z); // 以脚为参考; 1e9 = 落穴 (继续下落)
		return 176;
	}

	function applyAirControl() {
		var l = input.left, r = input.right;
		if( l && !r ) { facing = -1; vx = Math.max(vx - 0.3, -2.2); }
		else if( r && !l ) { facing = 1; vx = Math.min(vx + 0.3, 2.2); }
		else vx *= 0.92;
	}

	// ================= 受击 =================

	public function hurt(dmg:Int, from:Fighter, type:Int) {
		if( invuln > 0 || dead ) return;
		if( actionId == Aids.GUARD ) {
			// 防御: 1/4 削血, 挡 8 发破防
			kd.res.SoundBank.playSe("Guard0" + (1 + Std.int(Math.random() * 2)));
			guardHits++;
			hp -= Std.int(dmg / 4);
			if( guardHits >= 8 ) {
				guardHits = 0;
				hurtFull(dmg, from, type);
			} else {
				setState(Aids.HIT_GUARD);
			}
			return;
		}
		hurtFull(dmg, from, type);
	}

	public function hurtFull(dmg:Int, from:Fighter, type:Int) {
		hp -= dmg;
		lastDamage = dmg;
		guardHits = 0;
		kd.res.SoundBank.playSe("Hit0" + (1 + Std.int(Math.random() * 8)));
		if( hp <= 0 ) {
			hp = 0;
			ko();
			return;
		}
		// 击退方向: 背离攻击者
		var dir = x >= from.x ? 1 : -1;
		switch( type ) {
			case 0: // 轻攻击
				setState(Aids.HIT1);
				vx = 0.8 * dir;
			case 1: // 重攻击 → 击飞
				setState(Aids.LAUNCH);
				vx = 2.6 * dir;
				vy = 6.5;
				z = 0;
				onGround = false;
			case 2: // 投掷 → 甩飞
				setState(Aids.LAUNCH_ARC);
				vx = 3.4 * dir;
				vy = 8.5;
				z = 0;
				onGround = false;
			case 3: // 触电
				setState(Aids.SHOCK1);
				vx = 0;
			case 4: // 高空抛物线重击
				setState(Aids.LAUNCH_HEAVY);
				vx = 3.0 * dir;
				vy = 9.0;
				z = 0;
				onGround = false;
			default:
				setState(Aids.HIT1);
		}
		invuln = 12;
		battle.onHurt(this);
	}

	public function ko() {
		hp = 0;
		dead = true;
		koTick = 0;
		setState(Aids.DOWN);
		holding = null;
		heldBy = null;
		battle.notifyKo(this);
	}

	public function revive(hp_:Int) {
		dead = false;
		hp = hp_;
		koTick = 0;
		setState(Aids.IDLE);
	}

	// ================= 帧解析 =================

	/** 在状态机更新后调用, 计算实际渲染帧号 */
	public function resolveFrame():Int {
		var aid = actionId;
		var tick = animTick;

		// 持械帧分支: 基础态 +135/215
		var heldDelta = 0;
		if( holdWeapon && (aid == Aids.IDLE || aid == Aids.WALK) ) heldDelta = 135;
		if( holdPartner != null && (aid == Aids.IDLE || aid == Aids.WALK) ) heldDelta = 44;

		var raw = SeqTable.frame(aid, tick);
		if( raw < 0 ) raw = 0;
		frameId = raw + heldDelta;
		specialOverlay = false;

		// Boss 重映射 (sub_41C915): bossType 1=美铃, 2=双截龙
		if( bossType > 0 ) {
			var curRole = frameId;
			var tab = bossType == 1 ? kd.res.Assets.spGraphic1 : kd.res.Assets.spGraphic2;
			// 表中未定义的动作直接取 IDLE 布局
			for( m in tab ) {
				if( m.actionId == aid ) {
					frameId = m.frameId;
					break;
				}
			}
			if( frameId == curRole && tab.length > 0 ) frameId = tab[0].frameId;
			return frameId;
		}

		// 流派特技库: 攻击态 123..125/127/129/130 使用 spec 库帧
		var specLibs = [123, 124, 125, 127, 129, 130];
		if( Lambda.has(specLibs, aid) ) {
			specialOverlay = true;
			var specFrame = SeqTable.frame(aid, tick);
			if( specFrame >= 0 ) frameId = specFrame;
		}
		return frameId;
	}

	/** 攻击判定框 (当前帧 hitBox, 世界坐标) */
	public function attackBox():Null<{ l:Float, t:Float, r:Float, b:Float }> {
		var f = currentFrame();
		if( f == null ) return null;
		var hb = f.hitBox;
		if( hb.right - hb.left <= 0 ) return null;
		return {
			l: x + (facing > 0 ? hb.left : -hb.right),
			t: y - z + hb.top,
			r: x + (facing > 0 ? hb.right : -hb.left),
			b: y - z + hb.bottom
		};
	}

	/** 受击判定框 (damageBox, 世界坐标) */
	public function hurtBox():{ l:Float, t:Float, r:Float, b:Float } {
		var f = currentFrame();
		if( f == null ) return { l: x - 8, t: y - z - 48, r: x + 8, b: y - z };
		var db = f.damageBox;
		var w = db.right - db.left;
		if( w <= 0 ) return { l: x - 8, t: y - z - 32, r: x + 8, b: y - z };
		return {
			l: x + (facing > 0 ? db.left : -db.right),
			t: y - z + db.top,
			r: x + (facing > 0 ? db.right : -db.left),
			b: y - z + db.bottom
		};
	}

	public function currentFrame():Null<kd.parsers.Types.CharGraphicFrame> {
		var lib = currentLib();
		if( lib == null || frameId < 0 || frameId >= lib.length ) return null;
		return lib[frameId];
	}

	public function currentLib():Null<Array<kd.parsers.Types.CharGraphicFrame>> {
		var A = kd.res.Assets;
		if( bossType == 1 ) return A.misuzuCg;
		if( bossType == 2 ) return A.ddCg;
		if( specialOverlay && type >= 1 ) return A.specCg[type - 1];
		return A.baseCg;
	}

	public function setState(aid:Int) {
		if( actionId == aid ) return;
		actionId = aid;
		animTick = 0;
	}

	public function setStateHard(aid:Int) {
		actionId = aid;
		animTick = 0;
	}

	/** 抓取者位置同步 (被抱/被投) */
	public function syncHeld() {
		if( heldBy == null ) return;
		var h = heldBy;
		x = h.x - h.facing * 12;
		facing = -h.facing;
		y = h.y;
		z = h.z;
	}
}