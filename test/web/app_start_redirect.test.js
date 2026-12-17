// الرابط القديم azzamah.com/app/?start=1 يتحوّل للدعوة السريعة /q/،
// وباقي روابط /app تبقى على تطبيق الويب.
// التشغيل من جذر المشروع: node test/web/app_start_redirect.test.js
const fs = require('fs');
const path = require('path');
const vm = require('vm');

const root = path.join(__dirname, '..', '..');
let failures = 0;
function check(name, cond) { console.log((cond ? 'PASS ' : 'FAIL ') + name); if (!cond) failures++; }

function firstScript(file) {
  const html = fs.readFileSync(path.join(root, file), 'utf8');
  const m = html.match(/<script>([\s\S]*?)<\/script>/);
  return m ? m[1] : '';
}

function run(code, search) {
  let target = null;
  const location = { search, replace: (u) => { target = u; } };
  vm.runInNewContext(code, { location, URLSearchParams });
  return target;
}

for (const file of ['web/index.html', 'public/app/index.html']) {
  const code = firstScript(file);
  check(file + ': has the start=1 script', code.includes("p.get('start') !== '1'"));
  check(file + ': ?start=1 goes to /q/', run(code, '?start=1') === '/q/');
  check(file + ': keeps utm params', run(code, '?start=1&utm_source=ig&x=2&utm_campaign=eid') === '/q/?utm_source=ig&utm_campaign=eid');
  check(file + ': no params stays on the app', run(code, '') === null);
  check(file + ': ?login=1 stays on the app', run(code, '?login=1') === null);
  check(file + ': ?template= stays on the app', run(code, '?template=wedding-classic') === null);
  check(file + ': ?start=0 stays on the app', run(code, '?start=0') === null);
}

console.log(failures ? failures + ' failed' : 'all passed');
process.exit(failures ? 1 : 0);
