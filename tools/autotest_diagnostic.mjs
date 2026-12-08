// CDP integration regression: Chrome --remote-debugging-port=9222 and root HTTP :8080.
// Build first: haxe test.hxml
// Run: node tools/autotest_diagnostic.mjs [http://localhost:8080/index.html] [seven]
// Runs once and reads official AutoTest diagnostics without response rewriting or seed injection.
// Fixture readiness is asserted before each interaction.
// Does not read or write KD/Replay.bin.
// Restores kd.cfg, kd_ini and every story/profile/slot localStorage value in finally.
const base = process.argv[2] || 'http://localhost:8080/index.html';
const tabs = await (await fetch('http://localhost:9222/json')).json();
const page = tabs.find(t => t.type === 'page');
if (!page) throw new Error('No Chrome page available');
const ws = new WebSocket(page.webSocketDebuggerUrl);
let serial = 0;
const pending = new Map(), exceptions = [], results = [];
ws.onmessage = ({data}) => {
  const m = JSON.parse(data);
  if (m.id && pending.has(m.id)) {
    const {resolve, reject} = pending.get(m.id); pending.delete(m.id);
    m.error ? reject(new Error(JSON.stringify(m.error))) : resolve(m.result);
  }
  if (m.method === 'Runtime.exceptionThrown') exceptions.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text);
};
await new Promise((resolve, reject) => { ws.onopen = resolve; ws.onerror = reject; });
function send(method, params = {}) { return new Promise((resolve, reject) => { const id = ++serial; pending.set(id, {resolve, reject}); ws.send(JSON.stringify({id, method, params})); }); }
async function evaluate(expression) {
  const r = await send('Runtime.evaluate', {expression, returnByValue:true, awaitPromise:true});
  if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text);
  return r.result?.value;
}
const sleep = ms => new Promise(r => setTimeout(r, ms));
async function wait(expression, timeout = 15000) {
  const start = Date.now();
  while (Date.now() - start < timeout) { const v = await evaluate(expression); if(v) return v; await sleep(80); }
  throw new Error(`Timed out: ${expression}; state=${await state()}`);
}
const state = () => evaluate('window.__kd?.stateObj?.__class__?.__name__');
const ready = name => wait(`window.__kd?.stateObj?.__class__?.__name__ === 'kd.ui.${name}' && !window.__kd.inTransition() && window.__kd.stateObj.built !== false`);
async function navigate(query, expected) {
  await send('Page.navigate', {url: `${base}?${query}`});
  await sleep(200); await ready(expected);
}
async function key(vk) {
  await send('Input.dispatchKeyEvent', {type:'rawKeyDown', windowsVirtualKeyCode:vk, nativeVirtualKeyCode:vk});
  await sleep(65);
  await send('Input.dispatchKeyEvent', {type:'keyUp', windowsVirtualKeyCode:vk, nativeVirtualKeyCode:vk});
  await sleep(65);
}
async function ticks(n, stop = '') {
  await evaluate(`(() => { for(let i=0;i<${n};i++){ if(${stop || 'false'}) break; window.__kd.tick(1/60); } })()`);
  await sleep(50);
}
function check(value, message) { if(!value) throw new Error(message); }
async function test(name, run) {
  if(process.argv[3] && !name.includes(process.argv[3]))return;
  try { const detail = await run(); results.push({name, pass:true, detail}); }
  catch(e) { results.push({name, pass:false, error:e.message}); }
  console.log(JSON.stringify(results.at(-1)));
}
async function pad(player,binding){await key(await evaluate(`window.__cfg.keyBindings[${player}][${binding}]`));}
async function keyState(vk,down){await send('Input.dispatchKeyEvent',{type:down?'rawKeyDown':'keyUp',windowsVirtualKeyCode:vk,nativeVirtualKeyCode:vk});}

// Hold Main.update while real CDP key events arrive, then consume the chord in one 60Hz tick.
async function chord(bindings){
 const codes=await evaluate(`window.__cfg.keyBindings[0]`);
 await evaluate(`window.__storyChordUpdate=window.__kd.app.update;window.__kd.app.update=()=>{}`);
 try{
  await Promise.all(bindings.map(b=>keyState(codes[b],true)));await sleep(30);
  await evaluate(`(()=>{const a=window.__kd.app;a.speedAcc=0;a.lastStamp=0;window.__storyChordUpdate.call(a,1/60)})()`);
  await Promise.all(bindings.map(b=>keyState(codes[b],false)));
 }finally{await evaluate(`window.__kd.app.update=window.__storyChordUpdate;delete window.__storyChordUpdate`)}
 await sleep(100);
}
await send('Runtime.enable');await send('Network.enable');await send('Network.setCacheDisabled',{cacheDisabled:true});await send('Page.bringToFront');await navigate('menu=1','MenuState');
const storageFilter='k==="kd.cfg"||k==="kd_ini"||/story|profile/i.test(k)';
const originalStorage=await evaluate(`Object.fromEntries(Object.keys(localStorage).filter(k=>${storageFilter}).map(k=>[k,localStorage.getItem(k)]))`);
try{





// Read official metadata without replacing JavaScript, changing seeds or retrying failures.
const {writeFileSync,mkdirSync}=await import('node:fs');const {createHash}=await import('node:crypto');
const source=await(await fetch(base.replace(/index\.html$/,'bin/kd.js'))).text();
await evaluate(`Object.assign(window.__cfg,{fpsDisplay:false,speedIndex:0,hitStop:true,sameChar:false,damageDisplay:true,weaponCount:4,attackButtonGuard:true,randomMartialType:false,itemSpawn:true,friendlyFire:false,comboMove:true,terrainDamage:true,deathTerrainMode:1,weaponPoints:Array(14).fill(10)});window.__cfg.save()`);
const fixture=await evaluate('JSON.parse(localStorage.getItem("kd.cfg"))');
let consoleLines=[];const prior=ws.onmessage;ws.onmessage=ev=>{const m=JSON.parse(ev.data);if(m.method==='Runtime.consoleAPICalled'){const line=m.params.args.map(a=>a.value??a.description??'').join(' ');if(/FAIL|AUTOTEST/.test(line)){consoleLines.push(line);if(consoleLines.length>25)consoleLines.shift();}}prior(ev)};
const seven=process.argv[3]==='seven';await send('Page.navigate',{url:base+'?autotest=1'+(seven?'&seven=1':'')});await wait('window.__kdTest',30000);ws.onmessage=prior;
const result=await evaluate('window.__kdTest');mkdirSync('_diagnostics',{recursive:true});
const record={sourceSha256:createHash('sha256').update(source).digest('hex'),seven,fixture,result,console:consoleLines,exceptions};const evidencePath='_diagnostics/autotest_'+Date.now()+'_seed'+result.diagnostics?.rng.start.seed+'.json';writeFileSync(evidencePath,JSON.stringify(record,null,2));
const d=result.diagnostics;check(d&&Array.isArray(d.failedChecks)&&Array.isArray(d.fighters),'Official diagnostics missing');
for(const key of ['start','afterSubtests','beforeSmoke','end'])check(Number.isInteger(d.rng[key]?.seed)&&Number.isInteger(d.rng[key]?.state),'RNG snapshot missing '+key);
check(d.config.start.comboMove&&d.config.start.weaponPoints.every(v=>v===10),'Config fixture not installed');check((d.failedChecks.length===0)===result.ok,'Failed-check names inconsistent with result');check(d.fighters.length===(seven?8:2),'Fighter diagnostics incomplete');check(exceptions.length===0,'Runtime exceptions');
console.log(JSON.stringify({ok:result.ok,failedChecks:d.failedChecks,rng:d.rng,batch:result.batchFix,output:evidencePath}));process.exitCode=result.ok?0:1;
}finally{
 await evaluate(`(()=>{const snapshot=${JSON.stringify(originalStorage)};for(const k of Object.keys(localStorage)){if((${storageFilter})&&!Object.hasOwn(snapshot,k))localStorage.removeItem(k);}for(const[k,v]of Object.entries(snapshot))localStorage.setItem(k,v);})()`);const restored=await evaluate(`Object.fromEntries(Object.keys(localStorage).filter(k=>${storageFilter}).map(k=>[k,localStorage.getItem(k)]))`);check(JSON.stringify(Object.entries(restored).sort())===JSON.stringify(Object.entries(originalStorage).sort()),"Storage restoration mismatch");console.log(JSON.stringify({storageRestored:true}));ws.close();
}




