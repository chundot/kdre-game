# KDRE game — 熱血格闘伝説 PC 复刻 (heaps.io)

Haxe 4 + heaps.io (JS/WebGL) 的可玩复刻版：运行时直接解析 `KD/` 原版数据（不预转换），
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
KD/                   原版资源（Graphic/Data/Stage/Demo/Sound/BGM）
tools/pack_assets.mjs 资源打包（.pack + manifest）+ dist 组装
```

## 构建

```bash
haxelib install heaps format   # 首次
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

首次启动只拉 `assets/manifest.json` + `core.pack`（约 5MB gz），BGM 包惰性加载；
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
chrome --headless=new --remote-debugging-port=9222 \
  --user-data-dir=%TEMP%\opencode\chrome-kd-headless --window-size=1280,900 \
  --use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader about:blank
```

测试脚本（`autotest_diagnostic.mjs`、各 UI/流程测试、CDP 截图工具）留在
[kdre](https://github.com/chundot/kdre) 的 `tools/` 下，直接对本地服务跑，例如
`node tools/autotest_diagnostic.mjs http://localhost:8080/index.html`。

## 关联项目与文档

- 反向工程笔记：`docs/logic.md`（逻辑/时序）、`docs/resref.md`（资源引用）、`docs/remake.md`（复刻对照）
- 资源检视器与工具链：kdre monorepo

`KD/` 为原版游戏数据，仅供研究与个人学习使用。
