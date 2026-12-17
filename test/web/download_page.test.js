// صفحة تحميل التطبيق (public/download) وروابطها في الصفحة الرئيسية.
// التشغيل من جذر المشروع: npm install --no-save jsdom@24 && node test/web/download_page.test.js
const fs = require('fs');
const path = require('path');
const { JSDOM } = require('jsdom');

const root = path.join(__dirname, '..', '..');
const page = fs.readFileSync(path.join(root, 'public', 'download', 'index.html'), 'utf8');
const home = fs.readFileSync(path.join(root, 'public', 'index.html'), 'utf8');
let failures = 0;
function check(name, cond) { console.log((cond ? 'PASS ' : 'FAIL ') + name); if (!cond) failures++; }
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function boot(ua, apk) {
  const { VirtualConsole } = require('jsdom');
  const vc = new VirtualConsole();
  // بدون runScripts وقت التحليل، ونشغّل سكربت الصفحة بعد ما نركّب fetch.
  const dom = new JSDOM(page, { url: 'https://azzamah.com/download/', runScripts: 'outside-only', pretendToBeVisual: true, resources: new (require('jsdom').ResourceLoader)({ userAgent: ua }), virtualConsole: vc });
  const w = dom.window;
  w.fetch = (url, opts) => {
    check('checks the apk with HEAD', url === 'https://media.azzamah.com/app/azzamah.apk' && opts.method === 'HEAD');
    if (!apk) return Promise.resolve({ ok: true, status: 200, headers: { get: (k) => (k === 'content-type' ? 'text/html' : null) } });
    return Promise.resolve({ ok: true, status: 200, headers: { get: (k) => (k === 'content-type' ? 'application/vnd.android.package-archive' : k === 'content-length' ? String(115 * 1048576) : null) } });
  };
  w.document.querySelectorAll('script:not([src])').forEach((el) => w.eval(el.textContent));
  return w;
}

(async () => {
  const a = boot('Mozilla/5.0 (Linux; Android 14; SM-S918B) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36', true);
  await sleep(50);
  const h = a.document.documentElement;
  check('android detected', h.classList.contains('is-android'));
  check('download link points to the apk', a.document.getElementById('dl').getAttribute('href') === '/download/azzamah.apk');
  check('shows the size', a.document.getElementById('dlMeta').textContent.includes('115'));
  check('button enabled', !a.document.getElementById('dl').hasAttribute('aria-disabled'));

  const i = boot('Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148', true);
  await sleep(50);
  check('iphone detected', i.document.documentElement.classList.contains('is-ios'));
  check('no «دعواتي» link on the download page', !page.includes('/q/#mine') && !page.includes('دعواتي'));

  const m = boot('Mozilla/5.0 (Linux; Android 14) Chrome/120 Mobile', false);
  await sleep(50);
  check('missing apk disables the button', m.document.getElementById('dl').getAttribute('aria-disabled') === 'true');
  check('missing apk says it is coming', m.document.getElementById('dlText').textContent === 'التطبيق يتجهّز');

  check('home: header link', /class="nav-links"[\s\S]*?href="\/download\/"[\s\S]*?<\/ul>/.test(home));
  check('home: hero link', home.includes('class="hero-app"'));
  check('home: app section', home.includes('<section id="app">') && home.includes('class="btn btn-app"'));
  check('home: footer link', /<footer>[\s\S]*href="\/download\/"[\s\S]*<\/footer>/.test(home));
  check('home and marketing copy match', home === fs.readFileSync(path.join(root, 'marketing-site', 'index.html'), 'utf8'));
  const fb = JSON.parse(fs.readFileSync(path.join(root, 'firebase.json'), 'utf8')).hosting;
  check('apk link redirects to R2', (fb.redirects || []).some((r) => r.source === '/download/azzamah.apk' && r.destination === 'https://media.azzamah.com/app/azzamah.apk'));

  console.log(failures ? failures + ' FAILED' : 'ALL PASSED');
  process.exit(failures ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(2); });
