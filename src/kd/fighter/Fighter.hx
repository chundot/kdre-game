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
		if( invuln > 0 ) invuln--;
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

		// 被同队举起: 输入锁 (跳离除外 10997-11003)
		if( carriedBy != null ) {
			if( input != null )
				tryJump((input.right ? 1 : 0) - (input.left ? 1 : 0), (input.down ? 1 : 0) - (input.up ? 1 : 0));
			return;
		}

		// +222 接击窗武装 (sub_402C05 L10801-10811): !+188 && !+304(链接) && !+480(空手)
		//   && (v59‖v55 新按窗) && +428∈{3..8} → +222=3, 特技 0x85 ドッジテク +3=6 (每 tick 递减 L11904)。
		//   人类 = 键计数新按窗 (+230/+231 按住 1..4 tick, aWindowed); CPU = 虚拟键电平
		//   (L10411-10412: 无新按窗, 按住期间恒视为新按)。武装先于其后的攻击/拾取分派 — 与当 tick
		//   是否出招无关; AID∉{3..8} (奔跑 10/攻击态/被抓) 按键不武装。旧版挂在 attack() → 任意
		//   出招/续招都武装, 等效「按住即永续接击」— 已按 C 锚点勘正回分派层。
		if( bossType == 0 && holding == null && heldBy == null && !holdWeapon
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
			case Aids.COMBINE_WAIT: // 82: A→85 合体绝招 / B→取消跳开 (脑已写键, 须在此消费)
				if( input.pressedA || (brain != null && input.aDown) ) punchAttack();
				else if( input.pressedB || (brain != null && input.bDown) ) kickAttack();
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

	/** 状态计时器/退出 (sub_4097FE 各 case 的 tick 逻辑) */
	function tickState() {
		// 死亡前置 (13069-13076): 44..47 且 hp==0 → 78/79 (写 +432 下 tick 提交, 跳过本态处理)。
		// C 门是 hp 非旗标; dead 在此置位 = 死亡链入场 (+177 同效), hp0 站立/其它反应态不路由
		if( hp <= 0 ) {
			switch( actionId ) {
				case Aids.HELD_FRONT, Aids.HELD_BEHIND: dead = true; setState(Aids.DEAD_PRONE); return;
				case Aids.HELD_SIDE, Aids.HELD_SIDE2: dead = true; setState(Aids.DEAD_SUPINE); return;
				default:
			}
		}
		switch( actionId ) {
			case Aids.READY:
				// 0 开战准备待机 (16325-16375): 120 tick 倒计时, tick>=120 → SA=4 (IDLE_WINK)
				if( animTick >= 120 ) setState(Aids.IDLE_WINK);
			case Aids.SPAWN_WAIT:
				// 1 入场/复活待机 (16302-16322): +176=tick/2%2 本体闪烁 (影子常显), 无输入使能不可行动;
				// tick>=120 → SA=+392?51:4 且 +178=1/+177=0/+176=0 — 可行动当帧无敌与闪烁同灭
				combineHidden = (Std.int(animTick / 2) % 2) == 1;
				if( animTick >= 120 ) {
					combineHidden = false;
					invuln = 0;
					setState(airborne ? Aids.GRAB2 : Aids.IDLE_WINK);
				}
			case Aids.IDLE, Aids.IDLE_WINK, Aids.IDLE_LOOK, Aids.WALK:
				dashFlag = false; // case3 L13141 / case4/5 L13161 每 tick 清 +237
				if( actionId != Aids.WALK ) runTimer = 0; // +448 清零点仅 3/4/5 (13136/13162), 走 6 保留增益
				// 4/5 眨眼/转头: tick>60 → SA=3 (状态表 465/466 行); 投技(58 TY1/TY3)/连打(144/145)/持人打断出口皆入 4, 无此出口则永卡喘气态
				if( actionId != Aids.IDLE && actionId != Aids.WALK && animTick > 60 ) setState(Aids.IDLE);
				if( animTick > 240 ) animTick = 0;
			case Aids.LAND: // 11 急停: tick≥30 → 3 (13509-13516)
				dashFlag = false;
				runTimer = 0; // +448 清零 (L13489)
				if( animTick >= 30 ) setState(Aids.IDLE);
			case Aids.HIT1, Aids.HIT2: // 12/13: tick>6 → 3；+237 落地不清 (C 仅 3/4/5/急停/重置清)
				if( actionId == Aids.HIT2 ) runTimer = 0; // +448 仅 13 清 (L13398), 12 不清
				if( animTick >= 7 ) setState(Aids.IDLE);
			case Aids.KNOCKBACK_L: // 14 腹击预备: tick>15 → 3
				if( animTick >= 16 ) setState(Aids.IDLE);
			case Aids.HIT_BEND: // 15 腹击弯腰: tick>120 → 3
				if( animTick >= 120 ) setState(Aids.IDLE);
			case Aids.HIT_GUARD: // 61 被抓反弹 (14905-14944): 事件驱动
				// +436==0 飞行中 (F49); +436==1 (落地置位) → 打击事件: F28+音+反受伤 (14932); +436==2 && tick>10 → 45 俯卧 (14939-14943)
				if( stateArg0 == 0 ) {
					frameOverride = 49;
				} else if( stateArg0 == 1 ) {
					stateArg0 = 2;
					animTick = 2;
					velX = -Std.int(velX / 2);
					frameOverride = 28;
					var src = throwFrom != null ? throwFrom : (battle != null && stateArg1 >= 0 && stateArg1 < battle.fighters.length ? battle.fighters[stateArg1] : null);
					if( throwDmg > 0 ) {
						scriptDamage(throwDmg, src, "Hit03");
						throwDmg = 0;
					} else {
						kd.res.SoundBank.playSe("Hit03");
					}
					if( airborne ) {
						heldBy = null;
						setState(Aids.LAUNCH_RECOVER); // C L14933-14936: 空中撞击继续击飞，地面等待转俯卧。
					}
				} else if( stateArg0 == 2 ) {
					frameOverride = 28;
					if( animTick > 10 ) {
						frameOverride = -1;
						stateArg0 = 0;
						setState(Aids.HELD_SIDE); // 45 俯卧
					}
				}
			case Aids.SHOCK1, Aids.SHOCK2:
				// 62/63 触电/摇耍共用 (13755-13811): tick1 强制受害 135/89 痉挛并释放; tick≥30 → 4
				if( animTick == 1 && holding != null ) {
					var t = holding;
					if( actionId == Aids.SHOCK1 ) facing = -facing; // 62 自身转身
					t.heldBy = null;
					t.conMask = 0;
					holding = null;
					t.setState(actionId == Aids.SHOCK1 ? Aids.CONVULSE : Aids.CONVULSE2); // 135/89: 走动方向=受害者自身朝向 (tickState 每 tick 重写)
				}
				if( animTick >= 30 ) setState(Aids.IDLE_WINK);
			case Aids.HOLD_FRONT, Aids.HOLD_BACK:
				// 52/53 持人 (15642-15671): 配对破坏 (目标非 54/55) → 强制下帧超时; >120 → 4+释放
				if( holding == null || holding.heldBy != this
					|| (actionId == Aids.HOLD_FRONT ? holding.actionId != Aids.HELD_FRONT2 : holding.actionId != Aids.HELD_BACK2) )
					animTick = 121;
				if( animTick > 120 ) {
					dropHeld();
					setState(Aids.IDLE); // C SA=3 (15666-15671)
				}
			case Aids.HOLD_CARRY:
				// 56 举头顶 (13258-13283): 目标动作≠55 或脱离 → 释放+SA=6(行走)
				if( holding == null || holding.heldBy != this || holding.actionId != Aids.HELD_BACK2 ) {
					dropHeld();
					setState(Aids.WALK);
				}
			case Aids.HELD_FRONT2, Aids.HELD_BACK2:
				// 54/55 被持 (15673-15730): 无挣脱输入; 持人者释放/超时 >120 → 75 (55 超时清自身约束 15718-15721)
				if( heldBy == null || heldBy.holding != this || animTick > 120 ) {
					if( heldBy != null ) heldBy.holding = null;
					heldBy = null;
					conMask = 0;
					setState(Aids.HOLD_WAIT);
				}
			case Aids.CONVULSE, Aids.CONVULSE2:
				// 135/89 痉挛 (27990-28043): 每 tick 恒写位移 = 自身朝向 ±180 (L28006, 恒速踉跄无摩擦衰减 —
				// 旧实现仅 tick1 写一次+减速度 → 半途停住"原地跑"); 帧 36/37(135)·36/38(89) 每 10 tick 交替 (SeqTable);
				// 135 tick1 清命中冷却+攻击数据 +240=10/+248=2 (28011-28016, 89 无此块 → attackPower/hitType 查表);
				// 出口 tick>240(135) / >120(89) → 42 倒地翻滚 (+436=朝向, onEnterState 按 velX 推导同向)
				velX = facing > 0 ? 180 : -180;
				decX = 0;
				if( animTick == 1 ) {
					gravity = 0;
					airborne = false;
				}
				if( animTick > (actionId == Aids.CONVULSE ? 240 : 120) ) setState(Aids.ROLL_SLAM);
			case Aids.THROW_SCREW: // 90 スクリューＰＰ (30116-30190): tick1 伤害基数→受害+242, 腾空 vz=-1200;
				// 受害脱链 → SA=50; 帧 90..94 循环; 弹开段(stateArg0≠0) F25 + 已由落地链释放
				if( animTick == 1 ) {
					if( holding != null ) {
						var d = Std.int(thw * (switch( type ) { case 1: 40; case 2: 35; case 3: 50; case 4: 55; default: 45; }) / 100) + 10;
						if( grab258 == 1 ) d = Std.int(d * 12 / 10) else if( grab258 == 2 ) d = Std.int(d / 2);
						holding.throwDmg = compressThrow(d); // sub_41EF8A 压缩 (30156-30157)
					}
					velX = 0; velY = 0; decX = 0; decY = 0; bufX = 0; bufY = 0;
					velZ = -1200; gravity = 30; airborne = true;
					stateArg0 = 0;
					kd.res.SoundBank.playSe("Special04");
				} else if( holding != null && holding.actionId != Aids.VICTIM_SCREW ) {
					dropHeld(); // 受害脱链 (30183-30188) → SA=50
					setState(Aids.GRAB1);
				}
				if( stateArg0 != 0 ) {
					frameOverride = 25; // +436≠0 → F25 (30171-30175)
					// +304=0 释放 (30171-30175): C 只清攻方侧 — 受害保留回引直至自身二落 → 44
					if( animTick >= 2 && holding != null ) holding = null;
				}
			case Aids.THROW_SPIKE: // 93 ひのたまスパイク (31070-31201): tick1 拳/3+10→受害+242;
				// tick16 跳起 vz=-700; tick36 +436=1 释放受害(Special11); <36 失链 → 50/4; 落地 default → 13
				if( animTick == 1 ) {
					if( holding != null ) {
						var d = Std.int(punch / 3) + 10; // TY 段被 L31103 无条件覆盖 = 死代码
						if( grab258 == 1 ) d = Std.int(d * 12 / 10) else if( grab258 == 2 ) d = Std.int(d / 2);
						holding.throwDmg = compressThrow(d);
					}
					velX = 0; velY = 0; decX = 0; decY = 0; bufX = 0; bufY = 0;
					stateArg0 = 0;
				} else if( holding != null && holding.actionId != Aids.VICTIM_SPIKE ) {
					holding.heldBy = null; // 攻侧 +304=0 (31117-31122); 受害保持 111 翻滚
					holding.conMask = 0;
					holding = null;
				}
				if( animTick == 16 ) {
					velZ = -700; gravity = 30; airborne = true;
					kd.res.SoundBank.playSe("Jump");
				}
				if( animTick == 36 && stateArg0 == 0 ) {
					stateArg0 = 1; // +436=1: 受害侧检测 → 169
					holding = null; // +304=0 释放 (31186-31191); 受害 heldBy 保留至其 tick 检测
					kd.res.SoundBank.playSe("Special11");
				}
				if( animTick > 1 && animTick < 36 && holding == null )
					setState(airborne ? Aids.GRAB1 : Aids.IDLE_WINK); // +392?50:4 (31193-31200)
			case Aids.FACE_GRAB: // 102 あんますぺしゃる (0x66 33056-33088): 特技 0x30 踢树抓脸
				specialOverlay = false;
				if( animTick == 1 && holding != null )
					holding.throwDmg = compressThrow(Std.int(kickVal() / 25)); // sub_41CCEA(1)/25 → +242
				if( animTick >= 5 ) {
					var ph = Std.int((animTick - 5) / 3) % 2;
					frameOverride = ph + 212;
					if( (animTick - 5) % 6 == 3 && holding != null )
						holding.scriptDamage(holding.throwDmg, this, "Hit02"); // dword_4B9A10
				} else frameOverride = 6;
				if( animTick >= 28 || holding == null
					|| (animTick >= 2 && holding.actionId != Aids.VICTIM_FACE_GRAB
						&& holding.subActionId != Aids.VICTIM_FACE_GRAB) ) {
					holding = null; // +304=0 (33085-33086); 受害自行解链
					setState(Aids.IDLE);
				}
			case Aids.THROW_TRIPLE: // 101 さんれんぱんち (32525-32620): tick1 拳×12/100→+242, tick40 重基数拳×18/100;
				// 无速度/无 SE (打击音在受害侧); tick41 释放, tick61 → 3
				if( animTick == 1 && holding != null ) {
					var d = Std.int(12 * punch / 100);
					if( grab258 == 1 ) d = Std.int(d * 12 / 10) else if( grab258 == 2 ) d = Std.int(d / 2);
					holding.throwDmg = compressThrow(d);
				}
				if( animTick == 40 && holding != null ) {
					var d = Std.int(18 * punch / 100);
					if( grab258 == 1 ) d = Std.int(d * 12 / 10) else if( grab258 == 2 ) d = Std.int(d / 2);
					holding.throwDmg = compressThrow(d);
				}
				if( animTick >= 2 && animTick <= 41 && holding != null && holding.actionId != Aids.VICTIM_TRIPLE ) {
					dropHeld(); // 窗口期受害脱链 → SA=3 (32541-32545)
					setState(Aids.IDLE);
				}
				if( animTick == 41 && holding != null ) holding = null; // +304=0 (32602-32605), 受害 tick41 自击飞
				if( animTick >= 61 ) { dropHeld(); setState(Aids.IDLE); } // (32606-32611)
			case Aids.THROW_SHOULDER: // 103 おんそくなげ (case 'g' 33217-33350)
				if( animTick == 1 ) {
					velX = velY = 0; decX = decY = 0; bufX = bufY = 0;
					stateArg0 = 0;
					if( holding != null )
						holding.throwDmg = compressThrow(grabMod258(throwPct(false, 35, 32, 31, 40), 0));
				}
				if( animTick > 1 && animTick < 16 && (holding == null || holding.actionId != Aids.VICTIM_SHOULDER) ) {
					holding = null;
					setState(Aids.IDLE); // SA=3 (33328-33334)
				} else if( holding != null && holding.actionId == Aids.VICTIM_SHOULDER ) {
					if( animTick < 6 ) worldSnap(holding, -1300, -800, false, 15);
					else if( animTick < 12 ) worldSnap(holding, -1400, -900, false, 15);
					else if( animTick < 16 ) worldSnap(holding, 1100, -1200, true, 17);
				}
				if( animTick == 12 ) kd.res.SoundBank.playSe("Karaburi");
				if( animTick == 16 ) {
					facing = -facing;
					holding = null; // +304=0, 受害 heldBy 留到其 t16
				}
				if( animTick >= 20 ) setState(Aids.HIT1);
			case Aids.THROW_SPIN: // 104 だぶるすくりゅー (case 'h' 33374-33492)
				if( animTick == 1 ) {
					kd.res.SoundBank.playSe("Special01");
					if( holding != null ) {
						holding.throwDmg = compressThrow(grabMod258(throwPct(false, 40, 37, 36, 50), 1));
						holding.projAtk = 2 * defVal() + level + holding.level; // +240 (33420-33426)
					}
				}
				if( animTick > 2 && animTick < 61 && (holding == null || holding.actionId != Aids.VICTIM_SPIN) ) {
					holding = null;
					setState(airborne ? Aids.GRAB1 : Aids.HIT1);
				} else if( animTick < 61 && holding != null && holding.actionId == Aids.VICTIM_SPIN ) {
					var ph = Std.int(animTick / 5) % 4;
					velX = fwdVel(300);
					bufX = velX;
					frameOverride = ph + 253;
					var ox = (ph == 1 || ph == 2) ? 400 : -400;
					var oz = ph >= 2 ? -800 : 0;
					worldSnap(holding, ox, oz, true, ph + 63);
				} else if( animTick == 61 ) {
					kd.res.SoundBank.playSe("Hit02");
					holding = null;
					velX = backVel(150);
					bufX = 0; decX = 0;
					velZ = -400; gravity = 30; airborne = true;
					frameOverride = 6;
				} else if( animTick == 65 ) frameOverride = 25;
			case Aids.THROW_HUG: // 105 ごーじゃすぱんち (case 'i' 33536-33633)
				if( animTick == 1 && holding != null )
					holding.throwDmg = compressThrow(grabMod258(throwPct(true, 35, 32, 31, 40), 2));
				if( animTick > 2 && animTick < 58 && (holding == null || holding.actionId != Aids.VICTIM_HUG) ) {
					holding = null;
					setState(Aids.IDLE_WINK);
				}
				if( animTick == 6 ) kd.res.SoundBank.playSe("Tsukitobasi");
				if( animTick == 58 ) holding = null;
				if( animTick >= 90 ) setState(Aids.IDLE_WINK);
			case Aids.THROW_WINDMILL: // 106 ころころどん (case 'j' 33740-33841)
				if( animTick == 1 ) {
					stateArg0 = 0;
					velX = velY = velZ = 0; decX = decY = 0; bufX = bufY = 0; gravity = 0;
					kd.res.SoundBank.playSe("Sliding");
					if( holding != null ) {
						holding.throwDmg = compressThrow(grabMod258(throwPct(false, 35, 35, 30, 45), 2));
						holding.projAtk = thwVal() + defVal() + holding.level;
					}
				}
				if( animTick > 1 && stateArg0 == 0 && (holding == null || holding.actionId != Aids.VICTIM_WINDMILL) ) {
					holding = null;
					setState(Aids.IDLE_WINK);
				}
				if( animTick < 50 ) {
					velX = fwdVel(200);
					bufX = velX;
				}
				if( animTick == 50 ) kd.res.SoundBank.playSe("Tsukitobasi");
				if( animTick == 54 ) {
					stateArg0 = 1;
					kd.res.SoundBank.playSe("Special01");
					holding = null;
				}
				if( animTick >= 88 ) { holding = null; setState(Aids.IDLE_WINK); }
			case Aids.THROW_PIN: // 107 すーぱーげんこつ (case 'k' 33901-34028)
				if( animTick == 1 ) {
					stateArg0 = 0;
					airborne = true;
					throwDmg = compressThrow(grabMod258(throwPct(true, 20, 25, 15, 17), 2));
					if( holding != null ) holding.throwDmg = throwDmg;
				}
				if( animTick > 1 && animTick < 86 && (holding == null || holding.actionId != Aids.VICTIM_PIN) ) {
					holding = null;
					velX = backVel(200);
					velZ = -300; gravity = 30; airborne = true;
					setState(Aids.GRAB1);
				} else if( animTick < 86 && holding != null && holding.actionId == Aids.VICTIM_PIN ) {
					wx = holding.wx;
					wy = holding.wy;
					wz = holding.wz - 2000; // (1,0,1,0,1,-20)
					velX = velY = velZ = 0; gravity = 0; airborne = true;
					if( animTick == 6 ) facing = holding.facing > 0 ? 1 : -1;
					if( animTick >= 6 && animTick < 66 && (animTick - 6) % 10 == 0 ) {
						var chip = Std.int(throwDmg / 6);
						if( chip < 1 ) chip = 1;
						holding.scriptDamage(chip, this, "Hit08");
					}
				}
				if( animTick == 86 && holding != null ) {
					kd.res.SoundBank.playSe("Hit02");
					holding.scriptDamage(throwDmg, this, null);
					holding = null;
					gravity = 0;
				}
				if( animTick == 96 ) {
					velX = backVel(200);
					velZ = -300; gravity = 30; airborne = true;
				}
			case Aids.THROW_OVERHEAD: // 108 同 93 链: tick16 跳, tick36 释放 → 122 → 169
				if( animTick == 1 ) {
					if( holding != null ) {
						var d = Std.int(punchVal() / 3) + 10;
						if( grab258 == 1 ) d = Std.int(d * 12 / 10) else if( grab258 == 2 ) d = Std.int(d / 2);
						holding.throwDmg = d > 0 ? d : 1;
					}
					stateArg0 = 0;
				} else if( holding != null && holding.actionId != Aids.VICTIM_OVERHEAD ) {
					holding.heldBy = null;
					holding.conMask = 0;
					holding = null;
				}
				if( animTick == 16 ) { velZ = -700; gravity = 30; airborne = true; kd.res.SoundBank.playSe("Jump"); }
				if( animTick == 36 && stateArg0 == 0 ) {
					stateArg0 = 1;
					holding = null;
					kd.res.SoundBank.playSe("Special11");
				}
				if( animTick > 1 && animTick < 36 && holding == null )
					setState(airborne ? Aids.GRAB1 : Aids.IDLE_WINK);
			case Aids.VICTIM_SCREW: // 110 (30191-30264): 无约束, 自写 +372 环绕攻体; 首落扣血弹开 (落地链)
				if( animTick == 1 ) {
					velX = 0; velY = 0; decX = 0; decY = 0; bufX = 0; bufY = 0;
					velZ = -1200; gravity = 30; airborne = true;
					stateArg0 = 0;
					conMask = 0; // 清约束, 不走吸附 (30207)
				}
				if( heldBy != null ) {
					if( stateArg0 != 0 ) {
						frameOverride = 17; // +436≠0 → F17 (30211-30214)
					} else {
						var atk = heldBy;
						var phase = Std.int(animTick / 4) % 5;
						facing = atk.facing; // +424 跟随攻朝向 (30225-30239)
						// 每 tick +372 = 目标x − 我x (30254-30255): 相位0 攻后 8px, 相位3 攻前 8px
						if( phase == 0 ) velX = (atk.wx - (atk.facing > 0 ? 800 : -800)) - wx;
						else if( phase == 3 ) velX = (atk.wx + (atk.facing > 0 ? 800 : -800)) - wx;
						else velX = 0;
					}
				} else {
					// 无 +304: 清约束+速度 → 50/3 (30258-30263)
					conMask = 0;
					velX = 0; decX = 0; velY = 0; decY = 0;
					setState(airborne ? Aids.GRAB1 : Aids.IDLE);
				}
			case Aids.VICTIM_SPIKE: // 111 (31202-31252): 约束(1,-16,1,0,0,0) 吸附攻前, tick6 自行起跳 vz=-700;
				// 攻 93 tick36(+436=1) → 169; 攻≠93 → 清约束保持翻滚; 落地 default → 13
				// (C tick1 的 +392=1 是"免离地转下落"豁免 — 复刻地表吸附无此路径, 置空中会立即误判落地)
				if( animTick == 1 ) {
					velX = 0; velY = 0; decX = 0; decY = 0; bufX = 0; bufY = 0;
					conMask = 1 | 2; conX = -16; conY = 0; // x 吸附攻前 16px, y 同高, z 自由 (31215)
				}
				if( animTick == 6 ) { velZ = -700; gravity = 30; airborne = true; } // 比攻早 10 tick 起跳 (31245-31251)
				if( heldBy != null ) {
					if( heldBy.actionId == Aids.THROW_SPIKE && heldBy.stateArg0 == 1 ) {
						facing = heldBy.facing; // 攻朝向 → 169 飞行方向 (C 经 +316 攻参照 31278-31288)
						conMask = 0;
						// heldBy 保留 — C 的 +304 存活至 169 tick1 才清 (31289): memset→+316=+304→+453[攻槽]=-1→+304=0
						// 原写法此处先清 heldBy → 169 tick1 读不到投掷者, 封锁与归属全丢 → 火球回打国夫
						setState(Aids.BODY_PROJECTILE); // → 169 人体弹 (31222-31228)
					} else if( heldBy.actionId != Aids.THROW_SPIKE ) {
						conMask = 0; // 清约束 +304=0, 保持 111 翻滚 (31229-31234)
						heldBy = null;
					}
				} else conMask = 0;
			case Aids.VICTIM_TRIPLE: // 115 (32621-32711): 约束吸附攻前冻结; tick9/25 Hit01, tick41 重拳+自身击飞;
				// tick45 → 29 空中受身; 窗口失链 → SA=76
			if( animTick == 1 ) {
				// +424=(攻朝向==0) (32631): 面向攻方 — tick41 击飞 +340=70×((+424==0)−(+424))
				// 背向自身朝向 = 远离攻方; 旧码写成与攻同向 → 第三拳漂移冲向攻方 (2026-09 勘误)
				if( heldBy != null ) facing = heldBy.facing > 0 ? -1 : 1;
					velX = 0; velY = 0; decX = 0; decY = 0; bufX = 0; bufY = 0;
					conMask = 1 | 2; conX = -16; conY = 0; // (1,-16,1,0,0,0) (32641)
				}
				if( animTick > 1 && animTick < 33 ) {
					velX = 0; velY = 0; velZ = 0; decX = 0; decY = 0; gravity = 0; airborne = false; // 冻结 (32652-32659)
				}
				if( heldBy == null && animTick < 41 ) {
					conMask = 0;
					velX = 0; velY = 0; velZ = 0; decX = 0; decY = 0; gravity = 0;
					setState(76); // SA=76 窗口失败 (32697-32710)
				}
				if( (animTick - 1) % 16 == 8 && animTick < 41 && heldBy != null )
					scriptDamage(throwDmg, heldBy, "Hit01"); // tick9/25 (32673-32677)
				if( animTick == 41 && heldBy != null ) {
					// 第三拳 (tick40 新基数) + 自身击飞: +340=±70(按自身朝向后方的反向), +348=-650, +360=25 (32680-32689)
					scriptDamage(throwDmg, heldBy, "Hit02");
					airborne = true;
					velX = facing > 0 ? -70 : 70;
					velZ = -650;
					gravity = 25;
					heldBy = null;
					conMask = 0;
				}
				if( animTick >= 45 ) setState(Aids.LAUNCH_RECOVER); // SA=29 空中受身 (32691-32695)
			case Aids.VICTIM_FACE_GRAB: // 116 (0x74 33089-33133): 身前 16px、tick≥5 抬 z−4px
				specialOverlay = false;
				if( heldBy != null ) {
					var hx = heldBy.wx + (heldBy.facing > 0 ? 1600 : -1600);
					wx = hx;
					wy = heldBy.wy;
					if( animTick >= 5 ) {
						wz = heldBy.wz - 400;
						airborne = true;
						velZ = 0;
						gravity = 0;
						var ph = Std.int((animTick - 5) / 3) % 2;
						frameOverride = stateArg0 != 0 ? ph + 27 : 18 - ph;
					}
				}
				if( animTick >= 28 || heldBy == null
					|| (animTick >= 2 && heldBy.actionId != Aids.FACE_GRAB
						&& heldBy.subActionId != Aids.FACE_GRAB) ) {
					heldBy = null;
					conMask = 0;
					if( animTick >= 28 ) getupTimer = Std.int(getupTimer / 2); // +470/=2 仅满 28t
					airborne = false;
					velX = velY = velZ = 0;
					gravity = 0;
					setState(stateArg0 != 0 ? Aids.HELD_SIDE : Aids.HELD_FRONT);
				}
			case Aids.VICTIM_SHOULDER: // 117 (case 'u' 33351-33373)
				if( animTick == 1 ) { conMask = 0; airborne = true; }
				if( animTick == 16 && heldBy != null ) {
					scriptDamage(throwDmg, heldBy, "Hit02");
					heldBy = null;
					conMask = 0;
					velX = backVel(150);
					velZ = -300; gravity = 30; airborne = true;
				}
				if( animTick > 1 && animTick < 16 && (heldBy == null || heldBy.actionId != Aids.THROW_SHOULDER) )
					grabFailDrop();
			case Aids.VICTIM_SPIN: // 118 (case 'v' 33493-33535)
				if( animTick == 1 ) {
					airborne = true;
					conMask = 0;
					// +453[+304]=-1 定向封锁 (L33501): 弹体化后不再命中投掷者本人 (队友照打, +253=1)
					if( battle != null && heldBy != null ) battle.blockHitPair(this, heldBy);
				}
				if( animTick > 2 && animTick < 61 && (heldBy == null || heldBy.actionId != Aids.THROW_SPIN) )
					grabFailDrop();
				if( animTick == 61 ) {
					if( heldBy != null ) scriptDamage(throwDmg, heldBy, null);
					heldBy = null;
					conMask = 0;
					velX = fwdVel(150);
					velZ = -400; gravity = 30; airborne = true;
					frameOverride = 17;
				}
			case Aids.VICTIM_HUG: // 119 (case 'w' 33634-33739)
				if( animTick == 1 ) {
					stateArg0 = 0;
					velX = velY = velZ = 0; decX = decY = 0; bufX = bufY = 0; gravity = 0;
					dragTo(3, 0, 0, 0); // (1,0,1,0,0,0) xy 钉攻方, z 自由
				}
				if( animTick > 2 && animTick < 58 && (heldBy == null || heldBy.actionId != Aids.THROW_HUG) ) {
					stateArg0 = 5;
					heldBy = null;
					bufX = bufY = 0;
					conMask = 0;
				}
				if( animTick == 6 && stateArg0 != 5 ) {
					airborne = true;
					velZ = -800; gravity = 30;
				}
				if( animTick == 57 && heldBy != null && stateArg0 == 0 ) {
					scriptDamage(throwDmg, heldBy, "Hit02");
					facing = heldBy.facing > 0 ? -1 : 1;
					throwFrom = heldBy;
					heldBy = null;
					conMask = 0;
					velZ = 0; gravity = 0;
				}
				if( animTick == 59 && stateArg0 == 0 ) {
					kd.res.SoundBank.playSe("Cheer");
					velX = backVel(300);
					velZ = -800; gravity = 30; airborne = true;
				}
				// 翻滚拖尾 type18 (L33723-33737): tick≥59 每 10t 原地留痕 (owner=0 世界锚定), +436==0 成功支
				if( animTick >= 59 && animTick % 10 == 0 && stateArg0 == 0 && battle != null ) {
					var ay = battle.map != null ? battle.map.anchorY() : 32;
					battle.pushFx({ owner: null, type: 18, age: -1,
						x: Std.int(wx / 100), y: Std.int(ay + (wy + wz) / 100), param: facing > 0 ? 0 : 1 });
				}
			case Aids.VICTIM_WINDMILL: // 120 (case 'x' 33842-33900)
				if( animTick == 1 ) {
					stateArg0 = 0;
					velX = velY = velZ = 0; decX = decY = 0; bufX = bufY = 0; gravity = 0;
					if( heldBy != null ) facing = heldBy.facing > 0 ? 1 : -1;
					dragTo(3, -16, 0, 0);
				}
				if( animTick > 1 && stateArg0 == 0 && (heldBy == null || heldBy.actionId != Aids.THROW_WINDMILL) )
					grabFailDrop();
				if( animTick > 1 && heldBy != null && heldBy.actionId == Aids.THROW_WINDMILL && heldBy.stateArg0 == 1 ) {
					throwFrom = heldBy;
					heldBy = null;
					conMask = 0;
					stateArg0 = 1;
				}
				if( stateArg0 == 1 ) {
					velX = fwdVel(400);
					bufX = velX;
					frameOverride = Std.int((animTick - 1) / 3) % 4 + 234;
				}
			case Aids.VICTIM_PIN: // 121 (case 0x79 34033-34113)
				if( animTick == 1 ) {
					velX = velY = velZ = 0; decX = decY = 0; bufX = bufY = 0; gravity = 0;
					conMask = 0;
				}
				if( animTick > 1 && animTick < 86 && (heldBy == null || heldBy.actionId != Aids.THROW_PIN) )
					grabFailDrop();
				if( animTick >= 108 ) {
					heldBy = null;
					conMask = 0;
					setState(Aids.HELD_FRONT);
				}
			case Aids.VICTIM_OVERHEAD:
				if( animTick == 1 && heldBy != null ) { dragTo(3, -16, 0, 0);
					// +453[+304]=-1 定向封锁 (L33859): 同 118 — 弹体不命中投掷者本人
					if( battle != null ) battle.blockHitPair(this, heldBy); }
				if( animTick == 6 ) { velZ = -700; gravity = 30; airborne = true; }
				if( heldBy != null && heldBy.actionId == Aids.THROW_OVERHEAD && heldBy.stateArg0 == 1 ) {
					setState(Aids.BODY_PROJECTILE);
				} else if( heldBy != null && heldBy.actionId != Aids.THROW_OVERHEAD ) {
					heldBy = null;
					conMask = 0;
				}
			case Aids.BODY_PROJECTILE: // 169 人体弹 (31253-31308): +240=+242 弹体攻击力, 每 3 tick 威力增长;
				// +372=∓700 水平 + +348=+700 匀速下砸 (gravity=0); 命中过(+436=dir) → F17; 落地 → 13
				if( animTick == 1 ) {
					var dir = heldBy != null ? heldBy.facing : facing;
					facing = dir;
					velX = dir > 0 ? 700 : -700; // 攻朝向匹配取反 (31278-31288)
					velZ = 700;
					gravity = 0;
					airborne = true;
					if( battle != null ) battle.clearHitMarks(this); // memset +453/+461 (31256-31257): 弹体先清受害者旧标
					projAtk = throwDmg; // +240=+242 (31263): 第三方弹体攻击力基数
					throwFrom = heldBy; // +316=+304 无条件 (31277): 落地自伤记功给投者; 无持者则清旧值
					// +453[+304槽]=-1 / +304=0 (31278-31289): 仅豁免投掷者本人, 不豁免其队友
					if( heldBy != null ) {
						if( battle != null ) battle.blockHitPair(this, heldBy);
						heldBy = null;
					}
					conMask = 0;
					stateArg0 = 0;
				}
				if( stateArg0 == 0 ) {
					if( animTick % 3 == 0 ) throwDmg++; // ++(+242) 每 3 tick (31303-31304)
					projAtk++; // +240 每 tick +1 (31305): 对第三方威力比落地自伤涨得快
					frameOverride = 123;
				} else frameOverride = 17;
			case Aids.DEAD_PRONE, Aids.DEAD_SUPINE: // 78/79 死亡受身 (15853-15872): tick==3 GoodBy 音+177(不可选中); ≥80 → 80 消滅
				if( animTick == 3 ) kd.res.SoundBank.playSe("GoodBy");
				if( animTick >= 80 ) setState(Aids.DEAD_GONE);
			case Aids.DEAD_GONE: // 80 消滅 (16246-16301): 无出口永留; 掉落在 onEnterState
				{}
			case Aids.LIFT_BODY: // 64 (15727-15761): F6; tick>8 挂接检查 sub_41714D (18048-18054)
				if( animTick > 8 ) {
					if( liftTarget != null && (liftTarget.actionId == Aids.HELD_FRONT || liftTarget.actionId == Aids.HELD_SIDE)
						&& liftTarget.carriedBy == null && liftTarget.subActionId == liftTarget.actionId ) {
						holdPartner = liftTarget; // 举起成立: +288/+304 (下一 tick 起 sub_417780 吸到头顶)
						liftTarget.carriedBy = this;
					} // else 举起落空: 体已起身/被搬 (+288=0/+304=0, 15748-15756)
						liftTarget = null;
						setState(dashFlag && (input != null && input.dashDown) ? Aids.RUN : Aids.IDLE); // SA=+237?10:3 (L15734)
				}
			case Aids.THROWN_B: // 73 被举者挣脱 (case 'I' L15511-15582): tick1 +292=0/+392=1 + 约束吸附搬运者;
			// F6→F259→F258, tick12 Hit02; ≥20 或 配对破裂 → 清吸附 → 50 下落 (+360=30)
			if( animTick == 1 ) {
				carriedBy = null; // +292=0 (L15518): syncCarried 停止, 改用 glueTo 吸附
				airborne = true;  // +392=1 (L15519)
				velX = velY = velZ = 0;
				gravity = 0;
			}
			if( glueTo != null ) { // 约束 (1,0,1,0,1,-20) 等价: x/y 随搬运者, z = 搬运者 z−20px
				wx = glueTo.wx;
				wy = glueTo.wy;
				wz = glueTo.wz - 2000;
			}
			frameOverride = animTick < 4 ? 6 : (animTick < 12 ? 259 : 258);
			if( animTick == 12 ) kd.res.SoundBank.playSe("Hit02"); // dword_4B9A10
			if( animTick >= 20 || (animTick > 1 && (glueTo == null || glueTo.actionId != Aids.CARRY_RELEASE)) ) {
				var cv = glueTo;
				glueTo = null;
				if( cv != null && cv.holdPartner == this ) cv.holdPartner = null; // +288 收尾
				gravity = 30; // +360=30
				setState(Aids.GRAB1); // +432=50 下落 (L15579)
			}
		case Aids.CARRY_RELEASE: // 74 搬运者承接 (case 'J' L15534-15582): tick1 空中清八速; F14→F13;
			// 出口 tick≥20 或 配对破裂 → Down02 音 + 40 强制下坠 (落地 46 起身 = 被挣脱踉跄, 非击倒受击态)
			if( animTick == 1 && airborne ) velX = velY = velZ = 0;
			frameOverride = animTick < 12 ? 14 : 13;
			if( animTick >= 20 || (animTick > 1 && (holdPartner == null || holdPartner.actionId != Aids.THROWN_B)) ) {
				var rv = holdPartner;
				holdPartner = null; // +304=0 (L15581)
				if( rv != null && rv.carriedBy == this ) rv.carriedBy = null;
				if( rv != null && rv.glueTo == this ) rv.glueTo = null;
				kd.res.SoundBank.playSe("Down02"); // dword_4B9A48
				airborne = true; // C 落地分派触发=下落触地: 平地承接也须经 40 下坠→落地(46/13) 链, 否则 velZ=800 无落地事件卡 40
				setState(Aids.S40); // +432=40 (L15580)
			}
		case Aids.THROW_BODY_A, Aids.THROW_BODY_B: // 65/67 地面投出 (15762-15790): F29 恒, tick1 Karaburi, tick>20→4
				if( animTick == 1 ) kd.res.SoundBank.playSe("Karaburi"); // dword_4B9A08=SE3
				if( animTick > 20 ) setState(Aids.IDLE_WINK);
			case Aids.THROW_BODY_AIR, Aids.THROW_BODY_B_AIR: // 66/68 空中投出: 无 tick 出口, 落地走 default 分派
				if( animTick == 1 ) kd.res.SoundBank.playSe("Karaburi");
			case Aids.STOMP_STAND: // 69 (13559-13585): 恒 F56, 每 tick 吸附体位置 (sub_417780 18250-18259); 体 ∉44..47 → 12
				frameOverride = 56;
				// 目标==71 (0x8B 反杀举投) → 骑者被摔 72 (L13565-13568)
				if( mountTarget != null && mountTarget.actionId == Aids.HOIST ) {
					throwFrom = mountTarget;
					mountTarget = null;
					setState(Aids.THROWN_F);
					return;
				}
				if( mountTarget == null || mountTarget.actionId < Aids.HELD_FRONT || mountTarget.actionId > Aids.HELD_SIDE2 ) {
					mountTarget = null;
					setState(Aids.HIT1); // C SA=12 (13573-13579)
					return;
				}
				wx = mountTarget.wx; wy = mountTarget.wy; wz = mountTarget.wz;
			case Aids.STOMP_HIT: // 70 (13586-13630): <8 F57 / 8..9 F58; tick8 直扣 拳/15 + 体 44→46/45→47 (sub_417C15); ≥20 → 69
				frameOverride = animTick < 8 ? 57 : 58;
				if( mountTarget != null && mountTarget.actionId == Aids.HOIST ) {
					throwFrom = mountTarget;
					mountTarget = null;
					setState(Aids.THROWN_F);
					return;
				}
				if( mountTarget == null || mountTarget.actionId < Aids.HELD_FRONT || mountTarget.actionId > Aids.HELD_SIDE2 ) {
					mountTarget = null;
					setState(Aids.HIT1);
					return;
				}
				if( animTick == 8 ) {
					mountTarget.scriptDamage(Std.int(punch / 15), this, "Hit01"); // dword_4B9A0C=SE4 (13598-13604)
					if( !mountTarget.dead ) // 44→46 / 45→47 翻身 (18383-18399)
						mountTarget.setStateHard(mountTarget.actionId == Aids.HELD_FRONT ? Aids.HELD_BEHIND : Aids.HELD_SIDE2);
				}
				if( animTick >= 20 ) setState(Aids.STOMP_STAND);
			case Aids.HOIST: // 71 平台举投 (L13631-13689): 帧走 SeqTable (24/249/250/251/252)
				if( animTick == 1 ) kd.res.SoundBank.playSe("Tsukami");  // dword_4B9A1C
				if( animTick == 13 ) kd.res.SoundBank.playSe("Down01");  // dword_4B9A14
				if( animTick >= 22 ) {
					facing = -facing; // t22 转身 (L13671)
					// +304 目标∈{44,45} → 反骑回去: 目标重新被踩标记 + 起身计时增益 (sub_417BBB)
					if( mountTarget != null && (mountTarget.actionId == Aids.HELD_FRONT || mountTarget.actionId == Aids.HELD_SIDE) ) {
						mountTarget.steppedBy = this;
						mountTarget.lieExtend(reversValue() + 60);
						setState(Aids.STOMP_STAND);
					} else {
						mountTarget = null;
						setState(Aids.IDLE);
					}
					return;
				}
			case Aids.THROWN_F: // 72 平台被投 (L13690-13754): t1 +436=同向标/+223=127; +304 每 tick 守卫; t21 → 44/45
				if( throwFrom == null ) { // +304==0 → SA=3 每 tick (13691/13750-13752)
					setState(Aids.IDLE);
					return;
				}
				if( animTick == 1 )
					stateArg0 = (facing == throwFrom.facing) ? 1 : 0;
				if( stateArg0 == 0 ) // 背向帧支 (L13724-13741): <9→13 / 9-12→26 / 13-16→28 / ≥17→27
					frameOverride = animTick < 9 ? 13 : animTick < 13 ? 26 : animTick < 17 ? 28 : 27;
				if( animTick >= 21 ) {
					setState(stateArg0 == 1 ? Aids.HELD_FRONT : Aids.HELD_SIDE);
					return;
				}
			case Aids.ACTION_STOMP_RAPID: // 100 マッハきうきう (32482-32524): 3 轮每轮 6t, tick 1/7/13 扣血, tick 6/12/18 压制翻滚 (特技 0x2A)
				if( mountTarget == null || mountTarget.actionId < Aids.HELD_FRONT || mountTarget.actionId > Aids.HELD_SIDE2 ) {
					mountTarget = null;
					setState(Aids.HIT1);
					return;
				}
				wx = mountTarget.wx; wy = mountTarget.wy; wz = mountTarget.wz;
				if( (animTick - 1) % 6 == 0 ) {
					var dmg = Std.int(Math.max(1, punch / 60));
					mountTarget.scriptDamage(dmg, this, "Hit01");
				}
				if( (animTick - 1) % 6 == 5 ) {
					if( mountTarget.actionId == Aids.HELD_BEHIND ) mountTarget.setStateHard(Aids.HELD_FRONT);
					else if( mountTarget.actionId == Aids.HELD_SIDE2 ) mountTarget.setStateHard(Aids.HELD_SIDE);
				}
				if( animTick >= 19 ) setState(Aids.STOMP_STAND);
			case Aids.MACH_FUMIFUMI: // 148 マッハふみふみ (case 0x94 L29564-29591): 特技 5 站立快速踩踏
				//   tick1: +436=0, +340/+344/+348/+352/+360 清 (仅 tick1), memset, +240=kick,
				//   +248=255 连打 (无 hitstop, hitType=-1), +212=0; 每 tick F=6*(t/4%2)+55;
				//   每 8t memset + +424 翻转 (memset 由 isMemsetTick(148)=t%8==0 承);
				//   伤害走普通攻击框扫描 (F55 有框 [-7,-8,6,3], F61 无框 → 该段不打), 站立/倒地皆吃
				if( animTick == 1 ) velX = velY = velZ = decX = decY = gravity = 0;
				frameOverride = 6 * (Std.int(animTick / 4) % 2) + 55;
				if( animTick % 8 == 0 ) facing = -facing;
				if( animTick >= 40 ) setState(Aids.IDLE);
			case Aids.HELD_FRONT, Aids.HELD_SIDE: // 44/45 仰/俯卧 (2026-09 像素勘误): +470 每 tick -1, 归零 → 48 (15438-15461)
				if( getupTimer > 0 ) getupTimer--;
				// C 原版无 carriedBy 门 (15438-15461 无 +292 读点): 被举中照常起身,
				// 48 tick1 再按队伍分派挣脱对 73/74 或同队粘头 (16403-16414)
				if( getupTimer <= 0 ) setState(Aids.GETUP);
			case Aids.HELD_BEHIND, Aids.HELD_SIDE2: // 46/47 起身中: 归零→48; 未归零且 >12 → 回卧 (15462-15505)
				if( getupTimer > 0 ) getupTimer--;
				if( getupTimer <= 0 ) setState(Aids.GETUP);
				else if( animTick > 12 ) setState(actionId == Aids.HELD_BEHIND ? Aids.HELD_FRONT : Aids.HELD_SIDE);
			case Aids.HELD_GROUND: // 60 被抓·背后 (58/182 配对, sub_4097FE 14711-14904): 变体 = stateArg1 (+324 攻方流派快照)
				if( heldBy == null && airborne && gravity == 0 && velZ == 0 ) gravity = 16; // 攻方中断 (死亡/松手) 悬空冻结兜底: 恢复重力 → 触地分派
				if( heldBy == null && subActionId != Aids.HIT_GUARD && (stateArg2 == 0 || !airborne) ) {
					// sa2=1 弹开中 heldBy 断链: 空中继续飞 (落地→46); 贴地死态也放行回 3
					conMask = 0;
					setState(Aids.IDLE);
				} else if( stateArg1 == 3 && animTick >= 16 ) {
					// TY3: tick16 释放 → 61 被抓反弹 (14846-14855): +340=+600 仅攻朝右取负 = 甩向攻方身后
					var h = heldBy != null ? heldBy : throwFrom;
					var fdir = (h != null && h.facing > 0) ? 1 : -1;
					if( h != null ) {
						throwFrom = h;
						h.holding = null;
					}
					conMask = 0;
					setState(Aids.HIT_GUARD);
					velX = -600 * fdir; // 攻方朝向反向 (旧码 +600×fdir 朝前 = 方向反)
					decX = 10 * fdir;
					velZ = -50;
					gravity = 10;
					airborne = true;
					stateArg0 = 0; // 0 = 飞行中
				} else if( heldBy != null ) {
					var h = heldBy;
					// 摔击 (14745/14887): TY1 tick24 → Hit02, TY0 tick24 → Hit03; 全额 = tick1 预写 +242; TY2 由攻方落地事件结算
					if( stateArg1 == 1 ) {
						airborne = true; // C L14730-14732 每 tick +392=1: 举顶/下落/悬空冻结全段滞空
						if( animTick == 10 ) {
							velZ = 0;
							gravity = 16; // Z 约束已解 (攻方 L14498): 纯自由落体, 无 wz 写死轨迹
						} else if( animTick == 24 ) {
							// C L14741-14748: vz/az 冻结在物理落点 (平地 ~7px 悬空), 不写 wz — 砸地是脚本事件
							velZ = 0;
							gravity = 0;
							scriptDamage(throwDmg, h, "Hit02");
							kd.res.SoundBank.playSe("Down01");
						} else if( animTick >= 35 && stateArg2 == 0 ) {
							// C L14751-14756: 清全约束 + 微弹 → 自由落体, 触地分派 → 44 (17615-17622)
							conMask = 0;
							stateArg2 = 1;
							velZ = -16;
							gravity = 16;
						}
					} else {
						if( animTick == 24 && stateArg1 != 2 && stateArg1 != 3 )
							scriptDamage(throwDmg, h, "Hit03");
						// TY2 (功夫): 攻方未落地 (+436==0) 且 ≥20 → 受害转向背对攻方 (14776 区 +223 翻转)
						if( stateArg1 == 2 && animTick >= 20 && h.airborne ) facing = h.facing > 0 ? -1 : 1;
						if( (stateArg1 == 2 && animTick > 34) || (stateArg1 == 0 && animTick >= 54) ) {
							h.holding = null;
							heldBy = null;
							conMask = 0; // 自释放清 dragTo 残留约束 (防落地卡态)
							setState(Aids.HELD_FRONT);
						}
					}
				}
			case Aids.HELD_AIR: // 59 被抓·正面 (57 配对, 14150-14443): 骑乘 (+188==1) 自同步 / 其余按 +324 变体
				if( heldBy == null && stateArg2 == 0 ) {
					conMask = 0;
					setState(Aids.HELD_FRONT);
				} else if( heldBy != null && heldBy.bossType == 1 ) {
					// 美铃骑乘 (攻 +188==1, 14163-14227): 每 tick 自同步 (syncHeld 豁免) —
					// 侧上方 12px/13px; tick1-45 帧梯 (tick-1)%5==0→198 否则 197, 46-49→199, 50→197+换侧
					var h = heldBy;
					var fdir = h.facing > 0 ? 1 : -1;
					airborne = true;
					gravity = 0;
					facing = -fdir; // tick1 +424=(攻+424==0): 面向攻方 (每 tick 重写同值等价持久)
					var tx = h.wx + fdir * 1200;
					// 帧 (14195 区): (tick-1)/5 %3==0 → F198 (tick 1-5/16-20/31-35), 其余 F197
					frameOverride = Std.int((animTick - 1) / 5) % 3 == 0 ? 198 : 197;
					if( animTick >= 46 && animTick <= 49 ) {
						tx = h.wx + fdir * 200;
						frameOverride = 199;
						facing = fdir; // 46-49: +223=攻朝向+1
					} else if( animTick == 50 ) {
						tx = h.wx - fdir * 1200;
						frameOverride = 197;
						facing = -fdir; // tick50 +424 取反
					}
					wx = tx;
					wy = h.wy;
					wz = h.wz - 1300; // z = 攻 z − 1300 (骑在上方 13px)
					velX = velY = velZ = 0;
					bufX = bufY = 0;
					// 骑乘周期伤害: (tick-1)%15==5 → 3×(+242)/4 (14204-14205; 无上限门,
					// tick51 当 tick 先结算再释放 — 全程 6/21/36/51 四次; scriptDamage 已记 credit)
					if( (animTick - 1) % 15 == 5 )
						scriptDamage(Std.int(throwDmg * 3 / 4), h);
					if( animTick == 51 ) {
						// 释放 → 38 (14215-14227): +372=±350, +348=-500, +360=30 → 落地分派 44/45
						h.holding = null;
						heldBy = null;
						conMask = 0;
						frameOverride = -1;
						bufX = fdir * 350; // +372=±350 (持久层; 非 +340 意图速)
						velZ = -500;
						gravity = 30;
						setState(Aids.S38);
					}
				} else if( heldBy != null ) {
					var h = heldBy;
					var dmg = throwDmg; // +242 (57 tick1 预写): TY1 tick5/24 分段、TY3/TY0 摔击全额均取此值
					switch( stateArg1 ) {
						case 1: // TY1 拳击 (14233-14270): tick5 +424取反+转身 +242/3, tick24 2×+242/3 (Hit02); tick28 → 44
							if( animTick == 5 ) facing = -facing; // L14252: +424 = (+424==0) 朝向翻转
							if( animTick == 5 || animTick == 24 )
								scriptDamage(animTick == 5 ? Std.int(dmg / 3) : Std.int(dmg * 2 / 3), h, "Hit02");
							if( animTick >= 28 ) {
								h.holding = null;
								heldBy = null;
								conMask = 0;
								setState(Aids.HELD_FRONT); // C 无 dead 门: 死亡路由交给死亡前置 (13073-13080)
							}
						case 3: // TY3 柔道 (14321-14363): tick16 摔伤 (音效 4B9A10); ≥40 → 44
							if( animTick == 16 ) scriptDamage(dmg, h, "Hit03");
							if( animTick >= 40 ) {
								h.holding = null;
								heldBy = null;
								conMask = 0;
								setState(Aids.HELD_FRONT); // C 无 dead 门: 死亡路由交给死亡前置 (13073-13080)
							}
						case 2: // TY2 功夫 (14271-14320): 无固定 tick — 受害每 tick 轮询攻方 +436 (sub_426010)
							// 攻方首落置 +436=1 → 受害清约束 (+436=1); 次 tick 吸自己脚下地面+全额伤害 (+436=2);
							// 再次 tick 弹起释放 (+436=3): vz=-200, az=20, +372=±100 攻方朝向前向; 落地 → 44/45
							if( stateArg0 == 0 ) {
								facing = h.facing; // +424=攻+424 每 tick 拷贝 (L14307)
								if( h.stateArg0 != 0 ) { conMask = 0; stateArg0 = 1; }
							} else if( stateArg0 == 1 ) {
								stateArg0 = 2;
								airborne = false; // +392=0
								if( battle != null && battle.map != null ) {
									var g2 = battle.map.groundPx(Std.int(wx / 100), Std.int(wy / 100));
									if( g2 != kd.stage.StageMap.WALL && g2 != kd.stage.StageMap.PIT )
										wz = -g2 * 100; // +336=−100×地面(我x,我y)
								}
								scriptDamage(dmg, h, "Hit03"); // sub_41261C(+242 全额)
							} else if( stateArg0 == 2 ) {
								stateArg0 = 3;
								stateArg2 = 2; // 弹起释放链 → 落地分派 44/45
								h.holding = null;
								heldBy = null;
								frameOverride = 18; // +436==2→3 过渡写 +204=18 (L14295)
								velZ = -200;
								gravity = 20;
								velX = (h.facing > 0 ? 1 : -1) * 100; // +372=±100 持久动量: 空中(+392=1)无摩擦恒速; 落地提交 44/45 走 sub_409273 default 支 +392=0 (L12976-12984) → LABEL_565 摩擦 ×50%/tick (L17865-17871) 倒地即停
								decX = 0;
								airborne = true;
							}
						default: // TY0 格斗 (14368-14439): tick49 摔伤 (4B9A20); tick56 弹开; >100 → 3
							if( animTick == 49 ) scriptDamage(dmg, h, "Hit03");
							if( animTick >= 56 && heldBy != null ) {
								h.holding = null;
								heldBy = null;
								conMask = 0;
								stateArg2 = 1; // 弹开释放 → 落地分派 46 (17591-17604 未约束支)
								velX = (h.facing > 0 ? 1 : -1) * 100; // +372=±100 持久动量: 空中(+392=1)无摩擦恒速; 落地提交 46 走 sub_409273 default 支 +392=0 (L12976-12984) → LABEL_565 摩擦 ×50%/tick (L17865-17871) 倒地即停
								decX = 0;
								velZ = -250;
								gravity = 30;
								airborne = true;
							}
							if( animTick > 100 && heldBy == null ) setState(Aids.IDLE);
					}
				}
			case Aids.GRAB_MOUNT: // 57 骑乘压制 (13809-14149)
				if( animTick == 1 && holding != null && holding.heldBy == this ) {
					// 57 tick1 预写受害 +242 (13810-13842): 投×TY% (28/27/26/30) ×(+258: 1→×12/10, 2→×7/10), 经压缩
					var pct = switch( type ) { case 1: 27; case 2: 26; case 3: 30; default: 28; };
					var b = Std.int(thwVal() * pct / 100);
					if( grab258 == 1 ) b = Std.int(b * 12 / 10) else if( grab258 == 2 ) b = Std.int(b * 7 / 10);
					holding.throwDmg = compressThrow(b);
				}
				if( bossType == 1 ) {
					// 美铃真骑乘 (13848-13879): tick1 清受害约束 (位置改受害自同步);
					// 帧 53/54/55 循环 → ≥46:56 → ≥50:57; tick51 释放 (+304=0); tick68 退出翻面向 3
					if( holding != null && holding.heldBy == this ) {
						if( animTick == 1 ) holding.dragTo(0, 0, 0, 0);
						if( animTick >= 50 ) frameOverride = 57;
						else if( animTick >= 46 ) frameOverride = 56;
						else frameOverride = Std.int((animTick - 1) / 5) % 3 + 53;
						if( animTick == 51 ) dropHeld();
					}
					// 配对破坏/释放后: 仅 tick<51 退出 (C: tick<51 且 +304==0); 之后脚本照走到 68
					if( (holding == null || holding.heldBy != this) && animTick < 51 ) {
						facing = -facing; // +424 取反
						setState(Aids.IDLE);
					} else if( animTick >= 68 ) {
						facing = -facing;
						frameOverride = -1;
						setState(Aids.IDLE);
					}
				} else if( type == 2 ) {
					// TY2 功夫 (14024-14068): tick1 前 16; tick8 前 8 + 携受害腾空 vz=-380 g20;
					// 首落 +436=1 (tryLandBounce) → tick≥8 && +436!=0 → +204=5 + +304=0 (L14055-56, 落地后首个脚本 tick 解配);
					// 受害伤害/分离由受害 59 脚本轮询 +436 自结算; 二次落地 → 12 (17719-17731 组)
					if( holding != null && animTick == 1 ) holding.dragTo(7, -16, 0, 0);
					if( animTick == 8 ) {
						if( holding != null ) holding.dragTo(7, -8, 0, -8);
						velZ = -380;
						gravity = 20;
						airborne = true;
					}
					if( animTick >= 8 && stateArg0 != 0 ) holding = null; // +304=0 (F5 落地帧在 resolveFrame)
				} else {
					// 分 TY 拖挂写点 (13883-14147): 受害被"焊"在攻方相对偏移处逐 tick 跟随;
					// 受害提前弹开/死亡不打断攻方脚本 (TY0 无 +304 检查, C 13950-13954 纯计时退出)
					if( holding != null ) {
						if( type == 0 ) {
							// TY0 格斗: tick1 前16 → 5 前8举4 → 9 后8举8 → 41 前10举16 → 49 前16
							if( animTick == 1 ) holding.dragTo(7, -16, 0, 0);
							if( animTick == 5 ) holding.dragTo(7, -8, 0, -4);
							if( animTick == 9 ) holding.dragTo(7, 8, 0, -8);
							if( animTick == 41 ) holding.dragTo(7, -10, 0, -16);
							if( animTick == 49 ) holding.dragTo(7, -16, 0, 0);
						} else if( type == 3 ) {
							// TY3 柔道: tick1 后 16 (无 z 跟随, +424 已取反) → 8/12/14 逐段过肩换位
							if( animTick == 1 ) holding.dragTo(3, 16, 0, 0);
							if( animTick == 8 ) holding.dragTo(7, -4, 0, -16);
							if( animTick == 12 ) holding.dragTo(7, -14, 0, -8);
							if( animTick == 14 ) holding.dragTo(7, -16, 0, -4);
						} else if( type == 1 && animTick == 1 ) {
							holding.dragTo(7, -16, 0, 0); // TY1 拳击: 全程前 16
						}
					}
					if( type == 1 ) {
						// C L14008-14017: tick15 vz=-300+airborne, tick16 vz=0+az=15 — ~3px 小跳
						// 经受害 z 约束 (conMask=7) 传导 = 正面投小 Y 轴抖动; 落地置 +436 (17606-17614)
						if( animTick == 15 ) { velZ = -300; airborne = true; }
						if( animTick == 16 ) { velZ = 0; gravity = 15; }
						// F14 打拳闪光在 resolveFrame 内联 (L13984) — 强帧会把 +212 打回基础库闪错帧
					}
					// TY0 ≥81→3 / TY1 >60→4 / TY3 ≥40→4 (13883-14147 各自退出)
					var t57 = switch( type ) { case 0: 81; case 1: 60; case 3: 40; default: 81; };
					if( animTick >= t57 ) {
						dropHeld();
						setState(type == 1 || type == 3 ? Aids.IDLE_WINK : Aids.IDLE);
					}
				}
			case Aids.HOLD_WAIT: // 75 被持释放待机: >120 → 3 (15790-15798)
				if( animTick > 120 ) setState(Aids.IDLE);
			case Aids.ROLL_SLAM: // 42 倒地翻滚: +436 方向 vx=±120; >32 → 45/44 (15420-15437)
				velX = (stateArg0 != 0 ? 1 : -1) * 120;
				if( animTick > 32 ) {
					var consistent = (stateArg0 != 0) == (facing > 0); // 翻滚方向与朝向一致 → 45 俯卧
					setState(consistent ? Aids.HELD_SIDE : Aids.HELD_FRONT);
				}
			case Aids.GETUP: // 48 起身: tick1 方向输入 → 49; >10 → 3 (16426-16445); tick1 清连击计量 (16389-16394)
				if( animTick == 1 ) {
					comboMeter = 0;
					comboTimer = 1; // 下一 tick 归零 → 装填霸体 (C +220=1)
					getupArmed = 1; // tick1 重挂 +471 装填武装 (L16394) — 立即再倒地时能重新装填, 否则秒起
					// 0x8B ねたふり反杀 (L16395-16401): 起身 tick1 被骑 (+296) → 体 71, 骑者弹飞 72
					if( hasSkill(0x8B) && input != null && input.cDown )
						overlayFrame = frameId > 0 ? frameId : 18; // +608=+204 躺姿帧, 写在 F24 前
					if( hasSkill(0x8B) && steppedBy != null ) {
						var rider = steppedBy;
						steppedBy = null;
						mountTarget = rider;      // 71 t22 反骑判定用 (C +304)
						rider.mountTarget = null;
						rider.throwFrom = this;   // 72 +304=举者 (背向帧支/出口参照)
						setState(Aids.HOIST);
						rider.setStateHard(Aids.THROWN_F);
						// C 72 无速度写点 (L13690-13754): 原地后倒 21t → 44/45 — 反骑闭环依赖骑者留在原地
						return;
					}
					steppedBy = null; stompLatch = 0; // 普通起身清踩体链 (sub_417EAD L16402); 0x8B 支自清
					// 被举中起身 (16403-16414): 异队 → 自身 73 挣脱 + 搬运者 74 承接 (sub_426050 直写);
					// 同队 +292&&+304 → sub_4211F5(+304) 为搬运者建气场特效槽 (L16412, byte_4B99C8 门);
					// 起身照常 (syncCarried 不查 AID, 站起后仍粘头顶直到投出/被击/自行跳离)
					if( carriedBy != null ) {
						if( carriedBy.team != team ) {
							glueTo = carriedBy; // +304 保留为 73 吸附引用 (+292 在 73 tick1 清)
							setState(Aids.THROWN_B);
							carriedBy.setStateHard(Aids.CARRY_RELEASE);
							return;
						}
						if( battle != null && battle.comboMove ) {
							carriedBy.combineAura = 0;
							carriedBy.combineAuraDir = 1;
							carriedBy.combineAuraStep = 15 + 5 * Std.int(carriedBy.combineCount / 3); // 15+5×(+325/3)
						}
					}
					if( overlayFrame > 0 ) { // L16446: +608>0 → 立刻 SA=3 跳过起身
						setState(Aids.IDLE);
						return;
					}
				}
				if( animTick == 1 && input != null ) {
					var dx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
					var dy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
					if( dx != 0 || dy != 0 ) {
						stateArg0 = dx;
						stateArg1 = dy;
						setState(Aids.GETUP_MOVE);
					}
				}
				if( animTick > 10 ) {
					getupArmed = 1;
					setState(Aids.IDLE);
				}
			case Aids.GETUP_MOVE: // 49: +340=350×+436, +344=180×+440; >10 → 3 (15583-15600); 结束清连击 (15592-15598)
				velX = 350 * stateArg0;
				velY = 180 * stateArg1;
				if( animTick > 10 ) {
					getupArmed = 1;
					stateArg1 = 0;
					comboMeter = 0;
					setState(Aids.IDLE);
				}
			case Aids.THROW_HOLDON: // 58 投技/背后抓 (sub_4097FE 14444-14710): 分 TY 拖挂写入 + 计时退出;
				// TY3 tick16 释放后攻方脚本继续到 ≥44 (C 无 +304 配对破坏退出)
				if( holding != null && holding.heldBy == this ) {
					var t = holding;
					if( animTick == 1 ) {
						// 58 tick1 预写受害 +242 (14445-14477): 投×TY% (38/35/30/40) ×(+258 修正), 经压缩
						var pct = switch( type ) { case 1: 35; case 2: 30; case 3: 40; default: 38; };
						var b = Std.int(thwVal() * pct / 100);
						if( grab258 == 1 ) b = Std.int(b * 12 / 10) else if( grab258 == 2 ) b = Std.int(b * 7 / 10);
						t.throwDmg = compressThrow(b);
					}
					switch( type ) {
						case 1: // TY1 拳击 (14489-14530): tick1 举头顶 (dz=-24), tick10 解除 Z 约束自由下落
							if( animTick == 1 ) t.dragTo(7, 0, 0, -24);
							if( animTick == 10 ) t.dragTo(3, 0, 0, 0); // L14498: enableZ=0, conMask=3
						case 2: // TY2 功夫 (14531-14568): tick1 举头顶+携受害腾空 vz=-350 g20, tick20 放下砸下 vz=+300;
								// 无脚本出口 — 落地分派 → 12, 受害 60 TY2 由落地事件结算 (14786-14802)
							if( animTick == 1 ) {
								t.dragTo(7, 0, 0, -24);
								velZ = -350;
								gravity = 20;
								airborne = true;
							}
							if( animTick == 20 ) {
								t.dragTo(7, 0, 0, 0);
								velZ = 300;
							}
						case 3: // TY3 柔道 (14569-14641): tick1 前方 16 (无 z 跟随), tick12 前方+举 16; tick16 释放
							if( animTick == 1 ) t.dragTo(3, -16, 0, 0);
							if( animTick == 12 ) t.dragTo(7, 0, 0, -16);
							if( animTick == 16 ) {
								kd.res.SoundBank.playSe("Sliding");
								var v = holding;
								holding = null;
								if( v != null ) {
									v.heldBy = null;
									v.conMask = 0;
									var fdir = facing > 0 ? 1 : -1;
									v.throwFrom = this;
									v.setState(Aids.HIT_GUARD);
									v.velX = -600 * fdir; // +340=+600 仅攻朝右取负 = 甩向攻方身后
									v.decX = 10 * fdir;
									v.velZ = -50;
									v.gravity = 10;
									v.airborne = true;
									v.stateArg0 = 0; // 飞行中
								}
							}
						default: // TY0 格斗 (14644-14709): tick1 前 16 → tick12 举 12 → tick24 后 20 放下
							if( animTick == 1 ) t.dragTo(7, -16, 0, 0);
							if( animTick == 12 ) t.dragTo(7, 4, 0, -12);
							if( animTick == 24 ) t.dragTo(7, 20, 0, 0);
					}
				}
				// 退出: TY0 ≥64→3; TY1 ≥56→4; TY3 ≥44→4 (TY2 无 — 14708 区无 tick 写点);
				// 在持握判断外 — TY3 tick16 已释放, 攻方动画照走到退出
				var t58 = switch( type ) { case 0: 64; case 1: 56; case 3: 44; default: 0; };
				if( t58 > 0 && animTick >= t58 ) {
					if( holding != null ) dropHeld();
					setState(type == 0 ? Aids.IDLE : Aids.IDLE_WINK);
				}
			// 182 マッハパンチII: 真实实现在 sub_426990 哨兵块 34737-35217 (2026-09 再勘 — sub_4097FE 无 case 0xB6
			// 仅指招中无输入处理, 非软锁; 退出/伤害/帧全在此块)。SE Karaburi 于出拳 tick
			// (徒手 TY0 4/12/20, TY1 4/11/20, TY2/3 4/12/23 — L34836/34921/35009/35096, 与命中无关;
			// 持械支 35127-35219: 音效 2/8/14 (35202 (t-2)%6), 退≥32 → air?50:3)。
			case Aids.GRAB_STRIKE:
				if( holdWeapon && heldWeapon != null ) {
					if( animTick >= 28 ) setState(Aids.IDLE); // 持械支退 ≥28→SA=3 (26610-26611)
				} else {
					var end = SeqTable.transitionTick(actionId, type, bossType);
					if( end > 0 && animTick >= end )
						setState(SeqTable.transitionNext(actionId, airborne, bossType));
				}
			case Aids.MACH_PUNCH:
				if( holdWeapon && heldWeapon != null ) {
					if( animTick == 2 || animTick == 8 || animTick == 14 ) kd.res.SoundBank.playSe("Karaburi");
					if( animTick >= 32 ) setState(airborne ? Aids.GRAB1 : Aids.IDLE);
				} else {
					if( animTick == 4 || animTick == 12
						|| (animTick == 11 && type == 1)
						|| (animTick == 20 && type <= 1)
						|| (animTick == 23 && type >= 2) ) kd.res.SoundBank.playSe("Karaburi");
					{
						var end = SeqTable.transitionTick(actionId, type, bossType);
						if( end > 0 && animTick >= end )
							setState(SeqTable.transitionNext(actionId, airborne, bossType));
					}
				}
			case Aids.PICKUP_ITEM, Aids.PICKUP_WEAPON: // 27/28 捡道具/武器 (13414-13428): tick≥12 → SA=+237?10:3
				if( animTick >= 12 ) {
					setState(dashFlag ? Aids.RUN : Aids.IDLE);
				}
			case Aids.WEAPON_PUNCH: // 142 武器拳 (27429-27610): 退出 heavy≥26 / type7≥15 / type1≥17 / 默认≥22 → air?50:3
				if( animTick <= 4 && !airborne && input != null ) {
					var other = input.pressedB || input.bDown;
					var selfHeld = input.pressedA || input.aDown;
					if( other && selfHeld ) {
						var jdx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
						var jdy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
						tryJump(jdx, jdy);
					}
				}
				{
					var t = heldWeapon != null ? heldWeapon.wtype : 0;
					var end = kd.core.WeaponEnt.isHeavy(t) ? 26 : (t == 1 ? 17 : (t == 7 ? 15 : 22));
					if( animTick >= end ) setState(airborne ? Aids.GRAB1 : Aids.IDLE);
				}
			case Aids.WEAPON_THROW, 171, 172, 173, 180, 183, 184, 185, 186, 189, 190, 191, 192, 193, 194, 195, 196, 197, 198: // 143/171..198 共享 case 0xC6 (27690-27989): tick5 挥击音; 球 tick7 Throw01/tick10 掷出; 其余 tick9
				if( animTick <= 4 && !airborne && input != null ) {
					var other = input.pressedB || input.bDown;
					var selfHeld = input.pressedA || input.aDown;
					if( other && selfHeld ) {
						var jdx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
						var jdy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
						tryJump(jdx, jdy);
					}
				}
				var ball = throwWType == 12;
				if( animTick == 5 ) kd.res.SoundBank.playSe(actionId == Aids.WEAPON_THROW ? "Karaburi" : "Special11"); // L27718 区
				if( ball && animTick == 7 ) kd.res.SoundBank.playSe("Throw01"); // 定向投 (L27768 区)
				if( animTick == (ball ? 10 : 9) && heldWeapon != null ) battle.throwWeapon(this);
				if( animTick >= (ball ? 25 : 22) ) setState(airborne ? Aids.GRAB1 : Aids.IDLE);
			case 170, 174, 175: // 武器横扫/上挑/下砸 (31377-31439 区): ≥24 → air?50:3
				if( animTick >= 24 ) setState(airborne ? Aids.GRAB1 : Aids.IDLE);
			case Aids.HIGH_SPIN_KICK: // 150 ハイスピンキック (sub_426990:29622-29695): tick12 俯冲下砸
				if( animTick == 12 ) {
					velX = facing * 700;
					velZ = 800;
					gravity = 0;
				}
			case Aids.AIR_VOLLEY: // 157: tick≥30 → SA=50, +360=30 (30070-30080); C L30041+ t1,4,7… 循环播 Tsukitobasi
				if( (animTick - 1) % 3 == 0 ) kd.res.SoundBank.playSe("Tsukitobasi");
				if( animTick >= 30 ) {
					gravity = 30;
					setState(Aids.GRAB1);
				}
			case Aids.RYUBI_KICK: // 154 りゅうびらんぷうきゃく (case 0x9A L29759-29825):
				//   +204 = tick≥40 ? 5 : tick/4%4+78 (基库); BO2/3 (+188∈{2,3}): +212=1,
				//   +204 = tick≥40 ? 4 : tick/4%4+68 (流派库直写); tick≥40 还写 +257=2/+360=30
				if( bossType == 2 || bossType == 3 )
					frameOverride = animTick >= 40 ? 4 : Std.int(animTick / 4) % 4 + 68;
				else
					frameOverride = animTick >= 40 ? 5 : Std.int(animTick / 4) % 4 + 78;
				if( animTick >= 40 ) gravity = 30;
			case Aids.TENSATSU_PUNCH: // 156 てんさつりゅうじんけん (case 0x9C L29931-30020 帧梯)
				if( bossType == 2 || bossType == 3 ) {
					// BO2/3: +204 = <2→87; <4→88; <6→89; <16→102; <19→104; <22→99; <25→100; <28→105; ≥28→4
					frameOverride = animTick < 2 ? 87 : animTick < 4 ? 88 : animTick < 6 ? 89
						: animTick < 16 ? 102 : animTick < 19 ? 104 : animTick < 22 ? 99
						: animTick < 25 ? 100 : animTick < 28 ? 105 : 4;
					if( animTick == 16 ) { bufX = 0; velX = 0; decX = 0; } // t16 急停 +372/+340/+352=0 (29996-30002)
				} else {
					frameOverride = animTick < 5 ? 84 : animTick < 9 ? 85 : 86; // 普通: <5→84; <9→85; ≥9→86 (30004-30020)
				}
			case Aids.CHARGE_PUNCH_CHARGE: // 92 ためパンチ蓄力 (Frame 100)
				if( input != null && input.cDown ) {
					// 按防御保存蓄力 (KD.exe.c L30677: 切入 GUARD 77, 保留 chargeLevel)
					storedChargeLevel = chargeLevel;
					setState(Aids.GUARD);
					return;
				}
				// 命中闪光 type1 双发 (L30575-30647): +476<5 && (tick-1)%5==0; v341=(tick-1)%30/6 索引上下偏移表;
				// x 在 +424!=0(朝右) 取反, param=+424 (旧版朝左才反, 粒子跑到背后)
				if( chargeLevel < 5 && (animTick - 1) % 5 == 0 && battle != null ) {
					var v341 = Std.int((animTick - 1) % 30 / 6);
					var ox = [-8, -7, -6, -5, -4, -3][v341];
					var oyU = [-26, -26, -25, -25, -24, -24][v341];
					var oyL = [-15, -15, -16, -16, -17, -17][v341];
					var p = facing > 0 ? 1 : 0;
					if( p != 0 ) ox = -ox;
					battle.pushFx({ owner: this, type: 1, age: -1, x: ox, y: oyU, param: p });
					battle.pushFx({ owner: this, type: 1, age: -1, x: ox, y: oyL, param: p });
				}
				if( input != null && input.aDown ) {
					chargeTimer++;
					if( chargeTimer % 30 == 0 && chargeLevel < 5 ) {
						chargeLevel++;
						kd.res.SoundBank.playSe("Click");
					}
					if( chargeTimer >= 150 && chargeLevel >= 5 ) {
						setState(Aids.CHARGE_PUNCH_RELEASE);
						kd.res.SoundBank.playSe("Special07");
					}
				} else {
					setState(Aids.CHARGE_PUNCH_RELEASE);
					kd.res.SoundBank.playSe("Special07");
				}
			case Aids.AURA_PUNCH_CHARGE: // 91 オーラパンチ蓄力 (case 0x5B L30382-30477): +204=99 恒帧
				// +412=1 (L30390): 蓄力中摇杆改朝向不改移动 — v61 每 tick 镜像 +424 (L10626-10637, 先于 case)
				if( input != null ) {
					var mdx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
					if( mdx != 0 ) facing = mdx;
				}
				// 聚气粒子 type1 (L30417-30456): +444%38∈{0,2,6,8} → 偏移 (-6,-32)/(-11,-27)/(-13,-20)/(-11,-13);
				// x 在 +424!=0(朝右) 取反, param=+424 — 粒子聚在出拳侧 (旧版 p/x 双反, 粒子跑到背后)
				if( battle != null ) {
					var ph = animTick % 38;
					var ox = switch( ph ) { case 0: -6; case 2: -11; case 6: -13; case 8: -11; default: 999; };
					if( ox != 999 ) {
						var oy = switch( ph ) { case 0: -32; case 2: -27; case 6: -20; default: -13; };
						var p = facing > 0 ? 1 : 0;
						battle.pushFx({ owner: this, type: 1, age: -1, x: p != 0 ? -ox : ox, y: oy, param: p });
					}
				}
				// C 91 case 无 +232 检查: 按 C 无效 (92 才有防御存蓄 L30665-30680)
				if( input != null && input.aDown ) {
					// 档位阈 (+444==37/75/113, L30397-30416): +248=2/3/1, +240=拳×1/2/2.5, +250=·/7/10 —
					// +248/+240 持续进 162; +250 蓄力期是 CPU 威胁检测的纵深门 (L20119), 进 162 被入场重置 (L13087)
					if( animTick == 37 ) chargeLevel = 1;
					else if( animTick == 75 ) { chargeLevel = 2; attackDepth = 7; }
					else if( animTick == 113 ) { chargeLevel = 3; attackDepth = 10; }
					if( animTick >= 113 ) setState(Aids.AURA_PUNCH_RELEASE); // +230>0 && +444>=113 → 162 (L30462)
				} else {
					// 松手 (L30465-30475): +444<=36 → air?50:4 取消; ≥37 → 162 (Karaburi 在 162 tick4)
					if( animTick <= 36 ) setState(airborne ? Aids.GRAB1 : Aids.IDLE_WINK);
					else setState(Aids.AURA_PUNCH_RELEASE);
				}
			case Aids.AURA_PUNCH_RELEASE: // 162 オーラパンチ释放 (case 0xA2 L30478-30560): tick1 +244=-120(负下限对 +246 无效, 不写)/+257=1/+248==1→+249=1
				// +412=1 每 tick (L30479): 释放中摇杆仍可换向 (同 91 蓄力, v61→+424 镜像 L10626-10637)
				if( input != null ) {
					var mdx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
					if( mdx != 0 ) facing = mdx;
				}
				if( animTick == 4 ) kd.res.SoundBank.playSe("Karaburi"); // +444==4 → dword_4B9A08 (L30524/30556)
				// 出口: 满蓄 TY1 支 (+248==1 && +195==1) +444>24→4 (L30520); 普通支 +444>=28→4 (L30557)
				if( (type == 1 && chargeLevel >= 3) ? animTick > 24 : animTick >= 28 ) setState(Aids.IDLE_WINK);
			case Aids.VICTIM_KUBIKARI_LAND: // 114 首刈り投げ落地翻滚 (32448-32480)
				if( animTick == 1 ) kd.res.SoundBank.playSe("Down01");
				if( animTick >= 24 ) {
					scriptDamage(throwDmg > 0 ? throwDmg : 30, throwFrom);
					throwDmg = 0;
					setState(Aids.DOWN);
				}
			case Aids.S39: // 39 出屏回场 (case 0x27 L15244-15320): 无重力直线斜飞; +440 首越界 tick, +60 传送回场
				specialOverlay = false; // +212=0 每 tick (L15245)
				if( animTick <= 1 ) {
					invuln = 6000; // +180=1/+177=1 全程无敌不可选 (回场块清; 落地换态经全量重置清)
					invulnBlink = false; // 反击飞行无敌不闪 (C 仅生成保护期/道具15 写 +176)
					bufX = stateArg0 != 0 ? 600 : -600; // +372=±600(+436)
					bufY = 0;
					velX = velY = decX = decY = 0; // +340/+344/+352/+356=0 (+380 上限槽复刻未建模)
					velZ = -600;
					gravity = 0; // +360=0: 直线斜飞, 非抛物线
					airborne = true;
					stateArg2 = 0; // +440: 首越界 tick 标记
				}
				// 帧 (L15265-15272): (!+424 || +372>=0) && (+424 || +372<=0) → F26 = 朝向与 +372 同向, 否则 F16
				frameOverride = ((facing > 0) == (bufX >= 0)) ? 26 : 16;
				if( stateArg2 != 0 ) {
					// +440+60 == +444 回场 (L15276-15312): 从飞出对侧屏缘起向内 8px/步扫首列落地形
					if( stateArg2 + 60 == animTick && battle != null && battle.map != null ) {
						var sxNow = Std.int(wx / 100) - battle.cameraX;
						// +332(wy) 钳位 [0, 纵深×100-100] (L15281-15289)
						var wyMax = battle.fieldDepth() * 100 - 100;
						wy = wy < 0 ? 0 : (wy > wyMax ? wyMax : wy);
						var stepIn = sxNow >= -32 ? 8 : -8; // 屏x≥-32 (含越右缘) → 左缘起右扫; 越左缘 → 右缘起左扫
						var nx = sxNow >= -32 ? battle.cameraX : battle.cameraX + 320;
						// do-while v45==1020 (L15300-15305): 1020=height255墙/出界非洞 → 继续扫; 实高/坑(-1020) → 停
						var guard = 0;
						do { nx += stepIn; } while ( battle.map.groundPx(nx, Std.int(wy / 100)) == kd.stage.StageMap.WALL && ++guard < 100 );
						wx = nx * 100; // +328 传送列
						bufX = Std.int(bufX / 2); // +372 /= 2
						wz = -48000; // +336=-480px 高空落回
						velZ = 0;
						gravity = 30;
						invuln = 0; // +180=0/+177=0
					}
				} else if( battle != null ) {
					// 屏x越界判定 (L15316-15318): wx/100-camX < -32 || > 352 → +440=+444 (写一次: +440≠0 后此支不再跑)
					var sx = Std.int(wx / 100) - battle.cameraX;
					if( sx < -32 || sx > 352 ) stateArg2 = animTick;
				}
			case Aids.S40: // 40 腹击吹飞 (15375-15390): 每 tick +348=800 强制下坠; tick8 +436=1; 落地 +436≥1 → 46
				velZ = 800;
				if( animTick >= 8 ) stateArg0 = 1;
			case Aids.BLOWBACK_START, Aids.LAUNCH_L, Aids.LAUNCH, Aids.LAUNCH_ARC, Aids.LAUNCH_HEAVY,
				Aids.FALL, Aids.BLOWBACK, Aids.ROLL1, Aids.ROLL2, Aids.ROLL3, Aids.ROLL4, Aids.ROLL5,
				Aids.ROLL6, Aids.S41, Aids.SPIN_DOWN, Aids.S33, Aids.S38,
				Aids.LAUNCH_RECOVER:
				{} // 空中受击/演出态: 等落地分派 (tryLandBounce/landDispatch), 无 tick 出口 (73 已独立成挣脱态; 72 已有独立 case)
			case Aids.GROUND_PUNCH, Aids.GROUND_KICK:
				// AB 错拍容差 (复刻扩充): 原版 A/B 先后按容差为 0 — 先按者当 tick 出招并在提交层
				// default (12976-12983) 清 +400/+404, 键盘双键跨 tick 几乎必失 → 原版靠专用键 Trigger4 (键位 A+B 行)。
				// 这里给基础拳/踢起手 4 tick 补救窗口: 另一键新按且双键仍按住 → 改判起跳
				if( animTick <= 4 && !airborne && input != null ) {
					var other = actionId == Aids.GROUND_PUNCH ? input.pressedB : input.pressedA;
					var selfHeld = actionId == Aids.GROUND_PUNCH ? input.aDown : input.bDown;
					if( other && selfHeld ) {
						var jdx = (input.right ? 1 : 0) - (input.left ? 1 : 0);
						var jdy = (input.down ? 1 : 0) - (input.up ? 1 : 0);
						tryJump(jdx, jdy);
					}
				}
				{
					var end = SeqTable.transitionTick(actionId, type, bossType);
					if( end > 0 && animTick >= end )
						setState(SeqTable.transitionNext(actionId, airborne, bossType));
				}
			case Aids.RUN_KICK: // 125 奔跑踢: TY3 翻越空翻帧 + TY0/1/2/4 计时退出
				tryDashJumpCancel();
				if( actionId != Aids.RUN_KICK ) return; // 被跳打断 (10961-10968) — 余下按新态下 tick 处理
				if( type == 3 && stateArg0 != 0 )
					frameOverride = (animTick - stateArg0 >= 8) ? 35 : 34; // +436=+444 命中翻越: F(tick−436≥8)?35:34 (27084-27121)
				{
					var end = SeqTable.transitionTick(actionId, type, bossType);
					if( end > 0 && animTick >= end )
						setState(SeqTable.transitionNext(actionId, airborne, bossType));
				}
			case Aids.RUN_ROLL_CRASH: // 187 (33169-33171): +444%4==0 → Karaburi(dword_4B9A08) 滚转 SE;
				//   帧 +204=444/4%6+239 由 seq 循环驱动; 无计时出口 (transitionTick=-1) — 落地走 landDispatch → 13
				if( animTick % 4 == 0 ) kd.res.SoundBank.playSe("Karaburi");
			case Aids.VICTORY: // 81 胜利姿势 (sub_4097FE case 0x51 L15873-16240): 帧梯按体格/流派, 定格无出口;
				// 音效: 美铃 tick4 Tsukitobasi, 其余 tick8 (TY4 tick12) Hit02; 输入使能由提交器 default 全清 (12976-12982);
				// 体格映射: switch(+188) — 1=美铃梯, 2/3 各有专用梯 (15912-15978), 仅 default(0/≥4) 走 type 流派支
				{
					var vt = animTick;
					victorySO = true;
					if( bossType == 1 ) {
						frameOverride = vt < 5 ? 6 : vt < 10 ? 7 : vt < 15 ? 8 : vt < 20 ? 9 : 60;
						if( vt == 4 ) kd.res.SoundBank.playSe("Tsukitobasi"); // dword_4B9A24 (L15903-15905)
						if( vt == 8 ) kd.res.SoundBank.playSe("Hit02"); // dword_4B9A10
					} else if( bossType == 2 ) { // 专用梯 (15912-15941): F12/17/18/19/115, +212 恒 1
						frameOverride = vt < 4 ? 12 : vt < 8 ? 17 : vt < 12 ? 18 : vt < 26 ? 19 : 115;
						if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
					} else if( bossType == 3 ) { // 专用梯 (15942-15978): F12/13/14/15/16/115
						frameOverride = vt < 4 ? 12 : vt < 8 ? 13 : vt < 12 ? 14 : vt < 22 ? 15 : vt < 26 ? 16 : 115;
						if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
					} else {
						switch( type ) {
							case 1: // TY1 (15984-16025)
								frameOverride = vt < 4 ? 4 : vt < 8 ? 5 : vt < 10 ? 6 : vt < 21 ? 7 : vt < 25 ? 8 : 69;
								victorySO = frameOverride != 69;
								if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
							case 2: // TY2 (16026-16088)
								frameOverride = vt < 4 ? 5 : vt < 8 ? 6 : vt < 12 ? 7 : vt < 16 ? 8 : vt < 20 ? 9 : vt < 24 ? 10 : vt < 28 ? 11 : vt < 32 ? 3 : 69;
								victorySO = frameOverride != 3 && frameOverride != 69;
								if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
							case 3: // TY3 (16090-16137)
								frameOverride = vt < 4 ? 6 : vt < 8 ? 7 : vt < 12 ? 8 : vt < 16 ? 9 : vt < 20 ? 3 : vt < 24 ? 5 : 69;
								victorySO = frameOverride != 69;
								if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
							case 4: // TY4 (16139-16200)
								frameOverride = vt < 4 ? 6 : vt < 8 ? 7 : vt < 12 ? 8 : vt < 16 ? 9 : vt < 26 ? 10 : vt < 30 ? 11 : vt < 34 ? 7 : vt < 38 ? 6 : 69;
								victorySO = frameOverride != 69;
								if( vt == 12 ) kd.res.SoundBank.playSe("Hit02");
							default: // TY0 (16204-16239)
								frameOverride = vt < 4 ? 4 : vt < 8 ? 5 : vt < 20 ? 6 : vt < 25 ? 4 : 69;
								victorySO = frameOverride != 69;
								if( vt == 8 ) kd.res.SoundBank.playSe("Hit02");
						}
					}
				}
			case Aids.TELEPORT: // 200 テレポート (case 0xC8 L34307-34333)
				if( animTick == 1 ) {
					// +257=2(命中帧阶段, 无字段) / +252=0(受击框抑制 → hurtBox animTick<16 门等效);
					// +440 = sign(+224)+8×sign(+225)+9 — +224/225 累计杆量无字段, 以持键瞬值取号
					var jx = input != null ? ((input.right ? 1 : 0) - (input.left ? 1 : 0)) : 0;
					var jy = input != null ? ((input.down ? 1 : 0) - (input.up ? 1 : 0)) : 0;
					stateArg1 = jx + 8 * jy + 9;
					kd.res.SoundBank.playSe("Teleport"); // dword_4B9AE8 = SE_TABLE[59]
				}
				specialOverlay = false;                               // +212=0 (每 tick)
				frameOverride = Std.int(animTick / 4) % 2 + 273;      // +204 = +444/4%2+273
				if( animTick == 16 ) {
					// sub_42526D(this, +436) 落点执行; +252=1 → hurtBox 门随 tick16 自动恢复
					if( battle != null ) battle.teleportMove(this);
				}
				if( animTick >= 32 ) setState(Aids.GRAB1);            // +432=50
			case Aids.YAMADA_FLASH:
				if( animTick > 60 ) setState(Aids.YAMADA_STRIKE);
			case Aids.STUN_BURST: // 96 起身爆气 (sub_426990 case0x60 L31721-31759): C 不写帧, 保持 F15
				if( animTick == 1 && battle != null )
					battle.pushFx({ owner: this, type: 17, age: -1, x: 8, y: -6, param: facing > 0 ? 0 : 1 }); // L31721-31733 {x=8,y=-6,param=+424}
				if( animTick == 15 ) kd.res.SoundBank.playSe("Special18"); // dword_4B9AA8
				if( animTick == 60 ) {
					projAtk = Std.int(7 * maxHp / 20); // +240 = 7×sub_41D61F(+500 MaxHP)/20
					dmgMode = 2;                       // +254=2 直伤不除防 (+248=2 击飞型 → hitType 表)
					noGuard = true;                    // +255=0 不可防御 (L31745 区)
					teamHit = 1;                       // +253=1 爆气可击同队 (L31742)
				}
				// t60/61 + t62..64 奇数 → sub_465986 屏闪重触发 (+2544=1/+2545=0, 黑白 2t 交替)
				if( (animTick >= 60 && animTick <= 61) || (animTick >= 62 && animTick < 65 && animTick % 2 == 1) ) {
					if( battle != null ) battle.startFloorFlash();
				}
				if( animTick >= 75 ) setState(Aids.IDLE);
			case Aids.MORPH: // 95 变身 (sub_4097FE case0x5F L31644-31716): +524=目标; 复制 +190脸/+192/全属性, 不复制 +195 流派
				if( animTick == 1 ) {
					var t = battle != null ? battle.findMorphTarget(this) : null; // sub_46588C: 随机存活非Boss槽, 不限敌我
					if( !morphOn && t != null ) {
						morphPunch = punch; morphKick = kick; morphThw = thw;
						morphWeapon = weapon; morphWt = wt; morphAgl = agl;
						morphJmp = jmp; morphDef = defense; morphRev = rev;
						morphFace = faceId;
						punch = t.punch; kick = t.kick; thw = t.thw;
						weapon = t.weapon; wt = t.wt; agl = t.agl;
						jmp = t.jmp; defense = t.defense; rev = t.rev;
						faceId = t.hudFaceId(); // +190 = sub_420F74(目标) — 目标也变身时取其原脸(+528)
						morphOn = true;
					} else if( morphOn ) {
						punch = morphPunch; kick = morphKick; thw = morphThw;
						weapon = morphWeapon; wt = morphWt; agl = morphAgl;
						jmp = morphJmp; defense = morphDef; rev = morphRev;
						faceId = morphFace;
						morphOn = false;
					}
					if( brain != null ) brain.initPersonality(); // L31704: 双向均重掷 AI 人格 (攻击性/拳腿比随属性变)
					kd.res.SoundBank.playSe("Special17"); // C L31168: 变身 (174) → Special17 (旧版误绑 Special08)
				}
				if( animTick >= 8 ) setState(airborne ? Aids.GRAB1 : Aids.IDLE);
			case Aids.BOSS_SUPER_B:
				if( animTick == 2 ) { kd.res.SoundBank.playSe("Special02"); velX = facing * (stateArg0 == 2 ? 400 : 200); velZ = -200; gravity = 30; airborne = true; }
			case Aids.BOSS_SUPER_C: // 205 (C L33100+): t2/t40 → Special01
				if( animTick == 2 || animTick == 40 ) kd.res.SoundBank.playSe("Special01");
				strikeTickTail(); // t80 计时出口 (原 default 路径)
			case Aids.BOSS_SUPER_D:
				if( animTick == 10 ) { kd.res.SoundBank.playSe("Special03"); velX = facing * 250; velZ = -400; gravity = 30; airborne = true; }
			case Aids.BOSS_COMBO: // 97 J·スルー: t1 +264=112 强制受害反应 (命中链见 Battle.applyHit)
				if( animTick == 1 ) forcedVictimAid = Aids.COUNTER_VICTIM;
				strikeTickTail(); // 帧/出口走 SeqTable (97 条目)
			case Aids.REBOUND_UP: // 76 反弹起身 (sub_417C83 被持受害释放通用出口 L18400-18430):
				// t1 全速清零 + vz=-300/g30/+304=0; F16 恒 (SeqTable); 无 tick 出口 — 落地链 →44/45
				if( animTick == 1 ) {
					velX = velY = velZ = 0;
					decX = decY = 0;
					bufX = bufY = 0;
					velZ = -300;
					gravity = 30;
					airborne = true;
					holding = null;
					heldBy = null;
					conMask = 0;
				}
			case Aids.MATE_THROW: // 86 美铃同伴投·攻方 (sub_426990 L35224-35398, BO==1 rand%2 代 57)
				var vic = holding; // +304 = 被持受害
				if( animTick == 1 ) {
					if( vic != null ) {
						vic.throwDmg = compressThrow(thwVal()); // sub_4175B4(1) 投 stat → sub_41EF8A 受害 +242 延迟伤害
						vic.stateArg0 = vic.stateArg1 = vic.stateArg2 = 0; // sub_423CF2 清受害场
						vic.conMask = 0;
					}
					// sub_464AC9 索第二目标 (排除被持者): 命中 → +436 主轴定向 (0横/1近/2远) + +424 朝向目标
					mateTarget = battle != null ? findMateTarget() : null;
					if( mateTarget != null ) {
						var dx = wx - mateTarget.wx;
						var dy = wy - mateTarget.wy;
						stateArg0 = Math.abs(dx) > Math.abs(dy) ? 0 : (dy <= 0 ? 2 : 1);
						facing = dx < 0 ? 1 : -1;
					} else stateArg0 = 0;
				}
				// 出口 (L35272-35280): >40 / t<21 受害断链 / 2..20 受害非 87 → 3
				if( animTick > 40
					|| (animTick < 21 && vic == null)
					|| (animTick >= 2 && animTick < 21 && vic != null && vic.actionId != Aids.MATE_HELD) ) {
					holding = null;
					setState(Aids.IDLE);
				} else if( vic != null ) {
					if( animTick == 1 ) kd.res.SoundBank.playSe("Tsukami");      // dword_4B9A1C
					if( animTick == 16 ) kd.res.SoundBank.playSe("Tsukitobasi"); // dword_4B9A24 (L35338)
					// 尘烟特效 sub_422B5C 系 (type15/16/19 受害位偏移) — 复刻特效池无世界坐标槽, 省略 (视觉向)
					if( animTick == 21 ) {
						vic.setState(Aids.MATE_FLY); // sub_426050(+304, 88) + sub_408F50
						var t2 = mateTarget;
						var dx2 = t2 != null ? t2.wx - vic.wx : 0;
						// 二目标须处攻方朝向半平面 (L35359-35361: dx≥0↔+424==1)
						if( t2 != null && t2 != vic && ((dx2 >= 0) == (facing > 0)) ) {
							var dy2 = t2.wy - vic.wy;
							var dz2 = t2.wz - (vic.wz + 1700); // 受害被举 +17px 位差 (L35366)
							var hAng = Math.atan2(dy2, dx2);
							var vAng = Math.atan2(dz2, dx2);
							vic.velX = Std.int(Math.cos(hAng) * 800);
							vic.velY = Std.int(Math.sin(hAng) * 800);
							vic.velZ = Std.int(Math.sin(vAng) * 800);
							if( vic.velZ < 0 ) vic.velZ = 0; // L35382: 负 Z 钳 0
							holding = null; // +304=0 (L35387)
						} else {
							vic.velX = facing > 0 ? 800 : -800; // L35391: ±800 直飞
							vic.velY = 0;
							vic.velZ = 0;
						}
					}
				}
			case Aids.MATE_HELD: // 87 同伴投·被持受害 (case 0x57 L28628-28649): +392=1 恒; 持有者非 86 → 50
				airborne = true;
				if( animTick >= 2 && (heldBy == null || heldBy.actionId != Aids.MATE_THROW) ) {
					heldBy = null; // +304=0
					velX = velY = velZ = 0;
					decX = decY = 0;
					bufX = bufY = 0; // L28641-28646: 372/376/340/344/348 全清
					setState(Aids.GRAB1); // C: +392 恒 1 → 恒 50 (L28636-28639)
				}
			case Aids.MATE_FLY: // 88 同伴弹·飞行受害体 (case 0x58 L28650-28667): t1 弹体化; F214 恒 (SeqTable)
				if( animTick == 1 ) {
					throwFrom = heldBy; // +316: 持有者→投掷者归属 (落地自伤 + 弹体豁免)
					heldBy = null; // +304=0
					airborne = true; // +392=1
					projAtk = throwDmg; // sub_41F169(+242): 延迟投伤害 → +240 弹体攻击力
					stateArg0 = 0; // +436=0 (落地 ++ 计数)
					noGuard = true;  // +255=0 不可防御
					// +248=0(hitType 88→0) / +253=1 / +254=2(dmgMode 入场); 命中槽走 isMemsetTick(88)
				}
			case Aids.COUNTER_THROW: // 98 J·スルー反身投·攻方 (case 0x62 L31955-31981):
				// t1 翻面; t4-7 +304=0 断受害链; 帧梯 F129/130/133/134 (SeqTable); t>24 且落地 → 4
				if( animTick == 1 ) facing = -facing;
				if( animTick >= 4 && animTick < 8 ) holding = null;
				if( animTick > 24 && !airborne ) setState(Aids.IDLE_WINK);
			case Aids.COUNTER_VICTIM: // 112 反掷受害飞行体 (case 0x70 L31982-32098)
				if( animTick == 1 ) {
					velX = velY = velZ = 0;
					decX = decY = 0;
					bufX = bufY = 0;
					gravity = 0;
					if( counterStock != 0 ) counterStock--; // --+469 (L31993)
					airborne = true;
					var dir = stateArg0 == 0 ? 1 : -1; // +436 = 2×(+436==0)−1 (L32000)
					stateArg0 = 0;
					velX = 400 * dir; // C 写 +372; 复刻飞行体速度走 velX 约定
					velZ = -550;
					gravity = 30;
					attackDepth = 10; // +250=10
					dmgMode = 1;      // +254=1
					invuln = 300;     // +177=1 (飞行全程; 失败出口归还清除)
					invulnBlink = false; // 84 无敌不闪 (C 仅生成保护期/道具15 写 +176)
					projAtk = throwDmg; // sub_41F169(+242) → +240 (L32015)
					throwFrom = heldBy; // +316 = +304 (L32020)
					// +453[+440]=-1: 飞行体不再命中投掷者槽位
					if( battle != null && heldBy != null ) battle.blockHitPair(this, heldBy);
				} else if( animTick == 8 ) {
					heldBy = null; // +304=0 (L32024)
					velX = 700 * (velX >= 0 ? 1 : -1); // ±700 同号续飞 (L32029, C +372)
					velZ = -100;
					gravity = 30;
				}
				// t2-7 攻方断链/非 98 → +469 归还 + 清无敌 → 76 (L32039-32050)
				if( animTick > 1 && animTick < 8
					&& (heldBy == null || heldBy.actionId != Aids.COUNTER_THROW) ) {
					invuln = 0;
					counterStock = 1;
					velX = 0; decX = 0; velZ = 0; gravity = 30;
					setState(Aids.REBOUND_UP);
				}
				// 帧 (L32054-32096): +436≠0(落地后) → 顺/逆 F17/F28; 前段 <3→F13, 3-5→F17/28, ≥6→F49
				specialOverlay = false; // +212=0
				if( stateArg0 != 0 ) {
					frameOverride = (velX <= 0 && facing < 0) || (velX >= 0 && facing > 0) ? 17 : 28;
				} else if( animTick < 3 ) {
					frameOverride = 13;
				} else if( animTick < 6 ) {
					frameOverride = (velX <= 0 && facing < 0) || (velX >= 0 && facing > 0) ? 17 : 28;
				} else {
					frameOverride = 49;
				}
			case Aids.BOSS_SUPER_A: // 201 BO超杀A (case 0xC9 L34581-34665; 206 t<10 命中升级)
				if( animTick == 1 ) {
					airborne = false; // +392=0
					velX = velY = velZ = 0;
					decX = decY = 0;
					gravity = 0;
					projAtk = Std.int(punchVal() * 2.5 + punchVal() * jmpVal() / 100); // +240 = 拳×2.5 + 拳×跳力/100 (L34601-34604)
					hitGrade = 1; // +259=1 (L34598; 204/205/206 在 >203 公共入场块)
					// +248=7(hitType 表) / +257=1 / +452=-1(恒 255 单次, cooldownOf 缺省同效) / +260=1 / +213=-1
				}
				specialOverlay = true; // +212=1 恒 (L34607)
				if( animTick == 4 ) kd.res.SoundBank.playSe("Tsukitobasi"); // LABEL_3443 → dword_4B9A24
				if( animTick == 8 ) {
					kd.res.SoundBank.playSe("Special03"); // dword_4B9A40 (L34651, SE 表 L61512)
					airborne = true;
					velX = 200 * facing;          // +340=±200 推进 (L34653)
					decX = Std.int(-velX / 20);   // +352 = −+340/20 = ∓10 减速 (L34654)
					velZ = -600;
					gravity = 30;
				}
				if( animTick == 28 ) { bufX = 0; velX = 0; decX = 0; } // L34661-34663: 372/340/352 停进
				// 出口走落地 default → 13 (C 无专案)
			case Aids.KUBIKARI_THROW: // 99 首刈り投げ·攻方 (case 0x63 L32099-32343)
				if( animTick == 1 ) {
					airborne = true;                       // +392=1
					bufX = bufY = 0;                       // +372/+376
					velX = velY = velZ = 0;                // +340/+344/+348
					decX = decY = 0;                       // +352/+356
					gravity = 0;                           // +360
					kd.res.SoundBank.playSe("Tsukami");    // dword_4B9A1C = SE表[8] (L32111)
				}
				specialOverlay = bossType == 2 || bossType == 3; // +212 (L32113-32116)
				{
					// 体格梯: 体格 2/3 提前 (吸附<18/发射 18/断链 28/出口 35),
					// 普通 (吸附<25/发射 25/断链 36/出口 42); v319=横向偏移(面向右取反), v320=高度偏移
					var bossLad = bossType == 2 || bossType == 3;
					var throwT = bossLad ? 18 : 25;
					var unlinkT = bossLad ? 28 : 36;
					var exitT = bossLad ? 35 : 42;
					var ofsX = 0, ofsZ = 0;
					if( bossLad ) {
						// F74(6-11)/F75(12-17)/F76(18-23)/F77(24-28)/F79(29-33 突进)/F28(34)/空中F4+缓降‖落13(35+)
						if( animTick >= 6 ) {
							if( animTick >= 12 ) {
								if( animTick >= 18 ) {
									if( animTick >= 24 ) {
										if( animTick >= 29 ) {
											if( animTick >= 34 ) {
												if( animTick >= 35 ) {
													if( airborne ) { gravity = 30; frameId = 4; }
													else setState(Aids.HIT2);
												} else frameId = 28;
											} else frameId = 31;
										} else {
											velX = 50 * facing; bufY = 0; velZ = 0; frameId = 79; // +372=±50/+376=0/+348=0
										}
									} else { ofsX = -1600; ofsZ = -100; frameId = 77; }
								} else { ofsX = -1200; ofsZ = -2400; frameId = 76; }
							} else { ofsX = 0; ofsZ = -3000; frameId = 75; }
						} else { ofsX = 1200; ofsZ = -2400; frameId = 74; }
					} else {
						// F181(<9)/F182(9-16)/F183(17-24)/F184(25-32)/F122(33-36 突进)/F23(37-40)/F20(41)/空中F25+缓降‖落13(42+)
						if( animTick >= 9 ) {
							if( animTick >= 17 ) {
								if( animTick >= 25 ) {
									if( animTick >= 33 ) {
										if( animTick >= 37 ) {
											if( animTick >= 41 ) {
												if( animTick >= 42 ) {
													if( airborne ) { gravity = 30; frameId = 25; }
													else setState(Aids.HIT2);
												} else frameId = 20;
											} else frameId = 23;
										} else {
											velX = 50 * facing; bufY = 0; velZ = 0; frameId = 122;
										}
									} else { ofsX = -1600; ofsZ = -100; frameId = 184; }
								} else { ofsX = -1200; ofsZ = -2400; frameId = 183; }
							} else { ofsX = 0; ofsZ = -3000; frameId = 182; }
						} else { ofsX = 1200; ofsZ = -2400; frameId = 181; }
					}
					if( animTick < unlinkT ) { bufX = 0; velZ = 0; } // L32186/32300: 悬持期停进
					var vic113 = holding != null && (holding.actionId == Aids.VICTIM_KUBIKARI_AIR
						|| holding.subActionId == Aids.VICTIM_KUBIKARI_AIR); // GetSchedulerProxy(+304) — 现行/待执行兼容
					if( animTick < throwT && holding != null && vic113 ) {
						if( facing > 0 ) ofsX = -ofsX;              // +424==1 → v319 取反
						bufX = ofsX + holding.wx - wx;              // +372 = 吸附位 − 自身 x
						bufY = holding.wy - wy;                     // +376
						velZ = ofsZ + holding.wz - wz;              // +348 = 目标高度 − 自身 z
					} else {
						if( animTick == throwT ) {                  // 发射 tick: ±600 突进 + +348=1600
							bufX = 600 * facing;
							velZ = 1600;
						} else if( animTick == unlinkT ) {          // 断链 tick: +304=0 + Tsukitobasi
							holding = null;
							kd.res.SoundBank.playSe("Tsukitobasi"); // dword_4B9A24 = SE表[10]
						}
					}
					// 吸附窗内受害断链/非 113 → 中止: +304=0, +432=50 (L32217-32226/32331-32340)
					if( animTick > 1 && animTick < throwT && !vic113 ) {
						holding = null;
						setState(Aids.GRAB1);
					}
				}
			case Aids.VICTIM_KUBIKARI_AIR: // 113 首刈り投げ受害空 (case 0x71 L32344-32447)
				if( animTick == 1 ) {
					airborne = true;                     // +392=1
					bufX = bufY = 0;                     // +372/+376
					velX = velY = velZ = 0;              // +340/+344/+348
					decX = decY = 0;                     // +352/+356
					gravity = 0;                         // +360
					if( throwFrom != null ) stateArg1 = throwFrom.bossType; // +440 = +304 的 +188 (攻方体格变体)
					conMask = 0;                         // memset +453/+461 (L32359-32360)
				} else if( animTick == 2 && throwFrom != null ) {
					scriptDamage(Std.int(thwVal() * 60 / 100), throwFrom); // sub_41EF8A(60%×sub_4175B4(1)) (L32366-32368)
					projAtk = throwDmg;                  // sub_41F169(+242) → +240
					if( battle != null ) battle.blockHitPair(this, throwFrom); // +453[攻方槽]=-1 (L32370-32372)
				}
				specialOverlay = false;                  // +212=0
				{
					var bossVic = stateArg1 == 2 || stateArg1 == 3; // +440==2‖3 → 体格变体梯
					var launchT = bossVic ? 18 : 25;
					var landT = bossVic ? 24 : 33;
					// 帧梯: 前段 F15, 中段 F13, 发射窗 F19 (L32378-32398/32412-32426)
					if( bossVic ) {
						if( animTick >= 6 ) {
							if( animTick >= 18 && animTick < 20 ) frameId = 19;
							else if( animTick < 18 ) frameId = 13;
						} else frameId = 15;
					} else {
						if( animTick >= 9 ) {
							if( animTick >= 25 && animTick < 29 ) frameId = 19;
							else if( animTick < 25 ) frameId = 13;
						} else frameId = 15;
					}
					velZ = 0; // +348=0 悬空 (L32383/32428)
					if( animTick == launchT ) {            // 发射: 翻面 + vz=-3200 + +392=1
						facing = -facing;                  // +424=(+424==0)
						velZ = -3200;
						airborne = true;
					}
					if( animTick == landT ) setState(Aids.VICTIM_KUBIKARI_LAND); // +432=114
					// 断链中止 (L32400-32408/32437-32444): +304 空 ‖ tick>2 且攻方非 99 → +304=0, +432=76
					var atkGone = throwFrom != null && throwFrom.actionId != Aids.KUBIKARI_THROW
						&& throwFrom.subActionId != Aids.KUBIKARI_THROW;
					if( throwFrom == null || (animTick > 2 && atkGone) ) {
						throwFrom = null;
						setState(Aids.REBOUND_UP);
					}
				}
			case Aids.COMBINE_WAIT: // 82 同队合体待机 (sub_465E7E L51316, KD.exe.c 10512/11212/12897): F29 握手对立待机
				velX = velY = velZ = 0;
				decX = decY = 0;
				var pa = partnerTarget != null ? partnerTarget.actionId : -1;
				var psa = partnerTarget != null ? partnerTarget.subActionId : -1;
				var partnerInCombine = (pa == Aids.COMBINE_WAIT || pa == Aids.COMBINE_ATTACK || psa == Aids.COMBINE_WAIT || psa == Aids.COMBINE_ATTACK);
				if( partnerTarget == null || partnerTarget.dead || partnerTarget.hp <= 0 || !partnerInCombine ) {
					partnerTarget = null;
					combineAura = -1;
					setState(Aids.IDLE);
				} else if( !isCombineLeader && partnerTarget != null ) {
					// 跟随者每 tick 吸到领队身前 14px (面向侧), 同 Y, 不改 Z
					wx = partnerTarget.wx + 1400 * partnerTarget.facing;
					wy = partnerTarget.wy;
					facing = partnerTarget.facing > 0 ? -1 : 1;
				}
			case Aids.COMBINE_ATTACK: // 85 多段瞬移拳·合体绝招 (sub_426990 L28304-28621, 逐 tick 核实)
				if( animTick <= 60 ) {
					// 蓄力瞬移段 (L28314-28350): v394=(t-1)/4%6, 跟随者+3; 无每4tick音效 (旧 Teleport 误);
					// +372=0 每 tick 重写 (L28326) — ±700 仅 (t-1)%4==0 换向 tick (L28328-28348)
					var phase = Std.int((animTick - 1) / 4) % 6;
					if( !isCombineLeader ) phase = (phase + 3) % 6;
					frameOverride = (phase != 0 && phase != 3) ? 173 : 29;
					combineHidden = (phase == 4 || phase == 5); // +176 闪烁 (L28324-28325)
					bufX = 0; // +372 每 tick 清 0 (L28326) — 缓冲位不吃地面摩擦, velX(+340) 会被砍半
					if( (animTick - 1) % 4 == 0 ) {
						switch( phase ) {
							case 1, 4:
								bufX = 700 * facing;
							case 2, 5:
								facing = -facing; // +424=(+424==0); +372 已清 0 (L28339-28340)
							case 0, 3:
								bufX = -700 * facing;
						}
					}
				} else {
					// t61 发射块 (L28352-28410): +304 伙伴在 → 双方 +348=-1200/+360=30/+392=1;
					// 仅领队再 SE/+248/+213=-1/+255=0/+254=1 + memset(+453/+461) + +312=sub_466127,
					// 随后同 tick 落 LABEL_1007 追踪 — C 无独立 t61 帧: 领队 +204 被追踪帧覆写, 跟随者冻结蓄力帧
					if( animTick == 61 && partnerTarget != null ) {
						velZ = -1200;
						gravity = 30;
						airborne = true;
						if( isCombineLeader ) {
							// +254=1 已在入场 dmgMode; +248 按 TY 经 hitType 表
							var se = switch( type ) {
								case 1: "Special20";
								case 2: "Special08";
								case 3, 4: "Special04";
								default: "Special19";
							};
							kd.res.SoundBank.playSe(se);
							noGuard = true; // +255=0 不可防御 (L28393)
							if( battle != null ) battle.clearHitMarks(this); // memset +453/+461 (L28408-28409)
							var tgt = battle != null ? battle.pickCombineTarget(this) : null; // +312=sub_466127
							combineTarget = tgt;
							if( tgt != null ) tgt.combineTargetMark = true;
						}
					}
					// LABEL_1007 门 (L28412-28415): +312 && +304 && t<300 && 伙伴 AID==85 — 任一破走退出链
					// (查 subActionId: actionId 滞后一拍, 伙伴写 pending 退出即断链);
					// 跟随者 +312 恒为伙伴链非 0 → 其门只需伙伴在 85
					var partnerOk = partnerTarget != null
						&& partnerTarget.subActionId == Aids.COMBINE_ATTACK
						&& !partnerTarget.gone();
					if( animTick < 300 && partnerOk && (!isCombineLeader || combineTarget != null) ) {
						if( !isCombineLeader ) {
							// 跟随者贴领队 +176=1 隐身 + 仅拷 +328/+332/+336 坐标 (L28590-28594),
							// +424/+340..376 不写 (留自身蓄力段残值), 不独立追踪 — +204 不写
							combineHidden = true;
							wx = partnerTarget.wx;
							wy = partnerTarget.wy;
							wz = partnerTarget.wz;
							airborne = partnerTarget.airborne;
						} else {
							// 领队追踪段 (L28417-28587): 目标死(78/79/80,sub_41BE56 不查hp)/无敌(+177)→重选;
							// 被击倒未死(44-47, hp≤0) 仍是合法锁定 — 与 sub_466127 池一致
							var v394 = Std.int((animTick - 1) / 4) % 6;
							if( combineTarget != null
								&& (combineTarget.gone() || combineTarget.dead || combineTarget.invuln > 0) ) {
								combineTarget.combineTargetMark = false;
								var nt = battle != null ? battle.pickCombineTarget(this) : null;
								combineTarget = nt;
								if( nt != null ) nt.combineTargetMark = true;
							}
							// 朝向自旋 (L28421-28422): (t-1)%4==0 && v394∈{2,5} 翻 +424 — C 从不朝目标转
							if( (animTick - 1) % 4 == 0 && (v394 == 2 || v394 == 5) ) facing = -facing;
							// 追踪段帧 (L28425-28499): v394%3 每 4 tick 一帧 — TY1/2→19:18 TY3→21:20 TY4→14/15/16 TY0→15:14
							var ph3 = v394 % 3;
							frameOverride = switch( type ) {
								case 1, 2: ph3 != 0 ? 19 : 18;
								case 3: ph3 != 0 ? 21 : 20;
								case 4: ph3 == 0 ? 14 : (ph3 == 1 ? 15 : 16);
								default: ph3 != 0 ? 15 : 14;
							};
							if( combineTarget != null ) {
								var edx = combineTarget.wx - wx;
								var edy = combineTarget.wy - wy;
								var adx = edx > 0 ? edx : -edx;
								var ady = edy > 0 ? edy : -edy;
								// 主轴钳 (L28514-28577): X-major 严格 |dx|>|dy| (v269<=v268 走 Y);
								// 主轴 |delta|<限速 → 吸附全 delta, ≥限速 → ±限值 (X 150 / Y 60);
								// 副轴 = permille·次delta/1000, permille = 1000·|主vel|/|主delta| (主delta==0 → 0);
								// C 写 +372/+376 缓冲位 — 落地后地面摩擦不砍 (velX +340 会被 fricA 减半)
								var perm = 0;
								if( adx <= ady ) {
									bufY = ady >= 60 ? (edy > 0 ? 60 : -60) : edy;
									if( edy != 0 ) perm = Std.int(1000 * (bufY > 0 ? bufY : -bufY) / ady);
									bufX = Std.int(perm * edx / 1000);
								} else {
									bufX = adx >= 150 ? (edx > 0 ? 150 : -150) : edx;
									if( edx != 0 ) perm = Std.int(1000 * (bufX > 0 ? bufX : -bufX) / adx);
									bufY = Std.int(perm * edy / 1000);
								}
								// z 追踪 (+436>0 首落后启用, L28579-28585): +348=permille·dz/1000, <0→+392 复升空
								if( stateArg0 > 0 ) {
									var dz = combineTarget.wz - wz - 400;
									velZ = Std.int(perm * dz / 1000);
									if( velZ < 0 ) airborne = true;
								}
							}
						}
					} else {
						// 出口链 (L28597-28607): +348=0/+176=0/+177=0/+304=0 → +392?51:12
						combineExit85();
					}
				}
			case Aids.COMBINE_FLY: // 84 同队举起投出追踪飞踢 (sub_426990 L28145-28302, 逐段核实)
				// 入场初始化在 commitState (velZ=+400/g=0/+436=-1/+312 目标选); 帧 169..172 SeqTable
				if( (animTick - 1) % 6 == 0 ) kd.res.SoundBank.playSe("Special04"); // L28152: 每 6tick 连锁音 (+436 复用 SE 句柄)
				if( combineTarget != null ) {
					var tdx = combineTarget.wx - wx;
					var tdy = combineTarget.wy - wy;
					var tdz = combineTarget.wz - wz - 400; // v396: 瞄目标上方 4px
					var adx = tdx > 0 ? tdx : -tdx;
					var ady = tdy > 0 ? tdy : -tdy;
					// 主轴钳 (L28183-28246): X-major 严格 |dx|>|dy| (v280<=v279 走 Y 主轴);
					// 主轴 |delta|<限速 → 吸附全 delta, ≥限速 → ±限值 (X 300 / Y 60);
					// 副轴 = permille·次delta/1000, permille = 1000·|主vel|/|主delta| (主delta==0 → 0);
					// C 追踪段不写 +424 — 朝向仅入场时按同伴方向定 (L18099);
					// C 写 +372/+376 缓冲位 — 落地后不吃地面摩擦 (velX +340 会被 fricA 减半)
					var perm = 0;
					if( adx <= ady ) {
						bufY = ady >= 60 ? (tdy > 0 ? 60 : -60) : tdy;
						if( tdy != 0 ) perm = Std.int(1000 * (bufY > 0 ? bufY : -bufY) / ady);
						bufX = Std.int(perm * tdx / 1000);
					} else {
						bufX = adx >= 300 ? (tdx > 0 ? 300 : -300) : tdx;
						if( tdx != 0 ) perm = Std.int(1000 * (bufX > 0 ? bufX : -bufX) / adx);
						bufY = Std.int(perm * tdy / 1000);
					}
					// z 追踪 tick≥6 (L28248-28255): +348=permille·dz/1000; ==0 → +348=dz 吸附; <0 → +392=1 复升空
					if( animTick >= 6 ) {
						velZ = Std.int(perm * tdz / 1000);
						if( velZ == 0 ) velZ = tdz;
						if( velZ < 0 ) airborne = true;
					}
				}
				// 出口 (L28154-28167): tick≥300 ∥ +312==0 ∥ 目标 AID==80 → +392?51:12
				if( animTick >= 300 || combineTarget == null || combineTarget.actionId == Aids.DEAD_GONE ) {
					if( combineTarget != null ) combineTarget.combineTargetMark = false;
					combineTarget = null;
					partnerTarget = null;
					setState(airborne ? Aids.GRAB2 : Aids.HIT1);
				}
			case Aids.HUMAN_TORPEDO: // 178 (sub_426990 0xB2 L31593-31612): tick1 +304=0/+212=0/+257=1/+253=1(teamHitOf)/+248=-1/+213=-1;
				//   着地每 tick +340=±4·(+424) 驱动 (摩擦门 +340==0 不成立 → 贴地永不摩擦微加速滑);
				//   +372+=+340 受 +380 单向穿越钳 (16922-16940: 未达上限越界才钳, 已越不拉回); 帧 F162/163 每 4t 交替;
				//   t>8&&t%8==0 周期 memset (isMemsetTick 承)
				if( animTick == 1 ) specialOverlay = false; // +212=0
				if( !airborne ) {
					var nv = velX + 4 * facing;
					var cap = runV(); // +380 近似 (受害体残留奔跑上限)
					if( cap > 0 && velX < cap && nv > cap ) nv = cap;
					else if( cap < 0 && velX > cap && nv < cap ) nv = cap;
					velX = nv;
				}
				frameOverride = 162 + (Std.int((animTick - 1) / 4) % 2);
			case Aids.SELF_TORPEDO: // 179 (0xB3 L31614-31648): tick1 +212=0/+257=1/+248=-1/+240=防/+213=-1;
				//   +340=±4 每 tick (含空中); +372 反向时 ×9/10 收敛 (31631-31636); 着地 +400=1 跳取消;
				//   帧 F164/165; 周期 memset 同 178
				if( animTick == 1 ) specialOverlay = false;
				if( velX != 0 && (velX > 0) != (facing > 0) ) velX = Std.int(velX * 9 / 10);
				{
					var nv2 = velX + 4 * facing;
					var cap2 = runV();
					if( cap2 > 0 && velX < cap2 && nv2 > cap2 ) nv2 = cap2;
					else if( cap2 < 0 && velX > cap2 && nv2 < cap2 ) nv2 = cap2;
					velX = nv2;
				}
				tryDashJumpCancel(); // 着地 !+392→+400=1 (31626): 滑行中可跳
				frameOverride = 164 + (Std.int((animTick - 1) / 4) % 2);
			case Aids.HEADBUTT: // 164: C L30784 仅 t8 播 Karaburi (无 Special)
				if( animTick == 8 ) kd.res.SoundBank.playSe("Karaburi");
				strikeTickTail(); // 前4帧 A+B 跳取消 + t28 计时出口 (原 default 路径)
			case Aids.SUKURYU2: // 188 すくりゅうII (case 0xBC L33174-33212):
				//   每 tick +212=0; tick1: +436=0 + Sliding(dword_4B9A18) + +248=255 连打 +
				//   +372×=2 +380=+372 +352×=1.5 +240=(防+敏/2)/2 memset; t%10==0 memset
				//   (isMemsetTick); +204=t/4%4+245; |+372| ≤ 10×|+352| → +432=12
				specialOverlay = false;
				if( animTick == 1 ) {
					stateArg0 = 0;
					kd.res.SoundBank.playSe("Sliding");
					velX *= 2;
					decX = Std.int(decX * 1.5);
				}
				frameOverride = Std.int(animTick / 4) % 4 + 245;
				if( (velX < 0 ? -velX : velX) <= 10 * (decX < 0 ? -decX : decX) )
					setState(Aids.HIT1);
			case Aids.DASH_GRAB: // 167 (L30962-31041): tick1 +308≠0 → +372/+376=锚身侧剩余位移, tick2 +372=±100·sign
				if( animTick == 1 ) kd.res.SoundBank.playSe("Special09"); // C L31009
				if( animTick == 1 && dashGrabAnchor != null ) {
					var t = dashGrabAnchor;
					var tx = t.wx - facing * 50; // 锚 ±50 单位 = 0.5px 身侧 (L30979); 旧版 ×5000=50px 系单位误读
					var ty = t.wy;
					bufX = tx - wx; // +372=剩余位移 → physics 逐像素管线当 tick 抵达 (墙/高坎可拦, 同 C)
					bufY = ty - wy;
					velX = 0; velY = 0; // 位移全经 bufX/Y — 先行的摩擦/decX 衰减会把 +372 位移截半
					if( battle != null && battle.map != null ) {
						var tz = -100 * battle.map.groundPx(Std.int(tx / 100), Std.int(ty / 100)); // sub_446497
						if( tz > wz ) velZ = tz - wz;            // 落点地面更低: +348=落差, 本 tick 落地
						else if( tz < wz ) { velZ = 0; wz = tz; } // 落点地面更高: 瞬吸上台 (+336=v338)
					}
				} else if( animTick == 2 ) {
					velX = 100 * facing; // +372=100·sign(+372): 锚恒在面前 → sign 与朝向一致; 仅此 tick 写,
					velY = 0; velZ = 0;  // 其后 +340=0 由地面摩擦逐 tick 衰减 (~2px 止) — 旧版每 tick 重写=恒速滑行
				}
				{
					var end = SeqTable.transitionTick(actionId, type, bossType);
					if( end > 0 && animTick >= end )
						setState(SeqTable.transitionNext(actionId, airborne, bossType));
				}
			case Aids.CANNON_FLIGHT:
				// 140 人体炮弹 (原版 case 0x8C): 抛物线, 无 tick 出口 — 唯靠落地 (physics→landDispatch)
			case Aids.CANNON_FLIGHT2:
				// 141 机关滑行 (原版 case 0x8D): 水平减速直线, tick==40 → SA=12 且仅清 +352
				// (残速 +372 由地面摩擦滑停; 12/13 入场清 +392 — 28138-28142/12820-12827)
				if( animTick >= 40 ) {
					decX = 0;
					airborne = false;
					setState(Aids.HIT1);
				}
			default:
				if( isStrikeState(actionId) ) strikeTickTail();
		}
	}

	/** 出招态 default 尾: 冲刺攻击跳打断 + 127..130 贴地回收 + 计时出口 (专属 case 的 AID 如需同行为须显式调用) */
	function strikeTickTail() {
		tryDashJumpCancel(); // {125,126,166,97} 冲刺攻击跳打断 (10961-10968)
		// 127..130 无地面态: C 入场 +392=1, 落地 default → 13。贴地却仍留本 AID 时收回 13。
		if( !airborne && (actionId == Aids.AIR_KICK || actionId == Aids.AIR_PUNCH
				|| actionId == Aids.AIR_KICK_DASH || actionId == Aids.AIR_PUNCH_DASH) ) {
			setState(Aids.HIT2);
		} else {
			var end = SeqTable.transitionTick(actionId, type, bossType);
			if( end > 0 && animTick >= end )
				setState(SeqTable.transitionNext(actionId, airborne, bossType));
		}
	}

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

	/** 状态入口 (sub_409273 提交语义: +470 装填/防御计数清零等 + 出招入场物理) */
	function onEnterState() {
		// 脚本强帧/释放标记不跨状态 (骑乘 197-199/53-57 只属于 57/59)
		frameOverride = -1;
		stateArg2 = 0;
		// +250 纵深容差: 出招公共段每态入口重置 5 (sub_4097FE:13087), 部分招覆盖 (sub_426990 逐招)
		attackDepth = 5;
		dmgMode = 0; // tick1 默认 +254=0 (L13084)
		noGuard = false; // tick1 默认 +255=1 可防御 (L13085)
		teamHit = 0; // +253 提交清 0 (L13079); 弹体/爆气系各态入口再写 1/2
		hitFx = -1; // +213 提交重置 -1 (L13080); 下表各态入口再写 5/24/26
		forcedVictimAid = 0; // +264 每态重置 83=普通派发 (L13091); 复刻 0=无强制
		hitGrade = 0; // +259 每态 tick1 清 (同一序言块 L13091)
		// 超必杀入场 (提交器 L13096-13107): 新 AID>203 tick1 → SuperCombo SE + type19 收缩环特效 {0,-16}
		if( actionId > 203 ) hitGrade = 1; // +259=1: 204/205/206 入场写点 L34351/34441/34496 (201 的在其 tick1 块 L34598)
		if( actionId > 203 && battle != null ) {
			battle.pushFx({ owner: this, type: 19, age: -1, x: 0, y: -16, param: 0 });
			kd.res.SoundBank.playSe("SuperCombo"); // dword_4B9AE0
		}
		switch( actionId ) {
			case Aids.BODY_PROJECTILE, Aids.COMBINE_ATTACK: dmgMode = 1; // 169/85 L31264/L28394
			case Aids.COMBINE_FLY: dmgMode = 0; // 84 +248=1 走普通 4×atk/def
			case Aids.CANNON_FLIGHT, Aids.CANNON_FLIGHT2, 88: dmgMode = 2; // 140/141/88 无视防
			case Aids.SPIN_DOWN: noGuard = true; // 17 撞墙反弹 +255=0 (L15018-15030 区)
			default:
		}
		teamHit = teamHitOf(actionId); // +253 入场重写组 (提交清 0 在 L2736)
		// +238 空中跳计数: 7/8 tick1 自增 (13284/13334); 落地清 0 在 landDispatch
		if( actionId == Aids.TAKEOFF || actionId == Aids.DASH ) ++airJumpCt;
		switch( actionId ) {
			// +213 命中演出覆盖 (tick1 写点): 61@14913=5 91@30389=5 97@31761=5 169@31262=5
			//   → Hit02; 159@30267/160@30313/161@30367=24 → Hit04; 166@30931=26 → Hit05
			case Aids.HIT_GUARD, Aids.AURA_PUNCH_CHARGE, Aids.BOSS_COMBO, Aids.BODY_PROJECTILE:
				hitFx = 5;
			case Aids.DASH_JUMP_PUNCH, Aids.DASH_PUNCH_ALT, Aids.JUMP_PUNCH:
				hitFx = 24;
			case Aids.RUN_SPIN:
				hitFx = 26;
			default:
		}
		switch( actionId ) {
			case 151, 161, 163, 169: attackDepth = 10;
			case 154: attackDepth = 12;
			case 164: attackDepth = 6;
			case 165: attackDepth = 9;
			default:
		}
		switch( actionId ) {
			case Aids.GRAB1, Aids.GRAB2:
				// 50/51 入场 (sub_4097FE case 0x32/0x33, 13518-13523): +360=30 恢复重力 + +212=0。
				// 85 合体内部落地事件把 gravity 清 0 (landDispatch), z 追踪 velZ<0 再升空不补 gravity;
				// 出口入 51 若仍 g=0 则永远悬空卡落地缓冲帧 — 入口恢复是 C 的正规通路。
				gravity = 30;
				specialOverlay = false;
			case Aids.HIT_GUARD:
				// C L14906-14922: 反弹入口必须脱离抓持，否则 physics 会一直早退。
				stateArg0 = 0;
				frameOverride = 49;
				projAtk = Std.int(Math.min(65535, 2 * throwDmg));
				if( heldBy != null ) {
					throwFrom = heldBy;
					if( heldBy.holding == this ) heldBy.holding = null;
					heldBy = null;
				}
				conMask = 0;
			case Aids.JUMP_GUILLOTINE, Aids.JUMP_ELBOW, Aids.RUN_KICK:
				stateArg0 = 0; // +436 触地反弹/翻越计数清零 (L29709/29739/27088)
			case Aids.GUARD:
				guardHits = 0; // +221 进入防御清零 (11013/11602)
			case Aids.ROLL_SLAM: // 42: +436 = 翻滚方向 (按入场水平速度)
				stateArg0 = velX >= 0 ? 1 : 0;
			case Aids.WEAPON_THROW, 171, 172, 173, 180, 183, 184, 185, 186, 189, 190, 191, 192, 193, 194, 195, 196, 197, 198:
				if( heldWeapon != null ) throwWType = heldWeapon.wtype;
			case Aids.HELD_FRONT, Aids.HELD_SIDE, Aids.HELD_BEHIND, Aids.HELD_SIDE2:
				loadGetupTimer(); // +470 装填 (12766-12782)
			case Aids.HOLD_FRONT, Aids.HOLD_BACK, Aids.HELD_FRONT2, Aids.HELD_BACK2,
				Aids.HOLD_CARRY, Aids.HELD_AIR, Aids.HELD_GROUND,
				Aids.VICTIM_SCREW, Aids.VICTIM_SPIKE, Aids.VICTIM_KUBIKARI_AIR,
				Aids.VICTIM_TRIPLE, Aids.VICTIM_FACE_GRAB, Aids.VICTIM_SHOULDER,
				Aids.VICTIM_SPIN, Aids.VICTIM_HUG, Aids.VICTIM_WINDMILL,
				Aids.VICTIM_PIN, Aids.VICTIM_OVERHEAD, Aids.MATE_HELD, Aids.COUNTER_VICTIM:
				// 被抓瞬间掉武器 (sub_41B990 受害写点末行 → sub_41F6DE L20005):
				// 57/58 与全部专用投 (90..108 受害 110..122) 经同一受害写点 — 持械者被抓即空手
				if( holdWeapon && battle != null ) battle.dropWeapon(this);
			case Aids.DEAD_PRONE, Aids.DEAD_SUPINE:
				velX = velY = 0;
				decX = decY = 0;
			case Aids.DEAD_GONE:
				if( battle != null ) battle.onFighterGone(this); // 80 tick==1: 掉落+队伍计数 (16257-16298)
			default:
		}
		applyStrikeEntry(actionId);
	}

	/**
	 * +470 装填 (sub_409273 12766-12782): +246 + 150 − sub_423AC3(this,1), clamp 30..255。
	 * sub_423AC3 = りばーす(+518) 基础值按 HP 比例放大 (<10% ×1.5, <50% ×1.1)。
	 */
	function loadGetupTimer() {
		if( getupTimer == 0 && getupArmed == 1 ) {
			var t = maxHitDamage + 150 - reversValue();
			if( t < 30 ) t = 30;
			if( t > 255 ) t = 255;
			getupTimer = t;
			getupArmed = 0;
			maxHitDamage = 0;
		}
	}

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
			// 水平走动面向同伴且双方无武器/未被举/未浮空 → 双方进入 82 合体待机 (F29)
			if( dx != 0 && !holdWeapon && holding == null && heldBy == null && holdPartner == null && carriedBy == null && battle != null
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
		if( battle == null || input == null || bossType == 1 || holdWeapon || holding != null || holdPending != null ) return false;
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
		// 82 合体待机按 B 取消跳开 (sub_402C05 L11625-11631)
		if( actionId == Aids.COMBINE_WAIT ) {
			// C L11625-11631: 双方 sub_421051 解散 (+312/+304=0 → pending 3);
			// 仅按下者补虚拟踢+跳 (+231=5/+233=5 → 后跳脱离), 伙伴原地回待机不跳
			var p = partnerTarget;
			partnerTarget = null;
			combineAura = -1;
			// 后跳脱离 (tryJump 的 A+B 双键门不满足 — C 是虚拟双键派生, 直写等效)
			airborne = true;
			velZ = jumpVz();
			gravity = 30;
			decX = decY = 0;
			jumpType = 2;
			velX = -150 * facing;
			velY = 0;
			setState(Aids.TAKEOFF);
			if( p != null ) {
				p.partnerTarget = null;
				p.combineAura = -1;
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
			carriedBy.holdPartner = null;
			carriedBy = null;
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
	// 物理: 积分 + 地形碰撞 (sub_4126CE 移植)
	// 由 Battle.tickBattle 在每个 f.commitState() 之后调用
	// =====================================================================

	static inline var STEP_TOL = 400;       // 步行自动上坎容差 (单位, =4px=1级)
	static inline var DROP_TOL = 800;       // C 17850-17852: 脚底离地 <800 (8px) 吸附, ≥800 转下落
	static inline var SLOPE_TOL = 1200;     // 坡道邻接吸附容差 (=12px)
	static inline var DEPTH_STEP_TOL = 800; // 纵深换行允许台阶 (8px)
	static inline var PIT_KO_DEPTH = 3200;  // 坠坑深度阈值 (=32px)

	/**
	 * @param st    地形表 (null 时用平地 fallback: AutoTest/headless)
	 * @param fell  坠坑出局回调
	 */
	public function physics(st:kd.stage.StageMap, fell:Fighter->Void) {
		if( carriedBy != null ) { syncCarried(st); return; } // 被举: 坐标吸到搬运者头顶, 跳过地形 (sub_4126CE 17321)
		if( heldBy != null && !needsHeldPhysics() ) return; // 抓投锁定: 位置由 syncHeld 强制 (16823); dispX 随攻方
		if( hitStop > 0 ) {          // +474 硬直: 物理全停 (16670-16671), 本 tick 无位移
			dispX = 0;
			return;
		}

		// --- 速度合成: 减速场作用于持久速度, 越零即硬停 (原版 17879-17889: sign(ax+buf)==sign(ax) → 清零) ---
		// 仅在无每 tick 速度写入的状态消费 (RUN/WALK 每 tick 重写 velX, decX 只作为急停继承字段;
		// 否则向左跑 velX 与 decX 同号会被误判越零 → 原地跑步)
		if( actionId != Aids.RUN && actionId != Aids.WALK ) {
			if( decX != 0 ) {
				var nv = velX + decX;
				if( nv == 0 || (nv < 0) == (decX < 0) ) { velX = 0; decX = 0; }
				else velX = nv;
			}
			if( decY != 0 ) {
				var nv = velY + decY;
				if( nv == 0 || (nv < 0) == (decY < 0) ) { velY = 0; decY = 0; }
				else velY = nv;
			}
		}
		// --- 地面摩擦 (LABEL_565 17862-17878): 无本帧加速度时持久速度按格 frictionA 衰减 ---
		// (普通格 A=50 砍半急停; 冰面 A=90 保留 90% → 滑行)
		var fricA = 50;
		var fricB = 100;
		if( st != null ) {
			var cell = st.cellOf(Std.int(wx / 100), Std.int(wy / 100));
			if( cell != null ) terrainType = cell.terrainType;
			fricA = st.fricAAt(Std.int(wx / 100), Std.int(wy / 100));
			fricB = st.fricBAt(Std.int(wx / 100), Std.int(wy / 100));
		}
		if( !airborne && decX == 0
			&& actionId != Aids.WALK && actionId != Aids.RUN
			&& actionId != Aids.CONVULSE && actionId != Aids.CONVULSE2
			// 178/179 着地时每 tick 写 +340=±4 驱动输入 (31599/31629) → C 摩擦门 (+340==0 才衰减) 永不满足
			&& actionId != Aids.HUMAN_TORPEDO && actionId != Aids.SELF_TORPEDO ) {
			if( velX != 0 ) velX = Std.int(velX * fricA / 100);
			if( velY != 0 ) velY = Std.int(velY * fricA / 100);
		}

		// --- 冰面注入率 (16850-16874): frictionB<100 时位移累积器每 tick 只进 B%, 钳到目标速度 ---
		var lagActive = !airborne && fricB < 100 && (actionId == Aids.WALK || actionId == Aids.RUN);
		if( lagActive ) {
			iceLagX += Std.int(velX * fricB / 100);
			iceLagY += Std.int(velY * fricB / 100);
			if( velX >= 0 && iceLagX > velX ) iceLagX = velX;
			if( velX < 0 && iceLagX < velX ) iceLagX = velX;
			if( velY >= 0 && iceLagY > velY ) iceLagY = velY;
			if( velY < 0 && iceLagY < velY ) iceLagY = velY;
		} else if( iceLagX != 0 || iceLagY != 0 ) {
			// 离开冰面走跑: 滞后动量并入持久速度 (普通格本就 ≈目标速度, 无感)
			if( airborne || (actionId != Aids.WALK && actionId != Aids.RUN) ) { velX = iceLagX; velY = iceLagY; }
			iceLagX = 0;
			iceLagY = 0;
		}

		// 传送带推力 (16758-16822): 未倒地时每 tick 施加; 跨格换向一次性补偿残留动量 (开战准备期 READY 与输入封锁期屏蔽)
		// 施放门 = +178 自由物理态 (16952-16956): 复刻等价 = !dead (C +178 仅在 78/79 死亡链清 0 等少数点)
		if( st != null && actionId != Aids.READY && !kd.core.Battle.inputLock && !dead ) {
			var push = st.pushVx(Std.int(wx / 100), Std.int(wy / 100));
			if( push != conveyorPrev ) {
				bufX += (push != 0 && (push > 0) == (conveyorPrev > 0)) ? conveyorPrev - push : conveyorPrev;
				conveyorPrev = push;
			}
			if( !airborne ) {
				bufX += push;
				bufY += st.pushVy(Std.int(wx / 100), Std.int(wy / 100));
			}
		}

		var mvx = (lagActive ? iceLagX : velX) + bufX;
		var mvy = (lagActive ? iceLagY : velY) + bufY;
		bufX = 0;
		bufY = 0;
		tickMvx = mvx; // +372 字段在 Y 轴处理期仍持值 (88 墙挡支 +436 依此)
		var wxInt = Std.int(wx / 100); // +388 位移基线 (L17313-17316)

		// --- 屏幕缘推回 (17003-17020): 门 = 近图缘 ∥ 人类(+164==0) ∥ 非生存模式; 本 tick X 位移
		// 改写为落到屏幕 [8,311] 的修正量 — 手控角色跑不出屏幕; 被钳 tick +388 加回 velX (v93) 保持镜头驱动。
		// 判定用本 tick 试探落点 (L16993-17000: C 临时 +v102 算 v55/v54 后还原): 旧码按当前位判 →
		// 镜头锁死缘会过冲 1 tick 再被拉回 (8→5→8 抖动); 推回触发 v52 分派 (L17021-17053)。
		var screenClamp = false;
		if( battle != null && battle.stage != null && battle.stage.stageW > 0 ) {
			var postPx = Std.int((wx + mvx) / 100);
			var nearWorld = postPx < 8 || postPx >= battle.stage.stageW - 8;
			// C 门 = 近图缘 ∥ 人类 ∥ mode≠3(生存) — 复刻编号 2=生存 (C +116==3, CPU 屏外入场不钳)
			if( battle.mode != 2 || brain == null || nearWorld ) {
				var sx = postPx - battle.cameraX;
				var edge = 0;
				if( sx < 8 ) {
					mvx = (battle.cameraX + 8) * 100 - Std.int(wx);
					if( velX < 0 && decX > 0 ) velX = 0;
					edge = -1;
				} else if( sx >= 312 ) {
					mvx = (battle.cameraX + 311) * 100 - Std.int(wx);
					if( velX > 0 && decX < 0 ) velX = 0;
					edge = 1;
				}
				if( edge != 0 ) {
					screenClamp = true;
					mvx = edgeDispatch(edge, mvx, true);
				}
			}
		}

		// --- X 方向逐像素推进 (17079-17227) ---
		if( mvx != 0 ) moveAxisX(st, mvx);

		// --- Y 方向纵深闸门 (17090-17100) ---
		if( mvy != 0 ) moveAxisY(st, mvy);

		// --- 世界边界 (16997-17067): 兜底钳 — 屏幕缘已落在 [cam+8,cam+311] ⊂ [8,W-9] 内, 同 tick 不双触发 ---
		var minX = 800, maxX = (st != null ? st.stageW - 8 : 496) * 100;
		if( wx < minX ) {
			wx = minX;
			edgeDispatch(-1, 0, false);
		}
		if( wx > maxX ) {
			wx = maxX;
			edgeDispatch(1, 0, false);
		}
		if( st != null ) {
			var maxWy = st.depthPx() * 100 - 1;
			if( wy < 0 || wy > maxWy ) {
				wy = wy < 0 ? 0 : maxWy; // Y 越界置 v52 (L17054-17064)
				// v52 尾支唯一消费 = AID 88 (L17065-17076): +436=(屏x v54<160); edgeDispatch 已发则跳过
				if( actionId == Aids.MATE_FLY && subActionId != Aids.LAUNCH_L ) {
					var sxNow = Std.int(wx / 100) - (battle != null ? battle.cameraX : 0);
					mateFlyHit(sxNow < 160 ? 1 : 0);
				}
			}
		}
		dispX = Std.int(wx / 100) - wxInt; // 实际整数位移 = 相机驱动量 (ΣΔfloor ≡ 位置总位移, 钉住带内角色)
		if( screenClamp ) dispX += Std.int(velX / 100); // v93: 被钳 tick 驱动量加回意图速度 (L17313-17316)

		// --- Z: 高度积分 / 落地 / 吸附 ---
		integrateZ(st, fell);
	}

	/** 格阻挡分派 (sub_4126CE 17228-17311, 优先序): ①撞入伤害格 ②弹性垫 terrain==1 反向继续冲刺
	 *  (17240-152: 翻 +424/+372/+352, 保持奔跑, AID∈{10,125,126,135,89}) ③34 表 = {178,179} ∪
	 *  地面{10,135,89,120} — 34 把人抛回 (撞飞倒地); 音效+自伤仅 178/120 子支 (17266-17270, 10/135/89 无声)。 */
	function tileBlockHit(st:kd.stage.StageMap, cx:Int, cy:Int, sign:Int) {
		bumpFloor(st, cx, cy);
		var cell = st.cellOf(cx, cy);
		var ter = cell != null ? cell.terrainType : -1;
		if( ter == 1 ) {
			switch( actionId ) {
				case Aids.RUN, 125, 126, 135, 89, 187:
					facing = -facing;
					velX = -velX;
					decX = -decX;
					bounceStunTimer = 15;
					return;
				default:
			}
		}
		var hit34 = switch( actionId ) {
			case 178, 179: true;
			case Aids.RUN, 135, 89, 120: !airborne;
			default: false;
		}
		if( hit34 ) {
			// 178/120 子支 (17266-17270): SE Down02 + sub_41261C(+242→throwDmg, 归属 +316→throwFrom) 自伤; 179 无声无伤
			switch( actionId ) {
				case 178, 120:
					kd.res.SoundBank.playSe("Down02");
					scriptDamage(throwDmg, throwFrom);
				default:
			}
			enterWallBounce(sign); // +432=34 +436=(+372<0) + sub_41F6DE 掉械
			// 叠持链解绑 (17276-17280): 自身被持(+304) 且持人(+288) → 双向释放
			if( heldBy != null && holding != null ) {
				heldBy.holding = null;
				heldBy = null;
				holding.heldBy = null;
				holding = null;
			}
			return;
		}
		// 88 同伴弹 (17283-17290): (X|Y 阻挡) && AID==88 → 自伤+242 无归属 + SE Hit02 + 34 (+436=+372<0)
		if( actionId == Aids.MATE_FLY ) {
			mateFlyHit(sign < 0 ? 1 : 0);
			return;
		}
		switch( actionId ) {
			case 147, 155, 158, 187, 104: // 冲刺系撞墙反转 (docs §3.4 保留)
				velX = -velX;
				decX = -decX;
			default: // 其余状态纯位置阻挡 (不改态不清速, 每 tick 顶墙重判)
		}
	}

	/** 图缘/屏缘分派 (17004-17076 v52 支): 147(+436==0)/187/104(持人链) 速度反转且本 tick 位移反号
	 *  (L17026-17030 翻 +372/v102/+352; 104 先翻 +424); 178/179/120(!linked) → 34 不掉武器
	 *  (v52 支 L17032-17046 无 sub_41F6DE; 音仅 178/120); 61 反弹小跳 (+436=1, vx=/2, vz=-300, g30)。
	 *  screen=false 才走 Stage01 地形1 绳索支 (v52 支无地形1 逻辑 — Stage01 绳索由 tileBlockHit 格阻挡管)。
	 *  @return mv (反转态取负) 供调用方作本 tick 位移 */
	function edgeDispatch(sign:Int, mv:Int, screen:Bool):Int {
		if( !screen && battle != null && battle.stage != null && battle.stage.stageId == 1 ) {
			switch( actionId ) {
				case Aids.RUN, 125, 126, 135, 89, 187:
					facing = -facing;
					velX = -velX;
					decX = -decX;
					bounceStunTimer = 15;
					return mv;
				default:
			}
		}
		var linked = holding != null || heldBy != null; // C +304 (landDispatch 104/118 同约定)
		switch( actionId ) {
			case Aids.SPIN_ATTACK if( stateArg0 == 0 ): // 147 +436==0
				velX = -velX;
				decX = -decX;
				mv = -mv;
			case Aids.RUN_ROLL_CRASH: // 187
				velX = -velX;
				decX = -decX;
				mv = -mv;
			case Aids.THROW_SPIN if( linked ): // 104 需持人链 (+304≠0)
				facing = -facing;
				velX = -velX;
				decX = -decX;
				mv = -mv;
			case Aids.HUMAN_TORPEDO, Aids.SELF_TORPEDO: // 178/179
				// 178 子支 (L17039-17042): SE Down02 + sub_41261C(+242→throwDmg, 归属 +316→throwFrom) 自伤
				if( actionId == Aids.HUMAN_TORPEDO ) {
					kd.res.SoundBank.playSe("Down02");
					scriptDamage(throwDmg, throwFrom);
				}
				enterWallBounce(sign, false);
			case Aids.VICTIM_WINDMILL if( !linked ): // 120 未持人 (同 178 子支: SE + 自伤)
				kd.res.SoundBank.playSe("Down02");
				scriptDamage(throwDmg, throwFrom);
				enterWallBounce(sign, false);
			case Aids.MATE_FLY: // 88 v52 尾支 (L17065-17076): 自伤+242 无归属 + SE Hit02 + 34 (+436=v54<160)
				mateFlyHit(sign < 0 ? 1 : 0);
			case Aids.HIT_GUARD: // 61
				stateArg0 = 1;
				velX = Std.int(-velX / 2);
				velZ = -300;
				gravity = 30;
			default:
		}
		return mv;
	}

	/** 88 同伴弹撞挡/越界反弹 (17283-17290 / 17065-17076): 自伤 sub_41261C(+242→throwDmg, 归属 0=无) +
	 *  SE Hit02 + +432=34。dir01 = +436 (墙挡支 +372<0; 屏缘支 v54<160)。 */
	function mateFlyHit(dir01:Int):Void {
		scriptDamage(throwDmg, null);
		kd.res.SoundBank.playSe("Hit02");
		enterWallBounce(dir01 == 1 ? -1 : 1, false);
	}

	/** 34 撞墙反弹入场 (docs L399): vx=±200 反向 / vz=-500 / g40 → 抛起后落地转 44/45 (撞飞倒地) */
	function enterWallBounce(sign:Int, dropWeapon:Bool = true):Void {
		// 撞阻挡格 34 表入场前置掉武器 (sub_4126CE 17266-17280 → sub_41F6DE); v52 屏缘支无此写点
		if( dropWeapon && holdWeapon && battle != null ) battle.dropWeapon(this);
		stateArg0 = sign < 0 ? 1 : 0; // +436 = (vx<0)
		setState(Aids.LAUNCH_L); // +432=34, 下一 tick 提交 (物理写 pending 与原版同拍)
		facing = -sign;
		velX = -sign * 200;
		decX = 0;
		iceLagX = 0;
		airborne = true;
		velZ = -500;
		gravity = 40;
	}

	/** X 推进 (sub_4126CE 17079-17227): 地面态步坎 ≤400 可爬 (坡邻接 ≤1200 直接吸 Z),
	 *  空中态脚低于目标格顶即挡 (L17118 v49≤0 — 击退不会飘上高地块); 阻挡 → tileBlockHit。 */
	function moveAxisX(st:kd.stage.StageMap, mv:Int) {
		var sign = mv > 0 ? 1 : -1;
		var remain = mv < 0 ? -mv : mv;
		var feetPx = -wz;
		while( remain > 0 ) {
			var step = remain > 100 ? 100 : remain;
			var nx = wx + sign * step;
			if( st == null ) {
				wx = nx;
			} else {
				var cx = Std.int(nx / 100);
				var cy = Std.int(wy / 100);
				var gNew = st.groundPx(cx, cy);
				var blocked = gNew == kd.stage.StageMap.WALL;
				if( !blocked && gNew != kd.stage.StageMap.PIT ) {
					var bd = gNew * 100 - feetPx;
					if( airborne ) blocked = bd > 0; // 空中阈值 0 (L17118)
					else {
						// 平坎 ≤4px (STEP_TOL=400); 目标格坡码≠0 才放宽到 12px (L17106-17112)
						var nc = st.cellOf(Std.int(nx / 100), Std.int(wy / 100));
						var slopeAdj = nc != null && nc.slope != 0;
						blocked = bd > (slopeAdj ? SLOPE_TOL : STEP_TOL);
					}
				}
				if( blocked ) {
					tileBlockHit(st, cx, cy, sign);
					break;
				}
				if( gNew != kd.stage.StageMap.PIT && !airborne ) {
					var diff = gNew * 100 - feetPx;
					if( diff < -DROP_TOL ) {
						startFreeFall(); // 跨到明显更低地面: 转下落 (LABEL_565), 仍推进
					} else {
						// 上坎/坡道/小落差: Z 吸附到新地面 (sub_4126CE 坡道自动抬升)
						wz = -gNew * 100;
						velZ = 0;
						gravity = 0;
						groundRefPx = gNew;
						feetPx = gNew * 100;
					}
				}
				wx = nx;
			}
			remain -= step;
		}
	}

	/** Y 纵深 (17090-17100): 行走允许 ≤8px 台阶换行 (v88>799 阻挡); 空中脚低于目标行格顶即挡
	 *  (v88>0); 被挡触发撞入伤害线, 不触发 34 表 (L17257 要求 v106)。 */
	function moveAxisY(st:kd.stage.StageMap, mv:Int) {
		if( st == null ) {
			wy += mv;
			return;
		}
		var sign = mv > 0 ? 1 : -1;
		var remain = mv < 0 ? -mv : mv;
		while( remain > 0 ) {
			var step = remain > 100 ? 100 : remain;
			var ny = wy + sign * step;
			var gNew = st.groundPx(Std.int(wx / 100), Std.int(ny / 100));
			var blocked = false;
			if( gNew == kd.stage.StageMap.WALL ) {
				blocked = true;
			} else if( gNew == kd.stage.StageMap.PIT ) {
				// 走入坑上空: 允许通过, 离地即转下落 (LABEL_565)
				if( !airborne ) startFreeFall();
			} else if( !airborne ) {
				var curG = st.groundPx(Std.int(wx / 100), Std.int(wy / 100));
				var diff = gNew - curG;
				if( diff > 0 ) {
					blocked = diff * 100 >= DEPTH_STEP_TOL; // 目标行更高且 ≥8px: 阻挡 (v88>799)
				}
			} else {
				// 空中: 脚低于目标行格顶即挡 (C v88>0, L17090-17097)
				if( -wz < gNew * 100 ) blocked = true;
			}
			if( blocked ) {
				bumpFloor(st, Std.int(wx / 100), Std.int(ny / 100)); // Y 向阻挡同触发撞入伤害线 (C 17236-17239)
				// v87 唯一消费点 = 88 同伴弹支 (17283-17290): 自伤+242 无归属 + Hit02 + 34 (+436=+372<0)
				if( actionId == Aids.MATE_FLY ) mateFlyHit(tickMvx < 0 ? 1 : 0);
				break;
			}
			wy = ny;
			remain -= step;
		}
	}

	/**
	 * 离地转入下落 (sub_4126CE LABEL_565 17850-17978): 走/跑/待机等失地时,
	 * 保留态名单 (44-47/78/79 及被持/被抓 54/55/59/60) 只置空中不换态;
	 * 其余直写 SA=50、tick 清零、ax/ay 清零 (提交时 case 50 置 +392=1 开始受重力)。
	 */
	function startFreeFall() {
		if( airborne ) return;
		// C 提交管线对专用投组 (90/110/117/118 及受害 111/115) 置 +392=1 豁免"离地转下落"
		// (sub_409273 L12830-12893): 被攻方带着飞越坑/边缘时不转自由落体
		if( heldBy != null ) {
			switch( actionId ) {
				case Aids.VICTIM_SCREW, Aids.VICTIM_SPIKE, Aids.VICTIM_TRIPLE,
					Aids.VICTIM_SHOULDER, Aids.VICTIM_SPIN: return;
				default:
			}
		}
		airborne = true;
		velZ = 0;
		gravity = 30;
		switch( actionId ) {
			case Aids.HELD_FRONT, Aids.HELD_SIDE, Aids.HELD_BEHIND, Aids.HELD_SIDE2,
				Aids.DEAD_PRONE, Aids.DEAD_SUPINE,
				Aids.HELD_FRONT2, Aids.HELD_BACK2, Aids.HELD_AIR, Aids.HELD_GROUND,
				Aids.THROW_SPIN, Aids.VICTIM_SPIN: // 104/118 失地只置 +392 (17911-17920)
				return;
			case Aids.VICTIM_WINDMILL if( stateArg0 == 1 ): // 120 +436==1
				return;
			default:
		}
		bufX = 0;
		bufY = 0; // +352/+356=0 (17903 区)
		setState(Aids.GRAB1);
	}

	/** Z 积分 + 落地检测 + 站立硬吸附 (16731-16737 / 17346 / LABEL_565) */
	function integrateZ(st:kd.stage.StageMap, fell:Fighter->Void) {
		// 141 机关滑行: 原版 +428==141 → goto LABEL_654 (17321) — 地面采样/落地/坠坑/吸附/重力整段跳过,
		// 仅积 Z (本态 velZ=0/gravity=0, 水平直线飞行至 tick40 → SA=12)
		if( actionId == Aids.CANNON_FLIGHT2 ) {
			wz += velZ;
			velZ += gravity;
			return;
		}
		if( st == null ) {
			// 无地形 fallback (AutoTest): 平面 z=0
			if( airborne ) {
				var prevWz = wz;
				var usedVz = velZ;
				wz += usedVz;
				if( usedVz >= 0 && -prevWz >= 0 && -wz < 0 ) {
					if( tryLandBounce(0) ) return;
					wz = 0;
					velZ = 0;
					gravity = 0;
					airborne = false;
					landDispatch();
					return;
				}
				velZ = usedVz + gravity;
			} else {
				wz = 0;
			}
			return;
		}

		var xPx = Std.int(wx / 100);
		var yPx = Std.int(wy / 100);

		if( !airborne ) {
			// 站立: 吸附到当前格地面 (sub_4126CE 采样前吸附)。
			// 台阶落差 >3px (超过坡道每像素 ±2px 的连续变化) → 转入下坠, 不瞬移到低处地面。
			var g = st.groundPx(xPx, yPx);
			if( g == kd.stage.StageMap.PIT ) {
				// 站立点消失 (坑): 转入下坠 (LABEL_565)
				startFreeFall();
			} else if( g != kd.stage.StageMap.WALL ) {
				// groundRefPx/g 均为 px, DROP_TOL=800 为 1/100 像素: 换算后比较 (C 17850-17852 脚底离地 ≥800=8px 转下落)
				var diff = (groundRefPx - g) * 100; // >0 地低于脚(落差) / <0 地高于脚
				if( diff >= DROP_TOL ) {
					// 脚底离地 ≥8px: 转下落 (C <800 吸附, 17850-17852)
					startFreeFall();
				} else if( diff < -800 ) {
					// 地比脚高 >8px: C LABEL_565 (17848-17849) 吸附支要求高差 ≤ 步坎容差 v99 —
					// 正常移动到不了这种格 (X/Y 闸门拦截), 只有直写坐标可达; 不吸附不拉扯, 保留 z 由 X 推进出格
				} else {
					wz = -g * 100;
					groundRefPx = g;
				}
			}
			updateDrawOmit(st, xPx, yPx, g);
			return;
		}

		// 空中: 积分 (原版顺序: 先按当前 vz 位移, tick 末 +348 += +360 @17980; 无下落末速上限)
		var prevWz = wz;
		var usedVz = velZ;
		wz += usedVz;

		xPx = Std.int(wx / 100);
		yPx = Std.int(wy / 100);
		var g2 = st.groundPx(xPx, yPx);
		if( airborne && g2 == kd.stage.StageMap.WALL ) {
			// 击飞角色被世界边界夹持悬在立面墙/出图上方: 墙格不可站立, 若不处理将永不落地。
			// 向图内逐格回退采样最近可行走地面作为落点 (与边界 wx 夹持配合, 边缘站立态本就冻结在最后高度)。
			var dirIn = xPx * 2 < st.stageW ? 8 : -8;
			var sx = xPx;
			for( i in 0...16 ) {
				sx += dirIn;
				var gAlt = st.groundPx(sx, yPx);
				if( gAlt != kd.stage.StageMap.WALL && gAlt != kd.stage.StageMap.PIT ) {
					g2 = gAlt;
					break;
				}
			}
		}
		if( g2 == kd.stage.StageMap.PIT ) {
			drawOmit = 0;
			// 准备阶段待机 (AID 0 READY) 豁免坠坑 (sub_4126CE L16763: +428 门控)
			if( actionId == Aids.READY ) {
				wz = -groundRefPx * 100;
				velZ = 0;
				gravity = 0;
				airborne = false;
				return;
			}
			// 坠坑: 下沉超过 32px 出局 (sub_4259A4 判据 *336 > 3200); koDone 门 = 下沉期逐 tick 只结算一次
			if( wz > PIT_KO_DEPTH && !koDone ) {
				koDone = true;
				// そくしちけい byte_4B99E0 三态 (sub_4259A4 L24725-24746, 全模式统一无 mode 分支):
				// 0=あり 坠坑即死 (Action 80); ≠0 安全地块随机重生; 2=げんてん 重生前 +580/+588 各 −5。
				// (2026-09 勘误: 旧版故事模式扣 punch/def −5 系误读 +145/+147 = 分数字段, C 无该分支)
				if( (battle != null ? battle.deathTerrainMode : kd.core.Config.deathTerrainMode) != 0 ) {
					if( (battle != null ? battle.deathTerrainMode : kd.core.Config.deathTerrainMode) == 2 ) {
						score -= 5;
						scoreDelta -= 5; // +588 同减 → ShowPoint 指示与 Cursour 音联动 (L24732)
					}
					// C sub_4259A4 L24736-24750: x 限屏带 scroll+8+rand%303 / y 全纵深,
					// 拒绝采样至可走 (地面<1020 且非坑/非伤害线); wz = 本格地面上方 176px;
					// 不改 +428 动作、不清速度 (旧实现强制 FALL + 清零系近似)
					var rp = battle != null ? battle.pitRespawnCell() : { x: 160, y: 100, ground: 0 };
					wx = rp.x * 100;
					wy = rp.y * 100;
					wz = -rp.ground * 100 - 17600;
					koDone = false;
					if( fell != null ) fell(this);
				} else {
					// 对战模式 (sub_4259A4 L24758-24765): 直切 Action 80 (消滅态 DEAD_GONE) 即死出局
					dead = true;
					hp = 0;
					setState(Aids.DEAD_GONE);
					kd.res.SoundBank.playSe("Down02");
					if( battle != null ) battle.notifyKo(this);
					if( fell != null ) fell(this);
				}
			}
			velZ = usedVz + gravity;
			return;
		}
		var groundZ = g2 * 100;
		var crossedDown = usedVz >= 0 && -wz <= groundZ;
		if( g2 != kd.stage.StageMap.WALL && crossedDown ) {
			// 倒地/失控落入伤害地面 (sub_4126CE 17346-17374: +392 && type≥2 → 立即再结算, 抢在反弹/落地分派前)
			var df = st.damageFloorAt(xPx, yPx);
			if( df != null && df.damageType >= 2 && applyDamageFloor(df) ) return;

			// 已在地面之下且在下落: 先走反弹类首触 (17377-17535), 未反弹才吸地。
			// 单侧判定 (C sub_4126CE: 空中+下落+触地即落, 无跨线前置): 水平漂过抬升地形/边界高格时
			// 若仍用 prev 跨线模型, 低于该列地面后将永不满足 → 永坠。
			if( tryLandBounce(groundZ) ) return;
			wz = -g2 * 100;
			velZ = 0;
			gravity = 0;
			airborne = false;
			groundRefPx = g2;
			updateDrawOmit(st, xPx, yPx, g2);
			// 落水音+水花 (18014-18032: 空中下落 + tile 11 → SplashDown + type20 碎片, 世界锚定无属主)
			var wcell = st.cellOf(xPx, yPx);
			if( wcell != null && wcell.terrainType == 11 ) {
				kd.res.SoundBank.playSe("SplashDown");
				if( battle != null )
					battle.pushFx({ owner: null, type: 20, age: -1, x: xPx, y: Std.int(st.anchorY() + yPx - g2), param: 0 });
			}
			landDispatch();
			return;
		}
		updateDrawOmit(st, xPx, yPx, g2);
		velZ = usedVz + gravity;
	}

	inline function updateDrawOmit(st:kd.stage.StageMap, xPx:Int, yPx:Int, g2:Int) {
		// C sub_4126CE L18005-18015: +208 按格 drawOmit−高度差每 tick 更新, 无 READY 豁免 —
		// READY 泡水同样浸 8px (腿部截断)
		if( st != null ) {
			var cell = st.cellOf(xPx, yPx);
			if( cell != null && (cell.terrainType == 11 || cell.terrainType == 12 || cell.drawOmit > 0) ) {
				var gz = (g2 != kd.stage.StageMap.WALL && g2 != kd.stage.StageMap.PIT) ? g2 : groundRefPx;
				var heightAbove = Std.int((-wz - gz * 100) / 100);
				if( heightAbove < 0 ) heightAbove = 0;
				var baseOmit = cell.drawOmit > 0 ? cell.drawOmit : 8;
				var omit = baseOmit - heightAbove;
				drawOmit = omit > 0 ? omit : 0;
			} else {
				drawOmit = 0;
			}
		} else {
			drawOmit = 0;
		}
	}

	/**
	 * 反弹类首触 (sub_4126CE 17377-17535): 保持空中并反弹, 返回 true = 本次触地已处理。
	 * C 弹跳统一先把 wz 重置回地面上方 1 单位 (wz=−v100−1) 再写反弹速度 — 否则从地面之下起跳
	 * 遇抬升地形会整段留在地面之下。37 (+169/112/114/88/119) 首触 vz=-400, vx/=2。
	 */
	public function tryLandBounce(groundZ:Int):Bool {
		switch( actionId ) {
			case Aids.LAUNCH_HEAVY: // 37 重受击三段: 落地 ++436; ==1 首弹 vz=-400/vx/=2; ==2 → 44/45 (17377-17434)
				stateArg0++;
				if( stateArg0 >= 2 ) return false;
				wz = -groundZ - 1;
				velZ = -400;
				velX = Std.int(velX / 2);
				gravity = 30; // +360=30 (17387)
				kd.res.SoundBank.playSe("Down01"); // 触地倒地音 (17384)
				return true;
				case Aids.CONVULSE, Aids.CONVULSE2: // 89/135 痉挛: 地面态不弹跳 (27990-28043), 兜底走 42 分派
					return false;
			case 90, 110:
				kd.res.SoundBank.playSe(stateArg0 >= 1 ? "Down01" : (actionId == 110 ? "Hit02" : "Down01")); // 110: 首弹 Hit02, 再触 Down01 (17700/17715)
				if( stateArg0 >= 1 ) return false;
				stateArg0 = 1;
				wz = -groundZ - 1;
				// 90 背向弹开 (17678-17686: 150×((+424==0)−(+424)));
				// 110 首落先复制攻方当前朝向 (+424=sub_425D70(+304), 17709) 再按新朝向前向弹开+唯一扣血点 (17703-17715)
				if( actionId == 110 ) {
					invuln = 0; // +180/+177 清 (17706-17708)
					if( heldBy != null ) facing = heldBy.facing > 0 ? 1 : -1;
					velX = facing > 0 ? 150 : -150;
					gravity = 30; // +360=30 (17713)
					scriptDamage(throwDmg, heldBy, null); // +242 直扣不经防御 (sub_41261C); SE 已播 Hit02
				} else {
					velX = facing > 0 ? -150 : 150;
				}
				velZ = -300;
				return true;
			case Aids.BODY_PROJECTILE, Aids.VICTIM_HUG, Aids.MATE_FLY, Aids.COUNTER_VICTIM:
				// 169/119/88/112 共享首触族 (17377-17417): SE+436++; 首触 vz=-400 反弹 + sub_41261C(+242,+316) 自伤
				if( actionId == Aids.VICTIM_HUG && stateArg0 == 5 ) return false; // 119 失败支不弹 → default 13
				// 未撞过人 (+436:0→1) → Hit03 + sub_41261C(+242,+316) 自伤弹字; 反弹 vz=-400、vx 再半、g30。
				// 已撞过人 (+436==1, 触地 ++→2) → 不反弹, landDispatch 44/45 (17418-17433)
				if( stateArg0 != 0 ) return false;
				stateArg0 = 1;
				velX = Std.int(velX / 2);
				// +424=(+372<0) (17391): 弹起后翻面与飞行方向相反 (前空翻) — 二触 44/45 判定读
				// +372 (方向未变), 翻面后才落 44 仰卧; 取同号会误落 45 趴卧 (2026-09 勘误,
				// "火球投落地弹起仰天 44、落地变趴卧 45"根因); 112 不在翻面支 (17398-17402 仅 vx 半)
				if( actionId != Aids.COUNTER_VICTIM ) {
					velY = Std.int(velY / 2); // 169/88/119 另 vy/=2 (17390); 112 不
					if( velX != 0 ) facing = velX < 0 ? 1 : -1;
				}
				velX = Std.int(velX / 2);
				velZ = -400;
				gravity = 30;
				wz = -groundZ - 1;
				kd.res.SoundBank.playSe("Down01"); // 每次触地 (17384)
				if( throwDmg > 0 ) { scriptDamage(throwDmg, throwFrom, "Hit03"); throwDmg = 0; } // 17394-17395
				return true;
			case 136, 137: // 被投砸地首触 (17511-17530): 撞击扣 +242, 弹起 vz=-300 vx/2; 次触 → 44/45 (landDispatch)
				if( stateArg0 != 0 ) return false;
				stateArg0 = 1;
				wz = -groundZ - 1;
				velX = Std.int(velX / 2);
				velZ = -300;
				if( throwDmg > 0 ) { scriptDamage(throwDmg, throwFrom); throwDmg = 0; }
				kd.res.SoundBank.playSe("Down01");
				return true;
			case 138: // 投上抛首触 (17490-17510): 撞击扣 +240/+242 (sub_4261B0), 弹起 vz=-340 vx/2; 次触 → 46
				if( stateArg0 != 0 ) return false;
				stateArg0 = 1;
				wz = -groundZ - 1;
				velX = Std.int(velX / 2);
				velZ = -340;
				if( throwDmg > 0 ) { scriptDamage(throwDmg, throwFrom); throwDmg = 0; }
				kd.res.SoundBank.playSe("Down01");
				return true;
			case Aids.JUMP_GUILLOTINE, Aids.JUMP_ELBOW:
				if( stateArg0 != 0 ) return false;
				stateArg0 = 1;
				wz = -groundZ - 1;
				velZ = -250;
				kd.res.SoundBank.playSe("Down03"); // 首次触地弹跳 (17587)
				return true;
			case Aids.HELD_AIR: // 59 TY2 摔出首触弹起 (17630-17640): +348=-200, +372=±100, +360=20; 二触 → 44/45
				if( stateArg2 == 2 && stateArg0 == 0 ) {
					stateArg0 = 1;
					wz = -groundZ - 1;
					velZ = -200;
					velX = (velX >= 0 ? 1 : -1) * 100;
					gravity = 20;
					kd.res.SoundBank.playSe("Down01");
					return true;
				}
				return false;
			case Aids.GRAB_MOUNT: // 57 TY2 首落小跳携行 (17623-17629): +436=1, +348=-170; 二次落地由 landDispatch 摔出
				if( type == 2 && bossType != 1 && stateArg0 == 0 ) {
					stateArg0 = 1;
					wz = -groundZ - 1;
					velZ = -170;
					kd.res.SoundBank.playSe("Down01");
					return true;
				}
				return false;
			default:
				return false;
		}
	}

	/**
	 * 落地状态分派 (sub_4126CE 17436-17848 大 switch; 写 pending, 下一 tick 提交 — 与原版同拍)。
	 * 击飞类 → 44/45: C 同式 (!+424||vx≥0)&&(+424||vx≤0) → 45 俯卧, 否则 44 仰卧 (17418-17433 三处同式)。
	 */
	public function landDispatch() {
		// 死亡不特判: 落地走正常 44/45 方向规则, 死亡前置 (tickState) 转 78/79
		airJumpCt = 0; // +238 着地清 0 (sub_4097FE 着地公共支 L10395 else)
		if( battle != null ) battle.onLand(this);
		if( battle != null && battle.victoryPending ) {
			velX = velY = velZ = 0;
			decX = decY = 0;
			airborne = false;
			gravity = 0;
			dashFlag = false;
			if( input != null ) input.consumeDash();
			setState(Aids.IDLE);
			return;
		}
		var faceRight = facing > 0; // +424: 0=左 1=右
		// 45 俯卧判据 (17418-17433 与 15420-15437 同式): (!+424||vx≥0)&&(+424||vx≤0) — 与朝向同向倒→45, 逆向→44; F18(44)=仰面/F27(45)=趴卧 (2026-09 像素勘误)
		var supine = (faceRight && velX >= 0) || (!faceRight && velX <= 0);
		switch( actionId ) {
			case Aids.JUMP_GUILLOTINE:
				velX = velY = velZ = 0;
				decX = decY = 0;
				airborne = false;
				// +436 不清: C 分派只读不写 (17743-17749); 若清 0, 渲染侧二次 resolveFrame 会在
				// pending 窗口 (旧 AID+新 arg) 闪一帧攻击姿势 54/67 — 下次入 151/152 由入口清 (2886)
				setState(Aids.IDLE);
			case Aids.JUMP_ELBOW:
				velX = velY = velZ = 0;
				decX = decY = 0;
				airborne = false;
				setState(Aids.HIT2);
			case Aids.HIGH_SPIN_KICK, Aids.TORNADO_ATTACK, Aids.BAKURETSU_KICK, Aids.SPIN_ATTACK,
				Aids.BAKUMA_KICK, Aids.TENSATSU_PUNCH, Aids.BOMB_PUNCH, Aids.DOUBLE_CHOP,
				Aids.BRAIN_CHOP, Aids.RUN_KICK, Aids.RYUBI_KICK,
				Aids.AIR_VOLLEY, Aids.BOSS_SUPER_B, Aids.BOSS_SUPER_C, Aids.BOSS_SUPER_D,
				Aids.CANNON_FLIGHT, Aids.CANNON_FLIGHT2:
				velX = 0;
				velY = 0;
				decX = 0;
				decY = 0;
				velZ = 0;
				gravity = 0;
				airborne = false;
				stateArg0 = 0;
				frameOverride = -1;
				dashFlag = false;
				if( input != null ) input.consumeDash();
				setState(Aids.HIT2);
			case Aids.AIR_KICK, Aids.AIR_PUNCH, Aids.AIR_KICK_DASH, Aids.AIR_PUNCH_DASH:
				// C default L17818-17827: SA=13, 清 ax/ay/vz/az, 保留 +340/+372。不走 conMask 贴地保持
				// (那条是被拖挂落地; 127..130 攻方无约束, 残留 conMask 会永卡无计时飞踢)。
				decX = 0;
				decY = 0;
				velZ = 0;
				gravity = 0;
				airborne = false;
				stateArg0 = 0;
				frameOverride = -1;
				setState(Aids.HIT2);
			case Aids.VICTIM_KUBIKARI_AIR:
				kd.res.SoundBank.playSe("Down01");
				setState(Aids.VICTIM_KUBIKARI_LAND);
			case Aids.LAUNCH_HEAVY, Aids.LAUNCH_L, Aids.LAUNCH, Aids.LAUNCH_RECOVER, Aids.SPIN_DOWN, Aids.S38,
				Aids.BLOWBACK_START, Aids.FALL, Aids.BLOWBACK, Aids.ROLL1, Aids.ROLL2, Aids.ROLL3,
				Aids.ROLL4, Aids.ROLL5, Aids.ROLL6, Aids.S41, Aids.S33,
				Aids.VICTIM_SHOULDER, Aids.REBOUND_UP: // 117/76 (17454-17468, case 0x4C 同块): Down01, 无弹, 44/45
				kd.res.SoundBank.playSe("Down01"); // 触地即倒 (17455 区)
				setState(supine ? Aids.HELD_SIDE : Aids.HELD_FRONT);
			case Aids.LAUNCH_ARC, Aids.S39, Aids.S30: // 36/39/30: 落地 → 42 倒地翻滚 (17480-17489, SE=Down01)
				kd.res.SoundBank.playSe("Down01");
				setState(Aids.ROLL_SLAM);
			case Aids.S40: // 40 腹击吹飞: +436≥1 → 46 起身中 (17469-17479)
				setState(stateArg0 >= 1 ? Aids.HELD_BEHIND : Aids.HELD_FRONT);
			case 136:
				kd.res.SoundBank.playSe("Down01");
				setState(Aids.HELD_FRONT); // 136/137 第二触: 固定 44/45 (17511-17535)
			case 137:
				kd.res.SoundBank.playSe("Down01");
				setState(Aids.HELD_SIDE); // 137 → 45 (17511-17535 组)
			case 138:
				setState(Aids.HELD_BEHIND); // 138 次触 → 46 (17490-17510: 次触 46 起身中)
			case Aids.BODY_PROJECTILE, Aids.VICTIM_HUG, Aids.MATE_FLY, Aids.COUNTER_VICTIM:
				// 169/119/88/112 二触 (+436==2, 17418-17433) → 44/45
				if( actionId == Aids.VICTIM_HUG && stateArg0 == 5 ) {
					decX = decY = 0; velZ = 0; gravity = 0; airborne = false;
					setState(Aids.HIT2); // 119 失败支不在弹跳族 → default 13
				} else {
					kd.res.SoundBank.playSe("Down01");
					setState(supine ? Aids.HELD_SIDE : Aids.HELD_FRONT);
				}
			case Aids.THROW_SCREW: // 'Z' 二落 (17663-17687): 首落在 tryLandBounce 背向弹开, 二落 → 12 + 释放
				dropHeld();
				setState(Aids.HIT1);
			case Aids.VICTIM_SCREW: // 'n' 二落 (17688-17716): 首落在 tryLandBounce 扣血弹开, 二落 → 44
				kd.res.SoundBank.playSe("Down01");
				heldBy = null; // +304=0, +436=0, tick=0
				conMask = 0;
				setState(Aids.HELD_FRONT);
			case Aids.THROW_SPIKE, Aids.VICTIM_SPIKE:
				setState(Aids.HIT2); // 17811-17828 default: SA=13 (93 攻方/111 未释放翻滚 无专案; 169 有专案在上方)
			case Aids.THROW_SPIN, Aids.VICTIM_SPIN: // 0x68/0x76 (17768-17786): 仍持人则贴地保持; 否则 104→13 / 118→44
				velZ = 0; gravity = 0; airborne = false;
				if( holding == null && heldBy == null ) {
					if( actionId == Aids.THROW_SPIN ) setState(Aids.HIT2);
					else { kd.res.SoundBank.playSe("Down01"); setState(Aids.HELD_FRONT); }
				}
			case Aids.VICTIM_WINDMILL, Aids.HUMAN_TORPEDO, Aids.SELF_TORPEDO:
				// 120/178/179 同 C 落地组 (17738-17750): +336=-v100 吸地 + +352/+356/+348/+360=0 +392=0,
				// 留在原态 — 鱼雷落地不清 velX, 贴地滑行 (每 tick +340=±4 驱动在 tickState)
				velZ = 0; gravity = 0; airborne = false;
				decX = decY = 0;
			case Aids.HELD_FRONT, Aids.HELD_SIDE, Aids.HELD_BEHIND, Aids.HELD_SIDE2, Aids.GUARD,
				Aids.GETUP, Aids.GETUP_MOVE, Aids.HOLD_WAIT, Aids.ROLL_SLAM,
				Aids.DEAD_PRONE, Aids.DEAD_SUPINE:
				velZ = 0;
				gravity = 0;
				airborne = false;
				velX = velY = 0;
				decX = decY = 0;
			case Aids.HIT_GUARD: // 61: 贴地 +436=1 (17656-17662) + tick 重置 → 下 tick 打击事件 (14932 强制 tick2)
				airborne = false;
				velZ = 0;
				gravity = 0;
				stateArg0 = 1;
				animTick = 1;
			case Aids.COMBINE_ATTACK: // 85: 落地不退出, +436=1 → 启用 z 追踪 (17787-17792)
				stateArg0 = 1;
			case Aids.COMBINE_FLY: // 84: 落地不退出 (17736-17753: 速度已由调用方清零, 保持态 z 追踪可再升空)
			case Aids.GRAB_MOUNT: // 57: TY2 落地 → 12 + 摔出受害 (17719-17731 组); 其余贴地保持到各自 tick 退出
				if( type == 2 && bossType != 1 ) {
					releaseSlam();
					setState(Aids.HIT1);
				} else if( type == 1 && stateArg0 == 0 ) {
					// C L17606-17614: +428==57 && +195==1 落地 → SE + +436=1 (开启 20..31 F14 闪光窗);
					// wz/vz/az/滞空已由通用落地钳制 (+336=−v100/+348=0/+360=0/+392=0)
					stateArg0 = 1;
					kd.res.SoundBank.playSe("Down01");
				}
			case Aids.THROW_HOLDON: // 58 TY2 落地 → 12 + 全额摔伤释放 (14786-14802 攻 +436 事件)
				if( type == 2 ) {
					releaseSlam();
					setState(Aids.HIT1);
				}
			case Aids.HELD_AIR: // 59 释放后落地: TY0 弹开 → 46 (17591-17604 未约束支); TY2 摔出二触 → 44/45
				if( stateArg2 == 1 ) setState(Aids.HELD_BEHIND);
				else if( stateArg2 == 2 ) setState(supine ? Aids.HELD_SIDE : Aids.HELD_FRONT);
			case Aids.GRAB2: // 51 → 12 (17719-17731 组)
				setState(Aids.HIT1);
			case Aids.MOUNT_JUMP: // 139 跳踩落地 (17537-17563): +304 目标仍 44..47 → 回 69 重骑; 否则 12 + 清 +304
				if( mountTarget != null && mountTarget.actionId >= Aids.HELD_FRONT && mountTarget.actionId <= Aids.HELD_SIDE2 ) {
					setState(Aids.STOMP_STAND); // mountTarget 保留, 69 态 tick 恢复吸附 (体被踩成 46/47 也算)
				} else {
					mountTarget = null;
					setState(Aids.HIT1);
				}
			case Aids.POUND_KICK, Aids.POUND_PUNCH: // 132/133 落地 → 12 (default L17719-17731, 无专案)
				setState(Aids.HIT1);
			case Aids.RUN_ROLL_CRASH: // 187 落地走 C default (17814-17829): +432=13,
				//   清 +352/+356/+348/+360 — 保留 +372/+344 滚速滑入收招 (旧 default 支连 vx 一并清)
				decX = 0;
				decY = 0;
				velZ = 0;
				gravity = 0;
				airborne = false;
				setState(Aids.HIT2);
			case Aids.HELD_GROUND:
				// C L17615-17622: +304!=0 && +324==1 && +428==60 → +432=44 + +304=0 (wz 已由通用钳制贴到自身地面 −v100)
				if( stateArg1 == 1 ) heldBy = null;
				setState(Aids.HELD_FRONT);
			default:
				if( dead || hp <= 0 ) {
					velX = velY = velZ = 0;
					decX = decY = 0;
					airborne = false;
					gravity = 0;
					setState(supine ? Aids.DEAD_SUPINE : Aids.DEAD_PRONE);
					return;
				}
				// 默认 (含 7/8 跳跃落地): C L17811-17828 只清 ax/ay/vz/az, 保留 +372/+340 给摩擦滑。
				// sub_426170 (+602|+604|+606) 成功则贴地保持当前 AID, 不进 13。
				decX = 0;
				decY = 0;
				velZ = 0;
				gravity = 0;
				airborne = false;
				stateArg0 = 0;
				frameOverride = -1;
				// 残留 conMask (57/58 受害 dragTo 写入, 受害先释放时无人清) 不得再卡落地:
				// 约束仅在 heldBy!=null 时有消费者 (syncHeld), 脱持后即死字段 → 清掉照走 HIT2
				if( conMask != 0 ) {
					if( heldBy != null ) return;
					conMask = 0;
				}
				setState(Aids.HIT2);
		}
	}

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
	function throwSkillReplace():Null<{atk:Int, vic:Int}> {
		if( hasSkill(0x10) ) return {atk: Aids.THROW_SCREW, vic: Aids.VICTIM_SCREW};
		if( hasSkill(0x1B) ) return {atk: Aids.THROW_SPIKE, vic: Aids.VICTIM_SPIKE};
		if( hasSkill(0x2D) ) return {atk: Aids.THROW_TRIPLE, vic: Aids.VICTIM_TRIPLE};
		if( hasSkill(0x37) ) return {atk: Aids.THROW_SHOULDER, vic: Aids.VICTIM_SHOULDER};
		if( hasSkill(0x38) ) return {atk: Aids.THROW_SPIN, vic: Aids.VICTIM_SPIN};
		if( hasSkill(0x39) ) return {atk: Aids.THROW_HUG, vic: Aids.VICTIM_HUG};
		if( hasSkill(0x3A) ) return {atk: Aids.THROW_WINDMILL, vic: Aids.VICTIM_WINDMILL};
		if( hasSkill(0x3B) ) return {atk: Aids.THROW_PIN, vic: Aids.VICTIM_PIN};
		if( hasSkill(0x47) ) return {atk: Aids.THROW_OVERHEAD, vic: Aids.VICTIM_OVERHEAD};
		return null;
	}

	/** v12 落地/覆盖取消 (L11389-11404): (AID==13 && tick≥2) || +608>0 */
	function canSpecialCancel():Bool {
		return (actionId == Aids.HIT2 && animTick >= 2) || overlayFrame > 0;
	}

	/** TY% 基数。TY4 无 case → 0 → 后续钳 1 (33232-33259)。usePunch=true 走拳 getter。 */
	function throwPct(usePunch:Bool, p0:Int, p1:Int, p2:Int, p3:Int):Int {
		var stat = usePunch ? punchVal() : thwVal();
		var pct = switch( type ) { case 1: p1; case 2: p2; case 3: p3; case 0: p0; default: 0; };
		return Std.int(stat * pct / 100);
	}

	/** +258: 1→×12/10; 2→ style0=×80/100 (103) / style1=÷2 (104) / else ×75/100 (105-107)。 */
	function grabMod258(base:Int, style:Int):Int {
		var d = base;
		if( grab258 == 1 ) d = Std.int(d * 12 / 10);
		else if( grab258 == 2 ) d = switch( style ) {
			case 0: Std.int(d * 80 / 100);
			case 1: Std.int(d / 2);
			default: Std.int(d * 75 / 100);
		};
		return d > 0 ? d : 1;
	}

	inline function fwdVel(sp:Int):Int return facing > 0 ? sp : -sp;
	inline function backVel(sp:Int):Int return facing > 0 ? -sp : sp;

	/** sub_422B5C (23355-23366): 受害瞬移到攻方+偏移 (1/100px)。+424==1 时 ox 取反。 */
	function worldSnap(v:Fighter, ox:Int, oz:Int, faceSame:Bool, frame:Int) {
		var dx = facing > 0 ? -ox : ox;
		v.wx = wx + dx;
		v.wy = wy;
		v.wz = wz + oz;
		v.facing = faceSame ? (facing > 0 ? 1 : -1) : (facing > 0 ? -1 : 1);
		v.frameOverride = frame;
		v.airborne = true;
		v.velX = v.velY = 0;
		v.bufX = v.bufY = 0;
		v.decX = v.decY = 0;
	}

	/** sub_417C83 (18400-18436): 117/120/121/59/60/87 → 76, 否则 air?50:3。 */
	function grabFailDrop() {
		heldBy = null;
		conMask = 0;
		velX = velY = velZ = 0;
		decX = decY = 0;
		bufX = bufY = 0;
		gravity = 0;
		switch( actionId ) {
			case Aids.HELD_AIR, Aids.HELD_GROUND, Aids.VICTIM_SHOULDER, Aids.VICTIM_WINDMILL, Aids.VICTIM_PIN, 87:
				setState(76);
			default:
				setState(airborne ? Aids.GRAB1 : Aids.IDLE);
		}
	}

	function tryMorph():Bool {
		if( input == null || !airborne ) return false;
		if( !input.down ) return false;
		var both = (input.pressedA && (input.bDown || input.pressedB)) || (input.pressedB && (input.aDown || input.pressedA));
		if( !both ) return false;
		if( !hasSkill(0x26) && !morphOn ) return false;
		setState(Aids.MORPH);
		return true;
	}

	/** 合体气场时窗 (sub_43F0C8): 特效槽相位 ∈[130,270] 为命中窗口。槽在领队/搬运者侧 */
	public function combineWindowOpen():Bool {
		var leader = isCombineLeader ? this : partnerTarget;
		var ph = leader != null ? leader.combineAura : -1;
		return ph >= 130 && ph <= 270;
	}

	/** 86 同伴投第二目标索敌 (sub_464AC9 L35232/35356): 最近敌人, 排除被持受害 */
	function findMateTarget():Null<Fighter> {
		if( battle == null ) return null;
		var best:Fighter = null;
		var bd = 1e9;
		for( t in battle.fighters ) {
			if( t == this || t == holding || t.gone() || t.dead || t.hp <= 0 ) continue;
			if( t.team == team ) continue;
			var dx = t.wx - wx, dy = t.wy - wy;
			var d = dx * dx + dy * dy;
			if( d < bd ) { bd = d; best = t; }
		}
		return best;
	}

	/** 82 按 A 但气场时窗外: 落到普通投技配对 (C L11223-11227: 按下者+432=57/+258=0, 先解散伙伴
	 *  再 sub_41B6F5 同 tick 覆盖受害 59 — 专用投技能照常替换攻/受害态, 与 grab() 同链) */
	function mountCombinePartner() {
		var p = partnerTarget;
		if( p == null ) return;
		partnerTarget = null;
		isCombineLeader = false;
		combineAura = -1;
		p.partnerTarget = null;
		p.isCombineLeader = false;
		p.combineAura = -1;
		grab258 = 0; // +258=0 (L11224)
		var atkAid = Aids.GRAB_MOUNT;
		var vicAid = Aids.HELD_AIR;
		if( bossType == 2 || bossType == 3 ) { atkAid = Aids.KUBIKARI_THROW; vicAid = Aids.VICTIM_KUBIKARI_AIR; }
		var rep = throwSkillReplace();
		if( rep != null ) { atkAid = rep.atk; vicAid = rep.vic; }
		setState(atkAid);
		p.setState(vicAid);
		p.stateArg1 = type; // +324 攻方流派 → 受害侧帧/伤害变体 (与 grab() 同)
		p.stateArg0 = 0;
		p.stateArg2 = 0;
		p.conMask = 0;
		p.frameOverride = -1;
		p.heldBy = this;
		holding = p;
	}

	/** 85 出口链 (sub_426990 L28597-28607): +348=0、+176=0、+177=0、+304=0、+392?51:12。
	 *  伙伴侧经其自身 tick 的 partnerOk 门链式退出 (+304 断开→同走此路径) */
	function combineExit85() {
		invuln = 0;
		combineHidden = false;
		frameOverride = -1;
		velZ = 0;
		if( combineTarget != null ) combineTarget.combineTargetMark = false; // 标记冷却归还, 防永久排除
		partnerTarget = null;
		combineTarget = null;
		isCombineLeader = false;
		stateArg0 = 0;
		setState(airborne ? Aids.GRAB2 : Aids.HIT1);
	}

	public function grab() {
		if( holdWeapon ) { punchAttack(); return; } // C 10778: +480==0 空手才可抓, 持械落普通拳树
		var target = battle.findGrabTarget(this);
		if( target == null ) {
			punchAttack();
			return;
		}
		kd.res.SoundBank.playSe("Tsukami");
		grab258 = 2; // +258=2 (11054)
		// C 先按朝向写 57/58, 再 sub_41B6F5: 美铃 50% 86否则 57 (从不留 58);
		// 体格 2/3 且 57/58 → 99/113; 然后技能块覆盖。
		var atkAid = (target.facing == facing) ? Aids.THROW_HOLDON : Aids.GRAB_MOUNT;
		var vicAid = (atkAid == Aids.THROW_HOLDON) ? Aids.HELD_GROUND : Aids.HELD_AIR;
		if( bossType == 1 ) {
			// C sub_41B6F5 L19969: 美铃 rand%2 → 86 同伴投链 (受害 87), 否则 57 (美铃不走背后 58)
			atkAid = Rnd.n(2) == 0 ? Aids.MATE_THROW : Aids.GRAB_MOUNT;
			vicAid = atkAid == Aids.MATE_THROW ? Aids.MATE_HELD : Aids.HELD_AIR;
		} else if( bossType == 2 || bossType == 3 ) {
			atkAid = Aids.KUBIKARI_THROW;
			vicAid = Aids.VICTIM_KUBIKARI_AIR;
		}
		var rep = throwSkillReplace();
		if( rep != null ) { atkAid = rep.atk; vicAid = rep.vic; }
		setState(atkAid);
		target.setState(vicAid);
		target.stateArg1 = type; // +324 攻方流派 → 受害侧帧/伤害变体 (14150 区 tick1 读)
		target.stateArg0 = 0;
		target.stateArg2 = 0;
		target.conMask = 0;
		target.frameOverride = -1;
		if( atkAid == Aids.KUBIKARI_THROW ) {
			target.airborne = true;
			target.velX = facing * 350;
			target.velZ = -300;
			target.gravity = 30;
			target.throwFrom = this;
			target.throwDmg = compressThrow(Std.int((punchVal() + thwVal()) * 3 / 2) + 20);
		} else {
			target.heldBy = this;
			holding = target;
		}
	}

	/**
	 * 持人态 (52/53/56) 按 A 出 57/58 时的受害配对转换 (54→59 / 55→60)。
	 * 与初始抓捕同链: 受害 +432=59/60 pending 次帧提交, 字段同 sub_41B990 (L19988-20006):
	 * +324 流派快照、清 +474/+475 冻结、清 +340/+344/+352 — 缺此则受害者滞留 54/55,
	 * 不进被持动画也无拖挂跟随 (2026-09 勘误: 抱みつき→投技受害不配合)。
	 */
	function holdTransition(victimAid:Int) {
		var v = holding;
		if( v == null || v.heldBy != this ) return;
		v.setState(victimAid);
		v.stateArg0 = 0;
		v.stateArg1 = type; // +324 攻方流派 → 受害侧帧/伤害变体
		v.stateArg2 = 0;
		v.conMask = 0;
		v.frameOverride = -1;
		v.hitStop = 0;
		v.hitSlide = false;
		v.velX = 0;
		v.velY = 0;
		v.decX = 0;
	}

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

	/**
	 * 57/58 TY2 落地: 携行受害全额摔伤后释放 (17839-17845 攻58TY2 落地事件 / 17719-17731 57TY2 二次落地)。
	 * 60 (58 配对): 吸附落地走落地分派 → 44 (14793-14801); 59 (57 配对): 弹起 vz=-200 → 二触 44/45 (17630-17640)。
	 */
	function releaseSlam() {
		var v = holding;
		dropHeld();
		if( v == null ) return;
		v.scriptDamage(v.throwDmg, this, "Hit03"); // 全额 = 57/58 tick1 预写 +242 (17839-17845/17719-17731)
		if( v.dead ) return;
		v.stateArg2 = 1; // 释放标记: 60 阻止空转 IDLE (落地分派 → 44); 59 TY2 下覆写为 2 走弹起链
		v.airborne = true;
		if( v.actionId == Aids.HELD_AIR ) {
			v.stateArg2 = 2;
			v.stateArg0 = 0; // tryLandBounce 首触计数
			v.velZ = -200;
			v.velX = (facing > 0 ? 1 : -1) * 100;
			v.gravity = 20;
		} else {
			v.gravity = 30;
		}
	}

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

	/** 被举同步 (sub_417780 18243-18250): 坐标=搬运者位 (头顶 24px), 速度全清, +388 随搬运者, 跳过地形 */
	function syncCarried(st:kd.stage.StageMap) {
		var h = carriedBy;
		wx = h.wx;
		wy = h.wy;
		wz = h.wz - 2400;
		velX = velY = velZ = decX = decY = 0;
		gravity = 0;
		airborne = false;
		dispX = h.dispX; // C +388=搬运者+388 (18243): 镜头贡献随搬运者
		// +208 按头顶新位重算 — 旧码跳地形连 drawOmit 都不更新, 入水残留的截腿
		// 会被举到空中还截着 (卧倒被举起悬空露断面); 高 24px 自然算回 0
		if( st != null ) {
			var cx = Std.int(wx / 100), cy = Std.int(wy / 100);
			var g2 = st.groundPx(cx, cy);
			updateDrawOmit(st, cx, cy, g2);
		} else drawOmit = 0;
	}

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

	/** 特技 0x30 あんますぺしゃる入口 (L11810-11815 / sub_41B6F5 L19920-19923): 攻 102 受害 116,
	 *  +436=(原 AID≠44)。不走 attack() 以免 Karaburi。 */
	function startFaceGrab(t:Fighter) {
		var fromProne = t.actionId == Aids.HELD_FRONT; // 44
		setState(Aids.FACE_GRAB);
		t.setState(Aids.VICTIM_FACE_GRAB);
		t.stateArg0 = fromProne ? 0 : 1; // L20003-20004
		t.heldBy = this;
		holding = t;
		specialOverlay = false;
		t.specialOverlay = false;
	}

	/** 举起入口 (11359-11367/11806-11810): +432=64 + 记录目标; 挂接延迟到 64 tick>8 (sub_41714D) */
	function startLift(t:Fighter) {
		liftTarget = t;
		attack(Aids.LIFT_BODY);
	}

	/**
	 * 举人投出。A 键 (sub_41745B 18131-18172): 44→136 / 45→137 向下砸 ±500/+400 g30;
	 * B 键 (sub_417173 18104-18130): 44/45→138 向上抛 ±250/-340 g25；持特技 0x24 → 178 人体鱼雷 ±150/-340 g30。
	 * 投/10 写入受害 +242 (sub_41EF8A 同源), 136/137/138 首触由 tryLandBounce 结算撞击伤害。
	 */
	function releaseThrow(kick:Bool) {
		var v = holdPartner;
		holdPartner = null;
		if( v == null ) return;
		v.carriedBy = null;
		v.heldBy = null;
		v.conMask = 0; // 投出即自由体, 清约束残留
		v.throwDmg = compressThrow(Std.int(thw / 10)); // +242 = 投/10 (18141-18143; 178 支覆写为 投/2)
		var fdir = facing > 0 ? 1 : -1;
		v.airborne = true;
		v.stateArg0 = 0; // 首触计数
		var downed = v.actionId == Aids.HELD_FRONT || v.actionId == Aids.HELD_SIDE
			|| v.actionId == Aids.HELD_BEHIND || v.actionId == Aids.HELD_SIDE2;
		if( v.team == team && !downed ) {
			// 同队站立举起投出 (sub_420FA1 L18095-18100): 气场时窗内 → 84 追踪飞踢; 窗外 → 落普通人体抛
			if( combineWindowOpen() ) {
				v.partnerTarget = this;
				v.setState(Aids.COMBINE_FLY); // 走 commit 管线: animTick=1 + onEnterState 入场重写 (+348=+400/+360=0/+312 目标)
				// 发射初值 (sub_420FA1): 水平 ±250 / velZ −340 / g25 — 84 入场 tick1 立即全重写 (+348=+400/+360=0)
				v.velX = 250 * fdir;
				v.velY = 0;
				v.velZ = -340;
				v.gravity = 25;
				v.facing = fdir;
				partnerTarget = null;
				combineAura = -1;
				attack(airborne ? (kick ? Aids.THROW_BODY_B_AIR : Aids.THROW_BODY_AIR) : (kick ? Aids.THROW_BODY_B : Aids.THROW_BODY_A));
				return;
			}
			combineAura = -1;
			// 时窗外 (C sub_417173 L18102-18106): +432=50 普通下落态 — 不是人体弹;
			// 初速与 84 发射共用 L18119-18122 支 +372=±250/+348=-340/+360=25
			v.setStateHard(Aids.GRAB1);
			v.velX = 250 * fdir;
			v.velZ = -340;
			v.gravity = 25;
			partnerTarget = null;
			attack(airborne ? (kick ? Aids.THROW_BODY_B_AIR : Aids.THROW_BODY_AIR) : (kick ? Aids.THROW_BODY_B : Aids.THROW_BODY_A));
			return;
		}
		// 敌体释放三支 (sub_417173 L18068-18126 / sub_41745B L18131-18172): 受害 +304=+316=投掷者
		// 且 +453[投掷者槽]=-1 定向封锁 — 弹体永不回打投掷者 (C 138 支靠 +304 留存走扫描跳过,
		// 复刻 heldBy 已清 → 等效 blockHitPair); 84/50 同队支无此保护 (C 不写 +316/+453)。
		v.throwFrom = this;
		if( !kick ) {
			v.setStateHard(v.actionId == Aids.HELD_SIDE ? 137 : 136); // 44→136 / 45→137
			v.projAtk = v.throwDmg;  // +240=+242 (18144-18148)
			v.velX = 500 * fdir;     // +372=±500 (18149-18152)
			v.velZ = 400;            // +348=+400 向下砸
			v.gravity = 30;
			if( battle != null ) battle.blockHitPair(v, this); // +453[a2]=-1 (18138)
		} else {
			if( hasSkill(0x24) ) {
				v.setStateHard(Aids.HUMAN_TORPEDO);
				v.throwDmg = compressThrow(Std.int(thw / 2)); // +242=投掷者 投/2 (18077)
				v.projAtk = Std.int((thw + v.defVal()) / 2);  // +240=(投+受害防)/2 (18078-18081)
				v.facing = fdir;     // +424=投掷者朝向 (18074)
				v.velX = 150 * fdir; // +372=±150
				v.velZ = -340;       // +348=-340
				v.gravity = 30;      // +360=30
				if( battle != null ) {
					battle.clearHitMarks(v);        // memset +453/+461 (18082-18083)
					battle.blockHitPair(v, this);   // +453[a2]=-1 (18084)
				}
			} else {
				v.setStateHard(138);
				v.projAtk = v.throwDmg;  // +240=+242 (18094-18095)
				v.velX = 250 * fdir;
				v.velZ = -340;       // 向上抛
				v.gravity = 25;
				if( battle != null ) battle.blockHitPair(v, this); // C +304 留存扫描跳过等效
			}
		}
		attack(airborne ? (kick ? Aids.THROW_BODY_B_AIR : Aids.THROW_BODY_AIR) : (kick ? Aids.THROW_BODY_B : Aids.THROW_BODY_A));
	}

	/**
	 * 关卡 AttackBox 命中 (sub_448929 L40480 → sub_407756, a4=1 → PutDamage)。
	 * 与 hurtFull 的差别: reactTo forceState（倒地不被压回 46/47）；AID 17..25/38 不播 Hit01/02
	 * （火柱 hitType15→AID20 无命中音，Fire.wav 由脚本 opcode 16 播）。
	 */
	public function hurtFromStage(dmg:Int, type:Int, dir:Int) {
		if( gone() ) return;
		hitThisTick = true;
		if( armorHits > 0 || armorDamage > 0 ) {
			armorHits--;
			armorDamage -= dmg;
			if( armorHits <= 0 || armorDamage <= 0 ) {
				armorHits = 0;
				armorDamage = 0;
			}
			if( dmg > 0 ) {
				hp -= dmg;
				recordDamage(dmg);
				if( hp <= 0 ) { hp = 0; ko(); }
				if( battle != null ) battle.onHurt(this);
			}
			hitStop = 7;
			hitSlide = true;
			return;
		}
		if( holding != null && holding.heldBy == this ) {
			var v = holding;
			v.heldBy = null;
			v.conMask = 0; // 受击脱持: 清受害侧 dragTo 约束残留
			holding = null;
			v.setStateHard(Aids.HOLD_WAIT);
		}
		if( heldBy != null && heldBy.holding == this ) {
			var h = heldBy;
			h.holding = null;
			heldBy = null;
			conMask = 0; // 自身被持受击脱链: 清自身约束残留
			h.setStateHard(Aids.IDLE_WINK);
		}
		if( holdPartner != null ) {
			var c = holdPartner;
			holdPartner = null;
			c.carriedBy = null;
			c.getupTimer = 0;
			c.getupArmed = 1;
			c.airborne = true;
			c.velZ = 0;
			c.gravity = 30;
			c.setStateHard(Aids.GRAB1);
		}
		var lethal = false;
		if( dmg > 0 ) {
			addKi(Std.int(dmg / 5) + 1);
			hp -= dmg;
			recordDamage(dmg); // 地形伤害无攻击方 (C a3=0 → 仅受害方 -d)
			comboMeter += dmg >= 3 ? dmg : 3;
			if( comboTimer == 0 ) comboTimer = 180;
			var raTmp = reactionStateOf(type);
			if( raTmp >= Aids.S33 && raTmp <= Aids.S40 && dmg > maxHitDamage ) maxHitDamage = dmg;
			lethal = hp <= 0;
			if( lethal ) hp = 0;
		}
		getupTimer = 0;
		getupArmed = 1;
		frameOverride = -1;
		if( holdWeapon && battle != null ) battle.dropWeapon(this);
		var ra = reactionStateOf(type);
		var skipSe = (ra >= Aids.SPIN_DOWN && ra <= Aids.ROLL6) || ra == Aids.S38;
		if( !skipSe ) kd.res.SoundBank.playSe(type == 1 ? "Hit02" : "Hit01");
		reactTo(ra, type, dir, true);
		airborne = true;
		if( lethal ) ko();
		if( dmg > 0 && battle != null ) battle.onHurt(this);
	}

	public function scriptDamage(dmg:Int, from:Fighter, ?se:String) {
		addKi(Std.int(dmg / 5) + 1);
		if( from != null && from != this ) from.addKi(Std.int(dmg / 5) + 1);
		hp -= dmg;
		recordDamage(dmg, from);
		if( dmg > maxHitDamage ) maxHitDamage = dmg;
		getupArmed = 1; // 受击时确保武装倒地装填器 (sub_409273 12766-12782)
		if( se != null ) kd.res.SoundBank.playSe(se);
		if( hp <= 0 ) { hp = 0; ko(); } // 只钳 0 不写状态 (16536-16554); 死亡前置按 AID 路由
		if( battle != null ) battle.onHurt(this);
	}

	// ================= 受击 (C 类型 a3+4 = 攻方 +248, sub_407756 分派表) =================

	public function hurt(dmg:Int, from:Fighter, type:Int) {
		// C sub_407756/41261C 无 dead 门: 死体仍可被再命中送入倒地链 (39333 停索敌但判定照常);
		// 仅 78/79/80 消滅受身免疫 (reactTo 55/61/78/79/136/137/138 免役同源)
		if( invuln > 0 || gone() ) return;
		hitThisTick = true; // +268 本 tick 被击 (L12097; 交换时攻方调用保滑动用)
		// 攻方 +255==0 (不可防御: 88 同伴弹/96 爆气) → 跳过防御块直落受击分派 (a3+20, L40639)
		if( actionId == Aids.GUARD && (from == null || !from.noGuard) ) {
			// C sub_407756 L12014-12072 精确结构:
			//   特技 0x1A 防御取消优先 (L12016 条件取反 → L12018-12020): 地面 && +444<8 && 有 0x1A
			//     && 攻方存在 && 攻方 AID != 168 → +432=168, 且**不进入破防计数**;
			//   否则 (L12021-12034): +221 上限 255, 计数后阈值 = sub_417924(this,3,1)/8+5
			//     (特技 0xA 再 +5), 超出 → v24=0 + +474=6 + +475=1 = 破防。
			var gdir = from != null ? (wx >= from.wx ? 1 : -1) : -1;
			var cancel168 = hasSkill(0x1A) && !airborne && animTick < 8
				&& from != null && from.actionId != 168;
			var breaking = false;
			if( !cancel168 && guardHits != 255 ) {
				guardHits++;
				// C 用 sub_417924(this, 3, 1) —— 完整防御 getter (含特技 0x83 低血防增、0x8C 水地形加成),
				// 即复刻的 defVal(); 旧码用裸 defense 会漏掉 0x83 持主的低血防御加成。
				var threshold = Std.int(defVal() / 8) + 5 + (hasSkill(0xA) ? 5 : 0);
				if( guardHits > threshold ) {
					breaking = true;
					hitStop = 6;
					hitSlide = true;
				}
			}
			if( breaking ) {
				// C: v24=0 → 跳出 `if (v24)` 防御块, 直接落到普通受击路径 (L12076 起) —
				// 破防 = **吃全额伤害 + 击飞类型分派**(不再削血、不走走防御击退), 故转 hurtFull。
				// 旧实现只设 hitStop 就 return → 破防后既无伤害也不换态, 徒有一个停顿。
				guardHits = 0;
				hurtFull(dmg, from, type);
				return;
			}
			// ---- 防御成立 (含 0x1A 取消): L12037-12071 ----
			// 防御成功音固定 Guard01 (12072)
			kd.res.SoundBank.playSe("Guard01");
			// +444=8 (L12038): 重置防御驻留 — 退出计时 (animTick>18) 与抓取窗 (animTick<4) 随之闭合
			animTick = 8;
			// 击退 (12049-12060): 击翻强化 类型 1/3/5 空中 ×2 / 地面 ×3;
			// 地面 +340=100×方向, +352=-+340/5; 空中 +372/=2、+340=50×方向、+348=-60
			var heavy = type == 1 || type == 3 || type == 5;
			if( airborne ) {
				velX = Std.int(velX / 2) + 50 * gdir * (heavy ? 2 : 1);
				velZ = -60;
			} else {
				velX = 100 * gdir * (heavy ? 3 : 1);
				decX = -Std.int(velX / 5);
			}
			// 削血 (12062-12071): 直接写 +214, 不经 sub_41261C → 不弹字/无连击/无记功
			// (2026-09 勘误: 旧版在此发 onHurt 弹伤害数字 — 原版格挡命中无伤害数字)
			if( !hasSkill(0xA) && !hasSkill(0x1A) ) {
				var chip = Std.int(dmg / 4);
				if( chip < 1 ) chip = 1;
				hp -= chip;
			}
			// 特技 0x1A 防御取消: 待执行 168 防御反击 (击退/削血已按 C 先行生效, v24 仍为 1)
			if( cancel168 ) { setState(168); return; }
			if( kd.core.Config.hitStop ) {
				// 非破防格挡与普命中共用 +474 段 (12600-12626): 停顿 + 滑动 (+475=1, 12629)
				hitStop = 6;
				hitSlide = true;
			}
			if( hp <= 0 ) ko();
			return;
		}
		hurtFull(dmg, from, type);
	}

	public function hurtFull(dmg:Int, from:Fighter, type:Int, ?se:String) {
		// 气条 (sub_41261C L16543/16547): 受伤时攻守双方 +dmg/5+1
		addKi(Std.int(dmg / 5) + 1);
		if( from != null && from != this ) from.addKi(Std.int(dmg / 5) + 1);
		// 霸体 (+558/+560, 12000-12008): 消耗次数/伤害阈值, 任一归零霸碎; 未破不进受击状态。
		// C L12239-12241: v19 先被霸体清 0 再被 v27==12 强制置 1 — hitType 12 穿透霸体
		if( (armorHits > 0 || armorDamage > 0) && type != 12 ) {
			armorHits--;
			armorDamage -= dmg;
			if( armorHits <= 0 || armorDamage <= 0 ) {
				armorHits = 0;
				armorDamage = 0;
			}
			hp -= dmg;
			recordDamage(dmg, from);
			if( hp <= 0 ) { hp = 0; ko(); return; }
			// v26 霸体受害: +474=7 (12619; 美铃自身非连打 → 11, 12614)
			hitStop = bossType == 1 ? (type == -1 ? 7 : 11) : 7;
			hitSlide = true;
			if( battle != null ) battle.onHurt(this);
			return;
		}
		// 持人链受击释放 (12100-12106/12373-12379): 第三方击中持人者→受害 75; 击中被持者→持人者 4 + 释放。
		// 持人者自己的招式命中 (from==heldBy/holding, 骑乘 57/投技 58 编排) 不触发释放, 否则编排无法成立
		if( holding != null && holding.heldBy == this ) {
			var v = holding;
			v.heldBy = null;
			v.conMask = 0;
			holding = null;
			v.setStateHard(Aids.HOLD_WAIT);
		}
		if( heldBy != null && heldBy.holding == this && from != heldBy ) {
			var h = heldBy;
			h.holding = null;
			heldBy = null;
			conMask = 0;
			h.setStateHard(Aids.IDLE_WINK);
		}
		// 举人者被击 → 被举者抛落 (sub_417E42 18456-18465): +292/+304=0 → 50 下落 + 快起武装
		if( holdPartner != null ) {
			var c = holdPartner;
			holdPartner = null;
			c.carriedBy = null;
			c.getupTimer = 0;
			c.getupArmed = 1;
			c.airborne = true;
			c.velZ = 0;
			c.gravity = 30;
			c.setStateHard(Aids.GRAB1);
		}
		hp -= dmg;
		recordDamage(dmg, from);
		guardHits = 0;
		// 连击计量 (12085-12095): +216 += 伤害≥3?伤害:3; 窗口 +220==0 时装 180 (字节 0xB4) — 先累加后判分派
		comboMeter += dmg >= 3 ? dmg : 3;
		if( comboTimer == 0 ) comboTimer = 180;
		var ra = reactionStateOf(type);
		if( ra >= Aids.S33 && ra <= Aids.S40 && dmg > maxHitDamage ) maxHitDamage = dmg; // +246 仅重击飞反应 33..40 (L12275-12281)
		// 受方结算音 (12340-12358): 击飞类型 1 → Hit02, 其余 Hit01; 特殊技经伤害包指定
		// (a3+17 = 攻方 +213 hitFx ≥0 → 系统 SE 表 dword_4B99FC[+213], L12346-12357)
		var hitSe = se != null ? se
			: (from != null && from.hitFx >= 0 ? kd.res.SoundBank.seName(from.hitFx)
				: (type == 1 ? "Hit02" : "Hit01"));
		if( hitSe != null ) kd.res.SoundBank.playSe(hitSe);
		var lethal = hp <= 0;
		if( lethal ) hp = 0; // sub_41261C (16536-16554): 只钳 0 不写状态
		// +474 命中停顿 (12589-12629): 美铃受害 连打→7/其余→11; 美铃攻方→7; 常规 = 攻方 +256 默认 6。
		// 连打(v27=255) 常规支不进块 → +474 不重写 (旧冻结继续倒数, 补刀不续杯); 进块者 +475=1 (L12629);
		// v26 两支不受 KD.ini HitStop 门控, 常规支受 (byte_4B99C9, L12600)
		if( bossType == 1 ) {
			hitStop = type == -1 ? 7 : 11;
			hitSlide = true;
		} else if( from.bossType == 1 ) {
			hitStop = 7;
			hitSlide = true;
		} else if( kd.core.Config.hitStop && type != -1 ) {
			hitStop = 6;
			hitSlide = true;
		}
		var dir = wx >= from.wx ? 1 : -1;
		if( from != null && from.actionId == Aids.CONVULSE && facing == from.facing ) {
			// 同向从后撞上喘气跑者 (rear-end bump): 两人均沿奔跑方向撞飞
			dir = from.facing;
		}
		// 掉武器 (12324-12325): 持械且新态≠14 → sub_41F6DE (霸体路径已在上方 return, 不掉)
		if( holdWeapon && ra != Aids.KNOCKBACK_L && battle != null ) battle.dropWeapon(this);
		// 山田之术悬浮武器受击释放 (L12326-12328): 非格挡支受害且现行 +428==94 → mode2 全坠落
		// (case5 自检次 tick 也会释放, 此点为同 tick 提前释放, 先于武器 tick 阶段)
		if( actionId == Aids.YAMADA_FLASH && battle != null ) battle.yamadaWave(this, 2);
		var wasDown = actionId >= Aids.HELD_FRONT && actionId <= Aids.HELD_SIDE2; // 倒地体必被压回 46/47
		reactTo(ra, type, dir, false, from != null ? from.hitGrade : 0); // 包+30=攻方+259 (sub_475190); 致死伤同样分派反应 (12145-12238 无 hp 分支; 站立死亡为原版边缘态)
		// 倒地追打加时 (12277-12292): 终态 46/47 且攻方 132/133 → +470+=18; 148 → +8 (sub_41F1A3)
		if( wasDown && from != null ) {
			if( from.actionId == Aids.POUND_KICK || from.actionId == Aids.POUND_PUNCH ) lieExtend(18);
			else if( from.actionId == 148 ) lieExtend(8);
		}
		if( lethal ) ko(); // 只置旗标/掉人/通知; 78/79 由死亡前置路由
		if( battle != null ) battle.onHurt(this);
	}

	/**
	 * 受害者状态分派 (sub_407756 12145-12238): 击飞类型 a3+4 = 攻方 +248。
	 * 1→37, 2→34, 3→36, 4→17, 5→35, 6→18, 7→19, 8→20, 9→21, 10→22, 11→39, 12→30,
	 * 13→33, 14→23, 15→20, 16→21, 17→40。
	 * 类型 0 / 255(=连打 -1) 按受害者连击计量 +216 分级 (12145 前轻击路径):
	 *   >30 → 36; 空中 ≤20 → 16 / 21..30 → 34; 地面 >26 或受害 AID 135/89 → 34, ≤12 → 14, 其余 → 15。
	 */
	function reactionStateOf(type:Int):Int {
		switch( type ) {
			case 1: return Aids.LAUNCH_HEAVY;
			case 2: return Aids.LAUNCH_L;
			case 3: return Aids.LAUNCH_ARC;
			case 4: return Aids.SPIN_DOWN;
			case 5: return Aids.LAUNCH;
			case 6: return Aids.FALL;
			case 7: return Aids.BLOWBACK;
			case 8: return Aids.ROLL1;
			case 9: return Aids.ROLL2;
			case 10: return Aids.ROLL3;
			case 11: return Aids.S39;
			case 12: return Aids.S30;
			case 13: return Aids.S33;
			case 14: return Aids.ROLL4;
			case 15: return Aids.ROLL1;
			case 16: return Aids.ROLL2;
			case 17: return Aids.S40;
			default:
				if( comboMeter > 30 ) return Aids.LAUNCH_ARC;
				if( airborne ) return comboMeter <= 20 ? Aids.BLOWBACK_START : Aids.LAUNCH_L;
				if( comboMeter > 26 || actionId == Aids.CONVULSE || actionId == Aids.CONVULSE2 ) return Aids.LAUNCH_L;
				if( actionId == Aids.HIT_BEND ) return Aids.HIT_BEND;
				return comboMeter <= 12 ? Aids.KNOCKBACK_L : Aids.HIT_BEND;
		}
	}

	/**
	 * 受害状态应用 (12239-12321): 特殊态 55/61/78/79/136/137/138 免役 (只扣血不换态);
	 * 受击态 32..42 不降级 (12255-12262, 按攻方 +259: 0→现≥新维持 / 1→严格>维持 / 3→恒维持);
	 * 通过 → +436 = 击退方向 (12294), 速度按 sub_4097FE 各受击态入口表 /
	 * 17..25 系按命中描述符 (sub_424B7E 24239-24253) 写入, 下 tick 生效。
	 */
	public function reactTo(aid:Int, type:Int, dir:Int, forceState = false, attGrade:Int = 0) {
		if( !forceState ) {
			switch( actionId ) {
				case 55, 61, 78, 79, 136, 137, 138:
					// 免换态名单 (L12245-12251); C 有 v27==12 → v19=1 前置支覆盖此名单 (12241)
					if( type != 12 ) return;
				default:
			}
		} else if( gone() || dead || actionId == Aids.DEAD_GONE ) {
			return;
		}
		frameOverride = -1;
		// 倒地压回短路 (sub_407756 12133-12142, 先于击飞类型分派): 受害 AID∈{44,46}→46 / {45,47}→47,
		// 完全绕过击飞类型 switch; 46/47 不在命中描述符发射名单 → 无速度写入, 只扣血压回倒地循环
		// (追打不击飞, 只能靠 132/133 追打加时 +470)。C 门 `v20!=3`: 攻方 +259==3 时跳过压回走正常击飞。
		// 仅在普通攻击命中 (!forceState) 时生效; 地形伤害与机关判定盒 (forceState) 必须强制切入真实受击并击飞!
		if( !forceState && attGrade != 3 ) {
			if( actionId == Aids.HELD_FRONT || actionId == Aids.HELD_BEHIND ) aid = Aids.HELD_BEHIND;
			else if( actionId == Aids.HELD_SIDE || actionId == Aids.HELD_SIDE2 ) aid = Aids.HELD_SIDE2;
		}
		// forceState: 地形结算 (sub_42455B L24166-24200) 无条件写 +432, 不经命中管线的 (31,43) 不降级门 —
		// 被击飞/倒地态(32..42)撞入电网必须照常换 17 (旧复刻被此门拦 → 触电"没实现")
		// (31,43) 降级门 (L12255-12262): 攻方 +259==0 → 现态≥新态维持; ==1 → 仅严格>维持 (同级重置);
		// ==3 → 恒维持 (仅实体包可注入); ==2 无支 → 恒换态
		if( !forceState && actionId > 31 && actionId < 43 &&
			((attGrade == 0 && actionId >= aid) || (attGrade == 1 && actionId > aid) || attGrade == 3) ) return;
		if( aid == Aids.S30 ) { // 类型 12 表里反转: 受害朝向与击退方向同时取反 (12181-12183)
			facing = -facing;
			dir = -dir;
		}
		var dir01 = dir > 0 ? 1 : 0;
		// +436: 37 用作落地反弹计数、40 由 tick8 置 1, 其余 = 击退方向
		stateArg0 = (aid == Aids.LAUNCH_HEAVY || aid == Aids.S40) ? 0 : dir01;
		velX = 0; decX = 0; velZ = 0; velY = 0; decY = 0;
		switch( aid ) {
			case Aids.KNOCKBACK_L: // 14: ±100 按 +436, +352=+372/-5 地面滑退, 其余清零 (14945-14967)
				velX = dir01 == 1 ? 100 : -100;
				decX = -Std.int(velX / 5);
				gravity = 0;
			case Aids.HIT_BEND: // 15: 全速度/加速度清零 (14969-14987)
				gravity = 0;
			case Aids.BLOWBACK_START: // 16: ±100, -180, g30 小弹起 (14989-15008)
				velX = dir01 == 1 ? 100 : -100;
				velZ = -180;
				gravity = 30;
				airborne = true;
			case Aids.SPIN_DOWN, Aids.FALL, Aids.BLOWBACK, Aids.ROLL1, Aids.ROLL2, Aids.ROLL3, Aids.ROLL4, Aids.ROLL5, Aids.ROLL6:
				// 17..25 系: 速度由命中描述符写 (sub_424B7E): vx=±300 vz=-550 az=30; 19 特例 ±100/-800
				velX = (aid == Aids.BLOWBACK ? 100 : 300) * dir;
				velZ = aid == Aids.BLOWBACK ? -800 : -550;
				gravity = 30;
				airborne = true;
			case Aids.S30: // 30 表里吹飞: ±400, -150, g30; 落地 → 42 (15321-15347)
				velX = 400 * dir;
				velZ = -150;
				gravity = 30;
				airborne = true;
			case Aids.S33: // 33: ±200, -250, g40 (15348-15374)
				velX = 200 * dir;
				velZ = -250;
				gravity = 40;
				airborne = true;
			case Aids.LAUNCH_L: // 34: +436==1→+200 / ==0→-200, -500, g40 (15129-15159)
				velX = dir01 == 1 ? 200 : -200;
				velZ = -500;
				gravity = 40;
				airborne = true;
			case Aids.LAUNCH: // 35: ±100, -700, g30 (15197-15224)
				velX = dir01 == 1 ? 100 : -100;
				velZ = -700;
				gravity = 30;
				airborne = true;
			case Aids.LAUNCH_ARC: // 36: ±400, -300, g30; 落地 → 42 (15160-15186)
				velX = 400 * dir;
				velZ = -300;
				gravity = 30;
				airborne = true;
			case Aids.LAUNCH_HEAVY: // 37: ±400, -620, g40; 落地首弹 vz=-400/vx/=2 (15085-15128)
				velX = 400 * dir;
				velZ = -620;
				gravity = 40;
				airborne = true;
			case Aids.S39: // 39 出屏回场: 速度全在 tick≤1 init 写 (L15246-15263), commit 无写入
				airborne = true;
			case Aids.S40: // 40 腹击吹飞: 每 tick +348=800 强制下坠 (tickState); tick8 +436=1 (15375-15390)
				gravity = 0;
				airborne = true;
			default:
		}
		// C L12273-12321: 反应门通过即写 +432/+436/+444=0 — 同态反应也重启动画 (+444=0,
		// 下次前进 ++→1 重播帧序, 不重跑入口表/速度); setState 对同态 no-op, 须手动置 0
		if( subActionId == aid && actionId == aid ) animTick = 0;
		if( forceState ) setStateHard(aid); else setState(aid);
	}

	/** damageType(1..10) → 受击 AID (sub_42455B:24166-24200): 1→38 2→17 3→22 4→23 5→18 6→24 7→20 8→25 9→21 10→19 */
	static final FLOOR_AID:Array<Int> = [Aids.S38, Aids.SPIN_DOWN, Aids.ROLL3, Aids.ROLL4, Aids.FALL,
		Aids.ROLL5, Aids.ROLL1, Aids.ROLL6, Aids.ROLL2, Aids.BLOWBACK];

	/**
	 * 伤害地面结算 (sub_42455B:24014-24230)。六参数「方向*10+运算」模式写
	 * {velX,velY,velZ,decX,decY,gravity}, maxVx/maxVy 幅值钳制;
	 * 伤害 = base + 平均LVL*factor/div ( shipped 数据 factor 全 0 → 纯 base)。
	 * 无 hitstop / 无无敌帧 (击飞弧线天然分隔重复触发)。
	 */
	public function applyDamageFloor(def:kd.parsers.Types.DamageFloorEntry):Bool {
		if( actionId == Aids.READY || kd.core.Battle.inputLock || gone() || damageCooldown > 0 ) return false; // READY/inputLock 期间免疫伤害地块; +177 门 (78/79/80 免疫); hp0 站立照常触电
		damageCooldown = 2; // C 无冷却; 此处仅防同拍多路径 (站立/撞入/落地) 重复结算
		// C 24217-24226: base + 平均LVL(+496)*factor/div; 复刻无练功等级字段且全 shipped 数据 factor=0 → 纯 base
		var dmg = (battle != null ? battle.terrainDamage : kd.core.Config.terrainDamage) ? def.damageBase : 0;
		if( dmg > 0 ) {
			hp -= dmg;
			recordDamage(dmg);
			if( hp <= 0 ) {
				hp = 0;
				ko();
			}
		}
		var dirC = 1;
		if( battle != null && battle.map != null ) {
			// dir=2 情境符号: vx 推向屏幕中心 (L24101-24107), vy 推向纵深中央
			dirC = Std.int(wx / 100) * 2 < battle.map.stageW ? 1 : -1;
		}
		var aid = 0;
		if( def.damageType > 0 ) {
			aid = def.damageType <= 10 ? FLOOR_AID[def.damageType - 1] : Aids.S38;
			// C 前置 (L24038-24064): 掉武器(sub_41F6DE——FLOOR_AID 不在受害掉武器清单, 此处须显式) + 释放抓/持/被持关系
			if( holdWeapon && battle != null ) battle.dropWeapon(this);
			if( holding != null ) dropHeld();
			if( heldBy != null ) {
				heldBy.holding = null;
				heldBy = null;
				conMask = 0;
			}
			holdPending = null;
			getupTimer = 0;
			getupArmed = 1;
			frameOverride = -1;
			reactTo(aid, 0, dirC, true); // 强制换态: 无条件写 +432 (复用受击入口: 清速度 + C 入口表 + +392=1)
		}
		// 六参数方向模式 (24068-24164): 字节 = 方向*10+运算; 运算 0=跳过 1=写 2=累加 3=按百分比缩放
		var vals = [def.vx, def.vy, def.vh, def.gx, def.gy, def.gh];
		for( i in 0...6 ) {
			var m = def.modes != null && i < def.modes.length ? def.modes[i] : 0;
			var op = m % 10;
			var dir = Std.int(m / 10);
			if( op == 0 || dir == 0 ) continue;
			var sign = 1;
			switch( dir ) {
				case 2: // 情境: 参数 0/1 用屏幕/纵深中心向, 其余恒 +
					if( i == 0 ) sign = dirC;
					else if( i == 1 && battle != null && battle.map != null )
						sign = Std.int(wy / 100) * 2 < battle.map.depthPx() ? 1 : -1;
				case 3: sign = facing > 0 ? 1 : -1;      // 按朝向 +424
				case 4: // 保持现值符号
					var cur = i == 0 ? velX : i == 1 ? velY : i == 2 ? velZ : i == 3 ? decX : i == 4 ? decY : gravity;
					sign = cur < 0 ? -1 : 1;
				default:
			}
			var v = sign * vals[i];
			switch( i ) {
				case 0: velX = op == 1 ? v : op == 2 ? velX + v : Std.int(velX * v / 100);
				case 1: velY = op == 1 ? v : op == 2 ? velY + v : Std.int(velY * v / 100);
				case 2: velZ = op == 1 ? v : op == 2 ? velZ + v : Std.int(velZ * v / 100);
				case 3: decX = op == 1 ? v : op == 2 ? decX + v : Std.int(decX * v / 100);
				case 4: decY = op == 1 ? v : op == 2 ? decY + v : Std.int(decY * v / 100);
				default: gravity = op == 1 ? v : op == 2 ? gravity + v : Std.int(gravity * v / 100);
			}
		}
		if( def.maxVx != 0 && Math.abs(velX) > def.maxVx ) velX = velX > 0 ? def.maxVx : -def.maxVx;
		if( def.maxVy != 0 && Math.abs(velY) > def.maxVy ) velY = velY > 0 ? def.maxVy : -def.maxVy;
		if( def.damageType > 0 ) {
			airborne = true; // +392=1 (reactTo 已置, 兜底; type 0 仅物理推力不打断)
			// C sub_4747D2 (L57161-57172): seType0→系统表 dword_4B99FC[seNo] (<0x3C);
			// seType1→舞台 #SOUND 表 id 匹配的用户 wav (sub_489473, 未命中静默); seType≥2 无分支不响
			if( def.seType == 1 ) {
				var sd = (battle != null && battle.stage != null) ? battle.stage.objData : null;
				if( sd != null && sd.sounds != null ) {
					for( snd in sd.sounds ) if( snd.id == def.seNo ) { kd.res.SoundBank.playSe(snd.path); break; }
				}
			} else if( def.seType == 0 ) {
				kd.res.SoundBank.playSe(seNameFor(def.seNo));
			}
			battle.onHurt(this);
		}
		// flags&0xC → sub_451A0A：清条带 damageFloorId + 藏 type=1 物件 + 白闪 (地雷一次性)
		if( (def.flags & 0xC) != 0 && battle != null && battle.map != null ) {
			var strip = battle.map.consumeSparkStrip(Std.int(wx / 100), Std.int(wy / 100));
			if( strip != null ) {
				battle.startFloorFlash();
				if( battle.stage != null && battle.stage.vm != null )
					battle.stage.vm.hideType1InStrip(strip.left, strip.right, strip.ty, battle.map.anchorY());
			}
		}
		return true;
	}

	/** 系统 SE 表下标 → wav 名 (seType 0, dword_4B99FC[seNo]; 表序 sub_43FC18:61495-61554, 共 60 项) */
	public static final SE_TABLE:Array<String> = [
		"Cursour", "Click", "Jump", "Karaburi", "Hit01", "Hit02", "Down01", "Sliding",
		"Tsukami", "Hit03", "Tsukitobasi", "Guard01", "Down03", "GoodBy", "Explosion01",
		"Special01", "Special02", "Special03", "Special04", "Down02", "Taihou",
		"Special05", "Special06", "Special07", "Hit04", "Special08", "Hit05",
		"Special09", "Special10", "Special11", "WeaponGet", "Bound01", "Bound02",
		"Bound03", "Bound04", "Karaburi2", "Bound05", "Special12", "Special13",
		"Special14", "Special15", "Special16", "Special17", "Special18", "Special19",
		"Special20", "Command01", "Special21", "Hit06", "Hit07", "Explosion02",
		"Dash", "Bound06", "Throw01", "LvUp!!", "Cheer", "Hit08", "SuperCombo",
		"SplashDown", "Teleport"
	];

	public static function seNameFor(seNo:Int):String {
		if( seNo >= 0 && seNo < SE_TABLE.length ) return SE_TABLE[seNo];
		return "Hit01";
	}

	/** 撞入阻挡格 (17228-17239): 该格伤害线触发掩码 bit1 → 结算 (电网围栏); yPx 缺省用当前行 (Y 向阻挡传目标行) */
	function bumpFloor(st:kd.stage.StageMap, xPx:Int, yPx = -1) {
		if( st == null || damageCooldown > 0 ) return;
		var def = st.damageFloorAt(xPx, yPx >= 0 ? yPx : Std.int(wy / 100));
		if( def != null && (def.flags & 2) != 0 ) applyDamageFloor(def);
	}

	public function ko() {
		// C hp 归零不置任何旗标 (sub_41261C 16536-16554 只钳 0; 站立死亡边缘态 docs L465):
		// dead 只在进入死亡前置 78/79/80 时置位 (+177 同效) — hp0 站立仍可被命中/抓取/索敌,
		// 否则永久无敌无人能终局 (受击喘气冻结的根因)。记账一次性门: hp0 反复被击不重复通知
		hp = 0;
		if( koDone ) return;
		koDone = true;
		koTick = 0;
		dropHeld();
		// 举人者死亡 → 被举者抛落 (sub_417E42 同效 18456-18465): 50 下落 + 快起武装
		if( holdPartner != null ) {
			var c = holdPartner;
			holdPartner = null;
			c.carriedBy = null;
			c.getupTimer = 0;
			c.getupArmed = 1;
			c.airborne = true;
			c.velZ = 0;
			c.gravity = 30;
			c.setStateHard(Aids.GRAB1);
		}
		if( mountTarget != null ) mountTarget = null; // 骑乘者死亡即脱离 (无 69/70 出口可达)
		if( partnerTarget != null ) {
			if( partnerTarget.partnerTarget == this ) {
				partnerTarget.partnerTarget = null;
				if( partnerTarget.actionId == Aids.COMBINE_WAIT ) partnerTarget.setState(Aids.IDLE);
			}
			partnerTarget = null;
		}
		if( heldBy != null ) {
			heldBy.holding = null;
			heldBy = null;
			conMask = 0;
		}
		// C 不在此写状态 (16536-16554): 当前反应播完 → 落地 44/45 → 死亡前置 78/79 → 80 消滅
		if( battle != null ) battle.notifyKo(this);
	}

	public function revive(hp_:Int) {
		dead = false;
		koDone = false;
		rankMarker = 0; // 复活回未定名次 (sub_4659A5 满状态重置同族; 否则 HUD 仍显名次不画血条)
		dashFlag = false; // sub_41BF1D 全量重置 (L20217)
		runTimer = 0;     // +448 (L20249)
		jumpType = 0;
		hp = hp_;
		koTick = 0;
		airborne = false;
		getupArmed = 1;
		maxHitDamage = 0;
		getupTimer = 0;
		counterStock = 1; // +469 生命装填 (sub_41BF1D 全量重置同族)
		if( brain != null ) brain.clearCombineInvite(); // 复活不续合体追踪 (sub_41D697 经 sub_41BF1D 全重置同族)
		// 合体死中途残留归还 (85 领队/目标标记/本体隐不能带进 1 态):
		isCombineLeader = false;
		combineHidden = false;
		if( combineTarget != null ) combineTarget.combineTargetMark = false;
		combineTarget = null;
		if( carriedBy != null ) { // 被举/被携带中死亡: 解除携带端引用 (sub_417E42 对称释放, ko() 未覆盖本侧)
			if( carriedBy.holdPartner == this ) carriedBy.holdPartner = null;
			carriedBy = null;
		}
		resetMotion(); // 死亡残留动量不带进待机 (sub_41BF1D 全量重置同族: 1 态期间原地闪, 不漂移)
		hitStop = 0; // +474 冻结不续 — 否则 commitState 停 animTick, 1 态永不退出
		invuln = 121; // +177=1 (L20767) — 值须盖过 1 态 120 tick 等待, 出口清 0
		invulnBlink = false; // 闪烁由 1 态自带 +176=tick/2%2 提供 (非生成保护期通路)
		setStateHard(Aids.SPAWN_WAIT); // +428=+432=1 (L20763-20765): 入场待机, 非可操作 + +176 闪烁至 tick≥120
	}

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

	// ================= 帧解析 =================

	/** 在状态机更新后调用, 计算实际渲染帧号 (animTick 1-based, 与原版帧索引器同语义) */
	public function resolveFrame():Int {
		var aid = actionId;
		var tick = animTick;

		// 1 入场/复活待机 (16302-16322): +212=0, 帧 tick/8%3>1?70:3 (与 0 态普通支同表)
		if( aid == Aids.SPAWN_WAIT ) {
			frameId = (Std.int(tick / 8) % 3 > 1) ? 70 : 3;
			specialOverlay = false;
			return frameId;
		}
		// 开战准备特化 (sub_408F50 16325-16375)
		if( aid == Aids.READY ) {
			if( holdWeapon ) {
				frameId = (Std.int(tick / 8) % 3 > 1) ? 156 : 0;
				specialOverlay = false;
				return frameId;
			}
			if( bossType == 2 ) { // Double Dragon 1 (BO==2)
				frameId = (Std.int(tick / 8) % 3 > 1) ? 117 : 116;
				specialOverlay = true;
				return frameId;
			}
			if( bossType == 3 || bossType == 4 ) { // Double Dragon 2 (BO==3/4)
				frameId = (Std.int(tick / 8) % 3 > 1) ? 119 : 118;
				specialOverlay = true;
				return frameId;
			}
			if( bossType == 1 ) { // Misuzu
				frameId = 0;
				specialOverlay = false;
				return frameId;
			}
		}

		// 持械帧基址 (sub_4097FE case3/6 13116-13257): 重型{3,8,9,10,13}→135, WP12→215, 轻型沿用空手
		var heldDelta = 0;
		if( holdWeapon && heldWeapon != null && (aid == Aids.IDLE || aid == Aids.WALK) )
			heldDelta = kd.core.WeaponEnt.isHeavy(heldWeapon.wtype) ? 135 : (heldWeapon.wtype == 12 ? 215 : 0);

		// 持械帧覆盖全景 (2026-09 全 case 核实): case4/5 13159-13188 强制帧; case7/8 13296-13394 阈 8;
		// case10 13429-13486 重型 3×(tick/5%2)+135 / 球 tick/5%3+218 (轻型沿用空手 7..12);
		// case11 13487-13517 重型 135 被 L13505 顺序 if 覆回 0; case27/28 13414-13428 持球 222;
		// case50/51 13518-13558 阈 6 (轻型下落 25/6 同空手)
		if( holdWeapon && heldWeapon != null ) {
			var wpHeavy = kd.core.WeaponEnt.isHeavy(heldWeapon.wtype);
			var wpBall = heldWeapon.wtype == 12;
			var airAid = aid == Aids.TAKEOFF || aid == Aids.DASH || (aid == Aids.RUN && airborne);
			var fallAid = aid == Aids.GRAB1 || aid == Aids.GRAB2; // 50/51 下落
			var th = fallAid && !airAid ? 6 : 8;
			if( aid == Aids.IDLE_WINK || aid == Aids.IDLE_LOOK ) {
				frameId = wpHeavy ? 135 : (wpBall ? 215 : 0); // case4/5: 轻型强制 0 (13174-13177), 空手才走 4/5
				return frameId;
			}
			if( wpHeavy && (airAid || fallAid) ) {
				frameId = tick < th ? 6 : 139;
				return frameId;
			}
			if( wpBall && (airAid || fallAid) ) {
				frameId = tick < th ? 222 : 221;
				return frameId;
			}
			if( wpHeavy && aid == Aids.RUN && !airborne ) {
				frameId = 3 * (Std.int(tick / 5) % 2) + 135;
				return frameId;
			}
			if( wpBall && aid == Aids.RUN && !airborne ) {
				frameId = Std.int(tick / 5) % 3 + 218;
				return frameId;
			}
			if( wpBall && (aid == Aids.PICKUP_ITEM || aid == Aids.PICKUP_WEAPON) ) {
				frameId = 222; // case27/28 持球蹲下帧 (13417-13420)
				return frameId;
			}
			if( aid == Aids.LAND ) {
				frameId = wpBall ? 215 : 0; // case11 急停: 重型/轻型 0, 球 215 (13499-13507)
				return frameId;
			}
		}

		// 132/133/139 空中下踢/跳砸/跳踩 (sub_426990 case 0x84/0x85/0x8B 27362-27435): 无 SeqDef, 按垂直速度分帧 —
		// 上升(+348<0)帧 25 (普通跳跃), 过最高点下落(≥0): 132/139 (下踢/跳踩) → 55, 133 (跳砸肘) → 54
		if( aid == Aids.POUND_KICK || aid == Aids.POUND_PUNCH || aid == Aids.MOUNT_JUMP ) {
			frameId = velZ >= 0 ? ((aid == Aids.POUND_KICK || aid == Aids.MOUNT_JUMP) ? 55 : 54) : 25;
			return frameId;
		}

		// 特技 0x2B / 43 旋回ジャンプアタック (sub_4097FE L13328-13394 case 8):
		// 助跑跳空中段无武器自动激活, 循环播放帧 190..193
		if( aid == Aids.DASH && !holdWeapon && (hasSkill(0x2B) || hasSkill(43)) ) {
			frameId = Std.int(tick / 4) % 4 + 190;
			specialOverlay = false;
			return frameId;
		}

		// 26 緊急回避/前滚受身 (case 0x1A L15815-15846): 帧 = tick/4%4+74 (滚动方向与朝向一致)
		// / 77-tick/4%4 (逆向翻滚); 出口 (tick>=20 无纵向 / tick>=12 有纵向) 或 +372==0 → F24
		if( aid == Aids.EVADE_ROLL ) {
			var dx = stateArg0; // +436 方向
			var dy = stateArg1; // +440 纵深方向
			var exiting = (tick >= 20 && dy == 0) || (tick >= 12 && dy != 0);
			if( exiting || dx == 0 ) frameId = 24;
			else {
				var ph = Std.int(tick / 4) % 4;
				frameId = ((facing > 0) == (dx > 0)) ? (74 + ph) : (77 - ph);
			}
			return frameId;
		}

		if( aid == Aids.IDLE && overlayFrame > 0 ) {
			frameId = overlayFrame; // 待机叠 +608 躺姿 (L13133)
			return frameId;
		}
		// 77 防御: 空中 F238 / 0xA F68 / 否则 F61 (case 77, §4.1)
		if( aid == Aids.GUARD ) {
			frameId = airborne ? 238 : (hasSkill(0xA) ? 68 : 61);
			return frameId;
		}

		// 无帧状态 (SeqTable 未收录: 2/9/31/32/41 等, animations.md §2) 保留前一帧
		// 受抓侧 (59/60) 变体按攻方流派 +324 (grab()/182 配对时写入 stateArg1)
		var lookupAid = aid;
		var variant = (aid == Aids.HELD_AIR || aid == Aids.HELD_GROUND) ? stateArg1 : type;
		if( (aid >= 171 && aid <= 173) || aid == 180 || (aid >= 183 && aid <= 186) || (aid >= 189 && aid <= 198) ) {
			lookupAid = Aids.WEAPON_THROW;
			variant = 100 + weaponFrameKey();
		} else if( holdWeapon && heldWeapon != null ) {
			// 武器招帧梯按武器类分套: 变体键 = 100 + weaponFrameKey() (SeqTable ty 100..104)
			if( aid == Aids.WEAPON_PUNCH || aid == Aids.WEAPON_THROW ) variant = 100 + weaponFrameKey();
			else if( aid == Aids.GRAB_STRIKE || aid == Aids.KICK_RUSH || aid == Aids.MACH_PUNCH ) variant = 100; // 持械 208..211 / 194..196 梯 (134/145 泛用, 182 马赫拳II 35127)
		}
		var pk = SeqTable.pick(lookupAid, tick, variant);
		if( pk != null && pk.frame >= 0 ) {
			var f = pk.frame;
			// 151/152 触地反弹帧 (+436==1, KD.exe.c L29716/29746): 触地反弹期间切 F6
			if( (aid == Aids.JUMP_GUILLOTINE || aid == Aids.JUMP_ELBOW) && stateArg0 != 0 ) f = 6;
			// 61 反弹打击事件帧 (+436==1, 14932): 落地置位后 F28 自事件 tick 起持续
			if( aid == Aids.HIT_GUARD && stateArg0 == 1 && tick >= 2 ) f = 28;
			// 受击方向帧组 (sub_4097FE 15085-15224): 朝向(+424)×水平速度(+372) 同号 → F26/F28, 否则 F16/F17
			if( f == 16 || f == 17 ) {
				var consistent = facing > 0 ? velX >= 0 : velX <= 0;
				if( aid == Aids.LAUNCH_L || aid == Aids.LAUNCH || aid == Aids.LAUNCH_ARC || aid == Aids.S39 || aid == Aids.S33 ) {
					if( f == 16 ) f = consistent ? 26 : 16;
				} else if( aid == Aids.LAUNCH_HEAVY && consistent ) {
					f = f == 16 ? 26 : 28;
				}
			}
			frameId = f + heldDelta;
		}
		// 脚本强帧 (骑乘 197-199/53-57 等, C 帧索引器内直写 +204 的等价): 压过 SeqDef
		if( frameOverride >= 0 ) frameId = frameOverride;

		// +288 举人搬运帧覆盖 (sub_4097FE 基帧替换 13116-13300, 绝对帧): 立 F44 恒定 /
		// 走 46,45,47,45 四段循环 (L13190-13191: tick<10→46, 10..19→45, 20..29→47, 30..39→45) /
		// 奔 2×(tick/10%2)+46 (F46/F48) / 跳 7/8 +348<0?52:53 / 下落 50/51 tick≥6?53:52
		if( holdPartner != null && frameOverride < 0 ) {
			if( aid == Aids.IDLE || aid == Aids.IDLE_WINK || aid == Aids.IDLE_LOOK ) frameId = 44;
			else if( aid == Aids.WALK ) {
				var wt = tick % 40;
				frameId = wt < 10 ? 46 : (wt < 20 ? 45 : (wt < 30 ? 47 : 45));
			}
			else if( aid == Aids.RUN ) frameId = 2 * (Std.int(tick / 10) % 2) + 46;
			else if( aid == Aids.TAKEOFF || aid == Aids.DASH ) frameId = velZ >= 0 ? 53 : 52;
			else if( aid == Aids.GRAB1 || aid == Aids.GRAB2 ) frameId = tick >= 6 ? 53 : 52;
		}

		// 55 被持·背后: 持人者举头顶(56)搬运时 tick/10%2 → F34/F35 交替 (15700-15730)
		if( aid == Aids.HELD_BACK2 && heldBy != null && heldBy.actionId == Aids.HOLD_CARRY )
			frameId = 34 + Std.int(tick / 10) % 2;

		// 库选择 (sub_41C915 优先级 BO → SO → 通用): SO 按 tick 所在段 (混合 SO 状态段级切换);
		// 脚本强帧期不切库 (骑乘帧属基础库; Aids.VICTORY 由 victorySO 驱动切入流派库打出重击动作)
		specialOverlay = bossType == 0 && ((aid == Aids.VICTORY && victorySO) || ((frameOverride < 0 || (aid == Aids.RUN_KICK && type == 3)) && pk != null && pk.spec > 0));
		// 85 追踪段领队 +212=1 无条件写 (L28423): 强帧取流派库 TY 帧 14..21 — frameOverride 存在也要切 SO;
		// 跟随者 +212 不写 (保持蓄力段 0)
		if( aid == Aids.COMBINE_ATTACK && animTick > 60 ) specialOverlay = isCombineLeader;
		if( (aid == Aids.JUMP_GUILLOTINE || aid == Aids.JUMP_ELBOW) && stateArg0 != 0 ) specialOverlay = false;

		// 57 TY1 落地后打拳闪光 (L13984): +436==1 && 20..31 && tick%6<=2 → 流派库 F14 —
		// 须连 +212 一起写; 走 frameOverride 会把 SO 打回基础库 → F13/F14 异库交替闪烁
		if( aid == Aids.GRAB_MOUNT && type == 1 && bossType == 0 && stateArg0 == 1 && tick >= 20 && tick <= 31 && tick % 6 <= 2 ) {
			frameId = 14;
			specialOverlay = true;
		}
		// 57 TY2 携行落地后 (L14055-56): +436!=0 → 流派库 F5 (起身摔出姿势, 取代 SeqDef F17)
		if( aid == Aids.GRAB_MOUNT && type == 2 && bossType == 0 && stateArg0 != 0 && tick >= 8 ) {
			frameId = 5;
			specialOverlay = true;
		}

		// 162 オーラパンチ释放 (L30487-30555): spec 支要求 +248==1(满蓄 113t) && +195==1(TY1) —
		// SeqDef 按 TY 恒选流派变体会让低蓄力也吃到 spec 4..8 短拳, 丢失基础库 166/167 气波大框
		if( aid == Aids.AURA_PUNCH_RELEASE ) {
			if( type == 1 && chargeLevel >= 3 ) {
				frameId = tick < 4 ? 4 : tick < 8 ? 5 : tick < 10 ? 6 : tick < 21 ? 7 : 8;
				specialOverlay = true;
			} else {
				frameId = tick < 4 ? 100 : tick < 8 ? 166 : tick < 24 ? 167 : 103;
				specialOverlay = false;
			}
		}

		// 154 BO2/3 (case 0x9A L29797-29812): +212=1 且 +204 直写流派库帧 (68..71/终姿4) —
		// 该帧号是库内直址, 不经下方动作→帧重映射表 (154 无表项, 走表会回退 F1)
		if( aid == Aids.RYUBI_KICK && (bossType == 2 || bossType == 3) ) {
			specialOverlay = true; // +212=1
			return frameId;
		}

		// Boss 重映射 (sub_41C915): bossType 1=美铃, 2=双截龙
		if( bossType > 0 ) {
			var curRole = frameId;
			var tab = bossType == 1 ? kd.res.Assets.spGraphic1 : kd.res.Assets.spGraphic2;
			for( m in tab ) {
				if( m.actionId == aid ) {
					frameId = m.frameId;
					break;
				}
			}
			if( frameId == curRole && tab.length > 0 ) frameId = tab[0].frameId;
			return frameId;
		}
		return frameId;
	}

	/** 战斗高度基准 (px, 向上为正): -wz/100 */
	public inline function zPx():Float {
		return -wz / 100.0;
	}

	/**
	 * 攻击判定框 (sub_443B2A + sub_425B90): 帧记录 +16 攻击矩形槽。
	 * 文件矩形 = 朝向 0 槽 (素材原生朝左, x 正 = 屏幕右, 前向为负; 加载器原样读入 9751-9779);
	 * 朝向 1 槽 = (-right, top, -left, bottom) 取负交换镜像 (加载器 60194-60231), top/bottom 不变。
	 * facing>0 = 朝右 (镜像) → 用镜像槽; 矩形 i32 像素原值, 世界坐标 = 矩形 + (x, wz/100) (38333-38349)。
	 */
	/** +249 必中位 (sub_474E10 = *(this+249)): 96 爆气 t60 置位 → 命中判定绕过纵深/矩形, 全场生效至 t75 退态;
	 *  162 tick1 +248==1(满蓄) → +249=1 (L30487) — 旁路在攻方矩形非零门之后 (L38302-38306), 无框帧不命中 */
	public inline function fieldHit():Bool {
		return (actionId == Aids.STUN_BURST && animTick >= 60 && animTick < 75)
			|| (actionId == Aids.AURA_PUNCH_RELEASE && chargeLevel >= 3 && attackBox() != null);
	}

	public function attackBox():Null<{ l:Float, t:Float, r:Float, b:Float }> {
		if( (actionId == Aids.JUMP_GUILLOTINE || actionId == Aids.JUMP_ELBOW) && stateArg0 != 0 ) return null;
		// 85 跟随者无攻击判定 (C L28588-28595: 追踪段只钉 +328..336 与 +176, 帧字段不写 —
		// 冻结在蓄力段 173, +212 不切流派库, CG00 f173 攻击矩形全零)。领队走通用帧路径:
		// 蓄力段帧 173/29 全零框天然无判定; 追踪段流派库帧数据 TY1-4=±16×-32 / TY0=±12×-32
		if( actionId == Aids.COMBINE_ATTACK && !isCombineLeader ) return null;
		if( actionId == Aids.COMBINE_FLY ) {
			return { l: x - 16, t: -zPx() - 32, r: x + 16, b: -zPx() };
		}
		if( actionId == Aids.DASH && !holdWeapon && (hasSkill(0x2B) || hasSkill(43)) ) {
			return { l: x - 16, t: -zPx() - 32, r: x + 16, b: -zPx() };
		}
		if( (actionId == Aids.CANNON_FLIGHT || actionId == Aids.CANNON_FLIGHT2) && airborne ) {
			return { l: x - 16, t: -zPx() - 32, r: x + 16, b: -zPx() };
		}
		// 96 爆气 (31744-31755): C 帧停在 F15 无攻击矩形; t60 写 +249=1 必中位 →
		// sub_443B2A L38306 在矩形/纵深判定前直返命中 = 全场必中 (见 fieldHit);
		// 对武器 sub_466BEC 无 +249 旁路 → 保持 null 不打武器
		if( actionId == Aids.STUN_BURST ) return null;
		var f = currentFrame();
		if( f == null ) return null;
		var hb = f.hitBox;
		if( hb.right - hb.left <= 0 ) {
			// 武器矩形回退 (sub_443B2A L38289-38294): 斗士帧攻击矩形全零且持械 (sub_426910) →
			// 改用 WeaponCG 当前姿势帧矩形 (sub_491709 L71352-71388: +20 帧按持械姿势表, 朝向镜像)
			if( holdWeapon && heldWeapon != null ) {
				var pc = f.poseClass;
				if( pc == 0 ) return null; // 姿势类 0 不画武器 (sub_40230C 10188) → 无攻击框
				var wf = kd.core.WeaponEnt.heldFrame(heldWeapon.wtype, pc);
				var wl = kd.res.Assets.weaponCg;
				if( wf <= 0 || wf >= wl.length ) return null;
				var whb = wl[wf].hitBox;
				if( whb.right - whb.left <= 0 ) return null;
				var fl = facing > 0 ? -whb.right : whb.left;
				var fr = facing > 0 ? -whb.left : whb.right;
				// C sub_443B2A L38321-38330: 武器矩形并入武器局部坐标 (即手部锚点 hx/hy)
				var hx = facing > 0 ? -f.handX : f.handX;
				var hy = f.handY;
				return { l: x + hx + fl, t: -zPx() + hy + whb.top, r: x + hx + fr, b: -zPx() + hy + whb.bottom };
			}
			return null;
		}
		var l = facing > 0 ? -hb.right : hb.left;
		var r = facing > 0 ? -hb.left : hb.right;
		return { l: x + l, t: -zPx() + hb.top, r: x + r, b: -zPx() + hb.bottom };
	}

	/** 受击判定框 (帧记录 +80 受击矩形槽, 同 attackBox 镜像规则); 全零矩形 = 无受击框 → null (C 38304 直接不命中) */
	public function hurtBox():Null<{ l:Float, t:Float, r:Float, b:Float }> {
		// +252==0 不可命中期: 73/74 挣脱对入场清零 (40531 受害门); 200 瞬移 t1→0 / t16→1 (L34307-34333)
		if( actionId == Aids.THROWN_B || actionId == Aids.CARRY_RELEASE ) return null;
		if( actionId == Aids.TELEPORT && animTick < 16 ) return null;
		var f = currentFrame();
		if( f == null ) return null;
		var db = f.damageBox;
		if( db.right - db.left <= 0 ) return null;
		var l = facing > 0 ? -db.right : db.left;
		var r = facing > 0 ? -db.left : db.right;
		return { l: x + l, t: -zPx() + db.top, r: x + r, b: -zPx() + db.bottom };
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
		if( specialOverlay && A.specCg[type] != null ) return A.specCg[type];
		return A.baseCg;
	}

	/** 当前帧对应的切片模式表 (必须与 currentLib 同步切换, 否则 tpIndex 错位) */
	public function currentPatterns():Array<kd.parsers.Types.TilePattern> {
		var A = kd.res.Assets;
		if( bossType == 1 ) return A.misuzuTp != null && A.misuzuTp.length > 0 ? A.misuzuTp : A.baseTp;
		if( bossType == 2 ) return A.ddTp != null && A.ddTp.length > 0 ? A.ddTp : A.baseTp;
		if( specialOverlay && A.specTp[type] != null && A.specTp[type].length > 0 ) return A.specTp[type];
		return A.baseTp;
	}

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

	/** Select+C / 被解散: 清 82 抱住或同队举起 +292 */
	public function dissolveCombine() {
		if( actionId == Aids.COMBINE_WAIT || actionId == Aids.COMBINE_ATTACK ) {
			var p = partnerTarget;
			partnerTarget = null;
			isCombineLeader = false;
			combineAura = -1;
			if( p != null ) {
				p.partnerTarget = null;
				p.isCombineLeader = false;
				p.combineAura = -1;
				if( p.actionId == Aids.COMBINE_WAIT || p.actionId == Aids.COMBINE_ATTACK )
					p.setState(Aids.IDLE);
			}
			if( actionId == Aids.COMBINE_WAIT || actionId == Aids.COMBINE_ATTACK )
				setState(Aids.IDLE);
		}
		if( holdPartner != null && holdPartner.team == team ) {
			var v = holdPartner;
			holdPartner = null;
			partnerTarget = null;
			isCombineLeader = false;
			combineAura = -1;
			if( v.carriedBy == this ) {
				v.carriedBy = null;
				v.partnerTarget = null;
				v.setState(Aids.IDLE);
			}
		}
		if( carriedBy != null && carriedBy.team == team ) {
			var c = carriedBy;
			if( c.holdPartner == this ) c.holdPartner = null;
			c.partnerTarget = null;
			c.isCombineLeader = false;
			c.combineAura = -1;
			carriedBy = null;
			partnerTarget = null;
			setState(Aids.IDLE);
		}
	}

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

	/** 出招态入场物理 (C 在分派点/AnimTick==1 写入 +340/+348; 仅 docs 给出显式数值的招式) */
	function applyStrikeEntry(aid:Int) {
		switch( aid ) {
			case Aids.BAKURETSU_KICK: // 146 バクレツキック (0x03): +340=±500, +348=-220, g=20
				velX = 500 * facing;
				velZ = -220;
				gravity = 20;
				airborne = true;
				stateArg0 = 0; // +436=0 (0x92 tick1 块 L29526-29537)
				decX = 0;      // +352=0 (同块)
				// C tick1 SE: 146/147/150 各播 dword_4B9A18=Sliding (L29537/29561/29637); 149 tick1 无 SE;
				// 旧版 Special01/04 系自创, 移除 (KDR 28363+ 核实)
				kd.res.SoundBank.playSe("Sliding");
			case Aids.SPIN_ATTACK: // 147 スピンアタック (0x04): +340=±450, +348=-300, g=20
				velX = 450 * facing;
				velZ = -300;
				gravity = 20;
				airborne = true;
				stateArg0 = 0; // +436=0 (0x93 tick1 块 L29548-29561)
				decX = 0;      // +352=0 (同块)
				kd.res.SoundBank.playSe("Sliding"); // dword_4B9A18 (L29561)
			case Aids.BAKUMA_KICK: // 155 ばくまりゅうじんきゃく (0x0C): +340=±350, +348=-420, g=30
				velX = 350 * facing;
				velZ = -420;
				gravity = 30;
				airborne = true;
				kd.res.SoundBank.playSe("Special02"); // C L29847: AID155 t1 → Special02 (旧版误绑 Special04)
			case Aids.TENSATSU_PUNCH: // 156 てんさつりゅうじんけん (0x0D, t1 L29900-29930):
				// +380=0 上限槽未建模; +372/+376/+344/+352 清零; +257=1 无字段; +213=-1 入场默认;
				// +248=5 走 hitType 表; memset +453/+461 走 isMemsetTick t1
				bufX = 0; bufY = 0; velY = 0; decX = 0;
				velX = 50 * facing - (facing == 0 ? 50 : 0); // +340 = 50×(+424−(+424==0)): f=0 亦 -50
				velZ = -280;                   // +348
				gravity = 30;                  // +360
				airborne = true;
				projAtk = Std.int(punchVal() * 1.5 + punchVal() * jmpVal() / 200); // +240 (29916-29919)
				specialOverlay = false;        // +212=0
				// C L29913: AID156 t1 → Special03 固定 (dword_4B9A40=SE_TABLE[17]), 无 TY 分派
				kd.res.SoundBank.playSe("Special03");
				if( bossType == 2 || bossType == 3 ) { // +188 BO2/3 强化支 (29921-29929)
					velZ = -500;               // +348=-500
					velX *= 4;                 // +340×4 = ±200
					decX = -Std.int(velX / 16);// +352 = −+340/16 = ∓12
					specialOverlay = true;     // +212=1
					addKi(5);                  // sub_4239D3(5) (29928); +452=10 走 cooldownOf(156)
				}
			case Aids.BOMB_PUNCH: // 158 ばくだんパンチ (0x0F): +340=±460, +348=-350, g=30
				velX = 460 * facing;
				velZ = -350;
				gravity = 30;
				airborne = true;
				kd.res.SoundBank.playSe("Special02"); // C L30095: AID158 t1 → Special02 (旧版误绑 Explosion01)
			case Aids.DOUBLE_CHOP: // 159 ダブルチョップ (0x11): C L30284 t1 → Special02
				airborne = true;
				kd.res.SoundBank.playSe("Special02");
			case Aids.BRAIN_CHOP: // 161 のーてんチョップ (0x13): C L30363 t1 → Special02
				airborne = true;
				kd.res.SoundBank.playSe("Special02");
			case Aids.JUMP_GUILLOTINE, Aids.JUMP_ELBOW: // 151/152 提交组 +392=1
				airborne = true;
			case Aids.AIR_VOLLEY: // 157 せんぷうきゃく (0x9D 30024-30080): tick1 vz=-100 g=10
				velZ = -100;
				gravity = 10;
				airborne = true;
			case Aids.HEADBUTT: // 164 ずつきスペシャル (0x16): 继承冲刺速度或 300*facing
				velX = bufX != 0 ? bufX : (300 * facing);
				velZ = 0;
				gravity = 0;
				airborne = false;
				// C L30784: AID164 无入场 Special — 仅 t8 播 Karaburi (tick 处理器), 旧版 Special06 系自创
			case Aids.HUMAN_TORPEDO: // 178 にんげんぎょらい (0x24)
				velX = 150 * facing;
				velZ = -340;
				gravity = 30;
				airborne = true;
			case Aids.SELF_TORPEDO: // 179 じぶんぎょらい (0x25): 下+A
				velX = 400 * facing;
				velZ = 100;
				gravity = 10;
				airborne = true;
			case Aids.YAMADA_FLASH:
				kd.res.SoundBank.playSe("Special14");
				// tick1 sub_464C06(0) (L31494): 场内躺地武器全部吸为悬浮态 — 弹体是实体层驱动非角色动作
				if( battle != null ) battle.yamadaWave(this, 0);
			case Aids.YAMADA_STRIKE:
				kd.res.SoundBank.playSe("Special15");
				// tick1 sub_464C06(1) (L31501): 悬浮武器齐射随机敌人
				if( battle != null ) battle.yamadaWave(this, 1);
			case Aids.TELEPORT: // 200 テレポート (0x48)
				velX = 0; velY = 0; velZ = 0; gravity = 0;
				airborne = false;
				kd.res.SoundBank.playSe("Teleport");
			case Aids.DASH_GRAB: // 167: 提交组 default +392=0 (L12976-12983) — 空中奔跑循环入场同压回地面
				airborne = false;
			case Aids.CHARGE_PUNCH_CHARGE: // 92 ためパンチ蓄力 (L30565: dword_4B9A54 = Special06)
				velX = 0; velY = 0; decX = 0; decY = 0;
				kd.res.SoundBank.playSe("Special06");
			case Aids.AURA_PUNCH_CHARGE: // 91 オーラパンチ蓄力 (L30388: dword_4B9A50 = Special05)
				velX = 0; velY = 0; decX = 0; decY = 0;
				kd.res.SoundBank.playSe("Special05");
			case Aids.POUND_KICK, Aids.POUND_PUNCH, Aids.MOUNT_JUMP: // 132/133/139 跳砸 tick1 (case 0x84/0x85/0x8B 共用体 27362-27428): 清速度 + +348=-420/+360=30, 挥击音
				velX = 0; velY = 0; decX = 0; decY = 0;
				velZ = -420;
				gravity = 30;
				airborne = true;
				stateArg0 = 0;
				kd.res.SoundBank.playSe("Jump"); // dword_4B9A04=SE2 (27388)
			case Aids.HIGH_SPIN_KICK: // 150 ハイスピンキック tick1 (sub_426990:29626-29638): vz -= 700, g = 70
				velZ -= 700;
				gravity = 70;
				airborne = true;
				stateArg0 = 0;
				kd.res.SoundBank.playSe("Sliding"); // C L29637 tick1 → dword_4B9A18 (旧版 Special01 系自创, 移除)
			case Aids.TORNADO_ATTACK: // 149 トルネードアタック tick1 (sub_426990:29596-29621): vz = -400, g = 20
				velZ = -400;
				gravity = 20;
				airborne = true;
				stateArg0 = 0;
				// C 片3 无 SE (旧版 Special01 系自创)
			case Aids.RUN_RUSH: // 165 ラッシュ (0x17): C t1 → Special08
				kd.res.SoundBank.playSe("Special08");
			case Aids.UPDOWN_KICK: // 177 アップダウンキック (0x23): C t1 → Special16
				kd.res.SoundBank.playSe("Special16");
			case Aids.AIR_KICK, Aids.AIR_PUNCH, Aids.AIR_KICK_DASH, Aids.AIR_PUNCH_DASH:
				// C sub_409273 L12859-12891: 127/128/129/130 入场写 +392=1, 不改 +348/+360。
				// 129/130 无计时出口, 若 +392 被清而 AID 仍留空中踢/拳 → 贴地永卡飞踢姿。
				airborne = true;
			case Aids.RUN_KICK: // 125 (27003-27152): tick1 +240=腿+腿×敏/200(BO2/3 → +248=0+ax/ay×2);
				//   TY0/1/2/4 帧梯+Sliding+t>30→4; TY3 柔道 (27084-27099) vz=-400/g30 低跳滑行踢
				kd.res.SoundBank.playSe(type == 3 ? "Karaburi" : "Sliding"); // TY3=4B9A08 (27085), 余=4B9A18
				if( type == 3 ) {
					velZ = -400; // +348=-400
					gravity = 30;  // +360=30
					airborne = true; // +392=1
					decX = 0;      // +352=0
					decY = 0;      // +356=0
					++airJumpCt;   // +238++: 滑踢自身耗一段跳计数 (27094)
					// +400: 默认 0 — 仅 ++238≤1 && 技0x86(くうちゅうさっぽう) 回写 1 (27095-27098)
					stateArg2 = (airJumpCt <= 1 && hasSkill(0x86)) ? 1 : 0;
				}
			case Aids.RUN_ROLL_CRASH: { // 187 冲刺翻滚撞墙 (0xBB L33135-33168): 提交组 +392=1 (L12885);
				//   tick1 memset +453/+461、+352=0、+348=-500-+436(|2·+372|<|+348| 时钳 -|2·+372|)、+360=30
				var vz = -500 - stateArg0;
				var vx2 = velX < 0 ? -2 * velX : 2 * velX;
				if( vx2 < -vz ) vz = -vx2;
				velZ = vz;
				gravity = 30;
				decX = 0;
				airborne = true;
				if( battle != null ) battle.clearHitMarks(this);
			}
			case Aids.RYUBI_KICK: // 154 りゅうびらんぷうきゃく (0x0B): 空中低重力滞空旋风 (29759-29825)
				velX = 0;
				velY = 0;
				decX = 0;
				decY = 0;
				velZ = -100;
				gravity = 5;
				airborne = true;
				kd.res.SoundBank.playSe("Special01");
			case Aids.COMBINE_WAIT: // 82 合体待机入场
				velX = velY = velZ = 0;
				decX = decY = 0;
				airborne = false;
				// 82 tick1: 仅领队建气场特效槽 (sub_4211F5 L15618, 伙伴经 SetOwningNode 共享同槽);
				// 步进 = 15+5×(+325/3) — 合体成功次数越多振荡越快 (L22645-22651)
				if( isCombineLeader ) {
					combineAura = 0;
					combineAuraDir = 1;
					combineAuraStep = 15 + 5 * Std.int(combineCount / 3);
				}
			case Aids.COMBINE_FLY: // 84 入场 tick1 (sub_426990 L28260-28286): 全重写 — 下坠 +400、无重力、+436=-1
				velX = velY = velZ = 0;
				decX = decY = 0;
				bufX = bufY = 0;
				velZ = 400;
				gravity = 0;
				airborne = true;
				stateArg0 = -1;
				combineCount++; // +325++ (L28285)
				noGuard = true; // +255=0 不可防御 (L28272)
				// memset +453/+461 (L28281-28282): 选敌前清命中槽 — 入场前刚被打过的敌人仍可被 +312 选中
				if( battle != null ) battle.clearHitMarks(this);
				var tgt = battle != null ? battle.pickCombineTarget(this) : null; // +312=sub_466127 随机合格敌
				combineTarget = tgt;
				if( tgt != null ) tgt.combineTargetMark = true;
			case Aids.COMBINE_ATTACK: // 85 合体攻击入场 (L28305-28313): 无敌 + 前冲 ±700 +436=0 +325++
				velX = velY = velZ = 0;
				decX = decY = 0;
				airborne = false;
				invuln = 300; // +177=1 蓄力+追踪全程无敌, 出口清 (L28597-28607)
				invulnBlink = false; // 85 无敌不闪 (C 仅生成保护期/道具15 写 +176)
				combineHidden = false;
				stateArg0 = 0; // +436: 首落后 =1 才启用 z 追踪 (L28579-28585)
				combineCount++;
				if( isCombineLeader ) kd.res.SoundBank.playSe("Sliding"); // 仅领队 t1 Sliding (dword_4B9A18)
				wx += 700 * facing; // t1 +328±700 前冲 (L28308)
		}
	}

	/**
	 * 抓握方位置同步 (sub_4126CE 16823-16849 三轴强制):
	 * 57/58 链 (59/60) 走持久拖挂约束 (攻方在关键 tick 经 dragTo 写入, 偏移随攻方朝向翻转,
	 * z 负 = 高于攻方 — 58 TY1/TY2 举头顶即 dz=-24); 52 链 (54/55) 为固定 ±16px 抱持。
	 * x/y 钉位经 moveAxisX/moveAxisY 推进 — C 约束写的是「目标位−当前位」位移速度,
	 * 走同一逐像素碰撞管线, 墙/高坎会拦 (直写坐标会把受害瞬移进墙里卡死)。
	 */
	public function syncHeld(st:kd.stage.StageMap) {
		if( heldBy == null ) return;
		if( actionId == Aids.VICTIM_SCREW || actionId == Aids.VICTIM_FACE_GRAB ) return; // 110/116 自管位移
		var h = heldBy;
		dispX = h.dispX; // 被持者镜头贡献随攻方 (C L18247 同步 +388)
		var fdir = h.facing > 0 ? 1 : -1;
		if( actionId == Aids.HELD_AIR && h.bossType == 1 ) return; // 美铃骑乘: 位置由 59 脚本每 tick 自同步 (14163-14227)
		if( actionId == Aids.HELD_FRONT2 || actionId == Aids.HELD_BACK2 ) {
			// 54/55 固定抱持 (C 52/53 每 tick 重写约束 (1,-16,1,0,0,0), 不消费残留约束):
			// 掠过 conMask 支 — 57/58 链遗留的旧约束不得劫持 54/55 定位 (错位根因之一), 直接清
			conMask = 0; conX = conY = conZ = 0;
			var tx = h.wx + fdir * 1600;
			if( tx != wx ) moveAxisX(st, tx - wx);
			if( actionId == Aids.HELD_BACK2 ) facing = fdir; // 55 朝向每 tick 同步持人者 (15712); 54 朝向永不改
			if( wy != h.wy ) moveAxisY(st, h.wy - wy);
			wz = h.wz; // 复刻近似: 52/53 约束无 z 对 (z 自由+重力), 地形起伏下钉持人者高更稳
			velX = velY = velZ = 0;
			bufX = bufY = 0;
			decX = decY = 0;
			return;
		}
		if( conMask != 0 ) {
			// C 公式: +372 = 100×((攻+424==0)-(攻+424!=0))×off + 攻坐标 - 我坐标 (16824-16846)
			var flip = h.facing < 0 ? 1 : -1; // +424: 0=左 → 正偏移系数
			if( (conMask & 1) != 0 ) {
				var tx = h.wx + flip * conX * 100;
				if( tx != wx ) moveAxisX(st, tx - wx);
			}
			if( (conMask & 2) != 0 ) {
				var ty = h.wy + conY * 100;
				if( ty != wy ) moveAxisY(st, ty - wy);
			}
			if( (conMask & 4) != 0 ) {
				wz = h.wz + conZ * 100;
				velZ = 0; gravity = 0; // z 吸附: 高度定死 (C z 约束写 +348 修正等价)
			}
			velX = velY = 0; // C 清 +340/+352/+364 衰减系; +348 不清 — 111/115 z 自由积分
			bufX = bufY = 0;
			decX = decY = 0;
			return;
		}
		if( actionId == Aids.HELD_GROUND && stateArg2 != 0 ) return; // 60 已脱约束 (tick35 清约束后): 自由飞, 不再贴回攻方
		var tx2:Int;
		if( actionId == Aids.HELD_GROUND ) {
			// 60 背后持: 攻方身后 16px, 朝向同攻方 (约束未写入时的抓取初始相对位)
			tx2 = h.wx - fdir * 1600;
			facing = fdir;
		} else {
			// 59/54/55: 攻方身前 16px; 朝向: 59 面对面; 54 仅持人者体格1 转面对面 (sub_412502); 55 保持
			tx2 = h.wx + fdir * 1600;
			if( actionId == Aids.HELD_AIR || (actionId == Aids.HELD_FRONT2 && h.bossType == 1) ) facing = -fdir;
		}
		if( tx2 != wx ) moveAxisX(st, tx2 - wx);
		if( wy != h.wy ) moveAxisY(st, h.wy - wy);
		wz = h.wz;
		airborne = false;
		velX = velY = velZ = 0;
		bufX = bufY = 0;
	}
}
