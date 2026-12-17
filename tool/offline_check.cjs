const fs = require('node:fs'), os = require('node:os'), path = require('node:path');
const vm = require('node:vm'), assert = require('node:assert/strict');
const root = fs.mkdtempSync(path.join(os.tmpdir(),'taskly-check-'));
async function verify(){
  fs.copyFileSync('web/index.html',path.join(root,'index.html'));
  fs.writeFileSync(path.join(root,'main.dart.js'),'// fixture');
  require('node:child_process').execFileSync(process.execPath,['tool/offline.cjs',root]);
  const listeners = {}, scope = 'https://example.test/';
  const files = new Set();
  const cache = {addAll:list => list.forEach(f=>files.add(f)),match:f=>files.has(f)?f:null};
  const context = {URL,self:{registration:{scope}, clients:{claim(){}},
    addEventListener:(name,cb)=>listeners[name]=cb},
    caches:{open:async()=>cache, keys:async()=>[]}};
  vm.runInNewContext(fs.readFileSync(path.join(root,'taskly-worker.js'),'utf8'),context);
  for(const phase of ['install','activate']){
    let promise;
    listeners[phase]({waitUntil:p=>promise=p});
    await promise;
  }
  async function get(url) {
    let result;
    listeners.fetch({request:{method:'GET',url},respondWith:p=>result=p});
    return result;
  }
  assert.equal(await get(scope),scope+'index.html');
  assert.equal(await get(scope+'main.dart.js?v=2'),scope+'main.dart.js');
  assert.equal(await get(scope+'personal.json'),undefined);
  assert.equal(await get('https://other.test/main.dart.js'),undefined);
  console.log('Offline fixture checks passed');
}
verify().finally(()=>fs.rmSync(root,{recursive:true,force:true}));
