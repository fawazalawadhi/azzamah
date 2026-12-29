// أرقام الحسابات في صفحة دفع الموقع لازم تطابق شاشة الدفع بالتطبيق حرف بحرف.
const fs = require('fs');
const path = require('path');
const read = (...p) => fs.readFileSync(path.join(__dirname, '..', '..', ...p), 'utf8');
const dart = read('lib', 'screens', 'manual_payment_screen.dart');
const html = read('public', 'q', 'index.html');
const js = read('public', 'q', 'q.js');
let failures = 0;
function check(name, ok) { if (!ok) failures++; console.log((ok ? 'ok   ' : 'FAIL ') + name); }

const app = [...dart.matchAll(/_AccountTile\(\s*label: '([^']+)',\s*value: '(\d+)'/g)].map((m) => [m[1], m[2]]);
const site = [...html.matchAll(/class="pay-acct-name">([^<]+)<\/span><strong class="pay-acct-num" dir="ltr">(\d+)</g)].map((m) => [m[1], m[2]]);
const copies = [...html.matchAll(/data-copy="(\d+)"/g)].map((m) => m[1]);

check('the app lists accounts', app.length > 0);
check('site shows the same accounts in the same order', JSON.stringify(site) === JSON.stringify(app));
check('each copy button copies the number shown', JSON.stringify(copies) === JSON.stringify(site.map((a) => a[1])));
check('copy buttons are wired', /\$\('payAccounts'\)\.addEventListener\('click'/.test(js));
check('accounts are hidden when nothing is due', /class="pay-accounts pay-only"/.test(html));

console.log(failures ? failures + ' FAILED' : 'ALL PASSED');
process.exit(failures ? 1 : 0);
