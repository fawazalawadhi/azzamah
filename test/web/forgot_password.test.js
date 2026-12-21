// «نسيت كلمة المرور» وروابط البريد بصفحة الدعوة السريعة (public/q) داخل jsdom:
//   npm install --no-save jsdom@24 && node test/web/forgot_password.test.js
const fs = require('fs');
const path = require('path');
const { JSDOM } = require('jsdom');

const Q = path.join(__dirname, '..', '..', 'public', 'q');
const html = fs.readFileSync(path.join(Q, 'index.html'), 'utf8');
const gen = fs.readFileSync(path.join(Q, 'azzamah-generator.js'), 'utf8');
const app = fs.readFileSync(path.join(Q, 'q.js'), 'utf8');

const calls = [];
let recoverStatus = 200;
function res(status, body) {
  const text = JSON.stringify(body);
  return Promise.resolve({ ok: status >= 200 && status < 300, status,
    json: () => Promise.resolve(JSON.parse(text)), text: () => Promise.resolve(text),
    arrayBuffer: () => Promise.resolve(new ArrayBuffer(0)) });
}
function mockFetch(url, opts = {}) {
  url = String(url);
  calls.push({ url, method: opts.method || 'GET', body: opts.body });
  if (url.includes('/auth/v1/recover')) {
    return recoverStatus === 200 ? res(200, {})
      : res(429, { code: 429, error_code: 'over_email_send_rate_limit', msg: 'email rate limit exceeded' });
  }
  if (url.includes('/auth/v1/signup')) return res(200, { id: 'u1', email: 'n@b.co' });
  if (url.includes('/rest/v1/templates')) return res(200, []);
  return res(404, { message: 'unmocked ' + url });
}

function page(url) {
  const dom = new JSDOM(html, { url, runScripts: 'dangerously', pretendToBeVisual: true });
  const w = dom.window;
  w.fetch = mockFetch;
  w.scrollTo = () => {};
  w.HTMLElement.prototype.scrollIntoView = function () {};
  w.Element.prototype.scrollBy = function () {};
  w.CSS = { escape: (s) => s };
  if (!w.crypto || !w.crypto.getRandomValues) w.crypto = require('crypto').webcrypto;
  w.eval(gen);
  w.eval(app);
  return w;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let failures = 0;
function check(name, cond, extra) {
  console.log((cond ? 'PASS ' : 'FAIL ') + name + (cond || extra === undefined ? '' : ' :: ' + extra));
  if (!cond) failures++;
}
async function until(fn, ms = 4000) {
  const t0 = Date.now();
  while (Date.now() - t0 < ms) { if (fn()) return true; await sleep(30); }
  return false;
}

(async () => {
  const w = page('https://azzamah.com/q/');
  const $ = (id) => w.document.getElementById(id);
  const click = (el) => el.dispatchEvent(new w.MouseEvent('click', { bubbles: true }));
  await sleep(100);

  check('no Apple sign-in on the page', !/apple/i.test(html.replace(/apple-touch-icon|-apple-system/g, '')));
  click($('loginBtn'));
  check('forgot link shown in sign-in mode', !$('authForgot').hidden);

  click($('authForgot'));
  check('asks for the email first', !$('authError').hidden && $('authError').textContent.includes('اكتب بريدك'));
  check('nothing sent without an email', !calls.some((c) => c.url.includes('/recover')));

  $('authForm').elements.email.value = 'a@b.co';
  click($('authForgot'));
  await until(() => !$('authOk').hidden);
  const rec = calls.find((c) => c.url.includes('/auth/v1/recover'));
  check('recover called with the email', rec && JSON.parse(rec.body).email === 'a@b.co');
  check('reset link goes to the web app', rec && decodeURIComponent(rec.url).includes('redirect_to=https://azzamah.com/app/'), rec && rec.url);
  check('friendly sent message', $('authOk').textContent.includes('إذا البريد مسجّل') && $('authError').hidden);

  recoverStatus = 429;
  click($('authForgot'));
  await until(() => !$('authError').hidden);
  check('rate limit message', $('authError').textContent.includes('انتظر دقيقة') && $('authOk').hidden, $('authError').textContent);

  click($('authSwitch'));
  check('forgot link hidden in sign-up mode', $('authForgot').hidden);
  $('authForm').elements.password.value = 'secret1';
  $('authForm').dispatchEvent(new w.Event('submit', { bubbles: true, cancelable: true }));
  await until(() => !$('authOk').hidden);
  const su = calls.find((c) => c.url.includes('/auth/v1/signup'));
  check('confirm link comes back to this page', su && decodeURIComponent(su.url).includes('redirect_to=https://azzamah.com/q/'), su && su.url);
  check('confirm message is shown in green', !$('authOk').hidden && $('authOk').textContent.includes('رسالة تأكيد'));

  // رابط منتهي: رسالة واضحة والرابط ينظف.
  const w2 = page('https://azzamah.com/q/#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired');
  await sleep(700);
  check('expired link: error removed from the address', !w2.location.hash.includes('error'), w2.location.hash);
  const t = w2.document.querySelector('.toast, #toast');
  check('expired link: message shown', !!t && t.textContent.includes('انتهت صلاحيته'), t && t.textContent);

  console.log(failures ? failures + ' FAILED' : 'ALL PASSED');
  process.exit(failures ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(2); });
