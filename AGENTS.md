# kdre-game 工作规范

本仓为《熱血格闘伝説 PC》复刻项目独立游戏仓，包含 `src/` 运行时源码、`test/` 自检与调试路由、`KD/` 游戏资产及 `tools/` 打包与回归工具。

## 构建与常用命令

- **生产构建**：`haxe project.hxml`（输出 `bin/kd.js`，不包含 `test/` 与 `-D kd_debug` URL 调试路由）
- **调试/测试构建**：`haxe test.hxml`（编入 `test/` 下的 `AutoTest` / `BatchFixTest` / `StatePhysicsTest` / `WeaponFlowTest` / `DeathDownProbe` / `DebugRouter`）
- **打包发布**：`node tools/pack_assets.mjs --dist dist`（需先构建 `bin/kd.js`，依赖 `ffmpeg` 对 BGM 转码 mp3）
- **重建 i18n 字库**：修改 `i18n/settings.json` 新增字符后运行 `python tools/build_ui_font.py <NotoSansSC-VF.ttf>`，再重新 `haxe project.hxml`

## Headless 浏览器验证流程

所有浏览器测试在仓库根目录启动静态服务并使用 headless Chrome + SwiftShader WebGL：

1. 启动 HTTP 服务：`python -m http.server 8080`
2. 启动 headless Chrome（Windows 路径示例）：
   ```bash
   "C:\Program Files\Google\Chrome\Application\chrome.exe" --headless=new --remote-debugging-port=9222 --user-data-dir="%TEMP%\kd-chrome-profile" --window-size=1280,900 --use-gl=angle --use-angle=swiftshader --enable-unsafe-swiftshader --no-first-run about:blank
   ```
3. 运行核心逻辑/物理/流程自检（需先执行 `haxe test.hxml`）：
   ```bash
   node tools/autotest_diagnostic.mjs http://localhost:8080/index.html
   ```
   （八人混战参数加 `seven`；结果查看命令输出与 `_diagnostics/autotest_*.json`）
4. 验证生产包启动与异常监控（先执行 `haxe project.hxml`）：
   - `node tools/cdpdbg.mjs http://localhost:8080/index.html 5`（确认无 `[EXC]` 和 `[CON:error]`）
   - `node tools/net_probe.mjs http://localhost:8080/index.html`（确认无 4xx/5xx 资源缺失）
   - `node tools/cdpshot_gl.mjs _screenshots/check.png http://localhost:8080/index.html`（WebGL 画面截图）

## 文档与跨仓纪律

- 阅读架构与模块分工优先查看 [docs/architecture.md](docs/architecture.md) 与 [docs/packaging.md](docs/packaging.md)。
- [docs/archive/remake-history.md](docs/archive/remake-history.md) 为历史逐轮逆向勘误流水账（>3000 行），禁止整篇读取；仅在检索特定历史修复背景时按标题局部查看。
- 本仓不保留反编译 C 代码（`KD.exe.c`、`kd_types.h` 等）。若确实需要核对原版二进制语义，可只读查阅同级目录的 `../kdre`（优先看 `../kdre/docs/logic.md` / `resref.md`），不要把 C 反编译文件或旧 `/game/` 路径约定带回本仓。
- 修改涉及战斗、状态机、资源加载或打包后，务必补跑一次 `haxe test.hxml` + `autotest_diagnostic.mjs` 以及 `haxe project.hxml` 生产构建确认。
