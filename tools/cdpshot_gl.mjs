// Screenshot via WebGL, rAF-synced: inside a requestAnimationFrame callback (same task
// as the game's draw), drawImage the WebGL canvas onto a 2D canvas and toDataURL it.
// Note: the previous approach (Page.addScriptToEvaluateOnNewDocument patching getContext
// to force preserveDrawingBuffer, then toDataURL after 4s) silently stopped working —
// the patch was not applied in the page and post-frame toDataURL returned uniform black.
// CLI unchanged: node tools/cdpshot_gl.mjs <out.png> <url> [waitMs]
import { writeFileSync } from 'fs';
const list = await (await fetch('http://localhost:9222/json')).json();
const page = list.find(t => t.type === 'page');
if (!page) { console.error('no page'); process.exit(1); }
const ws = new WebSocket(page.webSocketDebuggerUrl);
let id = 0; const pending = new Map();
function send(method, params = {}) {
  return new Promise((res, rej) => {
    const mid = ++id; pending.set(mid, { res, rej });
    ws.send(JSON.stringify({ id: mid, method, params }));
  });
}
ws.onmessage = ev => {
  const m = JSON.parse(ev.data);
  if (m.id && pending.has(m.id)) {
    const p = pending.get(m.id); pending.delete(m.id);
    m.error ? p.rej(new Error(JSON.stringify(m.error))) : p.res(m.result);
  }
};
await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
await send('Page.enable');
await send('Page.bringToFront').catch(() => {});
const out = process.argv[2] || '_tmp_gl.png';
const url = process.argv[3] || 'http://localhost:8080/index.html?menu=1';
const waitMs = Number(process.argv[4] || 2500);
if (url && url !== '-') {
  await send('Page.navigate', { url });
  await new Promise(r => setTimeout(r, waitMs));
} else {
  await new Promise(r => setTimeout(r, 200));
}
const r = await send('Runtime.evaluate', { expression: `
  (async function(){
    const c=document.querySelector("canvas");
    if(!c) return null;
    await Promise.race([
      new Promise(res=>requestAnimationFrame(res)),
      new Promise(res=>setTimeout(res, 500))
    ]);
    const t=document.createElement("canvas"); t.width=c.width; t.height=c.height;
    const g=t.getContext("2d");
    g.drawImage(c,0,0);
    return t.toDataURL("image/png");
  })()
`, returnByValue: true, awaitPromise: true });
console.log('eval result:', JSON.stringify(r));
if (!r.result?.value) { console.error('capture failed: no dataURL'); process.exit(2); }
writeFileSync(out, Buffer.from(r.result.value.split(',')[1], 'base64'));
console.log('saved', out);
process.exit(0);
