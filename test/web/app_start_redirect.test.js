// الرابط القديم azzamah.com/app/?start=1 ورابط /app العادي يتحوّلون للدعوة
// السريعة /q/، والرجوع بعد الدخول والأدمن وباقي روابط /app تبقى على التطبيق.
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

function run(code, search, opts = {}) {
  let target = null;
  const location = { search, pathname: opts.path || '/app/', hash: opts.hash || '', replace: (u) => { target = u; } };
  const keys = opts.keys || [];
  const localStorage = { get length() { return keys.length; }, key: (i) => keys[i] };
  vm.runInNewContext(code, { location, URLSearchParams, localStorage });
  return target;
}

for (const file of ['web/index.html', 'public/app/index.html']) {
  const code = firstScript(file);
  check(file + ': has the redirect script', code.includes("p.get('start') === '1'"));
  check(file + ': ?start=1 goes to /q/', run(code, '?start=1') === '/q/');
  check(file + ': keeps utm params', run(code, '?start=1&utm_source=ig&x=2&utm_campaign=eid') === '/q/?utm_source=ig&utm_campaign=eid');
  check(file + ': bare /app/ goes to /q/', run(code, '') === '/q/');
  check(file + ': bare /app goes to /q/', run(code, '', { path: '/app' }) === '/q/');
  check(file + ': /app/index.html goes to /q/', run(code, '', { path: '/app/index.html' }) === '/q/');
  check(file + ': bare /app keeps utm params', run(code, '?utm_source=ig', { path: '/app' }) === '/q/?utm_source=ig');
  check(file + ': signed-in web app user stays', run(code, '', { keys: ['flutter.x', 'sb-sayhaiiirpecqioxhcke-auth-token'] }) === null);
  check(file + ': /q session alone still redirects', run(code, '', { keys: ['azz_q_session'] }) === '/q/');
  check(file + ': OAuth return ?code= stays', run(code, '?code=abc') === null);
  check(file + ': OAuth return #access_token stays', run(code, '', { hash: '#access_token=x&refresh_token=y' }) === null);
  check(file + ': OAuth error hash stays', run(code, '', { hash: '#error=access_denied' }) === null);
  check(file + ': /app/i/slug stays', run(code, '', { path: '/app/i/ahmad-sara' }) === null);
  check(file + ': /app/g/token stays', run(code, '', { path: '/app/g/tok123' }) === null);
  check(file + ': ?login=1 stays on the app', run(code, '?login=1') === null);
  check(file + ': ?template= stays on the app', run(code, '?template=wedding-classic') === null);
  check(file + ': ?start=0 stays on the app', run(code, '?start=0') === null);
  check(file + ': ?plan= stays on the app', run(code, '?plan=standard') === null);
}

console.log(failures ? failures + ' failed' : 'all passed');
process.exit(failures ? 1 : 0);
