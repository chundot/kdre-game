// CDP 截图工具: node tools/cdpshot.mjs <out.png> [url]
// 连接 localhost:9222 已打开的 Chrome 页, Page.captureScreenshot 保存 PNG
import { writeFileSync } from 'fs';
const out = process.argv[2] || 'shot.png';
const urlFilter = process.argv[3] || null;

const list = await (await fetch('http://localhost:9222/json')).json();
const page = list.find(t => t.type === 'page' && (!urlFilter || t.url.includes(urlFilter))) || list.find(t => t.type === 'page');
if (!page) { console.error('no page'); process.exit(1); }

const ws = new WebSocket(page.webSocketDebuggerUrl);
let id = 0;
const pending = new Map();
function send(method, params = {}) {
  return new Promise((res, rej) => {
    const mid = ++id;
    pending.set(mid, { res, rej });
    ws.send(JSON.stringify({ id: mid, method, params }));
  });
}
ws.onmessage = ev => {
  const m = JSON.parse(ev.data);
  if (m.id && pending.has(m.id)) {
    const p = pending.get(m.id);
    pending.delete(m.id);
    m.error ? p.rej(new Error(JSON.stringify(m.error))) : p.res(m.result);
  }
};
await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });

// 等待一小段真实时间让画面稳定
await new Promise(r => setTimeout(r, 1500));
const shot = await send('Page.captureScreenshot', { format: 'png' });
writeFileSync(out, Buffer.from(shot.data, 'base64'));
console.log('saved', out, shot.data.length, 'bytes');
process.exit(0);