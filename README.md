# KDRE game — 熱血格闘伝説 PC 复刻 (heaps.io)

Haxe 4 + heaps.io (JS/WebGL) 的可玩复刻版：运行时直接解析 `KD/` 原版数据，逻辑按原版 KD.exe 逐函数逆向对齐。本仓由 [kdre](https://github.com/chundot/kdre) monorepo 的 `game/` 目录拆出并持续演进。

## 目录结构

```text
index.html            页面入口（320×240 逻辑分辨率，整数倍缩放）
project.hxml          生产构建配置（-cp src, --js bin/kd.js, -dce std）
test.hxml             调试/自检构建配置（继承 project.hxml + -cp test -D kd_debug）
package.json          常用 npm 脚本入口
src/                  生产 Haxe 源码
  Main.hx             入口（60Hz 定步主循环、FPS 显示、加载失败屏）
  kd/core/            外层状态机（Game）、战斗控制器与子模块（Battle/Combat/Weapons/Targets/StageHazards）
  kd/fighter/         角色状态机与拆分子模块（Fighter/States/Physics/Grapple/Damage/Anim）、Aids/SeqTable/AI
  kd/stage/           地形物理（StageMap）、关卡渲染（StageView）、机关虚拟机（StageVm）
  kd/gfx/             角色/武器精灵、BMP→瓦片
  kd/parsers/         原版数据解析（CharData/Pair/Stage/Replay/Save/Shift-JIS…）
  kd/res/             资源加载器（Kd）、全局资源表（Assets）、音效库（SoundBank）
  kd/ui/              标题、菜单、选人/选场、战斗 HUD、故事/胜抜き界面、DemoPlayer、字体
  kd/i18n/            编译期词条/字库嵌入宏（CatalogBuild）与本地化查询（Locale）
test/                 仅 test.hxml (-D kd_debug) 编入的自检、探针与调试路由
docs/                 架构说明、发布打包流程与历史实现归档
KD/                   游戏运行时资源（Graphic/Data/Stage/Demo/Sound/BGM）
i18n/                 多语言词条（settings.json）与位图字库（ui.bmp / metrics.json）
tools/                资源打包（pack_assets.mjs）、字体生成（build_ui_font.py）、CDP 测试工具
```

## 构建

首次安装依赖：

```bash
haxelib install heaps
haxelib install format
```

构建目标区分**生产**与**调试/自检**两套配置：

```bash
haxe project.hxml              # 生产构建 → bin/kd.js（不含 test/ 与调试 URL 路由）
haxe test.hxml                 # 调试/自检构建 → bin/kd.js（启用 -D kd_debug 与 test/）
```

也可通过 `npm run build` / `npm run build:test` 执行。

## 运行（开发）

```bash
python -m http.server 8080     # 必须在仓库根起服务
# 浏览器打开 http://localhost:8080/index.html
```

资源按绝对路径前缀 `/KD/` 加载，因此站点必须挂在根路径；部署到子路径（如 GitHub Pages 项目页 `/repo/`）时请使用下面的打包模式——它走相对路径 `assets/manifest.json`。

## 发布（资源打包 / dist）

```bash
haxe project.hxml
node tools/pack_assets.mjs --dist dist
```

产物 `dist/`（`index.html` + `bin/kd.js` + `OFL.txt` + `assets/*.pack[.gz]` + `manifest.json`）可直接静态托管。默认把 `KD/BGM/**` 的 WAV 转 mp3（需 PATH 有 `ffmpeg`）；`--no-mp3` 保留 WAV，`--no-gz` 不生成预压缩。

首次启动只拉 `assets/manifest.json` + `core.pack`，BGM 包惰性加载；页面 404 manifest 时自动回退到逐文件读取 `/KD/`（开发模式行为）。详细说明见 [docs/packaging.md](docs/packaging.md)。

## 操作

### 设置界面语言

从模式菜单进入「コンフィグ」，在设置列表最后一项用左右键切换简体中文、English 或日本語。从列表首项按一次上即可跳到语言选项。首次打开时按浏览器语言选择，手动选择会保存到本地 `kd.cfg`。当前覆盖设置菜单、武器出现率和按键设置。

译文在 [i18n/settings.json](i18n/settings.json)。Haxe 构建会检查三种语言的译文和中英文字形，并将译表与位图嵌入 `bin/kd.js`。新增字形时，使用安装了 Pillow 的 Python 运行 `python tools/build_ui_font.py <NotoSansSC-VF.ttf 路径>`，再编译游戏。字体授权见 [OFL.txt](i18n/OFL.txt)。

### 默认按键

P1：方向键 + `J` 拳 / `K` 踢 / `L` 防御 / `Enter` 开始。
P2：`WASD` + `F` 拳 / `G` 踢 / `H` 防御。
`A+B` 跳、`A+C` 抓投、双击方向冲刺。

## 调试 URL 参数

以下命令需先使用 `haxe test.hxml` 构建（含 `-D kd_debug`）：

- `?autotest=1` — 纯逻辑战斗自检（headless 可跑，结果写 `window.__kdTest`）；`&seven=1` 八人混战
- `?flow=1` 界面全流程 · `?demo=Opening` 播放演示脚本 · `?battle=1` 直进战斗（可选 `&stage=N` `&mode=N`）
- `?menu=1` 直达模式菜单 · `?anim=1` 动画帧查看器 · `?seek=N` 战斗载入后推进 N tick

## 自动化测试（headless）

先以 `haxe test.hxml` 编译并在仓库根目录起 `python -m http.server 8080`，再启动 headless Chrome：

```bash
chrome --headless=new --remote-debugging-port=9222 --user-data-dir="./_chrome-profile" --window-size=1280,900 --use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader about:blank
```

运行核心战斗与状态机回归：

```bash
node tools/autotest_diagnostic.mjs http://localhost:8080/index.html
```

本仓 `tools/` 已内置 `autotest_diagnostic.mjs`、`cdp.mjs`、`cdpdbg.mjs`、`cdpshot.mjs`、`cdpshot_gl.mjs` 与 `net_probe.mjs`；其余面向原版逐屏对齐的 UI 专项脚本归档在上游 [kdre](https://github.com/chundot/kdre) 的 `tools/` 目录。

## 关联项目与文档

- 本仓文档：[架构说明](docs/architecture.md)、[发布打包流程](docs/packaging.md)、[历史复刻实现归档](docs/archive/remake-history.md)、[开发协作规范](AGENTS.md)。
- 原版逆向研究材料保存在上游 `kdre`（`docs/logic.md`、`docs/resref.md`、`docs/formats.md`、`docs/animations.md` 及 `KD/KD.exe.c`）。

## 资源编码

`KD/` 中的 TXT 使用 UTF-8，日文文件名已还原。存档、回放中的定长姓名字段和原版角色生成算法继续使用 CP932 字节。若本地已有旧资源包，重新编译后再打包，以便发布脚本和资源同步更新。

`KD/` 为原版游戏数据，仅供研究与个人学习使用。
