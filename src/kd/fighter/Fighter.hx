package kd.fighter;

import kd.fighter.Aids;
import kd.fighter.SeqTable;
import kd.core.Rnd;

/**
 * Fighter — 战斗个体。
 * 物理 = KD.exe sub_402C05 (意图速度) + sub_4126CE (积分/地形碰撞) 的移植。
 *
 * 坐标系 (逆向确认):
 *   - 定点整数: 100 单位 = 1 屏幕像素; 地图格 8px = 800 单位。
 *   - wx/wy: 世界平面坐标 (wy 为纵深行方向, 每行 800 单位)。
 *   - wz: 高度, **向上为负**; 站立在高度 h px 的地面上时 wz = -100*h;
 *     下坠时 wz 向正方向增大。重力 gravity 每 tick 加到 velZ 上。
 *   - 渲染投影: footLocalY = anchorY + (wy + wz)/100 (StageView.stageMap 提供 anchorY)。
 *
 * 状态机 (2026-09 对齐 sub_408F50 提交管线):
 *   - tick()   = sub_402C05: 输入/意图, 只写 subActionId(+432) 待提交, 不推进 animTick。
 *   - commitState() = sub_408F50: hitStop(+474) 冻结; pending≠当前 → 提交 (animTick=1 + 入口初始化),
 *     否则 animTick++; 逐帧翻转 (turns); tickState() 计时退出; 链式提交 (while 语义)。
 *   - physics() = sub_4126CE: 落地分派大 switch 写 pending, 下一 tick 提交 (与原版同拍)。
 *   - animTick 1-based (原版提交 tick=1 起), SeqTable/transitionTick 均按原版 tick 语义。
 */
@:allow(kd.fighter)
class Fighter {

	public var battle:kd.core.Battle;
	// Per-battle signed DWORD statistics (C +564..+576, sub_407756/sub_402C05).
	public var hitsGiven:Int = 0;
	public var hitsTaken:Int = 0;
	public var dashMoveBalance:Int = 0;
	public var jumpMoveBalance:Int = 0;

	// ---- 状态机字段 (C 偏移) ----
	public var actionId:Int = Aids.IDLE;       // +428
	public var subActionId:Int = Aids.IDLE;    // +432 (待提交状态)
	public var animTick:Int = 0;               // +444 (提交阶段推进, 状态入口=1)
	public var frameId:Int = 0;                // +204 (计算结果)
	public var specialOverlay:Bool = false;    // +212 (0=基础库, 1=流派专属库)
	public var type:Int = 0;                   // +195 流派 0..4
	public var bossType:Int = 0;               // +188 (0=普通, 1=美铃, 2=双截龙)
	public var skinId:Int = 0;                 // CharData Skin 列 (+498 覆盖键; 回放快照用)
	public var palette:Int = 0;                // 编成时调色板桶 (回放快照 +194)
	public var holdPartner:Null<Fighter> = null; // +288 背负/举起 (64 链搬运者侧)
	public var carriedBy:Fighter = null;   // +292 被举 (头顶 24px 同步 sub_417780)
	public var glueTo:Fighter = null;      // 73 挣脱期吸附引用 (+304 保留而 +292 已清, L15518-15520)
	public var victorySO:Bool = false;     // 81 姿势期 +212 (SO1 图库, resolveFrame 消费)
	public var liftTarget:Fighter = null;  // 64 动画期的待挂接目标 (tick>8 才转 holdPartner)
	public var mountTarget:Fighter = null; // 69/70 踩体目标 (+304 踩体借用)
	public var partnerTarget:Null<Fighter> = null; // +312 同队合体技伙伴引用 (82/85 合体目标)
	public var isCombineLeader:Bool = false;       // +320 合体发起者标志 (1=领队/发起, 0=被邀请跟随)
	public var combineAura:Int = -1;               // +4 合体气场槽相位 (0..400 往返脉冲; -1=无槽)
	public var combineAuraDir:Int = 1;             // 相位往返方向 (sub_43EF86 线性三角波)
	public var combineAuraStep:Int = 15;           // 槽步进 = 15+5×(+325/3) (sub_4211F5 创建参数)
	public var combineCount:Int = 0;               // +325 合体成功计数 (84 发射/84入场/85入场 递增, 加速下次气场)
	public var combineTarget:Fighter = null;       // 85 追踪段敌目标 (+312 复用; sub_466127 随机选取)
	public var combineTargetMark:Bool = false;     // 被 85 追踪标记 (+453 命中冷却族 — 防重复锁定)
	public var mateTarget:Fighter = null;          // 86 同伴投第二目标 (sub_464AC9 t1 索敌, 排除被持者)
	public var combineHidden:Bool = false;         // +176 隐身/闪烁 (85 跟随者追踪段隐身, 蓄力段 ph4/5 闪)
	public var steppedBy:Fighter = null;   // +296 被踩标记 (69 骑乘者在身上)
	public var stompLatch:Int = 0;         // +300 踩体加时一次性闩 (48 起身/复活清)
	public var lieExtCount:Int = 0;        // +472 倒地加时衰减计数 (sub_41F1A3, 上限 20)
	public var throwFrom:Fighter = null;   // +316 投掷来源 (136/137/138 首触撞击伤害 credit)
	public var holdWeapon:Bool = false;        // +480 持械
	public var heldWeapon:kd.core.WeaponEnt = null; // +480 指针 → 武器对象 (manager+7524 槽)
	public var catchTimer:Int = 0;             // +222 接击窗口 (L10801-10811: 空手按键置 3, 特技 0x85 置 6)
	public var throwWType:Int = 0;             // 143 出招时的武器类型快照 (C 帧梯按 +436 选套, 出手 tick +480 已清)

	// ---- 世界坐标 (定点: 100单位=1px) ----
	public var wx:Int = 12000;                 // +328 X
	public var wy:Int = 0;                     // +332 纵深 Y
	public var wz:Int = 0;                     // +336 高度 (向上为负)
	/** 每 tick 意图位移 (+340/+344/+348) */
	public var velX:Int = 0;
	public var velY:Int = 0;
	public var velZ:Int = 0;
	/** 减速量 (+352/+356, 每 tick 叠加到速度; 跑步衰减用) */
	public var decX:Int = 0;
	public var decY:Int = 0;
	/** 重力加速度 (+360, 加到 velZ; 普通跳=30) */
	public var gravity:Int = 0;
	/** 空中标志 (+392) */
	public var airborne:Bool = false;
	/** 外部位移缓冲 (+372/+376: 击退/传送带/空中漂移写入) */
	public var bufX:Int = 0;
	public var bufY:Int = 0;
	/** 渲染层平局决胜 (C +223: 受害持中 = 攻层±1, 释放后残留, wy 平局才生效) */
	public var layerOfs:Int = 0;
	/** 传送带动量交接: 上一 tick 所在格推力 (sub_4126CE 16795-16822 跨格换向补偿) */
	var conveyorPrev:Int = 0;
	/** 本 tick X 位移量 (C +372 字段在 Y 处理期仍持值 — 88 墙挡支 +436=(+372<0) 依此) */
	var tickMvx:Int = 0;
	/** 冰面位移滞后累积 (frictionB<100: 位移累积器朝目标速度渐进, 16850-16874) */
	var iceLagX:Int = 0;
	var iceLagY:Int = 0;
	/** 短跳判定: 起跳后已消耗减半 */
	var shortHopDone:Bool = false;

	public var lastDamage:Int = 0;             // 最近一次实伤 (伤害数字弹出用)
	public var score:Int = 0;                  // +580: 第四模式比赛得分 (sub_443E80 L38436)
	public var scoreDelta:Int = 0;             // +588: 本 tick 得分增量 (与 +580 同步写入, 每 tick 清零 L10376; HUD ShowPoint 触发源 L38578)
	public var pickups:Int = 0;                // +598: 道具拾取计数 (拾取效果 sub_41E5C9 累计; 状态25「道具奖」判定源)
	var scoreAcc:Int = 0;                      // +584: 50 桶累积分, |满 50| → ±1 点
	var scoreChain:Int = 0;                    // +593: 连段方向计数 (±, 攻防交替会折减得分效率)
	var scoreChainSum:Int = 0;                 // +594: 连段伤害累计
	var scoreChainTimer:Int = 0;               // +592: 每次结算置 60, 每 tick 衰减 (L11918)
	public var scoreRate:Int = 0;              // +596 = |chain*sum|+30, 每 tick 衰减, 归零 → chain/sum 清零 (L11920-11926)

	/** C sub_4234E6 (L23507-23556): 有符号得分写入 — 攻击方 +d / 受害方 −d。
	 *  +584 攒桶每 ±50 → +580/+588 ±1; 首段 (chain==0) 追加 v/10 直分;
	 *  +593/+594 连段方向/伤害衰减器 + +592=60; +596 = |chain*sum|+30。 */
	function addScore(v:Int) {
		var sgn = v > 0 ? 1 : (v < 0 ? -1 : 0);
		var f = 1000 - sgn * (50 * scoreChain + 2 * scoreChainSum);
		if( f <= 0 ) f = 1;
		var dv = Std.int(f * v / 100);
		if( dv == 0 ) dv = v < 0 ? -1 : (v > 0 ? 1 : 0); // C: a2==0 → v10=0 (L23519-23523)
		scoreAcc += dv;
		var q = Std.int(scoreAcc / 50);
		if( q != 0 ) {
			score += q;
			scoreDelta += q;
			if( scoreChain == 0 ) {
				var b = Std.int(v / 10);
				score += b;
				scoreDelta += b;
			}
			scoreChain += (v > 0 ? 1 : -1);
			scoreChainSum += v;
			scoreAcc %= 50;
			scoreChainTimer = 60;
		}
		var m = scoreChain * scoreChainSum;
		scoreRate = (m < 0 ? -m : m) + 30;
		if( scoreRate > 0xFFFF ) scoreRate = 0xFFFF;
	}

	/** C sub_41261C 记分部: 受害 −d (L16560 sub_4234E6(this,-d)) + 攻击 +d (L16572 sub_4234E6(from,+d));
	 *  地形/地板伤害 from=null → 仅受害方扣分 (C 传 a3=0)。 */
	inline function recordDamage(d:Int, ?from:Fighter) {
		lastDamage = d;
		if( d > 0 ) {
			addScore(-d);
			if( from != null && from != this ) from.addScore(d);
		}
	}
	public var rankMarker:Int = 0;             // 个人名次标记 (manager+13052+槽: 0=未定, 1..N=名次; L38448/L40933)
	public var facing:Int = 1;                 // 1 右 / -1 左 (C +424: 0=左 1=右)

	// ---- 战斗属性 ----
	public var hp:Int;
	public var maxHp:Int;
	public var stock:Int = 0;                  // HP 库存 (packed 高位, 原版显示于血条右侧)
	public var kiValue:Int = 0;                // word +600: DD 气条 0..300 (HUD 气条+等级字, sub_443E80 L38543)
	public var tauntId:Int = 0;                // byte +556: 挑衅/回应台词 id (1..3 玩家, 128..133 CPU)
	public var tauntTimer:Int = 0;             // byte +557: 台词 60 帧显示计时
	public var punch:Int = 0;
	public var kick:Int = 0;
	public var thw:Int = 0;
	public var weapon:Int = 0;                 // +508 武器攻击基数 (sub_41F380)
	public var wt:Int = 0;                     // +510 武器投基数 (sub_41F52F)
	public var agl:Int = 0;
	public var jmp:Int = 0;
	public var rev:Int = 0;                    // +518 りばーす
	public var def:Int = 0;
	public var faceId:Int = 0;                 // 自创角色也能带正确脸 (HUD/预览用)
	public var headId:Int = 0;
	public var name:String;
	public var charId:Int;                     // CharData 索引
	public var team:Int = 0;                   // 队伍
	public var playerIdx:Int = -1;             // -1 = CPU
	public var hasProfile:Bool = false;        // +168 故事档案来源标记 (回放快照字段)
	/** 已习得必杀指令 ID 列表 (C +520..522 三字节, sub_41BA53 查表; CharData.txt 列 15+) */
	public var specials:Array<Int> = [];

	// ---- 运行时状态 ----
	public var dead:Bool = false;              // 死亡链已入 (78/79/80, +177 同效); hp0 站立仍为 false
	public var koDone:Bool = false;            // KO 记账已发 (C sub_467E7D 仅 80 tick1 一次; hp0 反复受击不重复)
	public var dashFlag:Bool = false;          // +237 冲刺态标志 (L11458 起跑置 1; 急停 11419/待机 13141/挑发 13161/重置清; 142/170..198 伤害加成与 171..198 变体门)
	public var runTimer:Int = 0;               // +448 奔跑计时 (RUN t1 置 0 后每 tick ++; 仅 3/4/5/11/13 态清零, 走/跳/攻击间残留 → いだてん增益链)
	public var jumpType:Int = 0;               // +236: 1=地面垂直跳 2=地面带横跳 3=助跑/空中惯性跳 (L10970-10987)
	public var hitStop:Int = 0;                // +474 硬直 (冻结提交+物理)
	public var hitSlide:Bool = false;          // +475 冻结源于被击 (受害侧隔 tick 滑动标记, L12629/L12634)
	public var hitThisTick:Bool = false;       // +268 本 tick 被打过 (L12097 置/L10375 清, 交换判定用)
	public var machineRan:Bool = false;        // 本 tick 提交机是否推进 (冻结停机 L12652; memset/帧机随之停)
	public var invuln:Int = 0;                 // 无敌帧 (+177)
	public var invulnBlink:Bool = false;       // +177 期间渲染闪烁 (C 仅生成保护期 +176 闪; 85/反击飞行/S39 无敌不闪)
	public var drawOmit:Int = 0;               // +208 水面浸入截断像素 (KD.exe L18014-18015, 贴水面时为 8)
	public var guardHits:Int = 0;              // +221 防御累计 (阈值 def/8+5)
	public var koTick:Int = 0;
	public var chargeLevel:Int = 0;            // 蓄力档位 (ためパンチ 0..5, オーラパンチ 0..3)
	public var storedChargeLevel:Int = 0;      // 防御保存的蓄力档位 (ためパンチ/オーラパンチ)
	public var chargeTimer:Int = 0;            // 蓄力计时器
	public var aHoldTicks:Int = 0;             // +230 A 按住计数, 饱和 5 (0x14/0x15 蓄力门)
	public var bRelTicks:Int = 0;              // +231 B 松开连计 (≥2 = C ≤-2)
	public var cRelTicks:Int = 0;              // +232 C 松开连计
	public var bounceStunTimer:Int = 0;        // 擂台反弹保护计时 (防卡绳)
	public var damageCooldown:Int = 0;         // 伤害地面判定冷却
	/** 每次提交不同动作递增；Battle 用它 + 冷却 tick 将攻击窗口对同一目标限次。 */
	public var actionSerial:Int = 0;
	/** 原版动作参数 +436 (撞墙方向/抓投起手/反弹计数/翻滚方向)。 */
	public var stateArg0:Int = 0;
	/** 原版动作参数 +440 (起身移动纵向)。 */
	public var stateArg1:Int = 0;
	/** +470 起身倒计时 (44/45/46/47 每 tick -1, 归零起身; 攻击方追打可加时)。 */
	public var getupTimer:Int = 0;
	/** +471 可装填标志 (回合初始化=1; 装填后清 0, 起身完成再置 1)。 */
	public var getupArmed:Int = 1;
	/** +246 单发最大伤害记录 (+470 装填用, 12276-12281)。 */
	public var maxHitDamage:Int = 0;
	/** +558 霸体剩余次数 / +560 剩余伤害阈值 (sub_407756 12000-12008)。 */
	public var armorHits:Int = 0;
	public var armorDamage:Int = 0;
	/** +216 连击计量 (被连打累计伤害, 受击分级分派用; 窗口归零清空, 12085-12095)。 */
	public var comboMeter:Int = 0;
	/** +220 连击窗口 (字节, 命中时装 180, 每 tick 递减, 归零清 +216 并装填霸体, 11886-11903)。 */
	public var comboTimer:Int = 0;
	/** +238 空中跳计数 (7/8 tick1 自增, 落地清 0; 技 0x86 くうちゅうさっぽう 二段跳/空中跳取消门:
	 *  跳 tick8 +238==1&&技 → +400=1; TY3-125 tick1 ++238≤1&&技 → +400=1, L27093-27099)。 */
	public var airJumpCt:Int = 0;
	/** +250 纵深命中容差 px (出招入口公共段默认 5, 部分招覆盖; sub_4264B0, 13087)。 */
	public var attackDepth:Int = 5;
	/** +254 伤害模式 (sub_475290): 0=4×atk/def, 1=防御先/2, 2=dmg=atk 不除防。tick1 默认 0。 */
	public var dmgMode:Int = 0;
	public var noGuard:Bool = false; // +255==0 不可防御 (tick1 默认 1=可防 L13085; 88 入场/96 t60 写 0)
	/** +253 阵营命中模式 (提交清 0, L13079): 0=常规(同队受友伤开关控); 1=可击同队 (受害飞行体/弹体系
	 *  + 爆气/反弹 — 命中扫描 L40533-40547 放行, CPU 索敌 L50507 视作敌对); 2=绝不击同队 (仅 84 合体弹 L28270)。 */
	public var teamHit:Int = 0;
	/** +213 命中反应/演出覆盖 id (提交重置 -1, L13080): 命中包 a3+17 → 受方结算命中音走
	 *  系统 SE 表 dword_4B99FC[+213] 而非击飞类型 Hit01/02 (L12346-12357)。写点: 61/91/97/169=5(Hit02),
	 *  159/160/161=24(Hit04), 166=26(Hit05), 其余显式 -1。 */
	public var hitFx:Int = -1;
	/** +608 覆盖帧 (起身/ねたふり等)。>0 时落地取消技可从当前态打出 (v12)。 */
	public var overlayFrame:Int = 0;
	/** +308 冲刺抓 167 锚点 (sub_457731)。 */
	public var dashGrabAnchor:Fighter = null;
	/** 角色等级 (sub_41D84A L20930 等级成长, 默认 1) */
	public var level:Int = 1;

	// ---- 输入 ----
	public var input:kd.core.PlayerInput;
	public var brain:Null<CpuBrain> = null;

	/**
	 * packed HP 显示值 (sub_474EB0, u16 @ fighter+214) = 当前 HP word 原值:
	 *   高位 v25 = word/256 (库存), 低位 v26 = word%256 (血条 0..255 标度)。
	 * 初始化 +214 = +500 MaxHP 原值 (战斗 init sub_417763 → sub_41D61F 20728-20747, 无 min(255) — 旧记录有误);
	 * 扣血 sub_41261C 对整个 word 减 (16538-16541), 低字节不足向库存借位; KO 判定 word==0。
	 */
	public function packedHp():Int {
		return hp > 0 ? hp : 0;
	}

	// 输出
	public var sprite:kd.gfx.FighterSprite = null;
	public var flipped:Bool = false;           // 渲染朝向

	public function new() {
	}

	public function setChar(def:kd.parsers.Types.CharacterDef, idx:Int, styleBonus:Bool = true) {
		hitsGiven = hitsTaken = dashMoveBalance = jumpMoveBalance = 0;
		name = def.name;
		charId = idx;
		skinId = def.skinId;
		type = def.typeId;
		maxHp = def.hp;
		hp = def.hp;
		punch = def.punch;
		kick = def.kick;
		thw = def.thw;
		weapon = def.weapon;
		wt = def.wt;
		agl = def.agl;
		jmp = def.jmp;
		rev = def.rev;
		defense = def.def;
		faceId = def.faceId;
		headId = def.headId;
		specials = def.specials != null ? def.specials.copy() : [];
		morphOn = false; // C 角色重置清 +524 (L20272) — 数值由 def 重灌无需 morph 备份还原
		// 流派补正 (sub_41D84A 20901-20928): type0→P/K/T+5, 1→P+15, 2→K+15, 3→T+15; type4 → P/K/T+20+防+10。
		// 档案直灌角色 (故事玩家) 数值已定稿, 不重复补正 (C +168 分支不经此处)。
		if( styleBonus ) {
			switch( def.typeId ) {
				case 0: { punch += 5; kick += 5; thw += 5; }
				case 1: punch += 15;
				case 2: kick += 15;
				case 3: thw += 15;
				case 4: { punch += 20; kick += 20; thw += 20; defense += 10; }
				default:
			}
		}
	}

	/** Boss 体格补正 (sub_41D84A 20922-20928): BT3/4 → P/K/T+20, 防+10 (typeId==4 已在 setChar 计入, 不叠加) */
	public function applyBossBonus() {
		if( (bossType == 3 || bossType == 4) && type != 4 ) {
			punch += 20;
			kick += 20;
			thw += 20;
			defense += 10;
		}
	}

	/** 拥有特技判定 (sub_41BA53 20009: 逐项比对 +520..522 指令 ID 列表;
	 * 例外 (20015-20017): 流派4 (双截龙系 +195==4) 自动持有 0x00..0x0A/0x10/0x17; 变身期 +524 时 0x26 失效 */
	public var morphOn:Bool = false;           // +524
	var morphPunch:Int = 0;
	var morphKick:Int = 0;
	var morphThw:Int = 0;
	var morphWeapon:Int = 0;
	var morphWt:Int = 0;
	var morphAgl:Int = 0;
	var morphJmp:Int = 0;
	var morphDef:Int = 0;
	var morphRev:Int = 0;
	var morphFace:Int = 0;               // +528 变身前原脸备份 (HUD sub_420F74: +524 时读 +528)
	/** HUD 显示脸 (sub_420F74 L22527-22534): 变身中 (+524) 显示 +528 原脸, 场上精灵仍画 +190 变身脸 */
	public inline function hudFaceId():Int return morphOn ? morphFace : faceId;
	public function hasSkill(id:Int):Bool {
		if( morphOn && id == 0x26 ) return false;
		if( (charId == 52 || charId == 53 || bossType >= 3) && type == 4 ) return id <= 0x0A || id == 0x10 || id == 0x17;
		return specials.indexOf(id) >= 0;
	}

	// ---- 特技属性 getter (C 在 getter 内做被动加成: sub_41CB3B L20475 / sub_417924 L18295 / sub_41CA5F L20458 / sub_41D067 L20647) ----
	/** 低血增幅五档 ×100 (0x82/0x83 共用: sub_41CB3B L20475 <10→150 <20→140 <30→130 <40→120 <50→110) */
	public function lowHpMul():Int {
		if( maxHp <= 0 ) return 100;
		var r = Std.int(hp * 100 / maxHp);
		return r < 10 ? 150 : r < 20 ? 140 : r < 30 ? 130 : r < 40 ? 120 : r < 50 ? 110 : 100;
	}
	/** 特技 0x8C うみんちゅ: 水地形 (terrainType == 11) 全属性加成 (拳踢投武+Lv+15, 敏跳防+Lv+10) */
	inline function waterBonus(isMajor:Bool):Int {
		return (hasSkill(0x8C) && terrainType == 11) ? (level + (isMajor ? 15 : 10)) : 0;
	}
	public function punchVal():Int return (hasSkill(0x82) ? Std.int(punch * lowHpMul() / 100) : punch) + waterBonus(true);
	public function kickVal():Int return (hasSkill(0x82) ? Std.int(kick * lowHpMul() / 100) : kick) + waterBonus(true);
	public function thwVal():Int return (hasSkill(0x82) ? Std.int(thw * lowHpMul() / 100) : thw) + waterBonus(true);
	public function weaponVal():Int return (hasSkill(0x82) ? Std.int(weapon * lowHpMul() / 100) : weapon) + waterBonus(true);
	public function wtVal():Int return (hasSkill(0x82) ? Std.int(wt * lowHpMul() / 100) : wt) + waterBonus(true);
	/** 敏捷 (0x84 いだてん L20458: floor(agl×1.25)×(1+runTimer/180) — +448 奔跑计时线性增益,
	 *  仅 3/4/5/11/13 态清零 → 跑后残留增益保留到回待机, 180 tick 达 2.5×, 无上限) */
	public function aglVal():Int {
		var v = agl;
		if( hasSkill(0x84) ) {
			var b = Std.int(v * 1.25);
			v = b + Std.int(runTimer * b / 180);
		}
		return v + waterBonus(false);
	}
	/** 跳力 (0x86 くうちゅうさっぽう ×3/2; 连跳 +238 门未核) */
	public function jmpVal():Int return (hasSkill(0x86) ? Std.int(jmp * 3 / 2) : jmp) + waterBonus(false);
	/** 防御 (0x83 そこぢから低血增幅) */
	public function defVal():Int return (hasSkill(0x83) ? Std.int(defense * lowHpMul() / 100) : defense) + waterBonus(false);

	public var defense:Int = 0;
	public var terrainType:Int = 0;

	// ---------- 像素访问器 (战斗外部的既有代码按 px 读坐标) ----------
	/** 世界 X (像素) */
	public var x(get, set):Float;
	inline function get_x():Float return wx / 100.0;
	inline function set_x(v:Float):Float { wx = Std.int(v * 100); return v; }
	/** 纵深 Y (像素; 行数*8 内) */
	public var y(get, set):Float;
	inline function get_y():Float return wy / 100.0;
	inline function set_y(v:Float):Float { wy = Std.int(v * 100); return v; }
	/** 距最后落脚层的高度 (px, 向上为正) */
	public function liftPx():Float return -(wz + groundRefPx * 100) / 100.0;
	/** 最后落脚的地面高度缓存 (px; 吸附/走层更新) */
	public var groundRefPx:Int = 0;

	// ================= 属性换算 (原版字面公式, sub_402C05/sub_41CA5F/sub_41D067) =================
	/** 敏捷 → 行走速度: W = max(50, SPD+5)；SPD 走 getter（0x84 只在跑、0x8C 水中） */
	public inline function walkV():Int {
		return Std.int(Math.max(50, aglVal() + 5));
	}
	/** 敏捷 → 冲刺/奔跑速度: D = max(50, 3*SPD+20) */
	public inline function runV():Int {
		return Std.int(Math.max(50, aglVal() * 3 + 20));
	}
	/** 跳跃力 → 起跳初速: vz = -(405 + trunc(3*JMP/2))；JMP 走 getter（0x86 ×1.5） */
	public inline function jumpVz():Int {
		return -(405 + Std.int(jmpVal() * 3 / 2));
	}
	public inline function isDown():Bool {
		return (actionId >= Aids.HELD_FRONT && actionId <= Aids.HELD_SIDE2)
			|| actionId == Aids.DOWN || actionId == Aids.DOWN2;
	}

	// ================= 状态机 (sub_402C05 输入/意图阶段) =================

	public function tick() {
		// C sub_402C05 对死体无 dead 门: 状态机/物理/+474 冻结倒数照常运转, 死体才能完成
		// 受击链落地 → 44..47 → 78/79 (39333 仅停 AI 索敌; 78/79 tick3 置 +177 拒操作)。
		// 旧复刻在此整段 return → 死体冻结在最后受击态 (+474 永不清零), 2026-09 勘误。
		if( invuln > 0 && hitStop <= 0 && actionId != Aids.COMBINE_ATTACK ) invuln--;
		if( damageCooldown > 0 ) damageCooldown--;
		if( tauntTimer > 0 && --tauntTimer == 0 ) tauntId = 0; // +557 归零清 +556 (L11913-11916) — 邀请门复开
		if( bounceStunTimer > 0 ) bounceStunTimer--;
		// 合体气场槽 (sub_43EF86): 特效实体独立于状态机 — 线性三角波每 tick 累加弹回;
		// 存活门 (L35884-35930): owner.+288≠0(举人中) ‖ owner.AID==82 — 离态下一个特效 tick 即清
		if( combineAura >= 0 ) {
			if( actionId != Aids.COMBINE_WAIT && holdPartner == null ) combineAura = -1;
			else {
				combineAura += combineAuraDir * combineAuraStep;
				if( combineAura >= 400 ) { combineAura = 400; combineAuraDir = -1; }
				else if( combineAura <= 0 ) { combineAura = 0; combineAuraDir = 1; }
			}
		}
		// +474 命中冻结 (sub_402C05 入口 10378-10385): 倒数在输入阶段头部进行, 未归零时
		// AI 决策/输入读取/动作分派整段 return — 命中反应 +432 pending 因此不会被下一 tick 的
		// 走动/攻击指令覆盖 (站立受击偶发显示走动动画的根因); 归 0 清 +475 后放行该 tick 分派
		if( hitStop > 0 ) {
			// +475 滑动是纯绘制抖动 (sub_40230C 10112-10113 画前 +328±100 按朝向偏移, 10279-10280 画后还原),
			// 不写模拟坐标 — 直写会绕过 X 阻挡落进高格, 下一 tick 贴地吸附把身体瞬拉上高地 (受击瞬移根因)
			hitStop--;
			if( hitStop == 0 ) hitSlide = false; // L10383-10384 归 0 清 +475
			if( hitStop > 0 ) return;
		}
		// pending 已排队 (抓捕写受害 59/60 / 命中反应 / 落地分派写 +432) → 本 tick 输入/AI 分派整段跳过
		// (sub_402C05 原则, 10378-10385 冻结门同源: 反应 pending 不得被走动/攻击指令覆盖)。
		// 缺此则 grab() 写入的受害 pending 被其同 tick 输入分派覆盖 → 喘气目标永进不了被持态, 被投时保持喘气帧
		if( subActionId != actionId ) return;
		// 防御退出块 (sub_402C05 10790-10800) 无死亡门 — 死体照常运转: 人类按实键判定,
		// CPU 虚拟键寄存器停写自减归 0 (L10423-10431/18756-18760) 视作松键。缺此则防御中
		// 被磨死(+214 chip damage/4)的尸体会永久钉在 77 态, 无人能再命中它 → 战斗永不终局。
		if( (dead || hp <= 0) && actionId == Aids.GUARD ) {
			var deadHoldGuard = brain == null && input != null
				&& (input.cDown || ((input.aDown || input.bDown) && kd.core.Config.attackButtonGuard));
			if( !deadHoldGuard && velX == 0
				&& (!kd.core.Config.attackButtonGuard || animTick > 18) )
				setState(Aids.IDLE);
			return;
		}
	// 死亡链 (78/79/80, +177 同效) 不接受输入/AI/连击计量; hp0 站立是 C 边缘活跃态, 照常输入
	if( dead ) return;
		if( brain != null && !kd.core.Battle.inputLock ) {
			if( input == null ) input = new kd.core.PlayerInput(-1);
			brain.tick();
		}
		// 连击窗口衰减 (sub_402C05 尾 11886-11903): 位于冻结门之后 — 冻结期随分派一起暂停
		if( comboTimer > 0 ) {
			comboTimer--;
			if( comboTimer == 0 ) {
				comboMeter = 0;
				if( hasSkill(0x80) ) { armorHits = 5; armorDamage = 30; }
				else if( hasSkill(0x81) ) { armorHits = 8; armorDamage = 50; }
			}
		}
		scoreDelta = 0; // +588 每 tick 清零 (L10376) — 本 tick 内的伤害结算经 addScore 重新写入
		// 得分链衰减 (sub_402C05 L11918-11926): +592 每tick-1; +596 每tick-1, 归零时 +593/+594 清零
		if( scoreChainTimer > 0 ) scoreChainTimer--;
		if( scoreRate > 0 && --scoreRate == 0 ) { scoreChain = 0; scoreChainSum = 0; }
		if( input == null ) return;

		// 蓄力门计数 (C L11106-11130 读 +230/+231/+232): +230 A按住饱和5;
		// +231/+232 松开侧连计 (≤-2 即松 ≥2t) — 每 tick 由电平推导, 人机同径, 不限 canAttack
		if( input.aDown ) { if( aHoldTicks < 5 ) aHoldTicks++; } else aHoldTicks = 0;
		bRelTicks = input.bDown ? 0 : bRelTicks + 1;
		cRelTicks = input.cDown ? 0 : cRelTicks + 1;

		// 合体技邀请 (sub_402C05 10559-10597): byte_4B99C8 && Select按住(v65=+235>0)
		//   && (A新按窗 v59=0<+230<5 ‖ B窗 v55=0<+231<5 ‖ C按住 v53=+232>0) && +556==0
		//   → +556=1/2/3 + +557=60 + SE + sub_46622B 邀请; 消费 = 关按键窗 (+230/+231=5,
		//   v59&&v55 再关合键 +233, v59&&v48 关 +234)。人类走 Select 按住电平每 tick 判
		//   (按住期内 A/B 落窗即邀); CPU 沿用脑写 pressedSelect 边沿 + aDown/bDown/cDown 近似。
		//   C 无「Select 单按随机挑衅」路径 — +556 的玩家写点仅此块 (L10563-10571)。
		var selHeld = brain == null ? input.selectDown : input.pressedSelect;
		if( selHeld ) {
			var aWin = brain == null ? input.aWindowed() : input.aDown;
			var bWin = brain == null ? input.bWindowed() : input.bDown;
			var cHold = input.cDown;
			// C 生存 (+116==3, 复刻 mode 2) 入口强制 byte_4B99C8=0 (L41713) — 全合体邀请禁用;
			// 七面楚歌 (mode 4, 快速対戦系) 同式强制关 (L41672)
			if( (battle != null ? battle.comboMove : kd.core.Config.comboMove) && (battle == null || (battle.mode != 4 && battle.mode != 2))
				&& (aWin || bWin || cHold) && tauntId == 0 ) {
				var kind = aWin ? 1 : (bWin ? 2 : 3);
				taunt(kind);
				if( battle != null ) battle.inviteCombine(this, kind);
				// 消费 (10573-10580): +230/+231=5 关窗; v59&&v55 → +233=5 (两窗已关等价);
				// v59&&v48 → +234=5 (T5 合键 → C 侧同窗也关)
				if( aWin ) input.closeWindowA();
				if( bWin ) input.closeWindowB();
				if( aWin && input.cWindowed() ) input.closeWindowC();
				input.pressedA = input.pressedB = input.pressedC = false;
				if( brain != null ) input.aDown = input.bDown = false;
			}
		}

		// 被同队举起: 仅站立起身之后允许跳离 (10997-11003, 倒地 44..47 / 起身 48..49 禁跳)
		if( carriedBy != null ) {
			if( input != null && !isDown() && actionId != Aids.GETUP && actionId != Aids.GETUP_MOVE )
				tryJump((input.right ? 1 : 0) - (input.left ? 1 : 0), (input.down ? 1 : 0) - (input.up ? 1 : 0));
			return;
		}

		// +222 接击窗武装 (sub_402C05 L10801-10811): !+188 && !+304(链接) && !+480(空手)
		//   && (v59‖v55 新按窗) && +428∈{3..8} → +222=3, 特技 0x85 ドッジテク +3=6 (每 tick 递减 L11904)。
		//   人类 = 键计数新按窗 (+230/+231 按住 1..4 tick, aWindowed); CPU = 虚拟键电平
		//   (L10411-10412: 无新按窗, 按住期间恒视为新按)。武装先于其后的攻击/拾取分派 — 与当 tick
		//   是否出招无关; AID∉{3..8} (奔跑 10/攻击态/被抓) 按键不武装。旧版挂在 attack() → 任意
		//   出招/续招都武装, 等效「按住即永续接击」— 已按 C 锚点勘正回分派层。
		if( bossType == 0 && holding == null && heldBy == null && holdPartner == null && !holdWeapon
			&& actionId >= Aids.IDLE && actionId <= Aids.DASH ) {
			var armCatch = brain != null ? (input.aDown || input.bDown)
				: (input.aWindowed() || input.bWindowed());
			if( armCatch ) catchTimer = hasSkill(0x85) ? 6 : 3;
		}

		// 拾取改由 tryPickup() 攻击键按压窗驱动 (10814-10821), 不再踩上自动捡

	switch( actionId ) {
			case Aids.IDLE, Aids.IDLE_WINK, Aids.IDLE_LOOK:
				if( !airborne ) {
					handleGroundInput(true);
				} else airControl();
		case Aids.WALK:
			if( !airborne ) {
				handleGroundInput(true);
			} else airControl();
			case Aids.COMBINE_WAIT: // 82: A→85 合体绝招 / B→取消 (C 键计数窗或 CPU 直写)
				if( input.pressedA || (brain == null && input.aWindowed()) || (brain != null && input.aDown) ) punchAttack();
				else if( input.pressedB || (brain == null && input.bWindowed()) || (brain != null && input.bDown) ) kickAttack();
			case Aids.SUKURYU2: // 188 すくりゅうII (0x36): C v62=188→10 映射仅限三处 —
				//   +308 搜 (L10839 v62==10, 闩仍活时可 167); 拳/踢树 v62 (L11300/L11800 → 126 系/125);
				//   0x36 再派生与奔跑维持门都是裸 +428==10 — 188 期间不自续也不重写 velX
				if( input.dashLatched && !holdWeapon && holdPartner == null && battle != null && hasSkill(0x19) ) {
					var a167 = battle.findDashGrabTarget(this);
					if( a167 != null ) { dashGrabAnchor = a167; attack(Aids.DASH_GRAB); return; }
				}
				if( airborne ) airControl();
				else {
					var both = (input.pressedA && input.bDown) || (input.pressedB && input.aDown);
					if( both ) tryJump(facing, 0);
					else if( input.pressedA ) punchAttack();
					else if( input.pressedB ) kickAttack(); // v62=10 → !0x16 ⇒ 125 (L11800)
				}
			case Aids.RUN: // 10: 地面奔跑 / 空中腾空循环 (同 ID 双义, 与原版一致)
				if( animTick == 1 ) runTimer = 0; // +448 (L13431-13433): 入跑清 0 每 tick ++
				runTimer++;
				// +416==255 闩消费 (L10837-10844 +308 先搜; L11083-11091 0x36→188 写 +432;
				// 未触发 188 时 L11092-11095 +308≠0 → 167) — 双击后松开当 tick 闩仍 255 → 次 tick 触发;
				// 按住方向闩落回 1 不触发; 空中循环 (同 AID10) 同门
				if( input.dashLatched && !holdWeapon && holdPartner == null ) {
					// 0x36→188 命中即 goto LABEL_921, 跳过 L11092 的 +308→167 (两技兼有时 188 优先)
					if( hasSkill(0x36) ) { setState(Aids.SUKURYU2); return; } // +432=188
					if( battle != null && hasSkill(0x19) ) {
						var anchor167 = battle.findDashGrabTarget(this);
						if( anchor167 != null ) {
							dashGrabAnchor = anchor167;
							attack(Aids.DASH_GRAB);
							return;
						}
					}
				}
				if( airborne ) {
					airControl();
				} else {
					if( tryPickup() ) return; // 拾取块 10814 在奔跑维持 11415 之前 (奔跑中 C 键臂)
					if( tryChargePunch() ) return; // +404=1 (L12809-12818 组) — 奔跑中蓄力门同样成立
					if( !holdWeapon && holding == null && heldBy == null && holdPartner == null && carriedBy == null && battle != null ) {
						var panting = battle.findPantingTarget(this);
						if( panting != null ) {
							dashFlag = false;
							holdPending = panting;
							velX = velY = velZ = 0;
							return;
						}
					}
					// 原版 11421-11437: 维持分支不要求按住方向 —— 松开方向继续奔跑,
					// 只有 反向输入/攻击/跳跃/撞墙 能结束奔跑
					var d = runV();
					var back = (facing > 0 && input.left) || (facing < 0 && input.right);
					if( back ) {
						// 按反向 → 急停 AID11 (原版 11415-11420): 不清任何速度字段, 保留滑行; +237 清 0 (11419)
						dashFlag = false;
						setState(Aids.LAND);
					} else {
						var dy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
						velX = d * facing;
						velY = Std.int(d * dy / 3);
						// 原版 +352 = +340/-30 每 tick 重写 (随速度方向取反, 只作为急停继承字段)
						decX = -Std.int(velX / 30);
						decY = velY > 0 ? -Std.int(velY / 30) : (velY < 0 ? Std.int(-velY / 30) : 0);
						// 冲刺中的起跳与攻击分支
						var both = (input.pressedA && input.bDown) || (input.pressedB && input.aDown);
						if( both ) {
							tryJump(facing, 0);
						} else if( input.pressedA ) {
							punchAttack(); // 奔跑拳 (特技 0x17/0x18/0x28/0x35 升级)
						} else if( input.pressedB ) {
							kickAttack(); // 奔跑踢
						}
					}
				}
			case Aids.TAKEOFF, Aids.DASH: // 7/8 跳 空中段 (8=助跑惯性跳, 落地分派 → 50)
				momentumJumpDecay();
				// 空中杀法二段跳 (sub_4097FE case7/8 13286-13289/13346-13349): tick8 +238==1 && 技0x86
				// → +400=1 起跳使能恢复 (再跳入场 ++238→2 不再回写 → 仅二段)。
				// 必须先于 airControlLite 判定 — C 跳门 (sub_402C05) 先于攻击分支,
				// 否则 pressedA 被空中拳吃掉, 二段跳永远到不了
				var dj = animTick >= 8 && airJumpCt == 1 && hasSkill(0x86) && input != null
					&& ((input.pressedA && input.bDown) || (input.pressedB && input.aDown));
				var jumped = false;
				if( dj ) {
					var jdx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
					var jdy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
					tryJump(jdx, jdy);
					jumped = subActionId != actionId;
				}
				if( !jumped ) airControlLite();
			case Aids.STOMP_STAND: // 69 骑乘中攻击键 (12884-12896 使能组: 仅 +404)
				// C L10917-10923: 上键退出 69 → 6 行走 (解除吸附)
				if( input != null && input.up && !input.down ) {
					if( mountTarget != null ) { mountTarget.steppedBy = null; mountTarget = null; }
					setState(Aids.WALK);
					return;
				}
				var pressA = input != null && (input.pressedA || input.recentA);
				var pressB = input != null && (input.pressedB || input.recentB);
				if( pressB ) {
					if( input != null ) input.consumeB();
					if( hasSkill(0x2A) || hasSkill(42) ) attack(Aids.ACTION_STOMP_RAPID); // 0x2A マッハきうきう (KD.exe.c L11633)
					else attack(Aids.MOUNT_JUMP);
				} else if( pressA ) {
					if( input != null ) input.consumeA();
					setState(Aids.STOMP_HIT); // 拳树 11230-11234
				}
			case Aids.GUARD:
				// 防御中可抓 (L10777 门不排除 77; 77 态 +408=(tick<4&&!+392), L538): J 新按窗 + L 按住 → 抓
				if( input != null && animTick < 4 && (input.recentA || input.pressedA) && input.cDown && !airborne ) {
					grab();
					return;
				}
				var holdGuard = input.cDown
					|| ((input.aDown || input.bDown) && kd.core.Config.attackButtonGuard);
				// 緊急回避 (原版手册/change.html「５発以上の攻撃をガードしている時、十字キーの左右上下を
				// 入力すると、完全無敵な緊急回避」; C 分派树 L11492-11596 的 else 支): 防御中且 +221>=5
				// (= guardHits) 且输入方向 → +436/+440 = 方向, +432 = 26 (前滚受身)。
				// 该支的进入条件正是走路支 F 的取反: (v61||v58) && !+392 && !+480 &&
				// (+428==77 && +221>=5 || +608>0 && !v53) —— 复刻取「防御态 + 已格挡 5 次 + 有方向」。
				if( input != null && guardHits >= 5 && !airborne && !holdWeapon ) {
					var dx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
					var dy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
					if( dx != 0 || dy != 0 ) {
						stateArg0 = dx; // +436 = v61
						stateArg1 = dy; // +440 = v58
						setState(Aids.EVADE_ROLL);
						return;
					}
				}
				// 10790-10800: 退出 = 防御键计时器≤0 且 vx==0 (滑行/移动中松键维持防御);
				// AttackButtonGuard 开启时另需 +444>18 最短驻留。去向 4/50, 复刻就近回待机
				if( !holdGuard && velX == 0
					&& (!kd.core.Config.attackButtonGuard || animTick > 18) )
					setState(Aids.IDLE);
			case Aids.EVADE_ROLL: // 26 緊急回避/前滚受身 (case 0x1A L15815-15849)
				// 位移 +372=500×+436 / +376=180×+440 每 tick 重写 (滚出后仍按方向滑行);
				// 出口条件: (tick>=20 && +440==0) ‖ (tick>=12 && +440!=0) → 帧 24 + 清 +340/+344;
				// (tick>=24 && +440==0) ‖ (tick>=14 && +440!=0) → +432=4 回待机。帧在 resolveFrame 动态取。
				if( animTick == 1 ) kd.res.SoundBank.playSe("Sliding"); // dword_4B9A18 (15818)
				if( (animTick >= 20 && stateArg1 == 0) || (animTick >= 12 && stateArg1 != 0) ) {
					velX = 0; // +340=0
					velY = 0; // +344=0
				} else {
					bufX = 500 * stateArg0; // +372
					bufY = 180 * stateArg1; // +376
				}
				if( (animTick >= 24 && stateArg1 == 0) || (animTick >= 14 && stateArg1 != 0) ) {
					stateArg1 = 0;
					setState(Aids.IDLE); // +432=4
				}
			case Aids.HIT2: // 13 落地硬直/蹲姿 (持续 6 ticks; L13395-13413, L11108-11140, L11389-11404)
				if( !airborne ) {
					// C sub_402C05 L10626-10637: AID 12/13 提交置 +412=1 (sub_409273 L12820-12828) →
					// 朝向镜像 — 按住方向即改 +424 (不改移动), v61==0 保持; 先于取消门 (L10911)
					// 使落地取消 A/B 特技按此时朝向发射 (+340=±spd×(+424−(+424==0)))
					if( input != null ) {
						var mdx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
						if( mdx != 0 ) facing = mdx;
					}
					if( animTick >= 1 && input != null ) {
						var pressA = input.pressedA || input.recentA;
						var pressB = input.pressedB || input.recentB;
						var both = (pressA && (input.bDown || pressB))
							|| (pressB && (input.aDown || pressA));
						if( both ) {
							tryJump(facing, 0);
						} else if( animTick >= 2 && pressA ) { // 取消窗 +444≥2
							input.consumeA();
							punchAttack();
						} else if( animTick >= 2 && pressB ) {
							input.consumeB();
							kickAttack();
						} else if( animTick >= 5 && (input.left || input.right || input.up || input.down) ) {
							var dx = input.left ? -1 : (input.right ? 1 : 0);
							if( dx != 0 && input.dashed ) {
								startRun(dx);
							} else {
								setState(Aids.WALK);
							}
						}
					}
					if( animTick > 6 ) setState(Aids.IDLE_WINK);
				}
			case Aids.AIR_DASH_KICK: // 131: 斜坡滑铲 (KD.exe.c L27340-27361)
				// 每 tick: +240=拳×1.5 (sub_41CB3B(1)·1.5→sub_41F169) / +248=1(hitType 表同值) / +212=0 / +204=54(seq) / +213=-1
				projAtk = Std.int(punchVal() * 1.5);
				specialOverlay = false;
				hitFx = -1;
				if( animTick == 1 ) {
					if( battle != null ) battle.clearHitMarks(this); // memset +453/+461
					kd.res.SoundBank.playSe("Sliding"); // dword_4B9A18 (L27353); +257=1 无字段
				}
				if( input != null ) {
					var both = (input.pressedA && input.bDown) || (input.pressedB && input.aDown);
					if( both ) {
						tryJump(facing, 0);
						return;
					}
				}
				if( animTick > 30 ) setState(Aids.IDLE_WINK); // +432=4/+444=0 (L27355-27360)
			case Aids.GRAB1, Aids.GRAB2: // 50/51 落地缓冲: tick≥5 输入使能 (C tick==5 置 +412/+404)
				if( animTick >= 5 && !airborne ) handleGroundInput(true);
			case Aids.HOLD_FRONT, Aids.HOLD_BACK, Aids.HOLD_CARRY:
				// 持人输入 (11177-11183/11613-11620/11481-11492): A=骑乘/投技, B=摇耍, 方向=举头顶 (仅 53/56)
				if( holding == null ) {
					// 目标已脱离 → tickState 配对检查兜底释放
			} else if( input.pressedA ) {
				var rep = throwSkillReplace();
				grab258 = actionId == Aids.HOLD_FRONT ? 1 : 0; // 11296: 52→57 =1; 11382: 53/56→58 =0
				if( rep != null ) {
					setState(rep.atk);            // 技能替换默认投 (11386 同链)
					holdTransition(rep.vic);
				} else if( actionId == Aids.HOLD_FRONT ) {
					setState(Aids.GRAB_MOUNT); // 52→57 (+258=1)
					holdTransition(Aids.HELD_AIR); // 受害 54→59 配对 (骑乘)
				} else {
					setState(Aids.THROW_HOLDON);   // 53/56→58
					holdTransition(Aids.HELD_GROUND); // 受害 55→60 配对 (投技)
				}
			} else if( input.pressedB ) {
					setState(actionId == Aids.HOLD_FRONT ? Aids.SHOCK1 : Aids.SHOCK2); // B=62/63 摇耍
				} else {
					var hdx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
					var hdy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
					if( actionId == Aids.HOLD_CARRY ) {
						if( hdx == 0 && hdy == 0 ) setState(Aids.HOLD_BACK); // 松开方向回 53 (10936-10940)
						else {
							velX = walkV() * hdx; // 搬运速度 (sub_4224A7×方向)
							velY = Std.int(walkV() * hdy * 7 / 10); // C 11488: 7×walkV×dy/10 (旧 /3 偏差)
						}
					} else if( actionId == Aids.HOLD_BACK && (hdx != 0 || hdy != 0) ) {
						setState(Aids.HOLD_CARRY); // 方向 → 56 举头顶 (11485)
					}
				}
			case Aids.HIT_BEND: // 15 弯腰硬直: 上双击+特技0x27 → 96 起身爆气 (sub_402C05 L11055-11061)
				if( input.dashUp && hasSkill(0x27) ) {
					input.consumeDash();
					attack(Aids.STUN_BURST);
				}
			default:
				// 受击/空中/出招/倒地等无输入态 (计时退出在 tickState)
		}
		// C 11929-11944: after input dispatch, before commit; frozen ticks never reach here.
		if( actionId > 83 && animTick == 1 ) {
			dashMoveBalance += dashFlag ? 1 : -1;
			jumpMoveBalance += airborne && jumpType != 0 ? 1 : -1;
		}
	}

	// ================= 提交管线 (sub_408F50 12648-12681) =================

	/**
	 * 每逻辑 tick 在全部 Fighter.tick() 之后、physics() 之前调用:
	 * hitStop(+474) 冻结; pending 提交 (animTick=1 + 入口初始化) 或 animTick++;
	 * 逐帧翻转 (turns); tickState 计时退出; 链式提交 (sub_408F50 while 语义)。
	 */
	public function commitState() {
		// 死亡跳过输入阶段 (tick() 提前返回) 但状态机照常推进: 78/79 闪烁 80 tick → 80 消滅 (15853-15872)
		// +474 倒数已移至 tick() 输入阶段头部 (sub_402C05 入口 10378-10385);
		// 冻结只停「无 pending 时的 tick 前进」(sub_408F50 L12652) — pending 提交在 else 支 (L12672) 不受冻:
		// 命中当 tick 受击态即提交并停在 tick1, 冻结束再推进
		var frozen = hitStop > 0;
		hitThisTick = false; // +268 单 tick 标记 (L10375 清, L12097 置) — 本 tick 命中阶段再置位
		machineRan = false;
		if( subActionId != actionId ) {
			if( subActionId != Aids.IDLE ) overlayFrame = 0; // L12677: 新态且 AID≠3 清 +608
			actionId = subActionId;
			animTick = 1;   // 原版提交置 +444=1 (非 0), 同 tick 重入帧索引器
			onEnterState();
			machineRan = true; // 提交当 tick 段机/帧机照跑 (L12672-12676)
		} else {
			if( frozen ) return; // +474: 冻结帧推进 — 物理同 tick 冻结 (physics 检查)
			animTick++;
			machineRan = true;
		}
		applyTurns();
		tickState();
		if( subActionId != actionId ) {
			// 链式提交 (计时退出与翻转同 tick 生效, 如 166@26 先翻转后退出)
			actionId = subActionId;
			animTick = 1;
			onEnterState();
			applyTurns();
			// 链入态的 tick1 逻辑同 tick 补跑 (C 下一 tick 以 +444=1 处理新态; 链式压缩后若不补跑,
			// 44→48 的起身方向判定等只在 tk1 执行的逻辑将永远丢失)
			tickState();
		}
		// sub_4097FE 帧索引器属于提交管线: 每逻辑 tick 计算 +204/+212 (攻击判定读帧矩形;
		// headless 无渲染也必须有帧 — 渲染侧 BattleScene 的重复调用幂等)
		resolveFrame();
	}

	/** 状态中途翻转朝向 (C 帧索引器内 +424 = (+424==0) 取反, SeqDef.turns; 持久到状态外) */
	inline function applyTurns() {
		var sd = SeqTable.defOf(actionId, type);
		if( sd != null && sd.turns.length > 0 && sd.turns.indexOf(animTick) >= 0 ) facing = -facing;
	}

	function tickState() FighterStates.tickState(this);

	function strikeTickTail() FighterStates.strikeTickTail(this);

	/**
	 * +253 阵营命中模式入场重写组 (受害飞行体/反弹系 tick1 写点): 17/23/24/25 共尾块@15035
	 *   61@14911 88@28657 89+135 共 case@28002 112@32007 114@32473 118@33504 122@33865
	 *   136/137/138@28042-28129 140@28105 141@28129 169@31261 178@31598 → 1 可击同队;
	 *   84@28270 → 2 绝不击同队; 96 的 +253=1 在 t60 块 (L31742) 非入场。
	 *   setStateHard 直写路径同用 (旁路 onEnterState)。
	 */
	public static function teamHitOf(aid:Int):Int {
		return switch( aid ) {
			// +253=1 受害飞行体组 (C 写点: 17/23/24/25 共尾块 L15035; 89+135 共 case L28002;
			// 136/137/138/140/141 L28042-28129; 88@28657 112@32007 114@32473 118/122@33504/33865;
			// 169@31261 178@31598; 96 另在 tick60 内联写)
			case Aids.SPIN_DOWN, Aids.ROLL4, Aids.ROLL5, Aids.ROLL6,
				Aids.HIT_GUARD, Aids.MATE_FLY, Aids.COUNTER_VICTIM,
				Aids.VICTIM_KUBIKARI_LAND, Aids.VICTIM_SPIN, Aids.VICTIM_OVERHEAD,
				Aids.CONVULSE, Aids.CONVULSE2, Aids.CANNON_FLIGHT, Aids.CANNON_FLIGHT2,
				Aids.BODY_PROJECTILE, Aids.HUMAN_TORPEDO, 136, 137, 138: 1;
			case Aids.COMBINE_FLY: 2;
			default: 0;
		};
	}

	function onEnterState() FighterStates.onEnterState(this);

	function loadGetupTimer() FighterStates.loadGetupTimer(this);

	// ---------- 地面输入处理 (对应 sub_402C05 行走分支 v61/v58 → +340/+344) ----------

	function handleGroundInput(canAttack:Bool) {
		var inp = input;
		if( inp == null ) return;
		var dx = (inp.right ? 1 : 0) - (inp.left ? 1 : 0);
		var dy = (inp.down ? 1 : 0) - (inp.up ? 1 : 0);

		// A+B 同按 → 跳 (P+K 同时按下, 原版唯一起跳方式)
		tryJump(dx, dy);
		if( airborne ) return;

		// C v54 (L10724-10741) → 131 (L11062-11068): +419==255 && !+392 && +404 && !+304 && !+292
		//   && !+480 && +428!=69 && 面朝下坡格 — v54 无 +288 检查
		if( inp.dashDown && holding == null && carriedBy == null && !holdWeapon && actionId != Aids.STOMP_STAND
			&& battle != null && battle.map != null && battle.map.isSlopeFacingDown(wx, wy, facing) ) {
			inp.consumeDash();
			velX = 300 * facing - (facing == 0 ? 300 : 0); // +372 = 300·f − 300·(f==0): f=0 亦 -300
			decX = Std.int(velX / -30);                    // +352 = +372/-30 (派发只写 +372/+352, +344/+356 不动)
			setState(Aids.AIR_DASH_KICK); // +444=0; Sliding SE 在其 tick1 (L27353)
			return;
		}
		// C 177 (L11070-11081): (!+304‖+428∈{3,4,5}) && +419==255 && 0x23 && +404 && !+288 && !+480
		if( inp.dashDown && (holding == null || actionId == Aids.IDLE || actionId == Aids.IDLE_WINK || actionId == Aids.IDLE_LOOK)
			&& hasSkill(0x23) && holdPartner == null && !holdWeapon ) {
			inp.consumeDash();
			attack(Aids.UPDOWN_KICK);
			return;
		}

		// C 方向链 (L11405 `!v55‖!+404` 内 else-if): 本 tick 有 A/B 按下时按键树先消费, 整链不进。
		//   链序: 奔跑起动 10 (L11439) → 94 (L11464) → walk+合体/喘气/踩体 回落 (L11492+)
		if( !inp.pressedA && !inp.pressedB ) {
			// 奔跑起动: v61==sign(+417) && +416==255 && +396 && !+292 → 10
			//   (+396≈地面 3/4/5/6 使能, L12786-12797; inp.dashed 已含 sign/闩判定)
			if( dx != 0 && inp.dashed && carriedBy == null
				&& (actionId == Aids.IDLE || actionId == Aids.IDLE_WINK || actionId == Aids.IDLE_LOOK || actionId == Aids.WALK) ) {
				startRun(dx);
				facing = dx;
				return;
			}
			// C 94 (L11464-11475): (!+304‖+428∈{3,4,5}) && +420==255 && 0x22 && +404 && !+288 && !+480
			if( inp.dashUp
				&& (holding == null || actionId == Aids.IDLE || actionId == Aids.IDLE_WINK || actionId == Aids.IDLE_LOOK)
				&& hasSkill(0x22) && holdPartner == null && !holdWeapon ) {
				inp.consumeDash();
				attack(Aids.YAMADA_FLASH);
				return;
			}
			if( dx != 0 || dy != 0 ) {
			// 同队合体待机检测 (sub_465E7E L51316-51403 & L11510-11520):
			// 水平走动面向同伴且双方无武器/未被举/未浮空/非Boss → 双方进入 82 合体待机 (F29)
			if( dx != 0 && bossType == 0 && !holdWeapon && holding == null && heldBy == null && holdPartner == null && carriedBy == null && battle != null
				&& !(brain != null && brain.combineKind == 1 && brain.combineTimer > 0) ) {
				facing = dx;
				var partner = battle.findCombinePartner(this);
				if( partner != null ) {
					partnerTarget = partner;
					partner.partnerTarget = this;
					isCombineLeader = true;
					partner.isCombineLeader = false;
					velX = velY = velZ = decX = decY = 0;
					partner.velX = partner.velY = partner.velZ = partner.decX = partner.decY = 0;
					if( brain != null ) brain.clearCombineInvite();
					if( partner.brain != null ) partner.brain.clearCombineInvite();
					kd.res.SoundBank.playSe("Tsukami");
					setState(Aids.COMBINE_WAIT);
					partner.setState(Aids.COMBINE_WAIT);
					return;
				}
			}
			// 喘气搂抱检测 (sub_402C05 11498-11536 + sub_444DE2 38635-38698):
			// 水平移动且前方 16px 扇区内有弯腰喘气者 (15) → 建立 holdPending
			if( dx != 0 && !holdWeapon && holding == null && heldBy == null && holdPartner == null && carriedBy == null && battle != null ) {
				facing = dx;
				var panting = battle.findPantingTarget(this);
				if( panting != null ) {
					holdPending = panting;
					velX = velY = velZ = 0;
					return;
				}
			}
			// 踩体上骑 (sub_402C05 11537-11569): 必须 v58>0 (按下键), 左右走动不够。
			// sub_444DE2 a5=6 a6=2: |dx|<6px |dy|≤5px |dz|≤16px, 仅 44 再 45, 异队。
			if( dy > 0 && inp != null && !inp.pressedA && !inp.pressedB && bossType == 0 && holdPending == null && holding == null && !holdWeapon && holdPartner == null && carriedBy == null && battle != null ) {
				var body = battle.findClimbTarget(this);
				if( body != null ) {
					mountTarget = body;
					body.steppedBy = this;
					if( body.stompLatch == 0 ) { body.lieExtend(reversValue() + 60); body.stompLatch = 1; } // sub_417BBB (18365-18383)
					velX = velY = velZ = decX = decY = 0; // +376/+344/+356 清 (11569-11574): 登上瞬间静止
					setState(Aids.STOMP_STAND);
					return;
				}
			}
			// 行走: vx = W*dx ; vy = 7W*dy/10 (整除, sub_402C05 11500)
			var w = walkV();
			setState(Aids.WALK);
			if( dx != 0 ) facing = dx;
			velX = w * dx;
			velY = Std.int(7 * w * dy / 10);
			} else {
				// 原版 10930-10934: 松开方向提交待机, 不清残余速度 —— 由地面摩擦自然滑停
				if( actionId != Aids.IDLE ) setState(Aids.IDLE);
			}
		}

		// 防御/攻击/抓投
		if( canAttack ) {
			if( tryChargePunch() ) return; // 0x14→91 / 0x15→92 蓄力门 (L11106-11132)
			attackFromButtons(true);
		}
	}

	/**
	 * 0x14 オーラパンチ / 0x15 ためパンチ蓄力门 (sub_402C05 L11106-11132, 0x14 先查):
	 *   91: has(0x14) && !+288 && +231≤-2 && +232≤-2 && +230==5 && +404 && (!+304 ‖ AID∈{4,5}) && !+480
	 *   92: 同式 has(0x15), 链门 AID∈{3,4,5}。无方向要求; +230==5 = A按住饱和 ≥5t。
	 * +404 攻击使能组 = {3,4,5,6}∪{10,11,188} (L12786-12797 / L12809-12818); +304 链 → holding/heldBy。
	 */
	function tryChargePunch():Bool {
		if( holdPartner != null || holdWeapon ) return false;
		if( aHoldTicks < 5 || bRelTicks < 2 || cRelTicks < 2 ) return false;
		switch( actionId ) { // +404=1 状态组
			case Aids.IDLE, Aids.IDLE_WINK, Aids.IDLE_LOOK, Aids.WALK, Aids.RUN, Aids.LAND, Aids.SUKURYU2:
			default: return false;
		}
		var linked = holding != null || heldBy != null; // +304
		if( (hasSkill(0x14) || hasSkill(20))
			&& (!linked || actionId == Aids.IDLE_WINK || actionId == Aids.IDLE_LOOK) ) {
			chargeLevel = 0;
			chargeTimer = 0;
			setState(Aids.AURA_PUNCH_CHARGE);
			return true;
		}
		if( (hasSkill(0x15) || hasSkill(21))
			&& (!linked || (actionId >= Aids.IDLE && actionId <= Aids.IDLE_LOOK)) ) {
			chargeLevel = 0;
			chargeTimer = 0;
			setState(Aids.CHARGE_PUNCH_CHARGE);
			return true;
		}
		return false;
	}

	/**
	 * 拾取门 (sub_402C05 10814-10821): 攻击键按压窗驱动 — 人类=按下沿 (v59/v55/v48=按下后 1..4 tick 窗,
	 * L10498-10504), CPU=虚拟键电平 (L10407-10413)。键臂 = ((A|B) && AID!=10) || (C && AID==10);
	 * 状态资格 = +396 使能 ‖ AID∈{7,8,10} (L10816-10819); +396 仅 3/4/5/6 入场置位
	 * (L12786-12797)、其余态入场全清 (7/8/51、10/11/188、12/13、16+ L12801-12853) — 状态集等价精确。
	 * 道具须地面 (!+392, L10823); 武器: AID7 上升段须 tick>5 (L10825), 躺地武器须斗士落地 (sub_425D30, L50606)。
	 * 命中 → 道具 SA=27+同tick结算 (11019) / 躺地武器 WeaponGet+SA=28+挂手 (11039-11042) / 飞行武器 Tsukami+挂手 (11027)。
	 */
	function tryPickup():Bool {
		if( battle == null || input == null || bossType == 1 || holdWeapon || holding != null || holdPending != null || holdPartner != null ) return false;
		var pressAB = brain != null ? (input.aDown || input.bDown)
			: ((input.recentA || input.pressedA) || (input.recentB || input.pressedB)); // 拾取键臂 = A|B 按压窗 (L10814-10821)
		var pressC = brain != null ? input.cDown : (input.recentC || input.pressedC);
		var runAid = actionId == Aids.RUN; // 10 含空中腾空循环 (C 只查 AID)
		if( !((pressAB && !runAid) || (pressC && runAid)) ) return false;
		var eligible = (!airborne && (actionId == Aids.IDLE || actionId == Aids.IDLE_WINK
			|| actionId == Aids.IDLE_LOOK || actionId == Aids.WALK))
			|| actionId == Aids.TAKEOFF || actionId == Aids.DASH || runAid;
		if( !eligible ) return false;
		if( !airborne ) {
			var it = battle.findItemNear(this);
			if( it != null ) {
				setState(Aids.PICKUP_ITEM); // +432=27 (11019), 同 tick sub_41E5C9 结算 (11020)
				battle.consumeItem(this, it);
				return true;
			}
		}
		if( actionId != Aids.TAKEOFF || animTick > 5 ) {
			var wpn = battle.findWeaponNear(this, true, !airborne);
			if( wpn != null ) {
				if( input != null ) input.dashed = false;
				battle.pickupWeapon(this, wpn, airborne || wpn.state != kd.core.WeaponEnt.LIE);
				return true;
			}
		}
		return false;
	}

	/** 攻击键处理: C 防, A 拳, B 踢, A+C 抓投 */
	function attackFromButtons(groundOnly:Bool = false) {
		var inp = input;
		if( inp == null ) return;
		// AI 虚拟键无新按窗口 (10411-10412: v48=v53=+153 直取, 按住期间恒视为新按)
		// → CPU 按住 cDown 即可入/重回防御; 人类仍走 pressedC 边沿 (10498-10505 的 0<x<5 窗口)
		var cPress = inp.pressedC || (brain != null && inp.cDown);
		// A+C 抓投 (L10777-10788: v59&&v53&&+408): 新按 = 按压 1..4 tick 键计数窗 (recent*) 而非 1-tick
		// 边沿 — 原版 L→J 分开按 (互差 ≤4 tick) 可抓; pressedA/C 分支保留给 CPU 虚拟键 (不走 sample 计数)
		if( (inp.recentA || inp.pressedA) && inp.cDown ) { grab(); return; }
		if( (inp.recentC || inp.pressedC) && inp.aDown ) { grab(); return; }
		// 持械防御门 (L10847-10855): 空手可防; 0x89 ぶきガード 持轻武器 (∉{3,8,9,10,12,13}) 也可防;
		// v50 判别式含 !+288 (L10868-10872) — 举起搬运中不可进防御
		if( cPress && holdPartner == null && (!holdWeapon || canGuardWithWeapon()) ) { setState(Aids.GUARD); return; }
		if( tryPickup() ) return; // C 链 11017: 拾取先于拳踢树
		if( inp.pressedA && (!inp.bDown || groundOnly) ) { punchAttack(); return; }
		if( inp.pressedB && (!inp.aDown || groundOnly) ) { kickAttack(); return; }
	}

	/**
	 * 拳键分派 (sub_402C05 11169-11378 摘要):
	 * 奔跑(10) → 特技 0x17/0x18/0x28/0x35 → 165/166/97/187, 否则 126 (11300-11323);
	 * 空中: 助跑跳(8) → 0x17→165 / 0x28(无0x29)→97 / 130; 普通跳(7)/下落(50/51) → 128 (11340-11358);
	 * 地面近身 → 134 抓投(+436=0, 11374-11378); 远身 124, 出口升级 特技2→145 / 0x2F→182 / 0x12→160 (11186-11204)。
	 */
	public function punchAttack() {
		// 落地硬直取消 (Landing Cancel, sub_402C05 L11133-11157 拳侧, 在持械支 L11235 之前):
		//   147: !+480 && !+288 && v59 && v12 && has(4)         — 持械阻断
		//   156: !+288 && v59 && v12 && has(0xD) && !+480       — 持械阻断
		//   158: !+288 && v59 && v12 && has(0xF) && (!+480 ‖ sub_494AA9(武器,2)) — class2 {1,2,7,11} 械可发
		//   200: !+288 && v59 && v12 && has(0x48) → +436=0      — 无武器门
		if( canSpecialCancel() && holdPartner == null ) {
			var wCls2 = holdWeapon && heldWeapon != null && kd.core.WeaponEnt.isClass2(heldWeapon.wtype);
			if( !holdWeapon && (hasSkill(0x04) || hasSkill(4)) ) { overlayFrame = 0; attack(Aids.SPIN_ATTACK); return; }
			else if( !holdWeapon && (hasSkill(0x0D) || hasSkill(13)) ) { overlayFrame = 0; attack(Aids.TENSATSU_PUNCH); return; }
			else if( (hasSkill(0x0F) || hasSkill(15)) && (!holdWeapon || wCls2) ) { overlayFrame = 0; attack(Aids.BOMB_PUNCH); return; }
			else if( hasSkill(0x48) || hasSkill(72) ) { overlayFrame = 0; stateArg0 = 0; attack(Aids.TELEPORT); return; }
		}
		// 拳树武器支 (L11235) 凌驾奔跑/空中/背负/骑乘 (位于 11275/11292/11300 之前) —
		// 持械时奔跑拳/空中拳全走 142 (126/128/130 写点不可达), 跑中自动吃 +237 冲刺加成
		if( holdWeapon ) { armedPunch(); return; }
		// 持人/举人具有绝对优先级 (11276-11293: 手中有背负者按 A 优先投出 65/66, 凌驾奔跑与空中)
		if( holdPartner != null ) { releaseThrow(false); return; }
		// 82 合体待机按 A: 气场时窗内 → 双方 85 合体绝招; 时窗外/无槽 → 落到普通骑乘抓 57
		// (sub_402C05 L11212-11228: 合体支条件 = +4 特效槽有效 && sub_43F0C8 相位命中;
		//  不成立则拳树继续下落到 57/59 抓投配对 — QTE 失败不是「无事发生」)
		if( actionId == Aids.COMBINE_WAIT && partnerTarget != null ) {
			if( combineWindowOpen() ) {
				setState(Aids.COMBINE_ATTACK);
				isCombineLeader = true;
				partnerTarget.setState(Aids.COMBINE_ATTACK);
				partnerTarget.isCombineLeader = false;
				combineAura = -1; // 发动消耗气场槽
				partnerTarget.combineAura = -1;
			} else {
				mountCombinePartner();
			}
			return;
		}
		if( actionId == Aids.RUN || actionId == Aids.SUKURYU2 ) { // v62==10 (188→10 映射, L11300)
			var raid = Aids.RUN_PUNCH;
			if( hasSkill(0x17) ) raid = Aids.RUN_RUSH;
			else if( hasSkill(0x18) ) raid = Aids.RUN_SPIN;
			else if( hasSkill(0x28) ) raid = Aids.BOSS_COMBO;
			else if( hasSkill(0x35) ) { raid = Aids.RUN_ROLL_CRASH; stateArg0 = animTick; } // 187: +436=+444 入招时奔跑 tick (L11316)
			attack(raid);
			return;
		}
		if( airborne ) {
			if( input != null && input.down && hasSkill(0x25) ) { // 0x25 じぶんぎょらい (空中下+A)
				attack(Aids.SELF_TORPEDO);
				return;
			}
			if( actionId == Aids.DASH ) {
				var daid = Aids.AIR_PUNCH_DASH;
				if( hasSkill(0x11) ) daid = Aids.DOUBLE_CHOP; // (跳型2||AID8) 0x11→159, L11331
				else if( hasSkill(0x17) ) daid = Aids.RUN_RUSH;
				else if( hasSkill(0x28) && !hasSkill(0x29) ) daid = Aids.BOSS_COMBO;
				attack(daid);
			} else {
				// 50/51 下落既无 0x11 也无 0x13, 只走 128 再 LABEL_608 (L11355)
				if( actionId == Aids.TAKEOFF && velZ > 0 && hasSkill(9) ) {
					attack(Aids.JUMP_ELBOW);
				} else if( actionId == Aids.TAKEOFF && airJumpType() == 2 && hasSkill(0x11) ) {
					attack(Aids.DOUBLE_CHOP);
				} else if( actionId == Aids.TAKEOFF && airJumpType() == 1 && hasSkill(0x13) ) {
					attack(Aids.BRAIN_CHOP);
				} else {
					attack(punchLabel608(Aids.AIR_PUNCH));
				}
			}
			return;
		}
		// 站桩拦冲刺骑乘 (sub_446D6F L11292-11298): AID∈{3,4,5,6} 对 10/125/126/135/89/188 → 57, +258=1
		if( tryDashIntercept() ) return;
		// 134 近身重击: 仅对弯腰硬直态(15)目标 (sub_474032: AID==15, |dx|<32px, |dz|≤16px, |dy|≤5px) — 非抓捕;
		// 持械走拳树武器分支 (11235-11274 在 134 之前), 永不 134
		// 持人 A→投出 65/66 (11276-11293); 骑乘 69 按 A → 70 踩踏 (11227-11233); 优先级 134 > 举起(v39) > 殴打(v38)
		if( holdPartner != null ) { releaseThrow(false); return; }
		if( actionId == Aids.STOMP_STAND ) {
			setState(Aids.STOMP_HIT);
			return;
		}
		if( !holdWeapon && battle != null && battle.findBendTarget(this) != null ) { grabStrike(0); return; }
		if( !holdWeapon && battle != null ) {
			var lift = battle.findLiftTarget(this);
			if( lift != null ) { startLift(lift); return; } // v39 → 64 (11359-11367)
			if( battle.findPoundTarget(this) != null ) { attack(Aids.POUND_PUNCH); return; } // v38 → 133 (11365-11368)
		}
		attack(punchLabel608(Aids.GROUND_PUNCH));
	}

	/** +236 未写入时按 velX 推断: 0→垂直(1) / 非0→带横(2)。50/51 不走此函数。 */
	inline function airJumpType():Int {
		if( jumpType == 1 || jumpType == 2 || jumpType == 3 ) return jumpType;
		return velX != 0 ? 2 : 1;
	}

	/** LABEL_608 (L11186-11204): 仅当树结果为 124 或 128 时 +476→163、特技2→145、0x2F→182、0x12→160。 */
	function punchLabel608(aid:Int):Int {
		if( aid != Aids.GROUND_PUNCH && aid != Aids.AIR_PUNCH ) return aid;
		if( storedChargeLevel > 0 ) {
			chargeLevel = storedChargeLevel;
			storedChargeLevel = 0;
			return Aids.CHARGE_PUNCH_RELEASE; // 92 的 +476 只升级 163, 91 不写 +476
		}
		if( hasSkill(2) ) return Aids.KICK_RUSH;
		if( hasSkill(0x2F) ) return Aids.MACH_PUNCH;
		if( hasSkill(0x12) ) return Aids.DASH_PUNCH_ALT;
		return aid;
	}

	/** 站桩对冲刺体拦截骑乘 (sub_446D6F → SA=57, +258=1, 同拍 sub_41B6F5 配对受害)。非 A+C、非 134。 */
	function tryDashIntercept():Bool {
		switch( actionId ) {
			case Aids.IDLE, Aids.IDLE_WINK, Aids.IDLE_LOOK, Aids.WALK:
			default: return false;
		}
		if( battle == null || holdWeapon || airborne ) return false;
		var t = battle.findDashIntercept(this);
		if( t == null ) return false;
		kd.res.SoundBank.playSe("Tsukami");
		grab258 = 1; // L11296 +258=1 (伤害 ×12/10)
		var atkAid = Aids.GRAB_MOUNT;
		var vicAid = Aids.HELD_AIR;
		if( bossType == 1 ) {
			// 与 grab() 同链 (sub_41B6F5 唯一受害配对点): 美铃 rand%2 → 86/87
			atkAid = Rnd.n(2) == 0 ? Aids.MATE_THROW : Aids.GRAB_MOUNT;
			vicAid = atkAid == Aids.MATE_THROW ? Aids.MATE_HELD : Aids.HELD_AIR;
		} else if( bossType == 2 || bossType == 3 ) {
			atkAid = Aids.KUBIKARI_THROW;
			vicAid = Aids.VICTIM_KUBIKARI_AIR;
		}
		var rep = throwSkillReplace();
		if( rep != null ) { atkAid = rep.atk; vicAid = rep.vic; }
		setState(atkAid);
		t.setState(vicAid);
		t.stateArg1 = type;
		t.stateArg0 = 0;
		t.stateArg2 = 0;
		t.conMask = 0;
		t.frameOverride = -1;
		if( atkAid == Aids.KUBIKARI_THROW ) {
			t.airborne = true;
			t.velX = facing * 350;
			t.velZ = -300;
			t.gravity = 30;
			t.throwFrom = this;
			t.throwDmg = compressThrow(Std.int((punchVal() + thwVal()) * 3 / 2) + 20);
			// +453[+304]=-1 定向封锁 (113 t2, L32367): 空中受害体不再命中首刈攻方本人
			if( battle != null ) battle.blockHitPair(t, this);
		} else {
			t.heldBy = this;
			holding = t;
		}
		return true;
	}

	/**
	 * 踢键分派 (sub_402C05 11405/11607-11881 摘要):
	 * 奔跑且无特技 0x16 → 125 (11864-11867);
	 * 空中: 助跑跳(8) → 0xE→157 / 129; 普通跳(7)/下落(50/51) → 0xB→154 / 0xE→157 / 127 (11840-11850);
	 * 地面近身 → 134 抓投(+436=1, 11858-11862); 远身 123, 出口升级 特技 0x2E→181 / 1→144 (11870-11881)。
	 */
	public function kickAttack() {
		// 落地硬直取消 (sub_402C05 L11389-11403, 在 B 分派 switch 之前):
		//   146: !+288 && v55 && v12 && has(3) && !+480; 155: 同式 has(0xC);
		//   200: !+288 && v55 && v12 && has(0x48) → +436=1 — 无 +480 门, 持械亦可
		if( canSpecialCancel() && holdPartner == null ) {
			if( !holdWeapon && (hasSkill(0x03) || hasSkill(3)) ) { overlayFrame = 0; attack(Aids.BAKURETSU_KICK); return; }
			else if( !holdWeapon && (hasSkill(0x0C) || hasSkill(12)) ) { overlayFrame = 0; attack(Aids.BAKUMA_KICK); return; }
			else if( hasSkill(0x48) || hasSkill(72) ) { overlayFrame = 0; stateArg0 = 1; attack(Aids.TELEPORT); return; }
		}
		// 82 合体待机按 B 取消 (sub_402C05 L11625-11631: 双方 sub_421051 解散回待机 + 关窗, 不强迫后跳)
		if( actionId == Aids.COMBINE_WAIT ) {
			var p = partnerTarget;
			partnerTarget = null;
			isCombineLeader = false;
			combineAura = -1;
			combineHidden = false;
			if( brain != null ) brain.clearCombineInvite();
			if( input != null ) {
				input.closeWindowB();
				if( input.aWindowed() ) input.closeWindowA();
			}
			setState(Aids.IDLE);
			if( p != null ) {
				p.partnerTarget = null;
				p.isCombineLeader = false;
				p.combineAura = -1;
				p.combineHidden = false;
				if( p.brain != null ) p.brain.clearCombineInvite();
				p.setState(Aids.IDLE);
			}
			return;
		}
		if( actionId == Aids.STOMP_STAND ) {
			if( hasSkill(0x2A) || hasSkill(42) ) attack(Aids.ACTION_STOMP_RAPID); // 0x2A マッハきうきう (KD.exe.c L11633)
			else attack(Aids.MOUNT_JUMP);
			return;
		}
		// default 支 (L11639+): +480 持械 → 投树 (无 AID 判定 — 持械奔跑/空中踢全走 143 或 +237 变体)
		if( holdWeapon ) { armedKick(); return; }
		// +288 持人/举人 → 投出 67/68 (L11783-11798)
		if( holdPartner != null ) { releaseThrow(true); return; }
		// 徒手踢树 (L11800-11867): (v62==10 ‖ 188映射) && !0x16 → 125; 否则进目标/特技链
		if( (actionId == Aids.RUN || actionId == Aids.SUKURYU2) && !hasSkill(0x16) ) {
			attack(Aids.RUN_KICK);
			return;
		}
		// 134: sub_474032 弯腰近身 && !+392 (L11802 → L11858-11862, +436=1)
		if( !airborne && battle != null && battle.findBendTarget(this) != null ) { grabStrike(1); return; }
		// v68 (sub_446D6F, 仅 A 按窗 v59 内算出 L10830-10832) → 64: 复刻无踢侧 64 挂接, 略
		// v37/v36 仅非 BOSS (!+188byte) 计算 (L11609-11614), 无攻方 +392 门 — 空中踢同样可触发
		if( bossType == 0 && battle != null ) {
			if( hasSkill(0x30) ) {
				var anma = battle.findAnmaTarget(this); // v37 = sub_446A62(a3=1) → 102
				if( anma != null ) { startFaceGrab(anma); return; } // +304=v37, +280=1
			}
			if( battle.findPoundTarget(this) != null ) { // v36 = sub_446A62(a3=0) → 特技5?148:132
				attack(hasSkill(5) ? Aids.MACH_FUMIFUMI : Aids.POUND_KICK);
				return;
			}
		}
		if( hasSkill(0x16) ) { attack(Aids.HEADBUTT); return; } // 0x16 → 164 (L11823-11826)
		var aid:Int;
		if( actionId == Aids.DASH ) { // +428==8 → 0x0E?157:129 (L11827-11833)
			aid = (hasSkill(0x0E) || hasSkill(14)) ? Aids.AIR_VOLLEY : Aids.AIR_KICK_DASH;
		} else if( actionId == Aids.TAKEOFF && velZ > 0 && (hasSkill(8) || hasSkill(0x08)) ) {
			aid = Aids.JUMP_GUILLOTINE; // +428==7 && +348>0 && has(8) → 151 (L11834-11837)
		} else if( actionId == Aids.TAKEOFF || actionId == Aids.GRAB1 || actionId == Aids.GRAB2 ) {
			// {7,50,51} → 0x0B?154 : 0x0E?157 : 127 (L11838-11852) — 原版无 FALL 支
			aid = (hasSkill(0x0B) || hasSkill(11)) ? Aids.RYUBI_KICK
				: (hasSkill(0x0E) || hasSkill(14)) ? Aids.AIR_VOLLEY : Aids.AIR_KICK;
		} else {
			aid = Aids.GROUND_KICK; // else → 123 (L11853-11856)
		}
		// LABEL_797 (L11870-11881): 结果 ∈{123,127} → 0x2E→181 / 1→144 (空中 127 同升级)
		if( aid == Aids.GROUND_KICK || aid == Aids.AIR_KICK ) {
			if( hasSkill(0x2E) ) aid = Aids.QUAD_COMBO;
			else if( hasSkill(1) ) aid = Aids.PUNCH_RUSH;
		}
		attack(aid);
	}

	/**
	 * 134 近身重击 (对弯腰态 15, 纯攻击无抓捕, sub_474032 索敌在调用侧)。
	 * 2026-09 再勘: 182 真实块 = sub_426990 哨兵 34737-35217 (逐 TY 拳帧梯+伤害窗, 非软锁);
	 * 35224 抓投块属 AID 86 (L28623 门); 182 由拳树出口无条件升级 (11196)。
	 */
	function grabStrike(kickVariant:Int) {
		stateArg0 = kickVariant; // +436 (伤害 1.5×对应属性)
		setState(Aids.GRAB_STRIKE);
	}

	/** 拳树持械分支 (L11235-11274): type12→143; 0x20/0x21+棒{0,6}→174/175; 2→145; 0x2F+type1→182; 0x1C→170; type1 近身→134; 默认 142 */
	function armedPunch() {
		var t = heldWeapon != null ? heldWeapon.wtype : 0;
		if( t == 12 ) { throwWType = t; attack(Aids.WEAPON_THROW); return; }
		if( hasSkill(0x20) && kd.core.WeaponEnt.isStaff(t) ) { attack(174); return; }
		if( hasSkill(0x21) && kd.core.WeaponEnt.isStaff(t) ) { attack(175); return; }
		if( hasSkill(2) && t == 1 ) { attack(Aids.KICK_RUSH); return; } // 特技2+type1 门 (L11251)
		if( hasSkill(0x2F) && t == 1 ) { attack(Aids.MACH_PUNCH); return; }
		if( hasSkill(0x1C) ) { attack(170); return; }
		if( t == 1 && !airborne && battle != null && battle.findBendTarget(this) != null ) { grabStrike(0); return; } // !+392 (L11267)
		attack(Aids.WEAPON_PUNCH);
	}

	/** 踢树持械 (L11639-11782): 默认 143 投掷; +237 冲刺旗 + 特技 → 171..198 变体 (表 L11643-11730) */
	function armedKick() {
		if( heldWeapon != null ) throwWType = heldWeapon.wtype;
		if( dashFlag ) { // 地面组 !+392&&+237 / 空中组 +392&&+237 — 替代旧 input.dashed 近似
			var v = kickThrowVariant(airborne);
			if( v > 0 ) { attack(v); return; }
		}
		attack(Aids.WEAPON_THROW);
	}

	/** 冲刺投掷变体表 (L11643-11730): 一技能一动作, 错平面落 143。0x46 抽 18 个シュート AID。 */
	static var KICK_THROW_RAND:Array<Int> = [
		171, 172, 173, 180, 183, 184, 185, 186, 189, 190, 191, 192, 193, 194, 195, 196, 197, 198
	];
	function kickThrowVariant(air:Bool):Int {
		if( hasSkill(0x46) ) return KICK_THROW_RAND[Rnd.n(KICK_THROW_RAND.length)];
		if( air ) {
			if( hasSkill(0x1E) ) return 172; // 30 もずおとししゅーと
			if( hasSkill(0x32) ) return 184; // 50 あっしゅくしゅーと
			if( hasSkill(0x34) ) return 186; // 52 なっつしゅーと
			if( hasSkill(0x3C) ) return 189; // 60 かそくしゅーと
			if( hasSkill(0x3E) ) return 191; // 62 いなずましゅーと
			if( hasSkill(0x40) ) return 193; // 64 ぶんれつしゅーと
			if( hasSkill(0x42) ) return 195; // 66 ほえほえしゅーと
			if( hasSkill(0x44) ) return 197; // 68 ぶよぶよしゅーと
			if( hasSkill(0x45) ) return 198; // 69 でたらめしゅーと
		} else {
			if( hasSkill(0x1D) ) return 171; // 29 わーぷしゅーと
			if( hasSkill(0x1F) ) return 173; // 31 かんつうしゅーと
			if( hasSkill(0x2C) ) return 180; // 44 ぶーめらんしゅーと
			if( hasSkill(0x31) ) return 183; // 49 かっくんしゅーと
			if( hasSkill(0x33) ) return 185; // 51 おぶおぶしゅーと
			if( hasSkill(0x3D) ) return 190; // 61 あっぱーしゅーと
			if( hasSkill(0x3F) ) return 192; // 63 すくりゅうしゅーと
			if( hasSkill(0x41) ) return 194; // 65 すねーくしゅーと
			if( hasSkill(0x43) ) return 196; // 67 えんりんしゅーと
		}
		return 0;
	}

	/** 0x89 ぶきガード: 持轻武器可防御 (sub_4771C5 mode3 = ∉{3,8,9,10,12,13}) */
	public function canGuardWithWeapon():Bool {
		if( heldWeapon == null ) return false;
		var t = heldWeapon.wtype;
		return hasSkill(0x89) && !kd.core.WeaponEnt.isHeavy(t) && t != 12;
	}

	/** 武器类型 → SeqDef 变体键 (142/143 帧梯按武器类分套; 134/145 持械共用 100) */
	function weaponFrameKey():Int {
		// C 的 143 帧梯按出招时的 +436 (武器类型) 选套, 出手 tick (+480 已清) 不回落默认套
		var t = heldWeapon != null ? heldWeapon.wtype : (actionId == Aids.WEAPON_THROW ? throwWType : 0);
		if( kd.core.WeaponEnt.isHeavy(t) ) return 3;
		if( t == 1 ) return 1;
		if( t == 7 ) return 2;
		if( t == 12 ) return 4;
		return 0;
	}

	function startRun(dx:Int) {
		setState(Aids.RUN);
		dashFlag = true; // +237=1 (L11458 起跑置位; 不随出招/跳跃/走路清除 — 142 冲刺伤害加成与捡物出口 10:3 依赖)
		facing = dx;
		var d = runV();
		velX = d * dx;
		decX = -Std.int(velX / 30); // 原版 +352 = +340/-30 (随方向取反; 急停继承)
		// 原版起跑无音效; Dash.wav 仅 BO1 奔跑脚步声 (sub_4097FE 13475, tick%10==0)
	}

	/** 起跳 (sub_402C05 10955-11005): P+K 同按; 跑动/空中惯性时用动作 8, 否则动作 7 */
	/** 冲刺攻击跳打断 (§2.6 跳门 v59&&v55&&+400): +400=1 按态表 —
	 *  {125,126,131,166} 提交组恒 1 全程可跳 (12976 组); TY3-125 tick1 清 0 仅 ++238≤1&&技0x86 回写
	 *  (27093-27099, 门在入场时结算入 stateArg2); 97/164 攻击型窗 tick1..4 (31786-31792/30761-30765 t5 清,
	 *  空中另需 +238≤1&&技0x86); 179 着地 !+392→+400=1 (31626)。 */
	function tryDashJumpCancel() {
		if( input == null ) return;
		switch( actionId ) {
			case Aids.RUN_KICK:
				if( type == 3 && stateArg2 == 0 ) return;
			case Aids.RUN_PUNCH, Aids.AIR_DASH_KICK, Aids.RUN_SPIN:
			case Aids.BOSS_COMBO, Aids.HEADBUTT:
				// tick1 +400=1 (着地) / 空中需 +238≤1&&技0x86; tick5 +400=0 → 窗 = t≤4
				if( animTick > 4 || (airborne && !(airJumpCt <= 1 && hasSkill(0x86))) ) return;
			case Aids.SELF_TORPEDO:
				if( airborne ) return;
			default: return;
		}
		if( !((input.pressedA && input.bDown) || (input.pressedB && input.aDown)) ) return;
		tryJump((input.right ? 1 : 0) - (input.left ? 1 : 0), (input.down ? 1 : 0) - (input.up ? 1 : 0));
	}

	/** 起跳 (sub_402C05 10955-11005): P+K 同按; 跑动/空中惯性时用动作 8, 否则动作 7 */
	public function tryJump(dx:Int, dy:Int) {
		var inp = input;
		if( inp == null ) return;
		var both = (inp.pressedA && (inp.bDown || inp.pressedB)) || (inp.pressedB && (inp.aDown || inp.pressedA));
		if( !both ) return;
		// 粘头状态自行跳离 (10997-11003): 同队被举者起身站立后按跳脱离搬运者头顶
		if( carriedBy != null ) {
			detachCarry(false);
		}
		// SA=8 惯性跳门列表 {10,8,125,126,131,166,97,142,143} (10961-10968): 冲刺状态或冲刺攻击中起跳保留 velX (跳打断)
		var momentumJump = airborne || dashFlag || switch( actionId ) {
			case Aids.RUN, Aids.DASH, Aids.RUN_KICK, Aids.RUN_PUNCH, Aids.RUN_SPIN, Aids.BOSS_COMBO,
			     Aids.AIR_DASH_KICK, Aids.WEAPON_PUNCH, Aids.WEAPON_THROW: true;
			default: false;
		};
		shortHopDone = false;
		airborne = true;
		velZ = jumpVz();
		gravity = 30;
		decX = 0;
		decY = 0;
		if( momentumJump ) {
			jumpType = 3; // L10970 +236=3
			setState(Aids.DASH); // 8: 保留 velX/velY 惯性
			if( velX == 0 ) velX = facing * runV();
			velY = 50 * dy;
		} else {
			jumpType = dx != 0 ? 2 : 1; // L10981-10987: 有横输入=2, 垂直=1
			setState(Aids.TAKEOFF); // 7
			velX = 150 * dx;
			velY = 50 * dy;
			if( dx != 0 ) facing = dx;
		}
		// 起跳继承传送带动量 (sub_402C05 L10989-10992: +372 += +364, +376 += +368)
		if( battle != null && battle.map != null ) {
			velX += battle.map.pushVx(Std.int(wx / 100), Std.int(wy / 100));
			velY += battle.map.pushVy(Std.int(wx / 100), Std.int(wy / 100));
		}
		kd.res.SoundBank.playSe("Jump");
	}

	/** 短跳: 起跳前 8 tick 内松开 P/K 任一键 → velZ 减半一次 (sub_4097FE case7/8) */
	inline function momentumJumpDecay(always:Bool = false) {
		if( shortHopDone ) return;
		if( !always && actionId != Aids.TAKEOFF && actionId != Aids.DASH ) return;
		if( animTick < 8 && input != null && (!input.aDown || !input.bDown) ) {
			shortHopDone = true;
			velZ = Std.int(velZ / 2);
		}
	}

	/** 空中微操: 跳跃动作 7/8 中方向键每 tick ±3 单位漂移 (11476), 支持空中拳/飞踢 */
	function airControlLite() {
		if( input == null ) return;
		if( tryMorph() ) return;
		var dx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
		var dy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
		// 特技 7 ハイスピンキック (sub_402C05:11097-11105): 助跑跳(8) 且空手/未持人/下按沿 → 150
		if( actionId == Aids.DASH && !holdWeapon && holdPartner == null && hasSkill(7) ) {
			if( input.pressedDown || (dy > 0 && input.pressedDown) ) {
				attack(Aids.HIGH_SPIN_KICK);
				return;
			}
		}
		if( tryAirGuard() ) return;
		if( dx != 0 ) { velX += 3 * dx; facing = dx; } // C L11476-11479: +372 += 3×输入 (持久速度)
		if( dy != 0 ) velY += 3 * dy;
		if( input.pressedA ) punchAttack();
		else if( input.pressedB ) kickAttack();
	}

	/** 特技 0xA 空中防御 (v50 空中 = 0xA && !持械例外 && +404 && !+288, L10845-10872) */
	function tryAirGuard():Bool {
		if( input == null || !hasSkill(0xA) || holdPartner != null ) return false;
		if( holdWeapon && !canGuardWithWeapon() ) return false;
		if( !(input.pressedC || input.cDown) ) return false;
		setState(Aids.GUARD);
		return true;
	}

	/** 空中常规操控 (简化空中转向 + 空中出招) */
	function airControl() {
		momentumJumpDecay();
		if( input == null ) return;
		if( tryMorph() ) return;
		if( tryPickup() ) return; // 空中接武器/拾取 (10814-10828 AID∈{7,8,10} 资格支, L11025-11036)
		if( tryAirGuard() ) return;
		var dx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
		var dy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
		if( actionId == Aids.DASH && !holdWeapon && holdPartner == null && hasSkill(7) ) {
			if( input.pressedDown || (dy > 0 && input.pressedDown) ) {
				attack(Aids.HIGH_SPIN_KICK);
				return;
			}
		}
		if( dx != 0 ) {
			facing = dx;
			bufX += Std.int(Math.max(-300, Math.min(300, dx * 30)));
		}
		if( dy != 0 ) bufY += dy * 20;
		if( input.pressedA ) punchAttack();
		else if( input.pressedB ) kickAttack();
	}

	// =====================================================================
	// 物理: 积分 + 地形碰撞 (委托 FighterPhysics)
	// =====================================================================

	public function physics(st:kd.stage.StageMap, fell:Fighter->Void) FighterPhysics.physics(this, st, fell);
	function tileBlockHit(st:kd.stage.StageMap, cx:Int, cy:Int, sign:Int) FighterPhysics.tileBlockHit(this, st, cx, cy, sign);
	function edgeDispatch(sign:Int, mv:Int, screen:Bool):Int return FighterPhysics.edgeDispatch(this, sign, mv, screen);
	function mateFlyHit(dir01:Int):Void FighterPhysics.mateFlyHit(this, dir01);
	function enterWallBounce(sign:Int, dropWeapon:Bool = true):Void FighterPhysics.enterWallBounce(this, sign, dropWeapon);
	function moveAxisX(st:kd.stage.StageMap, mv:Int) FighterPhysics.moveAxisX(this, st, mv);
	function moveAxisY(st:kd.stage.StageMap, mv:Int) FighterPhysics.moveAxisY(this, st, mv);
	function startFreeFall() FighterPhysics.startFreeFall(this);
	function integrateZ(st:kd.stage.StageMap, fell:Fighter->Void) FighterPhysics.integrateZ(this, st, fell);
	inline function updateDrawOmit(st:kd.stage.StageMap, xPx:Int, yPx:Int, g2:Int) FighterPhysics.updateDrawOmit(this, st, xPx, yPx, g2);
	public function tryLandBounce(groundZ:Int):Bool return FighterPhysics.tryLandBounce(this, groundZ);
	public function landDispatch() FighterPhysics.landDispatch(this);

	// ---------- 攻击 / 受击 / 状态 ----------

	/** 出招态占位判定 (sub_409273: 非待机/行走/奔跑/跳跃态 +404 攻击使能清零) */
	public static function isStrikeState(aid:Int):Bool {
		return (aid >= 94 && aid <= 206) || aid == Aids.BOSS_COMBO || aid == Aids.COMBINE_ATTACK || aid == Aids.COMBINE_FLY;
	}

	/** 专属音效检测: 绝招与特定技能自管音效，防止被默认 Karaburi 覆盖。
	 *  146/147/150 tick1 各播 Sliding (L29537/29561/29637, 在 applyStrikeEntry 内), 149 tick1 无 SE —
	 *  四者都须留表内抑制默认 Karaburi (旧版 Special01/04 系自创, 已移除)。 */
	public static function hasCustomAttackSe(aid:Int):Bool {
		return switch( aid ) {
			case Aids.BAKURETSU_KICK, Aids.SPIN_ATTACK, Aids.BAKUMA_KICK,
			     Aids.TENSATSU_PUNCH, Aids.BOMB_PUNCH, Aids.HEADBUTT,
			     Aids.HIGH_SPIN_KICK, Aids.TORNADO_ATTACK, Aids.RYUBI_KICK,
			     Aids.DOUBLE_CHOP, Aids.BRAIN_CHOP, Aids.RUN_RUSH, Aids.UPDOWN_KICK,
			     Aids.AIR_VOLLEY, Aids.DASH_GRAB,
			     Aids.TELEPORT, Aids.COMBINE_ATTACK, Aids.COMBINE_WAIT,
			     Aids.AURA_PUNCH_CHARGE, Aids.CHARGE_PUNCH_CHARGE,
			     Aids.AURA_PUNCH_RELEASE, Aids.CHARGE_PUNCH_RELEASE,
			     Aids.POUND_KICK, Aids.POUND_PUNCH, Aids.MOUNT_JUMP,
			     Aids.MACH_PUNCH, Aids.YAMADA_FLASH, Aids.YAMADA_STRIKE, Aids.MORPH,
			     Aids.STUN_BURST, // 96 入场无 SE, t15=Special18 (31735)
			     Aids.RUN_KICK,   // 125 tick1 SE 按流派: TY3=Karaburi(4B9A08) 余=Sliding(4B9A18) (27085/27145 区)
			     Aids.RUN_ROLL_CRASH, // 187 tick1 无 SE — 滚转音每 +444%4==0 (33169) 由 tickState 播
			     Aids.FACE_GRAB:
				true;
			default: false;
		};
	}

	public function attack(aid:Int) {
		if( actionId == Aids.GUARD ) return;
		if( isStrikeState(actionId) ) return; // 攻击中 (+404 关闭)
		setState(aid);
		if( !hasCustomAttackSe(aid) ) {
			kd.res.SoundBank.playSe("Karaburi");
		}
	}

	/**
	 * A+C 站立抓 (sub_447276 索敌在调用侧):
	 * 成功 → 攻 57 骑乘(面对面)/58 投技(背后) + 受害 59/60 (11049-11052, sub_41B6F5 19973-19981);
	 * 落空 → 无音效无状态, 控制流落到普通拳树 (C 11006-11016 无 else 分支)。
	 */
	/** 技能替换投 (sub_41B6F5 L19924-19968): 技能块在美铃/体格改写之后。
	 *  0x10→90/110, 0x1B→93/111, 0x2D→101/115,
	 *  0x37→103/117 おんそくなげ, 0x38→104/118 だぶるすくりゅー,
	 *  0x39→105/119 ごーじゃすぱんち, 0x3A→106/120 ころころどん,
	 *  0x3B→107/121 すーぱーげんこつ, 0x47→108/122。
	 *  シュート 0x31..0x34 不在此块（踢树持械 183/184/185/186）。 */
	// ---------- 抓投、抱持与合体控制 (委托 FighterGrapple) ----------
	function throwSkillReplace():Null<{atk:Int, vic:Int}> return FighterGrapple.throwSkillReplace(this);
	function canSpecialCancel():Bool return FighterGrapple.canSpecialCancel(this);
	function throwPct(usePunch:Bool, p0:Int, p1:Int, p2:Int, p3:Int):Int return FighterGrapple.throwPct(this, usePunch, p0, p1, p2, p3);
	function grabMod258(base:Int, style:Int):Int return FighterGrapple.grabMod258(this, base, style);
	inline function fwdVel(sp:Int):Int return facing > 0 ? sp : -sp;
	inline function backVel(sp:Int):Int return facing > 0 ? -sp : sp;
	function worldSnap(v:Fighter, ox:Int, oz:Int, faceSame:Bool, frame:Int) FighterGrapple.worldSnap(this, v, ox, oz, faceSame, frame);
	function grabFailDrop() FighterGrapple.grabFailDrop(this);
	function tryMorph():Bool return FighterGrapple.tryMorph(this);
	public function combineWindowOpen():Bool return FighterGrapple.combineWindowOpen(this);
	function findMateTarget():Null<Fighter> return FighterGrapple.findMateTarget(this);
	function mountCombinePartner() FighterGrapple.mountCombinePartner(this);
	public function detachCarry(dropRiderToAir:Bool = true) FighterGrapple.detachCarry(this, dropRiderToAir);
	public function abortCombine() FighterGrapple.abortCombine(this);
	function combineExit85() FighterGrapple.combineExit85(this);
	public function grab() FighterGrapple.grab(this);
	function holdTransition(victimAid:Int) FighterGrapple.holdTransition(this, victimAid);

	// +388 上一逻辑 tick 实际整数位移 (px, sub_4126CE L17313-17316 移动后重算): 相机驱动力
	// (sub_448929 L40313-40365) — 是位移派生量而非指令速度, <1px/tick 的走速下指令速度会截断成 0
	public var dispX:Int = 0;
	// +258 投威力修正: A+C 站立抓=2 (11054), 持人 52→A=1 (11296), 53/56→A=0 (11382);
	// 57/58: 1→×12/10, 2→×7/10; 专用投 90/93/101: 1→×12/10, 2→÷2
	public var grab258:Int = 0;
	// +242 待结算投伤害 (sub_41EF8A 写入受害, L21419-21458 压缩): 专用投受害侧结算 / 169 弹体攻击力
	public var throwDmg:Int = 0;
	public var projAtk:Int = 0; // +240 弹体攻击力 (169: tick1=+242、每 tick +1, 31263/31305; 第三方命中管线威力)
	// +264 强制受害反应 AID (提交层每态重置 0=C 的 83 普通派发; 97 t1 写 112 → 命中受害强制 112)
	public var forcedVictimAid:Int = 0;
	// +259 受击降级级 (字节; sub_4097FE 序言 tick1 块每态清 0 L13091, 201/204/205/206 入场置 1
	// L34351/34441/34496/34598; C 无 =2/=3 斗士写点, 3 只能经实体描述符包 +30 注入 — 复刻无此包路)
	public var hitGrade:Int = 0;
	// +469 可被反掷库存 (每生命 1 次; revive/sub_41BF1D 装填 L20217, 112 t1 --, 失败出口归还)
	public var counterStock:Int = 1;

	/** 专用投受害态: 约束吸附仅定 x/y, 自身 z/轨迹仍需物理 (C 约束消费在 sub_4126CE 物理内, 2026-09);
	 *  60 限 TY1 (+324==1): 举顶→Z 解除自由落体→悬空冻结→再落地 (14711-14773), z 轨迹必须积分且受害每 tick +392=1;
	 *  TY0/2/3 受害 airborne 保持 0 且 z 全程约束, 进物理会被 !airborne 地形钳制盖掉举升钉位 — 仍走纯 syncHeld */
	public function needsHeldPhysics():Bool {
		return actionId == Aids.VICTIM_SCREW || actionId == Aids.VICTIM_SPIKE || actionId == Aids.VICTIM_TRIPLE
			|| actionId == Aids.VICTIM_SHOULDER || actionId == Aids.VICTIM_SPIN || actionId == Aids.VICTIM_HUG
			|| actionId == Aids.VICTIM_WINDMILL || actionId == Aids.VICTIM_PIN
			|| (actionId == Aids.HELD_GROUND && stateArg1 == 1);
	}

	public var heldBy:Null<Fighter> = null;
	public var holding:Null<Fighter> = null;
	// +272=1/+304: 空手按前命中 (+248==0) 装填, 战斗循环对弯腰(15)目标转抱持 (12405-12417/40969-40976);
	// C 为同 tick 临时标志 (resolveHolds 一次性消费), 无等待窗
	public var holdPending:Null<Fighter> = null;
	// +602..607 拖挂约束 (sub_423CF2 23749-23762 写, sub_4126CE 16823-16849 每 tick 消费):
	// bit0/1/2 = x/y/z 轴使能; 偏移单位 1/100px, x 随攻方朝向翻转, z 负 = 高于攻方; 持久到下次写入/清零
	public var conMask:Int = 0;
	public var conX:Int = 0;
	public var conY:Int = 0;
	public var conZ:Int = 0;
	/** 被投/弹开释放标记 (59/60 脱离 heldBy 后仍走自身脚本到落地): 1=TY0 弹开(落地→46) 2=TY2 摔出(落地→44/45) */
	public var stateArg2:Int = 0;
	/** 帧 forcing (脚本直写 +204 的等价: 美铃骑乘 197/198/199 等 SeqTable 变体机制覆盖不到的帧) */
	public var frameOverride:Int = -1;

	/** sub_423CF2 (23749-23762): 写拖挂约束六字节 (mask bit0/1/2 = x/y/z) */
	public function dragTo(mask:Int, ox:Int, oy:Int, oz:Int) {
		conMask = mask;
		conX = ox;
		conY = oy;
		conZ = oz;
	}

	/** 释放自己抓住的目标 (投掷/被打断/超时共用) */
	public function dropHeld() {
		if( holding != null ) {
			holding.heldBy = null;
			holding.conMask = 0;
			holding = null;
		}
	}

	function releaseSlam() FighterGrapple.releaseSlam(this);

	/**
	 * 编排直扣血 (sub_41261C 16536-16554): 投技链/骑乘续伤/摇耍/反弹等脚本伤害。
	 * 与 hurtFull 的区别: 不走受击反应分派 (受害者保持被持态)、无命中停顿、不动霸体/连击计量。
	 */
	/** +242 写端压缩 (sub_41EF8A 21419-21458): ≤32 原值; >32 = (3200 + Σ max(800/(k+2),1) + max(100·r/(n+2),1))/100,
	 *  n=(基−32)/8 段数、r=余数 — 每满 8 点的第 k 段只收益 8/(k+2) (400/266/160/114… 递减), 等效软上限 ~55 */
	public static function compressThrow(base:Int):Int {
		if( base <= 0 ) return 1;
		if( base <= 32 ) return base;
		var n = Std.int((base - 32) / 8), r = (base - 32) % 8;
		var sum = 3200;
		for( k in 0...n ) {
			var seg = Std.int(800 / (k + 2));
			if( seg < 1 ) seg = 1;
			sum += seg;
		}
		var rem = Std.int(100 * r / (n + 2));
		if( rem < 1 ) rem = 1;
		sum += rem;
		var v = Std.int(sum / 100);
		return v < 1 ? 1 : v;
	}

	public function syncCarried(st:kd.stage.StageMap) FighterGrapple.syncCarried(this, st);

	/** りばーす(+518) 属性值按 HP 比例放大 (sub_423AC3 L23665-23723):
	 *  v6=+518; has(0x83) → 五档低血缩放一次; has(0x82) → 同式再缩一次 (两技叠加) */
	public function reversValue():Int {
		var v = rev;
		if( hasSkill(0x83) ) v = Std.int(lowHpMul() * v / 100);
		if( hasSkill(0x82) ) v = Std.int(lowHpMul() * v / 100);
		return v;
	}

	/** +470 倒地加时 (sub_41F1A3 21511-21534): +=n 按 (100−5×+472)% 缩放, +472 递增上限 20 */
	public function lieExtend(n:Int) {
		getupTimer += Std.int(n * (100 - 5 * lieExtCount) / 100);
		if( getupTimer < 0 ) getupTimer = 0;
		if( lieExtCount < 20 ) lieExtCount++;
	}

	function startFaceGrab(t:Fighter) FighterGrapple.startFaceGrab(this, t);
	function startLift(t:Fighter) FighterGrapple.startLift(this, t);
	function releaseThrow(kick:Bool) FighterGrapple.releaseThrow(this, kick);

	// ================= 受击与 KO/复活 (委托 FighterDamage) =================
	public static final SE_TABLE:Array<String> = kd.res.SoundBank.SE_TABLE;
	public function hurtFromStage(dmg:Int, type:Int, dir:Int) FighterDamage.hurtFromStage(this, dmg, type, dir);
	public function scriptDamage(dmg:Int, from:Fighter, ?se:String) FighterDamage.scriptDamage(this, dmg, from, se);
	public function hurt(dmg:Int, from:Fighter, type:Int) FighterDamage.hurt(this, dmg, from, type);
	public function hurtFull(dmg:Int, from:Fighter, type:Int, ?se:String) FighterDamage.hurtFull(this, dmg, from, type, se);
	function reactionStateOf(type:Int):Int return FighterDamage.reactionStateOf(this, type);
	public function reactTo(aid:Int, type:Int, dir:Int, forceState = false, attGrade:Int = 0) FighterDamage.reactTo(this, aid, type, dir, forceState, attGrade);
	public function applyDamageFloor(def:kd.parsers.Types.DamageFloorEntry):Bool return FighterDamage.applyDamageFloor(this, def);
	public static function seNameFor(seNo:Int):String return FighterDamage.seNameFor(seNo);
	function bumpFloor(st:kd.stage.StageMap, xPx:Int, yPx = -1) FighterDamage.bumpFloor(this, st, xPx, yPx);
	public function ko() FighterDamage.ko(this);
	public function revive(hp_:Int) FighterDamage.revive(this, hp_);

	/** HP word 增减 (sub_41EE57 21367-21384): 下限 0 上限 MaxHP (word 含库存字节) */
	public function healHp(n:Int) {
		hp += n;
		if( hp < 0 ) hp = 0;
		if( hp > maxHp ) hp = maxHp;
	}

	/** 消滅判定 (sub_41BE56 20150-20154: 槽位存在 && AID∈{78,79,80}) — 终局/名次判定按此, hp==0 但尚在反应/倒地不算 */
	public function gone():Bool {
		return actionId == Aids.DEAD_PRONE || actionId == Aids.DEAD_SUPINE || actionId == Aids.DEAD_GONE;
	}

	// ================= 帧解析与判定框 (委托 FighterAnim) =================
	public function resolveFrame():Int return FighterAnim.resolveFrame(this);

	/** 战斗高度基准 (px, 向上为正): -wz/100 */
	public inline function zPx():Float {
		return -wz / 100.0;
	}

	/** +249 必中位 */
	public inline function fieldHit():Bool {
		return (actionId == Aids.STUN_BURST && animTick >= 60 && animTick < 75)
			|| (actionId == Aids.AURA_PUNCH_RELEASE && chargeLevel >= 3 && attackBox() != null);
	}

	public function attackBox():Null<{ l:Float, t:Float, r:Float, b:Float }> return FighterAnim.attackBox(this);
	public function hurtBox():Null<{ l:Float, t:Float, r:Float, b:Float }> return FighterAnim.hurtBox(this);
	public function currentFrame():Null<kd.parsers.Types.CharGraphicFrame> return FighterAnim.currentFrame(this);
	public function currentLib():Null<Array<kd.parsers.Types.CharGraphicFrame>> return FighterAnim.currentLib(this);
	public function currentPatterns():Array<kd.parsers.Types.TilePattern> return FighterAnim.currentPatterns(this);

	public function setState(aid:Int) {
		if( subActionId == aid ) return;
		// 气条 (L13094-13098): 必杀行动 id>83 +5; 超必杀 id>203 另 -100 (发动门 ki>=100, L10888)
		if( aid > 83 ) addKi(5);
		if( aid > 203 ) addKi(-100);
		subActionId = aid;
		actionSerial++;
	}

	/**
	 * 气条增减 (sub_4239D3 L23631-23659): 仅气功型 (bossType 2/3), clamp 0..300;
	 * 等级 (值/100) 跨越时播 SE — 3 级 dword_4B9A00=表1 Click, 1/2 级 dword_4B9AB4=表46 Command01。
	 */
	public function addKi(delta:Int) {
		if( bossType != 2 && bossType != 3 ) return;
		var oldLv = Std.int(kiValue / 100);
		kiValue += delta;
		if( kiValue < 0 ) kiValue = 0;
		if( kiValue > 300 ) kiValue = 300;
		var lv = Std.int(kiValue / 100);
		if( lv > oldLv ) kd.res.SoundBank.playSe(lv >= 3 ? "Click" : "Command01");
	}

	/** 挑衅/回应台词 (sub_4210A8 L22586-22591: +556=id, +557=60, 播 Command01) */
	public function taunt(id:Int) {
		tauntId = id;
		tauntTimer = 60;
		kd.res.SoundBank.playSe("Command01");
	}

	public function dissolveCombine() FighterGrapple.dissolveCombine(this);

	public function setStateHard(aid:Int) {
		actionId = aid;
		subActionId = aid;
		animTick = 0;
		frameOverride = -1;
		// +253 同提交语义 (直写旁路 onEnterState — 受害弹体系 136/137/138/169/178 全走此口)
		teamHit = teamHitOf(aid);
		actionSerial++;
		resolveFrame();
	}

	/** 运动字段全清零 (原版机关触发 sub_41D580:20711-20720: +372/+376/+364/+368/+340/+344/+348/+352/+356/+360) */
	public function resetMotion() {
		velX = 0; velY = 0; velZ = 0;
		decX = 0; decY = 0;
		bufX = 0; bufY = 0;
		gravity = 0;
		conveyorPrev = 0;
		iceLagX = 0; iceLagY = 0;
	}

	function applyStrikeEntry(aid:Int) FighterGrapple.applyStrikeEntry(this, aid);
	public function syncHeld(st:kd.stage.StageMap) FighterGrapple.syncHeld(this, st);
}
