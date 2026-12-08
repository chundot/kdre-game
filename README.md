# KDRE game — 熱血格闘伝説 PC 复刻 (heaps.io)

Haxe 4 + heaps.io (JS/WebGL) 的可玩复刻版：运行时直接解析 `KD/` 原版数据，
逻辑按原版 KD.exe 逐函数逆向对齐。本仓由 [kdre](https://github.com/chundot/kdre) monorepo
的 `game/` 目录拆出，保留其提交历史，并把 `KD/` 原版资源一并纳入。

## 目录结构

```text
index.html            页面入口（320×240 逻辑分辨率，整数倍缩放）
project.hxml          构建配置（-cp src, --js bin/kd.js, -D resourcesPath=KD）
src/                  Haxe 源码
  Main.hx             入口
  kd/core/            战斗状态机、物理、流程/菜单/故事、自检
  kd/fighter/         角色、ActionID 表、CPU AI
  kd/gfx/             角色/武器精灵、BMP→瓦片
  kd/parsers/         原版数据解析（CharData/Pair/Stage/Replay/Save/Shift-JIS…）
  kd/res/             资源加载器、音效库
docs/                 复刻实现记录与发布打包说明
KD/                   游戏资源（Graphic/Data/Stage/Demo/Sound/BGM）
tools/pack_assets.mjs 资源打包（.pack + manifest）+ dist 组装
```

## 构建

```bash
haxelib install heaps          # 首次
haxelib install format
haxe project.hxml              # 输出 bin/kd.js
```

## 运行（开发）

```bash
python -m http.server 8080     # 必须在仓库根起服务
# 浏览器打开 http://localhost:8080/index.html
```

资源按绝对路径前缀 `/KD/` 加载，因此站点必须挂在根路径；部署到子路径（如 GitHub Pages
项目页 `/repo/`）时请使用下面的打包模式——它走相对路径 `assets/manifest.json`。

## 发布（资源打包 / dist）

```bash
node tools/pack_assets.mjs --dist dist
```

产物 `dist/`（`index.html` + `bin/kd.js` + `assets/*.pack[.gz]` + `manifest.json`）可直接静态托管。
默认把 `KD/BGM/**` 的 WAV 转 mp3（需 PATH 有 `ffmpeg`）；`--no-mp3` 保留 WAV，`--no-gz` 不生成预压缩。

首次启动只拉 `assets/manifest.json` + `core.pack`（当前约 0.5 MiB gzip），BGM 包惰性加载；
页面 404 manifest 时自动回退到逐文件读取 `/KD/`（开发模式行为）。

## 操作

P1：方向键 + `J` 拳 / `K` 踢 / `L` 防御 / `Enter` 开始。
P2：`WASD` + `F` 拳 / `G` 踢 / `H` 防御。
`A+B` 跳、`A+C` 抓投、双击方向冲刺。

## 调试 URL 参数

- `?autotest=1` — 纯逻辑战斗自检（headless 可跑，结果写 `window.__kdTest`）；`&seven=1` 八人混战
- `?flow=1` 界面全流程 · `?demo=Opening` 播放演示脚本 · `?battle=1` 直进战斗
- `?fast=1` 缩短倒计时 · `?seek=N` 载入后推进 N tick · `?menu=1` 直达模式菜单

## 自动化测试（headless）

```bash
chrome --headless=new --remote-debugging-port=9222 --user-data-dir="./_chrome-profile" --window-size=1280,900 --use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader about:blank
```

测试脚本（`autotest_diagnostic.mjs`、各 UI/流程测试、CDP 截图工具）留在
[kdre](https://github.com/chundot/kdre) 的 `tools/` 下。两个仓库同级时，在本仓根目录运行
`node ../kdre/tools/autotest_diagnostic.mjs http://localhost:8080/index.html`。

## 关联项目与文档

- 本仓维护[复刻实现与历史对照](docs/remake.md)和[发布打包流程](docs/packaging.md)。
- 原版研究材料保存在 kdre，可查阅[逻辑与时序](https://github.com/chundot/kdre/blob/575631bc54984f8e63a73bf213f257d7a747f5ae/docs/logic.md)、[资源引用](https://github.com/chundot/kdre/blob/575631bc54984f8e63a73bf213f257d7a747f5ae/docs/resref.md)、[数据格式](https://github.com/chundot/kdre/blob/575631bc54984f8e63a73bf213f257d7a747f5ae/docs/formats.md)和[动画](https://github.com/chundot/kdre/blob/575631bc54984f8e63a73bf213f257d7a747f5ae/docs/animations.md)。源码注释中的 `KD.exe.c` 行号可在[上游反编译文件](https://github.com/chundot/kdre/blob/575631bc54984f8e63a73bf213f257d7a747f5ae/KD/KD.exe.c)中定位。

## 资源编码

`KD/` 中的 TXT 和 HTML 使用 UTF-8，日文文件名已还原。存档、回放中的定长姓名字段和原版角色生成算法继续使用 CP932 字节。若本地已有旧资源包，重新编译后再打包，以便发布脚本和资源同步更新。

`KD/` 为原版游戏数据，仅供研究与个人学习使用。
