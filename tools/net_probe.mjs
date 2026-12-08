// net_probe.mjs <url> [waitMs] — 导航并统计 4xx/5xx 失败请求 (一次性诊断)
const url = process.argv[2];
const waitMs = parseInt(process.argv[3] || '8000', 10);

const list = await (await fetch('http://localhost:9222/json')).json();
let page = list.find(t => t.type === 'page' && t.url === url)
        || list.find(t => t.type === 'page' && !t.url.startsWith('chrome'));
if (!page) { console.error('no page'); process.exit(1); }

const ws = new WebSocket(page.webSocketDebuggerUrl);
let id = 0; const pending = new Map();
const send = (m, p = {}) => new Promise((res, rej) => {
	const i = ++id; pending.set(i, { res, rej });
	ws.send(JSON.stringify({ id: i, method: m, params: p }));
});
const fails = [];
ws.onmessage = ev => {
	const m = JSON.parse(ev.data);
	if (m.id && pending.has(m.id)) {
		const p = pending.get(m.id); pending.delete(m.id);
		m.error ? p.rej(new Error(JSON.stringify(m.error))) : p.res(m.result);
	}
	if (m.method === 'Network.responseReceived' && m.params.response.status >= 400)
		fails.push(m.params.response.status + ' ' + m.params.response.url);
};
await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
await send('Network.enable');
await send('Page.enable');
await send('Network.setCacheDisabled', { cacheDisabled: true }); // 防 kd.js heuristic cache 喂旧码
if (page.url !== url) await send('Page.navigate', { url });
else await send('Page.reload', { ignoreCache: true }); // 同 URL 也要重载才抓得到启动请求
await new Promise(r => setTimeout(r, waitMs));
console.log('page:', page.url);
console.log('fails:', fails.length);
for (const f of fails) console.log('  ' + f);
process.exit(0);
