// 监听页面异常与控制台: node tools/cdpdbg.mjs <url> <seconds>
const url = process.argv[2];
const secs = parseInt(process.argv[3] || '8', 10);
const list = await (await fetch('http://localhost:9222/json')).json();
const page = list.find(t => t.type === 'page');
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
    const p = pending.get(m.id); pending.delete(m.id);
    m.error ? p.rej(new Error(JSON.stringify(m.error))) : p.res(m.result);
    return;
  }
  if (m.method === 'Runtime.exceptionThrown') {
    const d = m.params.exceptionDetails;
    console.log('[EXC]', d.text, d.exception?.description || '');
  } else if (m.method === 'Runtime.consoleAPICalled') {
    const p = m.params;
    if (p.type === 'error' || p.type === 'warning' || p.type === 'log') {
      console.log('[CON:' + p.type + ']', p.args.map(a => a.value ?? a.description ?? '').join(' ').slice(0, 300));
    }
  }
};
await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
await send('Runtime.enable');
await send('Log.enable').catch(() => {});
if (url) await send('Page.navigate', { url });
await new Promise(r => setTimeout(r, secs * 1000));
console.log('--- done ---');
process.exit(0);
