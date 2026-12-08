# Web 发布打包流程

目标：减少资源加载时间与 HTTP 请求数。现状（散文件模式）：启动 ~74 个文件经
`Kd` 串行队列逐个 fetch，整场游戏 ~360 文件、~34MB（BGM 26MB 8-bit PCM wav）。

打包后：**启动 4 请求**（index.html、kd.js、manifest.json、core.pack），
标题 BGM 触发 bgm.pack 第 5 个；传输量 ~12MB（raw）/ ~7.5MB（core 走 .gz）。

## 一键构建

```bash
haxe project.hxml                             # 1. 编译生产版 bin/kd.js
node tools/pack_assets.mjs --dist dist        # 2. 打包 + 组装 dist/
python -m http.server 8081 -d dist            # 3. 本地验证
```

`dist/` 即自洽发布目录（`index.html` + `bin/kd.js` + `OFL.txt` + `assets/*`），
扔到任意静态托管（GitHub Pages / Netlify / itch.io zip）即可，无需服务器配置。

## 产物

```
assets/                     # 构建产物，已 gitignore
  manifest.json                  路由表: files{path→[pack,off,len]} + packs{id→{u,g}}
  core.<hash8>.pack              全部非 BGM 文件拼接 (266 项, ~4.2MB)
  core.<hash8>.pack.gz           gzip 预压缩 (~0.5MB, 浏览器 DecompressionStream 解压)
  bgm.<hash8>.pack               KD/BGM/** mp3 化 (35 项, ~6.9MB, mp3 无压缩收益不出 .gz)
```

- **hash 文件名**：内容寻址 → 可设 `Cache-Control: immutable` 长缓存；
  manifest.json 不带 hash → 每次发布重新协商，永远指向最新包。
- **分包**：`core` = 启动必需（图/数据/SE），`bgm` = 惰性（首次播 BGM 才拉）。
- **BGM 转码**：wav(8bit PCM 22050 mono) → mp3(libmp3lame `-ac 1 -q:a 6`)，
  manifest 键名仍 `"BGM/x.wav"`、载荷为 mp3 —— `hxd.res.Sound.getData()`
  按魔数分派（`I`/0xFF → Mp3Data → webaudio decodeAudioData），游戏代码零感知。
  SE 保留 wav（精确定时，~1MB 无收益）。

## 运行时机制（Kd.hx）

`Kd.fetch` 是所有资源唯一收口（hxd.Res 未用、无直 Image 引用）：

1. 首请求先 `fetch("assets/manifest.json")`（静默）——全部请求在 waiters 等其判定。
2. manifest 存在 → pack 模式：清单内路径 `ensurePack(pid)` 拉整包一次，
   后续 `bytes.sub(off,len)` 内存切片返回，零 HTTP。
3. `.pack.gz` 优先（`DecompressionStream` 存在时），无则 `.pack` 原样。
4. manifest 404 → 散文件模式（`root="/KD/"` 逐文件），开发环境零改动。
5. 清单外路径仍走 HTTP —— Replay.bin 等运行时拖入的可选件保持可选语义。

**异步语义必须保持**（2026-09 坑）：manifest/pack 已缓存时 `ensureManifest`/
`ensurePack` 直接命中内存——必须经 `defer()`（`Promise.resolve().then`）投递回调。
若同步回调，`Kd.load` 会在调用方同步代码段中途即回调——StageSelectState.build()
入队缩略图后才创建 strip，同步回调让 `placeThumb` 的 `strip != null` 守卫丢弃
位图（thumbs[] 有值、场景树无节点 → 缩略图消失，无任何报错）。

**路径归一化**（2026-09 坑②）：Demo 脚本（如 KK_Result1.txt）写 Windows 式
`Graphic\\x.bmp`，`DemoPlayer.path()` 逐字符 `\→/` 后产生 `Graphic//x.bmp`
双斜杠——服务器松散解析 `//` 使散文件模式无感，但 manifest 键是单斜杠。
`Kd.fetch` 入口统一归一化（`\`→`/`、去重 `/`、剥前导 `/`），
对全部调用方生效；归一化后的路径也用于散文件回退（HTTP 等价）。

## 工具参数

| 参数 | 说明 |
|------|------|
| `--dist <dir>` | 清空并组装指定发布目录（省略时仅生成资源包） |
| `--out <dir>` | 输出目录（默认 assets/） |
| `--no-mp3` | BGM 不转码（bgm.pack 26MB wav 原样） |
| `--no-gz` | 不生成 .pack.gz |

文件选择：`Graphic/ Data/ Stage/ Demo/ Sound/ BGM/` 全量递归 +
KD/ 根部 `*.txt/*.ini/*.bin/*.dat`（CharData/pair/kk_team/KD.ini/Replay.bin），
排除 exe/c/h/manual/编辑器。新增资源目录需在 `PACK_DIRS` 登记。

## 验证

按 README 启动 headless Chrome，并在 8081 端口启动 `dist` 服务（若需运行 `autotest_diagnostic.mjs`，需先用 `haxe test.hxml` 编译再组装 `dist`；生产包验证可直接用 `net_probe.mjs` / `cdpdbg.mjs`）：

```bash
# 调试构建 + 打包时的自动化回归
node tools/autotest_diagnostic.mjs http://localhost:8081/index.html

# 生产包无报错与资源请求核验
node tools/net_probe.mjs http://localhost:8081/index.html
node tools/cdpdbg.mjs http://localhost:8081/index.html 5
```

实测：pack 模式 `dist` 独立服务可正常零缺失启动，散文件回退（无 `assets/` 时）照常串行加载。

## 注意事项

- **Chrome 缓存**：kd.js 走 heuristic cache，改码验证可在 DevTools 中禁用缓存后刷新。
- **SE 转码勿开**：SE 用 wav 保证精确定时；mp3 编码器起始 padding 会引入 ~50ms 延迟。
- **循环点**：BGM 循环仍走 SoundBank LOOP_MS 查表，mp3 解码后 position 语义不变（浏览器
  decodeAudioData 按 LAME/Xing gapless 信息裁边），实测循环曲正常。
- **60s 超时**：`Assets.checkDone` 起 60s 上限覆盖大包慢速下载。
- **非目标产物**：`bin/kd.js`（生产构建约 3.75MB 未压缩）在静态托管自动开启 gzip/brotli 时可省 ~75%；
  `python -m http.server` 无压缩，属本地验证环境差异，不影响发布。
