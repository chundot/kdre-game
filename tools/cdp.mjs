// CDP 通用工具: node tools/cdp.mjs <cmd> [args...]
// cmd:
//   nav <url>          — 在第一个 page 标签导航
//   eval <expr>        — 执行 JS 返回 JSON 结果
//   shot <out.png>     — 截图
//   wait <expr> <ms>   — 轮询表达式直到非 null (默认 15s)
import { writeFileSync } from 'fs';

const cmd = process.argv[2];
const arg = process.argv[3] || '';
const list = await (await fetch('http://localhost:9222/json')).json();
const page = list.find(t => t.type === 'page');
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

async function main() {
  if (cmd === 'nav') {
    await send('Page.navigate', { url: arg });
    console.log('navigated', arg);
  } else if (cmd === 'reload') {
    await send('Page.reload', { ignoreCache: true });
    console.log('reloaded (cache bypassed)');
  } else if (cmd === 'eval') {
    const r = await send('Runtime.evaluate', { expression: arg, returnByValue: true, awaitPromise: true });
    console.log(JSON.stringify(r.result?.value ?? r.result, null, 1));
  } else if (cmd === 'shot' || cmd === 'shot0') {
    if (cmd === 'shot') await new Promise(r => setTimeout(r, 1200));
    const shot = await send('Page.captureScreenshot', { format: 'png' });
    writeFileSync(arg, Buffer.from(shot.data, 'base64'));
    console.log('saved', arg);
  } else if (cmd === 'key') {
    // node tools/cdp.mjs key <JS_key_name> <windowsKeyCode> <down|up>
    const keyName = process.argv[3];
    const vk = parseInt(process.argv[4], 10);
    const type = process.argv[5] || 'down';
    await send('Input.dispatchKeyEvent', {
      type: type === 'up' ? 'keyUp' : 'rawKeyDown',
      windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk,
      key: keyName, code: keyName,
    });
    if (type === 'up') {
      await send('Input.dispatchKeyEvent', {
        type: 'char', windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk,
        key: keyName, code: keyName, text: String.fromCharCode(vk),
      });
    }
    console.log('key', keyName, type);
    process.exit(0);
  } else if (cmd === 'wait') {
    const ms = parseInt(process.argv[4] || '15000', 10);
    const t0 = Date.now();
    while (Date.now() - t0 < ms) {
      const r = await send('Runtime.evaluate', { expression: arg, returnByValue: true });
      if (r.result?.value !== undefined && r.result?.value !== null) {
        console.log(JSON.stringify(r.result.value, null, 1));
        process.exit(0);
      }
      await new Promise(r => setTimeout(r, 500));
    }
    console.error('timeout waiting:', arg);
    process.exit(2);
  } else {
    console.error('unknown cmd');
    process.exit(1);
  }
  process.exit(0);
}
main().catch(e => { console.error(e); process.exit(3); });
