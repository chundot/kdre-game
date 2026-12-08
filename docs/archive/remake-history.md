# 复刻实现与原版对照记录

以下是从 kdre 迁入的开发记录。文中的行号对应[原版反编译文件](https://github.com/chundot/kdre/blob/575631bc54984f8e63a73bf213f257d7a747f5ae/KD/KD.exe.c)，测试脚本和历史命令使用当时的目录结构。当前构建与验证步骤见[项目 README](../README.md)。

## 场景4 地雷一次性 / かちぬき UI 与规则接线（2026-09）

- **地雷（Stage04）**：v0 raw terrain 3/4 → DF 2/3（Explosion01、base 40、flags 5/9），BOMB 物件 32×8 纯视觉。`applyDamageFloor` 末尾 `flags&0xC` → `StageMap.consumeSparkStrip` 清成对伤害线 + `StageVm.hideType1InStrip` 藏 BOMB + `Battle.startFloorFlash` 320×176 白/黑。不再反复触发；不写 terrain 5/6、不用 Effect01。
- **かちぬき（复刻 mode 3 = C +116==4）**：Tag 相位 10→11（tile 9,10,21,10 四项：出发/合体/友伤/所属チーム），≥2P 才进相位 12；Single 仍直进组队。相位 11 行 0→`beginKnockout` 组队、行 1/2 确认无操作（开关只走 ←/→，C `sub_480227` button0 仅响铃）、行 3→相位 12 玩家→队自由分配（每队 ≤ tag 槽数 2）。`beginKnockout` 把 UseItem/武器数/地形伤/即死/合体/友伤写入 `Config`。掉落 `noHeavy` 对 mode 3 半数剔 8..14。调色板按 `rosterTeams` 队伍桶。
- **计分 = `sub_4234E6` 完整移植**（`Fighter.addScore`）：受害 −d / 攻击 +d（`recordDamage(d, from)`；地形伤害无 from 仅扣分；格挡 chip 不经此路）；`scoreAcc`(+584) 每 ±50 → `score`(+580)/`scoreDelta`(+588) 各 ±1，首段 +v/10；`scoreChain`(+593)/`scoreChainSum`(+594) 衰减器 + `scoreChainTimer`(+592)=60；`scoreRate`(+596)=|chain·sum|+30 每 tick −1 归零清链；+588 每 tick 清零。
- **そくしちけい = `Config.deathTerrainMode` 三态**（`byte_4B99E0`，地形消费者统一；旧 Bool `deathTerrain` 保留为 0↔非0 代理）：0 坠坑即死 / 1 安全格重生 / 2 重生 + score−5（故事模式旧"扣属性"系误读已删；[Config] 默认 1、[KKConfig] 默认 0）。正常故事战斗使用本场Battle覆盖值0/1，由StoryData.instantKillGround映射，不改全局Config。
- **HUD**：≤4 恒显 `%3d`+点 @(xLeft+14,v28+34)；>4 `scoreView`(+2504战斗暂停，任一人类Start翻转+Click并同步BGM，暂停Select单步) 时得分 @(xLeft+33,v28+14) 顶替名次/血条，否则得分随名次行；`showPoint`(+2372) → +588 非 0 存低字节+60 帧计时显示 %2d（>4 带 α0.2 黑底），变动 tick 且 !scoreView 播 Cursour。
- **多人类**：`configureControllers` 按 `byte_4B9988` 双槽制（队槽0=controller、槽1=controller2，pad 表 4 组截断）；`KnockoutLineupState` 各人类队独立 `PlayerInput` 逐槽选人（B 撤销上一槽/空槽退回选场）；`buildBattleRoster` 槽位→pad 映射。
- **CheerGirl 注入**（`CheerGirlData.txt` 解析 → `Assets.cheerGirls`）：`applyCheerGirl` 在 `applyFightType` 后套 10 项状态（含特技 2 上轮名次修正，HP 项 idx0 ×5）+ `spMoves` 授技（≤3 去重）；特技 1 → `applyPlacement` 得点 ×1.2/×0.8；特技 3 → `recoverMembers` ±32。
- **结果演示**：`KnockoutRoundResultState` = `DemoPlayer("KK_Result1")` 底图+应援 girl（`setActorBody` 灌 `CheerGirl_Body`+队桶 `CheerGirl_Palette{team+1}`+`CheerGirl_Face`，`commandLabel` 按名次跳 *1st/*2nd/*3rd/#BIRI，MES 台词），每 60 tick 揭一名次，BGM `CheerGirls.wav`；`KnockoutFinalState` 相位0 = 状态25 表彰式（`KK_Result2.bmp` 绿板 + 五奖 `computeAwards`：候补战绩 cumScore/best/worst/pickups/matches 由 `recordRound` 按 L41233-72 写回且队分吸收运行累计；逐项 4×60 tick 奖名→队/成员→入账→空拍、第3项无 whistle、打字机横幅、帧260 `KK_Result1` 一声+帧500 `KK_Result2` 循环；奖名文案为近似值——原串仅存 exe 数据段）；相位1 = `DemoPlayer("KK_Result3")` 领奖台（名次 4→1 逐段揭晓，前3名队演员 #2/#3/#4 灌 `KK_Result3_Body{girl.face}`+队桶调色板 → *3rd/*2nd/*1st），`allowSkip=false` 节奏由状态驱动。
- **BGM 接线**（按 C init 订正）：状态22/21 沿用 Menu.wav（init 无 BGM 调用）；状态23 编成 = `undoukai_charsel.wav`；状态24 = `CheerGirls.wav`；状态25 内帧260 `KK_Result1` + 帧500 `KK_Result2`；状态26 不换曲；状态27 `KK_End.wav`。
- **场地计划**：Start 未选满 → `Std.random(14)` 填 0..13（0=ランダム 当场再抽）、上下 ×10、光标 `>>`、locked=0 不回组队。

## 场景2 右侧电网 Obj（2026-09）

对照 C `sub_49D318` / `Stage02_Obj.txt` / `sub_48D421`。

- **读取**：`EntryPat, 0,0,32,152,-1,-1` → 6 token 入槽，`num=-1` 按 `(bmpH/h)*(bmpW/w)` 行优先展开。BMP 192×152 得 6 帧一行。PUT `0,312, 0, 0,*RIGHT` 分词为 x=312，与左柱 24 对称贴在 368px 场的电网墙上。
- **右柱错误**：C `*RIGHT` 走切片 3/4/5（BMP 已是 0/1/2 的水平镜像），不置 `+52`。复刻对名字含 `RIGHT` 强制 `scaleX=-1`，把已朝右的电弧再翻一次。现仅 opcode 12 写入的 `animFlips` / 运行时 `flipX` 才镜像（Stage13 `*LAVA_R/*RIGHT1` 脚本里有 `12,0,0,3`，不受影响）。
- 验证：BatchFix 78 parseObj 24/312 + VM 右柱帧 3..5 且 flipX=0。

---

## 武器开局贴地 / 投掷停转 / 掉落弹跳（2026-09）

对照 C `sub_490BDC` / `sub_495368` / `sub_494979`。

- **开局坠落高度**：`fall=1` → `z=−100×地面高`、state0 **贴地 0 px**，不是天降。`spawnInitial` 曾误写成 FLY / z=−24000 / az=30（那是重生 state6）。重生仍 z=−24000、+172=1、+168=0，落地走弹跳链。
- **投掷落地永滚**：type2/3/13 弹 3 后 C **留 state2** 置 +76=1；复刻切 ROLL 会清 phase，摩擦门 `phase>160` 重计 160 tick 全速滚。现留 FLY，phase 接续，摩擦立刻生效。弹 3 已有 +76 或 vx==0 → 躺地。
- **掉落回弹**：C 掉落 state3、+172=1、az=30、不写 z（手高直落），落地与投掷同一弹跳链。type2/13 预置 +76=3、type3 +76=4 → 弹后躺地不转持续滚。删轮胎撞 terrain1 保速反弹（会永滚）；撞墙统一 `knockBounce`。
- 验证：`WeaponFlowTest` spawn 贴地、roll 场内停转、drop 弹后躺地、tireWall 停转；BatchFix 71 开局 LIE。

---

## 武器闪光橙黄 / 开局不天降（2026-09）

对照 C `sub_490D23` L71118-71154 / `sub_49F638` L77158-77175 / `sub_490BDC` L70993-71026。

- **闪光色**：C 是 16-bit blit 色调，填充 **5-bit RGB (31,15,0) ≈ (255,125,0) 橙**。`+71==2`（大炸弹引信，含被持 state1）恒 mode4 实心橙剪影；`+71==1`（シュート 173/180/183-198，不含 171/172）按全局战斗帧 `(tick>>1)%4` 循环 原色 → 实心橙 → 加橙 → 混橙，每相 2 tick。影子不闪。Heaps 必须 `Bitmap.color.set(...)` 改原 Vector4，mode4 走 `colorMatrix.colorSet(0xFF7D00)` 替换 RGB；`b.color = 共享向量` 换引用后仍按构造时的 (1,1,1,1) 上传，`colorAdd` 叠在原图上变成加白。开局/未投出 fuse=0 的 type13 不闪（C `+84=-1`）。
- **开局掉落**：PC `fall=1` 是贴地躺地（state0、z=−地面、az=0），READY 期间也不抬起。天降弹跳只在全槽丢失后的重生 state6（z=−24000、+16=2、+172=1）。FC/SFC 或旧复刻误用重生路径才会开局下雨。
- **CPU 奔跑朝向**：C AI 只写虚拟摇杆、不写 +424；AID 10/11 时 +412=0 朝向锁定。冲过目标只反向推杆进急停 11，禁止 `facing=toward`（否则维持支 `velX=run×facing` 瞬时反向满速）。纵向 |Δy|>5px 才写 ↑↓。**纵深优先**：C 19400 在 `|Δy|≥5px` 时不写近距 +141，19476 仅 `|Δx|>24px`（或格子走/Δz<−8px）才补 X。复刻 `shouldSteerX`：向上/下对齐且横向 ≤24px 时松开左右，避免走速过冲导致 sign(Δx) 左右抖动；奔跑未冲过时也不因 |Δx|<10 急停。**近身死区（无推挤对照补丁）**：C 19400 在 `|Δy|<5px` 且 `|Δx|<24px` 且 `|Δz|<16px` 写 +141；19432 `|Δx|<4px` 写反向。复刻无角色推挤会穿过 x=0，纵深已齐且 `|Δx|<10px` 停左右、不写 facing（不是 C 另有一套 +424 写入）；10px 外出拳/踢/A+C 仍面向目标。`targetReaction` 对 44/45/48 的 24×12 压制窗同样不在死区内按 sign(Δx) 翻面。**模式 3 捡武器**：C 每 150..449 tick 以攻击性%掷骰才尝试捡，不是见武器就捡。复刻同样掷骰，命中后锁定该长节拍；近身站立对手（<48px）或武器更远 >24px 时先打。导航不 dashed；`|Δx|>800` 才写左右（C 19466），纵深未齐且 `|Δx|≤24px` 只走 ↑↓、不改 facing（走速过冲会左右翻面）；奔跑中改按 C 拾取并在冲过/进窗/纵深优先时急停；对峙/倒地反应在捡取中跳过。**高台寻路**：C 19539 探测自身前方（+速度+4px×摇杆）地面高差 8..32px 才 A+B，模式 3 的 Δz 只转向不跳。复刻已接网格（`buildGrid`/`pathStep`）：8×8px 出口位 + 跳链 + 每 tick BFS 首步转向点接管 X/Y 摇杆；`ledgeStepVec` 按摇杆二维向量探 4/8px 台阶（含对角/纯纵向），首步跳链或实台阶满跳登台；台阶上限寻路时按 `pfApex`（≤跳高天花板即网格可达边）、无路径回退 32px；寻路可达时路径首步是台阶即跳、不限距目标 120/90px，高差本身不再对墙连跳，`wp==null` 不可达才回退 `isTargetHigher`；远距冲刺攻击沿转向点 `sToward`（不直冲墙/传送格），卡住脱困按转向点推杆/跳链；捡取中不关卡住跳、不清满跳按住，避免顶着高地块墙壁空走。

---

## 出招分派 / 技能状态体按 C 修复（2026-09）

按审计顺序：先 128 升级 + 跳型/0x11 + 157 + 160 出口 + 125 TY3，再蓄力消费、多段清槽、拦冲刺骑乘。

### ① LABEL_608 与跳型
- `punchLabel608`：树结果为 124 **或 128** 才升级 `+476`→163 / 特技2→145 / 0x2F→182 / 0x12→160（`sub_402C05` L11186-11204）。空中 128 不再漏升级。
- `jumpType`（+236）：起跳写入 1=垂直 / 2=带横 / 3=助跑。0x11→159 仅 `(AID7 且跳型2) 或 AID8`；0x13→161 仅 AID7 跳型1；下落 50/51 只走 128 再 LABEL_608。
- `storedChargeLevel` 从拳树最前挪到 LABEL_608；91 按 C 不写 +476（防 C 只取消、不存档打 162）。跑/空中 A 不再被存档蓄力吞掉。

### ② 157 / 160 / 125 TY3
- 157：入场 `vz=-100/g=10`，`(tick-1)%3==0` 清槽，tick≥30→50 且 g=30；伤害 `kick/2+kick×jmp/200`。落地走 HIT2 组。
- 160：`transitionTick=13`（air?50:3），`(tick-1)%4==0` 清槽。
- 125 TY3：`velZ=-400`（原 -240）。

### ③ 多段 memset 与拦冲刺
- `isMemsetTick`：145 TY1 仅 4/11/18；148 `%8`；157 每 3t；160/168 每 4t；177 每 6t。
- `findDashIntercept`（`sub_446D6F` L39471-39595）：待机/走、地面、对向冲刺/痉挛/滚动体；wz 相等；|Δwy|≤500；x 按目标帧框前伸后比流派射程（TY0=2400…TY4=3600）；无队伍过滤。成功 57/+258=1，同拍 `throwSkillReplace` 配对受害。

验证：`StatePhysicsTest.testSkillDispatchFixes`。

### ④ 专用投 103–108、变身 95、176、CPU 超必杀、0x8B +608
- `throwSkillReplace`：0x37 おんそくなげ→103/117、0x38 だぶるすくりゅー→104/118、0x39 ごーじゃすぱんち→105/119、0x3A ころころどん→106/120、0x3B すーぱーげんこつ→107/121、0x47→108/122。シュート 0x31..0x34 不在此块。103–107 按 C 逐 tick（`sub_426990` `'g'..'k'` / `'u'..'x'` / `0x79`）：103/104 用 `sub_422B5C` 世界吸附（分段 ox/oz），105 无吸附、119 约束 (1,0,1,0,0,0) 自跳，106 攻前冲受害约束前 16px，107 攻骑受害 (1,0,1,0,1,−20)。伤害点：117 t16、118 t61、119 t57+首触、107 t6/16/26/36/46/56 削 + t86 全额。落地：117→44/45、104→13 / 118→44、119 弹跳族、120 贴地保持、107 默认 13、121 t108→44。108 同 93 链 tick16 跳 / 36 释放 → 122 → 169。
- 95：空中下+A∧B+(0x26 或已变身) → tick1 翻转 `morphOn`（=C +524）：变向拷 `Battle.findMorphTarget`（=sub_46588C，随机存活非己非 Boss 槽，可同队）的**属性+faceId**（+190/+192/+498/+200/+502..518；**不拷 type=+195**），还原向回写 morph\* 备份；双向 `brain.initPersonality()`（=sub_41F712）；本体渲染随 `faceId`（BattleScene 每帧同步 sp.faceId），HUD 用 `hudFaceId()`=morphFace（=C sub_420F74 的 +528 支）；tick≥8 回 50/3；变身期 0x26 失效；`setChar` 清 morphOn（=C 角色重置清 +524）。
- 176：特技 0x22 下双击进 94（闪光，无计时出口），tick>60 转 176，再 `tick>21` → air?50:3。
- CPU BO2/3 且 `ki≥100` 近距可发 204/205/206；入场 `aid>203` 已 −100 气。
- 0x8B GETUP tick1 按住 C：`overlayFrame`=躺姿帧并立刻待机；离待机清；IDLE 叠该帧。纵向双击先 131 再 177。126 TY1 tick10 memset。151/152 入场 `airborne=true`。

---

## Stage 读档 / 物件 VM 按 C 四步修复（2026-09）

按审计顺序落地。验证：`haxe project.hxml` 零警告；`?autotest=1` BatchFix 255/255、STATEPHYS、WeaponFlow、AUTOTEST PASS。

### ① parseObj
- `*LABEL` / `*this±n` / `*NAME±n` 二次扫描编译为 `targetPC`（`sub_485ED0`）。
- 行内 `//` 截断（`sub_482FAA`）。
- `#SOUND` 槽表 `sounds[{id,path}]`；opcode 16 `ch==1` 按 seNo 索引，`ch==0` 走系统 SE 表（52=`Bound06`）。
- `EntryPat` token4 `transp`：`-1` 不透明图集，否则色键索引（`sub_49D318` L76192）；展开按 `srcX+w·col < bmpW` 换行，`w/h==-1` 取整图。

### ② 战斗装载
- `StartPos` → `initCamera` 焦点 `+312`，scroll=`StartPos−160`（Stage05=304、Stage06=320）；未写则 `W/2`。
- `StartLine` 三元组覆写 `rowYPx` 行 0/1/2（Stage07=`48,48,16`）。
- 去掉 Game 对 9/10 BGM 硬编码；默认 `StageXX.wav`，`#INIT BgmFileName` 在 `setupObjs` 覆写。

### ③ Opcode 40 prop 4/5
- `-1,-1` 用上次 opcode 41 选区；否则单格。`isRel==1` 累加。prop 4=`cell.vx`、5=`cell.vy`。
- 删除 `stage10Cycle` / `stage10Dynamic`。Stage10 `*MAIN/*ADD/*DEC` 由 VM 驱动 1440 tick 变速皮带。

### ④ Opcode 17/23/3 + 全关 VM 位姿
- 3：`(op,val)×6` 轴序 vx..az。op 0=跳过 / 1=写 / 2=`*val/100` / 3=加 / 4=`*=` / 5=写且 flipX 时 vx/ax 取负。每 tick `pos+=vel; vel+=acc`（速度 ×100，坐标像素）。
- 17 GOTO（标签 PC 或 `v7`）；23 IF（0== … 5>=）；31 flipX/Y/Z（L_INIT `31,1` / R_INIT `31,0` 供 op5 朝向）。
- `tickObjs` 所有关卡用 VM `currentPat`/坐标/翻转。

### ⑤ Opcode 4 碰撞跳表（2026-09）
- 解析：`*LABEL` 全部写入对应 `args[]` PC（不再只留最后一个 `targetLabel`）。
- 登记槽 1..7；`4, 3, -1` 卸贯通球命中跳。
- 积分后扫地形槽（出界/落地/墙）；`tickStageAttackBoxes` 命中后跳槽 3。
- 去掉 Stage12 工厂球 WeaponEnt 平行渲染与 `tickBattle` 里的 `tickStage12Balls` 调用。
- **命中结算走 407756**（不再 `hp-=`）：`lastDamage`+`onHurt` 弹伤害数字；hitType 2→AID34 / 15→AID20；a4=0 直读、否则 `4*atk/def`；`reactTo forceState`（倒地击飞）。Opcode 42 subCmd1/3 属性可早于开盒。
- **2.5D 混排键 = VM live `PosY`**（`depthY()`），不再用 PUT 静态 `inst.y` 或工厂球 WeaponEnt 回查——Stage12 球 PUT y=0 不再永远被角色挡住。

### 仍未动
- Opcode 2 震屏、#STRING 表。伤害线 flags&0xC 已接（清条带 + 藏 type=1 + 白闪）。
- `tickStage12Balls` 函数仍留在 Battle.hx 供旧测试直接调用，战斗主循环不再走。

**2026-09 IDA 9.3 hexrays 全函数画像重审计（1540 函数，REA→IDA MCP 链）**

旧记核销（代码已实装，勿再查）：武器出现率 `weaponPoints` 已由 `WeaponEnt.rollType()` 140 点权重抽取消费（同 `sub_4950AF`）；BGM 循环点已实现（`SoundBank.LOOP_MS` + onEnd 回跳）；AID200 瞬移落点已实现 `sub_42532C` 螺旋搜索（`Battle.teleportFindCell`）；`BlackHoleType` 三模式已接；F3/F4 Replay 二进制兼容已通；KD.ini 读写兼容已通。`Config.hx` 头部「未实装」注释系陈旧。
真剩余修复轮（已落地）：① 手柄输入已接——`PlayerInput.sample()` 按 `Config.initDevices[idx]≥0` 走 `navigator.getGamepads()` 轮询，`joyBindings` 11 路逐项求值（轴码 -1..-4=Y±/X±、阈值 ±0.5=C 量程外四分之一；按钮号≥0；`evalJoyBound` 纯函数可注入测试），Trigger4/5 合键与键盘支同式；`UiInput` 菜单同路由、`ConfigState` 支持设备选择与按键捕获；手柄缺席时每 tick 回退键盘（C 为初始化回退+运行时冻结末次采样，复刻取实时回退系有意选择）；② `maxFricA` 已接——`StageMapData.maxFricA`=加载期 max(格 frictionA)，`CpuBrain.mapFricA()` 供追击/冲刺门 ×mf/50（语义=AI 步长系数，非投掷初速）；③ cmd27 已按 `sub_4419F6`/`sub_441DB3` 还原——age -1 入场预跑一拍、type1/17/18/19/20 + 文字条 2..16 per-type 生命周期与渲染复用 `BattleScene` Effect01 格表，坐标修正为 `x/100,y/100` 不减 z（type17 无主即死）；④ 57/58 冷却近似清除（受害侧 59/60 定时脚本本已忠实），145 memset 按 TY1{4,11,18}/TY4{4,10,16}/持械 (t-4)%6/其他 %4 分道；⑤ `sub_420FA1` 语义勘误——实为合体 QTE 时窗谓词（气场相位∈[130,270]），已实现「举着同队队友→时窗内 5%/tick 按 A」（C L18832-18850）；旧「走近解救」支保留为复刻补充行为；⑥ terrain10=#ETCDATA 链残差补齐——触发须 terrain==10 且脚底到格面（C `-v100<=+336`，落地拍即可）、踩中即释放持人（+304 链）、显式槽越界不传送（C 返 0）、exitSel 0→rand%2+1、≥3→仅传送不改动作；落穴重生改 `pitRespawnCell`（x 限屏带 cameraX+8+rand%303、y 全纵深、拒绝采样至可走、wz=本格地面上方 176px、保动作保速度，原 randomGroundCell 对应 sub_4654DA 通用变体）。手部锚点/かちぬき相位经查证早已实装，仅陈旧注释已更正。
仍近似/未接：Opcode 2 震屏、#STRING 表、type12 球掷出特例/矢量反射 a2=0（C a2 本为未初始化 FPU 值，取 0 属合理选择）、武器摩擦门 v57→terrainType==0 近似、队友走近解救为复刻补充（C 无此 AI 支）、拔手柄冻结末次采样未复刻（有意）。

---

## 状态机 / 物理 / 伤害五项按 C 修复（2026-09，审计落地）

按优先级实装审计五项。验证：`StatePhysicsTest.testAuditFixes` + 既有落地取消/举人回归。

### ① 落地滑步 + 空中 ±3
- `landDispatch` default 只清 ax/ay/vz/az，保留 velX/velY；`conMask!=0` 贴地保持当前 AID（sub_4126CE L17811-17828 / sub_426170）。
- 7/8 `airControlLite`：`velX/velY += 3×输入`（C L11476-11479 +372 持久速度，不再进当 tick buf）。
- 起跳 `+372 += +364` 传送带继承（L10989-10992）。

### ② +254 + 防御 getter
- `Fighter.dmgMode`（+254）：tick1 默认 0；169/85→1（防御/2）；140/141/88→2（不除防）。`computeDamage` 按 C L40604-40611。
- `defenseStat` 走 `defVal()`（0x83/0x8C）；倒地 44–47 被 148 打 ×125%、177 ×200%。
- `lowHpMul` 中间档改为 140/130/120。140/141 攻击力 16；167 用 `lv+敏/3+6×(敏−80)`。

### ③ 技能替换投
- `throwSkillReplace`：0x37→57/59，0x38–0x3B/0x47→93/111（*シュート 与 93 同链）。
- `grab`：美铃体格1 不走背后 58；体格 2/3 的 57/58→99/113。

### ④ 走跑跳 getter + 台阶分档
- `walkV`/`runV`/`jumpVz` 用 `aglVal()`/`jmpVal()`（0x84 跑、0x86 跳、0x8C 水）。
- `moveAxisX`：平坎 4px（`STEP_TOL`），目标格 `slope!=0` 才 12px；空中仍 0。

### ⑤ 167 / 177 / 0xA 空防 / +608 取消 / 拾取续跑
- 奔跑中双击 + 0x19 + 锚点 → 167（tick1 贴身侧 50px，tick2 起 velX=±100）。
- 下双击 + 0x23 → 177。
- 0xA 空中可进 77；帧 空中 F238 / 0xA F68 / 否则 F61。
- `overlayFrame`（+608）+ HIT2 `animTick>=2` 为 v12 取消窗。
- 27/28 tick≥12 → `dashFlag?RUN:IDLE`，不再清 +237。

### 仍在的缺口
- 57 TY4/火花等效果近似；+213/+244/+253 命中演出参数未建模；200 落点用方向偏移近似（C `sub_42526D` 螺旋搜格）；+257 命中帧阶段以攻击框活动等价。（2026-10 核销：90/93/101 +242 压缩、61 撞人、生存 CPU `sub_426250`、+178 传送带门、反弹族、冰面急停、94/95/96/102 均已落地）

---

## 战斗手感、双龙技能、蓄力机制与 AI 行为优化（2026-09，第六轮）

用户六项反馈：
① 冲刺攻击碰到场景 1 弹性擂台不反弹；
② 落地 A/B 指令判定问题（冲刺跳跃落地无法触发）；
③ 龙一旋风腿（竜尾嵐風脚 154）参考 C 代码重构；
④ 将人举起时冲刺丢人使出了冲刺攻击；
⑤ 蓄力相关攻击特效缺失、满蓄未自动释放、格挡未保存蓄力状态；
⑥ CPU 在弹性擂台反弹后反复震荡卡住，以及冲刺攻击倒地敌人途中不自然 X 翻转。

### ① 场景 1 弹性擂台反弹（sub_4126CE:17240-17247）
- **逆向发现**：原版在碰到 `terrain == 1`（擂台围绳）时，对 Action 10 (奔跑)、125 (冲刺踢)、126 (冲刺拳)、135 (痉挛)、89 (短痉挛)、187 (滚轮) 执行围绳弹性反弹（`facing = -facing; velX = -velX; decX = -decX; bounceStunTimer = 15;`）。
- **根因**：原复刻版在 `tileBlockHit` 和 `edgeDispatch` 中设置了 `!airborne` 门控，而 Action 125 冲刺踢起跳为低跳（`airborne == true`），导致冲刺攻击无法反弹。
- **修复**：放行 125/126/135/89/187 的弹性反弹判定，撞绳时自动反转 facing/velX 并施加 15 ticks 反弹保护。

### ② 落地 A/B 必杀技取消（sub_402C05:11108-11156, sub_4126CE:17794-17811）
- **逆向发现**：普通跳（7）与助跑冲刺跳（8）落地均统一进入 Action 13（`Aids.HIT2` 落地蹲姿硬直 6 ticks）。原版在 `animTick >= 2` 窗口内检测的是 `+230/+231` 计数器在 1~4 ticks 范围内的按键缓冲。
- **根因**：复刻版原先使用单帧 `pressedA/pressedB`，若玩家在着地第 1 tick 按键，到第 2 tick 判定窗时边沿按键已被重置清除，导致落地必杀极难按出。
- **修复**：在 `Fighter.tick()` 的 `case Aids.HIT2` 中接入 `pressA = input.pressedA || input.recentA; pressB = input.pressedB || input.recentB;`，打通 1~4 ticks 缓冲触发。

### ③ 龙一旋风腿（竜尾嵐風脚 154）高精度复刻（sub_402C05:11840, sub_426990:29759）
- **逆向发现**：特技 11「りゅうびらんぷうきゃく」只能由普通跳（Action 7）或下落（50/51）按 B 触发；助跑跳（Action 8）按 B 走冲刺跳踢分支。出招时水平速度强制清零（`velX = velY = decX = decY = 0;`），向上微冲 `velZ = -100`，重力极低 `gravity = 5`，旋转滞空 40 ticks。
- **修复**：在 `kickAttack()` 中限制 Action 154 仅从普通跳/下落触发，彻底排除 Action 8；并在 `onEnterState()` 与 `applyStrikeEntry()` 中执行水平速度清零与微冲滞空。

### ④ 举人冲刺投掷优先级（sub_402C05:11275-11323）
- **逆向发现**：角色手中背负/举起同伴（`holdPartner != null`）拥有最高优先权，在奔跑中按 A/B 绝对优先触发投掷（Action 65/67 `releaseThrow`），凌驾于奔跑拳踢与冲刺攻击之上。
- **修复**：在 `punchAttack()` 与 `kickAttack()` 顶部置入 `if( holdPartner != null ) { releaseThrow(...); return; }`，彻底解决冲刺丢人变冲刺攻击的问题。

### ⑤ 蓄力拳特效、满蓄自动释放与格挡保存（sub_426990:30382-30730）
- **格挡保存**：Action 92（ためパンチ）与 Action 91（オーラパンチ）蓄力中按 C 键直接切换为 Action 77（GUARD），蓄力层级保留在 `storedChargeLevel`。下一次普通出拳时若 `storedChargeLevel > 0`，自动升级打出 Action 163/162 并清空保存值。
- **满蓄自动释放**：Action 91 在 `chargeTimer >= 113` 时自动释放 162；Action 92 在达到 5 档且 `chargeTimer >= 150` 时自动释放 163。
- **Effect01 光环特效**：在 `BattleScene.hx` 特效遍历中，为处于 Action 91/92/162/163（以及保存蓄力状态）的角色绘制 `Effect01.bmp` 的 16x16 光环特效（格 8 与 9 每 3 ticks 交替闪烁）。

### ⑥ CPU 防卡绳与出招中朝向锁定（sub_4097FE, sub_444DE2）
- **朝向锁定**：在 `CpuBrain.hx` 顶部加入 `if( Fighter.isStrikeState(fighter.actionId) || fighter.actionId == Aids.CONVULSE ) return;`，并在 `targetReaction()` 中排除 `airborne` 与 `isStrikeState`，杜绝冲刺攻击掠过倒地敌人时被近身压制逻辑强行篡改 `facing` 的问题。
- **防卡绳震荡**：撞击弹性擂台反弹后，斗士获得 `bounceStunTimer = 15`；期间 CPU 维持当前反弹朝向移动，不被绳外的目标打断。

---

## 喘气接近搂抱 / 第四模式出战与队伍流程（2026-09，第五轮）

### ① 行走/冲刺接近喘气者搂抱（Tsukami，动作 52/53 ↔ 54/55）
- **逆向发现**：`sub_402C05:11498-11536` + `sub_444DE2:38635-38698`。
  原版不仅在普通拳脚命中当拍按前直抱，在地面行走（`dx != 0`）或奔跑（冲刺）且无武器、未持人时，每 tick 都会扫描前方是否有处于 `actionId == 15`（Aids.HIT_BEND 喘气）的敌人。
  距离要求：$|wz| \le 1600$、$|wy| \le 500$、$|wx| < 1600$ 且在前方扇区、敌方、未被持、无敌清，取最近者。
  发现目标即置 `+272 = 1, +304 = target`，并在同拍物理结算循环中转入 52/53 抱住。
- **修复**：
  - `Battle.hx` 实现 `findPantingTarget(f:Fighter):Fighter`；
  - `Fighter.handleGroundInput` 行走分支与 `Aids.RUN` 奔跑分支接入喘气索敌，刹停并转入 `holdPending`；
  - `Battle.resolveHolds` 优化搂抱吸附与双方速度清零（`t.wx = f.wx + fdir * 1600; t.wy = f.wy; t.wz = f.wz`）；
  - `StatePhysicsTest.hx` 扩充 `testHitBendHoldTsukami()` 测试正面与背后接近搂抱。

### ② 第四模式出战人物选择界面（KnockoutLineupState）完全复刻
- **UI 布局复刻**（按原版参考图 3）：
  - 顶部全屏宽 320×16 纯黑横条，文本 `1／3かいせん　しゅつじょうする　せんしゅを　きめてください♥`；
  - 四象限上下分离结构：上方 152×16 纯黑标题条（队名 + 右侧 18×14 橙底选定头像槽），下方 152×80 经典带框资料窗；
  - 移除多余的平铺 6 头像槽，资料窗首行展示 `姓名  HP  XXX／XXX`；
  - 左下方 25×44 橙色框：未起跑时绘制站立全身立绘，起跑后变为空白橙底框；
  - 右侧 5 项基础能力值（てわざ, なげわざ, ぶきなげ | あしわざ, ぶき）独立双列对齐，右侧保留 12px 留白避免压线。
- **独立起跑时序与奔跑朝向修正**：
  - 谁选好谁先跑：CPU 队伍按 10, 20, 30 帧延迟独立启动奔跑并置空立绘框；1P 等待玩家按 A（KeyJ / Enter）确认后启动奔跑；
  - 奔跑朝向：`Base.cg` 奔跑帧原生朝左，修正为 `flipped = false`，跑动动作方向与向左移出屏幕位移完全一致，解决太空步问题。


## 火球投落地伤害 / 格挡破防 / 緊急回避（2026-09，第四轮）

用户三项：①国夫火球投（93 ひのたまスパイク → 受害 111 → 169 人体弹）中途撞到人后落地没有投技伤害；
②检查防御是否有累计阈值破防；③按住防御受击后按方向键能否向特定方向快速移动闪避。

### ① 169 人体弹撞人后落地丢伤害 —— 已修

- **根因**：`Battle.detectAttacks` 里有一段把 169 命中第三方当作「弹体已撞人」处理，写 `stateArg0 = 1`
  （= 原版 `+436`）并把 `velX` 减半，注释引的是 L12533/L12563。但这两行的条件键是 `+428 == 147` / `== 146`
  （见 L12435 `if (+428 != 147 || +436)` 的分支结构），**169 根本不在其中**；全文件 `+428 == 169` 仅
  L17378/17386（落地分派读）与 L31226/34280（入态写）四处。
- **后果**：169 的 `+436` 是**触地次数**（tick1 写 0，落地 `+++436`）。提前置 1 → 落地自增到 2 → 跨过
  `if (+436 == 1)`（**+242 唯一交付点**，L17392-17395 `sub_41261C` 直扣）→ 直接走二触支 44/45；
  同时 `+436==1` 让帧提前变 F17 并停掉 `+242/+240` 的增长。
- **修复**：删除该段（169 撞人不改弹体任何字段）。
- **A/B 实测**（`?battle=1&stage=1`，`throwDmg=77`、`hp=240`）：
  | | 落地后 hp | throwDmg | 出态 |
  |---|---|---|---|
  | 旧（撞人置 +436=1） | 240（**无伤害**） | 残留 77 | 45 |
  | 新 | **163**（=240−77） | 0 | 44 |
- 新增回归测试 `StatePhysicsTest.testFireballHitsThirdThenStillDealsThrowDamage`（3 人编队，弹体压住第三方驱动命中）。

### ② 格挡破防 —— 存在，且已修正破防后果

- **有阈值**：`+221` 逐次格挡累计（进防御清零、上限 255），阈值 = `sub_417924(this,3,1)/8 + 5`，
  持特技 0xA 再 +5；超出即破防（L12021-12034）。手册亦载「８発以上でガードブレイク」（80/8+5=15、
  全角色区间 7–15）。
- **修正**：旧实现破防后只设 `hitStop=6` 就 return ——**既无伤害也不换态**。C 的破防是把 `v24` 置 0
  并**跳出防御块直接落到普通受击路径**（L12076 起），即**吃全额伤害 + 击飞类型分派**。已改为破防时转
  `hurtFull`。
- 顺带按 C 对齐：①特技 **0x1A 防御取消优先于破防计数**（命中早期触发 AID 168，且不计 +221）；
  ②防御成立时写 `+444 = 8` 重置驻留（退出计时与 `+408` 抓取窗随之闭合）；③阈值 getter 由裸 `defense`
  改为 `defVal()`（= `sub_417924`，含 0x83 低血防增 / 0x8C 水地形）。
- 新增回归测试 `testGuardBreak`（9 次格挡各削 10 血 → 第 10 次破防吃满额 40 并换态、`+221` 复位）。

### ③ 緊急回避（前滚受身 AID 26）—— 原版确有，**复刻此前完全缺失**，已实现

- **依据**：原版手册 `KD/manual/control2.html` + `change.html`：
  「５発以上の攻撃をガードしている時、十字キーの左右上下を入力すると、投げ以外には無敵な緊急回避が出来ます。」
- **C 定位**：输入分派 `sub_402C05` 走路支守卫 L11492-11496 的**取反**即触发条件，落入紧随其后的
  `else`（L11578-11596）：`+436 = 方向X; +440 = 方向Y; +432 = 26`。全文件只有 L11495 读 `+221 >= 5`。
  状态体 L15815-15849：位移 `+372 = 500×+436` / `+376 = 180×+440`；帧 `tick/4%4+74`（顺向）或
  `77-tick/4%4`（逆向）；出口 `tick>=20 无纵向 / >=12 有纵向` → 帧 24，`tick>=24 / >=14` → 待机。
- **无敌来源**：帧 74..77 的 **hurtBox 为空**（实测），命中扫描靠受击框 ⇒ 天然「完全無敵」；投技走独立索敌。
- **实现**：`Aids.EVADE_ROLL = 26` + `SeqTable` 条目 + `resolveFrame` 动态帧 + `Fighter.tick` 的
  `case Aids.GUARD` 内触发（列于退出门之前）；状态体写 `bufX/bufY`（= +372/+376）。
- **实测**（CDP）：
  | guardHits | 方向 | 结果 |
  |---|---|---|
  | 4 | → | 保持 **77**（防御），不动 |
  | 5 | → | **26**，X 位移 **+3000**（=500×6 tick = 30px） |
  | 9 | ↑ | **26**，X 位移 0（纯纵向） |
  | 9 | ← | **26**，X 位移 **−3000** |
  | 9 | 无 | 保持 **77** |
- 新增回归测试 `testGuardEmergencyEvade`（含两条反例：格挡 4 次不触发、无方向不触发）。
- 截图 `_screenshots/r3_evade_roll.png`（滚动中 F75 团身姿）。

### 验证

构建零警告；`?autotest=1&statetest=1` **32 PASS / 0 FAIL / 0 JS 异常**，STATEPHYS 新增
`guardBreak / evade / fireballHit` 三项全绿。
��")` + `drawCursor(..., 56*sel+100, 224)` ✓
- **故事配置 `StoryConfigState`**（`sub_4805DF` L63288-63295）：C `a1 = 8*(+28) + 8*(+4) - 12`，
  `+28=3`(边框) `+4=8` → `a1=76` → tile `[68,76)`。此前 `cursorIcon.x = 76` → tile `[76,84)`，偏右 8px
  （与文字 88 只剩 4px）。修复为 `x = 68`，实测 tile 68–75.5、文字 88（间隔 12px）✓
- **存档槽 `SaveSelectState`**（`sub_4617E5` L49472 起——写盘 L49529/读档 L49557/槽绘制 `sub_461335` L49389，上一轮已修）：`152*col+12 / 56*row+16`。
  这里的 `12/16` 已是纯像素量（非 `8*tile+offset` 派生），直接用即可；实测 tile x=12 ✓（用户确认对齐 NO1 行）。
- **已复核无需改动**：`ConfigState`（x=92，文字 104）、`MenuState`（c=116，C `[116,124)`）、
  `AnteroomState`（86，C `86`）、`CharCreateState`（`56+col*16`，文字 `68+col*16`）—— 均已是左边缘语义，
  间隔一致 12px（Anteroom 10px 为原版规格）。

### 4. 调试入口

- 新增 `?anteroom=1&confirm=1`：脚本选择态进入即处于确认子状态（原版 `+2566=1`），
  经 `StoryDebug.forceCharSelectConfirm` 标志由 `StoryCharSelectState` 构造期消费。
乘骑 / 滑铲 / 快速起身方向**: 进阶技未完整实装 (抓投/被投/大风车状态帧已就绪)
- **道具掉落与 14 武器**: 战斗中未实装 (WeaponCG 已解析)
- **跃迁判定**: 攻击判定采用"攻击框 hitBox vs 受击框 damageBox"相交, 未包含原版帧内 tick 补偿
- **勝抜き精细规则**: 已实装 — 应援状态注入 (sub_43EE02)、板凳回复 (sub_470596 公式)、下场 HP/持武回写 (L41233-41272)、五奖判定与真名 (L55828-55911)、领奖台并列偏移表 (L56371-56388)、状态23 BGM（原版无商店系统）
- **Demo 字幕推进**: 按固定时长翻页, 未与 MOVE 事件同步
- **键位配置界面**: 1P..4P 的 11 项键位已支持捕获、重绑定和持久化；普通战可有 8 名参赛者，但浏览器端 5P..8P 尚无独立键位，超出四名的参赛槽按 CPU 控制
- **KD.ini 存取**: 已实装 — `kd/parsers/IniFile.hx` 轻量解析器 + `Config.applyIni/toIni/loadIni`；启动时 `Main.init` 排队读 `/KD/KD.ini`（可选，404 忽略），应用后重放 localStorage `kd.cfg`（本地改动优先）；`Config.save()` 同步落 `kd_ini` 文本；ConfigState 新增导出（Blob 下载 KD.ini）/导入（file picker）两项。映射：GameSpeed 使用原版除数（N=1全速，N>1→100*(N−1)/N%；旧100/N解释已勘正）；[KKConfig] 全键 → `KnockoutData.resetDefaults`；[WeaponRate]→weaponPoints（WeaponEnt 加权抽取实消费）；[KeyBoardAssign]→keyBindings；[InitDevice]/[JoyStickAssign]/[DirectDrawConfig] 解析+持久化+往返导出（浏览器无对应后端，仅透传）。原版读 `sub_450FF8`/写 `sub_44FE88` 等价物。
- **F3 录像 / F4 回放**: 已实装（`ReplayFile.hx`/`Rnd.hx`，C `Replay.bin` 二进制互通；localStorage+导入导出）——e2e + 原版实盘样本对照通过。**样本勘误三修**（KD/Replay.bin 1414B くにお×りき对战）：①方向条目盘上序改为 `[dir,count]`（C `sub_4844AE` 先读向码；旧码 `[count,dir]` 读写自洽但与真机文件互不兼容）；②快照数值块按 C 写序 `[+496等级,+500最大HP,+214当前HP,+502..+510攻防,+514敏,+516跳,+518りばーす,+512ぼうぎょ]` 消费/产出（旧码错位整段）；③快照尾字段语义订正：+192=headGrp(=headId，非等级)、+186=charId复本（非HP）、+168=档案来源标记（非操作者，`Fighter.hasProfile` 新增）。附连带修正：`Game.MODE_TO_C/FROM_C` 的 C 模式 0↔1 原来对调（C: 0=ストーリー/1=バトル，菜单写点 L41603-41620）；`CharData.hx` rev/def 交换系误读装载器写序——列13(Rev)→+518、列14(Def)→+512 表头即语义（样本 kunio +518=80/+512=47 实锤），已改回直序。回归断言新增 8 项样本对照（魔法/槽位/名/特技/数值序/流尺寸/方向码域/首tick输出）。
- **原版 Save%02d.dat 存档兼容**: 已实装（`SaveDat.hx`/`Sjis.hx`，v1-6 读/v7 写全字段；localStorage 存二进制 b64 + 槽位 UI 导入导出）
- **录像规则补核（2026-09）**：六旗改为原版顺序`[合体,HitStop,AttackButtonGuard,道具,友伤,同角色]`，读写一致；故事武器数和合体/友伤记录本场有效值，回放友伤不再被当前StoryData覆盖。原格式未记录地形伤害/即死模式，播放时保留当前设置；因此原版格式本身不能保证跨地形配置的回放一致。旧复刻错误旗序录像无法无标记自动识别。
- **故事UI与规则回归**：`node tools/story_ui_test.mjs`覆盖设置输入、队数循环、CPU/半宽数值、存档位序、实际合体/伤害地形/坠坑/武器数，以及录像六旗逐位编解码与回放规则。2026-09扩展至17/17通过，新增双人输入归属、同帧按键优先级、round0续玩与保存完成链；CharCreate9/9通过。上一批普通和seven核心自检各642/642。组合键测试暂挂主更新，真实keydown全部送达后仅推进一帧；所有测试精确还原配置与存档。

## 移植偏差说明 (viewer 为准时的修正)

- viewer 的 `state_57` 骑乘压制分支未并入 SeqTable (乘骑未实装, aid 57 无序列条目); `state_126` 按 animations.md 补全 TY0..4 分表
- `Fighter.resolveFrame` Boss 分支: SpCharGraphic 表中未命中的 ActionID 回退到表首条目, 与 viewer 单帧浏览一致
- 物件动画 ScreenY = Y + Z (sub_48977D) 于 StageView 实装; 舞台 176px 在 320x240 原生画面中 y=32 居中 (原 640x480 时代为 y=152)

---

## UI 复刻与素材修复 (2026-08-26 第二轮)

### 关键修复

1. **BMP 像素读取忽略 offBits (全局渲染错位 bug)**: `kd/parsers/Bmp.hx` 原来从文件偏移 0 开始读像素,
   文件头+调色板 1078 字节被当作像素, 整幅图错位约 3.4 行并水平回绕 (标题 logo 被劈成两半的根因)。
   已改为 `offBits + srcY * rowStride`, 与 viewer `bmp.ts` (`new Uint8Array(buffer, offBits)`) 一致。
2. **原生 320x240 逻辑分辨率**: 依 `sub_49DB43` (屏 320x240, 缩放 256/256), `Main.hx` 由 Stretch(640,480)
   改为 Stretch(320,240); 删除标题 2x 放大、舞台 y=152 等 640x480 时代 hack, 所有 UI 坐标与 C 代码 1:1。
3. **舞台背景 z 序**: BattleScene 构造时即 `addCharSprite` (charRoot 先入树), 背景 BMP 异步加载后
   addChild 到末尾 → 背景盖住全部角色。StageView 现将背景 `addChildAt(0)`, 物件插入其上, 角色重挂置顶。
4. **相机可视窗口**: `battle.viewW` 误设为场景宽 (496) 导致相机永不卷动、320 屏外的角色不可见;
   改为 320 (原版逻辑屏宽)。`stage.updateScroll()` 移出 pauseLogic 分支, 倒计时期间卷动也生效。
5. **倒计时期间角色站场**: BattleState 每帧调用 `battle.tick` (pauseLogic 只挡逻辑不挡渲染同步),
   READY? 阶段双方即显示站场, 与原版一致。
6. **FighterSprite 头部 z 序**: 头/五官位图池在构造时预建 (最大 2x2), `setFrame` 先分配头再分配部件,
   保证头部恒在部件之下 (对应 sub_4788FA 的 layer 语义, 与 viewer characterRenderer 一致)。
7. **KFont 染色 alpha**: `Bitmap.color.setColor(0x66ff66)` 高位 alpha=0 导致文字整体透明, 已强制
   `| 0xFF000000`。

### 原版 UI 复刻 (数据全部取自 KD.exe 与原始素材)

- **KFont (kd/ui/KFont.hx)**: 复刻 `sub_47B91A` 8x8 像素字体渲染器。字形表 246 项提取自
  KD.exe `.data:byte_4B4158` (VA 0x4B4158, 表位置即 Font00.bmp 字形索引, 含 `->`/`VS`/`1>`..`8>` 等
  ASCII 对特殊字形); 浊音/半浊音映射提取自 `byte_4B443C`/`byte_4B4624` (清音字形 + 上方 8px 叠加
  ゛(120,56)/゜(0,64)); 行高 16px, `\n` 换行, 对齐标志 (0 左/2 半居中/4 居中) 与阴影位同原版。
- **窗口皮肤**: System01.bmp 即"黑底 + 内缩 1px 白线", 以 `UiKit.window` 程序化等效绘制;
  `windowTiles` 参数为 8px 图块单位 (对应 `sub_475630`)。
- **标题 (状态 2)**: 仅整屏绘制 Title.bmp + Title.wav, P1 拳/踢/防进入菜单 (sub_453A31/453AAA),
  删除了自创的闪烁提示文字。
- **菜单 (状态 3)**: 标题窗"モードセレクト" (图块 14,2/11x4) + 项目窗 (13,8/13x12), 5 个项目
  ストーリーモード/バトルモード/サバイバルモード/かちぬきかくとう/コンフィグ 与底部两行说明均为
  exe 内字符串 (0x4B0BB4.., 0x4B16A0..); かちぬき 上按 L (原版 C 键) 进入七面楚歌 (0x4B1628)。
- **选人**: Face.bmp 16x8 五官切片头像格 + 立绘预览 + 原版状态用语
  (てわざ/あしわざ/なげわざ/ぶき/すばやさ/ぼうぎょ, exe 0x4B1F40..)。
- **选场**: 13 张 Stage%02d_Select.bmp 缩略图网格 + "ステージ　セレクト" (0x4B1550) +
  名称/解说来自 Stage%02d_data.txt (#NAME/#HELP)。
- **战斗呼语**: System03.bmp 三段切片 READY?/FIGHT!!/WIN!! (72x40) 取代文字倒计时。
- **结算**: KFont 原版字体 + チームＯＫ!/ひきわけ (原版用语, exe 0x4B1F1C ＯＫ!)。
- **注意**: 原版字体表无 ASCII 单字符字形, UI 文本需用全角/假名 (数字用 `KFont.fw` 转全角)。

### 调试入口 (新增)

- `?battle=1` — 跳过菜单直接进战斗 (P1 vs CPU, Stage01)
- `?fast=1` — 战斗倒计时缩至 12 tick (截图/自动化用)
- `window.__kd` — 浏览器控制台/自动化只读检查运行时状态
- `?autotest=1` 结果同步写入 `window.__kdTest` (`{ok, ticks, hits, ko, finished}`)

### 验证记录 (2026-08-26)

- 标题画面与 Title.bmp 参考图逐像素一致 (offBits 修复前后对比截图确认)
- 菜单/选人/选场/结算/演示 浏览器截图全部正常 (原版字体、窗口、素材)
- 战斗: 双方站场、相机卷动、翻转渲染正确 (截图确认); AutoTest PASS
  (单人对 CPU: 3041 tick 12 命中 1 KO; 七面楚歌: 237 tick 1 KO)
- 已知环境限制: 后台/遮挡标签页 RAF 节流会暂停实时渲染, 属浏览器行为, 前台窗口不受影响
---

## 2.5D 地形 / 朝向 / System 素材 (2026-08-26 第三轮)

### 修复

1. **角色左右颠倒**: 帧 0 原生朝左 (选人预览未翻转即可确认), `BattleScene` 同步用
   `sp.flipped = f.facing > 0` (原为 `< 0`, 正好相反)。
2. **跳跃失效**: `jumpStart` 给死变量 `vz` 赋值, 改为 `vy = -jumpPower()`。
3. **2.5D 地图 (核心)**: Stage 地图每列的每一行都是一层可行走地板 (如 Stage01 col15 共
   12 级 80..168, 每 8px 一级; 高处行是可跳上的平台/斜坡; height<0/terrain7/255 为墙与穴)。
   - `StageMap.groundYNear(x, yRef)`/`floorCellNear`: 取距参考高度最近的地板层
     (上方 ≤8px 台阶自动踏上, 否则下方最近层), 取代旧的"最顶行"错误模型;
   - `Fighter.handleMoveInput` 增加 ↑↓ 纵向走位 (层级间移动), CPU `CpuBrain` 纵向对齐目标;
   - `Battle.tickBattle` 位移后贴合地表: 上台阶 ≤8px 自动踏上 / 更高立面阻挡 /
     走下台阶与落穴转入 AIR 下落, 掉出场景底部 (y>260) 即死;
   - `Fighter.localGroundY()` 以脚 (y-z) 为参考, 空中落地落在脚下最近一层
     (击飞可以把角色打到更高层 — 2.5D 连段走位);
   - `applyGravity` 不再在 z=0 钳制 (落点由局部地表决定)。
4. **System 素材活用**:
   - `System01.bmp` (320x64 窗口皮肤): `UiKit.window` 改为 9-slice 取真实边框角块
     (素材未就绪时回退程序化黑底白线);
   - `System02.bmp` (144x40 战斗 HUD): `BattleHud` 重写 — 脸图标 16x16 三态
     (正常/受击/濒死) + １-８Ｐ/ＣＰＵ 标签字形 + HP 条 48x8 三段配色 (白>60%/橙>30%/紫);
   - `System03.bmp`: READY?/FIGHT!!/WIN!! 呼语 (前一轮已接入);
   - `DamageFont.bmp` (80x8): 命中时伤害数字上浮弹出 (Fighter.lastDamage);
   - `Effect01.bmp` (32x152): 命中火花 (16x16 切片);
   - `System04.bmp`: 菜单背景 KUNIO・RIKI 标志块 (0,0,40,16 两行交替) 平铺,
     底部 32px 留黑为说明区 — 与原版菜单截图对照一致
     (C 代码 sub_49DA45 以 (0,0,40,8)/(0,8,8,8,x5)/(0,16,8,8,x10) 三段载入)。

### 调试入口 (新增)

- `?menu=1` — 直达菜单; `?battle=1&fast=1&seek=N` — 直达战斗并在场景载入后同步推进 N tick
  (后台标签页 RAF 节流环境下截取战斗进行中状态)。

### 验证

- 战斗截图: 双方正确相对朝向; System02 HUD (脸图标/１Ｐ/ＣＰＵ/HP 条) 正常;
- seek=1200 截图: 双方站上上层平台 (y=80), 脚底与场景美术表面对齐, CPU 纵向对齐走位;
- 菜单截图: System01 真实窗口边框;
- AutoTest PASS: 单人 2474 tick 9 命中 1 KO; 七面楚歌 350 tick 16 命中 1 KO。

---

## 菜单 UI 深度复刻与黑幕转场动效 (2026-08-26 第四轮)

### 关键修复

1. **`System04.bmp` 载入透明度修复**: 原来 `transparentIndex = 0` 将调色板 0 号色 (黑色) 设为完全透明，导致窗体内部纯黑底色和暗色阴影全部镂空为透明，直接透出下层洋红色背景。现已将 `transparentIndex` 设为 `-1` (100% 不透明)，彻底解决窗体透明穿透问题。
2. **`sub_451EB5` 原版背景平铺算法**: 
   - 前 24 行 (y=0..191) 每行按 `8 * ((r + 1) % 5) - 40` 水平偏移错位平铺 40x8 KUNIO・RIKI 砖块；
   - 第 24 行 (y=192..199) 全宽平铺 System04 Pattern 9 分隔线；
   - 第 25..29 行 (y=200..239) 纯黑底色用于底部说明。
3. **`sub_452045` 原版窗体与阴影系统**:
   - 9-Slice 窗框提取自 System04 行 2 & 3 (10 组 8x8 图块)，窗体内部填充 Pattern 0 纯黑底色；
   - 窗体右侧 (从 `ty+1` 到 `ty+th`) 与下方 (从 `tx+1` 到 `tx+tw`) 自动按背景砖块相位映射索引 System04 行 1 的 5 组 8x8 黑色阴影切片，呈现原版完全一致的 1 格立体阴影。
4. **`sub_4532F2` 左右黑幕开合转场动效 (Curtain Shutter Transition)**:
   - 复刻原版 10-tick 左右黑幕开合算法 ($k = \text{tick} \ge 3 \ ?\ \text{tick}/2 + 4 : 2 \times \text{tick}$)；
   - 状态切换时黑幕由两侧向中心闭合 (Phase 2, $W = 20 \times k$)，闭合后切换场景并从中心向两侧退开 (Phase 1, $W = 160 - 20 \times k$)；
   - 转场期间自动阻塞用户按键输入，避免多次触发。

---

## 工作进度与验证记录 (2026-08-26)

### 已完成里程碑

| 日期 | 里程碑 | 验证 |
| :--- | :--- | :--- |
| 08-25 | 阶段0/1: 工程骨架 + 全量解析器 + 渲染管线 | headless 冒烟: 56 角色 / 13 调色板 / 275 帧 / 267 图案 / Stage01 地图 v0 62x12 格 6 伤害线; misuzu 76 帧 / 双截龙 126 帧与 formats.md 完全一致 |
| 08-25 | 阶段2: 战斗核心闭环 | `?autotest=1` PASS: 4000 tick 内 出拳→受击→扣血(拳/踢/投掷)→KO(tick 3197)→队伍结算 |
| 08-25 | 阶段2: 七面楚歌 8 人 | `?autotest=1&seven=1` PASS: 1P 被 7 CPU 群殴于 tick 492 KO |
| 08-25 | 阶段3: 外层状态机 + 5 模式入口 + 音频 | `?flow=1` 全流程无异常; 真实浏览器 (Chrome) 按键走通 标题→菜单→选人, 文字/立绘渲染正常 |
| 08-25 | 阶段4: 演示引擎 | `?demo=Opening` 播放正常: 40 个动画序列对位 13 个精灵, 背景/精灵/MOVE 执行/字幕均工作 |
| 08-26 | 阶段5: CPU AI 基础 (5 档) + 交付 | CPU 对打可互殴至 KO; docs/remake.md + README 更新; git 提交 `5f28abf` |
| 08-26 | 阶段6: 原版 UI 像素级复刻 + 黑幕转场 | System04 纯黑填充+暗色阴影+错位平铺; sub_4532F2 左右开合转场动效; 构建通过 |

### 实施中发现与修正的问题 (逆向/移植经验)

1. **Haxe 导入陷阱**: `import pkg.*` 不能导入 typedef (仅类模块), 需显式 `import pkg.Types;`; 且 typedef 与类同包同名 (Palette) 会冲突, typedef 改名 `ColorPalette`。
2. **haxe.io.Bytes 读取**: 无有符号 16 位读取且无 `getUInt32`, 补齐 `Le.i16/i32/i8` 工具 (`kd/parsers/Le.hx`), 所有有符号字段 (height/tpIndex/伤害线参数) 依赖它。
3. **`Assets.checkDone` 轮询重入**: onLoaded 每 100ms 轮询会重复触发, 消费后必须置 null, 否则战斗场景被反复构建 (Battle/Attacker 引用错乱)。
4. **canvas 尺寸**: heaps JS 目标初始 canvas 物理尺寸 300x150, 无 resize 事件时 (headless/固定窗口) 不跟随窗口; `Main.fitCanvas()` 在启动时强制设为窗口尺寸并 `s2d.checkResize()`。
5. **音频 8-bit WAV**: `hxd.snd.WavData` 原生支持 8-bit unsigned PCM (`UI8`), 无需 8→16 转换 (原计划的风险项消除); 播放入口为 `hxd.res.Sound`, 用 `hxd.fs.BytesFileSystem` 抽象类的私有子类 `OneFileFs` 包装内存字节。
6. **h2d.Object 无 update 钩子**: 场景对象不继承 update, 由 Main/Game 显式驱动 `tick()`; h2d.Object 也无 `dispose` 覆写点, 状态对象清理用 `cleanup()` + Reflect 调用。
8. **演示脚本结构（2026-09 勘正与修复）**: Demo/*.txt 的各精灵并非共享单个游标的顺序指令流，而是**每个精灵绑定各自的 `*NAME` 起始命令游标并发执行**。
   - **cmd 18 冻结/解冻（核心流程控制）**：原版 `sub_489530` / `sub_48CD23` 揭示，cmd 18 同步控制 `+96`（隐藏）与 `+100`（冻结标志）。开场 `18, 0, 0, 1, 16` 将 1..16 精灵全部隐藏并**挂起冻结**；剧情推进到相应节点时经 `18, 1, 1, -1, group` **解冻并显示**。复刻此前缺少冻结机制，导致所有精灵自 tick 0 脱缰偷跑，造成严重的时序与动画错乱。
   - **cmd 1 倒计时单点维护**：修复原实现中的双重递减（当帧预减 1 + 循环末尾递减）与指令早发问题，还原原版 `sub_48CD23` 递减至 0 推进的精准等待周期。
   - **点阵字体打字机**：原版字幕（cmd 14）采用 288×32 槽 @ (16,200)，由 `sub_47B91A` 基于 `Font00.bmp` / `Font01.bmp` 8×8 像素点阵打字机输出，支持假名、ASCII、浊音/半浊音及 `$1`（心形 ♥ 符号）；复刻彻底移除临时使用的矢量字体 `UiKit.text`, 全量接入 `kd.ui.KFont` 点阵逐字渲染。
   - **音频路径规范化**：反斜杠 `Sound\Smile.wav` 规范化为正斜杠，消除 SE 播放 404。

---

## 物理 1:1 重写 / 战斗流程 / 设置接线 (2026-08-27 第五轮)


### 背景
用户反馈三问题: ①设置选项全部不生效 (静态变量只写不读); ②战斗缺 READY→结算过程;
③2.5D 移动跳跃与地图功能未按原版实现。经两个并行逆向探查 sub_402C05/sub_4126CE/
sub_486633 后整体重写物理层。

### 坐标与物理模型 (逆向确认, 已移植)
- 世界坐标整数定点 **100 单位 = 1px**; 地图格 8x8px=800 单位。
- `wz` 高度**向上为负**, 站立时 `wz=-100×地面px`; 重力 `gravity`(=30/tick²) 每 tick 加到
  `velZ`。渲染投影 `footLocalY = anchorY(176-rows*8) + (wy+wz)/100` (sub_48977D),
  影子钉在当前纵深行实时地面高度上。
- 行走 `W=max(50,敏捷+5)`, 纵深 ×7/10; 奔跑(ActionID 10, 与空中循环同 ID 双义)
  `D=max(50,3×敏捷+20)`, 纵深 ×1/3, 衰减 `-vx/30`。
- 跳跃 A+B 同按: `vz=-(405+trunc(3×跳力/2))`, 助跑/空中惯性跳走动作 8 保动量;
  前 8 tick 松 P/K 任一键 → vz 减半 (短跳); 空中漂移每 tick ±3。
- 台阶容差: X 向上坎 ≤400 自动踏 (坡邻接 ≤1200 直接吸 Z), Y 换行 ≤800;
  出图夹边界, 属性7 外圈禁移; 坑格(PIT -1020)持续下坠, 下沉 >32px 即死 (sub_4259A4 判据)。
- StageMap.groundPx 为 sub_486633 忠实移植: `4×heightLevel ± slope系数×(x%8)/2`,
  系数 1/2/4 对应坡码 1-2/3-4/5-6, 奇数朝+x。**删除了旧的 groundYNear 全列扫描选层模型。**
- Fighter 新增定点字段 wx/wy/wz/velX/Y/Z/bufX/Y/decX/gravity/airborne (+C 偏移注释),
  x/y 为 px 访问器保持既有消费点兼容。

### 流程与 AI 修复
- READY? 在整段倒计时内闪烁显示 (呼语 bitmap 挂 battle.root 顶层修复 s2d 兄弟层级遮挡);
  System03 tile 需 flipY() 校正 BMP 底行在前。FIGHT!!(42t)/WIN!!(90t) 全部改为逻辑 tick 计数。
- CpuBrain GUARD 分支原实现每帧重按 C 造成永久防御锁 (实测 animTick 11844), 改为 35%
  续防概率否则照常进攻; 该锁是此前"战斗无法推进到结算"的主要根因之一。
- 受击击飞改用负 vz 弧线 (-650/-850/-900 分型), 落地统一吸附 `z=-g,vz=0,g=0` 按状态分派滚地。

### 设置系统 (kd/core/Config.hx 单一来源 + localStorage "kd.cfg")
| 配置 | 消费点 |
| :--- | :--- |
| ゲームスピード | Main.update 按百分比节流 game.tick (实测 50%=约1/2 tick 速率) |
| ヒットストップ | Battle.applyHit 的 hitStop 赋值开关 |
| ダメージひょうじ | BattleScene.spawnHitFx 弹字早退 |
| ＦＰＳのひょうじ | Main.updateFps KFont 角标 (s2d 顶层) |
| おなじキャラ | CharSelectState 确认时与其他已锁定槽位查重 |
| こうげきボタンガード | Fighter.GUARD 保持条件 (cDown 或 aDown/bDown) |
| ぶきのかず/しゅつげんりつ | ConfigState/StoryConfigState 共享 Config.weaponCount(+points), 持久化待武器系统 |

ConfigState/StoryConfigState 的同名静态改为 Haxe 属性转发到 Config (调用点零改动);
新增 `window.__cfg/__kf` 调试句柄。

### 调试入口 (新增)
- `?jumptest=1` — 纯逻辑跳跃自检: 全高跳顶点 ≈81px (jmp72) / 短跳明显更矮 / 落地吸附 /
  坠坑即死回调, 结果写 `window.__kdJumpTest`
- `?ready=N` — 自定义倒计时长度 (截取 READY? 帧用)

### 验证记录 (2026-08-27)
- autotest ×4: PASS, 298~1101 tick 完赛 (11~20 命中 1 KO, dx≤18 dy=0);
  七面楚歌 264 tick PASS。修复防御锁前同样用例曾 4000 tick 不完赛。
- jumptest PASS; 游戏速度 50%/100% tick 速率比 ≈2.00; FPS 角标出现; READY?/WIN!!
  截图确认正立字形并挂在场景顶层。
- 无头 Chrome(:9222)+tools/cdp.mjs(nav/eval/key/shot/wait) 作为像素级与运行时探针。

### 已知偏差 (本轮新增)
- 敏捷/跳力直接读 CharData 原始字节 (くにお agl90/jmp72 → W95/D290/vz513);
  exe 内 u16 +514/+516 的成长加成链路未移植。
- 落地状态分派为原版大 switch 的子集 (无墙面反弹 34 态/俯冲踢二段收尾)。
- v0 场景传送带 terrainType 7/8 推断未启用 (与即死穴类型编码冲突, 待对照美术确认);
  v2 格子 vx 推力已生效。damageFloor 每次命中带 30 tick 冷却。

---

## 动画序列 1:1 / 翻转锚点 / 菜单窗口投影 (2026-08-29 第六轮)

### 修复
1. **角色翻转锚点** (`FighterSprite`): 整体朝向翻转时部件/脸/受击头包围盒绕锚点 X=0 整体镜像
   (`baseX = -offsetX - pw*8`, viewer characterRenderer 同源); 旧实现只做盒内列反序,
   翻转后角色整体偏离锚点 (fmt: docs/formats.md §4.2 两级翻转语义)。
2. **受击头切片拼接** (`FighterSprite` CASE B): Head.bmp 为单行布局, [tl tr bl br] 水平排列,
   上/下半由列对区分 → 源 Y 恒为 headStyle*16; 旧实现源 Y 多加 `r*8` 取错行。
3. **SeqTable 按 docs/animations.md 重写**: 奔跑 7..12 每 5tick (去掉 F6 前导)、抓取 212/213 交替、
   触电阈值、投技 58 与攻击 123..130/134 全部按 TY0..4 分表 (spec=1 专属库);
   SeqDef 新增 `ty` 字段, `defOf(aid,ty)` 流派精确匹配 → 通用 → 首条。
4. **切库同步** (`Fighter`/`BattleScene`): specialOverlay 改由 SeqDef.spec 驱动 (TY0 也走 specCg[0]);
   新增 `currentPatterns()`, 切帧库同步切 TilePat (旧代码 spec 帧配 baseTp 切片错位 → 花屏根因之一);
   无帧状态 (2/9/31/32/41 等未收录) 保留前一帧, 不再清 0。
5. **菜单窗口投影** (`UiKit.saveBg/restoreBg` + `MenuState.clearPhaseWindows`): 临时窗口关闭先恢复
   bgTileMap 基准再重开 — 修复相位 8 取消返回后故事窗右投影列被 1P/2P 窗的遮蔽标记(10)吞掉
   (図1 投影残缺根因; 新开相位 7 投影本就完整)。
6. 受击转移阈值对齐: 12/13 tick>6→IDLE, 14→15(腹击弯腰)→IDLE, 11 急停 tick>=30。
   AnimViewer 改按 SeqDef.spec 切库 + frameOf(def) 逐条浏览 (TY 变体可翻)。

### 验证 (CDP + 像素数值)
- 相位 7 右投影带 (x240..248,y72..120) 暗像素 1216/1536; 相位 8 [１Ｐ/２Ｐ] 右投影 1208/1536;
  取消返回后复测 1216/1536 (逐位一致, 修复前跌至 212)。
- 战斗 くにお 出拳 (状态123 → CharGraphic01/TilePat01): 连拍逐帧变化限于 P1 区域, 姿态完整无花屏;
  P1 翻转朝右 / P2 朝左镜像正常。animviewer 无 JS 异常。

### 仍存偏差 (本轮新增)
- 段内 SO 切换未建模 (整段单一 spec): 124 TY0/TY1 起手 F4 (原版 SO=0)、134 TY2 末段 F3/F0、
  150 tick12 后、85 tick61 后按基础库渲染的分支。
- 132/133 上升/下降按速度切帧 (F55/F25) 未实装, 固定单帧; 60/61 的 +324 分支保留简化语义。

## 人物状态机 / 物理回归修复 (2026-08-29 第七轮)

### 修复

1. **动画与状态寿命解耦** (`SeqTable` / `Fighter`): `9992/9995/10000` tick 尾段只表示末帧保持，
   不再被 `total()` 当作动作寿命；123/124/127/128 按 TY、125/126 按原版退出阈值提交下一状态。
2. **输入动作与伤害属性纠正**: 地面 A/B=`124/123`，RUN A/B=`126/125`，AID7 A/B=`128/127`，
   AID8 A/B=`130/129`；Battle 以动作元数据对应的 punch/kick/throw 属性计算伤害。
3. **一次动作只命中同一目标一次**: `Fighter.actionSerial` 标识动作实例，Battle 按 attacker/target 槽对去重；
   修复连续 active window 对格挡者先削血、下一 tick 再全额命中的问题。
4. **格挡状态修正**: 普通格挡保持 AID77，chip 至少 1，不再误进 AID61（被抓反弹）；八次累计先仅重置并加 hit-stop。
5. **撞墙状态修正**: AID131 恢复为冲刺跳踢；RUN 撞普通墙进入 AID34，并用当前简化物理的小弧线接入已有落地分派。
6. **落地方向判定**: 保存积分前 `wz`，仅在 `velZ>=0` 且从地面上方向下穿面时吸附，
   不再从平台下方上升时被钉到平台面。

### 无图验证

- 新增 `StatePhysicsTest`: 覆盖 123/124 TY0..4 退出 tick、八组 A/B 状态映射、伤害属性、命中 serial、
  格挡 chip、平台穿越和墙碰撞 AID34。
- `haxe project.hxml` 通过。
- `?autotest=1`: 1092 tick、19 hit、1 KO，战斗正常结束，新增 7 类回归全部通过。
- `?jumptest=1`: 全跳 41px、短跳 25px、坠坑回调/死亡全部通过。

### 仍存偏差

- 不同 AID 提交仍是 `animTick=0`，尚未完整复刻原版“同 tick 设 tick=1 并重入帧索引器”的提交管线。
- 普通台阶与坡面仍共享扩大容差；应结合 slope 邻接后再采用 800/1200 的坡面阈值。

---

## 60Hz 逻辑定步 + 按键沿缓冲 + 故事分支三窗叠加 (2026-08-29 第七轮)

### 修复
1. **游戏整体速度与刷新率解绑**: Main.update 原先每渲染帧 tick 一次逻辑, 144Hz 屏整体 2.4x 加速。
   改为真实时间戳 (haxe.Timer.stamp) 累积 60Hz 定步, ゲームスピード 百分比 = 逻辑帧执行率
   (100%=60 逻辑帧/秒); 卡顿封顶 acc<=2 不追帧。不能用 hxd.Timer.dt: 它是 0.95 平滑 EMA,
   不反映真实帧间隔。
2. **按键沿缓冲 InputEdge**: hxd.Key.isPressed 只在事件后的那个渲染帧为真
   (keyPressed[code]==frameCount+1, hxd/Key.hx), 逻辑 tick 与渲染帧解耦后直接查询会丢按键。
   新增 kd.core.InputEdge 在 Window 事件层捕获新按下沿 (过滤 OS 重复), 80 处
   hxd.Key.isPressed 调用全部替换为 InputEdge.pressed, 每逻辑 tick 末 endTick 清空。
3. **相位 8 三窗叠加** (实机截图订正): [１Ｐ/２Ｐ] 窗打开时相位 7 的 [はじめから] 窗保持同屏,
   右端 32px 被 1P/2P 窗盖住 (主菜单+はじめから+1P/2P 三窗); gotoPhase(8) 不再 clearPhaseWindows。
   logic.md §6.2 相位 8 行已同步订正。

### 验证 (headless Chrome + rAF 手动泵帧)
- 泵帧 60Hz→逻辑 ~55-60 tick/s; **144Hz 泵 → 61 tick/s** (修复前 ~144); 240Hz 泵 → 87
  (setTimeout 4ms 钳制精度所限, 不影响结论)
- 按键单步: Down 一次 sel 恰好 0→1, 空转 20 帧不重复步进
- 相位 8 三窗叠加与原版截图逐项吻合 (窗口位置误差 ≤2px, はじめから 文字截断位置正确);
  取消返回相位 7 与首次进入逐像素一致
- ?autotest=1 PASS (StatePhysics 7/7 + 战斗闭环)

### 已知限制
- headless/遮挡窗口下 rAF 停摆则逻辑暂停 (与旧版一致); 高刷屏下画面更新率仍为 60fps (逻辑正确优先)
- 地面摩擦（普通 ×50/100）已接线（2026-08-29 第八轮）；冰面字节（10/90）仍按普通值近似。
- 多段攻击未来需要在 `actionSerial` 外加入 hit phase；当前去重模型按一次动作/单目标一次结算。
- AID34 撞墙小弧线是兼容桥，原版完整反弹速度/落地大 switch 尚待继续移植。

---

## 战斗物理对齐：滑行/摩擦/重力顺序/纵深遮挡 (2026-08-29 第八轮)

### 修复 (依据 logic.md §6.4 新增的 C 侧结论)
1. **奔跑松开方向不再立即停**：原版维持分支不检查方向键 —— 松开方向继续奔跑;
   按反向才提交 AID11 急停（不清速度）。急停滑行 = decX(=-vx/30) 每 tick 作用于持久速度、
   越零硬停（原 17879-17889 的 sign 判定），实测 45.28px/~33 tick 线性衰减后自动转待机。
2. **站立微位移修复**：旧实现 decX 残留 + 每帧 `bufX += decX` 导致恒定微漂移;
   decX 现作用于持久速度并在越零时清零。行走/落地残余速度改由地面摩擦
   （`×50/100` 每 tick, 普通 50 字节）自然滑停, 实测 0.89px 精确吻合截断模型; 静止 60 tick 零位移。
3. **重力顺序修正**：显式欧拉 —— 先按当前 vz 位移、tick 末 `vz += 30`（原 17980）;
   旧实现半隐式（先加重力）导致跳高矮 ~5px（41→46px, 与原版公式精确值 4644 单位一致）。
   无下落末速上限（原版无 vz 钳制）。穿面/坠坑判定改用位移前 vz。
4. **落地默认分派改 AID13**（帧=站立 F6, tick>6 → 待机, 水平速度保留由摩擦吸收）,
   替换误用的 AID11; 击飞类落地仍走滚地（原版 44/45 卧倒因无起身环路暂不采用）。
5. **纵深遮挡**：渲染同步改按 wy 升序排序并重挂 charRoot（原版 sub_44325C 统一排序绘制）,
   纵深大的角色画在上; 实测交换 wy 后 children 顺序正确翻转。

### 验证
- `?autotest=1` PASS（StatePhysics 7/7 + 战斗闭环）、`?jumptest=1` PASS（全跳 46px/短跳 29px/坠坑）
- headless 泵帧实测: 急停滑行 45.28px(线性分段 13.15→0)、摩擦滑停 0.89px、静止 60 tick 漂移 0、
  遮挡 children 顺序随 wy 正确交换、全程无 JS 异常

### 仍存偏差
- 冰面摩擦字节（10/90）未接线（统一按普通 50）; 受击硬直 bufX 仍是单 tick 冲量而非持久速度+摩擦。
- 击飞类落地未用原版 44/45 卧倒态（无自动起身环路）; 落地反弹类（37/169/112/114/88/119 首触 -400）未实装。
- 遮挡仅角色参与; 原版道具/投射物/舞台物件与角色同一排序列表。

---

## 故事模式流程 / 键位生效 (2026-08-29 第十轮)

### 新实现 (C 侧结论见 logic.md §6.1 状态表订正 + §6.2b 新节)
1. **状态 4 ストーリーモードコンフィグ 9 项表** (なんいど 5 档/みかたどうし/CPU 组合/武器数/参赛队 2..16/同场队 2..4+
   倍数强制/合体技/地形伤害/即死地形): 值列经 StoryData 落战斗 (L38871-38875 映射); 滚动箭头 ▲▼ tick/5%2 闪烁;
   新开时任意项确认 → 编辑流；round0载档确认则保留角色和周目元数据、重建队伍并返回准备室。B吞本帧但无取消出口。标题窗 `(12,2,17,4)`、主窗 `(8,7,25,16)`，
   首行 y=68、行距 16。旧 9 项推测标签按 0x4B6FF8.. 实串订正。2026-09 补齐末三项左右切换；总队数按同场队数增减并循环、同场队数2..4循环；输入按A/B/水平/垂直优先，仅A确认。正常故事战斗通过Battle局部规则覆盖消费武器数、合体技、地形伤害和即死地形设置，其他模式继续使用Config；录像只记录原格式具备的规则字段，详见录像规则补核。
2. **状态 13 オリジナルキャラエディット** (CharCreateState 重写): 行光标机 4 提示/0 假名矩阵/1 誕生日(星座
   12 段)/2 けつえき型/3 いいよ！/だめだ！; `sub_45948C` 生成公式 1:1 (v6 哈希 → HP/P/K/T/W/WT/Rev/AGL/JMP/Def/
   型/脸/特技; よこよこ 隐藏强角色); 底部选项按当前编辑者显示 `1>`/`2>` 编号光标，假名矩阵保留普通光标；
   2P 模式 1P→2P 逐人编辑, 1P 模式编后选 CPU 同伴 (CPU 永不自创, C 证实)。
   2026-09 补齐五格覆盖编辑、独立名字光标、B不删字、浊音/半浊音原表转换与空名END限制；输入取当前编辑者的配置键位，方向/A/B按原版优先级处理。生日和血型上下选择、返回路径及确认页默认值按C复位。假名矩阵采用16像素行距，下窗tile(6,8,28,15)，生日数值半宽；生成前只裁掉名字末尾全角空白。回归脚本 `tools/charcreate_ui_test.mjs` 覆盖编辑和进入后续角色确认/同伴/对阵流程。
3. **状态 14 相位机** (StoryCharSelectState): 0 ステータス確認 (いいです/いやです→13) / 1 パートナー選択 /
   3 しようするキャラ選択 (roster 跳过 16..21)；各故事相位均不绘制选人箭头。かちぬき已改走专用状态 22，不再借此 legacy 入口。2026-09 玩家/CPU标签、LV和十项属性改用半宽字体；准备室CPU同伴标签按存档人数判定，不再误标2P。存档选择补齐水平优先、相反方向抵消和A吞B规则。输入按当前编辑/浏览玩家读取（CPU同伴由1P控制），相位1/3采用水平>A>B且浏览B无动作；相位0保留原版同帧方向/A/B特例。准备室状态页不响应左右，A依次档案0→1→准备室，B反向返回。
4. **状态 15 くみあわせひょう** (MatchupState 新建): 回合标题 + 「成员＆成员 ＶＳ 成员＆成员」+ 全角 POINT;
   玩家队名 tick/5%2 闪烁 (闪烁层与基础列表互斥, 原版 L47339-47347 语义); 确认 → 装配 → 战斗。
5. **状态 16..19 联赛结算链**: 战斗结束先记录本场队伍名次；状态 16 按 2 队 `+4/+2`、3/4 队 `+4/+3/+2/+1`
   一次性提交积分，状态 17 显示总排名，状态 18 按实战动作/体力/名次结算经验并执行逐属性成长余数，状态 19 准备室才推进回合。
   排名页 B 键不再跳出故事流程，查看排名也不会重复加分或加经验；第 17 回合结束播放 `TigerDemo02` 后进入最终章入口。
6. **最终章 18..20 + 状态 20**: `TigerDemo02` 后按坠穴数进入 setup1(2v2) 或 setup3(2v1 美铃)，失败重赛按 C 侧固定 setup；
   `TigerDemo03` 的 opcode22/23/24 共享变量与 `{1,5}`/P2=1 分支已实现，进入 setup2(2v4)、setup4(2v2 双截龙)或结局。
   `NextDemoFileName` 自动串联 Ending/DD_EndDemo/StaffRoll；通关清 round、累计 clearCount 与新周目敌方等级，状态20提供六槽读档、覆盖确认和保存完成页。
7. **READY/FIGHT 输入封锁**: Battle.inputLock (READY 期不采样输入/不 tick CPU brain, 角色待机姿态),
   READY?/FIGHT!! 120 tick 时序本已与原版一致。
8. **键位设置生效**: Config.keyBindings (4 人 × 11 键, localStorage 持久化且兼容旧 2 行存档) + PlayerInput 读取接线 +
   ConfigState キーコンフィグ 四列顺序捕获改键 (按下→松开写表, 原版状态 7 相位 2 同式); 当前玩家使用 `1>`..`4>` 编号光标，战斗即时生效。
   默认键位保留复刻布局 (P1 方向+JKL, P2 WASD+FGH); 原版默认 (1P=YB/GJ+ASDZXQW, 2P=方向+IOPKL89) 记录于 logic.md。

### 验证
- headless 全流程 14 项 PASS: 编辑行机/生成公式数值精确 (あああ → v6=7326 → HP174/P61/K28/型1/脸21/
  特技[8,11,9])/相位 0→1→对阵表→READY 封锁 (按键 aid 保持 3)→开战可行动→改键即时生效; 无 JS 异常
- autotest/StatePhysics 7/7 PASS; 截图判读: 编辑/状态/对阵/READY 布局完整 (_matchup 列位修正 1 轮)
- 已知偏差: 状态20使用 localStorage JSON，不兼容原版二进制记录；强化美铃的专用数值仍复用当前 Boss 能力近似；
  READY/FIGHT 用 System03 切片 (与原版精灵注册点不同源); 键位 5P..8P 未开放

---

## 左冲刺/受击类型/Pixel Perfect (2026-08-29 第九轮)

### 修复
1. **向左冲刺原地跑**: 双因 —— ① decX 越零硬停判定里 `velX=-290` 与 `decX=-9` 同号, 每 tick 被误判
   "已越零" 清零速度; ② `decX = -d/30` 方向写死, 向左时应随速度方向取反 (原版 `+352 = +340/-30`,
   +340 为带符号全速)。修正: RUN/WALK 态不消费减速场 (只作为急停继承字段), `decX = -Std.int(velX/30)`。
   实测向左跑持续位移、左向急停滑行 45.28px 与右向逐段对称。
2. **普拳一脚即击飞**: hitType 旧表把 124 映射为重击, 而键位重映射后 A 键 = 124(拳)。
   新表: 123/124 = 轻击硬直 (AID12); 125..130 (奔跑/跳跃/冲刺跳攻击) 与 134 (武器) = 击飞。
3. **Pixel Perfect**: 角色锚点/影子/相机滚动应用时取整 (StageView.updateScroll 与 BattleScene 渲染同步),
   消除 8x8 切片落在半像素上的细线缝隙; 相机内部仍平滑插值, 仅绘制取整。

### 验证
- `?autotest=1` / `?jumptest=1` PASS; headless 实测: 向左跑持续左移、左急停 45.28px
  (分段 [-13.15,-10.9,-8.65,-6.4,-4.15,-1.9,-0.13,0] 与右向对称)、轻击 → AID12 不起飞、
  重击 → AID35 腾空、sprite/容器坐标全部整数、无 JS 异常。

---

## 故事数据/伤害公式/多人生成 (2026-08-30 第十一轮)

### 实现 (C 侧结论见 logic.md §3.6b + §3.7 + §6.2b)
1. **角色数据窗对齐原版**: 数值窗 10 项按 sub_459E91 坐标 (标签 x=20/100, 值右缘 x=84/164, y=84+20i);
   roster 浏览/基础角色显示 sub_45B346 档案值 (HP=825×CharData/1000 + 流派补正, りばーす=8×列14/10),
   不再显示 CharData 原值 —— 这就是"和 CharData.txt 不一样"的原因; 必杀窗 3 行 (192, 96+24i) 用
   全量解码的特技名表 (kd/res/SpecialNames.hx, byte_4B46C0 73 条 + byte_4B4E74 13 条),
   id 0 → なし、被动技 (128..) 名称前画 ♥ (原 "$1" 字形); 右上窗 %dP/名字/LV%2d + 流派 @(144,44)。
2. **CharData 列位订正**: txt 表头 "Rev" 的列13 实为ぼうぎょ(+512), "Def" 的列14 实为りばーす
   (CharData.hx 换正, 影响全部战斗防御数值)。
3. **伤害公式 (sub_448929 L40595-40614)**: 攻击力 = 招式系数×属性 (站立=属性, 走り=属性+敏×攻×跳/10000,
   跳び=1.5×, 武器=+508); 最终 dmg = 4×atk/def, def = +512 按受击状态加成 (44..47×175%,
   31..43×150%, 135/89×75%), 背袭 (同朝向) def×85%, 下限 1; 投掷同一管线; 不再是裸属性+rand(6)。
4. **多人生成**: 故事战斗 = いちどにたたかうチームすう×2 人同屏 (2/3/4 队 → 4/6/8 人), 每队恒 2 人
   (byte_4B9985), 队伍 = 槽/2; 1P 模式槽 0=玩家、槽 1=CPU 同伴, 2P 模式槽 1=P2 (byte_4B9986);
   出生点按 sub_452E9A (4/6/8 人分支, 偶/奇槽分两行, 前半朝右); CPU 队 = 档案值 + 章节等级成长
   (sub_44508E 难度缩放 + sub_41D84A lv 成长); みかたどうし ON → 同队可攻击。
5. **章节/积分制赛程**: 每章 = totalTeams 支队抽签分场 (每场 battleTeams 队, 玩家队换槽 0, sub_461D3E);
   战斗按全灭顺序定名次, 积分 2 队场 +4/+2、3-4 队场 +4/+3/+2/+1 (sub_45C809), CPU 场按槽序自动结算;
   败队不淘汰, 16 章循环重抽签; ひかえしつ "つぎのしあい" → 下一章くみあわせひょう。
6. **UI 细节**: 故事设置光标左缘x=68；编辑屏名字五格横线@(72+8n,22)仅row0当前格按全局B0的4帧周期闪烁。
   生日值仅row1..3、血型仅row2/3；当前生日副光标与row2血型按B0的8帧周期闪烁，前2帧隐藏。血型使用ASCII半宽两字符，单字母左补空格。
   星座框“（　　　　座）”常亮于(184,40)，星座名仅row2/3于(192,40)补齐四格右对齐；月/日及型字标签常亮。
   `KFont.drawText`的`shadow`兼容参数对应原版加粗位：第二遍右移1px、与第一遍同色且不透明，已移除旧0.55透明度。含浊点字形一起按两遍合成。
   2026-09验证：`anteroom_clock_test.mjs`扩至12/12，`charcreate_ui_test.mjs`9/9通过。有效字体场景的像素并集差异为0；同图模拟旧0.55透明副本产生172处差异，确认测试敏感性（不作旧构建截图基线）。row3单字母血型与短星座截图通过并清理，配置/存档精确恢复。

### 验证
- headless 18 项 PASS: 档案值精确 (くにお = 198/44/52/40|72/40/38/80/90/37)、cpuDef lv1/lv14 成长、
  赛程结构 (2队场×4 / 4队场×2)、积分+章推进、设置光标 x=76、三类闪烁 children 数差 1、
  4 人同屏 (队伍 0,0,1,1 / CPU 3 名 / 出生 x=80,96,240,224 两行 / HUD 4 面板)、背袭 85% 比率;
  AutoTest 战斗闭环 + StatePhysics 8/8 PASS。
- 截图 judge 验收: charsel_status / storyconfig_cursor / charcreate_blink×2 / matchup_chapter / story_battle4。

### 仍存偏差
- 3-4 队场对阵表每队只画 1 号成员 (窗宽不足, 原版多队行布局未核实); kk_team.txt (勝抜き编成) 仍未解析 (维持 preset/随机)。
- 特技只实现名称显示, 战斗内特技效果 (0x82 低血增幅/0x8C 等) 未实装; 武器使用威力字段，没有独立耐久机制（旧“满耐久”说法已勘误）。
- CPU 场"按槽序自动积分"是从 sub_45C809 默认路径推断; 16 章打完回模式菜单 (原版结局流程未实现)。
- 战斗 HUD 未画防御槽 (guard bar); HP 库存 (packed 高位) 仅生存模式有。

---

## 五项反馈修复 (2026-08-30 第十二轮)

### 修复
1. **键位设置生效**: 上一轮的顺序捕获有致命缺陷 —— 按 J 进入捕获时 J 仍按着, 下一 tick 轮询
   `isDown` 把 J 误绑到 UP 槽、整串错位。改为 InputEdge 按下沿驱动 (新增 pressedCodes/releasedCodes,
   endTick 清空): 捕获只认"进入捕获之后的新按下沿", keyDown→keyUp 提交 (原版 L42694-42723)。
   实测: J 进捕获 → J 不入表 → 顺序绑 J/W/A/D 正确落槽; 改 punch=U → 战斗 aKey()=85 → 按 U 出拳。
2. **击飞无水平速度**: hurtFull 把击退写进 bufX (单 tick 冲量, physics 消费一次仅 2.6px 位移)。
   改写持久速度: 轻击 velX=80×向 + decX=-16×向 (原版 +340=100×向, ax=-/5); 重击 velX=260 + decX≈-/30;
   投掷 340 / 高空抛 300; 格挡也补击退 (地面 100×向 + /5 减速, 空中 vx/=2 + 50×向, vz=-60)。
3. **台阶瞬移**: integrateZ 站立吸附无视落差。落差 >3px (坡道连续变化 ≤2px/px) → 转下坠 (airborne,
   gravity=30), 不再瞬移到低处地面; ≤3px 维持吸附 (坡道行走)。
4. **空中影子两处根因**: ① StageView.load 完成计数只含背景/地形/物件 3 项, Shadow.bmp 是第 4 个
   异步资源却不在计数里 —— onDone 先于影子到达, BattleScene 的 setShadow 永不执行 (影子整体缺失,
   只有运气好才显示); 影子计入 remain=4。② shadowGfx 是精灵子节点而按世界坐标赋值 —— 腾空时影子
   跟身体一起上移; 改为局部坐标补偿 (worldY - sp.y), 腾空时局部 y=lift, 影子钉在地面。③ 原版开关还受
   地块 flags 控制：`mode=(flags&6)>>1`，仅 `mode!=0 && (airborne || flags&8)` 描画（mode 2 奇偶帧
   交替）；现已移除离地高度 alpha 淡出并接入该规则。V0 地图同步补原版运行时推导：普通格 flags=2，terrain
   11/12 flags=12，避免旧舞台因文件本身无 flags 字节而全程无影。
5. **生日先月后日**: 月/日都由上下键调整, J 推进 (月确定 → 日 → 下一行), K 回退; 副光标闪烁保持
   (原版 sub_457F11 的 (tick/2)%4 规则)。同伴/しようするキャラ/legacy 选人屏补闪烁光标 (">" @ 名字标签左)。

### 验证
- headless 12 项全 PASS: 捕获干净启动/顺序提交/战斗读改后键表/按新键出拳/击飞水平位移
  (LAUNCH + |Δx|>10px)/空中影子局部下移 (lift>0, alpha<1)/台阶落差转下坠/月日上下键/光标闪烁;
  AutoTest 战斗闭环 + StatePhysics 8/8 无回归。
- 附带确认: 对阵表标题数字、♥ 心形、设置光标等上一轮修复不受影响。

---

## 勝抜き完整流程骨架（2026-08-31 第一阶段）

### 已实现
- `KnockoutData` 保存 1..9 场配置、固定四队×六候补、场地计划、逐槽 controller、候补当前 HP/场次与队伍总分；
  `sameChar=OFF` 且角色资源足够时，四队 24 人全局不重复。
- 菜单相位 10/11/12 → 状态 22 随机建队 → 状态 21 一次预选全部场地（END 再确认）→ 状态 23 每场选上场者
  → mode 3 四队战斗 → 状态 24 名次积分 → 未满回 23、打满进 25..27 合并终局页并播放 `KK_End`。
- single 生成四槽（每队一人），tag 生成八槽（每队两人）；控制者由 `rosterControllers` 显式指定，tag 人类队第一槽为玩家、第二槽为 CPU，
  不再使用“槽号 < 玩家数”推断。战斗全灭顺序与 winner 组成完整四队名次，基础分为 200/150/100/50。
- 上场候补残余 HP 跨场写回并作为下场 CPU 自动选人的依据；mode 3 战后不进入通用 `ResultState`。

### 验证
- `haxe project.hxml` 构建成功；浏览器闭环实测 tag 八槽队号 `0,0,1,1,2,2,3,3`，controllers
  `0,-1,-1,-1,1,-1,-1,-1`；single 四槽 controllers `0,1,2,-1`；四队始终各六候补。
- 两场调试闭环：第一场名次 `4,3,1,2` 得分 `50,100,200,150`，未满回 `KnockoutLineupState`；
  第二场后 `playedCount=2` 进入 `KnockoutFinalState`，奖项页 → 领奖台 → `DemoPlayer(KK_End)`。

### 第二阶段边界
- 候补战绩 (cumScore/best/worst/pickups/matches) 与五项奖惩判定/入账已实装；KO/damage 归属统计仍未接（奖项仅用上列字段）。
- 状态 24/25/26 已按 C 分段呈现：名次行 y=88+24·r 分字段半宽/全角绘制、名次奖分（非总分）、girl 名条 (24,144)、台词→(16,200) 横幅、首揭 61t 后每 241t 自动推进（无按键提示）；领奖台演员体取 member0.type（CharData+19 体字节）索引 Body01..05、同分名次按 `rankOf` 共享位次并给 +140 x 偏移。奖名/横幅文案为近似（原串仅存 exe 数据段 byte_4B38E4..4B39D8）。啦啦队脸走 `FighterSprite.cgFace` 专用路径：`CheerGirl_Face.bmp` 7列×6行 32x16 格 `((pat−1)*32, g.face*16)`，与普通角色 Face 表路径分离。**领奖台队长** (sub_475DB0/setActorHead)：actor+80 = member0 charId → Face/Head 正常角色合成（faceTile=Face.bmp、headTile=Head.bmp+肤色调色板、faceId/headId 取自 CharData，cgFace=false），调色板改用队战士调色板 `Assets.palettes[m.palette]`+SkinColor 覆盖（非啦啦队桶）。
- item/weapon/ground/death/combine 设置已进入会话数据，除 friendly-fire 外尚未全部接入现有战斗系统。
- 状态 22 的逐角色精细编辑仍为简洁等价页面。

---

## 四模式战斗进行逻辑（2026-08-31）

### 普通战
- 模式菜单的人数、玩家数、CPU 数、队伍大小和玩家所属队均写入 `Game`；状态 8 选定的每个槽位角色/伙伴/格斗类型/队伍全部进入战斗。
- `BattleScene` 按 2..8 人生成完整 roster，按显式队号判断胜负；格斗类型属性修正与 `friendlyFire` 已接线。结算后进入通用结果页，不再误入故事准备室。

### 生存战
- 固定生成槽 0 玩家与槽 1..7 CPU。CPU 被击倒只结束该槽当前角色并增加连胜；按难度写入独立重生倒计时，归零后同槽随机换人且满有效 HP，全部 CPU 同时倒下也不会提前结束。玩家被击倒才结束挑战。
- CPU 属性采用 C 侧倍率 `[5,8,10,12,15][难度] × floor((连胜+10)/10)`：HP `/200`，其余攻防 `/100`；每次 CPU KO 为玩家回复 `floor(连胜/10)` 当前 HP。五档纪录单独持久化，结果页第 240 tick 才提交新纪录。

### 验证
- Haxe 构建及 `?autotest=1`、`?autotest=1&seven=1`、`?menu=1` 通过，StatePhysics 无回归和 JS 异常。
- 浏览器逻辑闭环确认：普通战默认四槽队伍 `[0,0,1,1]`；生存战八槽、独立延时换人、十连胜倍率/回复与玩家死亡终止；故事状态 16→17→18→19 的积分幂等、经验成长和回合推进，StoryFlowTest 另覆盖最终章四种 setup、TigerDemo03 三路分支和通关元数据；勝抜き single/tag roster、跨场积分及终局演示。

---

## 职业动画序列段级 SO 修正（2026-09-01）

### 问题与根因
- 预览器（`?anim=1`）里 AID 58/57/123..134 等 TY 分支状态出现"无关帧拼接"。根因：原版多个状态在**同一状态内分段改写 SO**（`+212`，0=基础库 / 1=流派库），如 AID58 TY0 = `31(0)→30(0)→11(1)→12(1)→13(1)→6(0)`；旧 `SeqTable` 每条 SeqDef 只有一个 `spec`，把基础库帧号送进流派库（格斗家库仅 24 帧，F31/30 越界被渲染侧跳帧），其余同病：124/128 TY0/TY1 首段 F4@SO0、126 TY3 尾段 F6@SO0、134 TY2 28..31 段等。

### 实现
- `SeqTable.hx`：`SeqSeg` 增加段级 `spec`（段三元组 `[dur, frames, spec]`，缺省继承 SeqDef.spec）；新增 `pick/pickOf(aid, tick, ty)` 返回 `{frame, spec}`，`frameOf` 复用之。按 KD.exe.c 逐行核对修正：58 四分支、124/128 首段、126 TY3、134 TY2（≥32 段实为 F0@SO1，此前漏段）；新增 AID 57 骑乘压制（TY0..3，14102/14106/14112 纠正 TY3 后三段为 15(1)/2(0)/4(0)）与 AID 81 流派必杀站立（TY0..4，尾段 F69@SO0）。
- 基础表纠正（第二轮 C 核对）：AID 50/51 落地缓冲实为 `<6:F6, ≥6:F25`（持械类型 12 → 222/221），旧 212/213 无出处；AID 41 无 case（不写帧保留前帧）→ 删除 SeqDef；AID 34/35/36/39 为每 tick 按 `+424×+372` 符号一致选 F26/F16（无 tick 分段），34/35/36 改单帧 F16。
- `Fighter.resolveFrame`：改用 `SeqTable.pick` 按 tick 所在段切换 `specialOverlay`（混合 SO 逐段切库）；补受击方向帧组——34/35/36/39 的 F16↔F26、37 的 F16→26/F17→28 按朝向与水平速度同号切换（C 15085-15224）。
- `AnimViewerState`：`refreshFrame` 按段 spec 切库，信息面板加序列名行；URL 参数 `?anim=<n>&st=<条目号>&tk=<tick>`（`tk` 暂停）支持确定性截图回归。
- `tools/cdpshot_gl.mjs` 修复 WebGL 黑帧：`preserveDrawingBuffer` 注入补丁在新 Chrome 不生效，改为 rAF 回调内同步 `drawImage` 到 2D canvas 再导出（CLI 签名不变）。

### 验证
- `haxe project.hxml` + `?autotest=1`（StatePhysics/StoryFlow/战斗闭环）全过，无 JS 异常。
- 查看器运行时断言 11+6 项全过：frame/spec 与段表逐 tick 吻合、`frameShown === sp.frameId`、spec 库身份探针（patterns 数组同一性）正确切库；st(58TY0) 四 tick 姿态构成连贯"抓举→投掷"；`?battle=1` 冒烟无品红/空精灵。
- 逆向结论已写回 `docs/animations.md`（§3 锚点 50/51、34..42、§4.1/4.2 TY 注记、§5.1 134 TY2、§5.2 139/142）。

### 追加：受击头条带修复（2026-09-01）
- `Head.bmp` 实为 **4 条 8px 条带**（源 `Y = 8×HEAD`，C `sub_4680EF` L52402-52441 按 (HEAD,SKIN) 裁条带注册 sprite；tile 列表 `0x4B0140`，与 `HEAD_TILE_TABLE` 逐字节一致）：strip0=经典乱发、strip1=头带（柔道 4 人 head=1，charId 13..16）、strip2=光头/短发（head=2，charId 54）、strip3=受损特殊脸（C 侧类型 4 特殊态写入）。旧实现 `headId % 2 * 16` 把 head=1 头带角色错配到光头条带、head=2 配回乱发带。
- 修复：`FighterSprite.hx` CASE B 改 `bmpRowY = clamp(headId,0,3) * 8`，其余逻辑（组查表/列对/翻转）不变。

### 追加：预览器流派库选择修复（2026-09-01 第二轮）
- 现象：预览器 STATE 81 等流派分支状态，TY≥1 角色图块拼乱（格斗家正常）。
- 根因：`SeqDef.spec` 在战斗渲染里只是布尔（真库由 `specCg[type]` 按角色 type 决定），但预览器把它当库号用（`specCg[spec-1]`）；TY 分支条目的 spec 全是 1 → 预览错拿 CG01/TP01，其 TilePat 切片索引指向其他 Body 图集的错误位置。
- 修复：`SeqTable.S()` 对 TY 分支定义统一换算 `spec>0 → spec=ty+1`（库号，与 sub_41C915 `dword_4B9328[TY]` 一致；段级第三元同样换算），战斗侧仍判 `>0` 行为不变；预览器 spec 显示改为直显库号，specOverride（键盘 1..5 强制）同步修正为 Body0N+CG0N 配对。
- 验证：STATE 81 TY0..4 库身份探针 34/40/48/52/30 patterns 全对、frame 正确、拼接连贯；58 TY0 段级切库与头带修复无回归；战斗冒烟无异常。
- 另查（未影响渲染，备忘）：CharGraphic01..04/TilePat01..04 文件头部计数少报，解析后有大量同格式尾部数据；实际用到的帧/切片索引均在头部计数内，Body05.bmp 为 128×472（其余 512）。

### 追加：输入→出招分派树接线 + 出招动画序列补全（2026-09-01 第三轮）

#### 逆向结论（KD.exe.c 逐行复核，Explore 代理 + 主上下文锚点核对）
- **分派树方向修正**（已同步 `docs/logic.md` §2.7）：地面**近身**拳/踢 → **134 抓投**（+436: 0=拳/1=踢，11374/11858），**非近身**拳 → 124、踢 → 123（旧摘要把 124 写成近身直拳，方向反了）；0x2E→181 / 1→144 的升级出口属**踢侧 123/127**（11870-11881），124/128 的升级是 +476→163、特技2→145、0x2F→182、0x12→160（11186-11204）。
- 特技检测 = `sub_41BA53`（20009-20037）逐项比对 **+520..522 三字节已习得指令列表**（非位掩码）；数据源 = 角色记录 `dword_4B92E0` 偏移 +32..34。复刻侧即 CharData.txt 列 15+（`CharacterDef.specials`）。
- 奔跑（AID10，含空中腾空循环双义）：拳 → 0x17/0x18/0x28/0x35 → 165/166/97/187，默认 126；踢 → 125（0x16 例外走常规树）。
- 空中：普通跳(7)/下落(50/51) 拳→128、踢→127（0xB→154、0xE→157）；助跑跳(8) 拳→130（0x17→165、0x28→97）、踢→129（0xE→157）。
- AID 129/130（0x81/0x82，26890-27002）：**入场写单帧 FrameID + +212=1（SO=1）**，全分支流派库；129 静帧 TY0:7/TY1:3/TY2:16/TY3:31/TY4:12/BO:20；130 TY0:8/TY1:28/TY2:1→2/TY3:2/TY4:1/BO:8。
- **127/128/129/130 入场 +392=1**（`sub_409273` L12859-12891 与 16..25/132/133/146.. 同组）。case 本身不写重力/速度；129/130 无计时出口，落地走 `sub_4126CE` default → SA=13（清 ax/ay/vz/az，保留 +340/+372）。命中倒地体只压回 46/47（L12133-12142），攻方无弹开/清空中。复刻漏写 +392 时，贴地却仍留 129 → 永卡飞踢姿；`applyStrikeEntry` 现强制 `airborne=true`，贴地残留则收回 13，落地分派不走 conMask 保持。
- 防御取消技 146/155/200（特技 3/0xC/0x48）发生在树本体**之前**且要求防御蓄力态 v12（AID13 && +444≥2，或 +608>0），无能量/血量门槛——**已接线**：`canSpecialCancel()` + v12 门，A→147/156/158/200、B→146/155/200（C L11133-11156/11389-11403 逐对）。

#### 实现
- `SeqTable.hx`：补全出招 SeqDef 24 组——129/130（TY+BO 全分支）、97（TY0..4）、144/145（TY0..4 + 145 持械 194..196 支）、146/147/148/149/150/151/152/154/155/157/158/159/160/161/162/163/164/165（generic+TY4）/166/167/168/170/174/175/176/177/178/179/181（TY0..3）/182（TY0..3 + 持械支）/187/188/200、64/65/66；`transitionTick` 增 134/144/145/164/165/166/167/168/177/181/182/200 的状态出口 tick，`transitionNext` 增 168→77、200→50。
- `Aids.hx`：新增 97/123..134/144/145/146/152/155/157/159/160/161/165/166/167/177/179/181/182/187 语义常量（127/128=普通跳空中踢/拳、129/130=助跑跳，与 C 分支一一对应）。
- `Fighter.hx`：`specials` + `hasSkill()`（setChar 从 CharacterDef.specials 拷贝）；`attackFromButtons` 改走 `punchAttack()`/`kickAttack()` 完整分派树（奔跑/空中/近身/远身 + 特技升级）；`grabStrike(kickVariant)` 近身抓投 134（捕获目标同 grab()，stateArg0 记 +436）；`isStrikeState()`（94..200）统一攻击中门控与状态出口；`applyStrikeEntry` 出招入场物理（146 滑铲 +340=±500/+348=-220、155 跳重击 +348=-420）；airControl/airControlLite/RUN 分支全部改走分派函数（奔跑出招支持特技升级）。
- `Battle.hx`：`HIT_WINDOWS` 扩 25 条新招窗口；`attackActive` 改用 `isStrikeState`；`attackPower` 补各招威力（拳系 punch/踢系 kick/奔跑系带敏捷乘区/武器招优先 weapon）；`hitType` 补重招击飞表；`detectThrows` 扩 134 近身抓投 12 tick 自动甩投。

#### 近似与未接线（后续工作清单）
- 近身判定复用 `findGrabTarget`（正面 26px、排除防御/倒地），C `sub_474032` 为 |dx|<32px 双向 + 纵深/高度容差——待抓投系统细化时统一。
- 连打系 144/145/165 的「每 8 tick 清命中槽」多段命中未实现（复刻每次出招单次命中，claimHit 按 actionSerial 限一次）。
- 未接线（后续已陆续落地，2026-10 核销）：防御取消技 146/155/200（v12 门已接）、变身 95（属性+脸交换已接）、合体技 200（瞬移+252 门已接）、武器拳踢分支（142/145/170/174/175/182 持械侧已实装）、空中特技纵向双击（+419 已由 PlayerInput 双击状态机覆盖）。
- 182 经 Explore 追问复核（35224-35398）：**无 case 0xB6**，实为指令抓投（拳侧特技 0x2F），基础库 62/63/64/65 梯、tick21 摔抛、>40 退出；旧 docs TY 梯系 181 之误传（181 已建条目与 case 0xB5 逐帧一致）。复刻侧 182 由 grabStrike 捕获目标进入，detectThrows 12 tick 甩投（原版 tick21，取齐 134 简化）。

#### 追加：状态中途朝向翻转（turns）接入（2026-09-01 第四轮）
- 逆向（Explore 全帧机扫描，表已沉淀 `docs/animations.md` §6.1）：+424 是 **0/1 镜像布尔**（翻转 = 布尔取反，1=镜像/素材原生朝左）；周期性中途翻转共 8 态——19（每4t）、85（9/21/33/45/57）、148（8/16/24/32）、165（1+7/17/27）、**166（14/26，帧规则全程不变，26 处先翻转后 SA=4 且持久）**、168（12/24）、174（5/11/17/23）、177（1/7/13/19/25/31）；144/145「每 8 tick 转身」系旧记录之误（全段无 +424 写入）。
- 实现：`SeqDef.turns:Array<Int>`（S() 新参）；`Fighter.tick` 在 switch **前**按 `turns.indexOf(animTick)` 置 `facing=-facing`（顺序保证「先翻转后提交」，166/168 退出同 tick 的翻转得以保留；战斗渲染 `wantFlip=facing>0` 自动跟随）；`AnimViewerState.refreshFrame` 按 ≤tick 翻转数奇偶镜像；166 SeqDef 改双半程 `[14×(110..116)]×2`（每帧 2 tick，出口 tick26 由 transitionTick 截断）。
- 效果：166 奔跑旋转击等 = 前半程正向 + 后半程同帧序镜像；166/168 结束后角色保持翻转后的朝向（与原版一致）。

---

## 战斗状态机管线 / 逐帧攻击判定 / 倒地起身链对齐（2026-09-01 第十三轮）

### 根因（用户报告"状态机转换 + 攻击判定问题"）

1. **判定框字段互换**（`CharGraphic.hx`）：CG 帧记录里第一个矩形只在攻击姿态帧非零（CG00 92/275 帧）= 攻击框，第二个几乎全程非零（227/275）= 受击框；旧解析把字段名装反，导致 `attackBox()` 读的是受击框（几乎永远非零）、`hurtBox()` 读的是攻击框（多数帧退化为 16×32 兜底）。旧 `HIT_WINDOWS` tick 窗口恰好掩盖了这个错误。
2. **命中激活无逐帧依据**：C 侧攻击判定 = 攻方当前帧攻击矩形非零（`sub_443B2A`），无 tick 区间表；复刻用近似窗口表。
3. **提交管线缺位**：C 为「写 +432 待提交 → `sub_408F50` 提交（animTick=1、同 tick 重入帧索引器、链式提交）」；复刻 setState 即时切换且 animTick=0，整体与原版差一拍（第七轮遗留）。
4. **倒地/起身链缺失**：C 击飞落地走大 switch → 44/45（俯/仰卧，+470 倒计时）→ 48 起身 → 49；复刻用错位的 DOWN=27/28（C 的 27/28 实为空中受身/抓附）+ ROLL 32 tick 直回待机，无卧倒/起身过程。

### 实现

- `CharGraphic.hx`：矩形字段换正（hitBox=攻击框 / damageBox=受击框）。
- `Fighter.hx` 重构为三段管线：`tick()`（=sub_402C05，只写 subActionId 待提交）→ `commitState()`（=sub_408F50：hitStop(+474) 冻结、pending 提交置 animTick=1 + onEnterState（防御计数清零/+470 装填/出招入场物理）、applyTurns、tickState 计时退出、链式提交、**resolveFrame 移入逻辑侧**——headless 无渲染也有帧，攻击判定可读帧矩形）→ `physics()`（=sub_4126CE：落地分派写 pending 下一 tick 提交，与原版同拍）。animTick 自此 **1-based**，SeqTable/transitionTick 与原版 tick 语义直接对齐。
- 落地分派大 switch（`landDispatch`/`tryLandBounce`）：击飞类→44/45（(+424==0&&vx≥0)||(+424!=0&&vx≤0)→45，17418-17433）；37/88/89/119 首触 vz=-400 vx/=2、第二触→44/45；36/39/30→42 倒地翻滚（42 内 vx=±120、tick>32 按同款方向规则→45/44）；136/137/138/151/152/90/110/204 各二段弹跳；默认（7/8/10）→50 落地缓冲（50/51 tick≥5 输入使能）；死亡落地→44 俯卧。
- 倒地起身链：42→44/45（+470 = maxHitDamage(+246) + 150 − rev 按 HP 缩放，clamp 30..255，12766-12782）→ 48 起身（F24；方向输入→49 起身移动 +340=350×dx）→ 3；46/47 起身中未归零回卧。ko() 卧倒姿态、死后仅允许 pending 提交不推进动画。
- 受击状态表（`hurtFull`）：C 类型 a3+4（=攻方 +248）→ 1→37、2→34、3→36、4→17、5→35、6→18、7→19、8..11/13..16→20..23/33/39、12→无硬直、0/-1→12 轻击硬直；命中停顿 = 受方 hitStop 7（轻）/11（击飞）（+474，冻结提交+物理）；击退速度复刻近似。
- 防御（§3.6 第 6 条 1:1）：破防阈值 def/8+5（特技 0xA 再 +5）、chip 仅在无 0xA/0x1A 时 dmg/4、0x1A 地面 +444<8 → 168 防御反击、击退类型 1/3/5 ×2/×3、进入 77 清 +221。
- 霸体 +558/+560：字段 + 消耗（未破不进受击状态），buff 0x80/0x81 装填待特技系统接线。
- `Battle.hx`：detectAttacks 改逐帧判定（删 HIT_WINDOWS/attackActive）；claimHit 改「serial+冷却 tick」模型（144/145/166 冷却 8 tick 可再命中=连打系多段，其余一次动作一回）；attackPower 按各招 `sub_41F169` 写入公式 1:1（127/128 不再 1.5×，134=1.5×按 +436 起手，144 用腿/2 系、145 用拳/2 系）；hitType 输出 C 类型号；抓投链：抓取成功 → 攻方 75 持人待机 + 目标 60 被抓地面（+324=0 帧梯，≥54 释放→44），16 tick 自动甩投（原版按流派 16..64 取最快档），受害者 hurtFull 类型 3 → 36 弧线 → 42 倒地翻滚链；wallHit 扩 125/135/89/178/179→34、147/155/158/187/104 速度反转。
- `SeqTable.hx`：新增 48/49（F24）、75 持人待机（59/60 交替）、60 被抓地面帧梯（16/17/33）、33 受击硬直；transitionNext(200)→75。
- `Aids.hx`：新增 GETUP=48/GETUP_MOVE=49/HELD_GROUND=60/HOLD_WAIT=75/S33=33，44..47 注释订正为俯/仰卧系（27/28/72/73 保留常量但不再用于倒地）。
- `CpuBrain.hx`：倒地/被抓不输入、起身中按目标方向移动（49）。
- `AutoTest.hx`：开战前等待 Assets.loadAll 的 CG 回调（同步战斗循环会阻塞事件队列，资源在循环内永不到达）；`JumpTest.hx` 循环补 commitState。

### 验证

- `haxe project.hxml` 通过；`?autotest=1`（StatePhysics **10/10** + 战斗闭环 PASS，常规与 `&seven=1` 各两轮）、`?jumptest=1`（46px 全跳/29px 短跳/坠坑）、StoryFlowTest 8/8 全过，无 JS 异常。
- 新增回归：击飞→落地分派→42 翻滚→44/45 卧倒→48 起身→待机 全链；127/128/134/144/146/129 威力按 C 公式逐项断言。
- `?battle=1` WebGL 冒烟 ×2 帧差异 20.7%（角色/相机在动）；截图 judge：双角色图块整齐、无品红/花屏、HUD 完整。
- autotest 战斗轨迹（t=500..4000）：命中/击飞/倒地(44/45)/翻滚(42)/起身(48)/落地缓冲(50)/防御(77)/四段连击(181)/抓投(134→60→甩投→36→42) 全部流转。

### 仍存偏差（本轮新增/更新）

- 击退速度为复刻近似（原版击翻强化「类型 1/3/5 空中×2 地面×3」已接线到防御击退，普通命中击退基数无原始数值）。
- 受击硬直 +474 冻结期间原版靠绘制层滑动（仅视觉），复刻改为冻结后真实速度滑行——观感近似。
- 投技释放统一 16 tick（原版按流派 16..64）；57/58 的 TY 分支脚本、59/60 的 +324 四套脚本、压制 54/55、骑乘指令链未实装；132/133/148 对 +470 的加时未接（招式未实装）。
- 擂台垫地形奔跑转身分派、61 反弹小跳、102/118 落地目标分派等次要 case 未接。
- 命中冷却槽 C 侧 +452=255 哨兵的精确语义未完全核实，复刻用 serial+600 tick 等价模型。

## 抓取系统对齐 C 原语义 + 战斗音效挂点重接（2026-09-01 第十四轮）

### 根因（用户报告「远处被 CPU 瞬间抓到身边击飞」+「音效很多使用错误」）
1. **抓取条件完全错位**：第十三轮把 134 当「近身抓捕」——任意站立目标水平 26px 内、无纵深/高度/朝向校验，出拳/踢即捕获→同步位置→16 tick 自动甩飞。C 侧真相：134 是对**弯腰硬直态(AID==15)**目标的近身重击动画（sub_474032：AID==15 + 不同队 + |dx|<32px、|dz|≤16px、|dy|≤5px），**无任何捕获**；真正抓人是 A+C（sub_447276 索敌：射程按体格 1600/3200/1200/2400、|Δwy|≤500、|Δwz|≤800、目标在面前、排除表+AID≥123 全排除），成功 → 攻 57(面对面)/58(背后) + 受害 59/60（按双方朝向关系分流）。
2. **75/60 状态角色错用**：75 是被持释放待机（54/55 超时去向），60 是被抓·背后（58 配对）；旧实现拿 75 当持人态、60 当万能被抓态。
3. **音效挂点系统性错误**（resref §2.2 旧表五处锚点误注连带）：命中随机 Hit01-08（原版=受方按击飞类型 Hit02/Hit01，且仅受方结算一处）；防御 Guard0X 随机（原版固定 Guard01、破防不播）；撞墙 "Hit"（404 + 原版=Down02）；起跑 Dash（原版起跑无声、Dash 仅 BO1 脚步声）；命中音双响（Battle.applyHit 与 hurtFull 各一次）。

### 实现
- `Battle.findGrabTarget` → sub_447276 全语义（射程按 bossType、wy/wz 门、面前判定、排除表、AID≥123 排除）；新增 `findBendTarget`（sub_474032）。
- `Fighter.grab()`（A+C）：成功 → 57/59 或 58/60 配对 + Tsukami；落空 → 落到普通拳树（无音效，C 无 else 分支）。`punchAttack/kickAttack` 的抓捕改 134 判定（仅弯腰目标，纯攻击）；0x2F→182 需 findGrabTarget 命中。
- `tickState`：57/58 按 TY 计时退出（57:81/60/8/40→3/4；58:64/56/20/16→3/4，TY3 tick16 播 Sliding）+ 配对脱离即退；60 按 +324（TY3 tick16→61 反弹 vx=±600/vz=-50；tick24 摔击 Hit02/Hit03；54/35/34 释放→44）；59 简化 tick28 摔伤(Hit03)→44；182 tick21 抛体（hurtFull type 3 + 朝向校正）；61 出口改 45（C +436==2&&tick>10）。
- `syncHeld` 重写：59=攻方正前 16px 面对面、60=背后 16px 同朝向，三轴强制+清速度（C 16823-16848），翻面即镜像瞬移。
- 删除 `Battle.detectThrows`（16 tick 自动甩投机制整体废弃）。
- 音效：hurtFull 增 `?se` 覆盖参，默认 type==1→Hit02 否则 Hit01；guard 破防分流不播 Guard01；wallHit→Down02；落地音补齐（Down01 触地/首弹族、88/89 首弹 Hit03、151/152 Down03、110 首弹 Hit02）；applyHit 去播音（去双响）；startRun 去 Dash。

### 验证
- StatePhysicsTest 9/9、StoryFlow 8/8、autotest 普通与 seven 模式 PASS；`Sound/Hit.wav 404` 消失。
- autotest 日志可见新抓取链：58+60 配对持入 → 掉血 → 44 卧倒 → 48 起身。
- cdpshot（非导航式）截战斗页会因后台标签 rAF 节流得到冻结帧（两拍 0% diff）——战斗截图改用 `tools/cdpshot_gl.mjs`（带导航 + rAF 同步），双拍 diff 1.07%；视觉判定 PASS。

### 遗留偏差
- 57 骑乘 tick1 伤害基数（TY0→28…×投力×+258）、59/60 的 +324 四套脚本细节（弹跳链/朝向同步/结局差异）取统一近似：59 全 TY tick28 结局、60 摔击统一 tick24。
- 出招 Karaburi 统一在 attack() 入口播（原版按招固定 tick 1..10，且 144/145/165/166 等各有分站点）；Special01-21 数据驱动 SE（动画事件 opcode 0x10）未实装。
- 52/53/54/55 压制链（轻击命中+前走 → 弯腰目标自动压制）、冲刺抓 167、抓持中按键派生（52→57 骑乘、53/56→58 投）未实装。
- 136/137/138 弹跳的「Down01+伤害」只接了音，未接伤害；落水 SplashDown（tile 类型 11）未接。

## 2026-09 命中判定帧矩形对齐 + 受击结算按 C 重做

### 命中框（hitbox）与帧对不上——根因与修复
- **根因**：`Fighter.attackBox()/hurtBox()` 的镜像分支用反。C 侧文件矩形 = 朝向 0（原生朝左）框，x 正=屏幕右、前向为负；朝向 1（镜像）槽 = `(-right, -left)` 取负交换（加载器 60194-60231）。remake 原来在 facing>0（朝右）时反而用未镜像原框 → 攻击框永远在角色背后。已按 C 分支对调（Fighter.hx attackBox/hurtBox），facing≤0 用原框、facing>0 用 (-right,-left)。
- `hurtBox()` 全零矩形 → `null` 不命中（C 38304），不再回退 8×48 默认框。
- 纵深容差从固定 12px 改为攻方 +250：每态入口默认 5px（13087），逐招覆盖（151/161/163/169→10、154→12、164→6、165→9；onEnterState）。detectAttacks 用 `atk.attackDepth`。
- 命中冷却模型不变（claimHit serial+600/连打 8 tick）。
- **落地单侧判定**：`integrateZ` 的"上一帧在地面之上"跨线模型在水平漂过抬升地形时永久失效（低于该列地面后 `-prevWz >= groundZ` 永不成立 → 永坠）。改为 C 语义单侧判定：`usedVz >= 0 && -wz <= groundZ` 即落。
- **弹跳 wz 重置**：`tryLandBounce` 按 C 先写 `wz = -groundZ - 1`（弹回地面上方 1 单位，17377-17434）再写反弹速度；37/88 弹跳次数改为 C 的 `++436` ==1 才弹（一次）。
- 边界立面墙/出图上方的空中角色：向图内回退采样最近可行走地面作为落点（否则边界夹持 + 墙格不可站立 → 永坠）。
- 新增 `?debugbox=1` 调试覆盖层（BattleScene）：红=攻击框、绿=受击框，charRoot 空间绘制（t/b 再减 wz/100 防双算）。

### 受击逻辑按 C 重做（sub_407756 / sub_4097FE / sub_4126CE）
- **连击分级**（类型 0/-1 不再固定 12）：新增 `comboMeter(+216)/comboTimer(+220)`——命中 +216 += 伤害≥3?伤害:3、+220==0 装 180；每 tick 递减归零清计量并装填霸体（特技 0x80→5次/30、0x81→8次/50）；起身 48/49 清零。分派：>30→36；空中 ≤20→16 / 21..30→34；地面 >26 或 AID 135/89→34、≤12→14（→弯腰 15 可被 134 抓）、13..26→15。
- **类型→状态全表按 C**（12145-12238）：1→37、2→34、3→36、4→17、5→35、6→18、7→19、8→20、9→21、10→22、11→39、12→30（+受害朝向/方向取反）、13→33、14→23、15→20、16→21、17→40。
- **降级抵抗**（12255-12262）：受害 AID∈{55,61,78,79,136,137,138} 只扣血不换态；受害 AID∈(31,43) 时新态号 ≤ 当前则维持（超杀 +259 升级路径未接，恒 v20=0）。
- **击退速度按 C 入口表**（reactTo）：14 ±100/滑退、15 全停、16 ±100/-180/g30、17..25 系描述符 ±300/-550（19 特例 ±100/-800）、30 ±400/-150、33 ±200/-250、34 ±200/-500/g40、35 ±100/-700、36 ±400/-300、37 ±400/-620/g40、39 ±600/-600（g0+出屏机制未接，以 g30 近似）、40 每 tick +348=800 + tick8 +436=1（tickState）。
- **落地分派订正**：39 从 44/45 组移到 42 组（36/39/30→42）；新增 30→42、40→46（+436≥1）。37/88 弹跳一次后 44/45。
- **hitStop 按 C**（12589-12629）：受害=美铃 → 连打 7/其余 11；美铃攻方 → 7；常规 → a3+28（攻方 +256默认 6）；**连打（-1）无停顿**；霸体受害 7/11。攻方停顿同步（applyHit）。受击后 `invuln=12` 撤销（C 无此机制，靠命中冷却槽）。
- 防御击退击翻强化订正：类型 1/3/5 空中 ×2 / 地面 ×3（原 remake 两侧同为 ×2/×3 混用）。

### 验证
- `?autotest=1` PASS（4000 tick 命中 86 次，双方持续交互无卡死；修复前因镜像反置命中率仅 12 且出现永坠卡 37）；STATEPHYS 9 项 + StoryFlowTest 全 PASS。
- debugbox 数值验收（同帧 JSON+截图配对，纯 Node/zlib 像素检测）：地面角色绿框贴身、红框套在伸出拳上且随 facing 正确镜像（facing=+1 与 -1 逐像素对称），覆盖层与逻辑框偏差 ≤1 物理像素；22 张采样无红框在身后。

### 已知近似 / 未接线
- 39 的 g0+出屏回场机制以 g30 弧线近似；12→30 表里反转（类型 12）当前无出招源（+248 无人写 12），仅状态链就绪。
- 武器掉落（被击掉械 sub_41F6DE）未接（武器系统整体未实装）；a3+48 特殊受害者状态强写（+66 系）未接。
- 逐招 +250 覆盖表中 91/112/114/169/202/205 复刻未出招，仅记档。

## 2026-09 地图数据读取修复 + 人物↔地形交互 + 选图轮盘 UI（第十五轮）

### 地图读取修复（StageData.hx / StageMap.hx）
- **height 有符号化 bug（核心）**：解析器把 height 当 int8（`>=128 → -256`），而 C 按无符号 u8 用——Stage02 t2h255×80（带电围栏墙）、Stage04/08 t0h255×64、Stage11/12 h255 墙全部被 `isPitCell(height<0)` 误判成坑（角色掉出场地）。改为无符号：`height==255 → 4*255=1020≥WALL`（sub_486633 自然返回）；即死坑仅 `terrain7 && height==255` → -1020。`isPitCell` 移除 height<0 / terrain10 / terrain255 特判（terrain 10 是落穴传送格、255 引擎不读）。
- **headerByte13 基线**：v2 头 byte13 之前被忽略；Stage+36 = `176−8H+4*byte13`（sub_486189:66048），实测仅 Stage09=8（anchor 112）。`StageMap.anchorY()` 已接入（Stage09 视觉验证脚底贴地）。
- **v0 水格误挂伤害线**：terrain 11/12 原来错误推导 `damageFloorId=1`（水上站立被电）。C 的推导只写 drawOmit=8 + vx∓30 + flags=12，不挂线；修复后水面只推流。另 v1（11B/格）伤害线推导对 version<2 全部生效（此前只 v0 分支做）。
- **伤害线表补全**：DamageFloorEntry 增加 `modes[6]`（磁盘 byte19..24 的「方向×10+运算」模式字节）；byte10 语义订正为**触发掩码**（bit0 站立/bit1 撞入/bit2-3 火花）。DEFAULT_V0 六条整表重写（旧表把 21/42 当 flags、vy 与 vh 混、maxVx/maxVy 错位；新值逐字节对照 Stage09-13 内嵌表与 sub_482427）。坡度/地面公式勘误写回 formats.md §5.1/§5.2（系数 1/2/4 档位、sub_486724 不存在、GroundY 公式构成）。

### 人物↔地形交互（Fighter.hx / Battle.hx / StageMap.hx）
- **伤害地面完整结算** `applyDamageFloor` 按 sub_42455B 重写：触发三路径（站立/倒卧 bit0 每 tick、撞入阻挡格 bit1、倒地落地 type≥2 立即再结算）；六参数方向模式写 {velX,velY,velZ,decX,decY,gravity}（方向 1 恒+/2 情境推向屏幕/纵深中心/3 按朝向/4 保持符号；运算 1 写/2 累加/3 百分比）；maxVx/maxVy 幅值钳制；伤害=base（平均 LVL 因子留接口，shipped 全 0）；type→AID 映射 1→38..10→19 经 reactTo 复用受击入口；SE=seNo 14→Explosion01 / 19→Down02（系统 SE 表装载序核实）；无 hitstop/无敌帧。落水音 SplashDown（terrain11 落地）。
- **传送带**：跨格换向动量交接（同号 += 旧−新、异号 += 旧，一次性 bufX 补偿）；冰坡（terrain13+slope）pushVx 覆写为下坡推力 ∓(30/60/120)。
- **摩擦 A/B 双语义**：落地/无加速衰减按格 frictionA（普通 50 砍半急停、冰 90 保留 90% 长滑）；冰面（fricB<100）走跑位移经 iceLag 注入率渐进（每 tick += velX*B/100、钳到目标速度），离开走跑/冰面时并入持久速度。普通格行为与修复前逐字节一致（autotest 回归通过）。
- 撞墙（WALL 阻挡处）触发 bit1 伤害线结算（电网围栏）。

### 选图 UI 按 C 逆向重做（StageSelectState.hx 全量重写；状态 9）
- 旧实现（13 关 5×3 网格、64×32 缩略图假设、可取消）废弃。新实现按 init sub_451AF1 / 帧 sub_452368：**「?」+13 关=14 项单行水平轮盘**，缩略图 32×32，裁剪窗 (88,112)-(232,144)，选中项恒居中央；左右=8 帧×8px 横滑后 ±1，上下=回弹动画中点 ±10；System04 砖排背景（UiKit.menuBackground 已实现 sub_451EB5）+ 双黑窗 sub_452045（标题窗 (10,2,20,4)、主窗 (7,8,27,12)）；名称行=选中关 #NAME 居中 y94、底部黑带静态 #HELP @ (24,208)（PC 版无滚动字幕）；「?」确认 → stageId 随机 1..13（C 延迟到战斗装载 rand%13+1，remake 在确认时取随机，等价）；**无取消键**；BGM CharSel（原 Menu）；随机图块=StageSelect.bmp tile1。Game.gotoStageSelect BGM 同步修正。
- **轮盘幽灵框修复**：所有 14 张缩略图常驻 mask 子树，非当前 4 槽位的留在默认 (0,0)=屏幕 x88 叠画成鬼影——renderStrip 先全部 `visible=false` 再点亮 4 槽。
- `?battle=1&stage=N` 调试参数（Main.hx）+ `?probe=1`（BattleScene 暴露 window.__kdBattle）。

### 验证
- `?autotest=1&seven=1` PASS（229 命中）；STATEPHYS 9/9、StoryFlowTest 8/8；全流程 0 JS 异常。
- 数值验收（probe+eval）：stage2 walls=80/pits=0（修复前墙=坑）、stage9 anchor=112 且脚底贴地、stage11 walls=50/pits=89 精确、stage6 水 damageFloorAt=null、stage5 冰 fricB=10+冰坡推力 60、stage1 回归 anchor=80。
- 选图截图比对参考图（_screenshots/stagesel_*.png）：sel=0 [S13|?|S01]+ランダム；sel=1 [?|S01|S02]+ノーマルステージ+静态 HELP——与图 1 布局一致；确认→进战斗（随机关）。

### 已知近似 / 未接线
- 传送带对走跑态的施放沿用"每 tick 施加"模型（C 的 byte178 自由物理态门控未逐路径还原，仅动量交接按 C）；起跳继承传送带动量未接。
- 落穴（terrain10）连接表 = StageXX_Obj.txt `#ETCDATA` 段已实装（`StageData` 解析 → `Battle.tickStageEtcData`，链见 logic.md）；关卡用户 wav（seType1）未接；`maxFricA` 语义勘误为 AI 追击系数并已接线（非投掷速度）。伤害线 flags&0xC 已接（清条带 + 藏 BOMB + 白闪）。
- 胜抜き场地预选（状态 21 sub_472FC4/sub_47336A）仍用旧 UI 骨架，未按本轮轮盘样式对齐。

## 2026-09 战斗 HUD 按 sub_443E80 完善（第十六轮）

### 修复/补齐（BattleHud.hx 按 C 重写，验证见下）
- **美铃专用脸**：bossType==1 画 System02 (64,8,16,16) 整块脸（原调色板、无五官）——此前整槽漏画面部。
- **库存数字**：packed HP 高字节 v25>0 时 KFont 画于 `x=xLeft+64−8*len, y=v28+10`（C sub_47B7ED ASCII 右对齐）；每槽独立对象（初版单实例被槽 1 的 v25==0 分支隐藏——已修）。
- **底框肤色组重映射**：`Assets.system02SkinStrip(skinId)` 以 SkinColor.txt 条目重映射 System02 (0,8,64,16) 条带调色板（Bmp2Tile 按调色板哈希缓存），普通/DD/坠穴底框都取自该条带；美铃脸不重映射、Face.bmp 不重映射（同 C sub_466A41）。本发行版 CharData 全角色 skin=0，视觉与原调色板等价。
- **气条（DD 专用）**：底 (0,32,48,8) @ (xLeft+17,v28+18) + 填充 (48,32) 宽 48*ki/300 + 标记 (96,32,8,8) @ (xLeft+49,v28+14) + 等级字 (104+8*(ki/100),32) "0".."3" @ (xLeft+57,v28+14)。System02 调色板 0 号=绿 (0,130,0) 即透明键（tile 的"绿框"实为透明边）。
- **气条玩法接线**（Fighter.addKi，仅 bossType 2/3、clamp 0..300）：hurtFull 攻守双方 +dmg/5+1（sub_41261C L16543/16547）；setState 行动 id>83 +5、id>203 另 −100（L13094-13098）；等级跨越播 SE（3 级 Click=表1、1/2 级 Command01=表46）。超必杀发动门 ki≥100（L10888）未接（出招表未实装 204-206）。
- **挑衅台词气泡**：Fighter.tauntId/tauntTimer（+556/+557），SELECT 键按下随机玩家台词 1..3（60 帧 + Command01）；HUD 涂黑 (xLeft+16,v28+14)-(xLeft+64,v28+24) alpha 0x20 + 台词 @ (xLeft+16,v28+16)。CPU 回应台词（128..133）显示已支持、写点未接。
- **生存模式专用 HUD**（hud.survivalMode=C mode3）：仅画槽 0（L38403）+ 统计块「ただいまのきろく N 人 / さいこうきろく M 人」@ (105/185/209,190/206)；连胜 = battle.survivalStreak，最高纪录为会话内近似（原版按难度存 KD.ini SurvivalRecord*）。System01_S 缺文件 → 底图 System01（同 C 回退）。
- **KO 横幅移除**：showKo（"NAME KO!"）为复刻自创，C 无此元素（KO → 该槽消失，结束走 WIN 文本）——已删。
- **WIN 阶段压暗**（BattleState）：winTick<240 且 mode!=生存 → (0,168,320,72) 黑 alpha 0x20 恒显（L41323-41326）。
- 标签语义核实：+164 = isCPU 旗标（非 boss/KO）→ CPU 槽显 "ＣＰＵ"、人类槽显 "数字Ｐ"——复刻原判定（brain!=null||playerIdx<0）恰好一致，未改。
- 调试参数（BattleScene stage.load 内）：&boss=1|2 强制 bossType、&ki=N、&stock=N、&taunt=N、&mode=N（Main.hx）+ &pause=1（seek 后冻结逻辑，瞬态 HUD 截图用）。

### 验证
- 逐像素合成对比：气条区域 (25,200) 48x8 以 System02 原图+透明键自建期望图与截图 diff = 0（差异 29px 全为未纳入期望图的标记/等级字 tile）；肤色/三色 HP 条/满血紫条数值吻合。
- hud_stock（slot0 "3" 16 白 px、slot1 无）、hud_survival（仅槽 0 + 统计块标签/数字）、hud_taunt（气泡 117 白 px，需 &pause=1 冻结 60 帧瞬态）；?autotest=1 PASS（62 hits）0 JS 异常。
- 未逐项截图：美铃脸（boss=1 捕获过 hud_misuzu，脸区内容与 System02 (64,8) 黑发块吻合）、WIN 压暗（纯矩形）。

### 已知近似 / 未接线
- 勝抜き名次/点数显示（char+13052 名次标记、"位"/"点"、分数 +580）未接——复刻勝抜き战绩表体系未实装；气条被名次标记抑制的联动随本项缺省。
- CPU 回应台词（128..133）写点未定位（推测 AI 回应走 sub_4210A8）；玩家挑衅三写点 L10563-10571 的具体按键组合未逐条还原（复刻近似为 SELECT 随机一句）。
- 超必杀 204/205/206 发动门（ki≥100）未接；生存最高纪录未持久化（会话内 max 近似）。~~KO → 该槽消失~~（2026-09 复核为误记：sub_443E80 行可见性无 KO 门，KO 后槽位继续绘制、空血条）。

## 2026-09 状态机四项按 C 还原（第十八轮）

### ①走/跑失地 → SA=50 下落（Fighter.hx startFreeFall）
- integrateZ 站立分支/移动分支/坑分支按 C LABEL_565（17850-17978）重做：非空中且脚底离地 ≥800（8px）→ 保留态名单 {44-47,55,78/79,59/60（含 84/85/99/100/104/118 等复刻已实装者）} 只置空中，其余直写 SA=50（GRAB1）+ bufX/bufY 清零；落地 default 分支补 C 的输入分支（50 落地按住方向仅贴地保持续走，否则缓冲）。DROP_TOL 3px→800 对齐 C 吸附阈值。moveAxisY 坑分支旧 `actionId=RUN` hack 删除。
- 下落动画 = 状态 50 帧规则（前 6 tick 行走帧、tick≥6 切 25），与 C 一致。

### ②hitType（+248）逐招实证重写（Battle.hx）
- 旧表把 157/159/160/161/162/97/187/200 近似为 1（37 重击飞）→ 全部按 2026-09 全量核查改写：157/162/200→0、160→-1、161→2、97→空2/地3、159→2(TY3→3)、187→2、164→2(条件3)、85→按 TY 10/7/8/9/6；补 147/149/169→1、158→3、168/177/188→-1、17/23/24/25→4/14/15/16、201→7、154 BO2/3→12 等（全表见 docs/logic.md §3.6 4a）。123/124 等普通拳踢维持 0。
- 验证（tools/statetest.mjs）：新鲜连击拳→14（不再击飞）；连击>30→36；冲刺拳→36（弧线 vz=-300 保持）。

### ③躺地受击与起身翻滚
- 躺地受击与站立**同管线**（C 12239-12330 对 44/45/46/47/0/1 无豁免，命中检测也无排除）——复刻无需特判，statetest 证实击躺地体按连击分级反应（14→3）。落地死亡特判（landDispatch 强制俯卧）删除，改由死亡前置路由。
- 起身翻滚（48 tick1 方向→49）：C 轴 +224/+225 每 tick 跟随输入（10517-10557 无使能门控、松开立即清零），倒地期间按住方向 → 起身 tick1 电平判定转 49——**复刻原实现即 C 行为**。真正的缺陷在 commitState 链式提交吞掉新态 tick1（44→48 链入后 tickState 未跑，方向判定永失）→ 链式提交后补跑 tickState（Fighter.hx）。
- 验证：按住方向起身→49 翻滚；松开→48 十 tick→3 站起。

### ④KO 链 78/79→80 闪烁消失 + 随机掉落/拾取（新实装）
- 死亡不再冻结/强制俯卧：hurtFull 致死只钳 hp、反应照常分派（sub_41261C 16536-16554），ko() 只置旗标；tickState 死亡前置（13069-13076）44..47 且 dead → 78/79；78/79 闪烁（+176=tick/5%2 → FighterSprite.applyBlink 本体隔帧隐藏、影子常显）+ tick==3 GoodBy 音 + tick≥80 → 80；80 onEnterState → battle.onFighterGone 掉落。渲染层 actionId==80 全跳（sub_40230C 10110）。
- 终局判定改 AID∈{78,79,80}（sub_41BE56 语义）：checkFinish/trackElim/updateCamera 用 gone()；tickBattle 终局后仍跑步骤 1-3（死亡链/物理/掉落继续，交互停止）——旧实现 finished 即冻结会卡死击飞弧线。
- 道具系统（Battle.hx）：池 + onFighterGone（mode 0/1/4 + Config.itemSpawn + 非空中；22 类均匀随机 + 三排除门）+ findItemNear（|dx|≤16/|dy|≤5/|dz|≤4）+ consumeItem（22 类效果表按 C 21036-21204，v=0x88 效果×2；Click 音 + 移除）+ 寿命 480/≥300 闪烁。Fighter.tick 拾取钩（10814-10821 门：非美铃/未持械/未抱人，行走/奔跑/跳跃态）。渲染：Item.bmp 16×16×8 列 tile（Bmp2Tile "item"），世界位 (x−8, anchorY+y−16−z) 无影子。
- HUD：KO 不隐藏槽位（复刻本就如此，保持；remake.md 十六轮误记已勘正）。

### 验证
- tools/statetest.mjs（新回归）：react fresh=14/hot=36/dash=36；躺地受击 dmg+分级反应；起身翻滚 held→49 / released→3；走失地→50→落地续走；KO 链 44→78(+1tick)→80(+80tick)→掉落(type4)→踩上拾取(踢+15，与 C 表 type4:+504+15v 吻合)。
- 既有回归全过：holdtest（抱持四链+dashLaunch vz=-300）、?autotest=1（AUTOTEST PASS 161 hits + STATEPHYS 10 项 + StoryFlow 8 项）、0 JS 异常。
- 视觉核对（子代理）：掉落物贴图/78-79 闪烁（影子常显）/80 全消失截图确认。

### 已知近似 / 未接线
- 162/200 无 +248 写点（残留语义）复刻按 0；181 多段取 -1；164 条件 3 分支（+237）取 2。
- 站立死亡（C 边缘态）在复刻中不可再被命中（detectAttacks 排除 dead）——C 中击倒类再命中可把站立死体送入倒地链；拾取弯腰演出 SA=27 未复刻（效果即时）；气泡 sub_4561A5 未接。
- 道具效果字段缺失映射：+510 武投（17/19/22）无字段跳过；22 的 9 属性按复刻 7 字段近似；15 无敌闪烁按 tick/5 近似 C 的先快后慢；21 复活按满血 revive 近似 sub_41D697。
- CPU 拾取无 AI 意图模式 4（去捡道具）寻路，仅路过可捡。

## 2026-09 战斗数值与抱持链按 C 还原（第十七轮）

### HP / 血条（Fighter.packedHp 重写）
- **word 模型勘误落地**：+214 = +500（MaxHP）**原值**直灌（sub_417763→sub_41D61F 20728-20747，旧记录 min(255,·) 有误）；扣血 sub_41261C（16538-16541）对整个 word 减、低字节不足向库存借位；KO = word==0。packedHp() 改为直接返回 hp（HUD 按 v25=word/256、v26=word%256 分解的逻辑本就正确，无需改）。HP<255 的角色开局不满条（v26=MaxHP），与原版一致。
- &stock=N 调试参数改为注入 hp = N*256+200（库存数字经 word 高位显示）。
- 成长范围核实：sub_41D84A 成长块仅故事 mode==0 CPU（+168==0）；玩家角色档案直灌；对战/生存/勝抜き无人成长，属性 = CharData + 流派补正（20901-20928）。

### 伤害偏低修复（Battle.hx）
- **流派补正补齐**：Fighter.setChar(styleBonus=true) 按 typeId 加成（0→P/K/T+5、1→P+15、2→K+15、3→T+15、4→+20/防+10）；故事玩家（playerDef 档案定稿值）传 false 不重复加成；故事 boss bossType 赋值后调 applyBossBonus()（BT3/4→P/K/T+20、防+10，20922-20928）。
- **125/126 奔跑拳踢**：attackPower = 属性+属性×敏/200（27009-27012/27165-27175，旧值无敏加成）；hitType 0/1 → **3**（27013/27177，BO2/3→0）——受害者从 37（vz=-620+首弹-400 高抛）改为 36（±400/-300 弧线翻滚），修复"冲刺 A/B 击飞过高"。
- hitType 表按 C 写入点扩充：132/133/139/168/174/175→0；131/140/141/150/151/154→1；135/164→2；152→17；156→5；170/176-179/181→-1；84/85→1。
- 57/58（骑乘/投技）TY 伤害基数入 attackPower：57 TY0..3→28/27/26/30、58→38/35/30/40（×投/100，13809-13813/14444 区）；命中冷却 57/58→12 tick（多段编排）。

### 抱持链新实装（52-56 / 62/63 / 89/135）
- **入口**（Battle.applyHit + resolveHolds）：空手按前方向、击飞类型 0 命中（134 自身类型 1 不触发）→ holdPending（40 tick 窗口）；目标命中后连击计量落在 13..26 → 弯腰 15 → 转 52/53（攻者朝向==目标→53 背后抱、不同→52 正面、美铃体格恒 52）+ 受害 54/55。**转换用 setStateHard 直写**（C sub_41242D/412502 直写 +432 不经受击管线）——用 setState pending 会被受害者 hitStop 冻结提交、持人者配对检查（52↔54）tick=121 强制解散（实测踩坑）。
- **状态脚本**：52/53 帧 F29（美铃 F52 走 boss 重映射）、>120→IDLE_WINK+释放、配对破坏→tick=121；54 帧 F14、55 帧 F34（持人者 56 期间 tick/10%2+34，resolveFrame 覆写）、无挣脱、>120→75；56 帧 tick≥10?30:43、目标须 55、脱离→WALK。syncHeld 扩展：54/55 吸附攻者身前 16px（54 面对面仅美铃体格转朝向、55 保持朝向）。
- **持人输入**（Fighter.tick 新 case）：A→57（52 骑乘）/58（53,56 投技）、B→62/63 摇耍、方向→56 举头顶（仅 53/56）、56 松方向→53、56 中方向移动 walkV()。
- **摇耍/痉挛**：62/63 tick1 强制受害 135/89 并释放、tick≥30→IDLE_WINK（原 IDLE 按 C 改 4）；89/135 由"旋转打飞"更名 CONVULSE/CONVULSE2（C 27990-28043 = 痉挛走动：±180、帧 36/37/38、135>240/89>120→42），tryLandBounce 的 37 式弹跳分支移除（旧映射 88/119 之误）。
- **受击释放链**（hurtFull）：第三方命中持人者→受害 75；第三方命中被持者→持人者 4+自己释放；**持人者自身编排命中（from==heldBy）不释放**——否则 57/58 编排第一击就散架。55 保持换态免役（只扣血）。
- Aids 新增 HOLD_FRONT(52)/HOLD_BACK(53)/HELD_FRONT2(54)/HELD_BACK2(55)/HOLD_CARRY(56)；SeqTable 新增 52-56 帧定义、89/135 改三帧循环。

### 验证（tools/holdtest.mjs 新沉淀）
- HP word：packedHp===max(0,hp) ✓；流派补正：くにお P39/K47/T35→44/52/40 ✓。
- 抱持链（弯腰 15 + combo 12 布景、单次按键）：按前+B 命中→53/55 建链 ✓；B→63、受害→89 痉挛+释放 ✓；A→57 骑乘+编排命中伤害 ✓；A→58 投技→受害 75 ✓；方向→56 举头顶、松方向→53、全程持链 ✓；第三方命中→持人者掉链 ✓。
- 冲刺拳 126 命中→受害 pending 36、vz=-300 精确（旧 37/-620）✓。
- ?autotest=1 PASS、STATEPHYS 9 项 PASS、StoryFlow 8 checks PASS。
- **JS 调试踩坑**：从控制台写 f.x 不生效（Haxe 访问器影子字段），必须写 f.wx（=px*100）/f.wz；布景连击计量决定命中分级（≤12→14、13..26→15、>30→36）。

### 已知近似 / 未接线
- 126 的体格1（+195==1）减半分支未接（CharacterDef 无体格字段）；BO2/3 减速分支已接 hitType。
- 骑乘 57/投技 58 的 C 多段编排（拖挂参数逐段改写+受害脚本伤害点）以"攻击帧命中 + TY 计时退出"近似；52 链首次编排命中后按释放规则散链，A+C 链（59/60）行为不变。
- 62/63 摇耍帧自带攻击矩形 → 释放瞬间可能对被摇者多结算一次伤害（C 摇耍无直接伤害，135 入场 +240=10 是痉挛者自身攻击数据，未接）。
- CPU 抱持与玩家同路径（CpuBrain 按方向踢弯腰目标可触发），无 AI 专用倾向调参。

## 2026-09 输入合成/命中冷却/投技链对齐（第十九轮）

### 输入：T4(A+B)/T5(A+C) 专用键接线 + 跳跃容差
- **C 侧纠错**（Explore 逐行核实，logic.md §2.2/§2.4 已重写）：+233/+234 是键位设置的**独立物理键** Trigger4/Trigger5（默认 1P=Q/W，KD.ini 实例 1P=U/I），非「A/B 合成槽」；按下时复制步（10485-10494）同 tick 点亮对应按钮计时器。真实 A+B 双键**容差 0 tick**（先按者当 tick 出招并在提交层 default 12976-12983 清 +400/+404）——原版键盘跳靠 T4 键。旧 §2.4「A+B 同按 → +233=5 跳合成键」系把 Select 门控的**合体技邀请**块（10559-10597，+233=5 为死写）误读成跳的来源。
- **PlayerInput**：sample() 读槽 7/8，T4 → a/b 同沿、T5 → a/c 同沿（跳 = 既有同 tick 双沿检测；T5 = 抓投/防御路径）。1P 默认 Z/X、KD.ini 覆盖为 U/I；2P 默认 T4/T5 由 K/L 改 Q/E（避让 1P 踢/防物理键冲突）。
- **AB 错拍容差（复刻扩充，C 无）**：基础拳/踢（123/124）起手 4 tick 内另一键新按且双键仍按住 → tickState 改判 tryJump（错拍 1..3 tick 的键盘双按可起跳）；超窗、特技升级招（144/145/181 等）、134 近身抓投不改判。单键出招路径不变（实测 124/123 保持）。
- 短跳（起跳 8 tick 内松拳/踢任一 → vz 减半一次）此前已实现，本轮核实与 C 13288-13294 一致（OR 语义）。

### 命中冷却模型重写（Battle.claimHit）
- C +453..460 = **动作域封锁**（255 哨兵不递减 11908-11912，各招 tick1 memset 清槽）→ 复刻 serial 锁（换动作解封），去掉旧「600 tick 定时」。
- 连打系改为**周期清槽表**（rehitClear，按攻方 animTick）：144/145 每 4 tick；166 tick 2/8/16/22（C 30936-30942 间隔 6/8/6）。旧「固定 8 tick 冷却」把连打频率砍半。
- 真冷却（cooldownOf）：147=12、204=5、205=8、154/155/156/202=8/5/10/8（仅 BO2/3 否则动作域封锁）、201 恒封锁；57/58 保留 12 tick 复刻近似（C 为 tick1 脚本直扣无冷却概念）。
- 145 变体节奏（变体1 周期7/变体4 周期6）近似取默认周期 4（变体号在复刻侧无载体）。

### 投技链动画/退出对齐（SeqTable + Fighter.tickState）
- **59/60 受抓侧变体**（+324=攻方流派 → stateArg1，grab()/182 捕获时写入；resolveFrame 按 stateArg1 选 ty 行）：59 新增 TY1（15/16/17）/TY2（14/22/33）/TY3（13/71/19/17）行，TY0 行改 ty=0 挂标；60 同（TY1 18 主体+24..34 F17、TY2、TY3 16/17）。
- **59 退出/伤害按变体**（此前一刀切 tick28）：TY1 tick5/24 伤害（+242/3、2×+242/3 近似）+ tick28→44；TY3 tick16 伤害 + ≥40→44；TY2 近似 tick34 释放；TY0 tick49 伤害 + tick56 弹开（velX 600×攻方朝向）+ >100→3。
- **58 TY3 释放/退场分离**：tick16 音(Sliding)+dropHeld，攻方动画继续到 ≥44 才退场（C 14569-14641）；其余 TY 计时退出不变。52/53 超时退出 IDLE_WINK→**IDLE**（C SA=3，15666-15671）。
- **61 被抓反弹事件化**：SeqTable 改 F49 保持；落地置位（landDispatch）+ animTick 重置 → 下 tick 打击事件 F28+音+scriptDamage（C 14932）；stateArg0==2（60 TY3 反弹入口）保留 tick≥10→45。伤害来源 = 反弹时记录的攻方槽位（stateArg1）。
- **scriptDamage 新增**（sub_41261C 16536-16554）：编排直扣血——不走红管受击（无反应分派/hitStop/霸体），59/60/61 脚本伤害改走此路径；此前 hurtFull 会在被持态挂 pending 反应态、提交后破坏配对。
- 帧表修正：56 循环周期 [[10,43],[10,30]]（C tick==20 归零）；71 的 249 段 6 tick（3..8）；72 尾段 10000 保持 + 注明背向分支（26/28/27）未接；73 整行按 C 重写（6/259/258，旧行内容实为 C 72 背向分支错置）；85 瞬移段改 [[4,29],[8,173]] 循环（(tick-1)%12<4→F29，C 28320-28323 精确）。
- 57/58 的 SO 段经查**本就正确**（SeqTable 默认 spec 继承机制覆盖 C 的显式 SO 写点；spec01=1/base=0）。

### 验证
- 输入回归（一次性脚本，已删）：T4 合成 aDown&&bDown ✓、T5 合成 aDown&&cDown ✓、同 tick 双沿→跳 ✓、错拍 AB/BA→改判跳 ✓、超窗 B 不改判 ✓、单拳 124/单踢 123 保持 ✓。合成键用 window 目标 KeyboardEvent 直发（canvas 冒泡不触发 hxd window 监听；CDP Input.dispatchKeyEvent 在遮挡窗口下被渲染器懒投递、不可靠）。
- ?autotest=1 全绿：AUTOTEST PASS（143 hits）、STATEPHYS 10 项（含 claim 冷却项）、StoryFlow 8 checks；statetest 四问题回归不变（react/lyingHit/getupRoll/ledge/ko/pickup）。
- Main.hx 新增 `window.__key = hxd.Key` 调试句柄（keyPressed 直查，输入自动化用）。

### 已知近似 / 未接线（本轮新增）
- 59/60 的攻方美铃（体格1）变体（帧 197/198/199、伤害 tick 6/21/36）未接（boss 骑乘编排整体缺）；59 TY2 的 +436 相位帧（F18）近似为静态 22/33 梯。
- 145 连打变体节奏统一取 4 tick；85 追踪段（tick61 起 SO=1 按 TY 帧 + 向量追踪）未接，85 在复刻侧当前无入场路径。
- 71/72/73 平台投链复刻无入场路径（帧表已按 C 修正备用）；72 背向分支 + 73 的目标 AID 74 校验未实现。
- 61 落地打击事件的 +316 配对转存未建模（以反弹时攻方槽位近似）；AB 错拍容差为复刻扩充（原版 0 容差 + T4 专用键）。

## 2026-09 第二轮（二十）：走下落差/倒地压回/故事 UI 三屏/CPU 池

### 物理
- **走下高度瞬移修复**（Fighter.integrateZ）：站立分支落差比较原把 px 与 1/100px 混用（`groundRefPx-g >= 800` 永假）→ 改 `(groundRefPx-g)*100 >= DROP_TOL`，脚底离地 ≥8px 转 50 下落、<8px 吸附（C 17850-17852 LABEL_565 语义）。验证：落差 5/7px 吸附、8px 恰好触发、崖边 24px 端到端 w z 渐增下落（statetest `ledge` + 一次性场景测试）。
- **倒地压回短路**（Fighter.reactTo，C 12133-12142）：受害 AID∈{44,46}→46、{45,47}→47，绕过击飞类型分派、无速度写入；免役名单 {55,61,78,79,136,137,138} 不变。冲刺攻击不再能无限击飞倒地角色（追打只压回 44↔46 循环，起身由 +470 决定）。验证：hurtFull(10,f1,3) 于 44/45 → 46/47、velX/Z=0；真实管线 44:44→44:46→46:46→回卧二次命中再压回。+259==3 超杀旁路复刻未建模（C 侧写 3 点未找到，推断不可达）。

### 故事 UI（对照 C 布局逐像素）
- **KFont**：新增 halfSheet（Graphic/Font01.bmp，实测 256×24=32 列×3 行，索引 c−32；初版按 16 列取样致数字变字母/P T 缺字，已修）+ `drawHalf`/`half2`/`half3`（sub_47B7ED 等价，空格跳绘）。ensure 改为 Font00/Font01 双加载闸。
- **StoryConfigState（状态 4）**：标题左锚定 (112,28)；项 y=68+16i；值列 x=216 左对齐（数字半宽）；光标 y=68+16Δ；箭头 x=164、▲=字形199（原 198 是"ＶＳ"字形！）、▲y=56/▼y=173；**删除取消出口**（C 无取消分支，只能确认进入编辑流）；weaponCount 默认 1→4（ctor 初值）。
- **MatchupState（状态 15，即用户截图界面）**：整屏单窗 → 每场一块面板（いちどに==2 → 3 块 5 瓦片高/1 行，否则 2 块 8 瓦片高/2 行，顶=48+8×(高+1)×i）；标题 "$1だい　　かいせん$1　くみあわせ　ひょう" @(80,16) + 半宽回合数 @(104,16)；条目 名@x/＆@x+40/名@x+48 + 半宽 `%3d POINT` @(x+16,y+10)；ＶＳ @(148, 顶+4×高瓦片−4)；底部两行移至 (16,208)/(16,224)；↑=字形199（原 198 误用）；可见面板数 3→按 いちどに 动态。
- **StoryRankingState（状态 17）**：单列排名列表 → 原版左右高面板 tile(3,5,16,18)/(21,5,16,18)、行=名次`%2d`半宽+位+名＆名+`%3d POINT` 半宽、列优先 colBase=144×(j/4)、玩家队名字闪烁、页步进 4 clamp [0,ceil(n/4)−2]、页箭头 "<-"/"->" @(24,108)/(288,108)、标题 "$1らんきんぐ　はっぴょう$1" 居中、底部两行静态文案。

### 选人/建队
- **StoryData.buildTeams**：CPU 候选池排除玩家/同伴已选角色（sub_45B65A L47192-47218 五条排除之 b/c；跨队去重经池移除实现，池耗尽重装为复刻兜底——原版无防护会死循环）。
- **StoryCharSelectState.stepBrowse**：roster 浏览额外跳过 profiles[0].baseCharId−1（L46884-46898 双跳过），进入相位时光标避让（normalizeBrowse）；2P 第二人≠第一人、1P 同伴≠本人。

### 验证
- statetest 全绿（含 ledge 端到端）；?autotest=1 三次 ok:true（STATEPHYS 10/10、StoryFlow 8/8；hits 161-187 高于旧基线 143-147，为倒地压回后交手回合增多的行为性偏移，无断言失败）；倒地压回/走下落差场景断言全过；三屏像素取证（面板框/值列/光标/箭头/闪烁/半宽字形）全过；cdpdbg 全程 0 JS 异常。截图 `_screenshots/{story_config,matchup_state15,matchup_state15_bt2,story_ranking}{,_b}.png`。

### 已知近似 / 未接线（本轮新增）
- +259==3 的"击倒类免役"旁路未建模（恒走压回/不降级 v20=0 语义）。
- 78/79 被击：复刻走免役只扣血；C 的 else-if 链顺序下 78 理论上可被压回 46（+177 门使其实际不可达），按免役处理。
- 状态 15/17 页箭头可见性按推导（页>0 / 还有后续页），C 仅在闪烁相绘制无显式 gate。
- buildTeams 池耗尽时放行跨队重复（16 队极端配置；原版该配置死循环）。

## 2026-09 第二轮（二十一）：CPU 对峙防御按 C 还原 + 设置界面箭头闪烁

### 输入/防御状态侧（Fighter）
- **GUARD 退出滞回**（C 10790-10800）：退出条件改为 `防御键计时器≤0 && velX==0`（移动/滑行中松键维持防御；ABG 开启时另需 animTick>18）——旧实现松键即退。去向 4/50（复刻就近回 3 待机，近似）。
- **CPU 无新按窗口**（C 10411-10412：AI 的 v48/v53 直取 +153 原值）：attackFromButtons 对 brain!=null 的角色以 cDown 视同新按 → 按住期间每个可行动 tick 都可（重）入防御态；人类仍走 pressedC 边沿（0<x<5 窗口语义）。

### CpuBrain
- **按钮语义改倒计时寄存器**（C 18753-18760）：每 tick 清边沿/按住位、由本 tick 持有者重写；攻击/抓投边沿只存活 1 tick（旧实现边沿存活到下次决策=4..16 tick，防御↔待机逐帧翻转的直接根源）。摇杆维持决策节拍重算。
- **对峙防御块**（C 19034-19049）：每 tick 求值——目标无敌/持械/(50% 掷骰且目标非 77)/无第三方威胁 → 计数清零；否则 ++计数且每 tick 重写 cDown（首 tick 发 pressedC 沿）；计数≥120 摇杆 X 随机抖动。这是 AI 按住 C 的唯一来源；删除旧自创的贴身 10% 随机 pressedC 与 GUARD 态 35% 续盾骰。threatNear 复刻 sub_41BB24（2026-10 精核版）：第三方攻击者（AID≥123、+257≠2 以 `attackBox()!=null` 等价、|Δx|<32px、面朝目标、|Δy|<attackDepth）+ 逃走跑（91 tick>100 恒真/<37 跳过、37..100 与 162 → 横向全图仅纵深门免朝向）+ **飞行武器支**（`sub_494209`：active && state∈{FLY,KNOCK,BOOM} && hitOk、持有者≠目标、|Δwy|<100×kType && |Δwx|<3200 && |Δwz|<3200 世界单位——旧版 {2,3}+像素比世界坐标为死代码，已修）。
- **焦点目标稳定**（+124 语义）：缓存目标、按决策节拍重选（旧实现每 tick nearestEnemy 重选造成威胁判定逐 tick 抖动）。
- GUARD 态决策只写走位不发攻击沿（cDown 按住时 A 沿会被管线解释为 A+C 抓投，且复刻决策节拍远快于原版 +140 的 150..450 tick）；贴身 A+C 抓投改按 19427-19429 的窗口（4..16px、|Δy|<5px、同高、50%）。

### StoryConfigState
- ▲▼ 可见性抽成 updateArrows() 每 tick 刷新（原版随光标绘制逐帧求值，sub_4805DF L63301-63319；旧实现只在按键/改值时随 refreshItems 更新 → 不闪烁且出现时机错位）。

### AutoTest
- 新增防御回合统计（episodes / short≤2tick / ticks / max）进 __kdTest，作 CPU 防御闪烁回归指标。

### 验证
- seven=1 autotest：修复前 episodes=524/short=405/max=11 → 修复后 **episodes=139/short=0/ticks=2696/max=24**（闪烁归零、驻留成段），战斗闭环正常（hits=154, ok）。1v1 autotest：episodes=0（与 C 语义一致——无第三方威胁不举盾）、hits=143、全部断言过；statetest 0 fail。逻辑侧勘正（防御入/出口、对峙语义、AI 按键窗口）已写回 docs/logic.md §2.4/§2.6/§3/§7.4。

### 已知近似 / 未接线（本轮新增）
- ~~threatNear 无 +257 收招阶段字段/无飞近武器威胁项/纵深 16px 近似~~（2026-10 核销：attackBox 门、sub_494209 武器支、attackDepth=+250 均已接，见上）。
- 焦点目标重选节拍=决策间隔（4..16 tick），原版 +124 更新时机未追；对峙计数 +136 的战斗初始化清零未定位（sub_41F0A9 抽样段未见 memset）。
- 抓投走近分支未接「目标有反击技(+99)/持械」条件（反击技→特技 ID 映射未核）。
- GUARD 退出去向 4/50 以 3 近似；18886「目标跑步经过道具按 C」语义存疑未复刻。

## 2026-09 第二轮（二十二）：审查落地 — 投掷伤害收口 + 资源失败错误屏 + 菜单输入走改键

### Fighter（投掷伤害收口）
- 新增 `Fighter.throwDamage(thw, def)`（4×投掷力/防御，防御下限 1），替换四份互拷内联（61 反弹摔 / 58 摔击 / 59 摔伤基准 / 182 抛体）。普通打击公式 `Battle.computeDamage`（+240 攻击力、背袭 85%、最小伤害 1）保持独立——两者是原版两条不同公式，不合并。

### 资源加载失败路径（Kd/Assets/Main）
- Kd：新增 `Kd.failures` 登记（HTTP 404 / 解析异常，去重）；失败仍回调 null——完成计数型调用方（StageView.load 的 remain）依赖回调必达，首版「失败跳过回调」曾会令 Stage01 这类无 _Obj.txt 的关卡战斗永不开场（冒烟测试抓到后修正）。
- Assets：`onLoadFail` 回调 + 启动 20s 超时；checkDone 见失败文件或超时即终止轮询并回调（旧实现 404 → 字段永缺 → 100ms 无限轮询白屏）。
- Main：注册错误屏（黑底 + 内置字体 hxd.res.DefaultFont 列出缺失文件 + 服务地址提示；KFont 依赖的字体资源本身可能失败，故不用 KFont）。
- 良性噪音：战斗期各关 `StageXX_Obj.txt` 仅部分关卡存在，404 会进 failures 但启动窗口已过，不影响错误屏。

### 菜单输入走改键（UiInput）
- 新增 `kd.core.UiInput`：up/down/left/right（方向键 + WASD + 键位表槽 0..3）、ok（槽 4 拳 + 槽 10 Start）、cancel（槽 5 踢 + ESC）、start（SPACE + 槽 9 Select）、any（槽 4..6/9/10 + SPACE，标题任意键，不含 ESC）。全部读 Config.keyBindings[0]，与战斗同源即时生效（原版菜单即同一手柄键位）。
- kd/ui 菜单态批量替换（形状统一七类 sed）+ 4 处手工：TitleState 用 any()、StoryCharSelect 左右复合判定、KnockoutTeamSelect 再抽选=防御键槽 6、DemoPlayer 演示跳过=ok||ESC。
- 保留不动：AnimViewerState 调试键（K/数字/period/slash/Q）、ConfigState 特殊组合（J||L、SHIFT 切换、捕获期 ESC）、TestScene。
- 默认键位下与旧硬编码逐一等价（kb 默认值 = 原硬编码键）；实测：标题 Enter 推进、把拳/Start 槽改绑 U 后 J 失效 U 生效（菜单 phase 7→8），运行时改键刷新即还原（未写 localStorage）。

### 审查项核实后撤销
- 「p1Char 老双轨删除」不成立：p1Char/p2Char 是 BattleScene 1v1 构造分支（start 的 else 支）+ 准备室/匹配/故事选人的活性数据，battleChars/roster 是编队分支——两轨并存是单挑/编队两种参数化，删除属行为重构而非死代码清理。

### 验证
- statetest 0 fail；autotest（seven=1）全绿，防御统计与基线一致（episodes=122/short=0/max=23）伤害无漂移；battle=1&probe 冒烟 stageMap 就位/2 角色生成；菜单键位实测如上。

## 2026-09 第二轮（二十三）：镜头控制按 C 复刻（边缘带 + 平均速度驱动）

### 逆向结论（详见 docs/logic.md §11）
原版镜头**不是目标点追踪/插值**：每逻辑 tick 统计屏幕左右 80px 带内朝外移动者的平均 X 速度（×100 定点，|vx| 钳 8000），avg 与 avg/100 均整除后直接平移；旗标门是**交叉阻止**（向右卷被左侧贴边 sx≤8 者阻、向左卷被右侧贴边 sx≥311 者阻，防贴边者被卷出屏）——注意 Explore 初报把门方向写反，以 KD.exe.c L40330-40363 原文核对为准。钳位 [0, 场宽−320]（sub_486947 模式 1）；初值居中 W/2−160（sub_488CCB L67274）；纵向不卷动（baseY 加载定死）；仅交战态驱动（case 11 → sub_448929），KO 结算冻结；生存模式（+116==3）仅 0 号槽驱动；78/79 濒死飞行仍计入。

### 复刻实现
- `Battle.updateCamera()` 重写为上算法（C L40313-40365 逐条件对应：sx≤8/sx≥311 旗、sx<80/sx>240 贡献带、|vx|≤8000、双重整除截断、交叉旗标门）；`setScroll()` = sub_486947 模式 1 钳位结构（以 viewW 参数化 320）；`cameraX` Float→Int（原版即整数像素）。
- 调用时机：`tickBattle()` 顶部、`!finished` 门（对应"逻辑 tick 体前部 + 结算冻结"）；原 tick 中段调用移除。
- `Battle.initCamera()`：居中 W/2−160（经 setScroll 收屏幕中心坐标，自减 half——首版误传 W/2+half 落到右钳位 176，实测抓出修正）。
- BattleScene：stage.load 回调里 `initCamera()` 先于出生；多人生成 `placeFighterRow(pos.x + battle.cameraX)`——出生锚点是屏幕坐标（sub_452E9A），经 sub_48655E 相对当前镜头反解为世界坐标；tick() 里旧 cameraInit 块删除。

### 验证（?battle=1&probe 直接驱动 tickBattle 数值探针）
- 初值：W=496 → cam=88=W/2−160 ✓。
- 行为：左带（sx=50,vx=−300）→ −3px/tick ✓；双侧对消 → 0 ✓；双贡献平均（−300,−500 → −4）✓；交叉阻断（左贴边阻右卷 / 右贴边阻左卷 → 0，贴边者同侧向离开方向仍可卷 → −3）✓；右带 vx=9000 → 每 tick +80 直至钳位 176=场宽−320 ✓；finished=true 冻结 ✓。
- statetest 0 fail；seven=1 autotest 全绿（episodes/short 与基线同档；ticks/max 的小漂移为 seven 落位未定种 Math.random 的运行间噪声，连跑两次数值不同且 AutoTest 不设 battle.stage——镜头代码在其中早退，不可能影响逻辑）。

### 已知近似 / 未接线（本轮新增）
- 第三过滤谓词（L40327，IDA 折叠 getter）未复刻——被抓/受身等特殊态的镜头贡献可能与原版有差。
- 复刻 mode 编号（0=battle/1=story/2=survival/3=knockout）≠ 原版 +116（0=故事/1=向导/2=快速/3=生存/4=勝抜き）；镜头"仅槽 0"规则按语义映射到复刻 mode==2（生存）。另注意 Battle.dropItem 的 mode 判断沿用原版数字（0/1/4），与复刻编号存在潜在错位（本轮未动，待核）。
- 1v1 调试路径（?battle=1 直连 else 支）出生仍用世界坐标 100/场宽−100，未改屏幕锚点 80/240（真实对战模式全走 pendingSpawn 路径，已接镜头反解）。
- 剧情脚本镜头命令（sub_48A94C case 0x22 绝对/相对卷动）复刻剧情引擎未实现，本次未接。

## 2026-09 第二轮（二十四）：命中管线对齐 — 受击动画/顿帧观感/马赫腿II 三段命中

### 用户报障与根因（C 以 Explore 逐行核实 + 主上下文抽查 L12648-12681/L12248-12321/L32972-33011）
1. **打中无受击动画**：(a) 复刻 commitState 在 hitStop>0 时整段早退，把 pending 提交也冻了——C 的 `sub_408F50` 冻结只停「无 pending 时的 tick 前进」支（L12652），pending 提交走 else 支（L12672）**不受冻**，受击态应在命中当 tick 提交并冻在 tick1；(b) C 反应写入段门过即写 +444=0（L12318）——**同态反应也重启动画**，复刻 setState 同态 no-op 导致重复轻击不重播。
2. **顿帧太久**：停顿值本身早已对（默认 6 双方/霸体 7/美铃 11/连打 0），观感差来自 (a) 受击动画延迟 6 tick 才出现（整段冻结像更长的僵直）；(b) +475 冻结期隔 tick 滑动未实现（C L10113-10114：+474 偶数 → x += 100×击退方向，物理冻结下的断续击退）；(c) 连打(255) 命中本应不重写 +474（补刀不续杯），复刻曾无条件覆盖为 0/6。
3. **马赫腿II（特技 0x2E → AID 181）第三下打不到**：命中冷却模型缺陷。C 的 +453[m] 命中即写 +452（默认 255 不衰减=封锁），由**段首 memset** 清 8 槽（181 tick%4，TY2 仅 4/11/18）且**清完保持到再命中**；复刻旧 rehitClear 要求「当前 tick 命中 %4==0」——窗口 25-27 只有 tick 24 是 memset tick、25-27 全被拦 → 第三段永远打不到。且 181 前段 +248=255（L32728）应无停顿+轻击分级、末段窗起 +248=0（L33005/TY1 25/TY2 23/TY3 25）。

### 改动
- `Fighter.commitState`：frozen 时只在「无 pending」支返回；倒数改为每 tick 无条件 --（C sub_40230C），归 0 清 hitSlide；新增 `hitThisTick`(+268)/`hitSlide`(+475)/`machineRan`（本 tick 提交机是否推进）字段。冻结滑动在 commitState 内实现（偶数 tick wx += ±100×stateArg0）。
- `Fighter.reactTo`：同态反应 animTick=0 重启（对应 +444=0；不重跑入口表/速度）。
- `Battle.claimHit`：条目加 `armed`（段首 memset 重发再击资格、命中消耗）+ `atkIdx`；`rehitClear` 改名 `isMemsetTick` 并移入 tickBattle 统一扫描（机推进且段首 tick → 该攻方全部旧条目 armed）——精确复刻「memset 清 8 槽、命中单槽置回」语义；曾试「hitStop>0 不放行」仍自锁（冻结最后一 tick 已减到 0），machineRan 才是正解。
- `Battle.hitType`：181 → `animTick ≥ [22,25,23,25,22][type] ? 0 : -1`（前段连打/末段击飞）；applyHit 抄顺 +475 攻方清理（+268 交换保留）与 ini 门控（v26 两支不受 byte_4B99C9 门控，常规支受）。

### 验证（?battle=1&probe 直接驱动）
- 受击态当 tick 提交（actionId=14, animTick=1, hitStop 递减中）✓；冻结期偶数 tick 滑 +100×2、解冻后击退速度接管（80/60/40 摩擦衰减）✓；同态第二击 animTick 归 0 重播 ✓。
- 181 三段判定窗（帧数据实测 4-7/12-15/25-27 有框，帧 16/17/19 无框——原版同帧数据）全部命中（animTick 4/12/25），末击后攻方冻 6、招走满 33 tick 收招 ✓。曾暴露「冻结中 animTick 卡在 %4 节拍 → 38 连击自锁」，machineRan 门修复。
- statetest 0 fail；seven=1 autotest 全绿（hits 148±RNG 噪声带内）。

### 已知近似
- +475 滑动方向用 stateArg0(+436 dir01) 代替 C 的 +424（字段身份未核，行为按击退方向）。
- 解冻瞬间清速度 +340/+344（L10386-10387）未复刻——C 语义存疑（会吞掉受击态入口速度），复刻保留入口速度，击退观感正常。
- state206 前 10 tick 双方 +474=10（L12596）未复刻（预备行为，原版罕见路径）。
- 181 判定窗按帧数据只有三段有效（四段之名取自动画段数），与原版一致。

## 2026-09 第三轮（二十五）：投技链复刻 + 冻结门归位 + CPU AI 按原版重写

### 用户报障
1. 投技发生时受害方位置/动画明显不正确，且各职业（流派）投技应有差异。
2. 站立受击依旧偶发显示走动动画而非受击动画。
3. CPU 有时使不出自己有的技能——继续还原优化 CPU AI。

### 根因（C 以 Explore 逐行核实，结论已写回 logic.md §2.8/§3.6c/§7.5）
1. **投技**：SeqTable 的 57/58/59/60 分 TY 帧表本就正确，错在位置模型——syncHeld 用硬编码 ±16px 贴身。
   C 的真实机制 = 攻方在关键 tick 写**持久拖挂约束**（sub_423CF2 → +602..607，sub_4126CE 16823-16849
   每 tick 消费），x 偏移随攻方朝向翻转、z 负=举高；57 TY0 五次换位/TY3 过肩、58 TY1/TY2 举头顶
   （dz=-24）、美铃骑乘（+188==1）攻 tick1 清约束改受害自同步（x=攻±1200，z=攻z−1300，帧 197/198/199，
   周期伤 3×+242/4@tick6/21/36，tick51 → 38 飞出）。另：57 TY0-3 无配对破坏退出（纯计时 ≥81/60/40），
   58 TY3 tick16 释放后攻方动画照走到 ≥44，58 TY2 落地有专属分支（17839-17845）→ 12+摔伤释放。
2. **走动动画**：+474 倒数在 sub_402C05 **入口**（10378-10385）且未归零整段 return——冻结期输入读取/AI
   决策/分派树全停，命中反应 +432 pending 因此不被覆盖。复刻把倒数放在 commitState 且输入派发无此门
   → 下一 tick 的走动/攻击指令把 pending 顶掉 → 受击动画丢失。
3. **CPU 技能**：旧 brain 只在贴身按 A/B/C——走不进出招树远端分支，123/124 出口的特技升级
   （0x2E→181 / 2→145 / 0x2F→182 / 1→144 / 0x12→160 等，11871-11876/11186-11204）永远不触发；
   也不会跳攻/冲刺攻/奔跑。

### 改动
- `Fighter.hx`：新增 conMask/conX/conY/conZ + dragTo()（+602..607 等价）、stateArg2（释放标记）、
  frameOverride（骑乘 197-199/53-57 脚本强帧）；syncHeld 改约束驱动（骑乘豁免自同步）；
  58 分 TY 拖挂写点+TY2 腾空 vz=-350/tick20 +300（无脚本出口）；57 分 TY 写点+TY2 携行腾空 vz=-380
  +首落小跳 vz=-170（tryLandBounce）+二次落地摔出；59 骑乘自同步/骑乘周期伤/tick51→38、TY0 tick56
  弹开 ±100/vz-250；60 改 stateArg1 变体快照、TY1 tick35 自由落体、TY2 攻方腾空期朝向翻转；
  61 退出改落地感知+反弹 vx=-bufX/2；landDispatch 增 57/58 TY2 摔出、59 释放落地（TY0→46/TY2 弹起→44/45）；
  **冻结门移入 tick() 头部**（滑动奇偶判定随移，comboTimer 冻结期暂停）。
- `SeqTable.hx`：57 TY3 补 tick1 朝向翻转 turns=[1]。
- `StatePhysicsTest.hx`：冻结消耗循环改 tick()（倒数已移输入阶段）。
- `CpuBrain.hx` 重写：人格（攻击性 20/70+武器侧修正、拳腿偏好按属性加权、Boss1 全拳）、对峙防御（沿用）+
  目标状态反应（压制走位/抓人跳攻/解救出拳）、远距 10%/tick 冲刺攻（A+B 按住 3/8 tick=短/满跳，
  空中剩余按键自动成跳攻）、中距接近+奔跑（dashed 直写）、贴身按抓投/拳腿偏好出招（抓投 A+C、
  死区脱出）、卡住脱困（跳越障/纵向绕行）；技能经出口升级自动触发（已探针验证 181）。
  **人格勘误（对照 sub_41F712 21720-21865）**：`throwPref` 更名 `grabPref`（复刻设计值——C 走近抓投门
  只有「目标反击技+50%」，无通用掷骰）；新增 `weaponThrowPref`=C +98（`100−100·w/(w+t)`，
  w=max(+508,1)×3if(0x1C‖+87)、t=max(+510,1)×3if(+88)）与 `throwSkillArmed`=+88 位域；
  持械追击每 tick `rand%1000 ≤ +98` → 按 B 投出武器（21987-22009，+88 持有者除外走特技投）；
  +86 +50 门修正为 `0x1C‖+88‖0x20‖0x21`、武器侧修正用原始属性；+99=`50+50·ability(0x88)`（0x88
  既乘效果量也提概率——旧「勘正」与 0x82 归因均误）。

### 验证
- statetest 0 fail；autotest（seven=1）ok=true（battleOk/statePhysics/storyFlow 全过，hits 75）。
- 探针（?battle=1&probe 直接驱动）：57 TY0 全链——受害坐标精确跟踪五次拖挂写点
  （-16/0→-8/-4→+8/-8→-10/-16→-16/0）、帧 21→19→20→32→22→33、tick49 摔伤、tick56 弹开→落地 46→44、
  攻方 ≥81 退场；58 TY0（+16 背后→-4/-12→-20 摔出）；58 TY2 腾空举 24px 携行→砸下→落地摔伤释放；
  骑乘（帧 198/199+侧上 12/13px 同步→tick50 甩出→38 飞弧→攻方 68 退场，帧经美铃重映射）；
  特技 0x2E 远踢 → 181 直接命中。

### 已知近似 / 未接线（本轮新增）
- **角色间无推挤/阻挡**（C §3.4 只记录地形碰撞，角色间碰撞无文档化证据）——CPU 用死区脱出
  （dist<10 后撤）绕开；玩家贴脸挥空与原版是否一致待定。
- 59 TY0 tick49-55 的 +392 精算（地面 vs 攻 z）未复刻（约束期内 syncHeld 钳 airborne=false）。
- AI 已接寻路网格（2026-09）：`CpuBrain.buildGrid`/`pathStep` — 8×8px 出口位 + 跳链 + 每 tick BFS 首步转向点（对应 C `sub_42132D`/`sub_424C9A`/`sub_425617`/`sub_42142F`/`sub_4219B1`）。未接：跳跃轨迹校验 `sub_4244B5`、模式 7/8 独立状态机。武器意图 / 合体技 D 键邀请 / 坑格反向见下节。
- 骑乘受害 x 偏移符号（攻±1200 的朝向侧）按攻击朝向推定，未逐帧对照原版画面。

## 2026-09 第三轮（二十六）：落地朝向对齐 C 三处同式 + 喘气态自动出口

### 用户报障
1. 面对面跳跃者被 A 点落到地面变趴卧，应仰面平躺。
2. CPU 偶发一动不动，走近即被白拿投技。
3. 无法从前/后抱住喘气的人。

### 根因
- **落地朝向全反**：C 落地分派 44/45 判据三处同式 `(!+424||vx≥0)&&(+424||vx≤0)→45`
  （37 二触 17418-17433 / 42 出口 15420-15437 / 击飞类 17440-17460），即**与朝向同向倒→45、
  逆向→44**；docs/logic.md 旧记录误抄成 `(A&&C)||(B||D)` 结构，复刻 Fighter.hx landDispatch:1460
  照抄 → 受击向后击退（逆向）时 44/45 判定与原版相反。
- **CPU 冻结**：状态 4/5（待机眨眼/转头，投技 58 TY1/TY3 退出、连打 144/145 退出、125/126 退出、
  52/53 持人被打断、62/63 摇耍结束的公共汇点）缺 C 状态表 465/466 行的 `tick>60→SA=3` 自动出口，
  一经进入永卡（呼吸动画≈站桩），CPU 投完人/连打完即冻结成活靶。
- **喘气无法抱**：为冻结态衍生的旧构建现象。当前构建 findGrabTarget 排除表与 C 一致
  （4/5/15 不在排除表），状态 4/5/15 目标前后抓均通。

### 改动
- `Fighter.hx` landDispatch：supine 判据改为 C 同式（同向倒→45）。
- `Fighter.hx` tickState：IDLE_WINK/IDLE_LOOK 补 `animTick>60 → setState(IDLE)`（IDLE 本身无出口）。
- docs/logic.md §落地分派公式勘误（旧结构误抄注明）。

### 验证
- statetest 0 fail；autotest（seven=1）ok=true 全过（hits 32）。
- 探针 P3：空中受击（16 态 vx=+100 后退、facing=-1）落地 → 44（C 同判）。
- 冻结扫描：AI 对战 7200 tick 无 >200 tick 站桩（修复后）。
- 喘气抓取三重验证：findGrabTarget 状态 3/4/5/6/15 前抓全通 + 4 态背抓通 + grab() 完整配对
  （攻 57/受害 59）+ 真实键盘 E2E（L 按住 + J 点按）抓投成立。

## 2026-09 第三轮（二十七）：场景物件单次滚动 + 抓捕 pending 守卫 + CPU 摇杆逐 tick 重写

### 用户报障
1. 场景 obj 在镜头移动时明显错误偏移；
2. 喘气角色被抱住后投技，被投者保持喘气帧、不倒地、保持喘气恢复态；
3. AI 在对手保持距离时一直原地跳攻击。

### 根因与改动
- **物件双重滚动** `StageView.hx`：tickObjs 内 `sp.x = inst.x - scrollX` 与 updateScroll 的
  `objRoot.x = -scrollX` 同时生效 → 物件以 2 倍滚速漂移。C 投影 `sub_48977D: ScreenX=X-ScrollX`
  （resref.md L322）只施加一次；改为物件存世界坐标、滚动统一由 objRoot 施加（与 bg/charRoot 同构）。
- **受害 pending 被同 tick 输入覆盖** `Fighter.hx`：grab() 经 setState 写受害 +432=59/60（待提交），
  但受害的 tick() 输入阶段照常处理走动/出招再次 setState，同帧稍后的 commitState 提交了后者 →
  喘气(state 4)目标永进不了被持态（被拖行但保持喘气帧、投完不倒地）。原版原则「反应 pending 不得被
  走动/攻击指令覆盖」（logic.md L303 冻结门同源）此前只对 +474 冻结实现过；补一般守卫：
  tick() 输入阶段头部 `subActionId != actionId` 即整段 return。探针假人（input==null 在输入阶段前
  return）此前测不出此竞态。
- **CPU 摇杆残留** `CpuBrain.hx`：setJoystickToward 只置位从不清除 → 目标换边后 left/right 同按
  dx=0，走不动且起跳 velX=150×0=0（原地循环跳攻）。原版 sub_4181B5 每 tick 重新生成摇杆。
  修复：tick 头部逐 tick 清 left/right/up/down + **holdAB 维持段保向**（维持段发 pressedA 但
  targetReaction 压制走位/脱困等提前 return 路径不写摇杆 → 起跳消费 tick 吃到 dx=0 竖跳）。

### 附带裁决（上轮遗留）
- 上轮 F18/F27 精灵直解子代理判定「F18=俯卧」与用户实机观测冲突，本次复核：C `sub_4097FE` case 0x2C
  （状态 44）写 +204=18 → 状态 44 显示 F18；结合用户对原版「脸朝天」的直接观测，**维持上轮勘误**
  （44=F18=仰面 / 45=F27=俯卧）；子代理系头部区域定位错误，其产物 frame18/27_dec.png 已删除。
- 另核实 15424-15436（42 出口）与 17456-17463（击飞类）的 44/45 公式写的都是 **+432（状态）** 而非
  +204（帧）——上轮把公式用作状态判据无误。

### 验证
- autotest（seven=1）ok=true：statePhysics 九项全过、storyFlow 8 checks、4000 tick 135 hits；
  statetest 分段正常（lyingHit downed=44、getup 48/49 循环、ledge 落地后行走）。
- 探针（?battle=1&stage=3&probe&pause=1&**ready=0**，单次同步 evaluate 驱动；READY 相位
  inputLock=true 会压死 CPU 大脑且 BattleState.update 每帧重写，`ready=0` 使相位机首帧入战斗——
  探针假死的根因，非游戏 bug）：
  - obj：scroll 30→90 两档，物件总位移 == 背景位移 == −60 ✓（修前物件会是 −120）。
  - 抓投：受害强制 state 4（animTick=30）→ grab() → 待提交 59 **当 tick 即提交入被持态**、
    被持/投掷全程不回落 4、链完成有倒地段、掉血 11、终态 44 ✓。
  - 跳攻：B(CPU) vs 站桩靶 100px → 8/8 起跳全部 velX=±150 前向、距离 98px 收敛到贴身 ✓
    （修前双向同按 dx=0 原地跳循环）。

### 追加：预览器单帧预览胶片条（2026-09-01 第四轮）
- `AnimViewerState`（`?anim=1`）底部新增**单帧预览胶片条**：当前状态逐 tick 展开后按 (库号,帧号) 去重，每个单帧渲染一枚 0.5x 缩略图（`FighterSprite` 脚底锚点，复用 `Bmp2Tile` 缓存键）+ 帧号标签；当前 tick 所在单帧黄框高亮（`h2d.Graphics` 垫底 fill+描边），视窗跟随滚动（光标退出 [8,280] 可视区时拖动，`stripRoot.x` 平移）。库/人物/调色板/状态未变时按 `stripKey` 缓存跳过重建。
- 展开长度 = Σ seg.dur **含 hold 尾段**（`totalOf` 排除 dur≥9000 的 hold，但 hold 末帧是战斗真实可达画面，如 AID58 TY0 尾段 6@SO0 必须收录）；空 segs 退化 1 tick。混合 SO 状态（AID58 TY0 = 31/30@基础 → 11/12/13@流派 → 6@基础）胶片条按段切库渲染。
- 键位：`K` 单帧步进 +1（原有）、新增 `L` 步进 −1（clamp ≥0）；信息面板 frame 行追加当前单帧序号 `[n/N]`。specOverride（键盘 1..5）时全部槽位按强制库渲染（与 `refreshFrame` 同语义，库号=override+1）。
- 验证：`haxe` 构建零错；`cdpdbg` 无 JS 异常；运行时探针 + GL 截图像素核对——AID3 待机（纯 hold）出 1 帧、AID58 TY0 出 6 槽 `[0:31,0:30,1:11,1:12,1:13,0:6]`、tk=0/tk=20 黄框 bbox 分别落在槽 0（x 4..36）/槽 2（1:11，tick20 属 seg3 12×F11@SO1）、全部槽位非空、override=1 全槽切库 2 ✓；K×7/L×7 步进与 clamp 正常。

### 追加：预览器单帧浏览模式 `&fr=`（2026-09-01 第五轮）
- `?anim=1&fr=<帧号>[&lib=<库号0..5>]`：**单帧浏览模式**（`AnimViewerState.frameMode`）——脱离状态序列，大精灵直接显示指定图库的第 fr 帧；胶片条切换为整个活动图库逐帧铺开（含战斗中不可达帧，基础库 275 帧/格斗家库 24 帧），随步进滚动。`lib` 缺省 0=基础库，1..5=流派库（写入 `specOverride=lib-1`，与键盘 1..5 联动）。
- 键位（单帧模式）：`K/L` 帧 ±1、`W/S` 帧 ±10 快速步进、`A/D` 切人物、`</>` 切调色板、`0-5` 切库、`Q` 退出；J/播放、序列进度条不适用。帧号 clamp 到库长（`fr=999@lib1` → 23）。信息面板显示 `FRAME n` + `lib:N n/max`。
- 实现：`curLib()`（specOverride→活动库三元组）、`refreshFrameBrowse()`（clamp+大精灵 setFrame）、`rebuildStrip` 按 `frameMode` 分支（stripKey 含 mode 位）、`curUniqueIdx` 单帧模式按 `frameBrowse` 匹配、槽位构建抽 `makeSlot(spec, f)` 共用。
- 验证：`haxe` 零错、`cdpdbg` 无异常；运行时探针——`fr=31` → stripSlots=275、curIdx=31、scrollX=716（跟随公式 x−280）；`fr=11&lib=1` → 24 槽全 spec:1、curIdx=11；K×3/L×2/W/S 步进 31→14→12→2→12；GL 截图像素核对——大精灵区 1860 非背景像素、黄框 bbox 屏幕 x[280,311.5]=槽 31 滚动后位置、状态模式 6 槽回归无变化 ✓。

## 2026-09 第三轮（二十八）：开战准备待机（Aids.READY / ActionID 0）按 C 还原

### 背景与逆向
- **问题**：格斗家（及各通用体型职业）基础库第 70 帧（对应 TilePat00.dat 79 号图样，由 Body01..05.bmp 477..482 行组成，为战斗准备架势）在 remake 中未被播放，开战 READY 阶段角色直接呈现静态待机帧 0。
- **C 逆向结论**：
  - `KD.exe.c` 中 `sub_41BF1D:20283`（开局与小局重置）将角色状态置为 0（`*(_DWORD*)(this + 428) = 0`, `animTick = 0`，输入使能 `+178 = 0`）。
  - 在 State 10（READY 阶段，持续 120 tick，`sub_44E5BA:42200-42254`）期间，`sub_408F50:16325-16375` 执行 ActionID 0：
    - 普通角色：`*(this + 444) / 8 % 3 > 1 ? 70 : 3`（16 tick 帧 3，8 tick 帧 70 循环）；
    - 持械角色：`sub_494AA9 ? (tick/8%3>1?157:135) : (tick/8%3>1?156:0)`；
    - Boss Double Dragon：BO==2 为 `SO=1, 117/116`，BO==3 为 `SO=1, 119/118`。
  - 当 `animTick >= 120` 时：转入 `*(_DWORD*)(this + 432) = 4`（`Aids.IDLE_WINK`）并使能输入（`+178 = 1`）。
  - docs/logic.md 与 docs/animations.md 旧记录中误将 ActionID 0 标注为"倒地/起身前"，实为开战准备待机（READY），全游戏仅 `sub_41BF1D` 一处写入源。

### 改动
- `Aids.hx`：新增 `public static inline var READY = 0;`。
- `SeqTable.hx`：新增 `Aids.READY` 动画定义 `S(Aids.READY, "战斗准备", true, base, [[16, [3]], [8, [70]]])`，设置 `transitionTick = 120`，`transitionNext = Aids.IDLE_WINK`。
- `Fighter.hx`：
  - `tickState()` 增加 `case Aids.READY: if (animTick >= 120) setState(Aids.IDLE_WINK);`；
  - `resolveFrame()` 增加持械与 Double Dragon 分支覆盖。
- `BattleScene.hx`：在 `start()` 开局战斗初始化中，将参与战斗的角色状态初始化为 `f.setStateHard(Aids.READY)`。
- `BattleState.hx`：在 `readyTick >= readyLen` 时对仍在 `Aids.READY` 的角色增加安全兜底，强转 `Aids.IDLE`。

### 验证
- 构建：`cd game && haxe project.hxml` 编译 0 报错。
- 回归测试：`?autotest=1` 自动化测试全 PASS。
- 运行时探针：CDP 捕获 tick 1..15 帧 3，tick 16..23 帧 70，tick 24..39 帧 3，tick 40..47 帧 70，tick 120+ 恢复待机帧 0。
- WebGL 截图：`node tools/cdpshot_gl.mjs _screenshots/ready_frame70.png` 成功截取 READY 阶段角色呈现 70 帧战斗准备架势的画面。

## 2026-09 第四轮（二十九）：HUD 败北名次/头像保留 + 手动快进 + 伤害数字接线勘误

### 用户报障
1. 战斗 HUD 角色被击败后整行消失——原版应显示被击败头像与名次。
2. 研究「玩家全部被击败后加快节奏」的加速功能。
3. 研究伤害数字是否已实现，未实现则补。

### 逆向与勘正（详见 docs/logic.md §10/§11 2026-09 勘正）
- **L38407 是槽位存在检查而非存活检查**（unknown_libname_7=0x426450，函数体未随 dump；调用点
  语义均为「条目存在」）：死亡角色 HUD 行完整保留。旧记「存活检查失败整槽跳过」有误
  （BattleScene.onKo 注释同谬已改）。
- **名次标记 manager+13052+槽**：0=未定 / 255=AID80 tick==1 暂存（sub_467E7D，无 mode 门）/
  1..N=名次；1 兼胜捷标记（仅剩一队时存活成员写 1，存活胜者确显「1位」）。定名次 = 帧尾
  +13043（init 人数+1，中途入场 +1）批量扣减取值 → 最先死=人数位、同帧多死共享。显示门
  marker!=0 && mode!=3 →「N位」（数字 @xLeft+30、位 @xLeft+38、y=v28+12）代替血条（血条/库存
  该分支不画）。AID80 无五官头像变体优先级低于 boss/DD（被击败的 boss/DD 保持原脸，78/79
  死亡受身仍普通脸）。
- **手动快进**（L40294-40303 节流 + L41063-41116 调节器）：步长 +2488 init=100，每帧
  +2492+=步长、每 ≥100 跑 1 逻辑 tick；全部人类 AID==80（或回放）解锁调节门——**无自动加速**，
  门开后 1P 左右键调速（<100 ±10/发、≥100 ±100/发，钳 [10,900]，最高 9 倍速），连发=首按即发
  +阈值 10 起每 4 帧，每发播 Cursour，常显 FRAME:/SPEED:% 叠加层（0x20 黑底；yTop=8 当 FPS
  表示开，dword_4B99F4 推断）。玩家全灭不跳结算；1v1 无快进窗口（人类死即整侧 KO）。
- **伤害数字接线勘误**：BattleScene 旧挂 `battle.onHit`——该回调无任何触发点（死声明，已删），
  实战永不弹出。实际触发点 = Fighter 侧各实扣血路径的 `onHurt`（hurtFull 霸体/普通、防御削血、
  scriptDamage、地形 damageType）；applyHit 尾部曾代发 onHurt → 普通命中双触发（AutoTest
  hitCount 同步双计，hits 181→79 即修正体现）：改为防御削血处触发（0xA/0x1A 完全格挡无实扣
  血不通知）并删除 applyHit 代发。

### 改动
- `Fighter.hx`：+rankMarker 字段；hurt() 防御分支削血处补 onHurt 触发。
- `Battle.hx`：+rankCounter/updateRankMarkers（tickBattle 内 finished 早退之前每 tick 调用，
  覆盖终局后死亡链 78/79→80 的消滅定名次）；addFighter 重置标记+中途入场计数 +1（sub_468011）；
  删除死回调 onHit 与 applyHit 尾部 onHurt 代发。
- `BattleHud.hx`：行永不隐藏（删 dead 隐藏）；AID80 无五官底框（DD/美铃排除）；名次「N位」
  代替血条（rankTexts 懒建，生存模式隐藏）。
- `BattleScene.hx`：伤害数字改挂 onHurt；手动快进（allHumansDown 门、1P 左右键连发调速、
  Cursour SE、FRAME/SPEED 叠加层、speedAccum 节流循环替代固定单 tick）。

### 未实装（记录在案）
- 勝抜き点数块（+580 分数；mode4 ≤4 人 @xLeft−3,v28+24、>4 人备选布局）——分数系统未复刻。
- 复活道具（21 类）被复活者不清名次标记（C 满状态重置是否清未查，边缘场景）。

### 验证
- autotest（seven=1）ok=true 全过（statePhysics 9/9、storyFlow 8 checks）。
- E2E（general-purpose 子代理，CDP/GL 截图）：
  - 败北行保留 +「1位」「2位」渲染于 (38,194)/(117,194)（=xLeft+30/v28+12）+ 死者无五官头像；
  - 快进：62.5→551 ticks/s（900 钳）、600→100→10 逐级步进、SPEED:10% 叠加层截图清晰；
  - 伤害数字：applyHit 后 lastDamage=2、popups=1（双触发修复复测）、真实 CPU 对战自然弹出。

## 2026-09 第五轮（三十）：伤害数字切图/挂层勘误 + 抱みつき投技受害配对 + 柔道跑踢还原

### 用户报障
1. 伤害数字切图错误，位置不对没出现在人物附近，有明显大偏移。
2. 喘气(弯腰)抱住别人的投技，被投的人依旧是喘气状态，没有配合动画和位置偏移。
3. 柔道家的冲刺攻击有问题，参考 C 代码修改。

### 逆向与勘正（KD.exe.c）
- **伤害数字**：绘制 sub_43F1F8（L35997-36046）/ 生成 sub_446744（L39281-39305）→ 已沉淀 logic.md §12。
  旧复刻三处错：(a) 弹字挂 BattleScene.root（屏幕层）而角色挂 stage.charRoot（世界层，charRoot.x=−scrollX）→ 偏移=卷动量；
  (b) 火花切 Effect01 (16,0,16,16)——该处是 4 个 8x8 火花格拼接区，正确 = 类型1 三帧格 0/1/2 各 2 帧；
  (c) y=脚底−56 / 存活 40 帧带淡出，C = y−32−frame/2、25 帧无淡出、x=屏幕x−12 钳 [0,320−8len]、"%2d" 右对齐、**每帧锚定被击者**（结构 +12 存指针）。
- **抱みつき投技受害配对**：52→57（11177-11207）与 53/56→58（11381-11385）写完攻方 pending 后贯穿到拳树尾 **L11386 sub_41B6F5(this) → sub_41B990(受害,59/60)**，同 tick 输入相写受害 pending、同 tick 提交。旧复刻只转攻方 → 受害者滞留 54/55（probe C1/C2 实锤），无被持动画也无拖挂跟随。probe 另证实 A+C 直接抓 15/4/5 态目标（含带 +474 冻结）本就正常（sub_41B990 清 +474/+475 + 提交无冻结门）。
- **柔道跑踢 125 TY3**（27084-27121 + L12431-12436）：tick1 腾空 vz=-400/az=30/+392=1、ax=ay=0；**命中翻越特判**：攻方 +195==3 && +428==125 && +436==0 → +436=+444、+372/=-2、+348=-300（小跳越过受击者切 34/35 空翻帧）；TY3 无计时出口（落地分派结束）。126 减半条件 = 攻方流派 +195==1（拳 TY1）整式÷2（L27163-27176），旧注释"体格"有误。撞墙 34 表 = {178,179,10,135,89,120}，125/126 不在内（L17257-17264）。
- 附带勘正（logic.md）：§4 表 125/126 标题互换（125=踢版/126=拳版）；167 冲刺抓投实为**锚点定位突进拳**（sub_457731 L45580-45634 无 AID/wz 过滤、无受害配对、伤害=lv+敏/3+6×(敏−80)）；柔道系 11 人无人持 0x19。

### 改动
- `BattleScene.hx`：弹字挂 stage.charRoot（世界层）；记录 {obj,t,f,cells,sparks}；每帧重锚（x=屏幕x−12 钳 [scroll,scroll+320−8len]、y=footY−32−t/2）、t 随逻辑 tick 计数（stepped）、25 帧无淡出、每帧 addChild 置顶；数字 "%2d" 右对齐进位；火花 = Effect01 格 0/1/2 8x8 各 2 帧，偏移随受击者朝向翻转、帧0 −4,−4。
- `Fighter.hx`：holdTransition(victimAid)（52→57 配 54→59、53/56→58 配 55→60；字段同 sub_41B990：+324 流派快照、清 +474/+475/+340/+344/+352、清复刻侧 conMask/frameOverride/stateArg）；applyStrikeEntry 增 125 TY3 腾空（vz=-400/gravity=30/airborne、decX=decY=0）；tickState 增 125 case（TY3 翻越空翻帧 frameOverride=(tick−s0≥8)?35:34 + 通用计时退出）；wallHit 34 表去 125。
- `Battle.hx`：applyHit 增 125 柔道翻越写点（stateArg0=animTick、bufX/=-2、velZ=-300；防御中不触发）；attackPower 126 流派1 减半。
- `SeqTable.hx`：transitionTick 125 TY3 → -1（无计时出口）。

### 验证
- probe（pause 页 + 真实 J 键注入 InputEdge 沿）：
  - A+C 抓 15/4/带冻结目标 → 受害 59 ✓（回归确认本就正常）；
  - 抱みつき 52/54 → 按 A → 攻 57 + 受害 59（arg1=流派、位置吸附攻前 16px/骑乘压地 wz-1200）✓；53/55→58/60 ✓；56→58 ✓；直接 f0.tick() 注入 pressedA 同样 ✓；
  - 125 TY3：t1 air=true vz=-370(=-400+重力积分) g=30 decX=0 ✓；applyHit 翻越 s0=animTick、vz=-300 ✓；32 tick 无计时退出、落地链结束 ✓；TY0 计时退出正常（冻结解冻后 tick31 退出）✓；
  - 126：type0 dmg=4 / type1 dmg=2（整式减半）✓；
  - 伤害数字：root=(f.wx/100−12, footY−32) 逐项吻合、钳位正确；字形像素级比对 = DamageFont '2'（r1-r6 白列分布全对）；火花 8x8 十字星于受击者上方 ✓。
- autotest（seven=1）ok=true：statePhysics 9/9、storyFlow 8 checks、4000 ticks、hits=119（无双计）。
- 截图：_screenshots/dmgnum_clean.png（纯数字+火花）、dmgnum_fixed*.png 系列。

## 2026-09 第六轮（三十一）：弹字三重勘误/相机位移驱动/摇耍恒速/抓取门/电网触电传染/电网obj六帧/专用投技 90·93·101 全量实现

### 用户报障（七项）
①投技触发逻辑待核（抓喘气按 A、对方冲刺按 A 反投）；②抓喘气按 B 被放者原地跑；③伤害数字偏远/混入图案/不消失；④场景2被打飞撞电网不触电、触电应传染；⑤场景2电网 obj 只显示左边且只蓝色；⑥部分角色技能未实现（国夫/阿力第三技能=替换默认投）；⑦相机无法保证玩家在屏内。

### 逆向与勘正（docs/logic.md 新增 §13 汇总，全带行号）
- **弹字**：−12 双加（root 一次 + 每位一次）；`stepped` 在弹字循环之后自增 → p.t 恒 0（永不消失/火花常亮/多层叠画="混入图案"）；切图 (d×8,0,8,8) 本身正确（BMP 实测 80×8 十格）。
- **相机**：C 驱动量 = +388 = 物理 tick 实际整数位移×100（L17313-17316），非指令速度；复刻误用 velX 且 /100 截断 → 走路镜头 0px/tick。
- **摇耍**：B=62/63 → 受害 135/89 每 tick 恒写 ±180（自身朝向）、帧 10 tick 交替、无伤害；旧实现 tick1 一次写入+摩擦 → 原地跑。
- **抓取**：A+C 白名单含 15/10（反投=同一路径）；134 量化 ≤1699/≤599；+272 为同 tick 临时标志（40 tick 窗口系建模偏差）；空手门 +480==0。
- **电网**：sub_42455B 无条件写 +432（地形结算不经 (31,43) 门）；传染 = 帧 72/73 攻击框 + hitType 4 → 17。
- **obj**：EntryPat num=−1 → 行×列自动（sub_49D318 L76121）。
- **专用投**：sub_41B6F5 L19924-19968 技能替换块（docs 旧版漏记）——0x1B→93/111（国夫）、0x2D→101/115（阿力）、0x10→90/110（とらいち/とらじ）；+258 修正（57/58=×7/10、专用投=÷2）、+242 待结算直扣、提交管线 +392=1 免离地下落。

### 改动
- `BattleScene.hx`：弹字循环移到逻辑 tick 循环后消费 stepped；寿命 >24；b.x=(pad+i)×8；火花偏移 +12/−4 修正；y 钳 ≥0。
- `Battle.hx`：相机改 dispX（实际位移 px）驱动 + 仅消滅态排除（78/79 计入）；resolveHolds 一次性消费（删 holdPendingTicks 40 tick 窗）；findGrabTarget 目标 +304 门；findBendTarget 量化 ≤1699/≤599；attackPower +135=10/+89=0/专用投组 0/+169=throwDmg。
- `Fighter.hx`：dispX 物理 L17313 等价回写；syncHeld dispX 随攻方；CONVULSE 每 tick 恒速 ±180+摩擦豁免；SHOCK 删随机方向；grab 空手门；punchAttack 134 持械豁免；搬运 velY ×7/10；reactTo forceState（电网强制换态）；applyDamageFloor 释放抓持链；bumpFloor yPx 参数 + moveAxisY 挂接；startFreeFall 专用投组豁免；**专用投系统**：grab258/throwDmg 字段、throwSkillReplace() 挂 grab() 与持人 A 路径、90/93/101/110/111/115/169 七态 tickState + SeqTable 帧表 + tryLandBounce 110 扣血分支 + 落地分派（90/110→二落 12/44，93/111/169→13）、needsHeldPhysics()（约束吸附仅定 x/y，z 自积分）。
- `StageView.hx`：EntryPat num=−1 行×列自动展开（修右柱不可见/左柱冻帧）；obj BMP 后到回调立即 tickObjs（seek/pause 冻结态可见）。
- `Bmp2Tile.hx`：纹理 filter 显式 Nearest（注释与实现对齐）。

### 验证（探针+autotest）
- 弹字：root.x=wx/100−12 精确、数字位 [0,8]、25 帧整消失（frames=25）✓。
- 相机：ArrowRight 实键 → sx 钉 261 恒定（cam 与位移 1:1 19/19 tick）、撞栅栏 cam 钳 48、全程 <320 ✓。
- 摇耍：135 velX 恒 −180、帧 36→37（10 tick 交替）、hp 无损 ✓。
- 电网：34 态撞入 → 17（hp−14、推向场心+上抛）；f1 贴身 2 tick 内传染 → 17 ✓。
- obj：objPatterns=6、双柱 visible、seek 冻结态可见 ✓（注：drawImage/CDP 截图对 alpha:false 上下文均读伪影，颜色验证以状态断言为准）。
- 专用投：93/111 全链 t1 替换→tick6 受害起跳→tick36 释放→169（dmg12 vz700）→落地 13，无直接扣血 ✓；101/115 三拳 3+3+1=7（第三拳 tick40 新基数）→29 ✓；90/110 双腾空 vz=-1200 → 首落受害扣 14（唯一点）双向弹开 → 攻二落 12/受害二落 44 ✓。
- autotest（seven=1）两轮 PASS：statePhysics 9/9、storyFlow 8 checks、4000 ticks ✓。

## 2026-09 第七轮（三十二）：死体冻结根因（相机出屏同源）+ 倒地体交互全量（踩体69/70·举起64·A/B投·跳砸132/133）+ 调色板分派勘误 + 弹字置顶

### 用户报障（五项）
①相机不跟随玩家、角色跑出屏外；②国夫投技受害落地直接起身（应首落扣血弹开、二躺平）、火球边缘应粉非蓝；③伤害数字被角色遮挡、火花只在特定情况可见；④倒地角色交互未实现（上下骑乘、按 A 举起）；⑤被击败保持最后受击态、无闪烁消失/掉落、HUD 头像无变化、故事模式打完不结算。

### 逆向与勘正（docs/logic.md 新增 §14 汇总，全带行号）
- **死体无 dead 门**：C 角色逻辑（sub_402C05/sub_4126CE）对死体照常运转——受击链完成→44..47→78/79→80；+474 冻结倒数照常清零；站立死亡（非 44..47 致死）为边缘态、死体仍可被再命中。复刻旧版 tick() 入口 `if(dead) return` → 死体冻结在最后受击态 + **dispX 残留旧值 → 镜头被死体持续拖走（①⑤同源根因）**。
- **HUD 头像无表情分档**：脸号=+190 静态（变身 +528），唯一变化 = AID==80 → System02 (48,0,16,16) 无五官底框不叠脸；78/79/hp==0 不换脸（复刻 refresh 已实现 AID80 分支，链修通即生效）。
- **调色板分派**（39147-39161）：mode0 対戦=队伍+1；**mode1/2/3 故事/勝抜き/生存 = skin+1**（-1 路径）；mode4 七面=队伍+1。169/110 燃烧体无专属调色板（火焰色=Body0N 帧 123 像素+调色板选择）——复刻旧版故事/生存按队伍槽选板，敌方全体 02p → 火焰帧固定索引映射成蓝。
- **倒地体交互**（§14.1-14.3）：上下踩体=69/70（sub_444DE2 |dx|<6px |dy|≤5 |dz|≤16 异队 + sub_41B65C 存活/无人踩/未被举；70 tick8 直扣 拳/15 + 44↔46 翻身 + Hit01；+470+=りばーす+60 一次性闩 +300）；按 A 举起=64（sub_446814：44/45 且 pending 同值、|dx|≤600、|dy|≤500、wz 相等、存活、**无队伍过滤**；tick>8 挂接 sub_41714D；sub_417780 头顶 z−2400 同步+速度全清+跳过地形；搬运帧覆盖 立44/走45/奔46·48/跳52·53）；A 投=65/66→受害 136/137（±500/+400 下砸 g30）；B 投=67/68→受害 138（±250/-340 上抛 g25）首触撞击扣 +242、二触 46；跳砸=拳133/踢132（sub_446A62 |dx|≤16px；伤害 stat×1.2+stat×跳/200；+348=-420 跳砸；落地→12；命中倒地体压回 46/47 且 +470+=18，148→+8）；docs「骑倒地者 82」系误记（82=同队肩车）。

### 改动
- `Fighter.hx`：**tick() 删 dead 整段 return**（死体跳过输入/AI，invuln/+474 倒数/状态机/物理照常——①⑤根因修复）；hurt() dead 门改 gone()（死体可被再命中送入倒地链）；落地分派/59·60 释放支删 `!dead` 门；110 首落复制攻方朝向（sub_425D70）+前向弹开+清 +180/+177+g30、90 背向弹开；136/137/138 首触扣 throwDmg(+242)、vx/2；**倒地体交互系统**：carryPartner/carriedBy/mountTarget/steppedBy/stompLatch/lieExtCount/liftTarget/throwFrom 字段、64/65/66/67/68/69/70 tickState+SeqDef（69 F56 吸附、70 F57→F58、65-68 F29+Karaburi）、踩体入口（handleGroundInput 上下）、69 按 A→70、70 tick8 踩踏+翻身、被举 syncCarried（头顶 24px+dispX 随搬运者）、搬运帧覆盖（resolveFrame 绝对帧）、releaseThrow A/B 双路、startLift tick>8 挂接、搬运者被击/死亡 → 被携者抛落（50+快起武装）、reversValue()（sub_423AC3 五档 HP 比例）+loadGetupTimer 改用、lieExtend()（+472 衰减上限 20）、44/45 被举中不起身、GETUP 入口清踩体链、hurtFull 倒地追打加时（132/133→+18、148→+8）；landDispatch 补 132/133→12、138→46。
- `Battle.hx`：findLiftTarget/findPoundTarget/findClimbTarget 三索敌；attackPower 132/133（stat×1.2+跳加成）。
- `BattleScene.hx`：**弹字/火花置顶**（重挂移到角色纵深重排之后——数字被角色遮挡/火花"特定情况可见"根因）；火花与 PutDamage 门解耦（门只管数字）；**调色板分派勘误**：故事本战+最终战+生存（含重掷）+勝抜き → skinId、七面 CPU → 队伍色。
- `SeqTable.hx`：67/68/69/70 新增；138 改无限段（原 10 tick 播完经 transitionNext 误转 50 空中坠改）。
- `Aids.hx`：64/65/66/67/68/69/70/132/133 常量。
- `DeathDownProbe.hx`（新增，?downprobe=1）：21 项 headless 回归——死亡链 3→37→78→80+掉落+终局、站立死亡边缘+死体再击倒、踩体 69/70（吸附+加时+踩踏+翻身+回 69+体消失退 12）、举起 64（头顶 24px+同步移动+A 投 136±500/+400+首触扣+B 投 138 上抛+撞击扣+二触 46）、跳砸 132（入场 -420+落地 12+命中压回+加时）、相机（RUN 钉 247/WALK 钉 247/4 人混战 1200 tick 不出屏）。

### 验证
DOWNPROBE 21/21 PASS；STATEPHYS 全 PASS；StoryFlowTest 8 项 PASS；AUTOTEST 战斗闭环 PASS。火球颜色待实测确认（调色板分派已按 C 修正）。

## 2026-09 第八轮（三十三）：调色板队伍桶勘误（白服根因）+ 受击表现（火花仅连打招/格挡不弹字）+ 169 人体弹落地链 + 骑乘 B 跳踩 139 + マッハパンチII 补完

### 用户报障（五项）
①上轮调色板改动错误：故事模式全员白衣、火球依旧蓝边；②正常受击应只弹数字无火花、格挡命中不弹伤害；③国夫投技的人体火球直接进落地态无投技伤害（应仰面平躺）；④骑乘状态还应有 B 键不同效果；⑤未实现招式（例：阿力按 A 的马赫拳II）。

### 逆向与勘正（全带行号，已写回 logic.md）
- **调色板根因（logic.md L936/L1144 双勘误）**：+194 直接拼 `%02dpPalette.bin` 文件号（20337）；**+193=队伍桶序号**（唯一写点 sub_475050，战斗 init 38919 经 sub_4575B4 按队伍人数前缀和取桶；mode2/3 改写 38959-38962 = nn>=人类数?人类数:0）——**与 Skin 列无关**；Skin 列只作 +498 SkinColor 覆盖键（sub_41D84A 20878，SkinColor.txt 条目 0..2）。故事（-1→+193+1）=玩家队 01p、三支敌队 02p/03p/04p；勝抜き/生存 CPU=02p；対戦/七面=队伍+1。上轮把 Skin 列当调色板索引 → Skin=0 的 53 人全 01p 白饰带。**火球色定论（逐字节）**：Body 帧 123（pattern 135）仅用索引 240(245,245,245)/241(48,120,255)，13 套调色板全同、sub_41C48F 无槽位重排 → **原版人体弹即白核蓝边**；粉色属 Effect01（idx1=255,165,114 命中特效）。上轮「火焰帧被映射成蓝」结论作废。
- **受击表现（sub_4561A5 全 12 调用点普查）**：type1 命中闪光**只在招式 91 升龙连打（tick%38∈{2,6,8,12,38}）与 92 地面连砸（每 5 tick 双发）**的脚本点出现，普通命中无任何火花；格挡削血 L12062-12071 **直写 +214** 不经 sub_41261C → 无弹字，防御音 L12072 + 共用 +474 段（L12600-12626）→ 非破防格挡也有停顿+滑动。
- **169 落地链（sub_4126CE 首触弹跳族 17377-17433）**：每次触地 Down01；+436==1（未撞过人）→ Hit03 + `sub_41261C(this,+242,+316,1)` **自伤弹字** + 反弹贴回地面 vz=-400/vx 再半(合计/4)/g30；二触 +436==2 → 同向 45/反向 44；撞过人的触地 ++→2 → 一触即 44/45 无反弹。169 tick1 `+316=+304` 记功投者、+240=+242 后每 tick +1（对第三方威力）而 +242 每 3 tick +1（落地自伤）——两者增速不同。docs L1091「落地→13 无自伤」勘误。
- **骑乘 B（踢树 case 0x45，L11632-11637）**：持 0x2A→100（旋转压制）；否则 **139 跳踩**——与 132 共用 tick1 体（case 0x84/0x8B，L27395-27428：腿×1.2+腿×跳/200、+348=-420、帧 55/25、Jump 音），命中走常规管线（**139 不在 +470 加时表**），**落地 case 0x8B（17537-17563）：+304 目标仍 44..47 → 回 69 重骑，否则 12**。70 态按 B 无效果（70 落提交器 default 清 +404）。
- **マッハパンチII=0x2F（りき CharData={47,6,45}）**：名表 byte_4B46C0 提取（表二索引=id−128，有效 0x80..0x8C，旧记 id≥0x89 有误）；拳树出口 **无条件**升级 +432=182（11196，优先级 2→145 > 0x2F→182 > 0x12→160）；**C 无 case 0xB6** → 提交器清零组（12943/12958-12962）清全部输入使能且无退出路径 → **原版按 A 即软锁死招**；docs L626「182=哨兵指令抓投」误植（35224-35398 属 AID 86，L28623 `+428!=86` 门）。复刻**补完**为拳版四段连击（镜像 181 case 0xB5 32712-33050 换拳基数：tick1 拳×75%（空中+拳×跳/200）、末段窗（TY 22/25/23/25）起拳×85%）。

### 改动
- `BattleScene.hx`：调色板 7 处重写——buildBattleFighters（対戦=队伍桶+1 / 勝抜き=人类?0:rosterPlayers）、生存（玩家 0/CPU 1，含重掷）、故事（s+1）、最终战（玩家 0/敌 1）；spawnHitFx **删火花**（普通命中无火花的 C 结论），弹字管线与置顶保持。
- `Fighter.hx`：169 tick1 装 throwFrom(+316)/projAtk(+240) + 每 tick projAtk++；tryLandBounce 新增 BODY_PROJECTILE 首触（Down01+朝向=vx 符号+反弹 vz=-400 vx/4 g30+Hit03+自伤+242）；landDispatch 新增 BODY_PROJECTILE 二触 44/45；格挡削血删 onHurt 弹字 + 非破防格挡补 hitStop=6/hitSlide（Config.hitStop 门）；拳树出口 0x2F→HEAVY_KICK 无条件（删 findGrabTarget 条件）；grabStrike 收敛为 GRAB_STRIKE 专用（删 182 误植抓投链）；骑乘 69 按 B → attack(MOUNT_JUMP)；landDispatch 新增 MOUNT_JUMP（回骑/HIT1）；132/133/139 共用 tick1 入场。
- `Aids.hx`：MOUNT_JUMP=139；HEAVY_KICK/BODY_PROJECTILE 注释勘误。
- `Battle.hx`：attackPower 169→projAtk、132+139 同式、181/182 补 C 公式（75%/85% TY 窗）；isMemsetTick 181+182；hitType 181+182；applyHit 169 命中第三方 → stateArg0=1 + 空中 vx/2（触地改道无反弹）。
- `SeqTable.hx`：S(181)/S(182) TY0..3 帧梯（四段 0/1/0/1/16..19 等，TY 退出口 33/37/31/36）；transitionTick 补 182；S(139) 改名骑乘跳踩。
- `DeathDownProbe.hx`：31 项——新增 169 首触自伤+反弹+二触平躺、69+B→139 跳踩+命中+回骑、182 入场/段击命中 3 次/≤37 tick 退出、格挡削血无弹字+普通命中弹字对照（onHurt 计数）。

### 验证
DOWNPROBE 31/31 PASS ×3 轮；STATEPHYS 全 PASS；StoryFlowTest 8 项 PASS；AUTOTEST 战斗闭环 PASS。调色板数值验证：01p..05p idx2（饰带主色）=白/棕/蓝/绿/黄互异；生存截图 02p 饰带色(191,135,90)×1956px 与 01p 白并存（队伍饰带级差异=原版设计，主体为黑裤+肤色故直观近同）；火球=白核蓝边与原版数据一致（粉色属命中特效层）。

## 2026-09 第九轮（三十四）：マッハパンチII 真实块再勘（出拳连打）+ 场上武器系统全量实现 + 技能全表审计与被动技补齐

### 用户报障（三项）
①阿力技能明显错误：按 A 应出拳，现在和国夫一样出脚，马赫拳II 明显错误；②实现场景的武器投掷物生成以及拾取使用；③检查各种指令的出招是否都已实现，以及被动技能等。

### 逆向与勘正（已写回 logic.md/animations.md）
- **182 真实运行体（上一轮「软锁」结论作废）**：sub_4097FE 无 case 0xB6 仅指招中无输入处理；**sub_426990 哨兵块 34737-35217 有完整逐 tick 实现**——帧梯（徒手 SO1, 拳帧=124 普通拳帧×2+收尾重拳）：TY0 2/3/2/3→20..23（退≥36）、TY1 0/1/0/1→24..27（退>32）、TY2 1/2/1/2→24..27、TY3 1/2/1/2→27..30；tick1 +240=拳×75%（空中+拳×跳/200）、终结 tick 20/20/23/23 → 拳×85%；memset {TY0 4/12/22, TY1 4/11/18, TY2/3 4/12/23}；SE Karaburi {4/12/20 等}；+248=255 → 收尾相位 0；持械变体（武器类型1）基础库 194..196/208..211、tick17=拳×倍率/150、退≥32→3。35224-35398 的 62..65 帧梯确属 AID 86（L28623 门）。上一轮复刻的「镜像 181 踢帧梯」正是用户看到的出脚——现改为 C 真实拳帧梯。
- **武器系统全链路（两轮子代理, 逻辑.md 新增 §14.3）**：+7524 每槽 196B 状态机（0 躺地/1 被持/2 飞行/3 滚动/5 悬浮/6 重生/8 爆炸）、14 类型（手册序, 存储值=序−1, type12=躲避球投掷专用）、三路生成（初始挂手/补槽数从天而降/全丢重生 100..159 tick）、拾取门 L10814（SA=28+WeaponGet, 空中接 Tsukami）、持械分派（拳树 11235-11274: 142/143/145/170/174/175/182/134；踢树 11636-11830: 特技 0x1D..0x46→171..198, 默认 **143 投掷**）、投掷弹 sub_4917E7（伤害=(基准+冲刺/空中加成)×威力词/100+50, 变体修正, 初速按类型, 引信 300..599）、命中 LABEL_203（4×+192/防 背袭×85%, 击飞类型5→35）、爆炸 state8（无专属范围, +192 直读, 倒地免疫, 帧 153..156）、掉武器 sub_41F6DE、无耐久。多页 docs 勘误：L274 捡索敌函数、L390/L437 sub_43E620=+190 威力词直读非类型表、L782 投掷初速与 maxFricA 无关、L450 帧基址精化、L422 27/28=捡道具/捡武器、dword_4B7180 手持姿势表=14 类型×11 pose-class（非 4 体格）。
- **技能全表审计（Explore）**：sub_41BA53=+520..522 三字节线性比对（非位掩码）+ 流派4 自动持有 0x00..0x0A/0x10/0x17（20015-20017）+ 变身期 0x26 失效；两张名表全量提取（73+13 条）已写回 logic.md §13.1；**缺失清单：常规技 27 个**（004→147、006→149、007→150、008→151、00D→156、00F→158、014→91、015→92、022→94、024→178、026→95 变身、027→96、02A→100、02B→190..193、030→102、036→188、037..03B/047 专用投 103..108/117..122、048→200 合体技）+ **被动技 9 个**（0x82 ねっけつこうは、0x83 そこぢから、0x84 いだてん、0x86 くうちゅうさっぽう、0x87 ぶきなげかくせい、0x89 ぶきガード、0x8A ぼんばーまん、0x8B ねたふり、0x8C うみんちゅ）；半成品接线缺口：0x19→167、0x11→159、0x13→161、0x23→177、0x25→179、009→152、003→146、00C→155。docs 勘误：0x27 触发键=+420 上双击（旧记 +419 笔误）。

### 改动
- **182**：SeqTable S(182) TY0..3 换真实拳帧梯（2/3→20..23 等, 退 36/33/36/36）+ 删旧「指令抓投」误植块与重复 S(181)；transitionTick 182=[36,33,36,36]；Battle attackPower 182 终结窗 [20,20,23,23]、isMemsetTick 逐 TY 实测值、hitType 相位 [22,20,23,23]；Fighter tickState MACH_PUNCH 补 Karaburi tick 点+退出检查（显式 case 吞 default 路径的回归已修）；Aids HEAVY_KICK→MACH_PUNCH 改名。
- **武器**：新 `WeaponEnt.hx`（状态机/生成 rollType rollPower/throwFrom 伤害+弹道/爆炸/落地弹跳音/重生）、`Battle`（weapons[]、initWeapons、randomGroundCell/groundZAt、findWeaponNear 800/1600 双窗、pickupWeapon/dropWeapon/throwWeapon、weaponHits 位图命中+爆炸直读+倒地免疫、updateWeapons 全丢重生）、`Fighter`（heldWeapon/catchTimer 字段、armedPunch/armedKick/kickThrowVariant 分派、WEAPON_THROW tick5 SE+tick9/10 掷出、PICKUP_WEAPON、resolveFrame 持械帧基址 135/215+跳 6/139·222/221+武器类变体键 100..104、hurt 掉武器 12324、行走+空中拾取门、attack() 接击窗 +222）、`SeqTable`（S(28)、S(142)×4 武器类帧梯、S(143)×3、S(134) 持械 208..211、删旧 S(142)/S(143) 泛型）、`BattleScene`（initWeapons 挂接+weaponRoot/WeaponSprite 渲染层, 手部锚点近似 +6/-8）、新 `WeaponSprite.hx`（WeaponCG→WeaponTP→Weapon.bmp 8×8 合成, 镜像语义同 FighterSprite）。
- **被动技**：Fighter 新增 stat getter 族 punchVal/kickVal/thwVal/weaponVal/wtVal/aglVal/jmpVal/defVal/lowHpMul（0x82/0x83 低血五档 150/135/125/115/110 中间档近似、0x84 奔跑×5/4、0x86 跳×3/2）并全线接入 Battle attackPower/defenseStat/weaponStrikePower/WeaponEnt.throwFrom；hasSkill 补流派4 自动持有例外；0x87 投掷基准+50（1/2）；0x8A 持弹引信冻结；0x89 持轻武器可防御门；0x8B 起身被骑反杀 71/72。consumeItem case17 补 f.wt（+510）。
- `DeathDownProbe.hx`：新增第 12 节 7 项（initWeapons 布槽、从天而降落地、行走按住 A 拾取 SA=28、持械拳 142、按 B 143、tick9 掷出弹、弹命中扣血）。

### 已知留待（下轮候选）
踢树防御蓄力系（003/004/00C/00D/00F→146/147/155/156/158）、纵向双击系（023→177、025→179、009→152、011→159、013→161）、0x14/0x15（91/92）、0x22→94、0x24→178、0x26 变身 95 全链、0x27→96、02A→100、02B→190..193、030→102、036→188、专用投 103..108/117..122、048→200 合体技、0x82 队友死亡增幅/AI 侧、0x8C 水中加成、武器手部锚点精核（CG v2 帧 +10..+15 字节）、 WeaponRate 菜单界面、AI 武器意图（去捡武器）。

### 验证
DOWNPROBE 38/38 PASS（含武器 7 项闭环）；STATEPHYS 全 PASS；StoryFlowTest 8 项 PASS；AUTOTEST PASS；182 出拳动画经截图三帧验证（tick5/12 直拳、tick24 上挥收尾、TY1 退 33 吻合）；构建零警告。

## 2026-09 第十轮（三十五）：跳肘帧相 + 弹性垫/撞高地块 + 击退瞬移 + 秒起 + 持械渲染精化 + 屏幕缘推回

### 用户报障（六项）
①对倒地攻击的跳跃肘击应跳到最高点下落时才出肘击动画；②stage1 弹性地块冲刺撞上应反向继续冲刺、撞非斜坡高地块应撞飞倒地；③受击后退跨高低地块边界会瞬移上高地块；④偶发倒地后立刻起身；⑤持械武器动画/偏移/旋转不对且被角色遮挡；⑥手控玩家仍会跑出屏幕外，要求对照 C 重做相机。

### 逆向与勘正（三个 Explore + 主代理定点核对，已写回 logic.md）
- **持械渲染全链（此前「待精核」项落定）**：被持武器与角色同 pass 插层渲染（帧记录 +15 = 武器插入层, sub_475EB0 L58057），手部锚点 = 帧记录 +11/+13（dat 左向基准, +12/+14 为加载器取负镜像, 朝向 +424 0=左/1=右 索引取用）；帧号 = dword_4B7180[44×存储类型 + 4×姿势类(帧记录+10)]——**已用脚本从 KD.exe .data 0xB7180 提取 14×11 全表落码 WeaponEnt.HELD_POSES**（旧 docs「4×体格」勘误）；blit 无旋转只有 flipX/flipY（flipX = part6 异或朝向==1）；dat v2 扩展 4B = [+10 姿势类, +11 手x, +13 手y, +15 插入层]（旧解析误当 [姿势,x0,x1,y]）；姿势类 0 该帧不画武器；y 排序 pass 排除 state==1。
- **弹性垫 = terrain 1**（勘误「1 无消费」）：奔跑系 {10,125,126,135,89} 撞阻挡格且格 terrain==1 → 翻 +424/+372/+352 保持奔跑反向（L17240-17252）。撞非斜坡高地块 = 34 表分派 {178,179}∪地面{10,135,89,120}：入场 vx=±200 反向/vz=-500/g40 抛起落地 44/45（撞飞倒地）；音效+自伤仅 178/120 子支；125/126 不在 34 表。
- **攀爬/阻挡按 +392 分档非按状态**：地面统一可爬 ≤4px（坡邻接坡码≠0 → ≤12px 吸 z），空中阈值 0（脚低于格顶即挡）——击退不飘上高地块；Y 轴地面 800/空中 0；被挡=回退对齐格边不改态不清速；docs 旧记「倒地 ≤0/空中 ≤4px」勘误。
- **屏幕缘推回（跑不出屏的真正机制, L17003-17020）**：每 tick X 位移改写为落到屏幕 [8,311] 的修正量；门 = 图缘 8px ∥ 人类(+164==0, CPU 标志非朝向) ∥ 非生存模式；被钳 tick 的镜头驱动量 +388 加回 velX（L17316 v93 项）；相机本体算法（§11/13.3）逐字核实无第四门, ±80 钳每人体。
- **+471 装填武装 4 写点普查**：48 起身 tick1（L16394）/49 结束/搬运释放/全量重置——起身 tick1 即再武装, 起身中被击倒会重装计时（秒起根因=复刻把武装挂在了起身结束且装填窗空缺）；+246 仅反应 33..40 更新（L12275）。
- **图缘分派**：147/187/104 速度反转、178/179/120→34、61 反弹小跳；奔跑撞图缘仅钳制不换态（复刻旧行为 RUN→34 系误读, STATEPHYS 对应断言已改）。

### 改动
- `Fighter.hx`：resolveFrame 补 132/133/139 速度分帧（velZ≥0?55/54/54:25, 复刻原先整段保留旧帧）；moveAxisX 重写（空中 X 闸门 + tileBlockHit 分派链：伤害线→弹性垫→34 表→147 系反转）；moveAxisY 空中阈值 0/地面 ≥800；enterWallBounce 改 34 真实入场（200/-500/g40）；edgeDispatch（图缘）+ physics 内屏幕缘推回 + dispX 驱动补偿；GETUP tick1 重挂 getupArmed；hurtFull 的 +246 加 33..40 反应门（scriptDamage/applyDamageFloor 的越权更新点删除）。
- `WeaponEnt.hx`：HELD_POSES 14×11 全表 + heldFrame()；throwFrom 速度符号修正（dir 是 0/1 朝向码, 原 `150*dir` 左掷 vx=0 → dirS 带符号）。
- `FighterSprite.hx`：weaponSpr 子节点 + setFrame 层循环在 weaponLayer 处插层 + syncHeldWeapon（每帧姿势表查帧+手部锚点定位+朝向镜像+姿势类 0/眨眼隐藏）。
- `BattleScene.hx`：武器渲染循环排除 HELD（被持改由角色精灵内插层）；躺地/飞行镜像改 dir==1（dat 左向基准）。
- `CharGraphic.hx`/`Types.hx`：v2 扩展 4B 解析为 poseClass/handX/handY/weaponLayer。
- `WeaponSprite.hx`：头注释更新（锚点已精核）。
- `DeathDownProbe.hx`：新增第 13 节 3 项（倒地体旁 A→133（举人窗/跳砸窗分离：600<dx≤1600）、上升帧 25、下落帧 54）——41 项。
- `StatePhysicsTest.hx`：撞墙断言改为 C 语义（RUN 撞图缘仅钳制, 34 在格阻挡路径）。

### 已知留待
34 分派 178/120 支的自伤(+242)未实现；terrain7 阻挡格坠穴支未接（图内坑已走 LABEL_565）；姿势类 11 越界读表尾零的边缘；AI 拾武器意图；武器 handY 垂直锚在特殊姿势的逐帧校对。

### 验证
DOWNPROBE 41/41 PASS；STATEPHYS 全 PASS（含新撞墙断言）；StoryFlow 8 项 PASS；AUTOTEST PASS；构建零警告；交互视觉验证（持械贴手/双朝向、133 两拍帧、跑动不出屏）由独立代理完成（结论见会话）。

## 2026-09 第十一轮（三十六）：跳踩帧差 + 受击瞬移根因 + 冲刺跳打断 + 投技伤害链重建 + KO 掉落门 + HUD 名次位

### 用户报障（六项）
①骑乘按 B 出的是肘击，应是跳踩；②倒地跳肘仍会令受击者瞬移到更高地块；③冲刺攻击应可在攻击途中跳跃打断；④整体伤害偏低，复查伤害算法；⑤角色被击败消失时没有生成道具；⑥战斗 HUD 名次显示在顶部而非底部。

### 逆向与勘正（Explore + 主代理定点核对，已写回 logic.md）
- **132/133/139 落地帧**：C case 0x84/0x8B 共用体（27394-27432）落地帧 **55**、0x85/133 落 54——docs §4.1「139 用 54」系误读已勘正。骑乘按 B（踢树 case 0x45 → 139 跳踩）本就正确，错在复刻把 139 的落地帧画成了 54（肘击帧），与 133 视觉无法区分。
- **+475 命中停顿滑动 = 纯绘制抖动**（sub_40230C 10112-10113 画前 +328±100 按 **+424 朝向**偏移、10279-10280 画后**还原**）——不落模拟坐标；docs 旧记「+436 方向瞬移、唯一位移」两处均误。复刻曾把它做成 tick 内永久直写 wx：绕过 X 阻挡落进高格，下一 tick 贴地吸附（LABEL_565 条件 = 脚−地<800 且 地−脚≤v99 步坎容差，**地高于脚超容差不吸附**）把身体瞬拉上高地——这就是受击瞬移的真正根因（上一轮的空中阈值 0 只挡了飞行路径，没挡这条）。
- **投技/骑乘/踩踏脚本伤害全链（+242）**：写端 sub_41EF8A（21419-21458）压缩式（>32 时每满 8 点的第 k 段只收益 8/(k+2)，40→36/48→38/100→47 软上限 ~55）；攻 57 tick1 预写受害 +242 = 投×流派%（28/27/26/30）×(+258: 1→×1.2/2→×0.7)；攻 58 = 38/35/30/40%；受害 59/60 按 TY 分段交付（骑乘 tick6/21/36 各 3/4、TY1 1/3+2/3、其余全额），61 = +240=2×+242 + 撞人全额，70 tick8 = 拳/15。**复刻旧实现用 `4×投/防`（命中管线式）替代整套 +242 链——伤害 5~7×偏低，即「整体伤害偏低」主因**；普攻管线 `4×atk/def` 逐环核对与 C 一致（getter 原值、流派补正已实现、无后置乘数），本身无 bug。
- **KO 掉落模式门错位**：C 门 = {0 故事, 1 対戦, 4 勝抜き}（生存 C3 无掉落）；复刻编号 3=トーナメント(=C1)、4=生存(=C3)、勝抜き未实现 → 门应为 {0,1,3}。旧门 {0,1,4} 把最常用的トーナメント排除（=「被击败不掉道具」根因），反而给生存掉了道具。同源错位：屏幕缘推回门 `mode≠2` 应为 `≠4`（2 是死值 → 旧门恒真，生存 CPU 屏外入场会被错误钳制）。
- **冲刺攻击跳打断**：跳门列表 {10,8,125,126,131,166,97}（10961-10968）——125/126/166/97 中 A+B 同按 → SA=8 惯性跳（跳 > 攻击优先）。

### 改动
- `Fighter.hx`：resolveFrame 139 落地帧 54→55（132/139 共 55、133 54）；tick 删除 +475 直写 wx（滑动移绘制期）；integrateZ 吸附加高差上界（地−脚 >8px 不拉扯，Y 步坎 ≤8px 仍吸附）；tryJump 惯性跳门扩为列表 + tryDashJumpCancel（RUN_KICK case 顶与 default strike 支各挂一次）；+242 链重建——compressThrow()（sub_41EF8A 压缩式）、57/58 tick1 预写受害 throwDmg、59/60/61/releaseSlam 交付点全部改读预写值（throwDamage(4×投/防) 删除）；屏幕推回门 mode!=2 → !=4。
- `Battle.hx`：onFighterGone 模式门 {0,1,4}→{0,1,3}（noHeavy=勝抜き专属随未实现标注）。
- `BattleScene.hx`：绘制侧 +475 抖动（hitSlide && hitStop 偶数 → sp.x±1 按朝向）。
- `BattleHud.hx`：名次文本改画在血条行位（xLeft+30 / v28+12，即 (79*(槽%4)+38, 28*(槽/4)+194)），旧坐标 (79*(i%4)+30, 28*(i/4)+12) 落在屏幕顶部。
- `DeathDownProbe.hx`：新增第 14 节 4 项（45→78/79→80 死亡链、80 tick1 掉落、行走按 A 拾取移除）——44 项。
- `StatePhysicsTest.hx`：新增 teleport（高格不吸附 + hitSlide 不落坐标）、throw242（压缩式 40→36/48→38/100→47 + 57 tick1 预写 11/13）、dashcancel（125 A+B→SA=8、单键不触发）三组断言。

### 已知留待
242 压缩式的百分位累加整除次序按反编译语序直译，极端大值（>400）的尾差未逐点比对；勝抜き模式未实现（noHeavy 半数剔除随之缺席）；61 撞人全额 +242 的第三方命中管线（+240=2×+242）沿用近似；故事模式 CPU 等级成长（sub_41D84A）未接——CPU 无成长时体感与原版有差；普攻 4×atk/def 数值本身即 C 原版刻度（拳 39/防 80 → 2 伤害/击），与原版对照如有出入需以原版实测弹字校准；**Item.bmp（体验版 9270B=256×32）仅 16 格，掉落 type 17..22 图块越界**（docs「占前 22 格」与本文件尺寸矛盾，待全版资源核对）；BattleScene survivalMulti 判 `mode==2` 而复刻生存实为 mode 4（死值分支，生存 HUD 挂接待核）。

### 验证
DOWNPROBE 44/44 PASS（含掉落拾取闭环）；STATEPHYS 全 PASS（teleport/throw242/dashcancel 新断言）；StoryFlow 8 项 PASS；AUTOTEST PASS；构建零警告；HUD 名次位置与 KO 掉落道具的真实浏览器视觉验证由独立代理执行。

## 2026-09 第十二轮（三十七）：武器三症结根修（生成图≠实物 / 持械朝向偏移 / 投掷不可见）+ 武器对象全链对齐

### 用户报障
① 武器生成时图像和实际捡起的东西不一致；② 角色左右朝向的道具不一致、y 偏移明显错误；③ A 打击与 B 扔出效果有问题，B 扔出看不到物体。

### 逆向与勘正（全部写回 logic.md §4 武器块 / resref.md WeaponCG/TP 行）
- **战斗开始武器 = 直接躺地非天降**（sub_4647F2 尾循环 → sub_490BDC 落下支 `z=−100×地面高; +12=0`），`+20` 保持槽复位 0 → **原版开局全部武器画帧 0**（生成图像与实物不一致是原版固有表现；复刻此前天降 + 球自旋帧反而偏离）。重生路径才天降且只置 +172（+168=0 → 不参与命中/接击）。
- **状态机归属勘正**：+12 状态机在 sub_4967E4（非 sub_49507B，后者仅重生入口）；sub_4914CC 做 `+12!=+16 → +12=+16, +156=0` 搬运；**躺地 state0 跳过整块 → +20 冻结**；绘制帧 = `+20+(s8)+22`。
- **state2/3 类型帧式全表**（相位 +156）：木刀 14/15 wob + 8tick 翻转、タイヤ `+80+=|vx|×1.5`（≥4000 归 0）帧 `+80/1000+27`、ゴミ箱/岩 = 帧基固定 + **+22 变体**（`p/10%4` / `p/4%4`）等 14 类全表落码。
- **武器部件无 x 镜像对**：内存 8B 部件 +3/+5 ctor 清零且无回填写点 → 朝右 x=0，水平镜像全由 flipX 选择子（盒范围不变、列序反排 + 格内镜像，sub_48FB00 L70455-70505）——与角色本体（加载器取负回填、绕锚点换盒）是**两套 blit 定位式**。
- **手y 恒用 +13（+14 从不被消费）**：被持武器屏幕偏移 = (朝右 −手x, 手y 恒定)，投影 `镜头y+(y+z)/100`。
- **接击六重门与命中矩形**：LABEL_203 = sub_494209(+168) → +181 位图 → +222 窗 + +172 + 非爆 + 方向门（有符号 vx：只接朝自己飞来的）+ sub_464550 帧矩形 AABB + 深度门 `|Δy|/100 ≤ +195`（投出 5/爆炸 16）；复刻旧 `|dx|≤1000` 猜测矩形废弃。
- **投掷初速**：default 支（{0,1,4,5,6,7,11,12}）**无重力**——地面水平直线 vz=0/az=0、空中向下斜线 vz=+|vx|/2（复刻旧写 −vx/2 向上，勘正）、180 特例上抛 az=−vz/30、瞄准支 vz=sin(仰角)×|v|（复刻球定向投此前漏 vz）。142 tick1 伤害补注（+237 冲刺加成敏捷/250；+473 冷却为死代码）。

### 改动
- `WeaponEnt.hx`：spawnSky→spawnInitial（躺地）；`lastState` 迁移清相位；`spin` 字段；updateTypeFrame 全表（type9/10 走 +22）；land 清 +172；throwFrom 速度段重写（default 无重力/空中向下斜线/180 上抛/瞄准仰角 vz）。
- `FighterSprite.syncHeldWeapon`：y=handY 恒定（去朝向翻转）；`WeaponSprite.setFrame`：baseX=朝右取 0（去 −pw*8 换盒），保留列序反排+格内镜像。
- `Battle.hx`：weaponHits 重写为六重门矩形模型（weaponHitBox=WeaponCG 帧攻击矩形×朝向镜像、深度门 +195、方向门接击、+177 前置门）；pickupWeapon 清 +222；initWeapons 用 spawnInitial；绘制帧 +20+variant。
- `WeaponFlowTest.hx` 新增（挂 AutoTest）：开局躺地/重生天降、类型帧式抽样（type0/1/4/9/12 相位序列）、拾取→143→throwFrom 链、type3 落地转滚动帧 27..30。

### 已知留待
142 的 +237 冲刺加成未接（复刻无冲刺旗跟踪）；type12 按 +8 掷出变体支（173/184/185/0xBA/0xC1/0xC5/0xC6）近似取默认帧；被击飞滑行 state7（73/88/103 定帧）未建模——复刻偏转保持 FLY；武器矩形朝向 1 槽以使用侧镜像近似加载器预镜像；battle=1 调试页 `Stage/Stage01_Obj.txt` 404（覆盖物文本缺失，历来如此）。

### 验证
WEAPONFLOW 4/4 PASS；STATEPHYS 12 组 + StoryFlow 8 + AUTOTEST 总 PASS；构建零警告；浏览器四场景小裁切实拍（躺地帧 0 贴地、朝左/朝右持械镜像且 y 稳定、投出帧 14 翻滚刀身在手前方可见，pngstat diff 直=3.3%→镜像差 29% 证伪翻转缺失后修正 staging）。

## 2026-09 第十三轮（三十八）：躺地武器帧 / 朝右持械镜像回归 / 出生纵深三行制

### 用户报障
① 出生位置 y 轴间距太近；② 地面武器显示半截棍子、拿起却是箱子；③ 朝右持械图像明显不对；④ 攻击时看不到武器图像。

### 逆向与勘正（写回 logic.md §4 武器块 + §初值与出生联动 / resref.md WeaponCG 行）
- **躺地武器帧勘正（上轮结论有误）**：sub_4967E4 L73436 `if(+12)` 为假并非「跳过整块帧冻结」，而是走 **else 支 L74460-74494：每 tick 重写 +20 = dword_4B719C[11×+72] = 持械姿势表姿势类 7 列**（type0..13 = [8,21,22,23,36,53,59,67,72,84,99,123,157,183]，与 HELD_POSES 逐值吻合）；+22 不清（type9/10 落地残量到再拾 L74523 清 0）。「开局全画帧 0」系漏看 else 支——帧 0 恰是木刀被持图（半截棍观感的来源）。
- **武器部件 +3/+5 镜像对勘正（上轮结论有误）**：磁盘 6B 只落 +0/+1/+2/+4/+6/+7，**+3/+5 由装载期 sub_47C5F0 对全 186 帧统一写入 `+3=−(+2)−8×图案宽格`、`+5=−(+4)−8×高格`（L61606-61608）**；绘制 sub_490D23 L71193 按朝向 +164 选 +2(左)/+3(右) → **朝右 = 绕锚点镜像盒，与角色本体 sub_478C4C 同一定位式**。上轮「+3 恒 0、朝右 x=0」系漏查 sub_47C5F0——该错误改动正是本轮「朝右持械明显不对/攻击时武器不可见（塌缩细条被身体遮住）」的回归根源。
- **出生纵深三行制**（sub_452E9A L43776-43882 + sub_486189 L66040-66043）：row0=4×H=0.5×场深（2 人支同行）、row1=9×(8H/10)≈0.87 深、row2=3×(8H/10)≈0.3 深；复刻旧实现把 row1/2 挤成相邻两行（8px）且 1v1 落在最前搜索行，为「y 轴靠太近」主因。`StartLine,r0,r1,r2` 舞台覆盖（仅 Stage07）与 `StartPos`（仅 Stage05/06）已记录、解析留待（复刻 Obj txt 加载链本身有 404 问题）。5-6 人朝向分割勘正为 i≤2（复刻旧 slot<4）。
- 攻击可见性复核：AID142 帧梯 129→132 姿势类 8/9/10/11、重型 135→142 姿势类 2/2/3/4 全非 0（CharGraphic00.dat v2 扩展逐帧核实）；姿势类 11 索引越行读到下一类型槽 0（type13 读表外 0）——heldFrame 边界处理本就吻合。

### 改动
- `WeaponSprite.hx`：baseX 回退为绕锚点镜像盒 `flipH ? -offsetX - pw*8 : offsetX`（补 sub_47C5F0 注）。
- `WeaponEnt.hx`：spawnInitial 帧 = HELD_POSES[11t+7]、dir=0（+164 出生不写=清零内存 0）；update() LIE case 每 tick 重写躺地帧；updateTypeFrame/类注释勘误。
- `Battle.hx`：placeFighterRow 重写为三行制（目标行 ±d 就近退让安全网）+ rowYPx 公式；pickupWeapon 清 +22。
- `BattleScene.hx`：storySpawnPos 5-6 人朝向 i≤2。
- `WeaponFlowTest.hx`：躺地帧断言换姿势类 7 列（重生转移 tick 帧保持旧类型躺地值——转移内重摇类型）。

### 已知留待
StartLine/StartPos 舞台覆盖未接（Obj txt 404 链修好后再说）；142 的 +237 冲刺加成、type12 掷出变体支、state7 滑行定帧（承上轮）。

### 验证
构建零警告；WEAPONFLOW 4/4 + STATEPHYS 12 组 + StoryFlow 8 + AUTOTEST 总 PASS；general-purpose 浏览器闭环实测四项全 PASS：朝右/朝左持械锚点 ±handX 精确镜像、像素 bbox 镜像偏差 ≤1px、y 恒定；AID142 轻型（t1..14）与重型（t1..26）weaponSpr 全程可见、AID143 t9 释放 tick 正确转世界实体隐藏；9 种躺地类型帧全中 HELD_POSES[11t+7]、地面为整件武器图形；纵深三行 wy=52/84/28（深 96）逐项吻合。证据 `_screenshots/wpn2_*.png` 7 张。

## 2026-09 第十四轮（三十九）：防御 KO 冻结 / 掉武器规则 / 火球弹翻面 / 三连拳方向

### 用户报障
①人物保持防御状态被击败时直接冻结卡死；②要求对照 C 研究持械被击倒、被抓投时武器会发生什么；③部分投技（如国夫的火球投=93 ひのたまスパイク）落地弹起时仰天躺 44、落地后却变趴卧 45；④阿力的投技（101 さんれんぱんち）最后一击把人打飞的方向是反的。

### 逆向与勘正（详见 logic.md 本轮新增/勘误 7 处）
- **冻结根因**：防御退出块（sub_402C05 10790-10800）无死亡门，而复刻 `tick()` 在死体 return 之后才轮到 GUARD 出口 → 站立死亡尸永久钉在 77。且防御有 chip（damage/4 最少 1 直写 +214），防御中被打死合法可达。终局判定 sub_41BE56=AID∈{78,79,80}：尸体会被 AI 继续打倒送入 44→78/79（39333/446A62 只是追打倒地者搜索，常规索敌/命中扫描无 hp 门）——复刻 CpuBrain 全线 `dead`(hp==0) 过滤比 C 严，CPU 无视尸体导致永卡。
- **掉武器**：C 斗士侧 sub_41F6DE 只清 +480，武器侧 sub_494979 写 state3 + 持有者坐标快照 +172=1、**不写速度**（拾取时已清零 → 原地直落）。7 调用点：非霸体受击且新态≠14、撞阻挡格 34 入场、**被抓瞬间**（sub_41B990 受害写点末行）、电网、回合初始化等。持械禁发抓投（T5 门 `!+480`）、持械禁防御（0x89 ぶきガード 例外）。破防/死亡链不掉。
- **火球弹翻面**：169 反弹首触写 `+424=(+372<0)`（L17391）——弹起后翻面与飞行方向**相反**；二触 44/45 判定读方向未变的 +372 → 落 44 仰卧。复刻旧码取同号 → 误落 45。
- **三连拳方向**：受害 115 tick1 `+424=(攻朝向==0)` 面向攻方（L32631），tick41 `+340=70×((+424==0)−(+424))` 背向自身朝向=远离攻方。复刻旧码 tick1 写成与攻方同向 → 第三拳漂移冲向攻方。

### 改动
- `Fighter.tick()`：死体 GUARD 专用早退分支（人类按实键、CPU 视作松键、velX==0、ABG>18 驻留）→ 退出 77 回 IDLE；`ko()` 的 `battle.notifyKo` 判空。
- `CpuBrain`：六处目标有效性 `dead`→`gone()`（+177 语义，站立尸可被索敌打倒）。
- `Fighter.onEnterState`：进 52/53/54/55/56/59/60 持械受害态即 `battle.dropWeapon`（覆盖 grab()/holdTransition()/134 抓投全部抓捕路径）；`enterWallBounce` 前置掉武器。
- `Battle.dropWeapon`：`vx=-facing*120` 后抛改为 **vx=0** 原地直落（sub_494979 不写速度）。
- `Fighter` VICTIM_TRIPLE tick1 facing 取攻方反号；BODY_PROJECTILE 弹起 facing 改 `velX<0?1:-1`。
- `StatePhysicsTest` +3 组：防御尸退出 77（30 tick 过 ABG 驻留）、169 弹起翻面+二触落 44、115 tick1 面向攻方。

### 已知留待
电网伤害线复刻未实现（其掉武器随之缺）；掉武器 +152=30→type2/3 滚动变体未建模（原地直落视觉无差）；0x47→108/122→169 链（原版无人持有）未实现；被抓住的站立尸可再被投（C 同款 AID 门，行为未专门验证）。

### 验证
构建零警告；STATEPHYS 15 组（新增 3）+ WEAPONFLOW 4/4 + StoryFlow 8 + AUTOTEST 战斗闭环全 PASS。general-purpose 浏览器实机四项全 PASS（errs 均空）：①KO 尸体 t135 进 77→t154（驻留 19 tick>18）退出为站立尸→被击 36/42→45→79→844 t 消滅 80 全链无冻结，人类按住 C 钉 77、松键次 tick 退出；②169 火球 tick1 v=700/700 g0 → 首触 vz=-400 翻面 1→-1（弹后 vx=175=/4）→ 二触 actionId==44；③115 tick1 facing=-1 面向攻方、tick41 vx=+70 远离攻方 + vz-650 g25 → tick45 受身 29；④持械受害反应 36 后同帧 holdWeapon=false、武器 ROLL 原地（vx=0）settle LIE；grab() 进 59 同帧掉械；持械 grab() 走 142 拳树不配对。证据 `_screenshots/wpn3_v2_bounce.png`。

## 2026-09 第十五轮（四十）：hp0 站立边缘态 / 攻击键拾取 + Effect01 文字条 / 空投武器可拾 / 持械冲刺跳跃全景

### 用户报障
①角色受击喘气（弯腰反应）HP 归 0 时无敌，喘气结束后恢复站立仍无敌 → 战斗冻结卡死；②第一队角色无法抱住喘气的第二队角色；③掉落物应按 A 拾取并出现蹲下动画，不同掉落物出现不同效果、显示文字在 Effect01.bmp；④武器有时从天上掉落但无法拾取，且玩家持械时冲刺/跳跃相关状态没做。

### 逆向与勘正（详见 logic.md 本轮新增/勘误 5 处）
- **hp0 冻结根因**：C 的 hp 归零**不置任何旗标**（sub_41261C 只钳 0，16536-16554）——hp0 站立是「边缘活跃态」：可被命中、可被抓、可被索敌、输入照常，死亡只由 44..47+hp0 的前置路由（13069-13076，按 hp 不按旗标）送入 78/79/80。复刻旧码 `ko()` 在 hp0 瞬间置 `dead=true`，而 detectAttacks/weaponHits/damageFloor/所有索敌（grab/bend/lift/climb）全部 `t.dead` 过滤 → hp0 即无敌+不可抓 → CPU 也打不到 → 永不终局。与上轮「CPU gone() 索敌」修复拼上后全链打通。
- **拾取门真值**（10814-10821 再勘）：+396 = 地面常态攻击输入使能（case3 每 tick 置/其余态清），非攻击键寄存器；人类键条件是**按压窗**（按下后 1..4 tick，v59/v55/v48 计数窗），CPU 取虚拟键电平；键臂 = ((A|B) && AID≠10) || (C && AID==10)；道具须地面（!+392）、武器 AID7 上升段 tick>5、躺地武器须斗士落地（sub_425D30）；道具先于武器；道具 SA=27 同 tick 结算；躺地武器 WeaponGet→SA28，飞行武器 Tsukami 接住不写态。旧复刻「踩上自动捡」+「仅 WALK+按住捡武器」两处皆不符。
- **Effect01 文字条**：旧记「拾取闪光=道具号」「L52351 拾取气泡=15」两处误——L21200 type 是映射消息号 v11（1→2…22→15/16、21 复活无条），L52351 是特技 0x82 队友增幅 "ALL Up!!"。文字格 15..27 各 32×8 竖排（Up!!/Down!!/PUNCH/KICK/THROW/DEF/AGL/HP/MUTEKI/WEAPON/ALL/ATTACK/JUMP），逐像素破译完成；拾取条偏移 (0,-24) 属主跟随、60tick、每 3tick 上浮 1px。
- **+237 冲刺旗**：置 1 仅双击起跑那 1 tick（L11458）；清 0 仅急停/待机/挑发/全量重置——**出招/跳跃/走路均不清**。142/170/174/175/177 的冲刺伤害加成与 171..198 投掷变体门全靠它。旧复刻未跟踪（known 留待）。
- **武器支优先级**：拳树武器支（L11235）凌驾奔跑/空中/背负/骑乘——持械奔跑拳/空中拳全走 142 系（126/128/130 不可达）；踢树 default 武器门（L11639）无 AID 判定——持械奔跑/空中踢全走 143 或 +237 特技变体（125/127/129 不可达）。旧复刻先查 RUN/air 再查 holdWeapon → 持械出空手招。
- **sub_4771C5 分类器**：mode0={3,8,9,10,13} 重型 / mode1={0,6} 棒 / mode2={1,2,7,11} / mode3=轻武器集——174/175 门=棒（复刻原判「棒」正确，Explore 初读「重型」经 C 行核对推翻）；但旧码 skill2→145 缺 type1 门、134 缺 !+392 门。
- **持械帧全景**（勘误：L57813-57821 是手部锚点 getter 非 4B7180 姿势表，sub_4097FE 无该表读点）：case4/5 强制 重135/球215/轻0；case10 奔跑 重 3×(tick/5%2)+135、球 tick/5%3+218、轻型=空手；case11 急停重/轻=0 球 215；case27/28 持球 222；case50/51 下落阈 6（旧码只覆盖 TAKEOFF/DASH/RUN-air 且阈恒 8）。轻型武器奔跑/跳跃**本来就沿用空手帧**——用户感知的「没做」是重型/球两类。
- **koDone 幂等**：hp0 可反复受击 → C 的 KO 记账（sub_467E7D）只在 80 tick1 跑一次；旧码 ko() 每次都 notifyKo（生存模式重复计杀/排队），坠坑路径更是逐 tick 重发。

### 改动
- `Fighter`：`ko()` 不再置 dead（改 koDone 一次性记账门）；`tickState` 死亡前置路由改 `hp<=0` 门并在进 78/79 时置 dead；防御退出块门改 `(dead || hp<=0)`；tick/扫场 dead 注释更新为 +177 语义；`revive` 重置 koDone/dashFlag。
- `Battle`：10 处扫描/索敌门 `t.dead`→`t.gone()`（throwWeapon 跟踪、weaponHits、damageFloor 循环、detectAttacks 攻/守、resolveHolds、findGrabTarget/findBendTarget/findLiftTarget/findClimbTarget）；`applyDamageFloor` 门改 gone()；坠坑/ko 路径 koDone 门。
- `Fighter.tryPickup()`（新）：按压窗拾取门（人类 pressedA/B/C 边沿、CPU 电平），挂 attackFromButtons（防御后、拳踢树前）/RUN 地面支/airControl 三处；删旧「踩上自动捡道具」与「WALK+按住捡武器」两块；`findWeaponNear` 加 allowLie 参数（空中不搜躺地）。
- `tickState` PICKUP_ITEM(27)/PICKUP_WEAPON(28) 共块：帧 F6（持球 222 由 resolveFrame）、tick≥12 → `dashFlag?10:3`；LIFT_BODY(64) 出口同步接 +237。
- `Effect01 文字条`：Battle.fx 数组 + consumeItem 全 22 类消息映射（含 HP±、19 按选中、22 良/毒）+ updateFx(60tick)；BattleScene 渲染（28 格源矩形表 + PICKUP_FX_ROWS 组合表 + 属主跟随上浮 + 每帧重挂顶层=C 绘序）。
- `+237`：Fighter.dashFlag 字段；startRun 置位、急停/IDLE/WINK/LOOK 每 tick 清、revive 重置；armedKick 门改 dashFlag（替 input.dashed 近似）；weaponStrikePower 补冲刺加成（敏捷/250，142/170/174/175 共用）。
- `punchAttack/kickAttack` 武器支提升到函数首（凌驾 RUN/air/holdPartner）；armedPunch 补 skill2+type1 门与 134 的 !airborne 门（转 public 供测试）。
- `resolveFrame` 持械覆盖补全：case4/5 强制帧、case10 重型/球奔跑帧、case50/51 重型（阈 6）、case27/28 持球 222、case11 急停帧。
- `StatePhysicsTest` +2 组：hp0+44→78 死亡前置路由、持械奔跑拳/踢→142/143；原 guardCorpse 组断言改 hp0&&!dead。

### 已知留待
特效池其余 type（1 命中闪光/17 爆气/18 小火花/19 大爆发/20 碎片）未渲染（调用点 91/92/96/119/超必杀/碎片落点均未接）；type20 丢帧闪烁未做；人类按压窗按「按下沿」近似（C 为 1..4 tick 计数窗，冻结期按键缓冲差异）；C 键奔跑拾取与防御分支优先级（C 链防御 11006 先于拾取 11017，复刻 attackFromButtons 内 guard 先行已一致，但 RUN 态 C 键防御行为未核）；byte_4B0668 表第 3 字节语义（2 条/3 条切换）未逐型核。

### 验证
构建零警告；STATEPHYS 18 组（新增 deathRoute/weaponRun）+ WEAPONFLOW 4/4 + StoryFlow 8 + AUTOTEST 全 PASS。general-purpose 浏览器实机（pauseLogic 冻结逐 tick 驱动，JS 错误 0）四项 PASS：①hp0 站立 dead 保持 false、连续补刀 12 拳全中（comboMeter 递增跨阈值 14/15/37）→ 倒地链 78(dead/gone)→80 消滅→finished，600 tick 无冻结；findGrabTarget 对 hp0 站立尸返回目标；②按 A 拾道具 tick1：items 1→0、actionId==27 蹲下、punch+15、fx[0].type==6（PUNCH Up!!）60tick 消失，截图 diff bbox 命中头顶文字条区 `_screenshots/pickup_fx.png`+对照 `pickup_ctrl.png`；③躺地武器按 A tick1 holdWeapon+aid28+w.state==1；空投 RESPAWN→FLY(tick39 落地 LIE)→按 A 拾起（「空投无法拾取」修复确认）；④持重型奔跑 frameId 135/138 交替（3×(tick/5%2)+135）、dashFlag 起跑置位回待机清零、跳跃空中 6→139（阈 8）、轻型奔跑帧 7..12 无覆盖、落地走帧 136（135 基址+1）；空手奔跑拳 126 作对照（修复前行为）；持械奔跑拳→142 由 STATEPHYS weaponRun 组覆盖（浏览器项因标签重置 SKIP）。证据另 `wpn_dash.png`。

## 2026-09 第十六轮（四十一）：抱持钉位/体投双撞飞/跳攻单伤/武器物理落地/快速对战组队

### 用户报障
①抱住喘气（弯腰 15）者时被抱者位置有几率错乱；②抱人按 B 后被投者冲刺应在撞到别人时自己也被撞飞，现在一直冲到计时；③跳跃攻击对倒下者双伤；④武器攻击判定不对 + 投掷物理不对 + 命中落下物理不对 + 不应落地后消失；⑤第二个游戏模式（快速对战）默认组队照抄故事模式不正确。另：用户已在 1234 端口自起 http 服务器（仓库根），验证不再自开。

### 逆向与勘正（logic.md 本轮新增/勘误 8 处）
- **抱持定位**：52/53 每 tick 重写约束 (1,-16,1,0,0,0)，消费=速度=目标位−当前位同 tick 积分钉死（攻方前 16px、wy 同步、z 自由）；抓瞬 +340=±1600 是死写（54 支符号与稳态相反）；55 朝向每 tick 同步（15712）、54 永不改；物理两趟（40888-40905）。
- **62/63 勘误**：非「触电」＝持人者摇耍；被持者经 sub_426050 推入 **135/89**（真正的冲刺体）；135 命中支 L12419-12426＝自扣 rand%10+1 + 待执行 34 反向撞飞（一生只撞一人）；89 无 tick1 块→不撞人。
- **命中冷却**：通用 tick1 块不 memset（L305 勘误）；255 槽**残留跨动作**、非攻击态不清槽——跳攻对倒地单伤的真正保证；128 出口→50 落地帧无攻击框（双保险）。
- **武器**：近战矩形=斗士帧表（+212 只切图库），斗士框全零才回退 WeaponCG 帧框（sub_426910/491709）；触地逐类型表（0/1/4/5/6/11 弹两次转滚、7 触地即滚、2/3/13 弹两次留 state2 贴地滚、8/9 弹一次贴地滑、10 即滑、12 矢量反射/恒等近似）；命中反弹 sub_494754（净 vx=−vx/4、vy=/4、vz=/2→滚动）；躺地**无寿命**，出场停场 −32000、全槽丢失才整批重生。

### 改动
- `Fighter`：syncHeld 54/55 走固定抱持分支（掠过+清遗留 conMask）+ 55 朝向每 tick 同步；54/55 出口清自身约束；reactTo 转 public。
- `Battle`：claimHit 改 C 模型（until 真冷却 + armed 仅 memset 重发，去掉「换 serial 即解封」）；isMemsetTick 扩为全部近战/受击撞人 case tick1 + 连打周期；armMemsetClaims 抽出；applyHit 增 135 命中支（自扣+反向 34）；weaponHits 命中反弹接 sub_494754；resolveHolds 抓取清目标约束。
- `WeaponEnt`：bounces 计数；land() 按逐类型表重写；FLY/ROLL 撞骤升地形反弹、贴地滚（roll=1 无摩擦）、滚入坑躺底、出场 park()（−32000 躺地）；LIE 每 tick 清速度；throwFrom 清 roll/bounces。
- `Fighter.attackBox`：武器矩形回退（斗士帧框全零且持械 → WeaponCG[姿势表帧] 框）。
- `MenuState` 快速对战路径：setBattleTeams([玩家数,CPU数], 人类全 0)＝C L41661-41674+L38957-38962（チームせってい 配置仍被向导路径保留）。
- 调试钩子：`?dbg=1` → window.kdbg={scene,battle}（BattleScene）+ window.kdgame（BattleState）。
- 测试：STATEPHYS claimHit 断言改 C 模型（非攻击换态不解封/攻击 tick1 解封）；WEAPONFLOW type3 落地断言改 state2 贴地滚 (+76=1)。

### 验证
构建零警告；STATEPHYS 18 + StoryFlow 8 + WEAPONFLOW 4/4 + AUTOTEST 全 PASS。general-purpose 实机（?dbg=1 逐 tick 驱动，JS 错误 0）5 项 PASS：①54 定位 dx=1600/dy=dz=0 且注入遗留 conMask=7 被清；55 朝向逐 tick 同步；②62→135 冲刺撞 f3：f2 自扣 10hp+135→34 反向（velX −180→+200）、f3 hp−1 进 34；③跳攻（下砸技对 42 倒地翻滚体）恰一次 −2、后 160 tick 框持续相交无第二跳（44/45 本身 hurtBox 全零不可命中——可命中倒地=42/43）；④近战回退框命中 −8、空中投 type0 弹两次→滚停→LIE 稳定 320tick+findWeaponNear 可拾、type8 命中反弹 vx=−300/4 精确、9 武器全停场→1 tick 全入 RESPAWN；⑤setBattleTeams([1,3],[0])→[0,1,1,1]、([2,2],[0,0])→[0,0,1,1]。重武器「143 不结算」经复核为 eval 驱动伪象（attack() 被攻击态早退，setStateHard(143) 全链正常：tick8 释放→tick9 命中−7→反弹→LIE）。

### 已知留待
135 摇耍期间被持者是否被残留约束钉在持人者跟前未逐行核（复刻现为立即脱离自由冲刺）；武器坡滑速度注入 `+120±3*(slope±1)`（sub_495368 L73342-73353，v47=格坡度码）未实现——**勘正**：旧记「武器贴地段传送带推力」实为坡滑；C 武器全程不读格 vx/vy，躺地/滑行均无传送带·水流位置推（场景6流水不带武器，2026-09 移除复刻误加的 pushVx/pushVy）；AI 对 hp0 站立尸/135 冲刺体的应对未专项验证；快速对战/生存道具与同队伤害强制关（C L41669-41716）仅合体技已接（mode 4/2 门），道具/友伤入口强制关未接。

## 2026-09 第十七轮（四十二）：故事战抓投按压窗/胜利姿势81/Anteroom 双人+名次/搬运挣脱对73·74/武器手高+影子+轮胎停/文字条置顶

### 用户报障
①故事模式战斗无法抱住喘气的第二组敌人（HUD 右上两个人）；②故事模式胜利结算 Anteroom 人物动画有问题、且显示的是第二组敌人的一个人而非队友；③战斗胜利时胜者没有重击大叫动作、且仍可移动；④抬起敌人移动/奔跑/跳跃动画不对、不应可进格挡、且抬到敌人起身时间时应有击倒抬起者的演出（请参考 C）；⑤扔出的武器高度不对、应有投影、轮胎扔出后一直滚；⑥拾取物品的 efx 文字应显示在拾取地点且不被角色遮挡。

### 逆向与勘正（logic.md 本轮新增/勘误 8 处）
- **KO 判定定位**（旧记「未定位」作废）：sub_448929 帧尾内联 L40812-40863（存活队数统计 + 全灭→sub_44B5EF(-1) 平局；胜者路径=逐个 sub_41BEBA 强制姿势，任一失败本帧不结束重试）→ 全员入姿势才 sub_44B5EF 转 12。
- **AID 81 胜利姿势**：sub_41BEBA L20163-20173 唯一写点（+392/+396 门）；提交器无 case → default 全使能清零＝输入锁；帧梯 case 0x51 L15873-16240 按体格/流派（全梯落 docs §6.6）；音效 tick4 Tsukitobasi(体格1)/tick8(TY4 tick12) Hit02；结算中仅胜者槽更新 + L41312 每帧重钉。
- **v50/跳门/防御内抓**：v50 判别式含 `!+288`（搬运禁防御）；跳门 10955 无 +288＝搬运可跳（旧记「跳门 10841 要求 !+288」系把 0x19 冲刺抓投门误当跳门）；77 态 +408=(tick<4) → 防御前 4 tick 可抓；键计数窗 v59=0<+230<5（1..4 tick 按压窗）——组合键两侧可先后 1..4 tick。
- **被举者起身挣脱对 73/74**：44/45 +470 消费无 +292 前置（被举中照常起身）；48 tick1 异队→73/74（73: F6→F259→F258+约束吸附 z−20，≥20→50+g30；74: F14→F13，≥20→40 强制下坠＝踉跄承接非击倒）；同队→sub_4211F5 紧张度+粘头继续；LABEL_98 双向解绑；sub_446814 行号修正 39307-39358 + 奔跑防键第三入口；搬运走路帧 46/45/47/45 循环（旧记「恒 F45」勘误）。
- **武器**：出手位=手部锚点（sub_4967E4 case1）+ 公共 z−400（L71569），type2 前置 ±150；影子块 sub_490D23 L71100-71117（模式 1/2+bit3，+12!=1 门）；出场判别式 L73131-73141→(−32000,−24000)+计丢链；**贴地摩擦表**（纠正「8/9 无摩擦直到出场」）：type2/3/13 相位>160 后 ×95%→+76=2/3/4 摆动/跳起→躺地；type8/9 ×95%、type10 ×90%、**type12 球 ×98%**；轮胎=type3（原版最终会停）。**摩擦门 v57==0 以 terrainType==0 近似（未逐字节核）**。
- **特效文字条**：池 32×36B battle+9608；绘制 sub_441DB3 仅两调用点（L41048-41049/L45368-45369），恒在角色 pass 与弹字之后；首帧 y−25 每 3tick −1；多片居中 −24/−36；Effect01 格 15..27 查 byte_4B0668。
- **故事战全员同屏**：sub_45C064 全队填入、无「未上场等待」机制；A+C 索敌全 8 槽无截断按槽序首匹配；HUD 布局四列底部（xLeft=79*(i%4)+8, y=28*(i/4)+182），故事 6 人局槽 2/3=上排右半。
- **Anteroom**：只画玩家侧两条 76B 记录（槽0+槽1同伴，L48228-48240）；+13100 分派=（名次<3 且同场队>2）或名次==1→1..3，名次≥3→100..103，持武器→4；case2 主组 flip=(j==0)＋第二组 x=168-17j/帧+608/y 摆动后画。
- **持武链补齐（2026-09）**：WIN末帧捕获故事前两槽类型与威力低字节，空手清零；正常故事下一场和录像快照消费实际装备，回放不覆写故事装备。预持计入开局总数，`effectiveWeaponCount`保留至少初始预持槽数，录像仍存原配置数。准备室优先姿态4，`FighterSprite.setPreviewFrame`在CG手锚点合成武器，同帧换武器/清空均即时同步；CG层序改为头→武器→身体部件。动画周期13帧12tick、14帧8tick已对齐；准备室动作与case2摆动已统一使用Game.uiFrame，普通往返保留姿态和动画相位。
- **持武回归**：`node tools/story_weapons_test.mjs`10/10通过，覆盖四字节存档往返、周期保留/新开清空、原威力继承、预持计数、WIN末捕获及胜拔/回放、UI手锚点与清除残影；胜拔全流程17/17通过，两张准备室武器截图通过并清理。配置与存档在测试后精确恢复。
- **准备室时相与提示（2026-09）**：`Game.uiFrame`按无符号32位回绕，由Main的60Hz输出门在Game.tick前推进，过场/暂停/降速不重置；准备室全部动作、摆动、↓提示箭头共用。`StoryData.anteroomPose`缓存普通状态/排名/保存返回的姿态，仅新结果、成功读档、新开和新周目恢复失效；提示仅首次初始化生成，不在普通往返重播。箭头位于(156,232)，5tick亮/5tick灭，菜单光标保持常亮。
- **全局UI计时回归**：`node tools/anteroom_clock_test.mjs`8/8通过，覆盖输出门/补逻辑区别、32位回绕、暂停与降速、过场连续、缓存失效/保留、提示及五种设置页滚动箭头；Config主设置亮相为全局/5%2==1，武器概率/故事/其他/胜拔为==0。故事流程17/17、持武10/10回归通过，箭头截图通过并清理，配置和存档精确恢复。

### 改动
- `PlayerInput`：aTicks/bTicks/cTicks 键计数窗 → `recentA/recentB/recentC`（按住 1..4 tick 视为新按；第 5 tick 起饱和失效）。
- `Fighter`：抓投两支与 tryPickup 改用按压窗（recent*||pressed*，CPU 虚拟键分支保留）；GUARD 态内补抓投检查（animTick<4 门）；搬运禁防御（guard 门 + holdPartner==null）；tryJump 粘头脱离；44/45 起身去掉 carriedBy 门；GETUP tick1 异队→73/74 挣脱对（glueTo 吸附字段）；新增 THROWN_B(73) 真实 tickState（F6→F259→F258、tick12 Hit02、≥20→50 下落）与 CARRY_RELEASE(74)（F14→F13、≥20→40）；resolveFrame 搬运覆盖改走路 46/45/47/45 循环 + DASH(8) 补 52/53；VICTORY(81) 帧梯（bossType 1=体格1 / 2+type4=TY4(DD) / 2=体格2 梯近似 / 其余按流派）+ victorySO（SO1 图库开关联动 resolveFrame）。
- `Battle`：checkFinish 改 victoryPending（全员入 81 才 finished；600 tick 兜底）；pinVictory()（+396 等价=地面待机/走系才钉）；败者死亡链照常走完（旧「只停交互」设计保留——冻结会掐断 78/79→80 掉落链）。
- `WeaponEnt`：throwFrom 出手位=手部锚点（FighterSprite.frame() 读帧记录 +11/+13）+ z−400 + type2 前置；FLY 贴地滚/滑按类型摩擦与停转链（160 相位延迟、摆动 roll=2 帧 31..34、跳起 roll=3/4 落地全停、8/9/10/12 即时摩擦+50 阈）；updateTypeFrame type3 摆动帧。
- `WeaponSprite`：+shadowGfx/setShadow（Shadow.bmp 垫底子节点）。
- `BattleScene`：武器绘制块加影子（shadowVisibleAt+落点地面投影）；fxRoot 置顶挪到角色/弹字重排之后（拾取文字恒盖角色）。
- `AnteroomState`：actState 按名次/队数规则（playerRoundRank）；case2 补第二组双精灵（cloneBody 同 bmp、x=168/151、y±2 摆动、帧+4、flip 按 C）；主组 flip 修正 (j==0)；删 isFinalLike 启发式。
- `MatchupState`：p2Char = profiles[1].baseCharId（同伴）而非 bl[1] 敌队第一人（准备室显示敌人的根因）。
- `DeathDownProbe`：拾取场景补 pressedA 边沿注入（按压窗语义）+ 场景 14 加第三敌队成员（f28 死亡不再触发终局胜利钉位）；「行走按住 A 拾取」6 项 pre-existing FAIL 修复（HEAD 上即失败，系拾取门改按压窗后未同步测试）。

### 验证
构建零警告；DOWNPROBE 44 项全 PASS（含修复的 6 项拾取链）+ STATEPHYS 18 + StoryFlow 8 + WEAPONFLOW 4/4 + AUTOTEST 全 PASS。实机闭环验证见 agent-13 报告（另记录）。

### 已知留待
Anteroom case4（持械姿态 +11808/+11809）未接（复刻无故事武器跨场模型）；81 帧梯 TY2/TY4 中段为反编译嵌套近似（BT3 与 BT4 复刻 bossType 合并为 2，体格3 梯并入体格2 近似）；武器摩擦门 v57（格属性字节）以 terrainType==0 近似、v47 横向地形力未接；state3（0/1/4-7/11 滚动）85% 摩擦沿用旧实现（C 类型帧块未见对应表）；战斗胜利后 81 期拾取/攻击不可能＝原版一致；被举者挣脱的同队紧张度计量（sub_4211F5 效果池）未复刻；人类按压窗仍按「sample 期计数」实现，冻结期按键缓冲差异同旧注。

### 实机验证补记（同日）
- **J→L（先拳后防）不转抓＝原版一致，非缺陷**：C 分派器拳踢 case 的 +408=0（L12805-12981 各攻击 case 清抓投使能），抓门需 +408 → 先按 J 提交拳态后 C 不再转抓；按压窗只保证「防先拳后」与同拍两条路径（实机 L→J 2 tick 差 PASS、X 键 PASS）。
- **74 出口平地卡 40 已修**：CARRY_RELEASE 出口补 `airborne=true`（C 落地分派触发=下落触地，地面 40 的 velZ=800 无落地事件即永卡）。
- `?battle=1` 调试路径 WIN 文案恒 "CPU TEAM WIN!!"（battleTeams 未装配）→ showWinText 空编队按玩家侧胜处理。
- 胜利姿势实机：TY0 帧 4×4→5×4→6×12→4×5→69 定格、victorySO 仅非 69 段、输入锁 20 tick 无位移、SE 增量恰在 tick8→9 之间；搬运走/跑帧 46/45/47/45、46/48 实测；轮胎 vx=×95% 精确、摆动 31..34、ph213→LIE 停；文字条 fxRoot 位于 charRoot 子节点序最末（角色之上）；Anteroom 实 UI 链 sp2=同伴(faceId 5==战斗队友)、胜 rank1→1..3/败 rank4→100..103 四例、case2 四精灵 x=152/167/168/151±y 摆动。截图 win_81/pickup_fx_top/anteroom_fix.png。

## 2026-09 第十八轮（四十三）：武器滚动减速分型+停转收敛 / 攻击命中武器打飞 / 球定向投弹道

### 用户报障
①手持的小投掷物（躲避球）投出高度太高；②抬起的大投掷物投掷效果不对——各投掷物滚动减速度应不同（轮胎相对最小）、地面滚动永不停止；③攻击打到大投掷物应产生攻击判定并使其获得速度。

### 逆向结论（logic.md 本轮勘正/新增 6 处）
- **摩擦门 v57 = 格坡度码非属性字节**：`v57 = sub_4868C1(地图, +96/800, +100/800)`（L73461）→ `sub_425FD0` = 运行时格 byte9 = slope。运行时格由 sub_481F98 重排（byte16=fricA 默认 50 永非 0——旧读法自相矛盾）。门开=平地格，坡格豁免任其滚下坡。
- **state2/3 完全共用** sub_495368 + 类型帧块（L73457-73459）：滚动摩擦/停转链对 state3 同样生效；type0/1/4/5/6/7/11 类型帧块无摩擦。
- **弹跳/撞击的 roll 状态机**（L73786-73796/L73856-73867）：type2/13 roll 1→2（停）随即 2→3 起跳 vz=−300/+172=1/+168=0；type3 撞击尾 1→3 → 下 tick 3→4 起跳且 vx 清零 → 触地弹链全停——「被打/撞墙后永久滚」在原版不存在。
- **定向投支 L72233-72305**：速 160 直线、vy=0、水平 atan2±0.205rad 散布、vz 瞄 **targetZ−1500** 且 **vz>0 清 0（永不下扎）**；搜不到目标才 goto LABEL_259 平射。LABEL_259 瞄准支 Δz 同基准。空中平射 vz=+|vx|/2 向下（勘 L1187 旧「−vx/2 上抛」符号）。
- **攻击命中武器（新机制落库）**：sub_448750 k==1 支（L40501-40659）：矩形 sub_466BEC=攻方攻击帧框×武器框+纵深；伤害=+240 直读；攻方仅 +461+m 位图登记无硬直；武器侧 sub_494257 → **state7**：vx=10×伤害 钳[100,2000]、+192=+190/5+伤害、挑空属性 5 → 上抛 vz=−2vx/3/vx÷5；SE type8→Hit06/9→Hit07/10·13→Down01；一击多武器（位图限次）。state7 每 tick ×90%（13 ×95%）|vx|<50 停，触坑/落地全停（L72962-72970）。
- **+14 镜像对消费范围勘正**：武器手部锚点恒用索引 0（+13），但 sub_4758F0 L59449/L59601 有变量索引调用，非全文件不可达。

### 复刻改动
- `WeaponEnt`：①throwFrom 锚点先行（出手位先于速度求值，瞄准用新 z——旧实现用被持期陈旧 z，跳投/高低差弹道错）；定向投重写（vx=±160/vy=0/vz 瞄 targetZ−1500 钳 ≤0）；②update 顶部 roll 状态机（type2/13 roll2→3、type3 roll3→4 起跳 vx 清零；球 thrown 时 roll 强制 0）；③groundRoll() 合并 state2/3 贴地链（坡度门 `cell.slope==0` 替换旧 terrainType==0 近似；type3 摆动步长 6/4/3 按 phase<184/200 分段）；FLY 撞墙/weaponHits 反弹改走 knockBounce()（sub_494754 generic+类型尾），**不再转入无摩擦的旧 state3 滑行**（滚动永不停止根因）；④新增 KNOCK=7 状态（knocked() 打飞 + knockFrame 帧 73/88/103 + 衰减/停转/触地全停）；⑤HELD 态每 tick 重算手部锚点（C case1，手中爆炸位置随之修正）；⑥type3 摆动帧 31..34 步长精确化。
- `Battle`：detectWeaponHits()（k==1 支：attackBox×weaponHitBox+纵深、weaponClaims 位图随 armMemsetClaims memset 解封、knocked(atk, attackPower, 方向按相对位置, hitType==5 挑空)）；weaponHits 反弹链改 knockBounce+调用方减半（净 −vx/4，vz=/2）；dropWeapon 改 FLY+az30+thrown=1 手高直落弹跳链（旧：ROLL 零速瞬时躺地）。
- `Fighter`：throwWType 出招时武器类型快照——出手 tick（+480 已清）帧梯不再回落默认套（球姿 225→133 的跳帧根因）。
- `WeaponFlowTest`：+testKnockChain（滚中反弹→全停 / knocked 打飞衰减→躺地 / 定向投 vz 三态断言）+testRollStop 挂真实 Stage01 地图。
- `AutoTest`：WeaponFlowTest.run 传入 mapData。

### 验证
构建零警告；WEAPONFLOW 6/6（含新 knock 链）+ STATEPHYS 18 + StoryFlow 8 + DOWNPROBE 44 + AUTOTEST 全 PASS。实机闭环验证见 agent-15 报告（另记录）。

### 已知留待
unknown_libname_22（槽有效门）语义未定——被持武器能否被打飞按「排除 HELD」保守实现；sub_407756 a4=1 共享尾是否附加 hitstop 未逐行核（按无 hitstop 实现）；定向投 ±0.205rad 散布未复刻（vy=0 后仅影响 vx ≤2%）；state7 帧 type8/9/10/13 以外类型沿用出手前帧（C 同为不写 +20）；武器坡格滚动的 v47 横向地形力仍未接。

### 实机验证补记（同日，agent-15）
- **A 攻击打飞**：CDP 注入真实拳（142，攻击框 animTick 11-14 生效）→ 3 把悬浮轮胎同拍被打飞 state7、vx=1040=10×attackPower（钳内）、×90%/tick 衰减（实测比值 0.899-0.900）、t=39 躺地；同招不二击（+461 位图）、新攻击解封再击 ✓。**躺地武器打不到＝原版一致**（躺地帧武器矩形全零、sub_466BEC 全零早退 L51864；logic.md 已勘）。
- **B 轮胎**：出手 tick9 vx=-250/vz=-300 → 弹 2 次 → roll=1 全速滚（位移恰 250/tick）→ phase 161 起 ×95%/tick → roll=2 摆动（phase 重置 160、帧 31/32）→ t=175 躺地；knockBounce 反向减半+下 tick 起跳 vx 清零 → 触地弹 2 次 → t=30 躺地不复活；真实撞墙路径 t=142 躺地 ✓ 全链收敛。
- **C 球**：定向投出手 tick10、vx=±160、平地 vz=-2 恒定平飞不俯冲；出手 z=实时手锚点−400（wz−1202/−1600，非陈旧 z）；跳位（wz=-3000）重投 vz=+23→钳 0、z 恒定 ✓；持球锚点=帧手位 15px（waist）。截图 knock_weapon/ball_throw/ball_hold*.png。
- 备注：页面 Live reload 会周期性重置战斗（长会话验证需单 eval 自含采样规避）；Stage01_Obj.txt 404 为该关本无此文件（loader 容错）。

---

## 武器地形物理校准 + 队服调色板勘误 + 开机开场 (2026-09-08 第十九轮)

### 用户报障
①服装颜色对不上：进战斗前白色、进战斗后变棕色，Anteroom 队服也对不上；②部分投掷物依旧高度过高、落地后不停滚动、无视地块高度滚动；③游戏开始应显示 Opening.bmp（白底 2003）+开幕动画、按 A 跳过到标题；④研究 KD/Graphic/TigerDemo*.bmp 的使用。

### 逆向结论（logic.md 本轮勘正/新增）
- **地形扫掠精确化（sub_495368 L73000-73145）**：仅 x 轴 8px 步进（y 恒定）；进支 = 墙哨兵(1020) ‖ (!v24‖+172)&&升>2px ‖ v24&&!+172&&升>8px（v24=当前或前扫格坡度码）；v49=(!+172‖!v24) → 拉回**阻挡格近边∓1px**（L73086，格缘对齐防卡墙格内）+反弹，飞行越坡（+172=1 且坡）直通交落点纵向判别（L73099 穿透>200/>800）；坑由离檐支接管（L73322）；出场判别含 +104≥3200（L73131）。
- **停止组弹3直接躺地**（L73252 停组支 L73257-61）：0/1/4/5/6/11 弹1→弹2(−200弧,+172 仍 1)→弹3 全清直接躺地、不经持续 state2/3 滚动；石(7) 首触 count 跳 2 → −200 弧 → 第 2 次触地即停——旧复刻「弹2 转滚 + 停组无摩擦」是永滚根因。
- **摩擦门分型**：v57（坡度码）豁免仅 type2/13、type3、type12 有；type8/9/10 只看 !+172（坡上照常减速，L73900/73940/73980）。
- **定向投净速**：vx/vy 先 cos/sin 分解、|vx|<|vy| 保号交换（L72273-94）→ |vx|=160×max 分量、vy 恒 0；az 分支无写点=继承被持复位 0（L72722，无重力直线）；发射后不读 +60。
- **投出初速全表复核**：type2 vz=−860 属实（弧顶约 123px 是原版真实弧线）、type3 ±250/−300、8/9/10/13 ±300/−180、默认组地面平射 vz=0/az=0（仅撞更高地形/出场结束）；出手 z=手锚点−400、被持锚点=100×handY（px，+13 字段）。

### 复刻改动
- `BattleScene`：**调色板索引勘误**——C 侧 +194=+193+1 是 1 基文件号（20337 拼 NNpPalette.bin），复刻 `Assets.palettes[0]=01p`；旧代码把文件号当 0 基索引用（story `s+1`、対战 `team+1`）→ 玩家队战斗中错穿 02p 棕色（选人/Anteroom 一直 palettes[0] 白色 → 「进战斗前白、进战斗后棕」）。buildStoryFighters 改 `spObject(f,sp,s)`、buildBattleFighters 去 +1（mode3 勝抜き本就 0 基、未动）。
- `Game`：开机 = 状态1 播 `DemoPlayer("Opening")`（Demo\Opening.txt：空白底钟声 + 开幕动画——**数据内无 2003 卡**，原版白卡属 EXE 外部 splash；确认键/ESC 跳过 sub_476DC7）→ gotoTitle（sub_4571BB）；调试 query（battle=/menu=/demo=/anim=/flow=）保留旧直达路径。
- `WeaponEnt`：①scanTerrainX（x 轴 8px 步进扫掠：墙/升>2px(平·空)/>8px(坡·地) 进支、拉回格缘∓1px、越坡直通、**图外开阔**——groundPx 对图外返回 WALL 哨兵是给斗士位移阻挡用的，武器必须可出场 park）；②groundRoll 重写（扫掠→离檐/坑坠落（+172=1/az30/+180=0，坑底 32px park L73131）→贴坡吸附/空中积分触地→分型摩擦）；③FLY 扫掠先于 z 积分（C 用移动前 +104，L73129-30 才积分）+ 坑底 park；④land() 停止组弹3直接躺地、石两触停；⑤定向投保号交换净 |vx|=160×max；⑥RESPAWN 清 roll 位（残留 roll=1 会被 FLY→groundRoll 重路由当场贴地瞬移）。
- `WeaponFlowTest`：定向投断言放宽为 [113,160]（净速公式勘正后近水平瞄准 ≈159 ≠ 旧近似 160）。

### 验证
构建零警告；STATEPHYS 18 + StoryFlow 8 + WEAPONFLOW 6/6 + DOWNPROBE 44 + AUTOTEST 全 PASS。实机 agent-17：开场（白底 2003 卡/场景推进/A 跳过→标题/零控制台异常）✓、故事战斗玩家队白裤、敌队棕/蓝/绿、対战 P1 白 P2 棕、Anteroom 无棕污染 ✓、TigerDemo01 资源链（txt/TP/CG/Body 全 200、CG 库 TORA 定位渲染、定身指令逐帧吻合）✓。实机武器专项见 agent-18（另记）。

### TigerDemo*.bmp 资源使用结论（研究项）
`TigerDemo01/02Body.bmp + TigerDemo01Back/02Back.bmp` 与 `Demo/TigerDemo01TP/CG.dat` 为**演示专用图库**（非通用 275 帧），被 TigerDemo01/02/03、Ending01、Misuzu_End 五个脚本经 `#INIT LoadCharGraphic` 共用；复刻侧 DemoPlayer 按 txt 驱动加载（cgLibs），故事流程接线：通关排名前 TigerDemo01（StoryResultState）、17 回合准备室 TigerDemo02（AnteroomState）、18 回合胜 TigerDemo03 三路分支（Game）。实机渲染验证通过（agent-17 F 项）。

### 实机武器专项补记（同日，agent-18）
- 经真实 `throwFrom(…,143)` 路径投掷 5 类武器（石/爆弾/轮胎/跳避球/木箱），全部 75..180 tick 内收敛躺地，无永滚；地面躺地武器按格高着位（z=−24 台上）。
- 地形：默认场为楼梯形（左 48/24 中 0 右 24/48）——上 24px 台弹回（knockBounce ×−0.5，3 次复现一致）、离檐转坠落（+172=1/az30，24px 落地 vx 减半 ×90% 衰减停）、stage5 坡面贴坡 1:1 跟随下滑、飞行对下台阶直越/上台阶低于台顶+2px 反弹；**1..8 号场无 PIT 格**，坑路径仅 headless 覆盖。
- 投掷物命中行进 CPU 弹回 ×−1/4（az30）与地形反弹 ×−1/2 数值可区分，前者即 LABEL_203 命中支（logic.md L462 净效果），正常战斗行为非 bug。

### 开场切分修复（2026-09，Opening.txt 语义勘正后重写 DemoPlayer）
- **切图寻址重写**：EntryPat 声明序累加为全局帧表（33 条=72 帧，行优先、每行 ceil((图宽−srcX)/w) 列、transp=调色板索引透明键/-1 不透明），cmd1 帧号=全局帧 id（原「组号→单条 EP + 帧%num」寻址全错，即用户所见「切分乱」根因）；PUT 第 8 列组号仅作 cmd18 分组标签，不参与寻址。
- **背景机制**：LoadBmp 不渲染（素材集错当全屏背景已移除），空白 320x240 槽垫底（复刻取白色——原版填充色未验证，用户描述开机白屏）+ cmd10 整图不透明替换（OpeningBack01，精灵之下）；cmd10 同步清 cmd8 闪屏。
- **命令勘正落地**：cmd13=绝对坐标瞬移（旧记「设速度」错）、cmd18=op0 极性显隐（op2<0 按组号/否则 PUT 下标区间）、cmd20=黑幕淡入/淡出（时长 -1→8t，64 级）、cmd8=颜色矩形闪屏 ~2t 自清（BACKFLASH 节奏推断）、cmd3=(槽,值) 多对（5 参形式槽 0=vx/1=vy——TEGAMIFALL 恒速落信，复刻推断）、cmd16 仅 CG 库、255 回 PUT 起始命令、loopTarget=自身标签。
- 验证：构建零警告；实机 `?demo=Opening` 三阶段截图（2.5s 纯白+钟声无精灵 / 11s 玄关实景+完整学生·鞋柜精灵+字幕 10 / 20s→30s 场景推进字幕换页 8.8% 像素差）✓，零控制台异常。

### 开场二轮修复（2026-09，用户实测反馈 5 项 + C 复核勘正）
- **gosub 重复语义（用户所见「龙套不动/动画次序乱」根因）**：`11,*NAME,N` = 主体重复 N 次（255 计数>1 跳回主体起点，=1 才回返回点）；旧实现「返回后继续」把全时间线压缩 ~5×，66s 即播完进标题。修后运行时状态与脚本推演逐帧吻合（11s：KUNIO f1、SEITO1 已入 GIRL3、????2 f37 隐藏照常推进）。
- **锚点**：精灵左上角直置 `(dx+x/100, dy+y/100−z/100)`，无 −块宽（C 复核 L69401-69421：screenX 只减 `camX·scale/100`；佐证=2003 卡居中 + LOCKER 恰盖 OpeningBack01 黑框 64..177/239..320 @ y80..136）；EntryPat 无镜像机制，删除 scaleX 翻转；cmd12 第 3 参=+52 透明开关（暂忽略）、cmd32=调色板单色。
- **2003 卡（用户指认正确）**：EP0 (0,0,32,8) 白底黑字徽章由 *MAIN 精灵帧 0 显示（cmd18 下标区间 1..16 不含 *MAIN），开机白槽上居中——*MAIN 从「无实体锚点」改为普通精灵。
- **cmd8 = 背景槽 DDBLT_COLORFILL 持久填充（矩形累积）**：整槽填充（无矩形参数）重置槽内容，矩形填充累积在已有内容上（sub_4A0337 逐矩形改写）——开机白幕由 `10,2` 盖过；手紙段 `8,0,0,0` 黑底特写持续整段（64x64 挑战书/96x64 递信人 CG 于 (160,100) 居中）；*BACKFLASH 白/紫矩形 (0,68,320,132) 交替叠在黑槽上。
- **cmd16 = 音效播放**（#SOUND 表；`16,1,0` 播 Smile.wav 冷笑），非 CG 组动画；`\s[n]` = 打字机速度（非音效）。
- **字幕打字机**：整句入队逐字显示，缺省 4t/字（cmd14 op2），`\w[N]` 本字前等待、`\.` 15t、`\|` 60t、36 格(8px)换行 2 行、窗口 (16,200) 288x32 黑底——对齐原版「字体在正确时间出现」。
- 验证：构建零警告；全时间线 6 点截图数值验证（pngstat：t3 白屏+卡区黑字 464px / t11 左右鞋柜盖黑框暗像素 2%/0% / t35 全黑+信纸 CG (128,68)-(192,132) / t64 黑槽+紫带+递信人 CG 采样 rgb(148,65,247) / t90 玄関２场景 / t125 全黑旁白）——运行时 stateObj 演员帧号与脚本推演逐 tick 吻合（11s：KUNIO f1、SEITO1 入 GIRL3、????2 f37 隐藏照常推进）；零控制台异常。截图存 `_screenshots/opening3_*.png`。

### 开场三轮修复（2026-09，用户实测反馈 4 项问题解决）
1. **挑战状速度线特写（Issue 1）**：
   - 根因：Opening.bmp 中帧 13 为纯白信封（0,40,64,64），帧 14 为带金黄色放射速度线/集中线信封（64,40,64,64）。Opening.txt 在 `*TEGAMIFLASH` 闪烁后，原第 185 行执行 `1, 13, 2060` 定格在无速度线的帧 13 达 34 秒，导致台词期间速度线消失。
   - 修复：Opening.txt L185 改为 `1, 14, 2060`，特写与剧情台词期间保持金黄色速度线（像素采样 1540 个高光速度线像素），视觉冲击力完整还原。
2. **国夫特写紫色闪烁背景高度（Issue 2）**：
   - 根因：原版 `sub_48A94C` case 8u（L68492）调用 `SetRect(&rc, c[4], c[5], c[6], c[7])`，4 个参数为 Windows API RECT 标准 `(left, top, right, bottom)`，而非 `(x, y, w, h)`。`*BACKFLASH` 传入 `(0, 68, 320, 132)`，实际高是 `bottom - top = 132 - 68 = 64px`，与国夫特写（96x64 @ y=68..132）高度严格吻合。此前 `DemoPlayer.hx` 错把 132 当 height 画到 y=200，导致紫色条带过高。
   - 修复：`DemoPlayer.hx` case 8 修正矩形宽高为 `rw = c[6] - c[4]` 与 `rh = c[7] - c[5]`；采样验证紫色条带严格限定在 y∈[68, 132]（高度 64px），上下区域均为纯黑。
3. **跑动 NPC 出界消失（Issue 3）**：
   - 根因：
     ① 帧等待机制勘误：原版 `sub_48CD23` L69339-69344 每 tick 将 `*(this+10)` 减 1 直至 0 推进命令，无 `-1` 偏移。此前 `DemoPlayer.hx` 设了 `wait = ticks - 1`，导致每个 6-tick 帧实际只走 5 ticks，全角色移动距离被普遍缩短 ~17%。
     ② `Opening.txt` 跑动宏循环次数补齐：修前 SEITO4 在左移终点尚未完全离屏（sx=2..26）便执行瞬移回绕，SEITO1 在右移终点（sx=300）便隐身，产生凭空截断消失感。
   - 修复：
     ① `DemoPlayer.hx` case 1 与 case 14 统一修正为 `wait = ticks`（每 tick 走 1 tick，对齐 C 侧真实走时）。
     ② `Opening.txt` 补足跑动循环次数：`*BOY3: 14->16`, `*GIRL3: 13->15`, `*BOY4: 16->18`, `*GIRL4: 20->22`, `*BOY6: 15->17`。实测所有 NPC 退出屏幕时：SEITO4 终点 sx=-63..-34（远超左界 sx+w<=0），SEITO1 终点 sx=364（远超右界 320），再无凭空消失。
4. **阿力进场人物方向与翻转（Issue 4）**：
   - 根因：阿力素材帧（Opening.bmp 18..25）全部朝右，进场向左跑（`vx = -50 / -200`）。原版 `sub_48A94C` case 0xCu（L68534-68549）中 `cmd 12` 的第 3 参（c[3]）控制 `*(this + 52)` 水平镜像（1=取反 toggle, 2=强制正向 unflip, 3=强制镜像 flip），并在 `sub_48D421` L69454 送入 DirectDraw `DDBLTFX_MIRRORLEFTRIGHT` 水平镜像。此前复刻引擎未实现 EntryPat 水平翻转，导致阿力背对移动方向倒着走。
   - 修复：`DemoPlayer.hx` case 12 支持操作数 2（`flip`），并在 `renderAll()` 中对 `a.kind == 0 && a.flip` 执行 `t.flipX(); t.dx = 0;`。实测阿力进场 `vx=-50, flip=true`（面向左前进，解决倒着走）；停步对话 `vx=0, flip=false`（面向右正常站立）；跑动离场 `vx=-200, flip=true`（面向左向前奔跑）。
5. **国夫移动时身边的细小黑线（浮点亚像素纹理采样渗色）**：
   - 根因：原版 C 源码 `sub_48D421`（L69407-69420）中计算 DirectDraw 屏幕坐标为整型除法截断：`v27 = *(_DWORD *)(this + 140) + *(_DWORD *)(this + 104) / 100 - v25`。复刻中 `a.x / 100` 为浮点除法，当角色以 `vx=50`（0.5px/tick）或学生以 `vx=40`（0.4px/tick）移动时，`sx` 和 `sy` 产生小数。WebGL 绘制非整数坐标 quad 时，Nearest 滤波在紧凑排列的 EntryPat 图集边缘采样到相邻精灵或黑底，移动中呈现闪烁的 1px 细黑线。
   - 修复：`DemoPlayer.hx` 在 `renderAll()` 中将 `sx` 和 `sy`（以及 `base.x`、`backBitmap.x`）采用 `Std.int(a.x / 100)` 整数截断，并添加 `lastFrame` 缓存避免每帧重复创建 `sub` Tile。实测角色走动中边缘纯净无瑕疵。
6. **打字机停顿提前打印第二排首字（\w[N] 前置等待机制）**：
   - 根因：Opening 第 10 句台词为 `ここは、ねっけつこうこうの　げんかん\n\w[120]くにお「...`。原版 C（`sub_47F211` / `sub_47F6B3` L62814）规范中 `\w[N]` 为**本字前一次性等 N ticks**（等待期间不输出下一个字符）。此前复刻打字机先将「く」打印上屏，才设置 `dialogCountdown = 120`，导致「く」提前单字突兀定格 2 秒。
   - 修复：引入 `DialogToken` 枚举（`DChar`, `DWait`, `DSpeed`），解析遇到 `\w[N]`、`\.`、`\|` 时直接生成前置等待 token `DWait(N)` 入队；在 `tick()` 中处理 `DWait` 时仅挂起时钟，等待倒计时归零后才出队渲染「く」。实测停顿 120 ticks 期间第二行完全空白，停顿结束后才打印出「くにお...」。
7. **故事模式设置界面滚动指示箭头「时有时无且不闪烁」**：
   - 根因：原版 C 源码 `sub_4805DF`（L63301-63319）为每帧执行的渲染函数，使用 `if ( !(dword_4B93B0 / 5u % 2) )` 对 `▲`（`scrollOffset > 0`）与 `▼`（`scrollOffset + 7 < totalItems`）实施 5 帧周期闪烁控制。此前 `StoryConfigState.hx` 虽然编写了 `updateArrows()`，却只在 `refreshItems()`（仅在按键触发时）被调用，而在 `tick()` 每帧循环中遗漏了调用。导致按键时刻若恰好落在 `blink == false` 的帧，箭头被隐藏且永久保持隐藏；若落在 `blink == true` 的帧，箭头被显示且永久静止不闪烁。在上下移动光标时表现为「时有时无，而且不是闪烁」。
   - 修复：在 `StoryConfigState.hx:tick()` 开头每帧调用 `updateArrows()`，并在 `Main.hx` 增加 `?story_config=1` 快捷调试路由。实机 CDP 逐帧探针采样显示：上下箭头在 5 帧开 / 5 帧关的周期下完美同步闪烁（6Hz），光标上下滚动时边界判定与闪烁动画均完全正常。
8. **故事模式菜单分支多余箭头与转场前误关分支UI（Issue 8）**：
   - 根因：
     ① 原版 C 源码 `sub_4805DF`（L63292）中 `unknown_libname_23(this)` 仅当当前窗口为活动焦点窗口（`*(this + 15640)`）时才绘制光标 `>>`。`case 7 → case 8`（L41914-41915）将活动窗口置为第二分支窗（1P/2P），第一分支窗（はじめから/つづきから）的光标自然不绘制。此前复刻 `gotoPhase(8)` 未将 `storyCursor.visible` 置为 `false`，导致两级分支同时呈现光标；
     ② 原版 C 源码 `case 8` 确认时（L41929-41934）仅将 `transPhase` 设为 2（触发关帘转场），并设置下一状态为 4（StoryConfigState），直接返回，**从未在转场前关闭或销毁任何菜单窗口**。此前 `MenuState.hx` 在确认 1P/2P 时调用了 `closeAll()`，使得分支 UI 在黑幕关闭前突兀消失并暴露主菜单底图。
   - 修复：
     ① `gotoPhase(8)` 中设置 `storyCursor.visible = false`，取消返回 `gotoPhase(7)` 时销毁第二分支并重置 `storyCursor.visible = true`，使光标严格仅驻留于当前活动窗口；
     ② 移除 `case 8` 确认处的 `closeAll()`，使三级窗口在平滑的黑幕关帘过程中持续保持，待关帘完成后由 `Game.switchTo` 整帧切换为 `StoryConfigState`。
- 验证：构建零警告；像素与逻辑探针全面通过（黄色速度线高光像素 1540 / 紫色矩形条带严格 bbox [0,68]~[320,132] / 全部跑动 NPC 彻底出界再隐藏·回绕 / 阿力进场面左·站立面右·离场面左 / 角色走动无亚像素黑线 / 打字机换行停顿期第二行纯黑无残留「く」字，停顿结束恢复逐字打印 / 故事设置界面 ▲▼ 箭头逐帧 5-tick 稳定闪烁且随滚动位置精准启闭 / 故事模式进入第二分支时第一分支无光标·确认进入配置界面前分支UI完整保留随黑幕转场）✓。截图存 `_screenshots/menu_story_branch.png`。

### 战斗系统四项细节修复（2026-09，用户实测反馈 4 项问题解决）
1. **武器按 B 投掷出手高度过高**：
   - 根因：原版 C 源码 `KD.exe.c` L27930 检查 `animTick >= 5` 与 `animTick >= 9`，动作 143 前两段（后摇准备与举起）各占 4 ticks。此前复刻版在 `SeqTable.hx` 中错误将前两段配置为 5 ticks（`[[5, [129]], [4, [130]], ...]`），导致在第 9 tick 执行投掷（`throwFrom`）时，角色动画帧仍滞留在段 1（帧 130，高举过头后摆姿态，handY ≈ -28px），计算出的出手高度高出头顶 14 像素以上，造成视觉上出手点异常偏高。
   - 修复：
     ① `SeqTable.hx` 中修正动作 143 的段时长：默认轻型为 `[[4, [129]], [4, [130]], [4, [133]], [10000, [134]]]`，重型为 `[[4, [135]], [4, [140]], [4, [143]], [10000, [144]]]`，躲避球为 `[[3, [223]], [3, [224]], [3, [225]], [3, [226]], [10000, [226]]]`；
     ② `WeaponEnt.hx:throwFrom` 中在获取手部锚点前调用 `f.resolveFrame()`，直接采用当前释放瞬间的挥臂向前帧（133/143）采样手锚点（hy ≈ -14px），使投掷高度 `wz = f.wz + hy * 100 - 400` 严格贴合向前投出动作。
2. **大炸弹/小炸弹落地引信等待无动画与闪光**：
   - 根因：原版 C 源码 `sub_4914CC`（L71290-71324）对炸弹类引信（fuse > 0）在躺地（state 0）期间有一套完整的动画与闪烁驱动逻辑：
     - 小炸弹（type 11）：当躺地且 fuse > 0 时，分 3 阶段更新变体（variant）：`fuse >= 180` 每 3 tick 在 0..1 轮换；`60 <= fuse < 180` 每 3 tick 在 2..3 轮换；`fuse < 60` 每 3 tick 在 4..5 轮换，加算基准帧 123 呈现出 3 阶由慢到急的冒烟与火花跳动；
     - 大炸弹（type 13）：当 fuse > 0 时，`fuse >= 60` 按 `period = fuse / 60 + 2` 周期写 `+71=2` 实心橙；`fuse < 60` 则隔 1 tick 交替。旧记「白色闪光」已勘（见上节）。
   - 修复：
     ① `WeaponEnt.hx` 中新增 `flashKind`（+71=0/1/2）状态字段，并在 `update()` 中完整复刻 `sub_4914CC` 的小炸弹 3 阶 variant 步进与大炸弹 `+71=2` 橙闪驱动；并在 `explode()` 与 `park()` 时重置；
     ② `WeaponSprite.hx` `setFlash(kind,tick)`：mode4 用 `colorMatrix.colorSet(0xFF7D00)` 实心橙剪影（勿 `colorAdd` 加白）；
     ③ `BattleScene.hx` 中武器渲染每帧同步调用 `ws.setFlash(w.flashKind, battle.tick)`。
3. **武器 Y 轴靠下时不遮挡人物（永远渲染在人物后面）**：
   - 根因：原版 C 源码 `sub_44325C`（L38147）的绘制排序管线将场上所有非被持武器与格斗家放入统一的深度列表，按屏幕/地面纵深 wy 升序排序绘制。此前 `BattleScene.hx` 将所有武器挂在独立的 `weaponRoot` 容器内，而 `weaponRoot` 始终位于角色的下方图层，导致即使武器位于角色身前（地面 Y 轴更大），也永远被角色精灵遮挡。
   - 修复：移除 `weaponRoot` 孤立容器，将 `WeaponSprite` 与角色精灵同等挂载在 `stage.charRoot` 下。在深度排序遍历中，构建统一的 `depthList: Array<{ y:Float, obj:h2d.Object }>`，将角色精灵与活跃且非被持的武器精灵统一按实际地面 Y 坐标升序排序，并依次 `stage.charRoot.addChild(item.obj)`。Y 轴靠下（离镜头更近）的武器即可正确遮挡人物。
4. **打击对方进喘气后再次打击无法搂抱（Tsukami 动作 15 维持与连击时序）**：
   - 根因：
     ① 原版 C 源码 `sub_407756`（L12085-12095）在命中时**先累加连击计量** `comboMeter += dmg >= 3 ? dmg : 3`，再进行受击反应动作分派 `reactionStateOf`。此前复刻版顺序颠倒，导致受击分派使用的 comboMeter 滞后或不一致；
     ② 原版中当受害者已经处于弯腰喘气态（`Aids.HIT_BEND`，动作 15）时，再次受到轻击，只要未超出击飞阈值（`comboMeter <= 26`），依然保持在动作 15，并重置 `animTick = 0` 重新播放弯腰喘气动作，从而保持在可被搂抱（Tsukami，动作 52/53 ↔ 54/55）的判定窗口。此前复刻版缺少动作 15 维持判定，再次受击会退回动作 14（站立挨打），导致后续前拳无法触发搂抱。
   - 修复：
     ① `Fighter.hx:hurtFull` 中将 `comboMeter` 累加调整到 `reactionStateOf` 之前，与 C 侧时序完全对齐；
     ② `reactionStateOf` 中补充：当当前处于 `actionId == Aids.HIT_BEND` 且 `comboMeter <= 26` 时，稳定返回 `Aids.HIT_BEND`；配合 `reactTo` 中的 `animTick = 0` 重置动画，使喘气中的敌人再次受轻击时稳定保持在动作 15，令 `Battle.resolveHolds` 顺利结算搂抱。
- 验证：构建零警告；新增自动化单测用例（`testThrowReleaseFrameAndHeight`、`testBombEffects`、`testHitBendHoldTsukami`）全部 PASS ✓；4000 ticks 战斗自检及七面楚歌 8 人自检闭环通过 ✓。

### 武器系统三项细节修复（2026-09，用户实测反馈 3 项问题解决）
1. **小炸弹爆炸特效错误变躲避球（Issue 1）**：
   - 根因：`WeaponCG.dat` 中帧 153..156 为 4 帧爆炸切片序列，而帧 157..160 为躲避球。小炸弹（type 11）在地上引信倒计时阶段（fuse < 60 时），变体 `variant` 递增至 4..5（冒火花）；进入 `explode()` 和 `state == BOOM` 时，代码遗漏了将 `variant` 重置为 0。在 `BattleScene.hx:805` 渲染时执行 `setFrameById(w.frame + w.variant)`，导致渲染帧变为了 `153 + 4 = 157`，落入躲避球帧区。此外大炸弹（type 13）在原版 C 中 `kType = 24`（大爆炸深度 24px，`+195 = 16 + 8`，L74405-74406），此前写死为 16。
   - 修复：
     ① `WeaponEnt.hx:explode` 与 `case BOOM:` 处显式重置 `variant = 0`，使爆炸序列恒定在 153..156；
     ② `explode()` 中大炸弹分档设定 `kType = (wtype == 13 ? 24 : 16)`；
     ③ `toRespawn()` 中一并重置 `variant = 0`。
2. **武器近战攻击判定偏小与命中扫描（Issue 2）**：
   - 根因：
     ① **近战武器回退判定丢失手部锚点**（`Fighter.hx:3060 attackBox()`）：原版角色持械攻击动作（142/143/170..198 等）的动画帧自带 `hitBox` 全为 0，依 `sub_443B2A`（L38289-38294）走武器矩形回退。原版 C 源码 L38321-38330 在回退时将武器对象的局部坐标并入：`v28.left += weapon.x / 100; v28.top += weapon.z / 100;`。持械时 `weapon.x` 与 `weapon.z` 随手部锚点（`handX`, `handY`，如木刀挥击帧 131 为 `-17, -18`）大幅外伸（朝右为 `+17, -18`）。而此前 `Fighter.hx` 完全漏掉了手部偏移，直接使用角色脚底中心原点 `{ l: x + fl, t: -zPx() + whb.top, ... }`，导致所有近战武器的判定框落在了角色脚后跟与脚底板处（向后缩了约 17~23px，向下沉了 16~25px），导致视觉上武器打人判定极端偏小，必须完全贴脸重叠才能打中；
     ② **投掷与击飞扫描缺失被打飞状态**（`Battle.hx:weaponHits()`）：原版 C 源码 `sub_494209`（L72314）明确指定可命中状态为 `+12∈{2,7,8}`（包含 state 7 被打飞状态 `KNOCK`）。此前复刻遗漏了 `KNOCK`；
     ③ **持械姿势表读取**：原版 `KD.exe` 73453 处 `[esi + 4 * eax + 0x4B7180]` 支持 `poseClass` 达 11（如帧 132/133 即 poseClass 11），此前 `heldFrame` 误加了 `poseClass >= 11` 阻断，已放宽为按数组边界保护。
   - 修复：
     ① `Fighter.hx:attackBox`：武器回退判定并入手部锚点：`var hx = facing > 0 ? -f.handX : f.handX; var hy = f.handY; return { l: x + hx + fl, t: -zPx() + hy + whb.top, r: x + hx + fr, b: -zPx() + hy + whb.bottom };`，使挥舞判定框精准与武器挥动轨迹完全对齐；
     ② `Battle.hx:weaponHits`：将 `w.state == WeaponEnt.KNOCK` 纳入命中扫描；
     ③ `AutoTest.hx:waitForCg`：等待条件补齐 `Assets.weaponCg.length > 0`，确保开战时武器判定数据已全部就绪。
3. **轮胎滚动碰到 stage1 弹性墙壁后直接停止（Issue 3）**：
   - 根因：原版 Stage01（格斗场擂台）网格中，左右两端的擂台围绳是 `terrainType == 1`（height 为 6 或 12，形成 24px/48px 的凸起阻挡格）。在 `Fighter.hx:1748` 中，格斗家冲刺撞击 `cell.terrainType == 1` 时执行 `facing = -facing; velX = -velX; decX = -decX; return;` 弹回并继续奔跑。而此前 `WeaponEnt.hx:scanTerrainX()` 遇到阻挡格时无视地形属性一律调用 `knockBounce()`，`knockBounce()` 将 type 3（轮胎）的 `roll` 置为 3，随后在 `update()` 中强制 `vx = vy = 0; vz = -300; az = 30;` 垂直起跳落地全停，导致轮胎撞绳原地停转。
   - 修复：在 `WeaponEnt.hx:scanTerrainX()` 中，检测到阻挡格且 `cell.terrainType == 1` 时，对地面滚动武器（`roll == 1 || (wtype == 3 && !thrown)`）实施弹性反弹：
     `vx = -vx; dir = vx > 0 ? 1 : 0; roll = 1; hitOk = true; thrown = false; vz = 0; az = 0; phase = 0;`，重置滚动相位并播放轮胎弹跳音效 `Bound04`，轮胎贴地反向弹回并继续平稳滚动横穿擂台。
- 验证：构建零警告；自动化测试新增用例全部通过（`testBombEffects` 验证爆炸 variant 恒为 0 且帧位于 153..156、大炸弹 kType=24；`testWeaponMeleeAttackBox` 验证持械近战攻击判定框包含手部锚点偏移 `(hx, hy)`；`testTireElasticWall` 验证轮胎在 Stage01 撞击弹性绳后反向弹回并持续保持贴地滚动）✓；AutoTest 4000 ticks 战斗自检闭环通过 ✓。

### 跳跃下落必杀技实现（2026-09，特技 8「ジャンプギロチン」与 特技 9「ジャンプエルボー」）
1. **特技 9「ジャンプエルボー」(Jump Elbow，跳跃下落 A 肘击)**：
   - 原版规范：`sub_402C05`（L11327）空中拳树分派：普通跳跃空中段（`actionId == 7` 即 `Aids.TAKEOFF`）且下落阶段（`velZ > 0`）且持有特技 9（`hasSkill(9)`）时，按 A 键设置待执行动作 `+432 = 152`（`Aids.JUMP_ELBOW`）。
   - 动作物理与生命周期（`sub_426990` L29725-29754 / `sub_4126CE` L17564-17589）：
     - 下落阶段：保持起跳下落速度与重力（`gravity = 30`），锁定空中输入，渲染通用帧 54（`F54`，单肘下砸俯冲）；攻击深度 `attackDepth = 5`；伤害基数 `1.2 * punch + punch * jump / 100`，击飞类型 17（`S40` 40 腹击下砸坠地），命中音效 `Hit01`；
     - 首次触地反弹：触地时（`tryLandBounce`，`stateArg0 == 0`）置 `stateArg0 = 1`，赋予向上反弹速度 `velZ = -250`（重力维持 30），播放专属触地弹跳音效 `Down03.wav`（`dword_4B9A2C`），攻击判定关闭，帧切换为通用帧 6（`F6`，空中翻滚收招姿态）；
     - 二次触地去向：再次触地时（`landDispatch`，`stateArg0 != 0`）全部速度清零，转入落地半蹲硬直动作 13（`Aids.HIT2`），6 ticks 后恢复待机。
2. **特技 8「ジャンプギロチン」(Jump Guillotine，跳跃下落 B 腿击/断头台)**：
   - 原版规范：`sub_402C05`（L11834）空中踢树分派：普通跳跃空中段（`actionId == 7`）且下落阶段（`velZ > 0`）且持有特技 8（`hasSkill(8)`）时，按 B 键设置待执行动作 `+432 = 151`（`Aids.JUMP_GUILLOTINE`）。
   - 动作物理与生命周期（`sub_426990` L29696-29724 / `sub_4126CE` L17564-17589）：
     - 下落阶段：保持下落速度与重力，锁定空中输入，渲染通用帧 67（`F67`，双足下压断头台）；攻击深度 `attackDepth = 10`；伤害基数 `kick + kick * jump / 200`，击飞类型 1（`LAUNCH_HEAVY` 37 抛起斜向吹飞），命中音效 `Hit02`；
     - 首次触地反弹：触地时（`tryLandBounce`）置 `stateArg0 = 1`，反弹初速 `velZ = -250`，播放 `Down03.wav`，关闭攻击判定，帧切换为通用帧 6；
     - 二次触地去向：再次触地时（`landDispatch`）全部速度清零，直接转入待机动作 3（`Aids.IDLE`）。
- 验证：构建零警告；新增自动化单测 `testJumpSpecialMoves`（断言出招按键分派、首落帧 54/67、首触弹跳 `velZ=-250` + 切帧 6、关闭判定、二次落地分别转 13 与 3）全量 PASS ✓；AutoTest 4000 ticks 战斗自检通过 ✓。

### 大型投掷物（箱子/垃圾桶等）受击碰撞产生初速与攻击判定（2026-09）
1. **攻击判定穿透与碰撞盒修正**：
   - 根因：原版 `sub_448750`（L40501-40660，`k==1` 扫描武器槽）中，调用 `sub_466BEC`（L51859）检测斗士攻击矩形与武器矩形碰撞时，`sub_466BEC` 内部调用 `sub_49530B`，后者经 `sub_47EE60` 读取的是 WeaponCG 的**第 2 矩形（+68 槽受击框 damageBox，非第 1 矩形攻击框）**。在 `WeaponCG.dat` 中，只有偏大重型武器（type 8 木箱帧 72、type 9 垃圾桶/铁桶帧 84、type 10 铁箱帧 99、type 13 大炸弹帧 183）在躺地时具有非零受击框（`[-8, -13, 7, 0]` 等），其余小型武器受击框均为全零。而此前复刻 `Battle.hx:detectWeaponHits()` 写死使用 `weaponHitBox(w)` 读取 `hitBox`，躺地帧 `hitBox` 宽高全为 0 返回 `null`，导致拳脚直接穿透躺地箱子/垃圾桶。
   - 修复：新增 `weaponHurtBox(w:WeaponEnt)` 读取 `damageBox`，`detectWeaponHits()` 改用 `weaponHurtBox(w)`，精准匹配原版 C。
2. **被打飞初速、音效与攻击判定使能**：
   - 原版规范：`sub_494257`（L72323-72485）与 `sub_4967E4`（case 7，L74315-74381）：
     - 状态进入：进入 `state = KNOCK`（state 7），初速 `vx = 10 * dmgVal`（钳制在 `[100, 2000]`），`dmg = power / 5 + dmgVal`；挑空技（hitType 5）赋予上抛 `vz = -Std.int(vx * 2 / 3); az = 30; vx = Std.int(vx / 5);`，普通攻击为水平滑行（`vz = az = 0`）；大炸弹 type 13 速度额外减半并加速引信 `fuse -= 60`；
     - 音效：type 8 播 `Hit06`、type 9 播 `Hit07`、type 10/13 播 `Down01`；
     - 攻击判定激活：原版 L74319 每 tick 执行 `+168 = 1`（`hitOk = true`），击飞类型 `kType = 5`，视觉与攻击帧切换为专属攻击帧（木箱 73 帧、垃圾桶 88 帧、铁箱 103 帧（每 4 tick 轮换 103..106 变体）、大炸弹 184 帧），均带有完整攻击矩形 `hitBox`；滑行 12 tick 后解除攻击者免伤位图；
     - 碰撞敌方斗士：在 `weaponHits()` 中命中敌人造成 `kType = 5` 击飞与全额伤害；武器自身速度减半，若 `|vx| >= 100` 转入 `state2 FLY` 起跳腾空弹跳（`vz = -300, az = 30`）。
3. **物理衰减与触地误判修复**：
   - 根因：原版 L72962 是 `z > -gk`（下坠陷入地下低于地面线）。此前复刻把负号和不等号搞混误写成了 `-z > gk`，导致空中挑空箱子在空中第 1 帧就被误判为触地全停清零。
   - 修复：空中挑空下落只有在 `thrown && vz >= 0 && -z <= gk` 时才触地吸附全停；水平滑行时保持地面高度，每 tick 衰减（type 10 为 85%、type 13 为 95%、其余为 90%），直到 `|vx| < 50` 时停转回到 `state = LIE`。
- 验证：构建零警告；新增自动化单测 `testHeavyWeaponHitAndKnock`（断言木箱受击进入 KNOCK、获得初速、帧切 73、hitOk 使能、滑行碰撞敌人造成伤害并将敌人击飞、垃圾桶受击转 KNOCK 帧切 88）全量 PASS ✓；全套自动化测试及 AutoTest 4000 ticks 闭环全部通过 ✓。

### 战斗系统 4 项手感与逻辑对齐（2026-09）
1. **拳击手背后投技（动作 58 TY1）与受害者动作 60 错位修复**：
   - 根因：攻方在 tick 10（`KD.exe.c` L14498）执行 `sub_423CF2(victim, 1, 0, 1, 0, 0, 0)`，第 5 参数为 0（`enableZ = 0`），意在解除受害者的 Z 轴跟随约束，由受害者自由落体。而此前复刻误写为 `conMask = 7`（Z 约束持续使能），导致受害者在 tick 10 瞬间被硬下压至地面吸死；且受害方误用了长达 11 ticks 的弯腰帧 17，提前解除了攻方的 holding 绑定。
   - 修复：攻方 tick 10 改为 `t.dragTo(3, 0, 0, 0)`（`conMask = 3`，关闭 Z 轴跟随）；受害方动作 60 在 tick 10 开启重力 `gravity = 16` 从头顶自由下落，在 tick 24 下砸触地（播放 `Down01` 砸地音效，帧短暂切为 17 仅 1 帧，结算投技伤害），tick 25..34 回到帧 18，tick 35 彻底解除吸附微弹（`velZ = -16, gravity = 16`），攻方 `holding` 保留至 tick 56 退出；受害触地在 `sub_4126CE:17615-17622` 转入动作 44（仰卧倒地）。
2. **阿力三连拳（动作 101/115）击飞落地秒起修复**：
   - 根因：受害动作 115 结束时转入动作 29（`LAUNCH_RECOVER`，空中受身击飞），但复刻常量表缺失 29 定义，且 `landDispatch()` 落地分派大 switch 漏掉了动作 29，导致受害者触地直接掉入 `default:` 误判为跳跃着陆（动作 50），既未转入卧倒态也未装填倒地硬直计时器 `+470`（`getupTimer`），造成“一触地瞬间起身自由移动”。
   - 修复：在 `Aids.hx` 定义 `LAUNCH_RECOVER = 29`；在 `landDispatch()` 中将 29 归入击飞触地族，播放 `Down01` 落地转入动作 44/45 卧倒；在 `scriptDamage` 中记录 `maxHitDamage` 并置 `getupArmed = 1`，确保进入 44/45 时 `loadGetupTimer()` 正常装填 30~255 ticks 的倒地计时器，消除秒起。
3. **躲避球（Type 12）投掷速度太慢修复**：
   - 根因：`Battle.hx:throwWeapon()` 原写死只要 `wtype == 12` 就在全场无差别选取最近敌人设 `track`，导致全员 100% 触发慢速定向投（速度 160，无重力慢漂像气球）；原版（L27773/27901）仅持有特技 `0x85`（`ドッジテク`）且面前检测到敌人时才开启定向投。
   - 修复：`Battle.hx` 增加特技 `0x85` 和面前朝向门控；普通角色投掷躲避球走 `LABEL_259` 普通投掷公式，初速度为 `clamp(2 * wtVal + 320 + abs(velX), 440..1000)`，以 4.4 ~ 10.0 px/tick 高速飞出，恢复原版高速投掷手感。
4. **武器投掷动作（动作 143）后摇打断 bug 修复**：
   - 根因：`Fighter.hx:1097` 中写为 `if( animTick == 9 ) battle.throwWeapon(this); else if( animTick >= 9 ) setState(IDLE);`。武器在 tick 9 出手后 `heldWeapon` 变为 `null`，下一 tick 直接落入 `else if( animTick >= 9 )` 被强制打断秒切待机，后摇 12~14 ticks 的挥臂动作完全没有播放。
   - 修复：动作 143 状态机改用入场快照 `throwWType`，消除武器掷出后的打断分支；轻/重武器维持后摇到 tick 22 退出，躲避球维持到 tick 25 退出（末段播放 F227 挥臂帧）。
- 验证：`WeaponFlowTest`（12 项回归，含躲避球高速平投及 143 后摇维持）100% PASS ✓；`StatePhysicsTest`（21 项回归，含三连拳落地 44/45 倒地硬直及拳击手背后投 tick10/24/35/落地链）100% PASS ✓；`AutoTest` 4000 ticks 战斗自检通过 ✓。

### 武器受击反应与击飞高度对齐原版（2026-09）
1. **投掷武器与打飞滑行武器误击飞根因**：
   - 根因：原版 C 在 `LABEL_203`（`KD.exe.c` L40671-40761）命中扫描中，传给斗士受击处理函数 `sub_407756` 的受击类型是武器结构体 `+194`（`hitType`）。而此前复刻误将 `+195`（纵深碰撞容差 `depthTolerance`，投掷=5、小炸弹=16、大炸弹=24）传入了 `f.hurt(dmg, thrower, w.hitType)`，导致常规投掷物和被打飞武器均匹配到受击类型 5（`Aids.LAUNCH`），初速度直接被设为 `velZ = -700` 飞向高空。
2. **修复方案与原版行为对齐**：
   - 在 `WeaponEnt.hx` 中严格分离 `kType`（碰撞纵深容差，投掷=5，爆炸=16/24）与 `hitType`（受击类型属性，投掷与打飞=0，定向投与爆炸=3）；
   - 在 `Battle.hx:468` 将武器命中结算修正为 `f.hurt(dmg, thrower, w.hitType)`；
   - 命中反应效果：
     - 常规投掷武器（`state == FLY`）与被打飞的滑行武器（`state == KNOCK`）命中斗士时：地面受害人进入动作 14（受击后滑）或动作 15（弯腰喘气硬直），不再被击飞到天上；
     - 定向投掷（如特技 0x85 躲避球定向投）与炸弹爆炸（`state == EXPLODE`）保持 `hitType = 3`（抛物线击飞，转入动作 36 `LAUNCH_ARC`）。
- 验证：`WeaponFlowTest.testWeaponHitReactions()` 自动化测试通过，常规投掷物与被打飞木箱命中地面敌人均保持在地面（`airborne == false, actionId != LAUNCH`），爆炸命中敌人进入击飞（`actionId == LAUNCH`）。

### ましば（Mashiba）特技 7「ハイスピンキック」与 特技 6「トルネードアタック」完整实现（2026-09）
1. **特技 7「ハイスピンキック」(High Spin Kick，动作 150，冲刺跳下键出招)**：
   - 原版规范：
     - 出招入口（`KD.exe.c` L11097-11105）：格斗家处于冲刺跳跃中（`actionId == Aids.DASH` / `Aids.DASH_JUMP`）且未持械（`heldWeapon == null`）、未背人（`holdPartner == null`）、且拥有特技 7（`hasSkill(7)`），只要检测到下方向键的首帧按下（`input.pressedDown`，原版 `*(_BYTE *)(this + 225) == 1`），立即触发出招 `attack(Aids.HIGH_SPIN_KICK)`，无需按任何攻击键；
     - 前段（上升回旋阶段，tick 1..11，`sub_426990:29622-29656`）：赋予初速度 `velZ -= 700`，施加向下重力 `gravity = 70`，播放 `Sliding` 音效；动画帧为 `(tick / 3 % 4) + 63`（F63..F66，通用空中翻滚姿态）；伤害基数为 `kick * jmp / 200 + kick / 2`；
     - 后段（俯冲下砸阶段，tick 12，`sub_426990:29657-29695`）：在第 12 tick 触发下砸极速俯冲，速度重置为 `velX = facing * 700, velZ = 800, gravity = 0`；开启流派专属帧图层（`SO = 1`），根据格斗流派切换专属踢击姿态（TY0→7, TY1→3, TY2→16, TY3→4, TY4→12）；伤害基数升级为 `kick * jmp / 200 + 9 * kick / 10`；
     - 多段命中解封周期（`isMemsetTick`）：`t == 12 || (t < 12 && t % 4 == 0)`，在前段上升和第 12 tick 下砸交界处解除命中冷却，可造成多段连击；
     - 落地分派（`sub_4126CE:17811-17828` default 分支）：在 `SeqTable.transitionTick` 中返回 `-1`（空中永不被动画计时强断），触地时全部垂直速度与重力归零，转入落地硬直动作 13（`Aids.HIT2`），保留水平速度滑行恢复待机。
2. **特技 6「トルネードアタック」(Tornado Attack，动作 149，助跑跳踢派生)**：
   - 原版规范（`KD.exe.c` `sub_407756:12439-12468` / `sub_426990:29596-29621`）：
     - 触发门控：在 129（助跑跳踢 `AIR_KICK_DASH`）命中结算攻方判定时，原版无受害者防御动作排除门（**即使敌方正在防御亦必定触发派生**）；
     - 输入采样：读取 `+224` 摇杆水平电平与 `+225` 摇杆上电平，属于**持续电平判定**（飞行过程中**提前按住方向键命中当帧即可触发**）；
     - 初速度与方向映射：升空初速 `velZ = -400, gravity = 20, airborne = true`（消除此前缺失 `velZ` 导致的 0 帧触地秒断 bug）；基础水平初速 `velX = 200 * facing`，若按后方向键（朝右按左/朝左按右）水平速度取反 `velX = -200 * facing`（向后倒退翻滚突进），若按上方向键水平速度减半 `velX = Std.int(velX / 2)`；
     - 伤害与多段判定：基础伤害为 `punch * jmp / 100 + punch`，随 tick 动态缩放 `(tick - 1) * 1.3 + 75`；每 12 ticks 解除一次命中冷却（`isMemsetTick`），落地触地转入动作 13。
3. **输入追踪补全**：
   - 在 `PlayerInput.hx` 中补充 `pressedUp` 与 `pressedDown` 边沿采样（`up && !prevUp` / `down && !prevDown`），在 `CpuBrain.hx` 中同步重置边沿状态。
- 验证：构建零警告；自动化单测 `StatePhysicsTest.testHighSpinKick()` 与 `testTornadoAttack()`（断言冲刺跳下键触发 150、129 命中防御仍派生 149、提前按方向派生、升空 `velZ=-400`、前翻/倒翻/减半及落地转 13）全量 PASS ✓；CDP 自动化自检全套测试全部 PASS ✓。

### 核心未实现技能实现（第二阶段，2026-09）
1. **落地硬直/装死取消特技群（Landing Cancel Specials，AID 13 tick 2..6）**：
   - 逆向机制（`KD.exe.c` L10911 `v12 = (*(_DWORD *)(this + 428) == 13 && *(int *)(this + 444) >= 2) || *(char *)(this + 608) > 0;`）：
     - 并非在按住防御键（AID 77）时出招，而是在着地蹲姿硬直（AID 13，Landing Squat，持续 6 ticks）的第 2..6 ticks，或倒地起身按住防御的装死态（`+608 > 0`）中，按 A 或 B 取消硬直发动必杀；
     - 按 A 分派：
       - 特技 0x04「スピンアタック」→ 动作 147（`velX=450*facing, velZ=-300, gravity=20`，每 12 ticks 解除冷却，吹飞 1，落地转 13）；
       - 特技 0x0D「てんさつりゅうじんけん」→ 动作 156（`velX=50*facing, velZ=-280, gravity=30`，伤害 `1.5*punch + punch*jmp/200`，挑空 5，落地转 13）；
       - 特技 0x0F「ばくだんパンチ」→ 动作 158（`velX=460*facing, velZ=-350, gravity=30`，伤害 `punch + punch*jmp/100 + punch/5`，吹飞 3，落地转 13）；
       - 特技 0x48「テレポート」→ 动作 200（`stateArg0 = 0`，tick 16 瞬移偏置 `160 + (joyX<<7)`，离地 40px，tick 32 退出转 50 落地缓冲）；
     - 按 B 分派：
       - 特技 0x03「バクレツキック」→ 动作 146（`velX=500*facing, velZ=-220, gravity=20`，吹飞 1，落地转 13）；
       - 特技 0x0C「ばくまりゅうじんきゃく」→ 动作 155（`velX=350*facing, velZ=-420, gravity=30`，伤害 `1.5*kick + kick*agl/200`，吹飞 3，落地转 13）；
       - 特技 0x48「テレポート」→ 动作 200（`stateArg0 = 1`，tick 16 瞬移偏置 `wx + (joyX<<7)`）。
2. **冲刺铁头槌（特技 0x16「ずつきスペシャル」，动作 164）**：
   - 触发入口：奔跑/冲刺（`Aids.RUN`）中按 B 键，或地面站立踢优先出招；
   - 运动物理：继承冲刺速度 `bufX`（无则 `300 * facing`）；前 4 帧允许跳跃取消（A+B 同按起跳）；伤害 `3*(punch+kick+wt)/5 + punch*jmp/200`；冲刺状态击飞类型为 3（重吹飞）。
3. **空中特殊手刀与空中鱼雷**：
   - 特技 0x11「ダブルチョップ」（动作 159）：斜跳或助跑跳（`actionId == Aids.DASH`）空中按 A 触发，伤害 `1.7*punch + punch*jmp/100 + punch*wt/100`，助跑跳击飞 3；
   - 特技 0x13「のーてんチョップ」（动作 161）：垂直起跳空中按 A 触发，伤害 `1.5*punch + punch*jmp/100`，攻击纵深 `attackDepth = 10`，落地转 13；
   - 特技 0x25「じぶんぎょらい」（动作 179）：空中按住下键（`input.down`）按 A 触发，每 tick 推进 `velX = 400 * facing`，持续下落，撞墙触发 34 反弹，每 8 ticks 解除命中冷却。
4. **柴田人体鱼雷（特技 0x24「にんげんぎょらい」，动作 178）**：
   - 投掷倒地敌人按 B 键时若持特技 0x24，受害者转入动作 178（`velX = 150 * fdir, velZ = -340, gravity = 30`）；撞墙爆炸转 34 反弹，落地倒地转 44/45；对第三方碰撞造成伤害并自伤。
5. **被动技能海人（特技 0x8C「うみんちゅ」）**：
   - 水地形（`terrainType == 11`）全属性加成：拳踢投武 `+level + 15`，敏跳防 `+level + 10`。
- 验证：`StatePhysicsTest` 全量 PASS ✓（新增 `testLandingCancelSpecials`, `testHeadbuttAndAirMoves`, `testHumanTorpedoAndPassive` 3 组单测全部通过）；`WeaponFlowTest` 全量 PASS ✓；CDP 自动化自检全部通过。

### 故事模式结算、死体物理与道具渲染修复（2026-09）
1. **Item.bmp 16 列切片勘误（ALL UP 道具显示损坏）**：
   - 经读取二进制确认 `Item.bmp` 尺寸为 256×32（16×16 tile，共 16 列 × 2 行 = 32 格）；
   - 此前代码误沿用 8 列假定，导致第 17 格及以后的道具（如 22 号 ALL UP/DOWN）取图 Y 偏移越界损坏；
   - 修复：`BattleScene.hx` 修正切片为 `(it.type - 1) % 16 * 16` 与 `Std.int((it.type - 1) / 16) * 16`。
2. **拾起物品文字条排版间距（Effect01）**：
   - 逆向核对原版 `sub_441DB3`（`KD.exe.c` L37711-37732）：文字条基准步进 `v37 = 24`，仅单词 24（`WEAPON`）为 32；双词居中起点 `ax - 24`，三词 `ax - 36`，单词 `ax - 16`；
   - 修复：`BattleScene.hx` 彻底替换此前误写的写死 32px 步进，对齐原版紧凑字距与行排版。
3. **被击败闪烁时掉落平台卡死跳跃态（GRAB1 死锁）**：
   - 根因：角色 HP 归零进入 44..47 后转入 78（`DEAD_PRONE`）或 79（`DEAD_SUPINE`）闪烁。若有水平残余速度跌离平台，`startFreeFall()` 正确保留 78/79 状态下坠；但 `landDispatch()` 漏写了 78 与 79（原版 `KD.exe.c` L17759-17760 包含 0x4E/0x4F），掉入 default 分支执行了 `setState(Aids.GRAB1)`（动作 50）；
   - 一旦进入动作 50，因 `dead == true` 提前返回，永久跳过地面输入与重力推进，导致死体永久卡死在动作 50（跳跃下落定格姿态）；
   - 修复：`landDispatch()` 贴地保持分支加入 `Aids.DEAD_PRONE, Aids.DEAD_SUPINE:` 落地清零垂直物理并清空水平初速；default 分支加入 `if( dead || hp <= 0 )` 拦截防线；`onEnterState()` 入场清空 78/79 水平残余速度。
4. **故事模式结算 Anteroom 人物动画与朝向对齐**：
   - 逆向核对原版 `sub_45E773`（`KD.exe.c` L48642-48800）：
     - `case 2`：第二组（`sp3`/`sp4`）原版写死固定第 4 帧（`+608` 字节），修正此前误写的动态叠加 `(frameFor(0) + 4)`（误用 6/7 帧跪地姿态叠加层）；
     - `case 102`：原版 L48770 翻转为 `jj == 0`，修正此前默认采用的相反朝向（1P `flip = true`，2P `flip = false`）；
     - 补齐原版遗漏的 `case 103` 映射与站位（2P 胜者在前 112、1P 败者在后 109）；
     - 管理 `sp3.visible = sp4.visible = (actState == 2)`。
- 验证：`StatePhysicsTest` 扩充新增 `testDeadFallLandAndItemPickup`，断言死体坠落落地保持 78、推进至 80 消灭不卡死、32 种道具切片全合法；全量自动化测试（`StatePhysicsTest` / `WeaponFlowTest` / `StoryFlowTest` / `AutoTest`）100% PASS ✓。

### 战斗交互、环境物理与关卡机制综合修复（2026-09）
1. **故事模式选同伴确认弹窗（图 1 还原）**：
   - 逆向核对原版状态 14 相位 1（`KD.exe.c` L46797-46809 / L46900-46924）：
   - 按 A 键触发子状态（`+2566 = 1`），弹出确认对话框：
     - 第一行提示：「この　ひとで　よろしいですか？」；
     - 第二行选项：「いいです　　だめです」及「>>」光标（坐标 `56 * confirmSel + 68, 224`）；
   - 选「いいです」写入同伴档案进状态 15（くみあわせひょう）；选「だめです」或按 B 取消返回浏览同伴。
2. **战斗准备阶段环境屏蔽与防危险地块出生**：
   - READY 阶段（120 tick）及 `Battle.inputLock` 时全面屏蔽传送带、水流推力与地块伤害（`applyDamageFloor`）；
   - `Battle.hx` 接入 `isSafeCell` 螺旋搜索算法，排除 WALL、PIT（落穴）及伤害地块，确保出生点安全。
3. **场景 6 水中角色小腿截断与水面阴影（图 2 还原）**：
   - 逆向核对原版浸水渲染（`KD.exe.c` L18014-18032）：站立在水格（terrain 11/12）时计算浸水深度 `drawOmit = baseOmit - heightAbove`（贴地时为 8px）；
   - `FighterSprite.hx` 接入底部瓦片裁切：`cutFromBottom = tileBottom - (-drawOmit)`，自下而上精确裁切掉脚部和小腿下半部分；
   - `BattleScene.hx` 同步阴影位置：`worldY -= f.drawOmit`，使椭圆水面阴影紧贴水面边缘。
4. **掉入落穴 KO 表现**：
   - 斗士高度越过坑底（`wz >= 3200`）时，对战模式直切动作 80（`DEAD_GONE`），播放 `Down02` 音效，HUD 结算名次并触发胜负判定；故事模式扣除属性重生。
5. **持有躲避球（WP 12）的起跳与空中投球轨迹**：
   - 针对按键手感，在持球攻击前 4 tick 补充起跳救赎窗口（`tryJump` 结合 `animTick < 4 && input.bDown`，化解 A+B 错拍先出拳问题）；
   - 逆向修正空中投掷轨迹（`KD.exe.c` L72150-72157）：空中投球取消跟踪锁定，轨迹修正为斜下 26.5° 俯冲砸地（`vz = +|vx|/2, az = 0`，落地弹跳）。
6. **场景 12 工厂周期刷躲避球机制**：
   - 逆向核对原版关卡 12（`KD.exe.c` L69199-69354）：开战 120 tick 后左右交替生成带攻击判定（Damage 50/75）的工厂躲避球（`isFactoryBall`），场上最多并存 2 颗。
7. **战斗结束锁输入与胜利重击大叫姿态**：
   - 决出胜负瞬间立即置 `Battle.inputLock = true` 并清空玩家输入缓存，彻底封锁人类与 CPU 操作；
   - 等待胜者落地稳定后打出流派重拳/重踢（tick 8 播放 `Hit02` 音效），挥拳完成后进入 Frame 69 仰头大叫定格姿态，稳定展示 30 tick 后才正式结算退出。
- 验证：创建 7 项综合回归测试套件 `BatchFixTest`（14 项断言 100% PASS ✓）；更新 `WeaponFlowTest` 空中投球断言；`AutoTest` 4000 tick 闭环通过（74 hits）；CDP 截图对比验证弹窗及水中截断效果与原版一致。

### 战斗手感、投掷初速、特殊技能与水体截断第二轮深度还原（2026-09）
1. **场景 6 水中截断时机与武器入水截断**：
   - 修复地面站立物理（`!airborne`）漏调 `updateDrawOmit` 的缺陷，使开局准备阶段及平时站立在水面上的角色天然具备 8px 水下截断，不再需要跳跃一次才截断；
   - 扩展武器实体（`WeaponEnt`），为武器加入 `drawOmit`，地面水格中的武器及开局地面的随机武器同样按 8px 截断底部，拾取时自动归零；
   - 同步 `BattleScene.hx` 与 `WeaponSprite.hx`，武器阴影贴水面抬高 8px。
2. **投掷物初速度计算逻辑对齐原版（`KD.exe.c` L72129-72149）**：
   - `throwFrom` 水平初速度重构：`spd = 2 * base + 320` 先经下限 440 clamp，再累加奔跑速度 `abs(velX)`，再经上限 1000 clamp，消除此前下限覆盖跑动加成问题。
3. **国夫火球投（Action 169 人肉弹）自伤防护**：
   - `Battle.hx` 命中判定增加安全豁免，投掷者本人（`atk.throwFrom`）与同队队友（`tgt.team == atk.throwFrom.team`）免疫火球弹近距离反弹或屏幕边缘挤压时的自伤击飞。
4. **柴田快速踩踏特技（Action 100 / 0x2A マッハふみふみ）与攻击循环**：
   - `Aids.hx` 注册 `ACTION_STOMP_RAPID = 100`；
   - `SeqTable.hx` 注册帧序列 `[[2, [187]], [2, [188]], [2, [189]]]`（18 ticks 3 轮循环，tick 19 回退到 69）；
   - `Fighter.hx` 踩体待机 69 按 B 键分派：持有 0x2A 特技切 Action 100，每 6 ticks 触发扣血与倒地压制；
   - 补全旋风腿 Action 148 40 ticks 旋转循环。
5. **持武器奔跑跳跃变原地跳手感修复**：
   - `Fighter.hx` 的 `tryJump` 在检测持械状态（`dashFlag || Aids.WEAPON_PUNCH || Aids.WEAPON_THROW`）时继承奔跑动量切入冲刺跳（`Aids.DASH` = 8）。
6. **冲刺捡武器退出时防自动冲刺**：
   - `tryPickup` 拾取瞬间清空 `input.dashed`；
   - Action 28（捡武器）12 ticks 结束退出时增加方向门控：仅在持续按住同向前进方向时切入 `Aids.RUN`，松开方向键直接切回 `Aids.IDLE` 并清空 `dashFlag`。
7. **特殊投掷技能角色（シュート 171..198；しんいち实为 0x32/0x33→184/185）投掷卡死修复**：
   - 补全投掷变体动作 171..198 的出手掷出（`battle.throwWeapon`）与计时退出逻辑；
   - `resolveFrame` 中将 171..198 折叠映射到投掷动作帧，使特殊投掷角色能够顺畅投掷武器。
- 验证：`BatchFixTest.hx` 扩展至 32 项端到端单测断言（包含地面/空中水下截断、投掷物速度叠加、特技踩踏三轮触发、旋风腿40 tick循环、持械跳跃动量保持、捡武器防误冲刺、火球投队友豁免等），**32/32 全部 100% PASS ✓**；`AutoTest` 4000 tick 闭环通过。

### 战斗技能全量审计、骑乘快速踩踏、落地输入缓冲、吉野冲刺跳与终局复位第四轮修复（2026-09）
1. **骑乘快速踩踏双键兼容（Action 100 / 特技 0x2A / 42 / 5）**：
   - 深入逆向 `sub_402C05`：原版按 B 键检查 0x2A，按 A 键无条件出 70（普通捶打）；
   - 在 `Fighter.hx` 的 `tick()`、`punchAttack()` 与 `kickAttack()` 中全面兼容特技 5 / 42 / 0x2A（マッハふみふみ / マッハきうきう），无论玩家按 A 键还是 B 键均顺畅触发 Action 100 快速踩踏；无特技按 B 触发 Action 139 跳踩脱离，按 A 触发 Action 70。
2. **冲刺跳落地举人防自动冲刺**：
   - 跳跃触地分派（`landDispatch`）及进入 `Aids.WALK`、`Aids.HIT1`、`Aids.HIT2` 时显式清除 `dashFlag = false` 并消费冲刺输入 `consumeDash()`；
   - 举人动作（Action 64 `LIFT_BODY`）退出时校验 `dashFlag && input.dashDown`，未按住冲刺键必定切回 `Aids.IDLE`。
3. **落地 A / 落地 B 输入缓冲与取消（图 1 姬山等）**：
   - `PlayerInput.hx` 增加 `aBufferTicks = 4; bBufferTicks = 4; cBufferTicks = 4;` 边沿缓冲计数，空中小跳轻点松开按键后落地第 1~2 帧缓冲依然有效；
   - `Fighter.hx` 落地硬直（Action 13 `Aids.HIT2`）取消判定门槛对齐 `animTick >= 1`，按 B 成功发动 Action 146（バクレツキック），按 A 成功发动 147/156/158/200；
   - `SeqTable.hx` 正式更正 Action 146 名称为 `バクレツキック`。
4. **吉野（よしの）冲刺跳跃特技（特技 43 / 0x2B 旋回ジャンプアタック）**：
   - `Fighter.hx` 助跑冲刺跳（Action 8）空手空中段自动激活：`resolveFrame` 动态切换为旋转帧 190..193；
   - `attackBox` 激活全身 32×32 攻击碰撞盒；`Battle.hx` 计算威力 `(Def + Jmp/2 + Agl/2) / 3`，hitType 为 0（轻击不倒地）；
   - `Battle.hx` 接入 `isMemsetTick` 每 6 ticks 清除命中冷却位图，实现空中翻滚多段连续打击。
5. **全技能列表（1..72 / 128..140）对照与审计**：
   - 全量梳理地面拳、地面踢、奔跑技、空中技、落地取消、抓投、倒地骑乘与被动技映射表，确保十进制与十六进制双向无缝匹配。
6. **战斗结束全员动作终止与重击大叫（防卡死）**：
   - `Battle.checkFinish` 决出胜负时（`victoryPending = true`），立即清空所有存活角色的背负/骑乘/抓持状态，并将地面存活者强行重置为 `Aids.IDLE`（`velX = velY = 0`）；空中者落地立即转入 `Aids.IDLE`；
   - `pinVictory` 轮询时，胜者地面稳定后必定顺利切入 Action 81（`Aids.VICTORY`），播放流派专属重拳、在 tick 8 准时大叫并定格收尾，彻底杜绝奔跑/攻击动作卡死。
- 验证：`BatchFixTest.hx` 扩展至 33 项场景与机制测试，包含 82 项端到端断言，**82/82 全部 100% PASS ✓**；`AutoTest` 4000 tick 闭环通过。

### 战斗技能全量对照、柴田踩踏上骑、落地窗口优化、高台跳跃寻路与场景12工厂球修复（2026-09 第五轮）
1. **CPU 阿力跳跃肘击越界出招修复**：
   - `Fighter.hx` 修复 `hasSkill(id)`：流派 4 自动持有特技 0..10 仅对真正 Boss 虎面兄弟（`charId == 52 || charId == 53 || bossType >= 3`）生效，防止普通格斗家/马歇尔流派被错误赋予特技 9（ジャンプエルボー / Action 152）；
   - `CpuBrain.hx` 清理 `hasJumpSkill` 与 `canDistantJump` 中的特技 9 判定。
2. **柴田骑乘与快速踩踏上骑手感优化**（后由 C L11537 收回：仅下键 + 44/45 重叠上骑，左右走动不上骑）：
3. **落地 A/B 提前输入缓冲与取消窗口扩展**：
   - `PlayerInput.hx` 扩展 `aBufferTicks` 与 `bBufferTicks` 至 8 ticks（约 133ms），`recentA/recentB` 饱和窗口延至 6 ticks；
   - `Fighter.hx` 优化 Action 13（`HIT2` 落地硬直）：将方向键取消移动的门槛从 `animTick >= 2` 推迟至 `animTick >= 5`，使角色在落地硬直 tick 1..4 内即使按住方向键也不会被截断为行走，大幅提升落地必杀技的输入容错。
4. **高台敌人 CPU 寻路与跳跃判定**：
   - `CpuBrain.hx` 增加高台高度差识别：当目标处于高台（`target.wz < f.wz - 300`）时，CPU 在水平距离 15~120px 范围内主动激活满跳（`holdABLeft = 8`）；
   - 修复 `holdABLeft` 起跳帧逻辑：在起跳瞬间同步置位 `inp.pressedA = inp.pressedB = true`，确保满足 `tryJump` 的边沿检测条件，使 CPU 能够顺利起跳跃上擂台等高台。
5. **场景 12 工厂随机躲避球发射与越界飞行修复**：
   - `BattleScene.hx` 在场景装载回调中全局注入 `battle.stage = stage`，确保对战与练习模式正常激活 `stage.stageId == 12` 判定；
   - `WeaponEnt.hx` 在 `case FLY` 与 `case ROLL` 状态机中为工厂躲避球（`isFactoryBall`）增加越界豁免，允许其从屏幕左外侧（`x = -1200`）顺利飞入屏幕，穿过全场后才在对侧出界销毁。
6. **终局胜负结算 5 秒假死卡顿根除**：
   - `Battle.hx` 在 `checkFinish()` 中增加 `!victoryPending` 门控：仅在决出胜负首帧重置场上角色为 `IDLE` 并锁输入；
   - 彻底避免后续每 tick 重复打断胜者动作将其打回 `IDLE`，使胜者顺畅切入 Action 81，在 40~50 ticks 内迅速完成定格并平滑结算。
7. **全 56 角色技能对照与审计**：
   - 编写 `check_skills.js` 遍历 `KD/CharData.txt` 全部 56 个角色的必杀技配置；
   - 梳理出 49 种在用主动技与 7 种被动技，以及 23 种未分配特技（自创/升级可用），全部技能与 C 代码分派状态完成精准对齐。
- 验证：`BatchFixTest.hx` 扩充测试用例至 39 项端到端场景断言，包含 94 项检测，**94/94 全部 100% PASS ✓**；通过 CDP 无头自动化测试（`tools/cdpdbg.mjs`）验证全部通过，无 JS 运行时异常。

### 同队合体绝招（Action 82 & 85）、必杀技专属音效全映射、骑乘层叠遮挡根治（2026-09 第六轮）
1. **同队合体技机制还原（sub_465E7E, Action 82 COMBINE_WAIT & Action 85 COMBINE_ATTACK）**：
   - `Battle.hx` 实现 `findCombinePartner(f)`（严格还原 `sub_465E7E` L51316-51403）：同队地面存活未被抓未持武器、相向走动、间距 `800..1600`（8..16px）、`|dy| <= 500`、`|dz| <= 800`；
   - `Fighter.hx` 增加 `partnerTarget` 与 `isCombineLeader` 字段，行走靠近同伴时双方双向锁定切入 Action 82 握手对立待机（F29）；
   - Action 82 按 A 键（拳树 L11212-11228）触发 Action 85 合体攻击，按 B 键（踢树 L11625-11631）解除配对反向跳开；
   - Action 85（sub_426990 L28304-28621）tick 1..60 每 4 ticks 换位瞬移（`velX = ±700`、镜像翻转、播放 `Teleport` 音效）；tick 61 冲天起飞（`velZ = -1200, gravity = 30, airborne = true`），根据流派分别播放 `Special19 / Special20 / Special08 / Special04`；升空后自动追踪逼近最近敌人，具有全身 32×32 判定盒与强力伤害击飞。
2. **必杀技专属音效映射与 Karaburi 误播根治**：
   - `Fighter.hx` 新增 `hasCustomAttackSe(aid)`：包含 146/147/149/150/154/155/156/158/164/200/82/85/162/163 等必杀技，在 `attack(aid)` 中豁免默认的 `Karaburi` 挥空音效；
   - `applyStrikeEntry` 完整映射各技能音效：154/149/147/150 播放 `Special01`、146/155 播放 `Special04`、156 按流派播放 `Special20/08/04/19`、158 播放 `Explosion01`、164 播放 `Special06`、200 修正为 `Teleport`（更正旧代码中的 Down02 误写）。
3. **骑乘层叠渲染遮挡修复（BattleScene.hx）**：
   - 原版定点世界坐标与地面 Y 轴以 100 单位 = 1px；此前 `sortY -= 50` 仅相当于 0.5 像素偏移，导致近距下被骑乘者因微小 Y 差遮挡骑乘者；
   - 将层叠偏移量更正为 `±10000`（等价 100 像素），确保骑乘者绝对位于上层，被骑乘者绝对位于下层。
4. **CPU AI 合体技协同与响应**：
   - `CpuBrain.hx` 增加对队友 Action 82 合体待机的感知识别：同队同伴进入 Action 82 时，CPU 主动接近并面向同伴触发合体待机；
   - CPU 处于 Action 82 待机时，在 `animTick >= 10` 后主动按下 A 键发动合体绝招。
- 验证：`BatchFixTest.hx` 扩充测试用例 41~45 项综合断言，包含 125 项机制检测，**125/125 全部 100% PASS ✓**；`AutoTest` 4000 tick 闭环通过；Chrome CDP 无头自动化测试零报错。

### 同队举起/抱住邀请链（Select+A/B/C → sub_46622B，2026-09）
- **勘误**：82 不是肩车。走动 82 仍是 F29 握手抱住；头顶举起是 +292 胶合（z−2400），由 Select+A 邀请 CPU mode 6 走近后挂上。
- `Fighter.tick` Select+ABC 在 `UseCombineMove` 下除气球外调用 `Battle.inviteCombine`（`sub_46622B`）：只邀同队 CPU，写 128..133 与 AI mode 6/7/8。
- 举起：`startCombineLift` 复用 `holdPartner`/`carriedBy`；投出同队走 AID 84（`COMBINE_FLY`）追踪飞踢，32×32 判定，`friendlyFire` 关不伤队友。
- 抱住：CPU mode 7 走进 8..16px → 既有 82；跟随者身前 14px、同高。82+A→85。Select+C 在已结对时解散 82 或 +292。
- `comboMove==false` 时邀请不写 mode、不结对；走动 82 仍受 `findCombinePartner` 门控。
- 测试：`StatePhysicsTest.testCombineInviteModes` + `BatchFixTest` 79。

### 被动特技全量审计、队友阵亡 ALL Up!! 增幅、系统 SE 60 槽全表映射（2026-09 第七轮）
1. **被动特技 0x82（130 ねっけつこうは / 热血硬派）队友阵亡永久属性增幅还原**：
   - 对照 C 代码 `sub_467E7D` L52342-52353 与 `sub_42511B` L24436-24481；
   - 在 `Battle.hx:onFighterGone(f)` 中实现：当同队队友阵亡进入消滅状态（AID 80 `DEAD_GONE` tick==1）时，存活的特技 0x82 持有者获得永久属性成长：
     - 拳、腿、投、武器、武投 属性永久增加 `(10 + 25 * stat / 100)`；
     - 防御、敏捷、跳力 属性永久增加 `(10 + 25 * stat / 100) / 4`；
   - 生成属主跟随的 `ALL Up!!` 文字气泡（Effect01 消息条 15，向上漂浮 60 ticks），并播放 `LvUp!!` 升级音效（`dword_4B9AD4`）。
2. **被动特技 0x88（136 こうかが２ばい / 道具大师）拾取效果倍增对齐**：
   - 在 `Battle.hx:consumeItem(f, it)` 中确保 1..22 种掉落物增益均受 `v5 = f.hasSkill(0x88) ? 2 : 1` 加成；
   - 修复第 19 类（随机属性 +15）漏乘 `v5` 的疏漏，使持特技 0x88 的角色吃 19 号道具时单项属性增加 30。
3. **系统 SE 60 槽全表映射（sub_43FC18:61495-61554）**：
   - 将原版二进制句柄表 `dword_4B99FC` 至 `dword_4B9AE8` 转换为 60 槽 `SE_TABLE`；
   - `Fighter.hx` 实现 `seNameFor(seNo)`：涵盖 0..59 全部音效（包括 Explosion01、Down02、LvUp!!、Teleport、Bound01..06、Special01..21 等），替代原有局部写死的 switch 映射；
   - 保证静态伤害线（DamageFloor）与各场景机制音效 100% 对齐原版。
4. **蓄力技音效与状态规整**：
   - `Fighter.hx` 修正ためパンチ（Action 92 蓄力态）：起手播放 `Special06`（`dword_4B9A54`），释放（Action 163）播放 `Special07`（`dword_4B9A58`）；
   - オーラパンチ（Action 91 蓄力态）：起手播放 `Special05`（`dword_4B9A50`），释放（Action 162）播放 `Karaburi`（`dword_4B9A08`）；
   - 均注册进 `hasCustomAttackSe`，杜绝被通用挥空音截断。
- 验证：`BatchFixTest.hx` 扩充测试用例 46~48 项综合断言，包含 136 项机制检测，**136/136 全部 100% PASS ✓**；`AutoTest` 4000 tick 闭环全部通过；Chrome CDP 无头自动化测试零报错。

### 规则配置项门控、测试状态隔离治理、全场景机制深度对齐（2026-09 第八轮）
1. **KD.ini 战斗规则配置门控（comboMove / terrainDamage / deathTerrain）对齐**：
   - `Config.hx`：纠正 `comboMove` 默认值为 `true`（原版默认 ON）；
   - `Battle.hx`：在 `findCombinePartner(f)` 中增加 `!Config.comboMove` 退出门控；
   - `Fighter.hx`：在 `applyDamageFloor` 中支持 `Config.terrainDamage`（为 false 时伤害为 0，保留击飞位移与受击换态）；在 `physics` 坠落坑底（`wz > PIT_KO_DEPTH`）中支持 `Config.deathTerrain`（为 false 时扣属性并在安全地块上方重生而不判定死亡出局）。
2. **测试状态隔离与全局输入锁治理（BatchFixTest.hx）**：
   - 彻底修复 `checkFinish()` 与 `pinVictory()` 测试断言后残留 `Battle.inputLock = true` 导致后续伤害地面结算等测试静默跳过的隐蔽问题；
   - 在测试 33、39、49 结尾及测试套件末尾严格复位 `Battle.inputLock = false` 与所有 `Config` 静态变量，杜绝测试间全局状态污染。
3. **传送带与武器环境推力逆向勘正**：
   - 深入逆向 `sub_495368` 武器物理循环，确认原版地块推力 `vx/vy`（`sub_426110 / sub_426130`）仅对斗士生效，掉落地面的武器只受斜坡坡度（`slope`）重力顺坡推力，不受传送带与流水推力；更新逆向规范。
4. **全量自动化验证套件闭环**：
   - `BatchFixTest.hx` 扩展至 50 项综合测试用例，涵盖 143 项端到端断言，**143/143 100% 全部 PASS ✓**；
   - `AutoTest.hx`（1v1 与 8 人七面楚歌模式）、`WeaponFlowTest.hx`、`StatePhysicsTest.hx` 全部 100% PASS，0 运行时报错。

### 场景数据读取、机关物件空间投影与人体大炮发射机制深度对齐（2026-09 第九轮）
1. **Stage03 地洞物件（`*ANA`）偏下 40px 露出黑洞根因与修复（`StageView.hx`）**：
   - 原版 `Stage03_Obj.txt` 声明：`2, 456, 16, 40, *ANA, 0, -40,`，第 6、7 列分别为 `dx = 0, dy = -40`；
   - 对照 IDA `sub_48D421:69407-69420` 空间渲染公式：`ScreenY = +144(dy) + BaseOffsetY + Y/100 - Z/100`；
   - 复刻旧代码仅计算了 `anchorY() + inst.y - inst.z`（120 + 16 - 40 = 96），漏算了 `dy` 偏移，导致 40×40 贴图落在 `Y = 96..136`，完全露出了 `Stage03.bmp` 在 `Y = 56..96` 的黑色大洞，且错误遮挡了下方的正常墙体；
   - `StageView.hx` 在计算 `sp.x` 与 `sp.y` 时叠加 `inst.extra[0]` (dx) 与 `inst.extra[1]` (dy)，修正后 `ScreenY = 120 + 16 - 40 - 40 = 56px`，贴图跨度精确落在 `56..96px`，实现像素级完美覆盖。
2. **人体大炮（#ETCDATA）发射朝向反向与撞墙击倒根因与修复（`Battle.hx` / `StageData.hx` / `Fighter.hx`）**：
   - 原版 IDA `sub_486B0E:67074-67103` 解析与 `sub_41D580:20693-20707` 触发逻辑表明：Token 4 为 `flightAction`（`v20` 存入 +13 偏移；1 对应 Action 140 人体炮弹平抛，2 对应 Action 141 弹跳飞行），Token 5 为 `dir`（`v19` 存入 +12 偏移；C 判式 `*(v3+12)==1`：1 为朝右，其余如 -1 为朝左 `facing = -1`）；
   - 复刻旧版在解析时颠倒了 Token 4 与 Token 5，导致大炮被错误赋予 `facing = 1`（朝右），且动作被误设为 Action 35（`Aids.LAUNCH` 吹飞受击态）；由于大炮发射点位于右侧边缘（$X=415\text{px}$，场景宽 496px），向右发射导致角色在 1 tick 内直接撞入右侧立面墙触发撞墙击倒；
   - `StageData.hx` 纠正 Token 4/5 映射（`flightAction = 1, dir = -1`）；
   - `Aids.hx` 注册 Action 140 `CANNON_FLIGHT` 与 141 `CANNON_FLIGHT2`；
   - `Battle.hx:tickStageEtcData()` 对齐发射朝向（朝左 `facing = -1`）与 Action 140 人体大炮飞行动作；
   - `Fighter.hx` 在 `attackBox()` 中为 Action 140 挂接飞行碰撞判定，在 `landDispatch()` 中将其接入落地缓冲（Action 13 `HIT2`），确保角色以人体炮弹姿态穿过战场并平稳落地；
   - **轨迹勘误（2026-10 复核 `sub_426990` case 0x8C/0x8D）**：旧实现 140/141 均为近似抛物线参数（±850/-100/25 与 ±600/-200/30）并附加 `invuln=30` 发射保护——`BattleScene` 对 `invuln>0` 隔帧跳绘产生闪烁。原版 Action 140 = 抛物线（velX=±450, velZ=-350, gravity=30, 无 X 减速）；Action 141 = **水平减速直线**（velX=±600, decX=-velX/90, velZ=0, gravity=0），物理层跳过全部地面判定（`integrateZ` 早退等价 LABEL_654, 17321），`tick==40` → Action 12（仅清 decel，残速由地面摩擦滑停）。触发时对齐原版 `sub_41D580:20708-20720`：`resetMotion()` 全清速度字段 + `invuln=0`（+176/+177=0，不闪不无敌）。`SeqTable.transitionTick` 对 140/141 返回 -1（140 由落地分派结束、141 由 tickState tick40 内联退出），`tickState` 增加 140/141 专用分支避免被默认 16t 出口截断。
3. **综合验证**：
   - `BatchFixTest.hx` 扩充测试用例 51~56 项，包含 160 项机制检测，**160/160 全部 100% PASS ✓**；
   - 实机仿真跟踪确认斗士自 $X=41500$ 飞越至 $X=21950$ 平台，以 Action 140 飞行动作划出优美抛物线并在 30 ticks 时转入 Action 3 站立，不再撞墙击倒；
   - 抓取实机渲染截图 `_screenshots/stage03_hole_fixed.png` 经像素分析确认 $Y=56..96\text{px}$ 的地洞已被完整覆盖，接缝完全吻合。

### 大炮坑洞双列判定与场景 12/13 Obj 动画显示机制深度对齐（2026-09 第十轮）
1. **大炮坑洞双列判定根因与修复（`Battle.hx`）**：
   - 原版 IDA `KD.exe.c:67323-67328`（`sub_488EAC`，大炮触发匹配）：
     `v5 = *(this + 3 * i + 358) - a2; if ( (!v5 || v5 == -1) && *(this + 3 * i + 359) == a3 ) break;`
   - 原版触发条件为 `(!v5 || v5 == -1)`，即当 `a2 == trig.tx` 或者 `a2 == trig.tx + 1` 时均命中触发；
   - 在 `Stage03.dat` 中，落穴瓦片（`terrain == 10`）在 `cy = 1` 行横跨了两列（`cx = 59` 与 `cx = 60`）；此前代码仅判断 `tx == trig.tx`，漏掉了右半格 60，导致掉入右侧必须往左走才能发射；
   - 修复：更新为 `var v5 = trig.tx - tx; if( (v5 == 0 || v5 == -1) && ty == trig.ty )`，掉入 59 或 60 均即刻发射。
2. **`#MOVE` 字节码指令解析器重构（`StageData.hx`）**：
   - 规范 Opcode 1（图案+持续帧）提取，过滤 Opcode 24（变量运算）、40/41（地形设置）等非绘图指令，杜绝垃圾帧注入；
   - 提取 Opcode 11（GOSUB `11, *TARGET`）与 Opcode 17（GOTO `17, *TARGET`），建立子动画别名表 `animAliases: Map<String, String>`；
   - 提取 Opcode 12（FLIP `12, ..., 3`），建立镜像翻转标志表 `animFlips: Map<String, Bool>`。
3. **场景 13 熔岩池、电网与地火爆发动画系统（`StageView.hx`）**：
   - `*LAVA_L` 与 `*LAVA_R` 通过别名自动展开为 `*LAVA_ANIME`（图案 15, 16, 17，27/27/26t 循环），渲染真正的 40×88 熔岩贴图；右侧 `*LAVA_R` 配合 `scaleX = -1` 进行水平翻转；
   - `*LEFT1` 与 `*RIGHT1` 展开为 `*UD_ANIME`（8×84 柱状图案 0, 1, 2）；`*LEFT2` 与 `*RIGHT2` 展开为 `*D_ANIME`（8×44 图案 6, 7, 8）；`*RIGHT*` 精灵应用镜像翻转；
   - `*FIRE`（4 道地火柱）：每 150 ticks 在左侧（$X=168$）与右侧（$X=280$）交替喷发，播放专属 `Sound\Fire.wav`，展开 `*FIRE_A`（16×32 图案 18..23，3/3/4/4/6/6t 帧序列），非喷发期保持隐藏。
4. **场景 12 工厂躲避球专属动画与开局杂球消除（`StageView.hx` / `BattleScene.hx`）**：
   - 消除开局杂球：战斗开局准备期及无活跃球时，`*BALL` 与 `*DUMMY` 精灵严格隐形，彻底杜绝左上角 (0, 0) 残留杂球；
   - 实体与动画联动：`StageView` 实时同步 `Battle` 中的活跃 `isFactoryBall` 实体，渲染 `Stage12_Obj.bmp` 专有的 24×24 变色闪烁自旋动画：
     - `specialShoot == 1`（普通球）：`*BALLLOOP1`（图案 2，每 4 帧水平翻转、每 8 帧垂直翻转自旋）；
     - `specialShoot == 2`（贯通球）：`*BALLLOOP2`（图案 5, 12, 19 高频闪烁）；
     - `specialShoot == 3`（坚果球）：`*BALLLOOP3`（图案 4, 11, 18 变形闪烁）；
     - `specialShoot == 4`（波浪球）：`*BALLLOOP4`（图案 2, 9, 16 闪烁，`*DUMMY` 精灵激活跟随产生残影）；
     - `specialShoot == 5`（压缩球）：`*BALLLOOP5`（图案 1, 10, 14 压扁闪烁）；
   - 在 `BattleScene.hx` 中屏蔽通用武器层对 Stage 12 工厂球的重复绘制，统一由 `StageView` 专用 24×24 精灵呈现。
5. **综合验证**：
   - `BatchFixTest.hx` 扩充测试用例至 58 项，包含 171 项机制检测，**171/171 全部 100% PASS ✓**；
   - `AutoTest` 4000 ticks 战斗闭环通过，0 运行时报错；
   - 实机 Chrome 捕获 `_screenshots/stage13_fixed.png` 与 `_screenshots/stage12_ball.png` 经视觉与像素分析确认渲染完美还原。

### 5.6 关卡机关脚本虚拟机 (Stage Script VM, Opcode 1..42/255) 与判定盒修复 (2026-09-13)

1. **精灵清理逻辑与索引空洞修复（`StageView.hx`）**：
   - 彻底删除 `for( i in used...total ) objSprites[i].visible = false;`，改为单体实例自主管理可见性，并仅隐藏超出实例总数的精灵池对象（`for( i in total...objSprites.length )`）；
   - 根除 Stage 13 中因 `*MAIN_L`、`*MAIN_R`、`*FIRE_MAIN` 三大控制物件隐藏造成的索引空洞误隐藏末尾火柱与右侧物件的重大 P1 缺陷。
2. **机关脚本虚拟机实现（`StageVm.hx` & `StageData.hx`）**：
   - 严格对齐 IDA `sub_48DD3C:68388-69179` 状态机分发器与 `sub_48CD23:69331` 单体步进；
   - 支持 Opcode 11 限时子程序调用与超时倒计时（`loopTimer` 到期置 `loopCounter = 0; pc = returnPC + 1; waitTicks = 0`），完美还原 Stage 13 熔岩推进 2320 ticks 与回退 1840 ticks；
   - 支持 Opcode 22（随机数 `rand() % param`）与 Opcode 24 变量运算（`=, +=, -=, *=, /=, %=`）；
   - 支持 Opcode 25（`*LABEL` 脚本重定向）与 Opcode 26（目标对象物理坐标同步）；
   - 支持 Opcode 40/41 选区与地图瓦片动态修改（`prop == 11` 动态写入溶岩伤害地块 `terrainType = 12` 与恢复通常地块 `1`）；
   - 支持 Opcode 255 返回/循环回绕。
3. **机关攻击判定盒与战斗碰撞接入（`Battle.hx`）**：
   - 完整解析 Opcode 42（`subCmd == 0` 开启/关闭判定盒、`subCmd == 1` 配置命中类型与冷却、`subCmd == 3` 配置基础伤害 14 点）；
   - 在 `Battle.tickBattle()` 中接入 `tickStageAttackBoxes()`：
     - 物理纵深检查：`f.wy >= oy + box.z1 * 100 && f.wy <= oy + box.z2 * 100`；
     - 投影面 AABB 重叠相交：以斗士 `-wz - 4800 .. -wz` 为垂直受击高度，与机关高度盒重合触发命中；
     - 命中结算：扣除 14 点生命值，进入 `Aids.HIT_BEND` 硬直动作，播放 `Sound\Hit02.wav`，并对受击斗士写入 120 帧专属冷却时间。
4. **全量自动化与实机验证**：
   - `BatchFixTest.hx` 扩充测试 59（VM 指令集与地形变更）、60（Opcode 42 伤害与冷却）、61（精灵空洞清理），共 187 项测试，**187/187 全部 100% PASS ✓**；
   - 实机浏览器运行 `stageId=13`：`totalSprites = 59, visibleCount = 52`，四道火柱与熔岩池全部正常呈现，实机截图已保存至 `_screenshots/stage13_vm_complete.png`。

### 5.7 场景 12 躲避球弹道与层级排序 / 场景 13 熔岩判定跟随与火柱喷发修复 (2026-09-13)

1. **场景 13 熔岩伤害判定动态跟随（`StageVm.hx` & `StageMap.hx`）**：
   - 深入逆向 Stage 13 `#MOVE` 脚本中 Opcode 41 的瓦片修改：
     - `prop == 10`：推进时动态赋予瓦片 `cell.damageFloorId = 1`（或 `2`），回退时清零恢复为 `0`；
     - `prop == 6`：推进时动态赋予瓦片 `cell.drawOmit = 4`（熔岩掩盖小腿下部），回退时恢复为 `0`；
   - 彻底修复此前熔岩动画推进后地面伤害判定未跟随生效的严重脱节缺陷。通过 `map.damageFloorAt()` 完美结算内嵌 10 点熔岩灼烧伤害与落地音效。
2. **场景 13 喷火时序、频率、坐标与判定盒修复（`StageVm.hx`, `StageView.hx`, `Battle.hx`）**：
   - **喷火频率卡死根因消除**：此前在 `StageVm.hx` 的 Opcode 25（`25, -1, targetId, *FIRE_A`）中错误覆写了 `other.initialPC = tgtPC`，导致火柱播放完遇 255 时进入死循环而无法返回 `*FIRE` 标签（`1, -1, -1`）休眠。已移除 `initialPC` 覆写，使其严格遵照原版以 `*FIRE_MAIN` 控制前沿步进，4 道火柱按时序依次唤醒和休眠；
   - **火柱偏低 32px 陷地根因消除**：`Stage13_Obj.txt` 中 `*FIRE, 12, -8, -32, 0`，Opcode 12 的 `dx=-8, dy=-32` 此前被忽略。在 `StageObjRuntime` 增加 `dx/dy` 支持，并在 `StageView.hx` 优先应用 `vmObj.dx/vmObj.dy`，火柱向上抬升 32px，完全贴合地面喷发；
   - **受击高度盒与翻滚初速对齐**：修正受击高度盒为 `f.wz - 4800 .. f.wz`，跳跃斗士可自上空掠过；受击斗士切入 `Aids.ROLL1`（Action 20 着火翻滚），初速 `velX = dir * 300`, `velZ = -550`, `gravity = 30`，播放火焰受击音效。
3. **场景 12 躲避球层级排序与遮挡修复（`BattleScene.hx`）**：
   - 此前场景 12 前景工厂球读取初始静态 `inst.y = -20`（深度永远位于屏幕最顶端/最底端）；
   - 修复为读取活跃工厂球物理实时坐标 `realY = w.y + 10`（DUMMY 为 `w.y + 5`）参与 2.5D 深度 Y-sorting，彻底解决被场景地面投掷物错误遮挡的图层穿透缺陷。
4. **场景 12 动画与 5 大特技球真实弹道系统（`StageView.hx`, `Battle.hx`, `WeaponEnt.hx`）**：
   - **自旋动画**：修复普通球（`specialShoot == 1`）每 4 ticks 顺时针自旋四象限状态机 `[(1,1), (-1,1), (-1,-1), (1,-1)]`；
   - **真实弹道方程**（严格对照 `Stage12_Obj.txt:146-224`）：
     - `SHOOT1`：普通直球，$vx = \pm 500, vy = 0, vz = 0, dmg = 50$，撞击人体衰减反弹；
     - `SHOOT2`：贯通闪光球，$vx = \pm 650, vy = 0, vz = 0, dmg = 50, piercing = true$；
     - `SHOOT3`：坚果重球，高空出生 $z = -9200, vx = \pm 750, vz = -(1..10)\times 30, az = 30$，高空自由落体砸击；
     - `SHOOT4`：圆环波浪球，贴地 $z = -1200, y = 5600, vx = 150 \times dirS, ax = 30 \times dirS, vy = \pm 300, ay = \mp 20$；在 `WeaponEnt.hx` 以 15 ticks 为半周期，每 15 ticks 反转 $ax$（向前波浪加速推击），每 30 ticks 反转 $ay$（地面正弦 S 型蛇行回旋），$piercing = true$；
     - `SHOOT5`：超重压缩球，高空出生 $z = -9200, vx = \pm 500, vz = -(1..10)\times 30, az = 30, dmg = 150, hitType = 11$（强压重击）。
5. **综合验证与实机测试**：
   - `BatchFixTest.hx` 扩充测试 62（熔岩动态伤害地面）、63（5 种特技球弹道与 S 型波浪回旋）、64（工厂球物理 Y 排序）、65（火柱 Action 20 受击与高度盒判定），共计 205 项全流程检测，**205/205 全部 100% PASS ✓**；
   - `AutoTest` 4000 ticks 自动化闭环通过，0 JS 异常；
   - Chrome 实机捕获 `_screenshots/stage12_dodgeball_fixed.png` 与 `_screenshots/stage13_lava_fire_fixed.png` 经视觉检验确认左上角杂球已彻底清除，熔岩与机关贴图渲染正常。

### 武器投掷初速 clamp 顺序 / 落地可拾 / hitType 反应（对照 C L72129-72149 / LABEL_203）

- `WeaponEnt.throwFrom` 默认支：`spd = 2*wtVal()+320` → min 440 → 再 `+|holder.velX|` → max 1000（此前把 velX 加在下限前，低 wt 时小跑动被 440 地板吞掉）。地面 default `vz=0,az=0`；空中 `vz=+|vx|/2, az=0`。type 2/3/8/9/10/13 弧线与地面定向球（`track` 且非空中，速 160 / `vy=0` / `vz<=0`）未改。
- 命中反应走 `+194 hitType`（投掷/打飞=0 轻受击，定向投/爆炸=3 击飞），不用 `+195 kType`。地形反弹 `knockBounce` ×−1/2，斗士命中再 `/2` 净 ×−1/4。非炸弹经真实 `Battle.throwWeapon` 后弹跳停转躺地，保持可拾。
- 回归：`WeaponFlowTest` clamp / defaultLand / bounce / catch / hitReact；`BatchFixTest` 第 9 组改为低 wt + `velX=100` 区分旧公式（不再用 `|vx|>=800 && velX=500` 对 820 与 940 都过的松断言）。

### CPU AI 武器意图 / 持械出招 / 远距 10% 冲刺 / 邀请 / 坑格反向（对照 `sub_4181B5`）

- `CpuBrain.hx`：模式 3 捡躺地武器（type-12 仅 `0x85`；持械/持人跳过；≤7 格起 `aDown` 并继续走，直到 `|dx|≤800` 拾取扫描内才停步；避免 56px 冻步出拳）；持械走人类同一 A/B 树不丢械改捡；远距 `|Δx|>128` 或 `|Δy|>44` 以 C 的 ~10%/tick 发动 A+B 相位 1=3 / 2=8；走近抓投 A+C 窗 `400≤|Δx|<1600`；**合体邀请改 redecide 节拍（2026-10）**：`combineCd`（=C +132）归零掷 10% 并重置 `150+Rnd.n(300)`，门 `canCombineInvite()`=体格∉{2,3}+comboMove 且 mode∉{2,4}+≥1 存活同队 CPU 同伴（sub_4666C5）+空手/未举/未被举/未持人——旧 ~10%/tick 逐 tick 掷过频 30-75×；前进一格 `isPitCell` 则反向推杆。
- **合体找人防抖（2026-10）**：mode6 接近到 ≤16px 即停横移（旧版条件未齐时持续推杆挤过同伴 → dx 变号逐 tick 换向）；mode7 800 下界改 750/1100 滞回（单边界在 8px 窗下沿往复抖动）；Δy 死区 5→500（字段是世界单位非像素）；队友 82 应答块到位只面向站立（旧按面朝推杆挤过队友）。
- `Fighter.hx`：Select+A/B/C 在 UseCombineMove 下走 +556 邀请链（当 tick 清 A/B），CPU 虚拟 Select 不再被 `brain==null` 门挡掉。`tick` 为 Action 82 补 A→85 / B 取消，否则 CPU 写了 `pressedA` 也消费不到。
- 回归：`StatePhysicsTest.testCpuBrainCAlign` 与 `BatchFixTest` 第 70 组驱动真实 `CpuBrain.tick`/`decide`/`navigate`（非重写脑）。未接寻路网格 / `sub_4244B5` 跳弧 / 模式 7–8 状态机。

### あんますぺしゃる（特技 0x30 → 动作 102/116）

- 踢树 `kickGround`：`hasSkill(0x30)` 且 `bossType==0` 时 `Battle.findAnmaTarget`（`sub_446A62 a3=1`：仅 44/45、44 对向 / 45 同向、身前 margin 800，美铃 0）命中则 `startFaceGrab`，在举起之后、特技 5 的 148 之前。不是 A+C 专用投（0x37→103 过肩摔是另一技）。
- 102：tick1 +242=`kickVal()/25` 压缩；帧 F6 再 212/213；tick 8/14/20/26 Hit02 直扣；≥28 → 3。116：身前 16px，tick≥5 抬 z−4px；+436=(原态≠44)；满 28t 则 +470/=2 回 44/45。`syncHeld` 豁免 116（自管位移）。
- 回归：`BatchFixTest` 第 71 组（ねだち 48/5/0：对向 44 进 102、45 同向、朝向/身后/重叠/46 走 148、无 0x30 不进 102、28t 四段伤害与倒地计时减半）。

### シュート技能 ID 与 A+C 专用投拆分（0x1E/0x32 等）

- `kickThrowVariant`：CharData 整数一对一。空 `0x1E→172 0x32→184 0x34→186 0x3C→189 0x3E→191 0x40→193 0x42→195 0x44→197 0x45→198`；地 `0x1D→171 0x1F→173 0x2C→180 0x31→183 0x33→185 0x3D→190 0x3F→192 0x41→194 0x43→196`；`0x46` 抽这 18 个 AID。禁止 `hasSkill(0x1E)||hasSkill(50)` 这类跨 ID 别名。
- しんいち `{50,51,133}`：空中持械冲刺 B→184、地面→185；A+C 仍 57/59。いちろう `{49,30,133}`：地面 183、空中 172。0x37..0x3B 才是 A+C 103..107。
- 回归：`BatchFixTest` 14/16 与 `StatePhysicsTest.testSkillDispatchFixes` 第 10 组（CharData 50/51/49，真实 `armedKick`/`grab`）。

### シュート投出后武器特效（171..198）

- `WeaponEnt.throwFrom`：按 AID 写 `+71` 闪烁、`+194` 受击类型、`+68` 贯通；171 瞬移到最近敌头上落下；172 进 `RISE`(+12=4) 升空追目标后下砸；183 瞄准 160；195 爬行追踪；198 ±10 乱向。
- `tickShootVariant`（`sub_4967E4` +8）：180 回旋时间线、183 t60 停/t80 再瞄、**185 偶数 tick 叠加投者速度**、189 伤害递增、190 高空冻结后下砸、191 Z 之字形、192/194 螺/蛇、195 步进追踪、196 环、197 随投者、198 周期重 roll。触地 `+8=83` 结束特效。
- type12 帧：173→174、**184 压缩 176/177/175**、**185 178/179**、186→178、193/197/198 变体帧。`+71=1` 经全局 `(tick>>1)%4` 橙循环（非加白）。
- 回归：`WeaponFlowTest.testShootSpecials`（真实 `throwFrom`+`update`）；`BatchFixTest` 16 组 185 跟随 velX。

### 踩体 69 入口收回（下键重叠，非左右吸附）

- `handleGroundInput`：C `v58>0` 才 `findClimbTarget`；纯左右 `dx` 不上骑。`findClimbTarget` 仅 44/45，`|dx|<6px`。
- 69 态按上键清 `mountTarget`/`steppedBy` → 行走 6（C L10917-10923），避免吸附无法脱身。
- 回归：`BatchFixTest` 左右不进 69、下键进 69、上键退出；`DeathDownProbe` 下键上骑。

### 马赫拳II (182) 持械变体补齐（0x2F+拳扣，C 35127-35219）

- 根因：182 只建了徒手 TY0..3 梯（spec01 流派库），持拳扣出招仍播空手连打帧。武器系统落地后按 C 哨兵块持械支补齐：`SeqTable` 新增泛用槽 (ty=-1) 持械 SeqDef `194×2→195/196/195/196→208→209→210→211` 全程基础库 (SO0)；`resolveFrame` 持械时 variant=100 命中 (与 134/145 同法)。
- `Fighter.tickState` 182 持械支：SE Karaburi tick 2/8/14 (`(t-2)%6==0`，35202)、退 ≥32 → air?50:3 (35205-35215)；徒手支退出修正为 air?50:4 (35112-35122，旧 `transitionNext` 恒 IDLE 系 35280 指令抓投误植残留)。
- `Battle.attackPower`：持械 tick1 拳×威力词/200 (+空中拳×跳力/200，34741-34755)，tick17 终结拳×威力词/150 (35192-35196)；`isMemsetTick` 持械窗 {4,10,17} (35127)；`hitType` 持械 +248=0 相位自 tick17 (35159)。
- 回归：`DeathDownProbe` 10b 持拳扣按 A → 182 (非 142)、帧梯逐 tick、3 次命中、退 SA=3；徒手 182 三项不回归。

## 场景7 滚木桥落地判定补齐：Opcode 2 单格重推导（Stage07 MARUTA，C sub_45612D/sub_488FA2，2026-09）

- 现象：滚木区走上去直接踩刺。根因：Stage07 是全游戏唯一用 `#MOVE` **Opcode 2** 的关卡（84 行），VM 里无 case 2（`default: pc++` 跳过），滚木脚印格 `(15..31, 行3-4)`（v0 原始地形 14 = 伤害线 5 刺、height 0）永远保持初始态。
- C 语义（2026-09 核实，formats.md 旧记「镜头特效」勘误）：Opcode 2 = `2, col, row, rawTerrain, height, slope` 单格重推导写回（`sub_48A94C` case 2u 68403-68410 → `sub_45612D` 44929 置 Stage+16400 脏 → `sub_488FA2` 67345-67437，20B/格）。`rawTerrain >= 0` 整组重置再按 v0 同套推导覆盖；`height/slope` 仅 ≠ -1 时写；越界整体跳过。
- 滚木机制：8 根 `*MARUTA1..8` 静止不滚动、按 16t 相位错开闪烁（256t 循环，patIndex=-1 隐形）；可见相写 `(0,6,-1)` = terrain 0 + 清伤害线 + height 6（站上 24px 格面），隐身相写 `(14,0,-1)` = 装回伤害线 5 + height 0。
- 实现：`StageVm.interpret` 新增 case 2 → `StageMap.rewriteCell`（忠实移植 sub_488FA2 推导分支：2/3/4/9/14/15→伤害线、7/8→传送带 vx、11/12→terrain 11+drawOmit 8+flags 类别/bit3、13→摩擦 90/10，flags bit1-3 重置、其余位保留）；`StageData.deriveHazard` 从 parseMap 抽出共用（rewriteCell 后重算 hazardType）。地形背景为整张 BMP，无需重绘。
- 验证：BatchFix 82（合成格四组写入断言）+ 实盘 `?battle=1&stage=7&readyhold=1` 采样：MARUTA1 pat=1 ↔ 格(29,3)/(30,3) h6/dmg0、pat=-1 ↔ h0/dmg5 随周期翻转；BatchFix 350 项全过、downprobe 仅余预存 flaky 终局项。

## CPU 寻路三轮加固 + 场景6水流/截断勘正（2026-09）

- **相机掩蔽**：斗士每 tick 被钳 `[cameraX+8, cameraX+311]`（Fighter L2804-2810，mode≠4 才钳 CPU），但寻路网格覆盖全图——BFS 首步落相机外会把 CPU 顶在隐形镜头缘上卡死。现 `buildGrid` 时按当前镜头掩蔽目标格，`pathStep` 对相机外目标返回 null；格界滞回（跨入新格 <2px 仍按旧格）防边界首步抖动；奔跑支转向点被冲过也算过头（wpassed）急停。
- **跳失败封禁**：路径驱动起跳（跳链/台阶）落地未离原格邻域 → `pfBan` 封禁 src→hop 有向边 ~240 tick，BFS 改绕行或不可达回退（`markPathJump` 空中不重复登记；地图 `editVersion` 重建清空）。补偿未接的跳弧校验 `sub_4244B5`。
- **贴身死区解冻**：`|Δy|>5` 纵深优先早退原按 raw Δx/Δy 判近身——目标在正上方高台（raw Δx≈0、`dist≤20`）时早退把转向点要求的横移吞掉，CPU 在平台下 IDLE 空转冻结（实测定格 (64,31)）。现早退分支内有活路径仍按转向点 `sToward` 推杆。
- **场景6 武器不随水流（勘正）**：C `sub_495368` 武器物理全程只读地面高+坡度码（坡滑是落地 `+120±3*(slope±1)` 速度注入），从不读格 vx/vy——移除复刻误加的 LIE/贴地滑行 `pushVx/pushVy` 位置推，水流不再带动武器（实盘武器全程静止）。
- **READY 泡水截腿**：`updateDrawOmit` 旧码对 `Aids.READY` 早退清零——C `sub_4126CE` L18005-18015 的 `+208` 按格 drawOmit−高度差每 tick 无条件更新，READY 泡水同样浸 8px；移除豁免（坑格 READY 防坠支独立不受影响）。
- 回归：`BatchFixTest` +5（相机内/外目标、滚相机失效、跳失败封禁+绕行、正上方目标绕行首步横移解冻、水格武器 10 tick 不位移、READY 泡水 drawOmit=8）→ 415/415；实盘 stage7 CPU 从平台下沿转向点绕行上楼、stage6 武器静止。

### CPU 刺坑跨越四轮加固（场景6 冲刺过早/走动过晚/走下刺坑，2026-09）

- **根因三连**：刺坑格 (`damageFloorId>0`) 在寻路网格里被当普通可走格 → BFS 穿坑无跳点，进坑是下落不触发台阶探测（只测抬升）→ 坑内才跳（过晚）；远距 `startDashAttack` 10%/tick 无任何落点校验 → 落点仍属坑内也起跳（过早）。
- **C 侧真相**：`sub_4244B5`（L23995-24011 + 唯一调用 L19566-19579）是**落点格校验**而非轨迹模拟——`+143∧+144` 按住时预测落点 `(pos+vel×airTicks×1.2)/800`（`airTicks=vz0/15`），经 `sub_4773CC`（地面!=1020 && 伤害线==0 && terrain!=7）不可着陆 → 当 tick 清 +143/+144，门控**一切** A+B 源（含空中维持段）。另 C 19559-19562 探针格 rawTerrain 9/14/15 → A+B 满跳（危险地形本身是起跳触发）。
- **实现**：①`buildGrid` 按可着陆判据把 `damageFloorId>0` 格标不可走 → BFS 对刺坑条产生跳链而非穿坑；②`hazardAheadVec` 探前方 4/8px 格 `damageFloorId>=4`（raw 9/14/15 派生值）并入台阶触发 → 坑沿即跳；③`jumpLandsOk`/`cellLandable` 移植落点校验，`tick()` 包装尾统一 veto（含 early-return 分支），各起跳分支前置同门避免否决不白烧冷却；④`evalPendingJump` 落坑（不可走格）也封边。
- **实测**：stage6 CPU 从 x136 走到坑沿 x150 起跳、空中过 x262（z=-92）落对岸——不再走下刺坑循环；回归 +8 → 423/423。

### 水中颜面/头部截断 + 被举者截断清除 + 寻路转向点格轴（2026-09）

- **颜面/头部水面截断**：`emitPart` 早就有 drawOmit 底部裁切，但 `emitHead`（Face.bmp/Head.bmp/CG 颜面合成）直接画整块——泡水角色身体截腿而颜面/头部仍浮在水面上。现 `renderHeadFace` 的 emit 回调透传翻转标志位（1=flipX 2=flipY），`emitHead` 走同款 `cutFromBottom`；截断抽成 `FighterSprite.cropTileBottom(ht, cutPx, fl)`——flipY 瓦片绘制底边=源顶行，`sub` 丢翻转标志须重挂并还原 dx/dy（Heaps `flipY()` 写 dy=−dy−h，原码 `+=height` 归零）。
- **被举者截断清除**：`syncCarried`（sub_417780 头顶 24px 同步）旧码跳地形连 `updateDrawOmit` 都不跑——泡水 drawOmit=8 被举到空中仍截着，卧倒悬空露断面。现签名加 `st`，按头顶新位重算 +208（24px 高于地面 → 自动归 0）。
- **寻路 x同列y异行抖动（根修）**：`pathStep` 回溯从"队列 BFS 首邻格"改为 C `sub_4219B1` 真貌——目标格沿 cost−1 递减回溯，候选=8邻格（反向出口位须通）+跳链来源格，取 |候选−目标|+|候选−自身| 最小者，方向变化记转向点 → **转向点 = 距自身最近的首拐点（直线路径即目标格）**。旧首邻格语义受入队序影响常得水平首步 → x 相近的移动目标只推 x 不走 y → 左右微抖不接近。转向轴改格粒度（C L19151-19159）：`axX=sign(tpCx−srcCx)`、`axY=sign(tpCy−srcCy)`——转向点同列不写 X、同行不写 Y，目标格内 ±3px 抖动不再换向；无路径回退旧 ±5px 死区。探针/跳链/奔跑过头/贴身死区/脱困/道具/武器全支统一吃转向轴。
- **回归**：+8（cropTileBottom 三翻转态、被举者 drawOmit 清 0、x同列y异行仅推 up 不写左右、目标格内移动不左右换向）→ 431/431；旧"高墙目标不起跳"断言勘正为"不朝墙推杆"（回溯后首步=楼梯首阶，起跳上阶为正确行为）。

### CPU 大炮平台来回冲刺 + 贴身死锁（场景7，2026-09）

- **现象**：目标在左上平台时 CPU 在大炮出口平台反复左右冲刺不上坡——多层叠加：①BFS 把大炮触发格 (etcData `trig.tx/tx+1,ty`，sub_41D580 判定带) 当可走格，CPU 可循环"进洞→弹出→再进洞"；②`dashed` 按目标距离 (>40px) 门控，转向点仅 1-2 格也冲刺；③急停到转向列才刹，245 速滑 ~9 格冲出可走区落坑→击倒循环；④同列纵阶跳强制 X 摇杆 → `velX=150*dx` 侧漂出窄台列。
- **修复**：①`buildGrid` 把 etcData 触发格标不可走（跳链仍可跨过）；②`inp.dashed` 改按转向点 X 距离 `runRoom=|tpCx−srcCx|×8`（有路径时目标远≠直道远），武器/道具支同；③`wpassed` 改停止距离早刹——急停 `decX=−velX/30` 指数衰减 → 停止距 ≈ `|v|×0.3px`，距转向列 ≤stopPx 即反向刹（C "奔跑刹车距离参与判断" 同思路）；④`startClimbJump` toward=0 不写 X 摇杆（C 同列 +141=0 原地纵深跳），主接近/道具/武器/脱困支同列首步全传 0；⑤`passed`（目标直线过头）仅 `wp==null` 生效——绕行路径可背向目标，不再误判。
- **附带根修·贴身死锁**：`dist<10` 死区旧码完全不写 facing——斗士越过目标 x 后面朝外卡死（AutoTest 复现：双方 x255/250 互挥 4000 tick 零命中，HEAD 同现）。现 `dist>=4` 仍 `faceToward(toward)`（C 19400 |Δx|<2400 +141=sign → 朝向随目标；不写摇杆无横移乒乓），攻击下一发即接上。
- **回归**：+6（绕墙转向点、高速近转向列急停、低速不刹、近转向 30t 不冲刺、同列纵阶跳不写左右）→ 437/437；实盘 stage7 CPU 从低区 (120,44) 纵跳上斜坡登台直达目标，无来回冲刺。

### かちぬき候补战绩 +8/+10/+11 精确写回 + 资源加载清理（2026-09）

- **+8 下场 HP（C L41248-41258 核实）**：旧记"KO 时减半否则 16"不精确——实为败北态(`GetSchedulerProxy==80`)内部分支：`hp>0 ? hp/2 : 16`（真 KO 下场 16 HP 不是复刻旧码的 1；带残血败北如超时判负→减半），存活原样写回。板凳成员此段零写入（回复在轮间 `sub_470596`，只对未上场者）。复刻 `recordRound` 改 `(dead||hp<=0) ? (hp>0 ? hp>>1 : 16) : hp`。
- **+10/+11 持武继承（C L41260-41270）**：无武器或败北 → 0/0；否则 +10=`武器+72类型+1`、+11=`武器+190威力词`低字节（KO 丢武器）。复刻新增 `KnockoutMember.weaponId/weaponDur`、`buildBattleRoster` 回带槽、`Battle.equipWeapon`（直接生成 HELD 武器挂手，不走拾取动作/音效）、`initWeapons` 重置时保留 HELD 槽（预持装备先于场地布武器生成）。威力按原版 `power & 0xFF` 存储并直接还原，不乘除100。回收在WIN第240tick进行，胜拔仅执行一次且排除回放。
- **资源加载清理**：`Kd.load/loadText` 加 `optional` 参数——`Stage*_Obj.txt` 对场景 1/8/11 本无机关脚本，404 是预期不再打 FAIL；`fail()` 去重（fetch 404 已报 → 上层不再打第二条 null）；`Battle` 工厂投射 `Jump01`→`Jump`（资源表只有 `Jump.wav`，SE 表 2=Jump——两处 stage12 投射音此前从未出声）。
- **回归**：+14（KO→16/败北减半/存活原样/roster HP回带、KO丢武/持武类型+1威力低字节/roster武器回带/无武清零、equipWeapon HELD 直挂/initWeapons 保留预持）→ 451/451。
- **已知 flake**：AutoTest 偶发双方同位 (dx=0,dy=0) 重叠死锁互挥零命中——HEAD 上可复现，与本轮无关；朝向死区 `dist<4` 无 facing 校正是嫌疑点，待定向加固。

### 必杀技 SE 绑定全量勘正 + 贴身同位死锁根修（2026-09）

- **SE 绑定勘正（`sub_426990` 逐 case 逆向核实）**：旧复刻表多处自创/误抄，按 C 硬编码绑定逐项改齐——155→Special02（原 Special04）、156→Special03 固定（原误抄 AID85 的 TY→SE 分派，C 全状态机仅 85 一处 TY 分派）、158→Special02（原 Explosion01）、159/161→Special02（原无）、165→Special08、167→t1 Special09、174 变身→Special17（原 Special08）、177→Special16、204→t2 Special02、205→t2/t40 Special01、206→t10 Special03；157 无 Special 改 t1,4,7… 循环 Tsukitobasi、164 无 Special 改仅 t8 Karaburi、84 飞行中每 6t 循环 Special04。146/147/149/150（及 144/145/151/152）C 侧无任何硬编码 SE——旧版 Special01/04 自创音全移除、留 `hasCustomAttackSe` 登记豁免默认 Karaburi 保持静默（命中反馈走 Hit 系）；新增 159/161/165/167/177/157 入表同理防 attack() 默认 Karaburi 双响。
- **`strikeTickTail` 提取**：专属 case 化会把 AID 路由出 default → 164 丢「前4帧 A+B 跳取消 + t28 计时出口」、205 丢「t80 计时出口」。default 尾（tryDashJumpCancel + 127..130 贴地回收 + SeqTable 计时出口）抽成 `strikeTickTail()`，专属 case 显式调用保持原语义。
- **贴身同位死锁根修**：上轮 `dist>=4` facing 校正留下 `dist<4` 死角——同位重叠 dx=±1 面朝外即 4000t 互挥零命中（AutoTest flake 复现）。但「X 穿过不翻面」断言禁止抖动换向 → dist<4 改**同号持续 ≥2 tick 才 faceToward**（`deadSign/deadSignTicks`）：每 tick 换侧的穿越目标 sign 交替重置不翻，稳态错位 2t 内修正。
- **回归**：+1（同号持续校正面朝）→ 452/452；AutoTest 两轮 121/107 命中正常交互，零命中死锁未再现；logic.md §14.5 音效映射段整体勘正为 C 核实表。

### CPU 倒地起身回避 + 大型武器 state7 地形扫掠（2026-09）

- **CPU 起身回避（48→49）**：根因 = `navigate` 白名单不含 44..47 → 倒地期 `input` 每 tick 清空 → 起身 (48) tick1 的 +436/+440 方向捕获恒读空摇杆 → CPU 永不进 `GETUP_MOVE`。C 的 +141/+142 摇杆寄存器不受倒地冻结，AI 接近向在 tick1 被捕获。`tickInner` 新增 44..47 分支：只写方向不出招——寻路转向点格轴（`pathStep`+`pfSrcCx/Cy`，与主接近同源），无路径回退 ±5px 直线目标向；46/47 起身中同覆盖。效果：起身 tick1 非零方向 → `stateArg0/1` 捕获 → 起身移动 vx=350·arg0/vy=180·arg1 回避。
- **武器 state7 地形扫掠**：C 侧 case7 块首（L74316）即调 `sub_495368`——与 state2/3 **同段**步进扫掠，撞墙/升坎回退格缘 + `sub_494754` state7 支 `vx=-vx` 等速折返（非 generic 减半）。复刻 KNOCK 裸 `x+=vx` 是「无视地块高度穿墙」根因。修复：KNOCK 接入 `scanTerrainX`（反弹支内按 `state==KNOCK` 分流 `vx=-vx`，FLY/ROLL 仍走 `knockBounce` 减半支）；崖缘补「新格地面低于武器 ≥8px → +172=1 转抛」（L73322 离檐支，与 groundRoll 同式——旧码 `z=-gk` 瞬吸上下高差地形）；`gk<0` 坑保险改 `gp==PIT` 精确（墙格不再误躺地）；摩擦按 C 勘正：**type10 无相位门 ×85%、其余 phase>8 门、停阈 type13 |vx|<10 其余 <50**。
- **`scanTerrainX` 步长勘正**：步数 `|dx|/800` 向下取整 → |dx|∈(8,16)px 单步跳过中间格**穿墙**（state7 vx≤2000 常态命中）。C 为 8px 定步 → 改 `ceil` 保证每步 ≤8px，FLY/ROLL 同受益。
- **回归**：+13（倒地期写左/不出招、48 tick1 分派 49、+436=-1、49 落定、>10t 回 IDLE；state7 撞墙格缘 95px+vx 全反+仍滑行、台缘转抛 +172/az30、phase≤8 不衰减、phase>8 ×90%、type13 停阈<10 躺地）→ 465/465；STATEPHYS 全绿、AutoTest 闭环 PASS。logic.md 扫掠覆盖面/state7 摩擦/重抛三处勘正。

### 合体技 QTE 时窗 + 投技掉武器 + 落地卡跳根修（2026-09）

- **投技不掉武器**：C `sub_41B990` 受害写点末行统一 `sub_41F6DE` 掉武器——复刻 `commitState` 掉武器清单只覆盖 57/59/60，9 个技能投受害态（含 KUBIKARI_AIR）全漏。补齐全部直接投受害 AID；`grab()` 持械→`punchAttack` 发起侧门保留（C 同语义）。
- **模式1落地卡跳跃动画**：`dragTo` 给投技受害写 `conMask=7`，受害先释放时无清除 → `landDispatch` default 落地 `conMask!=0→return` 永久卡 aid7/8（airborne=false、velZ=0、跳跃帧 animTick 无限涨）。修：约束门加 `heldBy!=null`（脱持即清死掩码续走 HIT2）；各释放/受击释放链（59/60 释放、hurtFull 脱持、releaseThrow 顶部）补 `conMask=0` 纵深防御；aid60 `heldBy==null` 出口放宽到 sa2=1 贴地态。
- **合体 QTE 时窗条（原无→实装）**：C 气场特效槽（`sub_4211F5` 建/`sub_43EF86` 相位 0..400 三角波/步进 `15+5×(合体计数/3)`/`sub_43F0C8` 命中窗 [130,270]）。复刻：`combineAura/combineAuraDir/combineAuraStep/combineCount` 字段，82 入场仅领队建槽（相位独立推进不受冻结门）、举中挣脱 48 同链建槽；BattleScene 斗士屏位 +(-20,+2) 绘 40×8 条 + 8×8 游标（相位/10−4），窗内高亮+游标变色。
- **82 按 A 成败分支**：窗内→双方 85（按下者领队）；窗外→`mountCombinePartner` 落普通投技配对 57/59（grab258=0、boss/技能投替换同 grab() 链——失败即把队友当普通投扔出，非无事发生）。B 取消按 C 改「仅按键者虚拟双键后跳、伙伴原地回 3」（旧码双方齐跳）。
- **84 追踪飞踢全量重写**：发射 `setState`（原 `setStateHard` 绕过 onEnterState）；入场 tick1 全重写 vz=+400 下坠/g=0/+325++/`pickCombineTarget` 随机敌（排除 combineTargetMark 标记者）；追踪 X 主轴 ±300/Y ±60 千分比副轴；tick≥6 z 追踪复升空；**落地不退出**（+436 式保持，z 追踪决定再升空）；出口 tick≥300‖目标空‖目标 AID80 → air?51:12；发射时窗门外落普通人体弹 169 而非技能鱼雷 178。
- **85 合体绝招全量重写**：入场 +177=1 全程无敌/+325++/仅领队 t1 Sliding+±700 前冲；1..60 蓄力段 ph∈{4,5}→+176 隐身闪烁（旧 Teleport 循环音移除，C 无）；t61 双方 −1200/+392 冲天，仅领队 +254=1(dmgMode 防半)/+248 TY→10/7/8/9/6/TY→SE 20/08/04/04/19/+312 随机敌；追踪段领队 X±150/Y±60（旧 ±500/±250 误）、跟随者 +176 隐身精确吸附领队；首落地 +436=1 后启用 z 追踪；**落地不退出**；出口链 +304 破/目标空/tick≥300 → air?51:12（伙伴经自身 +304 门链式退出）；`combineTargetMark` 归还清理补全（出口/超时/目标失效各路径）。伤害：84/85 按 TY 分流派主属性 ×3（旧单一近似）。
- **回归**：+30 → 495/495（投受害掉武器×9、残留 conMask 落地续走、84 入场/追踪/落地保持/超时、85 入场无敌/t61 冲天/跟随吸附/出口链/标记归还、气场建槽/相位推进/时窗成败、B 取消仅按键者跳）；STATEPHYS 合体套件全绿；logic.md §14.5 合体段整体重写为 C 核实版（气场 QTE 段新增）。

### 演示 VM 缺口补齐：cmd15-43 全量 + *this±N 标签（2026-09）

- **跳过 opcode 全量实装**（原 `case 26,27,28,33,34,35,36,37,39,40` 跳过 + cmd15/16/20/21/32 参数残缺）：
  - cmd15 → demo+1292 字幕窗使能（0=隐藏+打字机暂停；`dialogOn` 内容标志与可见性分离）
  - cmd16 op0==0 → 系统 SE 槽 `Fighter.seNameFor`（0..59）；op0!=0 → #SOUND 表；op3=音量% 接 `SoundBank.playSe(name,volMul)`（频率%/重用近似忽略）
  - cmd20 arg2 → 幕布颜色（≠0 白幕，StaffRoll `20,x,x,1` 白淡入）
  - cmd21 → +48 渲染种类热切换（`rebuildVisual`：0=EntryPat / 1=CG库 / ≥2=角色合成——charIdx→CharData faceId/headId 合 Face.bmp/Head.bmp，+86 选调色板槽；StaffRoll `21,2/3` 调色板变体合成、DD_EndDemo02 `21,1`）
  - cmd26 → 组坐标同步（同组号 x/y/z 对齐调用者，TigerDemo02 双子）
  - cmd27 → 特效槽 {x,y,type} + 扩散白环近似渲染 ~12t
  - cmd28 → +92 影子开关（椭圆近似，frame=-1 时只画影）
  - cmd29 → +86 调色板槽热切换（换槽触发体图重建）
  - cmd32 → 调色板对象槽单色填充（4952720 段模型：`demoPals` 按 #INIT 声明序注册——CG body→bg→backBmp，CopyPalettes src→dst 克隆；`palVer` 版本号驱动贴图重建；StaffRoll `32,1,5,231,81,0` 红场）
  - cmd33 → 范围命令派发（`execCmd` 抽出复用：`33,first,last[,n]` 对 PUT 区间/组号执行后续 n 行，副作用落目标演员，调用者跳 n 行）
  - cmd34 → 相机X（mode1 `camX=val-160`，mode2 `+=`；职员表滚动/结局推镜恢复）
  - cmd35 → +64/+68 平铺开关（TileGroup 按帧宽/高取模环绕铺屏）
  - cmd36 → +72/+74 视差率（渲染 `camX*parX/100`）
  - cmd37 → +84 叠层存槽；cmd39 → BGM 渐变（dir0 淡出/dir1 淡入 线性调 `bgmChannel.volume`，finish 复位）
  - cmd40-43 → 舞台对象编辑，演示无对象表且脚本零使用 → 保持跳过（注释注明）
- **cmd31 渲染补齐**：有效水平镜像 = +52 XOR +56（旧码 +56/+60 存而不用）；+60 → bit.scaleY=-1/sp.scaleY 垂直翻转。
- **`*this±N` 标签解析**（真 bug 修复）：`pushCmd` 第二遍把 `*this+4` 当标签名解析失败落 0 → StaffRoll `23,v1,1,1,*this+4` 条件成立时跳回 cmds[0] 重启 MAIN 死循环 → 职员表整段黑屏卡死。改 `thisRe` 解析为 `r.ci+N`。
- **demoVars 9 槽**（v0..v8，dword_4B9AEC 共享段）；PUT 第9列 → +85/+86 调色板槽接通。
- **回归**：构建干净；Opening/TigerDemo02/DD_EndDemo02/StaffRoll 四脚本 14-20s 零异常运行；StaffRoll 滚动字幕+白闪屏+打字机文本像素验证；STATEPHYS/WEAPONFLOW/BatchFix 495/495/AUTOTEST 全绿。logic.md §9.2 命令表整体补齐（15/21/26-43 + *this±N + 9 变量槽）。

### 战斗 AID 缺口补齐：96 爆气 / 86-88 投同伴 / 97→98+112 反掷 / 206→201（2026-09）

- **96 起身爆气**：AID15 输入支 `dashUp && hasSkill(0x27)` → `attack(96)`（sub_402C05 L11055-11061；+420 上双击此前已接线，0x22→94 山田之术同门在移动支）。F15 驻留无 SeqTable 攻击框 → attackBox 特支 t60-64 周身半径近似；t1 type17 特效槽；t15 Special18；t60 `+240=7×MaxHP/20`+`+254=2`；t60/61+t62-64 奇数 `startFloorFlash`（sub_465986 +2544 等价）；≥75→3。
- **86/87/88 美铃投同伴链**：`grab()` 与 dash 抓支 `bossType==1 → rand%2` 选 86/87（否则 57/59 原链；技能替换后置仍生效）。86 t1：受害 +242=投值+清场、`findMateTarget()` 索第二目标（排除自身/被持/同队/无 HP）→ +436 主轴定向+朝向目标；t16 Tsukitobasi；t21 受害→88：半平面内 atan2 追踪×800（Z 钳 ≥0）否则 ±800 直飞。87：无 SeqTable 条目保入场帧（C 不写 +204），holders≠86 → 50。88 t1：throwFrom=heldBy（+316）、+240=+242、dmgMode=2；88/112 入 169 落地族（首触弹起自伤、二触 44/45）。
- **97→98+112 反身投对**：97 t1 写 `forcedVictimAid=112`（+264，每态入场重置）；`applyHit` 命中且受害 `counterStock≠0`（+469，每命 1 次 revive 重装；美铃受害 rand%3≥2）→ 攻方翻面→98 + 全命中槽 blockHitPair 封锁 + hitStop=6；受害 throwDmg=40%×投→+240、heldBy=攻方、+436=命中时攻方面向 →112。112 t1 --counterStock/±400/-550/g30/invuln/attackDepth=10/dmgMode=1/封投掷者槽；t8 ±700/-100；t2-7 失攻方或非 98 → 归还库存+清 invuln→76。98 t1 再翻面（净面向受害）、t4-7 断 +304、>24 落地→4。帧 F13/17/28/49 按 +436/tick/速度向 frameOverride 直写（无 SeqTable 条目，同 C）。
- **206→201**：`applyHit` 中 206 命中且 animTick<10 → 攻方 201。201 t1 +240=投×2.5/+248=7（hitType 表）；t4 Tsukitobasi；t8 +340=±200/+352=∓10/vz=-600；t28 停进；落地 default 出口。**202 维持不实装**——C 中仅 default 特支、无已证实普通入口（logic.md 表已注明）。
- **弹体豁免扩列**：detectAttacks 的 169/鱼雷/84 豁免清单并入 88/112（throwFrom 及其队伍免疫）。
- **回归**：+18 → 513/513（96 特效/装弹/退出、97 链库存/方向/失败归还/+469=0 不反身、86 索敌/t21→88/弹体化、206 时窗升级、76 起速）；AUTOTEST PASS。SeqTable 86/98 帧梯按 logic.md 表勘正（62→15t、129→3t）。

### 特效池全类型实装 + 平台投 71/72 闭环 + 复名次元修复（2026-10）

- **fx 条目扩字段**：`{owner,type,age,x,y,param}`——x/y = 有主时属主屏位偏移、无主时世界x/屏y；param = +28 朝向翻转。`updateFx` 分类型寿命（1→6 / 17→owner.AID==96∧<75 / 18→24 / 19→31 / 20→20 / 文字→60）+ age0 注册预跑变换（type1 x−4/y−4、type17 param≠0 则 x 取反再 −4/−4）。
- **特效渲染**（BattleScene drawFxCell/drawFxMirror + FX8D 八向表）：type1 格(age−1)/2∈0..2；type17 格3 偶帧跳绘 + age>55 八向爆散环；type18 格4..6；type19 收缩环→格3→格7/8/9 镜像块；type20 双流镜像抛物线格13/14。文字条偏移改由 e.x/e.y 驱动（原硬编码 −24 迁入条目）。
- **推送点**：91 蓄力 tick%38∈{0,2,6,8} type1（偏移表 −6/−32..−11/−13 按朝向翻）；92 蓄力 +476<5&&(t−1)%5==0 type1 双发（v341 双 y 表）；96 t1 type17 {8,−6,facing}；119 t≥59&&%10==0&&sa0==0 type18 世界锚定；超杀入场 aid>203 → type19 {0,−16} + SuperCombo SE + 气−100（气增减 L5172 已有）；斗士/武器落水 tile11 → SplashDown + type20。
- **69→71/72 平台投链**：实修——71 唯一入口 = 48 tick1 `0x8B && steppedBy`（审计称「69∈{44,45}→71」系误读；C 69/70 只做「目标==71→自身72」镜像守卫，已补）。**修复一个存活期 bug**：onEnterState(GETUP) 原本先清 steppedBy → 0x8B 反杀分支永远不可达（死代码）；清除挪入 tick1 普通起身路径（sub_417EAD 等价），0x8B 支自清。
- **71 HOIST tick 体**（新）：t1 Tsukami、t13 Down01、t22 转身 + mountTarget∈{44,45} → steppedBy/lieExtend 反骑回 69，否则 →3。0x8B 入口保留 mountTarget=rider / rider.throwFrom=vic 链接（C +304 双向）。
- **72 THROWN_F tick 体**（新）：t1 stateArg0=同向标（facing==throwFrom.facing）；背向帧支 <9→13/9-12→26/13-16→28/≥17→27 经 frameOverride（同向走 SeqTable 13/16/17/18）；t21 → sa0?44:45，无 throwFrom→3。**移除原 0x8B 出口的弹道速度**（C 72 无速度写点，原地后倒——反骑闭环依赖骑者留原地）。
- **type21 复活**：`revive()` 补 `rankMarker=0`（C 经入场态 tick1 sub_468011 间接清 +13052）；Battle 道具21 支修 `deads[rand].revive(deads[0].maxHp)` 引用错对象为 `d.revive(d.maxHp)`。站立死体再命中经核实本就正确（hurt/命中扫描均无 hp 门，C 同）——审计误报。
- **回归**：+12 → 525/525；AUTOTEST PASS；8列键位屏子代理像素验证 PASS（P5-8 奇偶模板正确无重叠）。

### 勝抜き表彰真文案 + 快速対戦/组队缺省/存盘修正（2026-10）

- **五奖名真值**：exe 数据段 byte_4B38E4/8F4/914/92C/944 直接提取（新 tools/exe_string.mjs = PE VA→文件偏移字符串提取）→ かんとうしょう(+100) / さいゆうしゅうせんしゅしょう(+200) / なめてるやつでしょう(−100) / がめつかったでしょう(+50) / しんさいんとくべつしょう(+100)，替换全部近似文案。
- **横幅真文案 + `\w[N]` 控制码**：开场 byte_4B3968 / 收尾 byte_4B39D8 / 领奖台终句 byte_4B3CB0 全量替换；打字机实装 `\w[N]` 停顿（typeAdvance 吞控制码 + bannerWait 计数），渲染层 EReg 剥控制码。
- **chapter17 未夺冠存盘**：`StoryData.savedRound()` — round==17 且 playerRank≥2 → 存 round=0（C sub_460412 L49087；读档回状态4 周回重建而非续打状态19）。`gotoStoryConfig(true)`明确载档来源；确认经`resumeCycleFromSave()`重建队伍/清积分与临时结果，不调用reset、不重编角色；保持round0回准备室，次战才推进第1章。
- **対戦缺省组队 = 每人一队**：`resetBattleTeams`/resolve 兜底改 N×1 队（C L41682-41687 未进相位4/5 直开 = 1v1v1v1；旧两队均分仅相位4/5 显式合并后才有）。
- **快速対戦 (mode 4 = C +116==2) 直连开战**：相位1 人数确认 → setBattleTeams({players,cpus}) + 直进选人（跳过相位3 子菜单）；战斗侧 mode4 → battleMulti 路径（弃 extraCpus 固定 1v7 —— C 快速戦人数可配，1v7 经人数设置 1P/7CPU 仍可达）；强制关 = 道具(掉落地门 mode∉{0,1,3} 本就不掉)+同队伤害(FF 分支加 mode!=4)+合体技(Config.comboMove 四处消费点加 mode!=4 门)；调色板按 C mode2/3 规则 = 人类桶0→01p / CPU桶=人类数；控制者映射 mode∈{0,4}。
- **相机钳位豁免归位**：屏缘推回与 BFS 相机掩蔽的豁免 mode4→mode2（C 门 = mode≠3 生存；mode4 快速対戦全员场内出生，豁免只会重造"AI 向相机外寻路卡死"）。
- **回归**：+8 → 533/533；AUTOTEST PASS。

### +259 受击降级支 + S39 出屏回场 + 59 美铃帧窗勘正（2026-10）

- **+259 (`hitGrade`)**：字段实装——每态入场清 0（onEnterState = C 序言块 L13091），AID>203 公共入场块置 1（204/205/206 = L34351/34441/34496）、201 在自身 t1 块置 1（L34598）。受害侧 `reactTo(aid,type,dir,forceState,attGrade)` 第 5 参 = 命中包 +30 = 攻方 +259（hurtFull 经 `from.hitGrade` 传入）：(31,43) 降级门按 grade 三分支（0→现≥新维持 / 1→严格>维持 / 3→恒维持）；倒地压回短路（44/46→46、45/47→47）加 `attGrade!=3` 门（C L12133 `v20!=3`）；免换态名单与霸体门各加 `type==12` 旁路（C L12241 v27==12→v19=1 覆盖支）。C 斗士侧无 =2/=3 写点——3 仅实体描述符包可注入，复刻无此包路但门已就位。
- **S39 (case 0x27 L15244-15320) 全量重写**：reactTo 不再写速度（C commit 无写点），全部进 tick≤1 init——+372=±600(+436)=bufX、+348=-600、**+360=0 直线斜飞**（旧近似 g30 抛物线删除）、+180/+177=1 全程无敌（invuln=6000）、+440→stateArg2=0。每 tick 帧=朝向与 bufX 同向→F26 否则 F16（L15265-15272）；屏x 越 [-32,352] → stateArg2=animTick **写一次**（else 支语义）；tick==+440+60 → wy 钳位 + 对侧屏缘起 ±8px/步内扫 `groundPx==WALL(1020)` 首列传送（右出→左缘右扫）、bufX/=2、wz=-48000、vz=0、g=30、清无敌。落地组 36/39/30 补 Down01（L17480-17489 本含 SE）。
- **AID 28 核实无需改**：F222 持球帧（resolveFrame L5028）与 +237→10:3 出口早已就位；logic.md L387 的「air?10:3」误记勘正为 +237。
- **59/60 体格支审计纠偏**：59 的体格变体判**攻方** +188（`heldBy.bossType==1` 已正确）；60 C 本无体格支（审计误报）。实修 59 美铃帧窗 `(t-1)/5%3==0→F198`（旧码 `(t-1)%5==0` 只中 1/6/11… 漏 2-5 整窗）与释放速度 velX→bufX（+372 持久层非 +340）。
- **回归**：+19 → 552/552；AUTOTEST PASS。

### pair.txt CPU 编成实装 (くみあわせ=ファイル 死选项复活, 2026-10)

- **`PairFile.hx` 新解析器**（sub_4631F8 等价）：`,` 分段 + 空白再分、`/` 行内注释、`#START/#END` 块（缺 #END 整块作废→全随机）；每行 色+11 名槽（未匹配=-1）；`？？？？？` 仅槽 0/1 判通配 -2（槽≥2 按字面名查表必未中，＊＊＊＊＊ 空替补同理由）；名匹配 CharData 名表 toLowerCase（C lstrcmpiA）。
- **`StoryData.fillFromPair()`**（sub_4631F8 编成半）：`min(totalTeams-1, 行数)` 队逐队 `rand%剩余` 随机无回放抽行；槽 0..2 编成（槽 3..10 纯通配池），通配→池内 pairValid 合法者等概率取一；提交 {0,1}/名1坏{1,2}/名2坏{0,2}/≥2坏→行弃用重抽别行；返回已填数，buildTeams 自 filled+1 起走原随机补（sub_45B65A 结构未变）。
- **`pairValid()`**（sub_4667C7）：负/玩家/同伴/已提交队 1..i/本行暂写——**不排 16..21 boss 段**（pair.txt 可指派亲卫队，随机补才排）。
- **`teamColors[]` = +11788 队色字节**：色列>0→-1、0→rand%13；随机补队同式。故事战斗调色板不吃它（C mode1 走桶序号 L39154）——仅存档语义存储。
- **Assets 加载**：`Kd.loadText("pair.txt", optional)` 排 CharData 后（串行队列名表先行）；404→全随机。
- **回归**：+16 → 568/568（parse 分词/通配位/缺#END/null、坏行弃用重抽、替补{0,2}、通配池互异、boss段可指派、cpuCombo=1 忽略文件、队色字节）；AUTOTEST PASS。

### kk_team.txt 勝抜き预设编成实装 (2026-10)

- **`KkTeamFile.hx` 新解析器**（sub_46D747 等价）：行 `<色>,<啦啦队名>,<队名>,<成员1..6>` 至多 9 token，同 pair.txt 分词器；色 atoi-1→palette（≥13 或 0→-1 手动兜底）、啦啦队名查 CheerGirlData 名表→-1 空、成员名查 CharData→-1 空槽剔除（手动补）、缺 #END 计到 EOF、#END 后行忽略。
- **`KnockoutData.presetRows()`**：实载 kk_team.txt 优先，文件缺失回退内建 PRESET_TEAMS 快照（C 侧缺文件直接 NULL 崩溃，复刻兜底——预设项可用性永远成立）。`cheerIndex()` 名表查找取代硬编码 switch。
- **队色进战斗**：`team.palette = 文件色列-1`（+238→+2612→+194=L39134-39156 mode4 路径），成员继承；`BattleScene` mode3 调色板改取 `rosterPals[s]`（原用桶序号 t——恰好等价因为 palette 恒=t，实文件色后分歧修复）。编成屏队色循环 %4→%13（C %word_4B99E4），预设确认时 editPalette 初始=文件色。
- **UI 去重**：`applyPresetToTeam` 委托 `loadPresetTeam`（消重复实现）；PRESET_TEAMS 引用全部换 presetRows()。
- **回归**：+9 → 577/577；AUTOTEST PASS；kk_team.txt 9 队实载。

### CPU 寻路不可爬边封禁 + 触发格着陆否决 + stale 转向点 (场景7 顶墙冻结根修, 2026-10)

- **根因三连**：①格心采样 ≤apex 判边可达、但 `ledgeStepVec` 4/8px 探针实测抬升 >apex（坡面内插致两者差 ~3px，实测 39 vs apex 38.4）→ BFS 走正北而物理跳不上，atLedge 永不触发 → 原地踏步冻结；②`cellLandable` 不查 etcData 触发格 → 冲刺/跳落点预测进大炮口 → "进炮→弹出→再冲"循环；③BFS 目标不可达直接 null → 直线推杆顶屏缘。
- **`ledgeUnclimbable()`**（CpuBrain L1122）：摇杆方向实测抬升 >pfApex → 有向边物理不可爬。主接近/脱困/捡武器/捡道具四支在转向点首步检出后 `pfBan` 封禁 240t + 当 tick 重跑 pathStep 取绕行转向点（不白等一拍直线推杆）。
- **`cellLandable` 触发格否决**：etcData.triggers 的 (tx/tx+1, ty) 判定带不可着陆——与 buildGrid 网格不可走同款语义（sub_41D580 踩上即传送 = 对寻路等效陷阱）。
- **`pfLastDst` stale 转向点**：BFS 目标格 cost==0 时回退上次成功回溯的目标格取转向点（C +36/+40 寄存器保留旧值直到下次成功覆盖）；相机移动使旧目标也失效才返 null；editVersion 重建网格时清 -1。相机外目标不再"返 null→顶墙"而是沿旧路线继续走。
- **回归**：+6 → 583/583（ledgeUnclimbable 正负例、整排高台 BFS 不出路、触发格/右半格不可着陆、stale 回退与失效）；AUTOTEST PASS；场景7 实盘 CPU (267,40)→(14,13) 完整爬 88px 高台开战。

### Save%02d.dat 原版存档二进制兼容 (2026-10)

- **`SaveDat.hx`**（parsers）：C `sub_460412`/`sub_460089` 写序逐字节复刻——`KDSAVEDATA`+ver7+体20B+N×7B队记录+2×73B profile（盘序=stat序，内存乱序 58,59,60,63,61,62,64..67 已按 C 核实为逻辑等价）。读侧全版本降级门（v<2 武器数/N=8、v<3 队色/headId、v<4 合体、v<5 战损/平均LV 合成、v<6 skin/隐藏、v<7 地形项、v==1 stat[4,5] 均值合成）；N>16 clamp（修 C 溢出缺陷）。
- **`Sjis.hx`**（parsers）：UTF-8→CP932 编码器（GLYPHS 211 字 + 全仮名/全角ASCII 算法区共 288 项；TextDecoder 解码侧已有）。名字 11B SJIS 槽往返保真（浊音含）。
- **存档层切换**：localStorage 槽内容 = .dat 字节 base64（`KD7:` 前缀）——槽即原版文件；旧 JSON 槽读侧回退兼容（saveSummary 探测支 = C `a3!=0` 语义，解析不提交）。`slotBytes`/`importBytes` 提供字节级出入。
- **即死位勘误（2026-09）**：v7偏移23/24为合体/地形伤害正向布尔值，偏移25为原版选项索引：0=あり、1=なし。业务`instantKillGround=true`表示启用，故SaveDat边界取反；v<7缺省原值0对应业务true（C L49290–49298），旧JSON业务布尔值不变。此前复刻写出的错误KD7即死位无法与原版文件自动区分，载入旧复刻二进制存档后需核对该设置。
- **SaveSelectState**：E=导出当前槽为 `Save0N.dat` 下载（Blob）、I=file picker 导入原版档（parse 校验）；提示行挂 descRoot（ASCII 半宽，Font01 无カタカナ）。
- **装备映射**：`StoryData.heldWeapons`按内存序保存`[类型0+1,类型1+1,威力0低字节,威力1低字节]`，SaveDat读写交错序`[类型0,威力0,类型1,威力1]`；capture/apply均保留。新开清零，新章节和round0续玩保留。`+11968`玩家人数来自`editMode`。
- **回归**：+15 → 598/598（布局长/队记录编码/profile往返/隐藏计数/17章存0 hack/v4 降级合成/坏头拒绝）；AUTOTEST PASS。

### 合体技三修 (2026-10): 生存禁合体 / 无敌≠闪烁 / 84·85 命中链

- **生存模式禁合体**（用户模式3 = サバイバル = 复刻 mode 2 = C +116==3）：C 入口 `byte_4B99C8=0`（L41713，连带道具/友伤同关）。复刻三处门补 mode 2：`Fighter` Select+ABC 邀请块、`Battle.findCombinePartner`/`inviteCombine`/`startCombineLift`（原仅 mode 4 快速対戦）。AI 邀请块自身无模式门、与 C 同构靠字节拦截。
- **+177 无敌 ≠ +176 闪烁**：渲染旧码 `invuln>0` 泛闪系误读——C 两标志独立，+176 仅生成保护期（L20764-20768）与 85 ph∈{4,5} 隐身帧。新增 `Fighter.invulnBlink` 标志，仅 BattleScene 生成保护与 Battle 重生排队置位；85 全程无敌（300t）、反击飞行 112、S39 均不闪——「拥抱合体不闪」。
- **82 按 A 失败 → 投技**（既有实现核对）：时窗外 `mountCombinePartner` 落 57/59 抓投配对（专用投替换链同 grab()），与 C L11223-11227 一致——非无事发生。
- **84 追踪飞踢命中即退场**（`sub_407756` L12479-12484）：`applyHit` 增攻方支——命中 → `+432=air?51:13` 清锁清标，单体一击终结；修旧版追踪至 tick300/目标消失才退的「无法正常结束」。
- **85 命中重选**（L12486-12489，+320 领队）：命中 → `+312=pickCombineTarget` 重选未被标敌；池空 → 当 tick 出口链 → 「打完最后不重复敌人即终」。
- **`pickCombineTarget` 对齐 `sub_466127`**：删 `hp<=0` 排除（C `sub_41BE56` 只排 AID 78/79/80——**被击倒未死 44-47 仍可选可被打**，修「无法打中被击倒的人」）；补 `invuln>0` 排除（`sub_4263D0`=+177）；补 `combineHitMarked`——lastHit 封锁条目（数值冷却或动作域 255 封锁）即 +453[槽] 已标不可重选。85 追踪段 stale 检查同步删 hp 条件。
- **回归**：+13 → 633/633（mode2/4/0 门、85 入场不闪、84 命中退场清链、85 逐敌重选至池空、倒地 hp0 可选/无敌不可选）；AUTOTEST PASS。

### 主菜单第4项：勝抜き大会 UI 与流程修复（2026-09）

- 映射：菜单第4项为 `Game.mode=3`，原版 `+116==4`；内部 mode4 是快速对战。
- 编成：只有 `teamState==3` 算就绪；预设确认按已就绪队过滤重复成员，缺员进入手动补选；START 处理预设浏览态，保留已手动确认的成员和流派，补齐每队6人并避免应援/队色冲突。过滤无效角色 id，避免空队进入出场界面卡死。
- 出场：tag 每确认一名立即独立跑出，第二名不再消失；B 可在奔跑/全员离屏等待时撤销最后名额，离屏成员从右侧回跑，回位可重选。待机 y 对齐原版116；第4流派拳腿投显示各加20；HP文本左移4px避免尾数压边线。后续C核对已取消CPU固定12tick间隔，改为首名离屏后才启动第二名。
- 轮间：恢复按 `playedCount` 幂等，返回赛程再进出场界面不重复回血，也不误把上轮出场者当作板凳恢复；取消场地计划不能删改已完成轮次。
- 设置：菜单确认同步10项 `Config.kk*`，localStorage JSON保存/加载补齐，刷新后不再回退到 KD.ini 缺省。
- 调试入口：`knockout_team=1` 初始化正确模式，`knockout_result=1` 初始化完整赛程；出场启动对缺失赛程使用随机场地兜底。
- 自动化：`node tools/knockout_flow_test.mjs`（根目录HTTP 8080、Chrome CDP 9222），覆盖编成、撤销、回血、设置持久化及单打/双打两轮赛事至片尾返回标题；战斗结束采用测试注入以验证流程，非长时间自然对战平衡测试。
- 验证：大会流程10项回归通过，检查跨轮血量/累计得分/参赛次数，九轮赛程和双打出场布局经截图核对。`autotest=1` 与 `autotest=1&seven=1` 均通过（BatchFixTest 642/642；组合技测试要求 `Config.comboMove=true`）。测试脚本在 finally 恢复 `kd.cfg`/`kd_ini`。

### 胜拔出场返场输入与发车时序修复（2026-09）

- `KnockoutLineupState`移除返场期间额外输入锁，输入先于精灵运动；重确认复用返回精灵和当前位置，清除返回状态。
- 出场槽显式保留1→2→3离屏状态，CPU双打在首名状态2接续；所有槽完成后连续等待第61tick开战。隐藏的CPU预览从象限锚点启动，避免误用初始x0。

### 胜拔赛程输入与轮盘时序修复（2026-09）

- `KnockoutStagePlanState`仅读取1P绑定方向差及按钮，移除固定方向/ESC/Space别名；轮盘转场仍运行，且在同帧按钮动作之前更新，按钮优先级为A>B>Select>Start。
- B撤销只移除锁定场次，保留当前候选且无音效，首格不离开；不再以playedCount限制原版撤销。已有Lineup ESC调试再入仍不回滚历史积分或比赛次数，不能作为原版流程。

### 胜拔多人编成控制与交接修复（2026-09）

- `KnockoutTeamSelectState.teamOwners`独立保存临时编辑归属，初始化读取每队首个战斗controller，逐队处理各玩家原绑定；双打第二槽不编辑，战斗controller/controller2不随接管改变。
- 就绪后接管首个初始无人队，保留原版100偏移待接管标记的逐队消耗时序，避免同帧确认重复作用。前驱B返还归属，无空队时保留就绪队owner以支持撤销；光标跟随临时owner。
- Start只聚合当前活跃owner；合法完整预设直接就绪并交接。四队就绪帧尾立即请求赛程，移除旧300ms延迟及额外Click。
- `tools/knockout_owner_test.mjs`分次5/5通过：真实菜单所属[2,0,2]生成owners[2,0,1,0]；双owner同帧输入、tag副玩家排除、双向pending/B返还、预设直接就绪、无空队撤销、Start权限、战斗controller保持。自然最后确认当帧跳转1次/Click1次，10次dispatch后实际进入赛程；JS异常0，存储/输入/方法patch恢复。
- `knockout_preview_test.mjs`受影响夹具改为显式临时owner及真实交接期望，相关5/5回归通过，未放宽队伍数据或输入断言；历史仅写activeTeam的夹具不再作为多人行为依据。
- `knockout_flow_test.mjs`两处已知受影响夹具改为owner和明确按键绑定，定向2/2通过：重复预设进入补员、允许同角保留6成员但队色冲突仍进选色。未重跑无关全链，存储恢复且无JS异常。

### 胜拔编成初始提示与取消返回修复（2026-09）

- `KnockoutTeamSelectState`记录真实前驱队；初始提示B返回前驱选色页并保留成员/应援，首队B无动作，不再清队或退出菜单。
- 方向使用原绑定并抵消同轴相反输入，state0按方向>A>B处理，避免同帧移动后又确认；B不再附加固定ESC别名。
- 恢复state0提示坐标及各人类控制队独立玩家光标，姓名/流派用原位置且不再拼接玩家前缀；移除资料区多余白框并恢复152×88纯黑底，无应援预设只清空内容。
- `tools/knockout_preview_test.mjs`新增2/2：真实0→2→0非相邻前驱、首B静默、队伍数据保留、改键及同帧优先；20组合验证独立人类光标、CPU/就绪无光标、黑底尺寸和提示/姓名/空应援内容。四人混合页截图验收通过，无裁剪碰边；JS异常0，存储与临时patch恢复，构建及diff检查通过。

### 胜拔赛程名称、提示及缺图回退修复（2026-09）

- `KnockoutStagePlanState`恢复原版完成提示、半宽轮次，空场景名按左右不同字形/编号格式回退。缺Select图时采用现有StageSelect的中心176裁片→31pxNearest与透明frame0合成；这验证可见回退，不宣称原DirectDraw缩放逐像素一致。
- 场景NAME直接保留资源CP932字节并截28/34字节，使用局部`KFont.drawSjisPairs`入口按原两字节字形处理，未知对空占一格；右侧居中以截后字节长度计算。替换了本轮初版保留Unicode字符边界的近似方案，其他页面普通字体入口不变。
- 缺图/空名唯一截图验收通过：回退已实际挂载，中央400像素7种颜色、绿色像素0，左右编号/文字无遮挡；临时截图清理。原初版ASCII/半角显示测试不作为原版通过证据，以原始字节增量验证为准。
- `tools/knockout_stageplan_test.mjs`两项分次验证通过（命名项已替换为最终rawNAME测试）：Fetch原始CP932的5组夹具逐项核对实际Font00字形/坐标，包含40字节日文截28/34、未知ASCII pair留白、控制pair间隔、前置ASCII错位不重新同步、29字节孤lead及居中长度。另一项缺图/缺NAME回退、切项/完成/返回及反复刷新无重复挂载通过。所有运行JS异常0、存储/Fetch/字体patch恢复；最终构建及diff检查通过。

### 胜拔预设补员应援状态修复（2026-09）

- `KnockoutTeamSelectState`预设确认先清除冲突应援，合法应援在补成员的state1期间继续占用，避免其他队重复接受；补齐第6人后直接选色。手动选色取消恢复旧应援游标并释放占用，就绪退选色继续占用。
- `tools/knockout_preview_test.mjs`生命周期增量2/2通过：真实A确认缺员预设、补第6人、冲突应援清除，以及两类B返回的占用/游标行为均匹配；JS异常0，存储恢复。

### 胜拔编成应援预览与ShowFPS修复（2026-09）

- `KnockoutTeamSelectState`应援两分支恢复原版部件、姓名、标签和HELP坐标，说明直接读取资源最多5行；预设概览恢复原字体控制码及无前缀队名。预设应援增加重复红叉，未确认预设不再错误占用应援角色。
- `Main`按输出帧、严格超过1秒发布FPS计数，关闭显示仍统计；Font00纯数字在(0,0)，移除后缀。`KnockoutLineupState`标题接入已有ShowFPS开关，开启时整体右移16px。
- `tools/fps_ui_test.mjs`2/2通过：严格1秒边界、不按时长求均值、关闭继续统计、逻辑tick不计输出帧、Font00单8×8字形、标题开关三段坐标均匹配；JS异常0，存储及字体patch恢复。
- `tools/knockout_preview_test.mjs`应援新增2/2：手动/预设×四象限×ももぞの/はせべ共16组合，部件及重复叉坐标、资源HELP、概览控制码与队名匹配；真实A确认验证未确认state4不占用、已接受state3阻挡重复。唯一混合图验收通过，无碰框裁剪，临时图及脚本清理，存储/字体patch/预加载恢复。构建与diff检查通过。

### 胜拔出场选择信息浏览补全（2026-09）

- `KnockoutLineupState`补全每队C键三页循环、技能名单/三项说明浏览及第7格应援信息；允许浏览已选成员但禁止重复出场，应援格不能出场。恢复原版空B和Start行为，保留既有ESC调试返回。
- 属性两页恢复应援与流派补正、半宽三位数、原版列坐标和16px行距；HP和回合编号恢复半宽原格式。技能说明复用公开的`CharSelectHelp`，应援授技遵循原版冲突过滤。
- 首次混合页图审发现旧资料窗额外边框遮住右列数字；按C55123移除边框、恢复152×80纯黑资料区，保留原版数值坐标。应援截图夹具原将队设为CPU导致忽略候补6，修正为真人队并断言实际应援文字后重新验收。
- 标题整体右移16的标志后续确认为已有ShowFPS，已接入；见上方修复记录。
- `tools/knockout_lineup_test.mjs`2/2通过：真实C三页、技能上下、应援不可出场、已选浏览与重复拒绝、Start/空B无动作，tag选0/1进入8人Battle且1P/2P绑定正确；九项字体坐标、应援+7差分、HP半宽、技能/应援文字通过。JS异常0，存储及临时patch恢复。
- 修正版混合页截图验收通过：应援头像与HELP实际显示，右列109/80等末位完整，技能详情及名单可读；构建及diff检查通过，临时截图清理。

### 胜拔编成面板与提示文案修复（2026-09）

- `KnockoutTeamSelectState`手动及预设成员的十项能力恢复14px行距、原版两列坐标、半宽三位最小宽数字及全角「ＨＰ」标签。
- 队色选择恢复原版标题、半宽编号和占用提示，移除合法队色额外确认文案；就绪态恢复两行完成提示及心形。
- `knockout_preview_test.mjs`新增1/1，实际字体调用覆盖20组合：手动/预设四象限、队色冲突及合法提示、四象限就绪文案；原生数值覆盖2/3位，无JS异常，存储与字体patch恢复。

### HUD底板透明度与胜拔编成预览定位修复（2026-09）

- `BattleHud`挑衅及>4人得分增量的黑色底板统一改为0.5，对应C的64级alpha32，修复底板过浅。
- `KnockoutTeamSelectState.renderQuadrant`手动成员、预设成员、队色三态的大预览恢复原版坐标：背景相对象限(+2,+46)、脸(+8,+52)、身体(+4,+60)，重复角色红叉(+4,+56)。
- `tools/hud_alpha_test.mjs`及`hud_alpha_pixels.py`1/1：实际生成的4人挑衅/8人得分底板在受控RGB(160,200,240)背景上分别480/160像素全部输出(80,100,120)，半暗最大误差0；bbox分别[24,196,72,206]、[8,196,24,206]，尺寸48×10/16×10不变。旧alpha理论误差89.88/72，反例可区分。
- `tools/knockout_preview_test.mjs`1/1：三态×四象限共12组真实绘制对象均符合背景/脸/身体坐标；手动和预设两分支的四象限红叉均实际出现并在正确位置。构建及diff检查通过，所有运行JS异常0，存储及临时patch恢复，截图清理。

### 胜拔结算过场更新与故事预览配色修复（2026-09）

- `KnockoutRoundResultState`转场期间继续名次计数及字幕，仅屏蔽A快进；`KnockoutFinalState`奖项阶段只冻结奖项步骤，字幕继续，领奖台演出持续更新。两页用离场标记避免重复切页请求。修正开帘延迟揭晓、关帘时字幕和演出冻结的问题。
- `StoryCharSelectState.sourceDef`正常phase0–3固定基础调色板0，再由预览绘制叠加角色肤色，避免2P默认队色或前序模式改色影响故事状态预览。legacy选人及脸部绘制不变。
- `tools/knockout_transition_test.mjs`定向2/2：真实Game开帘期间Round计时/字幕推进、A不快进，Final奖项计时冻结但字幕继续；开帘完成当拍恢复奖项计时。领奖台离场请求当帧podTick20→21，后续9次关帘tick中计时及字幕各+9、演示累计更新10次，请求仅1次并实际进入Demo。
- `tools/story_status_test.mjs`新增配色1/1：设p1Pal=3/p2Pal=6，正常phase0–3实际身体纹理均等于palette0叠同角色肤色的期望纹理，与palette3有差异。所有定向运行均无JS异常，完整存储及临时patch恢复；构建通过。
- 既有`tools/knockout_result_test.mjs`回归5/5通过：并列排序、多人A同tick、奖项60/120/180/240及仅入账一次、Start/B无效、片尾门控；JS异常0，完整存储恢复。

### 共用字体特殊字形测宽与标题居中修复（2026-09）

- `KFont`按实际字形格数统一测宽及align2/4/8偏移，识别ASCII二字对为一格，修复故事结果/排名/升级双心标题左偏8px。左对齐不额外测宽。
- `width`修复Unicode字符数误当SJIS字节数的问题，与绘制进位一致，多行取最长行，且可在字体纹理加载前测量。此前业务无直接width调用，不将它单独宣称为已出现的界面故障；实际可见修复为pair标题居中。
- `tools/font_layout_test.mjs`专项5/5通过：静态测宽、pair/浊音/未知字形进位、三种对齐、真实及字面换行/drawMulti、emitChar可见字形等价。真实结果/排名/升级标题手算11/13/14格，首尾心形x分别[116,196]/[108,204]/[104,208]，均以160居中。全localStorage恢复，无JS异常，构建通过。
- 字体等价测试按可见字形比较：全角空格在drawText中可产生透明tile0、emitChar不产生对象，源tile0非透明像素为0，不能把对象数量差当绘制故障。
- 最新真实排名页标题裁图验收通过：双心与文字居中，左右留白均衡，无碰框或裁剪；截图已清理。

### 演出跳过、结束请求与脚本切换修复（2026-09）

- `DemoPlayer`仅1P绑定A可跳过，采样移到VM/绘制后；结束请求在帧尾只派发一次。关闭过场仍推进其他演员、字幕与BGM渐变，真正switchTo的cleanup才隐藏字幕并恢复音量。
- 253读取字符串参数覆盖下一脚本，254保持INIT下一脚本；执行这两指令的演员停更新和绘制，不再以冻结整个Demo代替。手动A仍追随NextDemo链，保留原版行为。
- 实际脚本证实StaffRoll尾段刻意无限循环等A，不能把无按键未结束当作VM卡死；原测试的200000ticks观察不作为故障证据。
- `tools/demo_flow_test.mjs`最新构建9/9合并通过：6条真实脚本链覆盖Opening→Title、round5→TigerDemo01→Ranking、Ending01→StaffRoll→保存→Title的自然推进和A跳过；其余验证严格改键、253/254真实演员停用/下一文件选择、关帘继续运动/字幕/音量渐变及实际switchTo清理。真实链按批调用Game.tick加速并等待资源，不替换回调；边界用受控小VM并保留真实Actor/Bitmap。
- 帧尾结束回调可观测到后一演员已更新；回调恰1次，停用演员隐藏且不再移动；关帘6tick其他演员+600、字幕队列10→4、fade100→94，实际进入标题后started/dialog/fade已清且音量恢复。全localStorage和测试包装恢复、JS异常0；构建及diff检查通过。字幕可见夹具曾漏设winEnable，补齐后定向验证，不属于业务失败。
- 链式装载保留请求文件原名，在新脚本加载完成后按C43994–43997做不区分大小写比较；若其NextDemoFileName等于刚装载名则清空自链。初次直接播放不应用此门，不同名的后续演出仍正常串联。
- 同名防循环增量第10项通过：受控Fetch文本走真实parse/load/start/Game转链，同名及大小写自链清除、不同next保留、原始路径比较而非basename比较、初次直接播放保留INIT，onNext原名传递均正确。最新实际Ending01 A→StaffRoll A→保存页→Title另行定向通过且clearCount只加一次。Fetch拦截/监听及全存储恢复，JS异常0；专项累计10项通过。

### HUD库存字体与名次气条遮挡修复（2026-09）

- `BattleHud`库存数字改用半宽字体，暂停得分视图与名次视图隐藏库存，恢复HP视图重新显示。修复高HP库存叠加多人得分。
- DD气条四对象按rankMarker==0共同显示，填充再按气量宽度判断；名次出现全部隐藏，名次清除重新显示。保留暂停时未定名次角色的气条。
- 图审发现未定名次DD的气值与暂停分数同坐标；C核定这种重叠本身为原版行为，但复刻数字层晚于气条导致覆盖顺序错误。每槽新增位于HP之后、头像/气条之前的statOwners，承载分数与库存，保留原坐标与显隐，重建文字亦不改变顺序。
- `tools/hud_branch_test.mjs`新增3/3通过：库存半宽坐标及score/rank/零库存门；两种DD类型与ki0/99/100/299/300组合验证填宽0/15/16/47/48和等级字源x104/104/112/120/128、名次隐藏及恢复、得分视图仍保留气条；真实8人Start暂停/恢复验证库存与气条。全localStorage恢复，无JS异常，构建及diff检查通过。
- 图层增量第4项通过：statOwner始终位于气条之前，score123→456、库存1→2重新建字也不改变层级。`tools/hud_pixels_test.py`对最新正常/暂停图的System02气标40个不透明像素与等级字35个像素逐一比对，两图互比及与源RGB比均mismatch=0；旧图对应9/15像素差已消除。专项累计4项通过，存储恢复、JS异常0。
- 修复后最新HUD裁图验收通过：未定名次DD气条按原层序覆盖同位置分数，已定名次DD无气条，其余槽分数无库存残影；没有改动原版同坐标布局。

### 故事与回放暂停玩家数修复（2026-09）

- `BattleState.pollBattleKeys`改以本场控制人数枚举Start：故事取editMode，实际录像取battle.replay.providerCount，其他模式取game.players，最低保留1P。修复双人故事沿用game.players=1而2P不能暂停，以及单人故事继承多人菜单后闲置玩家也能暂停；删除回放强制仅1P的错误限制。
- `tools/pause_players_test.mjs`新增4/4通过：真实故事双人/单人场景与遗留game.players冲突、零人类观战、实际两provider录像write→parse→tryStartReplay加载后的2P暂停/恢复及低速1P Select恰单步、F1退出到标题并恢复BGM。单步计数包装仍执行真实tickBattle；全localStorage及包装恢复，无JS异常，不读写KD/Replay.bin。构建、脚本语法及diff检查通过。本轮为输入状态验证，无截图。

### 主菜单输入协议与生存纪录修复（2026-09）

- `MenuState`所有控件严格读取1P配置方向/A/B；同轴相反输入抵消，按原版分通用/人数、生存难度、队伍/所属三种优先级只执行一个操作。主菜单、静态子菜单及胜拔静态行的水平输入仍响Cursour。
- 七面入口读取按住的1P配置C，修复改键后失效与固定字母误触；生存难度纪录改半宽三位数字，修复全宽数字侵入「人」字位置。
- 普通人数确认初始化每人一队；队伍容量编辑往返保留人数与列，所属页B返回容量页。容量页A/B总和门及音效、所属页A失败音效改原版；容量页B合法时按保留的物理角色顺序重算新队归属，防止仅返回菜单却丢失队伍编辑。
- `tools/menu_ui_test.mjs`覆盖严格改键/七面入口、各控件同帧输入优先、静态水平音、半宽纪录、容量确认取消及往返保留、胜拔所属溢出。6人3P重映射例：旧物理顺序[1,3,0,2,4,5]按新容量[3,3]得到人类队[0,0,1]；真实菜单→选人→选场→6人战斗的队号[0,0,1,0,1,1]及玩家绑定[0,1,2,-1,-1,-1]与所选角色一致。
- 新专项10/10合并通过（实际开战断言包含在第10项），全localStorage恢复、JS异常0。生存纪录夹具最初仅填3项而UI需要5项，补齐[1,12,123,0,0]后定向验证通过，业务未因夹具错误修改。构建和diff检查通过。
- 生存纪录数字列裁图验收通过：五行半宽数字右对齐，固定「人」字列无碰字或裁剪。

### 对阵表滚动、闪烁与联赛舞台修复（2026-09）

- `MatchupState`严格1P绑定上下取差翻页，边界保留Cursour，A确认且Start无效；玩家名及箭头使用全局uiFrame，开关帘期间持续更新但不处理输入。空名单在首次build时抽签，避免开帘期间空表。
- 普通联赛按实盘13舞台随机1..7、9..13（包括第17轮），修复只循环前几个舞台；最终战专用固定舞台不变。`Assets.STAGE_COUNT=13`作为现有资源数量共用常数，选场和胜拔原来的13/14常数同步引用，不改变其候选范围。继续使用项目菜单侧Std.random，未切换战斗Rnd或声称逐随机数复现C rand。
- `tools/matchup_ui_test.mjs`新增5/5通过：严格输入、上下抵消/边界音；2/3/4队布局与积分、全局及转场闪烁；受控随机边界实际A→8人BattleScene，stage1/7/9/13与game/scene一致（含round17）；空名单在首次挂载前已build/抽签，100tick不重抽且round不变。全localStorage恢复，无JS异常。
- 2队三面板、4队两面板代表图的双人名/POINT/VS布局验收通过。首次整图图审未辨认出下箭头，随后对最新PNG做像素核对：位置(156,172)的8×8区域与Font00第200格白色mask逐格一致（9像素，mismatch=0），排除遮挡或丢失，无需重拍/改图。构建及diff检查通过。

### 状态页技能字形与准备室输入修复（2026-09）

- `StoryCharSelectState`以KFont `$1`绘128..140被动技能心形，删除手绘粉心；未知技能仅问号，无多余心形。状态页仍按原版三条技能名显示。
- `AnteroomState`提示翻页及菜单确认仅当前1P A，方向仅当前1P绑定；修复Start误推进和固定WASD/箭头绕过改键的问题，保留水平优先、相反相消及不可选项回跳。
- `tools/story_status_test.mjs`新增3/3通过：真实准备室改键→状态页→双人两页→准备室姿态保留；提示页Start/2P/旧A忽略、改键A翻页；128/140技能名带原字体心形，141仅问号。全localStorage恢复，无JS异常；构建通过。
- 技能区域最小裁图验收通过：两条心形技能和一条无心问号行均无碰框、重叠或裁剪；验收范围仅技能区域。

### 存档槽预览与导入改键修复（2026-09）

- `SaveSelectState`按原版rawround显示开始/下一回合/最终决战，POINT仅玩家队积分；保存完成补心形。方向和B只认1P绑定，保留原版相反抵消、水平优先、A优先B及转场门。上次槽位恢复原本已正确，没有改动。
- 浏览器扩展导入在打开文件选择器时捕获目标槽，修复异步读取期间移槽写错。E/I若与1P任意绑定冲突则让游戏输入优先，并同步隐藏对应快捷键提示。
- `tools/save_select_test.mjs`专项7/7通过：延迟导入目标、六槽回合/玩家POINT渲染、槽位恢复与严格改键、空槽A/各阶段B及完成心形、导出Blob逐字节一致、E/I与游戏按键冲突优先级、快捷键提示与实际可用键一致。全localStorage恢复，无JS异常，无下载文件残留。导入旧行为曾有效复现写入移动后槽位，修复后保持原目标。
- 六槽代表图及完成提示裁图验收通过：rawround0/1/16/17/18和空槽均正确，玩家7POINT不受其他队100/200/300影响，姓名、等级和提示无重叠裁剪，末尾心形清楚。构建与diff检查通过。

### 故事升级页与隐藏技能训练修复（2026-09）

- `StoryLevelUpState`显示实际等级差，修复98级待升3级错误显示+3、99级仍显示+1；仅1P配置A确认，允许开帘期间确认，一次退出门防止关帘期间重复写准备室状态。
- `Fighter`补命中/受击次数和冲刺/跳跃招式净计数；`Battle`在角色、武器、舞台碰撞回调入口统计，防御、护甲、零伤害亦计，避免在hurt重复累计。招式统计按原输入更新尾部时点执行，冻结早退不计。`setChar`清四项统计，覆盖生存模式CPU换人复用实例。
- `StoryData.captureBattleResult`保存训练统计，经验结算按原版五条件累计byte训练计数；升级页对存活的两名角色尝试解锁128/131/132/133/134，包括本轮没有升级的同伴。保留原版初始空位检查、首空插入、计数清除及LvUp!!音效顺序。
- `tools/story_levelup_test.mjs`升级页6/6通过：实际等级与十属性差、成长一次、改键、Ranking→LevelUp→Anteroom、开帘确认及退出一次、隐藏技能解锁边界。代表截图验收通过，两栏等级/属性、标题及底部提示无重叠裁剪；存储恢复成功，无JS异常。
- `tools/story_training_test.mjs`训练链6/6通过：五条件边界、死者不累计、uint16HP与byte回绕；真实capture持武/四统计→经验累计→升级解锁；真实applyHit双计、打武器/投出武器单侧计数和去重、机关单侧计数与冷却、Fighter.tick正负/冻结及setChar复位。存储原样恢复，无JS异常。
- 统计生产点独立调用真实方法验证；解锁链的训练输入为受控赋值，并非整场自然累积至阈值。零伤害夹具stub computeDamage=0：普通/护甲不扣HP，防御仍按原chip扣1，双方统计各1；初次把防御也断言为0的夹具预期已纠正，业务未因此修改。
- 最终构建通过；正常核心自检单次seed317整体true、BatchFix642/642，failedChecks/failedNames为空，诊断另存`_diagnostics/autotest_1789914160417_seed317.json`，历史失败证据未覆盖。

### 故事结算名次与积分显示修复（2026-09）

- `StoryResultState`所有比赛组使用已有resultRanks排序；按队号映射原槽读取名次，修复玩家输局时队名/名次/POINT错配。CPU组不再重新随机显示顺序，画面奖分与实际提交一致，并列按原槽顺序稳定排列。
- 故事结果BGM改为Menu。结果与排名两页闪烁改全局uiFrame；仅1P配置方向取差翻页，边界仍有方向音，仅A确认，排除Start和固定WASD别名。
- `tools/story_result_test.mjs`专项8/8通过，覆盖败局/并列名次、两队与多队奖分、CPU显示/积分同源及幂等、改键与全局闪烁、Ranking查看不加经验/正常一次结算，以及MenuBGM与5/10/15轮TigerDemo01分支。演出分支用callback夹具验证调用及后续Ranking，不代表完整演出播放验收。存储精确恢复，无JS异常。
- 代表结算截图验收通过：并列名次1/2/2/4对应奖分4/3/3/1，队名、名次和POINT无重叠或裁剪；翻页箭头与底部提示正常。临时截图及脚本已清理。

### 自检现场记录与故事补队排重（2026-09）

- `AutoTest`正式输出diagnostics：起始/子测后/烟测前/结束RNG、有效配置、失败子项及角色末态。不重置随机序列、不改成功条件。`tools/autotest_diagnostic.mjs`改为单次直接读取结果、按时间戳保存，不覆写历史失败证据。
- 新一次诊断捕获seed424下batch641/642，失败为pair随机补队排重；其余子项通过。这与先前batch642全过的整体失败不同，不能归为同因。失败证据保留`_diagnostics/autotest_seed424_failure.json`。
- `StoryData.buildTeams`随机池新增排除pair编成已用的CPU成员；原先只排玩家/同伴及boss段，会再次选中前队8/9。断言加强为检查两名随机成员，失败输出实际队员。StoryData使用Math.random，不能仅用Rnd seed声称逐步重演整次失败。
- BatchFixTest正式结果增加`failedNames`，保留具体断言与pair队员详情。`tools/story_pair_test.mjs`确定性1/1通过，固定随机值覆盖旧池会选8/9的两种情况；补员分别[7,10]/[10,11]，均无重复。随后普通自检仅单次seed423通过、642/642且failedChecks/failedNames为空，新诊断另存、旧失败证据未覆盖。配置/存储及随机/资产测试状态精确恢复，无JS异常。

### 标题确认键修正（2026-09）

- `UiInput.any`仅供TitleState使用，移除Select/Start/固定Space别名，保留1P配置的拳/踢/防御；如果用户将Space绑定为其中一个动作键，它仍按该绑定生效。标题图和原有转场输入门保持原版行为。
- `tools/title_input_test.mjs`真实浏览器3/3通过：动态改键U/I/O推进，旧键/Start/Select/Space/ESC/2P键忽略；真实新Title开幕转场期间动作键不推进或缓冲。无JS异常，存储恢复，未生成截图。

### 武器概率页与空抽生成修复（2026-09）

- `ConfigState`恢复选择/改值两相位及绑定1P输入：A切相位，B返回一级，方向增减1/5并约束总预算140。Select根据剩余预算切全10或全0；入页重置选择、滚动、编辑，异常超额预算恢复全10。数组变更显式保存，避免原先原地修改绕过属性setter未落盘。
- 修正14图标帧表、剩余标题/槽内半宽数值、全角单位和括号、编辑光标，以及浏览/编辑/剩余预算对应说明。
- `WeaponEnt.rollType`以-1表示未分配概率；初始/重生消费哨兵并保留场外空槽，不把无武器概率变成木刀，不归一化权重。持有武器槽计数不受影响。
- 场外空槽跳过单槽地形重生，`Battle.updateWeapons`将负坐标纳入lost；仅全槽丢失触发批量重生，部分空槽不会渐次填成实物。
- `tools/weapon_config_test.mjs`专项9/9通过，涵盖绑定输入、预算、Select、保存、图标/数值、固定140抽取、开局/重生空槽及部分空槽/全槽丢失。浏览/编辑两张图验收通过，临时文件已清理；配置与存储精确恢复。
- 普通/seven核心动作各642/642；seven整体首次通过，普通首次整体ok=false（非batch），仅复查普通后battle/statePhysics/storyFlow12/weaponFlow及整体均true。首次完整失败子项未保存，原因未定位，不将复查通过视为首次失败已经解释。构建与diff检查通过。
- 后续固定完整默认配置（含comboMove=true、weaponPoints全10）执行seed1/2/3/591四次受控诊断，所有子项及整体均true、batch各642/642；未复现旧失败，保留未解释状态。完整随机状态/配置/角色与子项证据保存在`_diagnostics/autotest_controlled.json`，复用脚本`tools/autotest_diagnostic.mjs`最多4次、首失败即停。

### 键位设置四列布局修复（2026-09）

- `ConfigState`由8列压缩改为4列滚动，选中1P..8P时窗口跟随；补左右可滚动箭头。标题/设备/键名改用半宽字体，按原版中心与实际文字宽度排版；浏览和捕获光标改为`>>`并对齐原坐标。
- Shift/Ctrl/Enter/Space及F1..F24使用可读键名，捕获说明移除人为(n/11)。当前静态键名不等价于所有Windows语言/键盘布局。
- 构建通过；`node tools/config_key_layout_test.mjs`直接测试编译后的实际方法，5项涵盖首尾4列、滚动箭头、捕获光标、文字居中及键名。它不是浏览器渲染/改键全流程测试。本轮子代理因用量限制停止，未完成新的浏览器截图和完整捕获交互验证。
- 后续补齐当前键盘后端的设备选择阶段：所选玩家A/B控制、方向优先，设备显示KB；不声称已支持原版JS手柄后端。玩家选择改为1P左右差值夹紧，重入归1P。捕获使用256键状态及释放计数，屏蔽入场持键、最低VK优先、相邻释放防重复、ESC可绑定，11项后回玩家选择；每项沿用即时保存。
- 新增设备光标后编译布局测试6/6通过；代理执行恢复后新增真实浏览器`tools/config_ui_test.mjs`验证，结果另记，之前用量受限记录仅指首轮。
- 浏览器键位专项9/9通过：夹紧/相消、设备确认归属与方向优先、入场持键屏蔽、松键/最低VK/连续释放计数、ESC绑定、11项保存和重入归1P。首张截图夹具漏设keyRoot.visible，不作布局证据；交互测试均从真实入口进入，不受该截图夹具影响。
- 有效新图确认5P..8P四列、设备光标及提示位置正常，同时发现英文行标走drawText导致UP/DO/LE/RI组合成箭头。已改drawHalf并以实际绘制调用数值验证12项行标/坐标；浏览器专项归并10/10、编译布局6/6通过。临时截图/脚本已清理，各次存储恢复校验成功，无JS异常。

### 选关流程与缺资源回退对齐C（2026-09）

- `StageSelectState`仅读1P配置方向及A确认，移除会让2P WASD误控制的通用别名；上下同按取下，水平优先。转场期间动画继续完成，Game在闭幕回调读取最终选择，修复方向+A进入旧关卡。
- `Game.stageChoice`保存0..13选择、`stageId`保存实际场地；0随机在每次重开重新解析，故事/胜拔/回放不受该解析路径影响。进入选关才清选择0，快速模式保留原选择。
- 标题固定(128,32)；缺NAME或空NAME使用固定标签及Font00两位编号。缺缩略图时加载真实舞台背景中央176×176裁片缩31×31，再叠32×32原版框；当前用Nearest，原DirectDraw采样细节未证实。
- `tools/stage_select_test.mjs`7/7通过，覆盖精确同帧输入、1P绑定隔离、关帘选项推进、mode0/2/4固定/随机/重开及缺Select/缺NAME/空NAME。旧选关确认用例改为确定性同帧输入，最终场地应为动画完成后的3，定向1/1通过。透明框使用独立缓存及索引0，缺图中央像素1024/1024非绿、6种颜色，确认背景未被框遮住；存储精确恢复，无JS异常。
- 唯一缺图/空NAME截图验收通过：背景裁片可见，标题、编号与HELP无重叠裁剪；构建及diff检查通过。

### 普通、生存与回放结束菜单对齐C（2026-09）

- 普通/生存保留战斗画面显示四项结束菜单；上下相消，移动后同帧A确认，Start/B不确认，“返回标题”实际进入Title。生存选人恢复1玩家/0CPU，新战清本场连胜而保留纪录/难度。
- 生存最高纪录每帧读取Config，数字用半宽`%3d`@(185,190/206)，不随当前连胜提前抬升；WIN240才提交新纪录并同帧重绘。回放既不更新纪录也不显示破纪录提示。
- WIN第25tick才播胜负曲；所有文案采用奇数10tick亮相，生存破纪录全宽提示@(140,224)。平局/CPU胜队首成员选择失败曲，特曲判定取固定角色槽2，按C与胜者文字判定分离。
- 回放结束经过WIN240后显示“返回标题／从头播放”两项；重播经write/parse重建provider，旧BattleState仅本次交接保留新回放全局，普通退出仍清理。输入流耗尽不当作终局。
- `tools/result_ui_test.mjs`结束流程10项通过，覆盖同帧按键、生存四路线、HUD240更新、WIN闪烁和音乐边界、内存录像两项/从头播放/退出清理；不读写`KD/Replay.bin`。
- 生存提示/HUD及录像菜单两图审查通过，临时截图/脚本已清理。各次测试均精确恢复localStorage、无JS异常；结算状态采用注入WIN加速，按键为真实CDP输入、回放为内存记录，不代表自然生存全局打完。

### 勝抜き第二轮：Select轮盘、CPU选人及结算司仪对齐C（2026-09）
- 最小真实入口集成补验：`tools/knockout_integration_test.mjs` 两项分次运行合计 **2/2**。通过主菜单第4项及设置按键配置2P/tag/2轮，实际进入选队（START自动补员）、Select轮盘、两场出战、回合表彰、最终颁奖及`KK_End→Title→Menu`；另验证片尾开帘期间A无效，开帘后Start/ESC/2P A无效，仅1P A返回Title，标题再确认到Menu。
- 替补交接覆盖第1轮成员0/1、第2轮成员1/2：板凳成员积分/场次不变，复出成员累计积分/场次正确，原始保存HP及入场应援HP加成分别断言，持武类型/raw power继承、新上场成员空手。边界：比赛中人为设置胜队HP/分数/武器并对敌方注入action80 KO；WIN末记录、回合与颁奖使用真实tick加速，不算自然AI打完全大会。两项均无JS异常、全部localStorage精确恢复，未触碰`KD/Replay.bin`。

- 回合并列名次按“名次、队槽”逐队揭晓，各队独占一行，实际名次与揭晓序号分离，应援/台词跟随当前队。回合结算和个人奖快进接受所有参赛人类玩家的A，忽略Start/B；同帧推进一次，避免计时钉在240或越过自然边界。
- 个人奖恢复每奖60/120/180/240tick的奖名/队名/点数/换奖顺序；片尾单独限制为转场结束后1P A退出，ESC/Start及开帘中的A不会提前返回标题。
- 自然对战烟测：一场四队CPU比赛在4556战斗tick后真实结束（HP为0/0/0/69），随后WIN进入回合结算、已赛场次变为1；只将玩家槽交由AI，未修改HP、伤害、动作或结束标记。执行采用加速逻辑步进，约76秒游戏时间，不代表长时间对战平衡验证。
- 追加自然对战seed591曾在12000请求tick/约60秒预算内未结束：HP为0/0/0/34，部分HP0角色仍action61且dead=false。定位到动作61缺少入口脱链，`heldBy`导致physics早退；现于onEnterState清双向抓持并保留throwFrom，初始化反弹阶段/两倍投伤害威力，补投者本人豁免及空中撞击转29。未使用HP0强制退场。
- `tools/knockout_action61_test.mjs`定向2/2通过：旧构建60→61残留heldBy的失败基线，修复后同拍脱链，真实物理落地、阶段1→2→45并死亡；固定seed591重建开场的自然4AI于5393战斗tick结束。原超时样本在接管AI前已走过真实时间，复跑非逐tick同轨迹，因此不声称旧样本每个异常角色均被单独复现。
- 动作61修复后普通/seven核心自检各642/642通过，配置恢复逐字符串核对一致；构建及`git diff --check`通过。
- 最新回归：胜拔功能17/17、`tools/knockout_result_test.mjs`结算专项5/5；单人/tag两轮均完成至片尾→标题→菜单。专项确认开帘A被忽略、片尾仅1P A退出，多人快进/并列四行/个人奖边界均通过；并列布局截图验收通过并清理。所有测试精确恢复localStorage，无JS异常，未修改`KD/Replay.bin`。自然对战未完成样本独立记录，不计为通过。
- `UiInput`补独立A/Select/Start入口，保持其它界面旧API；赛程页Select按原版每5tick轮盘，方向屏蔽、跨轮保持、END暂停；Start含END直接补完开赛。
- 编成页Select每4tick随机当前阶段合法候选，开关先于输入；一键补全按原版随机选择手动/预设路线、无冲突预设与未占用成员，保留已确认成员/流派以及已接受的合法应援/预设色。随机流派限0..3，选色预览尚未确认会重抽。
- CPU出场去除各队固定延迟与双人12tick间隔，第一人立即出发，第二人等首人离屏状态推进后出发；`chooseLineupMember`改用C的HP/防御/最大HP权重与逐槽同分随机替换。
- 结算台词 `$1` 改为♥，避免强制换行截掉真实应援台词；RoundResult/Final横幅列先增再换行，接入等待/字速控制，避免最右字超出表面。
- 个人奖第500tick清开场横幅；领奖台补司仪开场、逐队并列上台、原版名次评语和四队同冠台词；等待计时从全文打完开始，恢复无A跳过规则。负号/心形按资源字形显示。

### 通用选人/设置 UI 补齐与速度勘正（2026-09）

- `CharSelectState`补C键三态信息页（基本能力/六项能力/技能），技能页上下查看原exe解说；各玩家独立手柄与光标，可确认/撤销、让1P接管CPU槽。Select每槽轮盘，真实Start补完未确认槽；同角色关闭时禁止锁定初始重复角色。
- `ConfigState`前8项A完成返回菜单，不再次修改；左右修改播光标音。主设置行与光标y60、半宽数值x192/200、箭头坐标按C修正。
- `Config.SPEEDS`恢复100/50/66/75/80/83/85/87/88/90；`spd`保存的是除数减1，刷新不再错误二次迁移。左右在50..100范围夹紧。
- 速度执行门从`Main.update`移回`BattleScene`逻辑步进，N>1仅跳过frame%N==0，N1全执行；Main保持固定60Hz，`BattleState`仅战斗phase1启用该门。菜单、输入、READY/WIN、领奖台/片尾不随战斗速度变慢。同步修正既有BatchFixTest的错误33%断言。
- 仍保留复刻便利ESC退出；后续已补通用选人方向长按连发和按队物理排列，不以当前回归通过宣称全部UI已逐项还原。

- 本轮界面验证：`tools/charselect_ui_test.mjs` 11项通过（Config确认/子页、10档速度保存与边界、双人光标/三态页/轮盘、mode0/4/2下游、战斗独立速度门）；8卡混合信息页与Config设置截图经单次核对，无文字越界或遮挡。
- 最终归并：通用UI 11/11、胜拔流程17/17，普通/seven核心自检各642/642；多人测试临时分离重叠键位，测试后恢复配置。战斗结算流程仍采用模拟KO加速验证，非长时间自然AI实战。

### 方向长按、选人队序与准备室/选图修正（2026-09）

- `InputEdge.repeated`按每键计时，方向第1/10/14/18…tick连发，同tick多次查询不重复计时、松开重置；`UiInput`方向和CharSelect各玩家方向接入，不改战斗PlayerInput动作按下沿。
- `CharSelectState`新增physicalToLogical/logicalToPhysical：卡片按队稳定排列，队内先人类再CPU；人类标签、光标、回退边界均用映射。导出chars/types/pals恢复Game逻辑槽序，避免2P错控。衣服使用队色，tile缓存key补肤色防同队肤色串用。
- `AnteroomState`先修正不可用选项再刷新光标。`StageSelectState`上下新图从对侧进入；动画内A与方向+A均可确认，selected推进时序与C一致。

### 战斗暂停与HUD数值字体勘正（2026-09）

- 原版+2504是暂停，不是Select独立得分开关。BattleState每显示帧独立读取本地Start/Select按下沿，正常战斗与回放统一暂停控制；READY/WIN只同步键状态、不执行暂停。Start在帧尾切换并Click，暂停时1P Select单步，单步绕过Config降速门并遵从快进累加器。
- BattleScene暂停联动>4人勝抜scoreView，删除旧Select直接切scoreView；SoundBank同步BGM暂停与恢复，覆盖异步加载/循环继承状态，退出战斗或进入WIN解除暂停。
- BattleHud的名次、分数、分数增量改半宽字形；「位」「点」保留原版独立全宽坐标。

- 本轮最终验证：通用UI 20/20、胜拔流程17/17，普通/seven核心自检各642/642。长按脉冲精确为1/10/14/18；按队卡片反排进战斗后角色/控制者一致；暂停在帧尾切换，Select单步可跨过Config跳帧门。选人/8人暂停HUD截图通过，配置恢复文本完全一致。回放仅验证replayMode标记分支，未实际播放录像文件。

### 审查批遗留修复 + CPU 内圈挤开（2026-09 复审）

- **CPU 内圈挤开**（C L19432-19443）：|Δx|<400(4px) 且 +116≠3 时 AI 写 +141=−sign(v163) 反推杆——原版靠此把贴身重叠走回 ≥4px；复刻无角色物理推挤，旧死区补丁只停摇杆导致两 CPU 可重叠同位互挥零命中（烟测 seed 偶发 0 命中）。实现：稳态同号 ≥2tick 才反向推杆（穿越抖动不推），Δx=0 随机 ±1；生存模式（复刻 mode 2）按 C 不推。三次 autotest 连续 hits=136/84/105。
- **CpuBrain 合体邀请**：改走 `f.battle.comboMove` getter（原直读 Config，绕过故事模式 override）。
- **ReplayFile v≤2 writeSnap**：盘序无 +214，写侧跳过内存序 index2 占位（旧版写 stats[0..10] 会丢ぼうぎょ）；新增 v2 往返回归。
- **小修**：`?pause=1`/`?seek=N` 走 `setBattlePaused` 且 seek 不吃 GameSpeed 节流；Select 单步只放行一个逻辑 tick；回放头 `survivalDifficulty`/`weaponCount` 钳位；`applyIni` 负数取模防护（kkGameNum/kkWeaponNum/kkBlackHole/deathTerrainMode 域钳与 applyJson 对齐）；equipWeapon 注释订正（+190 原始字节）。

### 复刻对照迭代: +240/+248/帧梯/いだてん（2026-10 复审）

- **AID 28 捡武器**: 核实已实装——常态 F6 + 持球(wtype12) F222 特判 + tick≥12→SA=+237?10:3（sub_4097FE case 0x1C L13415-13428），SeqTable 过期 TODO 注释订正。
- **AID 134 持械近身**: 帧梯近似 6/4/4 → C 实梯 `4/4/4/8/4/∞` 帧 208/209/210/211/209/208（+257=2 于 t12-19, +251=0 于 t20-23 未建模——纯演出标记）；持械支退出 ≥28→SA=3 补入 tickState（旧走 TY 表 [25,25,36,28,38]→IDLE_WINK，双错）。
- **AID 72 平台被投**: 入场链（48 t1: 0x8B+被踩→自71/骑者72; 被举+异队→自73/持者74）与背向帧支 26/28/27 早已实装——SeqTable 注释过期订正; 补 +304 每 tick 守卫（C L13691/13750, 旧仅 t21 检查）。
- **+240 威力**（子代理复核 L28277-28620/31312-31459/27672-27702）:
  - 85 合体绝招: 旧 TY4 取敏捷×3 → 改 C 真式=领队+伙伴三属性均值, TY1/2/3→3×单项, TY4/0→三和（无×3）; 伙伴缺失回退自身。
  - 84 追踪飞踢: 旧取 throwFrom(举人者) → 改飞行者自身 a1 属性。
  - 170/174/175 棒类技: 旧与 142 同式 → C 实式基数恒 +508（不分武器类型）+冲刺/空中加成后×威力/100+50, 分档 170÷2/174÷1/175÷3（poleStrikePower）。
  - 投掷变体前段 +248: 旧近似 1（弹飞） → C 共享落合统一 0（143/171/172/173/180/183-186/189-198）——修被挥击碰到的敌人误被抛飞。
- **0x84 いだてん**: 旧「奔跑中恒 ×5/4」→ C 真式 `floor(agl×1.25)×(1+runTimer/180)`（+448 奔跑计时, RUN t1 清 0 每 tick ++, 仅 3/4/5/11/13 清零, 走 6/跳跃/攻击不清 → 跑后增益残留至回待机, 180t 达 2.5×, 无上限）。新增 Fighter.runTimer 字段。
- 回归 643/643 + AUTOTEST/STATEPHYS/WEAPONFLOW 全 PASS。

### CPU 人格 +98/+99/+86 + 接器动量 + 双击状态机（2026-10 复审）

- **CPU 人格字段勘误**（sub_41F712 L21720-21865 逐行）：旧 `throwPref`(+106 标注) 实语义为 AI **+98 持械投出偏好**而非抓投偏好 → 更名 `grabPref`（复刻设计值，C 走近抓投门仅「目标反击技+50%」无通用掷骰）; 新增 `weaponThrowPref`=+98 真式（`100−100w/(w+t)`，w=max(+508,1)×3if(0x1C‖+87:0x20‖0x21)、t=max(+510,1)×3if(+88)）与 `throwSkillArmed`=+88 位域（18 个しゅーと系特技 (2·B)|A，L21799-21818）。
- **持械投出掷骰**（L21987-22009，新接线）：持械+屏内 → `!+88 && rand%1000 ≤ +98` 按 B 投武器（armedKick→143/变体链）；+88 持有者走特技投不进掷骰——复刻此前持械 CPU 永不主动投武器。
- **+86 攻击性修正**：+50 门正解为 `0x1C‖+88‖0x20‖0x21`（旧误用 0x17/0x18）；武器侧修正改用**原始**属性均值（行序在加权块前）；Boss/TY4→0 仍按复刻设计保留不归零。
- **+99 捡道具**：`50+50·ability(0x88)`——0x88 兼效果量×2 与 100% 拾取（旧「勘正」误）。
- **接器动量**（sub_41F24C L21551-21577）：旧 `velX+=wvx/2` → 精确: 空中接 velX+=wvx/velY+=wvy 且 velZ=0+gravity=30；地面接 bufX=wvx·decX=−wvx/10、bufY=wvy·decY=−wvy/10 滑行；逐轴非零门。
- **AID 201 +240**：`拳×2.5 + 拳×跳力/100`（L34601-34604，旧误用投×2.5 漏跳力项）。
- **骑乘周期伤**（L14204-14205）：去掉 `tick≤45` 自设上限——C 无上限门，tick51 当 tick 先结算再释放（6/21/36/51 共 4 次）。
- **双击状态机**（PlayerInput, C 10610-10760 +416..422）：旧「14t 内两按」→ 真状态机 st1 首按(hold≥10 长按重置)/st2 松开待二击(rel>10 归零)/st2 内同向再按触发；X 轴一机双方向、Y 轴上/下各一机。回放 provider 同链自动生效。
- **过期注释订正**: 拾取门 +396‖AID{7,8,10} 实为精确等价（+396 仅 3/4/5/6 置位、余态全清）；胜利体格2梯实为精确（16026-16088）；WeaponEnt 爆弹 +192 公式实已精确。
- 回归 643/643 + AUTOTEST/STATEPHYS/WEAPONFLOW 全 PASS。

### 故事生成精确化 + 命中门 +249/+252/+255（2026-10 复审）

- **`StoryData.generate` 按 `sub_45948C`（L46328-46511）重写**：名字先剔尾部全角空白 0x8140 对；种子 `v6 = Σ(血型+15 + 10^j×SJIS字节)` 改用 `Sjis.encode` 字节流（旧 charCode&0xFF 近似丢失双字节高位），乘子无回绕按 int32 溢出、末 `v6<0→-v6`（旧版 1e9 人工回绕不符）。特技段补齐 v14..17 = 月/日数字位**各+血型+1**、个数映射 0,1→2/2→1/3→3、v9<3 属性补偿（HP/拳/踢/投/Rev+v5、AGL/JMP/Def+v5/2，v9==2→5 否则 10）；特技种子改固定位权（k1 = MMDD 四位数），去重由等值改为 `sub_47744C` 互斥谓词（六群同组 + 37 显式冲突对，0x46/0x48 双隶属）。
- **+249 全场必中**（`sub_443B2A` L38306）：新增 `Fighter.fieldHit()`——96 爆气 t60-74 命中判定绕过纵深+矩形，对每个合格守方全场必中；`attackBox` 对 96 恒 null（C 无攻击矩形，武器侧无 +249 旁路故不打武器）。旧「周身半径近似」撤除。
- **+255 不可防御**：新增 `Fighter.noGuard`（tick1 默认可防 L13085 同步复位）——88 同伴弹入场、96 爆气 t60、17 撞墙反弹入场写 0；`hurt()` 防御块前置 `from.noGuard` 旁路直落受击分派。
- **+252 不可命中门**：`hurtBox()` 对 73/74 挣脱对与 200 瞬移 t<16 返 null（C 受害侧命中门 40531 + 瞬移 t1 清 0/t16 回 1，L34307-34333）。
- **+240 写点补齐**（子代理锚定）：97 空中=拳·敏·跳/10000+拳/地面=拳·敏/200+拳；160=拳/3；187=1.5·拳+敏·拳·跳/10000+stateArg0·拳/180（入招时捕获 RUN animTick=+444 等价，L11316）；200 恒 0（合体瞬移本体无伤害，伤害在 SA=50 链）；17=30 直写。
- **已知残留**：200 落点用方向偏移近似，C `sub_42526D` 螺旋搜可行走格（+110 锚点语义未定位）；+213/+244/+253 命中演出参数全工程未建模；AI 威胁判定 `sub_41BB24` 的 +257 消费未建模。
- 回归 643/643 + AUTOTEST(103 hits)/STATEPHYS/WEAPONFLOW/StoryFlow 全 PASS。

### 缺口核销批（2026-10，对照续审）
- **AI 威胁判定 `sub_41BB24`**：`threatNear` 补 +257≠2 等价过滤（攻击框活动才计威胁）、纵深门改读攻击方 `attackDepth`（原写死 16px，C 为 100×+250）、新增飞近武器 32px 支（C `sub_4655B9` 路径）。
- **生存 CPU `sub_426250`**：`applySurvivalScale` 攻防属性补 ×m/100 缩放（旧只缩放 MaxHP /200）——[5,8,10,12,15][难度]×⌊(连胜+10)/10⌋ 钳 1..255。
- **mode 2/4 强制关全量接线**：`weaponCountOverride=0`（道具不出场，C `byte_4B99CB=0`）+ `friendlyFire` 排除生存（原仅排 mode4；C `4B99CC=0`）；合体技早前已门。
- **+242 压缩全写端**：90/93/101/86/112/くびかり/同伴抓投等 8 处 `throwDmg` 直写漏走 `sub_41EF8A` 软上限——统一 `compressThrow()`。
- **+178 传送带门**：推力施放加 `!dead`（C +178 自由物理态，78/79 死亡链清 0——尸体不再被传送带推）。
- **95 变身补全**：拷贝/备份补 `rev` 与 `faceId`（C +528 原脸备份，HUD `sub_420F74` +524 时取 +528）。
- ~~**81 胜利体格映射化简**：bossType2 并入 type 流派支（C 体格3/4 均走 type switch；旧体格2 专用梯近似删除）。~~（2026-10 复审勘误：C `switch(+188)` 对体格 2/3 **有专用梯**——BT2 F12/17/18/19/115@4/8/12/26、BT3 F12/13/14/15/16/115@4/8/12/22/26，仅 default(0/≥4) 走 +195 流派支；已按专用梯恢复）
- **反弹族落地补漏**：169/88/119 首触补 `vy/=2`（C L17390，112 不），37 补 `gravity=30`。
- 过期注释订正：双击奔跑缓冲（已真状态机）、132/133/139 帧（resolveFrame 已按 velZ 符号切）、132-139/武器 type12 +8 变体帧差标记为纯外观残留。
- 回归 643/643 + AUTOTEST/STATEPHYS/WEAPONFLOW PASS（112/86 两项断言改记压缩后值）。

### 复审续批（2026-10）：合体节拍/防抖 + 上轮遗留四项
- **合体邀请 redecide 节拍**：旧 ~10%/tick 逐 tick 掷 → `combineCd`（=C +132）归零才掷 10% 并重置 `150+Rnd.n(300)`（18959-18976 redecide 块语义）；门 `canCombineInvite()` 补全 C 集：体格(+188)∉{2,3}、comboMove 且 battle.mode∉{2,4}（勝抜き mode3 按 C 保留合体——byte_4B99C8 由菜单配置带入）、`sub_4666C5`≥1 存活同队 CPU 同伴、空手/未举同伴(+288)/未被举冻结(+292)/无持有(+304)。用户报的「模式3 CPU 合体意图太强烈」根因 = 逐 tick 掷骰（约 30-75× 过频）。
- **合体找人 x 抖动根修**：mode6 接近到 ≤16px 停横移（旧码持续推杆挤过同伴 → dx 变号逐 tick 换向）；mode7 接近/回退单边界 800 改 750/1100 滞回（8px 窗下沿往复抖动消除）；Δy 死区 5→500（dy 是世界单位，旧 5 等于恒触发上下推杆）；队友 82 应答块到位只面向站立不按面朝推杆（挤过队友 → dx 变号）；mode8 朝向刷新加 >1px 死区。
- **threatNear 武器支重写**（旧版死代码）：`WeaponEnt.x/y/z` 是世界单位 Int 与 `Fighter.x/y` 像素 Float 混比必不中；且 state{2,3} 错——C `sub_494209`（72310-72318）= active && state∈{2,7,8} && +168(hitOk)，另须持有者(+56)≠目标、|Δwy|<100×武器+196、|Δwx|<3200、|Δwz|<3200。逃走跑支改 C 结构：91 tick>100 恒真/<37 跳过、37..100 与 162 横向全图仅纵深门（旧 `animTick>36` 恒真过宽）。删 `!fieldHit()` 死支（96<ATK_BASE 已被 aid 门滤掉）。
- **生存缩放收回三属性**：`applySurvivalScale` 不再缩 agl/jmp/rev——C 缩放仅在 +502..512 六攻防 getter 与 +500 HP 内（门 mode==3&&+164），`sub_41CA5F`/`sub_41D067`/`sub_423AC3`（敏/跳/反）无缩放段，上轮多缩致生存 CPU 变慢。
- **95 变身对齐 C**：目标改 `Battle.findMorphTarget`（=`sub_46588C` 随机存活非己非 Boss 槽，可同队，非最近敌人）；**不再复制 type**（C 只拷 +190/+192/+498/+200/+502..518，无 +195）；`morphFace` 接线——本体渲染 `faceId`（BattleScene 每帧同步 sp.faceId）而 HUD 用 `hudFaceId()` 返回原脸（=C `sub_420F74` 的 +524→+528 支，`BattleHud` 改调该 getter）；双向 `brain.initPersonality()`（=`sub_41F712` 人格重掷）；`setChar` 清 `morphOn`（=C 角色重置清 +524）。
- **81 胜利体格 2/3 专用梯恢复**：见上勘误行——`Fighter` victory 分支按 bossType 1/2/3 三分 + default 流派支。
- 回归：BatchFixTest 644/644 + STATEPHYS 全 PASS（combine 用例补同队 CPU 同伴 + combineCd 强制到期测通路，另断言冷却期 149 tick 零邀请）。

### 复审续批 2（2026-10）：85 悬空卡帧 + 隐身闪烁
- **生存合体全封确认**：用户复核「原版模式3（=C +116==3，复刻 mode==2）CPU 无合体意图」——复刻已四层同关：`Battle.findCombinePartner`/`inviteCombine`/`startCombineLift`（1649/1688/1741）+ `CpuBrain.canCombineInvite` + `Fighter` 输入消费（450 行）均拦 mode==2，与 C `byte_4B99C8` 强关一致。
- **85 出口悬空卡帧根修**：85 追踪段内落地事件经 `landDispatch` 清 `gravity=0`（C 17787-17792 同样清 +360），z 追踪 `velZ<0→airborne` 再升空不补 gravity；`combineExit85` 只清 velZ → 出口入 51 时 `g=0` 永久悬空（wz 不动、帧卡 25、vx 残留 ±150 漂移）。C 正规通路 = **50/51 入场写 +360=30**（`sub_4097FE` case 0x32/0x33, 13518-13520）——`onEnterState` 补 `gravity=30` + `specialOverlay=false`（+212=0, L13523）；84 出口入 51 同受益。
- **85 隐身闪烁对齐 +176 语义**：`combineHidden` 旧走 `sprite.visible=false` 连影子一起灭 → 视觉像整体消失闪烁；C `+176` 只跳本体绘制、影子常显（sub_40230C 10151）。改并入 `applyBlink` 支（partPool/headPool/weaponSpr 隐藏、shadowGfx 常显），跟随者追踪段隐身同效。
- 回归：BatchFixTest 649/649 + STATEPHYS 全 PASS（新增 85 全程真实 tick 用例：500 tick 内双方退出合体态，出口后 200 tick 必须着地且离开 50/51、隐身归还）。

### 复审续批 3（2026-10）：生存复活 = C 1 态入场待机
- **问题**：生存复活旧走普通 IDLE + `hitStop=40` + `invuln=120/invulnBlink` —— 冻结 40 tick 后 CPU 在剩余 80 tick 内**边闪烁无敌边移动/攻击**（用户报告：闪烁无敌阶段不应可行动，且无敌闪烁应在可行动同帧结束）。
- **C 通路**：`sub_456879`（+11404 倒数到 0）→ `sub_41D697` 复活写 **+428=1（入场待机态）+ +177=1**（L20763-20767）；`sub_402C05` case 1（16302-16322）：帧 `tick/8%3>1?70:3`、**+176=tick/2%2 本体闪烁**、+212=0、**无输入使能**（提交器 default 全清 +396/+400/+404/+408/+412）；`tick>=120` → `+392?51:4` 且同写 **+178=1/+177=0/+176=0** —— 可行动与无敌/闪烁消失严格同帧。
- **复刻实现**：新增 `Aids.SPAWN_WAIT=1`；`revive()` 入此态（`invuln=121` 覆盖 120 tick 递减）并归还合体残留（`isCombineLeader`/`combineHidden`/`combineTarget±Mark`/`carriedBy`/`holdPartner` 对称释放 + `resetMotion`/`hitStop=0` 防冻结卡死与动量漂移）；`tickState` case 1 复刻 +176 闪烁与 120 出口；`resolveFrame` case 1 复刻帧表；`Battle` 复活改走 `revive`；`BattleScene.rerollSurvivalCpu` 不再自写 `invuln/invulnBlink`（改由 1 态持有）；输入分派 switch 无 case 1 → 天然不可行动。
- **生存合体真根因（用户二次复核后实测定位）**：外壳 `BattleScene.mode` 与内层 `battle.battle.mode` 是两个字段——`BattleState` 只写外壳，**内层 Battle.mode 恒默认 0**；而全部合体门（`findCombinePartner`/`inviteCombine`/`startCombineLift`/`Fighter` 输入消费/`canCombineInvite`）读的都是 `f.battle`（内层）——**生存/七面楚歌的合体门形同虚设，CPU 合体攻击照旧发生**。修复：`BattleScene.mode` 改 `get/set` 访问器转发 `battle.mode`（C +116 单字节语义，杜绝再脱钩）。
- **波及面**：内层 mode 读者还有 `CpuBrain` 内圈反推杆生存豁免（L19432 +116≠3 不推）、`Fighter` 屏缘钳制生存豁免（L17003 mode≠3 才钳 CPU）——两处生存特例此前同样静默失效，随本修复一并恢复。
- **生存合体 live 回归**：新增 BatchFixTest 116 —— mode==2 战场、3 名同队 CPU（`sub_4666C5` 同队条件成立）实战 2000 tick，断言全程零 82/84/85 态、零 `isCombineLeader`、脑 `mode` 永不进 7/8（6 为普通导航「跳跃接近」复用别名，非合体独占）、`combineTimer/combineFocus` 恒空。另沉淀 `tools/survival_combine_probe.mjs`（CDP 实测探针，`?battle=1&mode=2` 直达，轮询合体字段）——**修复后 3600+ 真实 tick 零泄露**。
- 回归：BatchFixTest 657/657 + STATEPHYS 全 PASS；StatePhysicsTest 替补入场断言改查 `actionId==SPAWN_WAIT && invuln>0`（原 `invuln==120` 因复活改 121 覆盖递减余量）。

### 复审续批 4（2026-10）：生存复活后敌人隐形
- **问题**：生存战后期所有敌人隐形（用户实测报告）。
- **根因**：`BattleScene` 渲染循环对 80 消滅态写 `f.sprite.visible=false`（对应 C `sub_40230C` 10110 全跳本体+影子），但**复活后无任何代码恢复根可见性**。此前 `sprite.visible = !combineHidden` 每帧顺带恢复；续批 2 将合体隐身改走 `applyBlink`（只切子部件、影子常显，对齐 +176 语义）后该副作用丢失 → 80 写的 `visible=false` 永久残留 → 复活敌全隐形。
- **修复**：`BattleScene.hx` 渲染循环非 80 分支补 `if( sp != null && !sp.visible ) sp.visible = true`（958）——根可见性与 `applyBlink` 子部件闪烁分离管理。
- **验证**：CDP 强杀实测（`?battle=1&mode=2`，保玩家血）：80 隐藏 → 复活入 1 态即 `visible=true` → 待机闪烁期 `combineHidden` 正常交替 → 出态可行动且常显。注意浏览器可能缓存旧 kd.js——CDP 复现须 `Network.setCacheDisabled` 或硬刷新，否则误读为"修复无效"。
- 回归：BatchFixTest 657/657 + STATEPHYS 全 PASS + AUTOTEST PASS、无 JS 异常。

### 复审续批 5（2026-10）：85 合体攻击判定源对齐帧数据
- **问题**：合体攻击属性与受击反应对不上（用户实测）。
- **根因**：`attackBox` 对 85 追踪段给**领队+跟随者**都返 32×32 合成框——跟随者被胶水钉在领队同点 → 受害者同 tick 吃**两次**全额合体伤害，且跟随者按**自己的 +195 流派**取 +240/+248 → 同一招叠出两种不同击飞反应。C 侧（sub_426990 L28588-28595）跟随者追踪段只钉 +328..336/+176，**帧字段不写**——帧冻结在蓄力段 173（CG00 f173 攻击矩形全零、+212 不切流派库）→ 跟随者**无攻击判定**。
- **附带**：领队框旧为合成 ±16×-32；C 用流派库帧数据（sub_443B2A 通用路径）——实测帧数据 TY1-4 恰为 ±16×-32（CG02 f18/19、CG03 f18/19、CG04 f20/21、CG05 f14-16），TY0 为 ±12×-32（CG01 f14/15）。
- **修复**：`attackBox` 删 85 合成框，改 `aid==85 && !isCombineLeader → null`；领队落通用帧数据路径（蓄力段 173/29 全零框天然无判定，追踪段取 specCg[type] 追踪帧矩形）。
- **C 侧核实**（Explore）：跟随者命中属性本应为残留值且多数情况无框；命中后攻方 +474=6 全冻结（sub_408F50 L12652 + sub_4126CE L16670 物理同停）——复刻 hitStop 模型已等价；命中重选 +312=sub_466127（复刻已实现，+453 位图排除已中目标）。
- **回归**：BatchFixTest 660/660（新增：t62+ 领队有框/跟随者无框/端到端单命中+受击反应 ∈18..22）+ STATEPHYS 全 PASS（testCombineInviteModes 第4节改为在真实领队上设目标+补 resolveFrame——85 领队框现读帧数据，须走帧索引管线）。

### 复审续批 6（2026-10）：拳击手 TY1 投技编排修正（正面投 Y 抖动 / 背后投受害轨迹）
- **问题**：拳击手投技两处不对——正面投应有小 Y 轴抖动；背后投受击者位置不对，应从头顶上到脚下（用户实测）。
- **根因 A（57 正面投缺 Y 抖动）**：抖动不在受害脚本（C 59 TY1 L14233-14270 无任何坐标写点）——是**攻方 tick15 `+348=-300`+`+392=1`、tick16 `+348=0`+`+360=15` 的 ~3px 小跳经受害 z 约束传导**（L14008-14017）。复刻 57 TY1 攻方只有 tick1 一条 `dragTo`，跳跃整段缺失 → 受害全程钉死无颤动。
- **根因 B（60 背后投受害瞬移）**：`Battle.hx:718` 对 `heldBy!=null && !needsHeldPhysics()` 的受害**完全跳过 physics()**——60 不在名单 → tick10 的 Z 解除+重力写入从未积分，受害冻结在头顶 24px 直到 tick24 `wz = h.wz` 直接**瞬移**到脚下。且 C tick24 本就**无 wz 写回**（冻结在物理落点 ~7px 悬空至 tick34，L14741-14748），tick35 清约束微弹后自由落体，触地分派 L17615-17622 写 `+336=−v100`（受害**自己**脚下）→44。
- **修复**（全在 `Fighter.hx`，`Battle.hx` 循环无需动——needsHeldPhysics 已在 718 行被消费）：
  - `needsHeldPhysics()` 加 `Aids.HELD_GROUND`——约束吸附管 x/y、自由 z 走物理积分（C 约束消费本就在 sub_4126CE 物理内）；波及面已核：TY0/TY2 全程 z 约束、TY3 受害贴地，均无影响。
  - 60 TY1 受害：每 tick `airborne=true`（C L14730-14732 `+392=1`，否则 !airborne 被地形钳制覆盖头顶钉位）；tick24 删 `wz = h.wz`/`airborne=false` 改纯 vz/az 冻结；tick35 清约束微弹照旧。`syncHeld` 加 `stateArg2!=0 → return`（脱约束后不再贴回攻方）；`landDispatch` HELD_GROUND 支补 `stateArg1==1 → heldBy=null`（C `+304=0`）；另加攻方中断时悬空冻结的重力兜底。
  - 57 TY1 攻方：tick15/16 小跳；`landDispatch` GRAB_MOUNT 支补 `type==1 → stateArg0=1 + Down01`（C L17606-17614 `+436=1`）；tick20-31 `stateArg0==1 && tick%6<=2 → frameOverride=14`（C L13984 F14 打拳闪光帧，平地弧线 ~tick22 落地后可点亮）。
- **回归**：`haxe project.hxml` 零错误；STATEPHYS 重写 `testBoxerBackThrowSequence`（逐 tick syncHeld→physics 驱动：头顶 -2400 → 逐 tick 严格下落 → tick24 冻结在原点不落脚 → tick35 微弹 → 触地 44+heldBy 释放）+ 新增 `testBoxerFrontThrowHop`（tick15/16 跳跃场、受害 z 跟随、落地 +436、F14 窗）；BatchFixTest 660/660 + AUTOTEST PASS、无 JS 异常。

#### 续批 6 追加修订（用户复测后）
- **正面投中段帧状态闪烁**：F14 打拳闪光初版走 `frameOverride`——`resolveFrame` 的 `specialOverlay` 行要求 `frameOverride < 0` 才吃 SeqDef 段 spec 标记（脚本强帧默认基础库）→ 闪光帧 F14 落到**基础库**、与 spec 库 F13 每 tick 异库交替 = 闪烁。修法：F14 判定内联进 `resolveFrame` 尾部（`GRAB_MOUNT && type==1 && stateArg0==1 && 20..31 && tick%6<=2 → frameId=14 + specialOverlay=true`，C L13984 `+204`/`+212` 同写语义），tickState 撤掉强帧杂耍。
- **背后投受害渲染层**：C `+223=攻层+1`（60 受害画在攻方**前面**；59 `+223=攻层−1` 身后）——复刻深度排序只有 `sortY=wy`，受害与攻方同 wy → 次序不定可能画在攻方后。`BattleScene` 深度排序补 `heldBy!=null && aid==60 → sortY=heldBy.wy+1` / `aid==59 → heldBy.wy−1`。
- 回归：构建零错误；BatchFixTest 660/660 + STATEPHYS 全 PASS（`testBoxerFrontThrowHop` 改断言 `resolveFrame()==14 && specialOverlay`）+ AUTOTEST PASS、零异常。
- **正面投受害朝向翻转**：C 受害 59 TY1 `tick==5 → +424 = (+424==0)` 朝向取反（L14252，同 tick 首段伤害）——复刻漏实现，受害全程保持被抓朝向。`HELD_AIR` TY1 支补 `tick5 facing=-facing`；受害帧梯 15/16/17 SeqDef 本就正确。STATEPHYS `testBoxerFrontThrowHop` 补翻转断言；回归 660/660 全绿。

#### 续批 6 追加修订 2（四投技链修正）
- **正面投收尾遮挡（TY1）**：C `+223` 是 wy 平局决胜字段且释放后残留——受害转 44 后仍以"攻层−1"画在攻方身后。复刻原先 `heldBy!=null` 门控偏移在释放后失效 → 按槽序可能压过攻方。新增持久 `Fighter.layerOfs`：59 受害=−1（骑乘段 46..49=+1）；60 受害 TY1=+1、TY0/TY3=−1、TY2 tick<20=+1 其后−1（L14806/14811）；`BattleScene` 深度排序 `sortY += layerOfs`，离链残留不清（C 同义）。
- **功夫家正面投（57/59 TY2）**：旧码由攻方"二次落地"经 `releaseSlam` 结算 → 受害晚一跳才受伤/分离。C 实为**受害每 tick 轮询攻方 +436**（L14300-14311）：见攻+436==1 → 清约束（+436=1）→ 次 tick 吸自己脚下地面+全额 +242（+436=2，L14277-87）→ 再次 tick vz=-200/az=20/+372=±100 弹起（+436=3，L14288-96），落地 → 44。受害 59 TY2 支按 stateArg0 0→1→2→3 重写；攻方 57 TY2 补 `tick≥8 && +436!=0 → +304=0`（L14055）与落地帧 F5（resolveFrame 内联，SO 保持）。
- **柔道家背投方向（58/60 TY3）**：C `+340=+600`，仅攻+424!=0 取负 = **甩向攻方身后**（L14848-14851）。复刻两处释放点（攻方 58 tick16 驱动 + 受害 60 脚本）都写成 `+600×facing` 朝前 → 改 `-600×fdir`。
- **格斗家正投反弹速度（57/59 TY0）**：C tick56 `+340=±100`（受害背向=攻方朝向）并入持久 `+372` **无衰减**——倒地链 +392 残留 1 → 摩擦永不生效，受害贴地恒速滑行到起身。复刻 `decX=-20` 5 tick 归零 → 改 `decX=0` 并新增 `keepSlide`（倒地/起身链 42/44..49 地面摩擦豁免，onEnterState 离链清）。TY2 受害弹起同款 ±100 亦置 keepSlide。（**已勘误**：keepSlide 系误判，见追加修订 3）
- 回归：构建零错误；BatchFixTest 660/660 + STATEPHYS 全 PASS（新增 `testKungfuFrontThrowRelease`：TY2 轮询链 sa0 0→1→2→3/吸地伤害/释放弹起/落地 44 + TY0 释放 ±100/decX=0/keepSlide）+ AUTOTEST PASS、零异常。

#### 续批 6 追加修订 3（落地停滑 + 屏幕缘抖动）
- **正面投受害落地后仍滑行（TY0/TY2）**：修订 2 据「倒地链 +392 残留 1 → 摩擦永不生效」加的 `keepSlide`（倒地/起身链摩擦豁免）系误判——C 落地分派排队 46/44/45，次 tick 提交 `sub_409273` 使能位 switch 对 44-49/59/60 无专案 → default 支 L12976-12984 写 +392=0 → LABEL_565 摩擦（L17865-17871）×50%/tick，倒地数 tick 即停。删除 `keepSlide` 字段/置位/onEnterState 清理/摩擦豁免；释放 ±100 + decX=0 保留（滞空恒速漂移；复刻 integrateZ 触地即清 airborne，次 tick 起摩擦生效，与 C 仅差摩擦/位移先后 ≤0.5px）。
- **屏幕缘有速度抖动**：`physics()` 屏幕缘推回原按**当前位置**判定 → 贴缘有速度时本 tick 先越界（如 8→5）、下 tick 再被拉回 8；镜头卷不动（交叉阻止/卷到场边/多人均速不足）时逐 tick 往复抖动，右场边另有 311/312 的 1px 抖。C 按**试探落点**判定（L16993-17000）→ 改 `postPx = (wx+mvx)/100` 同时供图缘门 v55 与屏幕 x v54，被钳 tick 精确钉在 8/311。
- **屏幕缘分派接入（v52，L17021-17053）**：原 `edgeDispatch` 只挂世界边界钳——落点改判后世界钳不再先触发，不接则分派整体失效 → 改为屏幕缘推回即分派（`edgeDispatch(sign, mv, screen)` 返回本 tick 位移），并按 C 补门：147 需 +436==0、104 需持人链（`holding/heldBy` = +304）且先翻面、120 需未持人；反转支 velX/decX/本 tick 修正位移三者取反；178/179/120 → 34 走 `enterWallBounce(sign, false)` 不掉械（v52 支无 sub_41F6DE，格阻挡路径照旧掉）。Stage01 围绳支仅保留在世界边界兜底路径（C 围绳 = terrain1 阻挡格，由 tileBlockHit 处理）。
- 未接（既有缺口）：v52 支 178/120 的 `sub_41261C` 自伤；Y 越界置 v52 后 88 → 34（L17054-17077）。
- 回归：构建零错误；STATEPHYS 全 PASS（`testKungfuFrontThrowRelease` 改为 TY2/TY0 滞空 3 tick velX 恒 ±100 → 落地 44/45/46 → 8 tick 内 velX=0 且 wx 静止；新增 `testScreenEdgeClamp`：固定相机 WALK 钉 8/311 六 tick 无往复 + dispX=∓3、sx=10 一 tick 钉 8（旧码 5）、61 屏缘反弹、相机 0 时世界缘不双分派、147 +436 门）；BatchFixTest 660/660 + AUTOTEST PASS、零异常。

#### 续批 6 追加修订 4（147 スピンアタック命中变向）
- **落地 A 翻滚技命中无法按方向变向**：C 攻方侧命中回调 `sub_407756` 对 146/147 有专支（L12435-12565，门 = !+268 本 tick 未被击 && +436==0，无防御排除），复刻 `Battle.applyHit` 从未实现。补：147 → +436=1、vx 减半、g=20；按前 vz=-400（续向小弹）、按后 vx 取反 + vz=-400（反弹回头）、中立不改 vz；再按上 vx 再减半 + vz=-500；前/后/上各清 velY（C +376=0）。146 → +436=1、vx 减半（无转向）。输入读 `input.left/right/up` 电平，人机同径。
- **入场 +436/+352 未清**：C 146/147 tick1 写 +436=0、+352=0（0x92 L29528/29531、0x93 L29553/29556），复刻 `applyStrikeEntry` 缺 → 残留 stateArg0 会让命中门永不成立。补 `stateArg0=0; decX=0`。
- **SE 勘误**：146/147/150 tick1 播 `Sliding`（dword_4B9A18，L29537/29561/29637），旧「146/147/149/150 C 侧无 SE」系漏看五参形调用；149 tick1 仍无 SE。`hasCustomAttackSe` 保留四者（抑制默认 Karaburi）。
- **147 周期 memset 删除**：`isMemsetTick` 的 `(t-1)%12==0` 无 C 依据（0x93 memset 仅 tick1 块），重击间隔由 +452=12（`cooldownOf`）承担。
- 回归：构建零错误；新增 STATEPHYS `testSpinAttackHitSteer`（入场清残留 +436/+352、中立/前/后/上/后+上/朝左按右、+436 已置不再变向、+268 门、146 仅减半、147 memset 仅 t1）；BatchFixTest 660/660 + STATEPHYS 全 PASS + AUTOTEST PASS、零异常。
- 旁见未改（与本次无关）：`applyHit` 既有 125/129/84/85/206 攻方支均未判 C 的 `!+268` 门；125 翻越支 C 写 `+348=-300`，现码为 `velZ=-200` 且多一个防御排除门（C 无）。

#### 续批 6 追加修订 5（合体动作/状态对齐 + 出招表审计）
四路只读审计（合体 82/84/85；特技 0x01-0x18 / 0x19-0x30 / 0x31-0x48 + 被动 0x80-0x8C）后分两批修正，C 结论写回 logic.md §2.5 / 状态表 84·85·91·148·188 / §14.5 / §14.8。
- **合体邀请门**：人类改 Select **按住电平**每 tick 判 + A/B 1..4 tick 新按窗 + C 按住（L10495-10505/L10559-10597），旧码要求 Select 边沿与 ABC 同 tick 合键；删复刻自创「Select 单按随机挑衅」（C +556 玩家写点仅 L10563-10571）；+557 归零清 tauntId（L11913-11916）；消费改 `closeWindowA/B/C`（PlayerInput 新增 `selectDown`/`aWindowed()` 等）。
- **85 蓄力段**：`velX=0` 每 tick，±700 仅 (t-1)%4==0 换向 tick（L28326-28348）——旧码 ±700 残留 4 tick（位移 ×4）。
- **84/85 追踪**：X 主轴严格 `|dx|>|dy|`；主轴 `|Δ|<限速` 吸附全 Δ（84 300/60、85 150/60）；副轴与 z 按 permille（L28183-28255 / L28506-28585）——旧码恒写满限速（近目标过冲振荡）、85 z 硬编码 0.15。
- **85 追踪动画**：朝向改 (t-1)%4==0 && v394∈{2,5} 自旋（不再每 tick 朝目标）；帧按 v394%3 **4 tick 一换**（旧 animTick%3 每 tick 变）；t61 同 tick 直落追踪（无独立 t61 梯帧）；跟随者 t61 不再重置帧（冻结蓄力帧）；领队 SO 无条件（旧 `bossType==0` 门）。
- **不可防御 / 选敌前清槽**：84 入场与 85 领队 t61 置 `noGuard`（+255=0，L28272/L28393）+ `Battle.clearHitMarks`（memset +453/+461，L28281/L28408）后再 `pickCombineTarget`——旧码合体可被防御、入场前刚打过的敌人被误排除。
- **双击闩 +416**：PlayerInput X 轴改为 C 状态机逐行移植（L10638-10688），`dashed`=触发 tick 边沿、新增 `dashLatched`=255 电平（松开 ≤10t 保持、下一按住 tick 落回 1）；CpuBrain `dashLatchT` 仿 AI +84 点按（L19659 / L22132-22145）。
- **0x36 すくりゅうII → 188（原未实装）**：新 `Aids.SUKURYU2`；奔跑中闩 255 触发（L11083-11091，优先于 167）；case 0xBC 体（Sliding、+372×2、+352×1.5、+248=-1、每 10t memset、`|v|≤10|a|`→12、帧 245..248）；attackPower 188 = (防+敏/2)/2；188 期间 B→125、0x19 搜 +308。**0x19 ニトロアタック** 改读闩（旧需跑中二次双击边沿）。
- **踢树顺序 + LABEL_797**（L11800-11881）：近身 134 → 0x30 102 → 倒地 148/132 → 0x16 164 → 空中/地面分支；奔跑+0x16 进树；空中 127 也升级 0x2E→181 / 1→144（旧码 0x16 最先、空中无 164、127 不升级；删多余 FALL 支）。
- **0x14/0x15 蓄力门**（L11106-11132）：去方向要求、0x14 先查、`aHoldTicks≥5 && bRelTicks≥2 && cRelTicks≥2`（每 tick 由电平推导，人机同径）、链门 AID{4,5}/{3,4,5}。
- **148 マッハふみふみ**：删 scriptDamage 直扣，改常规框扫描（F55 框 `[-7,-8,6,3]`，F61 无框）+ attackPower=踢、hitType -1（连打无停顿）；+8 加时沿用 hurtFull。
- **154 帧**：`tick≥40?5:tick/4%4+78`（旧 2t/帧循环无终姿），BO2/3 `68..71`/终姿 4。
- **落地取消持械门**（L11133-11157 / L11389-11403）：158 允持 class2 武器（`WeaponEnt.isClass2` = {1,2,7,11}）、200 无武器门、其余空手。
- **149 派生 SE 删除**（C 派生点与 case 0x95 均无 SE）；**reversValue** 仅 0x83 放大一次、0x82 再叠一次（旧码对所有人无条件放大 → 起身快/被抓加时长）。
- 回归：构建零错误；新增 STATEPHYS `testCombineMotionAlign`（邀请/蓄力位移/主轴吸附/z permille/自旋/帧节拍/不可防御/清槽）与 `testMoveListAlign`（闩/188 体/188 优先 167/踢树/空中升级/蓄力门/148 扫描/154 帧/持械门/rev 叠乘）；`testCombineInviteModes`、BatchFixTest 两处人类邀请改走 `applyRaw`，`testAuditFixes` 167 夹具改置 `dashLatched`；BatchFixTest 660/660 + STATEPHYS 22 项全 PASS + AUTOTEST PASS、零异常。
- **审计发现、本轮未改**（已全部在追加修订 7 落实）：~~0x48 テレポート mode 0 定位；0x8A ぼんばーまん 弹跳扣引信门；156 BO2/3 八帧梯缺；合体气场槽第二创建点；+213/+253 未映射字段；0x22/0x23/0x29 细门；applyHit `!+268` 门与 125 翻越 vz~~。

#### 续批 6 追加修订 6（a3+12 方向码语义 + 147 变向块逐行核）
- **a3+12 方向码系受害相对码而非攻方面向**（L40560-40588 核实）：攻 +328<受 +328 →1(击右)、> →0(击左)、同 x →攻 +424（**0/1 布尔朝向**，0=左 1=右）。复刻原 `reqDir01 = facing>0?1:0`（永远攻方面向）→ 改三分支位置比较、同 x 回落 `facing>0?1:0`（我方 facing 为 ±1 号→布尔映射）。受害 +436 = 此码拷贝（L12294）不变。配套修正 BatchFixTest 反身投夹具：双方默认同 x（12000）只会走同 x 回落支 → 受害置攻方左侧（wx 10000/10300）覆盖位置支，预期 +436=0、112 t1 `+436=2×(+436==0)−1` → velX=+400（甩向攻方身后=经典背投）。
- **97→98 翻面是布尔翻转非符号取反**：C `if(a3+12 != +424) +424 = (+424==0)`（L12523-12526）→ 复刻等价 `(reqDir01==1) != (facing>0) → facing = facing>0?-1:1`。旧码 `reqDir01 != (facing>0?1:0) → facing=-facing` 在错误的 reqDir01 下偶合、真语义下两处皆错。
- **147 スピンアタック命中变向块重写**（L12533-12559）：旧码只读 +225 纵电平且 velY 语义错。C 实为 `+436=1、+372/=2、+344=0(意图Y—我方 velY 复刻 +376 动量无对应写)、+360=20`；**+224 横电平** vs +424 布尔朝向：前按 → `+376=0、+348=-400`，后按 → 再 `+372=-+372`；`+225<0` 上 → `+372 再/=2、+376=0、+348=-500`。复刻映射 +372→velX（持久动量）、+376→velY、+348→velZ：`dirIn!=0` 时后按 velX 取反 + velY=0 + velZ=-400；`vIn<0` 再 velX/=2 + velY=0 + velZ=-500。
- **爆弹引信回归改走公共路径**：引信递减已移至 `WeaponEnt.update()` 公共段（C +84 全局递减），BatchFixTest 两处直调私有 `groundRoll()` 绕过递减 → 改 `bomb.active=true + bomb.update()`；WeaponFlowTest 持械大爆弹闪光夹具 fuse 29→30（update 先递减到 29 再判奇偶）。
- 回归：构建零错误；AUTOTEST 全绿 `failedChecks:[]`（statePhysics 含新 `gateAllegiance156AuraBomb`：131 真实派发/双向坡向+阻挡、177/94/96 门、teamHitOf 映射+同队过滤、156 普通/BO 入场+帧梯+t16 清横速、合体气场 130..270 窗+失效、爆弹引信递减/归零爆炸）、BatchFixTest 661/661、weaponFlow/statePhysics/storyFlow 全 PASS。

#### 续批 6 追加修订 7（批 3：瞬移/爆弹引信/156 BO 梯/+213+253/细门/+268 伞）
- **200 テレポート落点**（case 0xC8 L34307-34333 + `sub_42532C` L24503-24616 + `sub_4773CC` L58890-58895）：tick1 打包方向码 `stateArg1 = jx + 8*jy + 9`（+440）+ Teleport SE；帧 `tick/4%2+273`；tick16 `Battle.teleportMove` — mode 0 屏左缘锚 `128·sgn+camL+160`px / 纵深 `rows·(4+3·sgn)/8`（C 三段式 `(x>=0)−1` = 普通 sign，0→0——实现时一度误读为 0 偏负，见追加修订 8），mode 1 自身锚 ±128/±44px；格钳 `[1,cols−2]×[0,rows−1]` 后**曼哈顿菱形环搜**屏 40 格窗内最近可走格（非 1020 墙、无伤害线、terrain≠7——坑不挡），落点格心 `800·c+400`、`wz=−100·地面高−4000`、+392=1；搜尽走 LABEL_47 退化路径。`hurtBox` t<16 返 null 等效 +252=0。旧码自身 ±128px 偏移可落坑。
- **爆弹引信**（+84/+80；武装 L71584-87/L72742-45、递减 L73431、三扣点 L73182-93/L72384-89/L72462-81、爆 L74382-74455）：`WeaponEnt.fuse`（+84）掷出/放下时 `300+rand%300` 武装 + `fuseSnap`（+80 快照）；update 每 tick 递减；触地 −20（持者特技 **0x8A → 归零即爆**）、被打飞转 state7 **仅 type13 −60**、偏转 type11/13 −60 或 0x8A→0；归零 → state8 爆：`+192=(+80−300)/10 + +190/8`、hitType 16/24、+194=3、12 tick 帧序、type13 裂 2 弹。blink 变体按 fuse≥60/≥180 分档沿用。
- **156 BO2/3 帧梯**（L29931-30020）：`<2→87;<4→88;<6→89;<16→102;<19→104;<22→99;<25→100;<28→105;≥28→4`，t16 `+372/+340/+352=0` 急停；普通支 `<5→84;<9→85;≥9→86`；BO 入场 velZ=-500/velX=200/decX=-12/+452=10/ov 关。旧码 BO 走普通梯。
- **+213 命中演出覆盖 → `hitFx`**（提交清 -1 L13080；写点 61/91/97/169→5、159/160/161→24、166→26）：命中结算 `seName(hitFx)` 取系统 SE（5→Hit02、24→Hit04、26→Hit05，L12346-12357 的 dword_4B99FC 支）。C 另有 a3+16/a3+17 → `sub_4747D2`/`sub_42455B` **打击特效变体**支（L12311-15/12340-47）复刻未接——特效类 fx 无此参数化路径，记为已知差异。
- **+253 阵营命中模式 → `teamHit`**（提交清 0 L13079 + 入场重写 `teamHitOf`）：受害飞行体/反弹系 →1（**17/23/24/25 共尾块 L15035**、61、88、**89+135 共 case L28002**、136/137/138、140/141、112、114、118/122、169、178；113 无写点）+ 96 t60 内联写 1；84→2；97 入场回写 0。命中过滤 `atk.teamHit==2→跳过 / ==0→受 friendlyFire 控`（L40533-40547）；CpuBrain `nearestEnemy` 目标 +253≠0 越队索敌、==2 永不（L50507-11）。**复审补漏**：teamHitOf 初版漏 23/24/25 与 89（同享 C 块），已补并进测试。
- **细门**（均 C 锚）：96 = 仅态 15 + 上双击 + 0x27（L11055-61）；94 = 上双击 + 0x22 + !+288!+480 + `(!+304‖AID∈{3,4,5})`，在方向链内奔跑起动之后（L11464-75）；177 = 下双击 + 0x23 + 同形门（L11070-81）；**131 = v54**（L10724-41：`+419==255 && !+392 && +404 && !+304 && !+292 && !+480 && +428!=69 && 脚下坡格奇偶配朝向` {1,3,5}↔424=0/{2,4,6}↔424=1）→ `+372=300f−300(f==0)、+352=+372/−30`；空中 A：助跑跳 DASH 支 `0x11→159 / 0x17→165 / 0x28&&!0x29→97 / else 130`（L11331），RUN/188 支 `0x28→97` 无 0x29 排除（L11300-23）；0x29 另使 130→99 空中抓投（L12471-12518 全谓词 + a3+28=0）。
- **攻方命中 `!+268` 伞**（L934 `else if(!atk.hitThisTick)`）：135 自扣+34 先行；伞内全链 125 TY3 翻越（**velZ=-300**、删防御排除）→146→147→129→149→97→98→130→99→84→85→206，互击同 tick 攻方不再派生反应。
- 回归：`haxe project.hxml` 零错误；AUTOTEST 全绿——**BatchFixTest 661/0**、STATEPHYS 全 PASS（`gateAllegiance156AuraBomb` 覆盖 131 真实派发双向坡/阻挡/69 排/f0 支、177/94/96 门、teamHitOf 全映射含 113==0 负例、allegiance 入场+setStateHard+过滤、156 双梯+t16、气场 130..270 窗+失效、爆弹武装/递减/归零爆、瞬移 t1 打包/f4 帧/t16 落点/t32 出、hitFx）、weaponFlow/storyFlow PASS、零 JS 异常。

#### 续批 6 追加修订 8（200 テレポート 落点偏离修正）
- **用户报告**：もちづき瞬移落点离目标明显偏远。**根因**：`teleportFindCell` 把 C 的三段式 `(a<=0 ? (a>=0)−1 : 1)` 误读为「0 方向偏负」——该式实为普通 sign（负→−1、**0→0**、正→1），`sdx = dx>0 ? 1 : -1` 使中立杆量全部落 −1：mode0 中立落点由屏中+160/纵深一半偏到屏左+32/顶八分位，mode1 中立由自身位置偏到 (−128,−44)，单向输入也带上多余对角分量（如纯右 → (+128,−44) 而非 (+128,0)）。改 `sdx = dx`/`sdy = dy`（dx/dy 已是 {−1,0,1} 的 sign）。
- 回归：构建零错误；AUTOTEST 全绿 BatchFixTest 661/0 + STATEPHYS 全 PASS——瞬移段预期按修正重算（mode1 右杆 (8,1)→(6800,1200)；新增中立用例：mode1 无杆锚自身格 (1,1)→(1200,1200)、mode0 无杆锚屏+160→钳 col8/行 rows/2 →(6800,4400)）。

#### 续批 6 追加修订 9（167 冲刺抓——もちづき「奔跑中前前」瞬移攻击的位置偏差与滑行）
- **用户报告**：もちづき冲刺中按前前触发的瞬移攻击，落点离目标偏远且着地后滑行。**真身 = Action 167**（特技 0x19，非落地取消的 200）：C 中 200 仅 L11152/L11399 两条落地取消入口；奔跑双击链 = `+416==255 && !+480 && v62==10(188映射) && 0x19 && !+288 → +308=sub_457731`（L10837-10843），`+308≠0 → +432=167`（L11092-11095，0x36→188 优先 L11083-11091）。
- **位置偏差根因 = 单位误读**：C tick1 `v337 = 锚wx + 50·sign(+424)` —— **±50 单位 = 0.5px** 身侧（世界坐标 100 单位=1px），且瞬移本身不写坐标：`+372 = v337 − +328`、`+376 = v336 − +332`（剩余位移作本 tick 速度，经逐像素碰撞管线抵达，途中墙/高坎可拦）、`+340/+344=0`、落点 z 按 `−100·sub_446497` 取「更低→落差落地/更高→瞬吸上台」、无墙坑哨兵特判。旧码 `wx = t.wx − facing·5000` 直写 **50px** 外 → 落点偏远 100 倍。改 `bufX/bufY = 目标−当前` 位移（不经 velX——复刻摩擦/decX 在位移消费前衰减会截半），velX/velY 清 0。
- **滑行根因 = 每 tick 重写速度**：C 仅 tick2 一写 `+372 = 100·sign(+372)`、`+376=0`、`+348=0`（L31006-31015），其后 +340=0 → LABEL_565 地面摩擦逐 tick 减半 ≈2px 自停。旧码 `animTick>=2` 每 tick `velX=100·facing` 压过摩擦 → 全程恒速滑行 ~28px。改 `animTick==2` 单写（锚恒在面前 → sign 等效朝向）。
- **补入场 init**：`applyStrikeEntry` 增 167 支 `airborne=false`（提交组 default +392=0，L12976-12983——空中奔跑循环入场同压回地面）；tick1 memset/+248=1/+240 公式/+213=-1/SE 此前已各有通路（isMemsetTick 123..206 组、hitType 表、Battle L1259、提交默认、case 体）。
- 回归：构建零错误；AUTOTEST 全绿 BatchFixTest 661/0 + STATEPHYS 全 PASS——新增 `testDashGrabTeleport`（0x19+RUN+闩→167；tick1 落点恰为 `锚wx−50` 且 wy 对齐；后续 29+tick 总位移 ≤3px 等效摩擦衰减；tick30→SA=4 退出，含 +474 冻结余量）。`docs/logic.md` §3.6c 的 167 条目已按 C 逐行重写（速度位移模型、±50 单位、z 规则、tick2 衰减语义）。

#### 续批 6 追加修订 10（91→162 オーラパンチ——さおとめ意念拳的蓄力判定范围与特效）
- **用户报告**：さおとめ意念拳（特技 0x14，Action 91 蓄力→162 释放）各蓄力阶段攻击判定范围不对、特效位置和样式错误。
- **蓄力档阈值错位（判定范围根因之一）**：旧码按 `chargeTimer%30==0` 每 30 tick 升档（0..3）；C 实为 **`+444==37/75/113` 三档阈值**（L30397-30416）——37→`+248=2,+240=拳`、75→`+248=3,+250=7,+240=2×拳`、113→`+248=1,+250=10,+240=2.5×拳`。+248/+240 无复位持续进 162；+250 档写被 162 入场公共段重置且蓄力 F99 攻击框全零 → 死写不建。现 `animTick` 阈值写 `chargeLevel` 1/2/3，`attackPower` 已按档 1×/2×/2.5×。
- **释放/取消分派补全**：旧码只认「按住 A ≥113 自动放 / 松开即放」；C 另有 **tick≤36 松开 → SA=air?50:4 取消**（未达档不出招）。满蓄 +444≥113 自动释放不变。移除复刻自创的「蓄力中按 C 提前释放」分支（C case 内无 +232 检查；防御存蓄仅 92 有 L30665-30680）。
- **攻击判定范围 = 帧/库分支，非蓄力档直改**：C 162 的 `+248==1 && +195==1`（**满蓄且 TY1**）→ SO=1 流派库 `<4→4;<8→5;<10→6;<21→7;≥21→8`（spec 帧攻击框 ~19px 贴身拳），其余（含非 TY1 满蓄、TY1 未满蓄）→ SO=0 `<4→100;<8→166;<24→167;≥24→103`——**基础库 166/167 自带 ~330px 前向气波框**（CG00 帧数据）。旧码恒走基础库 → 满蓄 TY1 攻击范围错；`resolveFrame` 162 分支门已内联实现。另补 `fieldHit()`：162 且 `chargeLevel==3` → 全场必中旁路（+249，L30507-30509/L38306，在攻击框非零门之后）。
- **hitType**：162 由恒定 0 改按蓄力档 1→2 / 2→3 / 3→1（=C 蓄力期写入 +248 持续值，L360 表已勘正"162 无写点≈0"误记）。
- **特效修正**：旧码粒子 x 偏移恒为负（锚点左侧）+ `param=1` 渲染翻转到拳侧——与 C `+424!=0 时 x 取反、param=+424`（L30449-30453）语义等价但两处都反；现 x 直接按朝向取反到出拳侧、`param=facing`，相位/偏移表不变（`tick%38∈{0,2,6,8}`，(-6,-32)/(-11,-27)/(-13,-20)/(-11,-13)）。**删除 `BattleScene.hasChargeFx` 自创静态光圈**（effect 格 8/9 每 3 tick 交替）——C 蓄力演出只有 38 相位粒子；新增 `auxFx`/`auxFxDir` 字段承载 91 tick1 入场闪（+412=1，`sub_424B7E` 类一次性演出）。
- **杂项对齐**：91 tick1 补 `hitFx=5`（+213=5，命中 SE→Hit05）；移除蓄力档 SE（Click01）与 91→162 转场 SE（Karaburi）——C 无档位音，释放音在 162 `+444==4`（L30524/30556）。162 出口由 SeqTable `case 162:-1` 改为 tickState 分支：满蓄 TY1 支 `tick>24`、普通支 `tick>=28` → SA=4（L30520/30557）。
- 回归：构建零错误；AUTOTEST 全绿 BatchFixTest 661/0 + STATEPHYS 全 PASS——新增 `testAuraPunchCharge`（阈 37/75/113、早松取消 vs 释放、档→攻击倍率/击飞型、满蓄 TY1 spec 库 4..8 vs 低蓄基础库 166/167、满蓄 fieldHit、分支出口 >24/≥28、粒子偏移/朝向）；BatchFixTest 自动释放驱动改 `animTick=113`（C 阈值看 +444 非计时器）。`docs/logic.md` 91/92/162 行、+240/+248/+249/+250 条目已按 C 重写。

#### 续批 6 追加修订 11（意念拳续修——FX 首帧锚点偏差 + CPU 格挡反应）
- **用户报告**：意念拳 FX 位置仍偏差未完全覆盖拳头；CPU 在无法阻止意念拳时应尝试格挡。
- **FX 根因（注册时序，sub_4561A5 L37288-37301）**：C 的特效登记以 **age=−1 入池并同步预跑 `sub_4419F6`** 一拍——type1/17 的 age0 偏移变换（x/y −4/−4）在**登记当帧**已生效。旧码 `age:0` 入池、`updateFx` 次 tick 才补 −4/−4 → **首帧渲染在偏移点右上 4px**（粒子瞬移闪位）。现 `Battle.pushFx` 统一登记（push age:-1 → 同步 `stepFx` 预跑；预跑即死如 type17 属主非 96 则不入池），`updateFx` 复用 `stepFx`；全 9 处调用点（type1×3、15/气泡、17/18/19/20×2）改走 `pushFx`。断言更新：type17 注册字段按 C 注册后值（8−4=4, −6−4=−10）。
- **坐标链再核（无改）**：`sub_49AB05` blit = **左上锚**（`drawFxCell` 同式）、属主投影 `sub_48977D` = `wx/100−cam, anchorY+(wy+wz)/100` = `footY` 同式、8×8 格心恰落偏移点（−4/−4 即半格补偿）、相位/翻转表逐项一致——残留偏差唯首帧 4px 一项。
- **CPU 格挡根因（对象误读，`standoffTick`）**：C `sub_4181B5` L19033-19047 的重置条件全在 **a1+124=fighter+132=AI 自身**（自身无敌/持械/50%弃骰/自身无威胁），旧码全查 `target`（目标）——敌蓄力时 CPU 永远感知不到威胁。改查 `fighter`；`threatNear(t)` 语义不变（`sub_41BB24` L20069-20143 判 t 被威胁）。补 162 满蓄 TY1 支 `animTick≥10` 时 `+257=2` 收招不威胁的门（L30502 写点）；91 蓄力期 `attackDepth=7@75/10@113`（C +250 写点 = 威胁纵深门 L20110）。
- **接近模式退出（C L18945-18956）**：mode2 在自身无敌或目标 AID∈{91,92,94,82} 时 `*a1=0` 停步对峙——`navigate` 目标进入蓄力/合体/やまだ态即不发摇杆（复刻 mode0/2 共驱动），形成「能打断就抢、来不及举盾」的 C 观感。
- 回归：BatchFixTest 新增 37c 段断言 91 tick<37 不防 / 37..100 同纵深160px背向举盾 / >100 纵深错位仍举盾（C 恒真支跳过纵深门）/ 162 同纵深举盾 / 162 满蓄收招段不防 / 纵深错位不防 / 自身无敌不防；`StatePhysicsTest` 粒子断言改注册后坐标。构建零错误；AUTOTEST 全绿 668/0。

#### 续批 6 追加修订 12（投技穿墙卡死 + 85 合体旋转幅度）
- **用户报告**：①投技把人物卡到正常不可达地块出不来；②抱住合体技成功后的旋转动画显示有问题。
- **① 根因（syncHeld 直写坐标）**：C 的被抓约束 `+602..607` 消费端写的是**位移速度** `+372/+376/+348 = 目标位−当前位`（sub_4126CE L16823-16849），经逐像素碰撞管线积分——墙/高坎会拦。复刻 `syncHeld` 三个分支（conMask 约束、54/55 固定抱持、无约束默认位）全直写 `wx/wy` → 攻方面墙时受害瞬移进墙格，释放后卡死。现 `syncHeld(st)` 的 x/y 钉位改走 `moveAxisX/moveAxisY`（同一碰撞语义：WALL 挡、坑放行转下落、台阶容差）；z 仍直钉（C z 约束写 +348 位移等效）。`Battle` 两趟循环传 `map`。
- **② 根因（+372/+376 错映射 velX）**：C 的 84/85 全部水平/纵深位移写 `+372/+376` **缓冲位**（L28326-28348/28526-28576、L28195-28245）——缓冲位不吃地面摩擦。复刻写 `velX/velY`(+340/+344)，蓄力段两人在地面 → `fricA=50` 每 tick 先把位移砍半：±700 对冲只剩 3.5px，旋转幅度腰斩。现 85 蓄力段 `bufX=0/±700·facing`、追踪段主轴钳 `bufX/bufY`、84 追踪同改 `bufX/bufY`（z 追踪 `velZ`/+348 不变）。
- **跟随者拷贝收窄**：C L28590-28594 追踪段跟随者只拷 `+328/+332/+336` 坐标 + `+176=1` 隐身——复刻多余的 `velX/velY/velZ/facing` 拷贝删除（被钉位掩盖的残差行为）。
- **②b 双重翻转抵消（实机验证捕获，旋转不显示的真根因）**：`SeqTable` 的 85 SeqDef 残留旧数据驱动 `turns=[9,21,33,45,57]`，`applyTurns` 在这些 tick 翻 `facing`；而 tickState 相位 2/5 分支（C L28339-28422 逐行移植）在**同一组 tick** 再翻一次——双重翻转抵消，双人永不换位/永不转身，「对穿换位旋转」退化成原地进出脉冲。已删 turns 参数（翻转归 tickState 独占）。实机数值验证：t9/21 翻转后 t13-16 两人互换侧位、相位边界 bufX=±700、距离 0↔14px 脉动、ph4/5 本体隐身影留。
- **断言更新**：既有测试的 84/85 `velX` 断言改 `bufX/bufY`（combineMotionAlign、test 97）；新增 94b（面墙约束钉位被挡在格缘 + 无墙精确到位 + 54 抱持同路径）与 94c（蓄力相位 bufX/帧/转身 + SeqDef 无 turns 结构断言）。构建零错误；AUTOTEST 全绿 676/0。

#### 续批 6 追加修订 13（举起合体失败态 + 合体 QTE 条素材）
- **用户报告**：①举起型合体失败丢出火球（应正常扔出跳跃态）；②合体 QTE 条疑似素材不对。
- **① 根因（releaseThrow 失败支错态）**：C 的被举者释放分派 `sub_417173`（L18068-18126）——`+428∈{44,45}` 举尸 → 0x24→178 鱼雷/else→138；同队&&时窗 → `+432=84`；**其余 → `+432=50` 普通下落态**，初速共用支 `+372=±250/+348=-340/+360=25`。复刻时窗外错用 `BODY_PROJECTILE`(169 人体弹) 且速度 ±500/+400/30——即用户看到的「火球」。现改 `GRAB1`(50) + ±250/-340/g25。
- **② 根因（QTE 条未用素材）**：C `sub_43EEE5`（L35842-35862）画的是 **System02.bmp 格**——条格 `dword_4B91E4`=(104,8,40,8) 实心条 + 游标格 +1=(136,16,8,8) 黑色 I 形，槽位钳 [0,280]×[0,168]。复刻用 `h2d.Graphics` 手绘白框深色底+黄/灰游标，还加了原版没有的命中窗绿色填色。现改 `Assets.system02.sub()` 真格绘制（屏位换算 scrollX + C 钳制；命中窗恢复不可见——C 的 QTE 挑战就是窗不可见）。
- **断言**：新增 96b（时窗外→SA=50+初速断言、时窗内→SA=84 对照）。构建零错误；AUTOTEST 全绿 680/0。

#### 续批 6 追加修订 14（故事准备室双角色衣色）
- **用户报告**：故事模式 Anteroom 两角色衣服颜色不一样。
- **根因**：C `sub_45DC7E` L48235 对两角色均调 `sub_478523(FileName, 0, skinId)`——a2 恒 0 = **均用 01pPalette.bin** + SkinColor(skinId) 覆盖；复刻 `makeSprite` 按 `playerIdx` 选板（2P→02pPalette）致衣色不同。docs/logic.md:1003 早已记对，是实现偏了。
- **修复**：`palIdx` 恒 0；缓存键随改 `*_p0_*`。playerIdx 参数保留但不参与调色。
- **实机验证**（`?anteroom=1` + skinId 注入 + WebGL 截图像素定量）：两角色制服同值 (255,162,0)；01p/02p 调色板仅 idx2 不同（白 vs 蓝 (90,135,191)），画面无蓝 → 两精灵均为 palettes[0] 构建；肤/关节色精确等于 SkinColor.txt 对应条目。
- 构建零错误。回归无新增断言（渲染层改动，确定性测试不覆盖调色路径）。

#### 续批 7 修订 1（屏缘自伤 + CPU 索敌/合体走位 C 对齐）
- **屏缘自伤（B1，v52/v87 分派补全，`sub_4126CE` L17003-17311）**：①世界 X 界与地形墙挡支——AID 178/120 补 `sub_41261C(+242, +316)` 自伤 + Down02 + →34（C L17033-17044/L17267-17280）；179 两支均静音无自伤（旧码墙挡支误播音）；②**AID 88（同队弹体）新支**：X 界/墙挡/Y 界三处——`sub_41261C(+242, 0)` 无归属自伤 + **Hit02**（dword_4B9A10，与 178/120 的 Down02 不同音）+ →34 不掉武器（C L17054-17077）；方向取当 tick 位移 `tickMvx`（≈+372）否则按屏位。③墙挡支补叠持链解绑（heldBy+holding 双向清）。新增 `mateFlyHit(dir01)` 帮手；Y 世界界钳与 `moveAxisY` 阻挡均接 88 分派（`subActionId!=34` 防同 tick 重复触发——C 的 v52/v87 双标志同构下各发一次为合法，跨 tick 重复才需挡）。
- **CPU 索敌改随机（`sub_41B465` L19826-19871 精核）**：C 的选敌 = `rand()%(敌队组数)` 挑组 → `rand()%组内存活` 挑成员——**无距离/朝向/+253 过滤**，有效性仅 `+428!=80`（78/79 尸身仍可选，供走近抬尸）；己队组无条件跳过（与 FF 开关无关）。复刻旧 `nearestEnemy` 最近偏置已换 `pickTarget`（Map 组桶→两级均匀随机）；目标有效性复检（`navigate` L264）同步放宽 `gone()`→`!=DEAD_GONE`。
- **mode 6/7/8 语义勘正**：C 的 6/7/8 全是合体邀请走位（应答 `sub_4210E3` a4=1→6/2→7；发起 `sub_421175` A→8/B→7，+132=600/+128=同伴），decide 只写 0/2/3/4——旧表「跳跃追击/保持距离/角落围堵」是把邀请走位代码误标为独立追击模式。复刻清冲突：跳跃追击意图（远距+跳技空中续按 AB）从 mode 6 拆到独立 `jumpPursuit` 标志，行为不变、不再污染邀请判定。
- **mode 6 跳上肩支（C L19324-19359 补接）**：举起应答方在落点预测（自身+vel×airTicks，airTicks=jumpVz/15−7）距邀请者 <4px×≤5px 时 A+B 满跳接近（`jumpLandsOk` 门沿用），近距清 X/Y 杆防漂移。**mode 8 发起者走位勘正**：C 无 80px 距离门恒按 sign(Δ) 走位（非原地等待）——复刻由「站桩+面向」改为向接应者走位+纵深对齐。
- **回归**：新增 70b 段（索敌不选己队/80 态排除/远近敌同概率分布/78 尸身可选）。构建零错误；AUTOTEST 全绿 **695/0**。

#### 续批 7 追加修订 2（93 火球投弹体回打投掷者）
- **用户报告**：国夫火球投（93 ひのたまスパイク→受害 111→169 人体弹）有时会碰到自己打出去的火球被击飞。
- **根因**：C 169 tick1（L31277-31289）次序 = memset(+453/+461) → `+316=+304` → `+453[槽位(+304)]=-1` 封锁投掷者 → `+304=0`——**投掷者指针 +304 在 tick1 尾才清**。复刻 111 转换支（Fighter.hx 旧 L1169）在 `setState(169)` 前先 `heldBy=null` → 链式提交同 tick 补跑的 169 tick1 读到 heldBy==null → `throwFrom`/`blockHitPair` 全跳过（死代码）→ 弹体对投掷者无封锁，几何重叠即回打（"有时" = 仅当释放后一帧内仍在判定框内）。122 链（VICTIM_OVERHEAD）本就保留 heldBy 到 169 tick1，故仅 93 链发病。
- **修复**：①111 转换支不再清 heldBy（+304 存活至 169 tick1，与 122 链同构）；②169 tick1 补 `clearHitMarks`（C 的 memset +453/+461 旧码缺——受害旧命中标残留会让弹体错漏目标）且次序对齐 C：memset → throwFrom=heldBy（无条件，无持者清旧值）→ blockHitPair → heldBy=null。
- **回归**：新增 10b 段——真实 111→169 链式提交后断言 actionId=169 / throwFrom=投掷者 / heldBy=null / 初速 ±700·700，冻结同点后 detectAttacks：投掷者 HP 不变 + 同点第三方照常命中（封锁仅定向、不豁免队友/旁人）。
- 构建零错误；AUTOTEST 全绿 **701/0**。docs/logic.md 169 入场条目补强（memset 双数组 + 封锁次序 + 「+304 tick1 尾才清」约束）。

#### 续批 7 追加修订 3（人体鱼雷滑行/自伤 + 冲刺跳取消门 + 二段跳）
- **用户报告**：①くまだ（0x24 にんげんぎょらい）举投B扔出的鱼雷会打到自己；②鱼雷落地不滑行直接起身；③柔道(TY3)冲刺B跳跃高度待核；④冲刺A/B能否跳取消。
- **① 释放链投掷者封锁（sub_417173 L18068-18126）**：C 敌体释放三支都写 `+304=+316=投掷者` 且 `+453[投掷者槽]=-1` 定向封锁（0x24→178 支 L18082-18084 memset+封锁同序；136/137 支 L18138；138 支靠 +304 留存走扫描跳过）。复刻全未写 → 鱼雷低速(+372=±150)贴脸释放即回打投掷者。现三分支统一 `throwFrom=this` + `blockHitPair(v,this)`；178 支按 C 补 `clearHitMarks` 前置 memset。
- **② 贴地滑行（0xB2/0xB3 tick 体 L31593-31648 + 落地组 L17738-17750）**：复刻旧码 178/179 落地并入「触地即倒」组转 44/45（起身），且无逐 tick 驱动。C 落地分派中 120/178/179 同组：只吸地清 z 系 **留在原态**，着地时每 tick `+340=±4·(+424)` 写入（摩擦门要求 +340==0 → 永不摩擦，贴地持续微加速滑行），`+372` 受 +380 **单向穿越钳**（未达上限越界才钳、已越不拉回——L16922-16940 语义勘正）。现：landDispatch 120/178/179 贴地保持；tickState 新增 178（着地 +340 驱动 + 帧 F162/163 每4t 交替）与 179（每 tick +340 含空中 + 反向 ×9/10 收敛 + 着地跳取消 + F164/165）；地面摩擦豁免表加 178/179。
- **周期 memset 相位勘正**：C `tick>8 && tick%8==0` → {16,24,32..}，旧码 `(t-1)%8==0` 差 7 tick → isMemsetTick 修正。hitType 178/179 改 -1（C tick1 `+248=-1` 连打型，旧表缺失走默认）；attackPower 178=projAtk（释放时存入 (投+受害防)/2）、179=防。
- **③ TY3-125（柔道滑踢, L27084-27099）**：tick1 `+348=-400/+360=30/+392=1`（低跳滑踢）+ `++238`（滑踢自耗一段跳计数）+ `+400` 仅 `++238≤1 && 技0x86` 回写——即**带空中杀法(0x86)的 TY3 角色滑踢可跳取消、其余不可**。入场支已按此实装（stateArg2 存使能，tryDashJumpCancel 消费）。
- **④ 冲刺跳取消门（sub_402C05 L10955-10993 + +400 写点表）**：C 跳门 = A+B 双按窗 && +400；+400=1 的按态表 = {3,4,5,6,10,11,188,125,126,131} 全程 + {97,164} 仅 tick1..4（t5 清 0）+ 179 着地。复刻旧 tryDashJumpCancel 是近似白名单。现按态表重写：{125,126,131,166} 恒可、{97,164} t≤4 窗、TY3-125 走 stateArg2 门、179 着地可跳；131 补入 tick() 输入分派既有的 AB 支（L706）。
- **附带修 1（SA=8 惯性跳表缺 131）**：tryJump 的 momentumJump 表补 AIR_DASH_KICK(131)——C 表 {10,8,125,126,131,166,97,142,143} 原缺 131，空中冲踢跳取消会得到垂直跳而非惯性跳。
- **附带修 2（二段跳接线 + 门序）**：`+238`(airJumpCt) 空中跳计数——入 7/8 自增、落地清 0；技 0x86(くうちゅうさっぽう) 持有者在 7/8 `animTick≥8 && +238==1` 时恢复 +400 使能 → 恰好多一段跳（再跳 ++→2 不再回写，杜绝三段）。**门须在 airControlLite 之前**——否则 pressedA 先被空中拳吃掉，A+B 永远到不了跳支（单 A 落空仍正常走空中拳）。
- **回归**：新增 10c（0x24 释放链全字段：178/初速 ±150/-340/g30/+316/+242=投/2/+240=(投+防)/2/+453 封锁定向性 + 落地贴地保持 + +340 驱动 + 帧交替 + memset 相位 {9✗,16✓} + 无技对照 138 ±250/g25 同封锁）与 10d（TY3-125 入场物理/++238/无技拒跳/有技放行、TY0-125 全程、131、97 t≤4 窗、0x86 二段跳+三段拒、无技无二段）。StatePhysics 179 断言 400→404（入场±400 + tick1 +340 驱动，C 同构）。构建零错误；AUTOTEST 全绿 **727/0**。

#### 续批 7 追加修订 4（151/152 落地弹起闪攻击帧——渲染侧二次 resolveFrame × 落地分派清 +436）
- **用户报告**：やまいし(技8→151 断头台)与えびはら(技9→152 肘击)的下落攻击在触地弹起时闪一帧肘击/重压姿势。
- **根因**：复刻一逻辑 tick 内帧被解析两次——`commitState` 尾部 `resolveFrame`（逻辑帧，供攻击判定读矩形）与 `BattleScene` 渲染段二次 `resolveFrame`（L957，显示帧）。二次落地 tick 序列：commitState 按 `+436=1` 解析 F6（正确反弹帧）→ physics 落地 → `landDispatch` 旧码 `stateArg0=0` + `setState(3/13)` pending → **渲染重解析时旧 AID(152) + 已清 arg → 跳过 F6 覆盖 → SeqDef 常量帧 54/67（攻击姿势）闪一帧** → 下一 tick 才提交新态。CDP 逐 tick 采样坐实：落地帧 `[152, tick34, frame=54, arg0=0, airborne=0]`。
- **修法**：删 landDispatch 151/152 支的 `stateArg0=0`——C 落地分派对 +436 只读不写（L17743-17749），下次入 151/152 由入口 case 清（L2886）；13/3 不消费该字段，残量无害。落地 tick 渲染重解析保持 arg≠0 → 帧恒 F6。
- **同类排查**：resolveFrame 中 +436 键控覆盖仅三处——61(stateArg0==1→F28，落地置位不清，无窗口)、57 TY1/TY2（走自身支不经清 0）、26（地面翻滚无落地分派）——均不踩坑。
- **回归**：StatePhysics jumpSpecials 断言改 C 语义（分派后 `resolveFrame()==6` 覆盖 pending 窗口即本 bug 回归点；`stateArg0==0` 旧断言删）；浏览器实测落地帧 F6 无闪帧。构建零错误；AUTOTEST 全绿 **727/0**。
- **缓存坑**：Chrome 对 `bin/kd.js` heuristic cache 不重验证，`location.reload()`/URL 改 query 都可能跑旧码——务必 `node tools/cdp.mjs reload`（Page.reload ignoreCache）或比对 `f.landDispatch.toString()`。

#### 续批 7 追加修订 5（接击窗 +222 武装归位——attack() → 输入分派层）
- **用户报告**：武器飞行中按住 A/B 就能接住武器，疑与原版不符。
- **C 语义（sub_402C05 L10801-10811）**：`+222` 武装门 = `!+188(bossType==0) && !+304(无抓投链接) && !+480(空手) && (v59‖v55) && +428∈{3..8}` → 置 3（特技 0x85 ドッジテク +3=6），每 tick 递减（L11904）。**人类 = 键计数新按窗**（+230/+231 按住 1..4 tick，v59=`0<+230<5`），**CPU = 虚拟键电平**（L10411-10412 例外：无新按窗，按住恒新按）。武装在输入分派层、与攻击/拾取分派独立——新按当 tick 无论是否出招窗口都在；AID∉{3..8}（奔跑 10/攻击态/被抓）按键不武装。
- **复刻旧码错位**：武装挂在 `attack()` 内 `if(!holdWeapon) catchTimer=3/6`——即**任意 attack() 调用都武装**：奔跑中按键（AID10，C 不武装）、空中攻击、特技/抓投派生、非输入路径出招（爆气/骑乘/投械）全部武装接击窗；且攻击链持续出招时反复刷新 → 等效「按住/连打永续接击」。
- **修复**：`attack()` 内武装行删除；在 `tick()` 输入分派层（合体邀请块之后、状态 switch 之前，对应 L10801 位序）按 C 四重门武装：`bossType==0 && holding==null && heldBy==null && !holdWeapon && AID∈{3..8}`，人类 `aWindowed()‖bWindowed()`（=+230 按住 1..4），CPU `aDown‖bDown`（电平）。递减仍在 battle 层 L795。
- **拾取扫描（tryPickup→findWeaponNear 空中接）保持现状**：与 C L11025-11036 的拾取链空中接对应，键臂走既有 recentA 按压窗惯例（比 C 的 v59‖v55 1..4 tick 宽至 ~8——项目输入惯例，不在本轮收窄）。
- **回归**：新增 `testCatchWindowArm`（WeaponFlowTest）七支——①待机新按 A 武装 3（同 tick 拳照常启动，武装与出招独立）；②按住 30 tick 不再武装（出招中+回待机后恒 0，递减在 battle 层单测手动归零只看武装写点）；③奔跑 10 按键不武装；④attack() 直调不武装；⑤0x85→6；⑥空中 7 仍武装；⑦CPU 电平按住逐 tick 武装（stub 脑）。
- 构建零错误；AUTOTEST 全绿 **727/0**（catchArm 子项实跑通过）。docs/logic.md 字段表 +222 行勘正（旧标「挑衅/表情计时」系误标）。

#### 续批 7 追加修订 6（CPU 蓄力拳应对四修 + 投技朝向锁 + 主动抓投门对齐）
- **用户报告（六连）**：CPU 无法正确处理蓄力拳/意念拳；见意念拳不防御只顾捡武器；发现意念拳即站桩等到末帧才防；CPU 投技开始后还能改 X 朝向；拳击手正面投偶尔倒下方向不朝己；A+C 抓投疑似太宽、CPU 成功率高。
- **① 对峙防御被 picking 跳过（L259 旧码 `if(!picking) standoffTick`）**：C L19033-19047 的对峙块在函数顶层**每 tick 求值**、凌驾任何模式——mode 3 捡武器意图时旧码整段跳过 → 敌 91 蓄力全熟视无睹。现无条件调用；且守卫当 tick (`inp.cDown` 已写) 抑制拾取/道具 A 键写入——否则 CPU 电平 pressedA 与 cDown 同 tick 复合成 A+C 抓投抢走防御（C 里 +230 电平>4t 不算新按故无此复合，复刻 CPU pressedA 恒"新按"须显式抑制）。
- **② mode 3 接近段误蓄力（旧码 `inApproach` 内每 tick `aDown`）**：56×40px 接近窗全程按住 A → `aHoldTicks>=5` 喂满蓄力门 → 技 0x14/0x15 的 CPU 捡武器途中必触发 91/92 误蓄力，随后脑续写 aDown 拖到 113 自动释放。C 的 AI 拾取键 `+153` 只在道具处写。现 `aDown+pressedA` 仅 `inPickup`（≤8px，=findWeaponNear 扫描窗）内写；技 0x14/0x15 误进 91 后次 tick 即松手取消（≤36 取消支），无损害自愈。
- **③ 敌 91 冻结解除（C 冲断支 L19580-19614 补）**：旧码 `t.actionId∈{91,92,94,82}` 即 `return` 全冻 → 站桩到末帧才防。C 里 mode 2 退出（{91,92,94,82}）之外另有**冲断支**：目标==91 ∧ 自身 `+188==0` ∧ 异队 → `+84` 消耗一次性 `+141=sign(Δx)` 朝目标（奔跑中反推杆刹车、|Δx|>32px 压 +142）——「能打断就冲、来不及举盾」。现 91 移出冻结清单走正常接近+攻击分派（<37 可打断），92/94/82 仍冻结；威胁窗由 standoffTick 独立举盾。
- **④ faceToward 接 +412 白名单（朝向锁）**：旧 `facingLocked()` 只锁 10/11——`faceToward` 直写 `fighter.facing` 绕过 C 的 `+412→+424` 使能门 → 投技/持人/倒地态（57/58/52/53/56/44-48…）AI 导航把攻方朝向改写 → 受害经 dragTo 焊接被挪到另一侧 → 「投技中换向」与「拳击手正面投倒下方向不朝己」同源。sub_409273+态内写点全表：恒 1={3,4,5,6,7,8,12,13,51,56,162}、tick 门=50(t≥5)/91/92/163(t≥1)，其余 0 → `facingLocked` 按白名单重写，AI 模拟 `v61→+424` 镜像的允许窗口。**注意**：不修 isStrikeState——52/53/56 持人态脑仍须写 pressedA/方向走投技转换/举头顶（C AI 在持人态照常决策），只禁换向。受害 59 TY1 核实：C 无入场 +424 写、无释放速度，tick5 `+424=(+424==0)` 翻面+原地瘫倒（L14233-14270）——复刻实现一致，残留异常即攻方换向焊接错位。
- **⑤ 主动抓投门对齐（C L19394-19429，doc 旧记「目标有反击技(+99)」系 `rand()%99` 误读）**：真门 = mode∈{0,4}（外链 mode≠2 ∧ 内否决 mode≠3）∧ +396 行走态 ∧ 400≤|Δx|<1600 ∧ |Δy|<500 ∧ **Δz==0** ∧ `rand()%99<50` 固定 ~50%/tick——**无反击技区分、无人格 grabPref**。复刻旧码：counter 技→50%/否则 grabPref(25%)、缺 Δz 门（跨高度也能抓）、mode≠3 太宽（mode 2 接近态也抓）→ 跨高度+接近态高频成功 = 「成功率很高」。新增 `canActiveGrab(t)` 统一死区支(4..10px)与中带支(4..16px)；findGrabTarget 判定本体（射程/纵深/面前/排除表）已核对与 sub_447276 一致未动。
- **回归**：BatchFixTest 新增 37d（mode3 中 91@50 举盾不被 picking 跳过、守卫当tick不写A、aDown 仅拾取窗、+412 白名单含投技锁、抓投 Δz/mode/行走/~50% 门）；StatePhysics 20px 边走边按A 旧断言改「走但不按A」（旧行为即事故源）。构建零错误；AUTOTEST **743/0** 全绿。
## Web 发布打包管线：Kd pack 模式 + assets.pack (2026-09)

- **背景**：散文件模式下启动 ~74 文件经 `Kd` 串行队列逐 fetch、全场 ~360 文件 ~34MB（BGM 26MB 8-bit PCM）；每文件一个 HTTP 往返是加载耗时主因。
- **实现**：`tools/pack_assets.mjs`（node 零依赖）扫 `Graphic/Data/Stage/Demo/Sound/BGM/` 全量 + 根部 `*.txt/ini/bin/dat` → 拼 `core.pack`（268 项 4.2MB）与 `bgm.pack`（39 项，wav→mp3 经 ffmpeg `-ac 1 -q:a 6` → 26→7MB），写内容寻址 hash 文件名 + `manifest.json` 路由表 + `.pack.gz` 预压缩（收益 <5% 不出 gz，如 mp3 包）。`Kd.fetch` 收口改造：首请求静默拉 manifest，清单内路径整包一次入内存后 `bytes.sub` 切片返回；manifest 404 回退散文件（开发零改动）；清单外路径（Replay.bin 等）仍走 HTTP 保可选语义。`.pack.gz` 用浏览器 `DecompressionStream('gzip')` 解压——任意静态主机生效无需服务器配置。
- **BGM mp3 透明化**：manifest 键名仍 `BGM/x.wav`、载荷 mp3——`hxd.res.Sound.getData()` 魔数分派（`I`/0xFF→Mp3Data→decodeAudioData）游戏代码零感知；SE 保 wav（精确定时，仅 ~1MB）。
- **附带**：`Assets.checkDone` 超时 20→60s 覆盖大包慢速；index.html 加 `<link rel="icon" href="data:,">` 消 favicon 404；`.gitignore` 加 `game/assets/`。
- **验证**：启动请求 74+→**4**（index/kd.js/manifest/core.pack.gz 0.5MB），标题 BGM 触发第 5 个（bgm.pack 7MB 惰性）；传输 34MB→~7.5MB；dist 独立服务零缺失启动；pack 模式 AUTOTEST **743/0**；隐藏 assets 后散文件回退照常。流程文档见 `docs/packaging.md`。
  - **修订（缩略图失踪修复）**：pack 缓存命中路径必须保持 fetch 异步语义——`ensureManifest`/`ensurePack` 命中时经 `defer()`（Promise 微任务）投递回调。同步回调会使 StageSelectState.build() 里 `Kd.load` 入队后立刻回调 → `placeThumb` 赶在 `strip` 创建（build 尾部）前执行 → `strip != null` 守卫跳过 addChild → thumbs[] 有值但场景树无节点 → 选图缩略图全灭且无报错。散文件模式天然 promise 异步故不触发。
  - **修订2（双斜杠路径 404）**：Demo 脚本资源路径写 `Graphic\x.bmp`（Windows 双反斜杠），`DemoPlayer.path()` 逐字符转 `/` 后成 `Graphic//x.bmp`——服务器松散解析 `//` 时散文件模式无感，但 manifest 键单斜杠 → pack 模式漏配 → 回退 /KD/ → dist 下 404。KK_Result1/3 演出链（CheerGirl_Face/Body、KK_Result*.bmp、*_CG/TP.dat）全灭即此因。`Kd.fetch` 入口统一归一化（`\`→`/`、去重 `//`、剥前导 `/`）后全命中。另：`BGM/Stage11/13.wav`、`Stage11_Obj.txt` 为原版固有缺失（BGM 仅 00-08）→ SoundBank 回退 Stage00，非打包问题。

#### 续批 7 追加修订 7（さわぐち冲刺A——187 冲刺翻滚腾空修复）
- **用户报告**：さわぐち的冲刺A技能实现有错误，原版冲刺A会有Y轴的速度（上跃翻滚，复刻旧版贴地平滚）。
- **映射**：さわぐち特技 `{1, 0x35}` → 奔跑 10 中按 A 走 **AID 187 冲刺翻滚撞墙**（拳树 L11316 支，入招时 `+436=+444` 捕获奔跑tick）。复刻旧码：dispatch/+240 威力/`+436` 捕获已对，但**物理入场全缺**——无 +392/+348/+360/+352 写点 → 全程贴地、无腾空、24 tick seq 走完计时退出。
- **C 规格**（case 0xBB L33135-33171 + 提交组 L12885）：**提交器 `sub_409273` 把 187 列入 +392=1 空中组**（与 127..130/147/155-159/178/179 同组；+400=0 不可跳打断）；tick1 `+352=0`（奔跑水平速不衰减）、**`+348=-500-+436`（垂直上跃初速，奔跑越久跳越高）且 `|2·+372|<|+348|` → `+348=-|2·+372|`（上跃被 2×奔跑速钳制）**、`+360=30`、memset +453/+461、+240=1.5·拳+敏·拳·跳/10000+(+436)·拳/180；每 `+444%4==0` 播 Karaburi(dword_4B9A08)；**无计时出口**——空中落地走 default（L17814-17829）→13，且 default 支只清 +352/+356/+348/+360 **保留 +372/+344** 滚速滑入收招。
- **修复**：`applyStrikeEntry` 新增 187 支（velZ 公式+钳制、g30、decX=0、airborne、clearHitMarks）；`tickState` 新增 187 支播周期 Karaburi（tick1 默认挥空音由 hasCustomAttackSe 抑制——C tick1 无 SE）；`transitionTick` 187→-1（无计时出口，仿 129/130 空中组）；`SeqTable` 187 `loop=false→true`（C 帧公式 `444/4%6+239` 无限滚帧）；`landDispatch` 新增 187 专属支保留 velX/velY 入 13（旧 default 支连 vx 一并清零——C default 不清 +372）。
- **回归**：StatePhysics 新增 `testRollCrashVelocity`——①分派+腾空+`velZ=-530`(跑30tick)+g30+decX0；②钳制支 `|vz0|=800>|2·vx|=400→-400`；③滞空全程 wz<0 实升、落地→13 且 +372 保留。构建零错误；AUTOTEST 全绿 **743/0**。docs/logic.md AID 表 187 行补全（原仅「+348 按高度钳制」）。

#### 续批 7 追加修订 8（やまだのじゅつ——94/176 悬浮弹射体补全）
- **用户报告**：やまだ的上上触发的山田之术没有实现。
- **定位**：特技 0x22 → ↑↑ 闩（+420==255）触 AID 94（拳树 L11465-11476 支：技 0x22 ∧ +404 ∧ 无举持 ∧ 空手 ∧ 地面）。复刻旧码：dashUp 闩/94 分派/94→176 链/176 seq 全在，**唯独实体驱动 `sub_464C06` 整段缺失**——旧码只有闪光+姿势，场上武器毫无反应。
- **C 规格**（sub_464C06 L50868 → sub_494D01 L72700-72800，实体槽 196B）：**mode0**（94 入场）收编场内躺地武器（`+12==0` ∧ x/y≥0 滤 parked）为 `+12=5` 悬浮（属主+56=术主）；**HOVER** 原地垂直升浮（`+128=-150` 升 25-34 tick → `-70` → ±5 bob，x/y 不动，不自伤不参与命中），owner 离 {94,176} 每 tick 自检自动释放坠落；**mode1**（176 入场）对悬浮件齐射——随机合格敌（sub_464AC9：非己/+177==0/异队或みかたどうし）弹道 `(目标−弹体−{0,0,800})/(5..14tick)` 匀速直线无重力、伤害 `武投×威力/100+50`、术主免疫；**mode2** 无害坠落（受害 L12326 非格挡支 + HOVER 自检）。
- **实现**：`Battle.yamadaWave(f, mode)` 三段分派 + `randomTarget` 随机索敌（不用 findNearestEnemy——C 是 rand 选）；`WeaponEnt` 新增 `case HOVER`（升浮/bob/owner 自检释放，相位基准校正 = 顶层 `phase++` 后 case 见 phase==1 即 C `+156==0` 首 tick）；`Fighter` 94/176 `applyStrikeEntry` 调 mode0/mode1、`hurtFull` 非格挡支对 `subActionId==94` 调 mode2。
- **回归**：`testYamadaJutsuWave`（StatePhysicsTest ~L3116-3225）全链覆盖——真实 ↑↑ 输入闩与 94 分派、mode0 收编（场内躺地→HOVER、parked/被持排除）、HOVER 升浮 bob 与 x/y 冻结、命中中断 mode2 无害化（hitOk=false/az30/roll255）、owner 离态自释放、94→176 链、mode1 齐射（FLY/匀速无重力/伤害/术主免疫）、无目标退化 mode2。AUTOTEST **743/0** 全绿。docs/logic.md AID 94/176 行 + 武器节 L432 悬浮弹射体段已补全规格。

#### 续批 7 追加修订 9（AID 201 伤害 / 勝抜き Config 隔离 / 白闪层序 / headless 测试）

- **AID 201（BO 超杀 A）伤害未消费**：`Fighter.hx` case 201 tick1 写入 `projAtk = 拳×2.5 + 拳×跳/100`（L34601-34604），但 `Battle.attackPower()` 无 `case 201` → 落 `default: punchVal()`，实际只按普通拳结算。补 `case Aids.BOSS_SUPER_A: projAtk>0 ? projAtk : punchVal()`；BatchFix 101 增写入值与 `attackPower()` 消费值双断言。
- **勝抜き规则不再写穿全局 Config**：旧 `MenuState.applyKnockoutConfig()` 把 `itemSpawn/weaponCount/terrainDamage/deathTerrainMode/comboMove/friendlyFire` 写进 `Config.*` 并 `save()`，而普通对战/故事模式的 Battle getter 默认回退 `Config` → 打完勝抜き后设置被静默改写。现改为 `KnockoutData.applyBattleRules(battle)` 注入单场 `*Override`（新增 `Battle.itemSpawnOverride/itemSpawn`），`applyKnockoutConfig` 只持久化 `kk*` 专用字段。`BattleScene` mode 3 在编成前调用；`CpuBrain` 持队友合体邀请门改读 `fighter.battle.comboMove`，避免 AI 绕过单场合体开关。
- **白闪对齐 C（并勘误「震屏」）**：`sub_451A0A`（L43162-43186）只清伤害线条带、隐藏 type=1 物件、置 `+2544=1/+2545=0`，**全文件不存在镜头震动字段**；`docs/logic.md` §3.6a/§6.2d/§6.4 与 `remake.md:107/114` 的「Opcode 2 震屏」均为旧误读（Opcode 2 实为单格地形重推导）。白闪语义 = 逻辑 tick 与渲染帧各 `++` 一次、阈值 4、颜色 `(tick/2)&1`（首帧黑），320×176 位于背景之上/角色之下。复刻：`Battle.updateFx` 阈值 8→4，渲染侧再 `++`/阈值 4 清零；极性改 `floorFlashWhite()`；闪层从 `root` 末尾改挂 `stage.root` index 1（bg 之后、obj/char 之前）并 `x=floor(scrollX)` 抵消滚动。BatchFix 增相位断言；CDP 实测 flashIdx=1 < charIdx=2。
- **headless 测试固化为项目约定**：`AGENTS.md` 与 `README.md` 已写明浏览器测试一律 headless Chrome（`--headless=new --remote-debugging-port=9222 --use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader`），所有 `tools/*.mjs` 仍走 9222。实测 headless 下 `cdpshot_gl` 正常出图（非品红/黑）。
- **主动技输入与 AI 可达性审计（2026-11）**：0x01–0x48 全部有人类输入路径（0x0A/0x1A/0x2B 为被动/自动），无「有实现无入口」；但 CpuBrain 只写 A/B/C、方向电平、dashed/dashLatched，不写 `pressedUp/Down`、不跑双击状态机，因此 AI 不可达：0x07/0x14/0x15/0x22/0x23/0x24/0x25/0x26/0x27/0x48 及部分空中/落地取消/抓投替换技；「0x08/0x09 下落中按 A/B」因 AI 空中按键只在起跳初段也基本不可达。抓投替换的稳定入口另受 `canActiveGrab()` 的 `mode∈{0,4}` 与 `decide()` 恒写 mode=2 冲突影响（仅对峙防御同 tick 偶然 A+C）。列为后续 AI 增强项，未在本轮改。
- 回归：构建零错误；headless AUTOTEST **757/0**（BatchFix 757、StatePhysics 23 项全 PASS、StoryFlow/WeaponFlow PASS、0 JS 异常）；knockout_integration 2/2；pause_players 4/4。`knockout_flow_test` 10/18 与改动前基线完全一致（既有测试/时序问题，非本轮回归）。

#### 续批 7 追加修订 10（AI 技能层：蓄力拳 / 落地取消 / 上下双击 / 空中特技 / 抓投）

- **根因 = mode 恒 2**：C 的普通追击 `mode=0`，仅目标无敌或 20% 掷骰进 `mode=2`（犹豫态，技能层 `sub_420119` 跳过）。复刻 `decide()` 恒写 `mode=2` → 抓投、蓄力、双击、落地取消全部被技能层门挡死。改 `mode = (target.invuln>0 || Rnd.chance(0.20)) ? 2 : 0`；捡取/合体结束回 `0`。
- **新增 `CpuBrain.skillLayer()`**（对齐 `sub_420119` L21937-22700）：
  - **蓄力拳**：地面空手 5%/tick 给 A 20 tick 按住量；91 tick<37 恒按、≥37 且正前 320px 同线有敌松手；92 蓄到 3 档按 C 存蓄、或已蓄且正前 32px 有敌松手。
  - **落地取消**：AID13 + animTick≥2 + 正前 128px 同线，20%/tick；0x04/0x0F→A（147/158）、0x03/0x0C→B（146/155）、0x48→A/B（200）兜底。
  - **上下双击**：CPU 不跑双击状态机，直接置 `dashUp/dashDown`（与 +420/+419 闩消费点同语义）：0x23 下向（正前 32px 同线）、0x22 上向（场上存在躺地武器）、0x27（AID15）上向。
  - **空中**：0x07（AID8 正前同线→下键）、0x25（下+A）、0x26（下+A+B）；0x08/0x09 原版 AI 不用，未加。
- **空中按键时序**：`holdABLeft` 维持段原先仅 `jumpPursuit` 才写 `pressedA/B`，导致无 6/7/8/43 的角色永远没有空中攻击。C 虚拟键电平对 CPU 恒视为新按（L10407-10413）→ 改为空中也逐 tick 写新按，由 AID 切换天然节流。
- **验证**：BatchFix 新增 37e（14 项：mode 0/2、chargeHold/91 释放、落地 0x04、177/94/96、无武器 0x22 负例、0x07/0x25/0x26）+ headless AUTOTEST **771/0**；CDP 实机 probe 逐 tick 采样确认 91→162、92→77（3 档存蓄）、177、94、96、95、179 均可实际打出；knockout_integration 2/2、pause_players 4/4。C 结论写回 `docs/logic.md` §7.7。
- **仍保留**：0x24（举尸投出）原版 AI 亦无专用分支；抓投替换技现随 mode 0 恢复 50%/tick 入口，但 `mode 4` 的 C 坐标怪癖（取道具缓存坐标）未复刻。
