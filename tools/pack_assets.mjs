// pack_assets.mjs — 打包 KD/ 资源为少量 .pack 文件 + manifest.json
//
// 用法:
//   node tools/pack_assets.mjs                 # 输出到 assets/
//   node tools/pack_assets.mjs --dist dist     # 并组装可部署目录 (index.html + bin/kd.js + assets/)
//   node tools/pack_assets.mjs --no-mp3        # BGM 不转码 (保留 wav, bgm.pack ~26MB)
//   node tools/pack_assets.mjs --no-gz         # 不生成 .pack.gz 预压缩
//
// 产物:
//   assets/manifest.json            路由表 {packs:{id:{u,g}}, files:{path:[pack,off,len]}}
//   assets/<id>.<hash>.pack         原始拼接数据 (hash 名 → 可长缓存)
//   assets/<id>.<hash>.pack.gz      gzip 预压缩版 (运行时 DecompressionStream 解压)
//
// 分包策略:
//   core = 全部非 BGM 文件 (启动门槛 ~4.2MB, gz ~0.5MB)
//   bgm  = KD/BGM/** 惰性加载 (mp3 时 ~6.9MB; 未转码 26MB)
//
// BGM 转码: wav(8bit PCM 22050) → mp3 (libmp3lame VBR q6 单声道, 需 PATH 有 ffmpeg)。
//   manifest 键名仍是 "BGM/x.wav" (逻辑名不变), 载荷为 mp3 字节 —
//   hxd.res.Sound.getData() 按魔数分派 ('I'/255→Mp3Data), 游戏代码零改动。

import { execFileSync } from "node:child_process";
import * as fs from "node:fs";
import * as path from "node:path";
import * as crypto from "node:crypto";
import * as zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const KD = path.join(ROOT, "KD");
const GAME = ROOT; // standalone repo layout: index.html / bin / assets live at the repo root

const args = process.argv.slice(2);
const OPT = {
  mp3: !args.includes("--no-mp3"),
  gz: !args.includes("--no-gz"),
  dist: args.includes("--dist") ? args[args.indexOf("--dist") + 1] : null,
  out: args.includes("--out") ? args[args.indexOf("--out") + 1] : path.join(GAME, "assets"),
};

// ---------- 文件收集 ----------

const PACK_DIRS = ["Graphic", "Data", "Stage", "Demo", "Sound"]; // 全部进 core
const BGM_DIR = "BGM";                                          // 独立 bgm 包
const ROOT_INCLUDE = [/^.*\.(txt|ini|bin|dat)$/i];              // KD/ 根部 (CharData/pair/kk_team/KD.ini/Replay.bin)
const EXCLUDE = [/^KD\.exe/i, /\.(c|h|exe|dll|htm|html)$/i, /^manual/i, /^Readme/i];

function* walk(dir, rel = "") {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const r = rel ? `${rel}/${e.name}` : e.name;
    if (e.isDirectory()) yield* walk(path.join(dir, e.name), r);
    else yield r;
  }
}

function wanted(rel) {
  return !EXCLUDE.some((re) => re.test(rel));
}

function collect() {
  const core = [], bgm = [];
  for (const d of PACK_DIRS) {
    const abs = path.join(KD, d);
    if (!fs.existsSync(abs)) continue;
    for (const r of walk(abs, d)) if (wanted(r)) core.push(r);
  }
  const bgmAbs = path.join(KD, BGM_DIR);
  if (fs.existsSync(bgmAbs)) for (const r of walk(bgmAbs, BGM_DIR)) if (wanted(r)) bgm.push(r);
  for (const e of fs.readdirSync(KD, { withFileTypes: true })) {
    if (!e.isFile()) continue;
    const rel = e.name;
    if (ROOT_INCLUDE.some((re) => re.test(rel)) && wanted(rel)) core.push(rel);
  }
  return { core: core.sort(), bgm: bgm.sort() };
}

// ---------- BGM mp3 转码 ----------

function hasFfmpeg() {
  try { execFileSync("ffmpeg", ["-version"], { stdio: "ignore" }); return true; }
  catch { return false; }
}

function transcodeBgm(files) {
  // returns Map<logicalPath, Buffer> — 键保持 "BGM/x.wav"
  const tmp = fs.mkdtempSync(path.join(process.env.TEMP || "/tmp", "kdmp3-"));
  const out = new Map();
  let done = 0;
  for (const rel of files) {
    const src = path.join(KD, rel);
    if (!/\.wav$/i.test(rel)) { out.set(rel, fs.readFileSync(src)); continue; }
    const dst = path.join(tmp, done + ".mp3");
    execFileSync("ffmpeg", ["-y", "-v", "error", "-i", src, "-ac", "1", "-c:a", "libmp3lame", "-q:a", "6", dst]);
    out.set(rel, fs.readFileSync(dst)); // 逻辑名仍 .wav, 载荷 mp3
    done++;
    if (done % 5 === 0 || done === files.length) process.stdout.write(`\r  mp3 ${done}/${files.length}`);
  }
  process.stdout.write("\n");
  fs.rmSync(tmp, { recursive: true, force: true });
  return out;
}

// ---------- 打包 ----------

function buildPack(entries /* [{rel, data}] */) {
  const files = [];
  let off = 0;
  const parts = [];
  for (const { rel, data } of entries) {
    files.push([rel, off, data.length]);
    parts.push(data);
    off += data.length;
  }
  return { blob: Buffer.concat(parts), files };
}

function hash8(buf) {
  return crypto.createHash("sha256").update(buf).digest("hex").slice(0, 8);
}

function main() {
  if (!fs.existsSync(KD)) { console.error(`KD/ not found at ${KD}`); process.exit(1); }
  const { core, bgm } = collect();

  const useMp3 = OPT.mp3 && hasFfmpeg();
  if (OPT.mp3 && !useMp3) console.warn("!! ffmpeg 不在 PATH, BGM 回退 wav 原样打包");
  if (useMp3) console.log(`[pack] BGM 转码 mp3 (${bgm.filter((f) => /\.wav$/i.test(f)).length} wav)...`);

  const bgmMap = useMp3 ? transcodeBgm(bgm) : new Map(bgm.map((r) => [r, fs.readFileSync(path.join(KD, r))]));

  const coreEntries = core.map((r) => ({ rel: r, data: fs.readFileSync(path.join(KD, r)) }));
  const corePack = buildPack(coreEntries);
  const bgmPack = buildPack([...bgmMap.entries()].map(([rel, data]) => ({ rel, data })));

  fs.mkdirSync(OPT.out, { recursive: true });
  // 清旧 hash 包 (manifest 覆盖式更新, 旧包文件名不同不会自动删)
  for (const f of fs.readdirSync(OPT.out)) if (/\.pack(\.gz)?$/.test(f)) fs.rmSync(path.join(OPT.out, f));

  const packs = {}, files = {};
  const emit = (id, pack, list) => {
    const h = hash8(pack.blob);
    const base = `${id}.${h}.pack`;
    fs.writeFileSync(path.join(OPT.out, base), pack.blob);
    let gzName = null;
    if (OPT.gz) {
      const gz = zlib.gzipSync(pack.blob, { level: 9 });
      // 压缩收益 <5% (如 mp3 包) 不出 .gz —— 运行时选 raw URL 省解压 CPU
      if (gz.length < pack.blob.length * 0.95) {
        gzName = base + ".gz";
        fs.writeFileSync(path.join(OPT.out, gzName), gz);
      }
    }
    packs[id] = { u: `assets/${base}`, g: gzName ? `assets/${gzName}` : null, n: pack.blob.length };
    for (const [rel, off, len] of list) files[rel] = [id, off, len];
    return { id, bytes: pack.blob.length, files: list.length };
  };

  const s1 = emit("core", corePack, corePack.files);
  const s2 = emit("bgm", bgmPack, bgmPack.files);

  const manifest = { v: 1, packs, files };
  fs.writeFileSync(path.join(OPT.out, "manifest.json"), JSON.stringify(manifest));

  const fmt = (n) => (n / 1048576).toFixed(1) + "MB";
  console.log(`[pack] core: ${s1.files} 文件 ${fmt(s1.bytes)} | bgm: ${s2.files} 文件 ${fmt(s2.bytes)}`);
  for (const f of fs.readdirSync(OPT.out)) {
    const st = fs.statSync(path.join(OPT.out, f));
    console.log(`  ${f.padEnd(34)} ${fmt(st.size)}`);
  }

  // ---------- dist 组装 ----------
  if (OPT.dist) {
    const d = path.resolve(ROOT, OPT.dist);
    fs.rmSync(d, { recursive: true, force: true });
    fs.mkdirSync(path.join(d, "bin"), { recursive: true });
    fs.mkdirSync(path.join(d, "assets"), { recursive: true });
    fs.copyFileSync(path.join(GAME, "index.html"), path.join(d, "index.html"));
    fs.copyFileSync(path.join(GAME, "bin", "kd.js"), path.join(d, "bin", "kd.js"));
    fs.copyFileSync(path.join(ROOT, "i18n", "OFL.txt"), path.join(d, "OFL.txt"));
    for (const f of fs.readdirSync(OPT.out)) fs.copyFileSync(path.join(OPT.out, f), path.join(d, "assets", f));
    let total = 0, count = 0;
    for (const r of walk(d)) { total += fs.statSync(path.join(d, r)).size; count++; }
    console.log(`[dist] ${d} — ${count} 文件共 ${fmt(total)} (原散文件 ~360)`);
  }
}

main();
