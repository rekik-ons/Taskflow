// Cache only compiled, public app assets. Keep Hive and user files out of the cache.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const root = path.resolve(process.argv[2] || 'build/web');
const index = path.join(root,'index.html');
const tag = '<script src="register-offline.js"></script>';
const html = fs.readFileSync(index,'utf8');
if (!html.includes(tag)) fs.writeFileSync(index,html.replace('</body>',tag+'</body>'));
fs.writeFileSync(path.join(root,'register-offline.js'),
  "if ('serviceWorker' in navigator) navigator.serviceWorker.register('./taskly-worker.js').catch(console.warn);");
const files = [];
function visit(dir) {
  for (const entry of fs.readdirSync(dir,{withFileTypes:true})) {
    const file = path.join(dir,entry.name);
    if (entry.isDirectory()) visit(file);
    else if (entry.isFile() && !['taskly-worker.js','flutter_service_worker.js'].includes(entry.name)
      && !entry.name.endsWith('.map')) files.push(path.relative(root,file).split(path.sep).join('/'));
  }
}
visit(root);
if (!files.includes('main.dart.js')) throw Error('Missing Flutter bundle');
const hash = crypto.createHash('sha256');
for (const f of files.sort()) hash.update(f).update(fs.readFileSync(path.join(root,f)));
const version = 'taskly-web-'+hash.digest('hex').slice(0,20);
const worker = `
const version = ${JSON.stringify(version)};
const files = ${JSON.stringify(files)};
const assets = new Set(files.map(f => new URL(f,self.registration.scope).href));
self.addEventListener('install', event => event.waitUntil(
  caches.open(version).then(cache => cache.addAll([...assets]))
));
self.addEventListener('activate',event => event.waitUntil((async () => {
  for (const key of await caches.keys()) {
    if (key.startsWith('taskly-web-') && key !== version) await caches.delete(key);
  }
  await self.clients.claim();
})()));
self.addEventListener('fetch',event => {
  if (event.request.method !== 'GET') return;
  const url = new URL(event.request.url);
  url.search = '';
  if (url.href === self.registration.scope) url.pathname += 'index.html';
  if (!assets.has(url.href)) return;
  event.respondWith(caches.open(version).then(async cache =>
    (await cache.match(url.href)) || fetch(event.request)));
});
`;
fs.writeFileSync(path.join(root,'taskly-worker.js'),worker);
console.log('Prepared',files.length,'assets in',version);
