// Dependency-free JS bridge tests with a simulated Notifications API.
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const html = fs.readFileSync(__dirname + '/../web/index.html','utf8');
const code = html.split('<script>')[1].split('</script>')[0];
async function check() {
  const ctx = {isSecureContext:true};
  ctx.window = ctx;
  vm.runInNewContext(code,ctx);
  assert.equal(await ctx.tasklyRequest(),false);
  assert.equal(ctx.tasklyNotify('a','b','c'),false);
  let notification, focused = false;
  ctx.focus = () => { focused = true; };
  ctx.Notification = class {
    static permission = 'denied';
    static async requestPermission() {return this.permission;}
    constructor(title, options) {notification = this; this.options = options; this.title = title;}
    close() {this.closed = true;}
  };
  assert.equal(await ctx.tasklyRequest(),false);
  assert.equal(ctx.tasklyNotify('a','b','c'),false);
  ctx.Notification.permission = 'granted';
  assert.equal(await ctx.tasklyRequest(),true);
  assert.equal(ctx.tasklyNotify('Review','Due','abc'),true);
  assert.equal(notification.options.tag,'abc');
  assert.equal(notification.title,'Review');
  notification.onclick();
  assert.ok(focused && notification.closed);
  ctx.isSecureContext = false;
  assert.equal(await ctx.tasklyRequest(),false);
  console.log('Simulated Notifications API checks passed');
}
check().catch(e => {console.error(e);process.exitCode=1;});
