# kdre-game 架构说明

`kdre-game` 是基於 Haxe 4 + heaps.io (JS/WebGL) 的《熱血格闘伝説 PC》复刻项目。本仓已从原 `kdre` monorepo 独立拆出：游戏运行时直接解析 `KD/` 原版数据，不再在仓库内保留反编译 C 源码；历史逐轮对照记录归档于 [docs/archive/remake-history.md](archive/remake-history.md)。

## 1. 目录与模块职责

```text
index.html            Web 入口（320×240 逻辑画布 + CSS 整数倍缩放）
project.hxml          生产构建配置（-cp src, --js bin/kd.js, -dce std）
test.hxml             调试/自检构建配置（继承 project.hxml + -cp test -D kd_debug）
package.json          常用 npm 脚本入口（build / build:test / pack / dist / test:autotest）
KD/                   原版运行时资源（Graphic / Data / Stage / Demo / Sound / BGM / 根部表）
i18n/                 多语言词条与编译期生成的位图字库（settings.json / metrics.json / ui.bmp）
src/
  Main.hx             hxd.App 入口：60Hz 定步主循环、FPS 显示、资源加载失败屏
  kd/core/            外层状态机（Game）、战斗控制器与子模块（Battle / BattleCombat / BattleWeapons /
                      BattleTargets / BattleStageHazards）、战斗场景装配（BattleScene）、
                      武器实体（WeaponEnt）、输入/配置/RNG/故事与胜抜き数据
  kd/fighter/         角色状态机与物理（Fighter + 拆分子模块 FighterStates / FighterPhysics /
                      FighterGrapple / FighterDamage / FighterAnim）、ActionID 常量（Aids）、
                      动作序列表（SeqTable）、CPU AI（CpuBrain）、角色图库辅助（CharGfx）
  kd/stage/           地形高度/坡度/落穴判定（StageMap）、关卡渲染视图（StageView）、
                      关卡机关虚拟机（StageVm）
  kd/gfx/             BMP→Tile 转换（Bmp2Tile）、角色/武器精灵（FighterSprite / WeaponSprite）
  kd/parsers/         原版二进制与文本解析（CharData / CharGraphic / TilePat / Palette /
                      StageData / PairFile / KkTeamFile / CheerGirlData / ReplayFile / SaveDat / Sjis）
  kd/res/             资源统一加载器（Kd）、全局资源表（Assets）、音频管理（SoundBank）、特殊技名
  kd/ui/              标题、模式菜单、选人/选场、对战 HUD、故事/胜抜き流程界面、DemoPlayer、字体
  kd/i18n/            编译期词条/字库嵌入宏（CatalogBuild）与运行时本地化查询（Locale）
test/                 仅 -D kd_debug 编译的测试、探针与调试路由（DebugRouter / AutoTest /
                      BatchFixTest / StatePhysicsTest / WeaponFlowTest / DeathDownProbe / AnimViewerState 等）
tools/                资源打包与 dist 组装（pack_assets.mjs）、i18n 字体生成（build_ui_font.py）、
                      Headless Chrome CDP 回归与截图工具
```

## 2. 构建分离：生产 vs 调试

- **生产构建**（`haxe project.hxml`）：仅编译 `src/`，不包含 `test/` 下的测试套件、探针与 `DebugRouter` URL 直达路由，游戏启动固定进入 `Opening` 演示。
- **调试/测试构建**（`haxe test.hxml`）：在 `project.hxml` 基础上追加 `-cp test -D kd_debug`，编入 `DebugRouter`（暴露 `window.__kd` / `__cfg` 等调试句柄并响应 `?autotest=1`、`?menu=1`、`?battle=1`、`?anim=1` 等 URL 参数）。

## 3. 主循环与外层状态机

1. **60Hz 定步驱动**（`src/Main.hx`）：
   - 渲染帧层先执行 `InputEdge.init()` 捕获按键边沿，避免渲染帧率高于或低于 60Hz 时丢失短按。
   - `Main.update()` 使用 `haxe.Timer.stamp()` 计算真实时间差，按 60Hz 累加 `speedAcc`（上限钳制为 `2`，防止卡顿后一次连跑多帧重放输入）。
   - 每消费 1 帧调用 `game.advanceUiFrame()` 与 `game.tick(dt)`，随后调用 `InputEdge.endTick()` 与 `UiInput.endTick()` 刷新连发与边沿基线。`GameSpeed` 跳帧仅在战斗逻辑内部生效，菜单与演出保持 60Hz。
2. **外层状态机**（`src/kd/core/Game.hx`）：
   - 管理全部界面切换与左右开合黑幕转场（`transitionTo` / `switchTo`）。
   - `mode` 区分 5 种模式：`0` 对战、`1` 故事、`2` 生存、`3` 胜抜き（Knockout）、`4` 七面楚歌（Seven-vs-One）。
   - 持有跨状态配置、队伍阵容（`battleChars` / `battleTeams` / `battleControllers`）、`KnockoutData` 以及 F3 录像 / F4 回放状态。

## 4. 战斗管线与坐标系

### 4.1 战斗帧时序（`Battle.tickBattle()`）

每个战斗逻辑 tick 严格按以下阶段推进：

1. **输入与意图**（`Fighter.tick()`）：读取玩家输入或 `CpuBrain` 决策，只写入待提交动作 `subActionId`，不直接推进 `animTick`。
2. **状态提交**（`Fighter.commitState()` → `FighterStates` / `FighterAnim`）：受 `hitStop` 冻结；若 `subActionId` 与当前 `actionId` 不同，则提交状态（`animTick = 1` 并执行 `onEnterState`），否则递增 `animTick` 并运行 `tickState`（支持链式提交）。
3. **抱持同步与物理积分**（`FighterPhysics` / `FighterGrapple`）：同步被背负/举起角色位置，执行速度积分、地面摩擦、斜坡/墙壁/落穴判定，并在落地时通过 `landDispatch()` 写入下一拍待提交状态。
4. **交互与结算**（`BattleCombat` / `BattleWeapons` / `BattleTargets` / `BattleStageHazards` / `FighterDamage`）：处理投技释放、武器实体更新（`WeaponEnt`）、逐帧攻击框与受击框命中检测（`applyHit` / `weaponHits` / 命中冷却；`lastHit` 与 `weaponClaims` 使用 `Battle.pairKey(a, b)` 编码为 `Int` 键消除每帧字符串分配）、`StageVm` 关卡机关与攻击盒、`StageView` 相机推进以及 KO / 胜利姿势结算。

### 4.2 战斗与角色子模块拆分

为控制核心文件体积与职责边界，`Battle` 与 `Fighter` 的主体逻辑拆分为同包无状态静态辅助类（通过 `@:allow(kd.core)` / `@:allow(kd.fighter)` 直接访问宿主状态，外层仍保留同名薄转发方法与既有调用契约）：

- **`kd.core.Battle*`**：`Battle`（主循环调度、团队/赛果与粒子/震屏，保留 `Battle.intersect` / `Battle.pairKey` 内联辅助）、`BattleCombat`（拳脚与必杀攻击盒判定、连击与防御结算）、`BattleWeapons`（武器投掷/掉落/反弹与归属抢占）、`BattleTargets`（索敌/合体/抓投/援助对象筛选）、`BattleStageHazards`（关卡攻击盒、落穴/冰面/边界与动态视角结算）。
- **`kd.fighter.Fighter*`**：`Fighter`（字段定义、输入意图、状态提交与对外公开 API）、`FighterStates`（`tickState` / `strikeTickTail` / `onEnterState` / `loadGetupTimer` 主状态机分派）、`FighterPhysics`（`physics` / `integrateZ` / `landDispatch` 地形碰撞与运动积分）、`FighterGrapple`（抓投/背负/合体同步与释放）、`FighterDamage`（受击反应、命中冷却与击飞速度结算）、`FighterAnim`（序列帧步进、双角色叠加位置与贴图同步）。

### 4.3 定点坐标与投影约定

- 世界坐标使用定点整数语义：**100 单位 = 1 屏幕像素**，地图图块 8×8 px = 800 单位。
- `wx` 为水平坐标，`wy` 为纵深行方向，`wz` 为高度（**向上为负**；站在高度 `h` px 地面时 `wz = -100 * h`，下落时 `wz` 增大）。
- `StageMap` 中特殊哨兵值：`PIT = -1020`（坑洞/即死穴，下沉超阈值出局）、`WALL = 1020`（墙体/图外阻挡）。
- 屏幕投影（`BattleScene` / `StageMap`）：`footLocalY = anchorY + (wy + wz) / 100`，影子固定落在当前纵深行的真实地面高度，与角色腾空高度解耦。

## 5. 资源加载、音频与打包模式

- **统一加载入口**（`src/kd/res/Kd.hx`）：
  - 全仓不使用 `hxd.Res` 嵌入式资源文件；所有游戏数据统一经 `Kd.load()` / `Kd.loadText()` 串行队列加载。
  - 首请求静默探测 `assets/manifest.json`：存在则切入 **pack 模式**（按需下载 `core.<hash>.pack[.gz]` 并内存切片，`bgm` 包在首次播放 BGM 时惰性加载）；若 404 则自动回退到 **散文件模式**（逐文件请求 `/KD/...`）。清单外可选文件（如 `KD.ini`、`Replay.bin`）仍允许回退 HTTP。
- **全局资源注册表**（`src/kd/res/Assets.hx`）：一次性加载角色表、皮肤、调色板、通用/流派/Boss/武器图库与系统 UI 贴图。
- **音频系统**（`src/kd/res/SoundBank.hx`）：
  - `SE_TABLE` 映射 60 个原版音效，保留 WAV 以保证打击/界面定时精度。
  - BGM 为单通道切换；发布打包时经 `tools/pack_assets.mjs` 转码为 MP3，但逻辑键名仍保留 `"BGM/x.wav"`（由 heaps 按字节魔数识别解码），循环点通过 `LOOP_MS` 表跳转。

## 6. 字体与国际化（i18n）

- **双字体体系**：
  - `KFont`（`src/kd/ui/KFont.hx`）：加载原版 `KD/Graphic/Font00.bmp` / `Font01.bmp` 与 `Font02.bmp` 渲染日文位图文本（全角/半角/数字）。
  - `MenuFont`（`src/kd/ui/MenuFont.hx`）：针对设置界面等已完成本地化的菜单，使用 `Noto Sans SC` 预渲染子集图集绘制中/英/日混合词条。
- **编译期校验与嵌入**（`src/kd/i18n/CatalogBuild.hx`）：Haxe 编译时执行 `--macro kd.i18n.CatalogBuild.embed()`，校验 `i18n/settings.json` 中 `ja` / `en` / `zh-CN` 译文及 `i18n/metrics.json` 所需字形是否齐全，随后将词表、字距和 `i18n/ui.bmp` 作为 Haxe Resource 嵌入产物。
- 新增或修改中/英字符后，需先运行 `python tools/build_ui_font.py <NotoSansSC-VF.ttf>` 重建 `i18n/ui.bmp` 与 `i18n/metrics.json`，再编译游戏。

## 7. 关键不变量与常见踩坑

修改核心代码时务必遵守以下约束：

1. **保持 `Kd.fetch` 的异步语义**：即使 `manifest` 或 `.pack` 已命中内存缓存，也必须经过 `Kd.defer()`（`Promise.resolve().then`）投递回调。若改为同步回调，调用方在 `Kd.load()` 后才创建的父容器（如 `StageSelectState` 的缩略图 strip）会因尚未就绪而静默丢弃位图。
2. **保持 `Kd.fetch` 路径归一化**：Demo 等原版脚本仍含 Windows 风格 `\\` 分隔符，统一转换并合并重复斜杠、剥离前导 `/` 后再查 `manifest.files`，否则 pack 模式下资源会无法命中。
3. **编码边界（UTF-8 vs CP932）**：仓库 `KD/` 下的文本已归一化为 UTF-8（`Kd.decodeText` 优先按 UTF-8 解码，失败回退 `shift-jis`）；但 `SaveDat` 存档、`ReplayFile` 回放中的定长姓名字段及原版角色生成算法必须继续按 **CP932 字节** 处理，不可擅自改为 UTF-8 长度计算。
4. **WebGL 截图方式**：heaps 的 WebGL 画布在帧外会清空缓冲区，自动化截图必须使用 rAF 同步的 `node tools/cdpshot_gl.mjs`（或在 headless Chrome 启用 `--use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader`），不可仅用普通 `Page.captureScreenshot` 判定 WebGL 画面失败。
