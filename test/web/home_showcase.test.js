// عرض الدعوة الحي في الصفحة الرئيسية (قسم #showcase).
// التشغيل من جذر المشروع: npm install --no-save jsdom@24 && node test/web/home_showcase.test.js
const fs = require('fs');
const path = require('path');
const { JSDOM, VirtualConsole } = require('jsdom');

const root = path.join(__dirname, '..', '..');
let failures = 0;
function check(name, cond) { console.log((cond ? 'PASS ' : 'FAIL ') + name); if (!cond) failures++; }
const home = fs.readFileSync(path.join(root, 'marketing-site/index.html'), 'utf8');

check('public/index.html has the same showcase', fs.readFileSync(path.join(root, 'public/index.html'), 'utf8') === home);
check('one showcase section', (home.match(/id="showcase"/g) || []).length === 1);
const iHero = home.indexOf('<section class="hero">'), iShow = home.indexOf('id="showcase"'), iTrust = home.indexOf('<div class="trust-bar">');
check('showcase sits right after the hero, before the trust bar', iHero > 0 && iHero < iShow && iShow < iTrust);
const sec = home.slice(home.lastIndexOf('<section', iShow), home.indexOf('</section>', iShow));
const imgs = [...sec.matchAll(/<img [^>]*src="([^"]+)"/g)].map((m) => m[1]);
check('showcase uses only the real invitation pictures, no video', !/<video|url\(/.test(sec) && imgs.length > 0 && imgs.every((s) => s.startsWith('assets/images/showcase/')));
check('long invitation picture loads lazily', /invite-long\.webp"[^>]*loading="lazy"/.test(sec));
const bytes = [...new Set(imgs)].reduce((t, s) => { const f = path.join(root, 'marketing-site', s); check(`${s} exists in marketing-site and public`, fs.existsSync(f) && fs.existsSync(path.join(root, 'public', s))); return t + (fs.existsSync(f) ? fs.statSync(f).size : 0); }, 0);
check(`showcase pictures stay light (${Math.round(bytes / 1024)} KB < 300 KB)`, bytes < 300 * 1024);
check('eight feature icons', (sec.match(/class="sc-chip /g) || []).length === 8);
check('reduced motion handled in css and js', /prefers-reduced-motion: reduce\)\{\s*\.sc-gate/.test(home) && home.includes("matchMedia('(prefers-reduced-motion: reduce)')"));
check('name font loads only the letters it needs', /fonts\.googleapis\.com\/css2\?family=Amiri:wght@700&display=swap&text=%D8/.test(home));
check('pauses when off screen or tab hidden', home.includes('scIO.observe(stage)') && home.includes("addEventListener('visibilitychange'"));

function boot(reduce) {
  const errors = [];
  const vc = new VirtualConsole();
  vc.on('jsdomError', (e) => { if (!/Could not load|Not implemented/.test(e.message)) errors.push(e.message); });
  const dom = new JSDOM(home, {
    url: 'https://azzamah.com/', runScripts: 'dangerously', pretendToBeVisual: true, virtualConsole: vc,
    beforeParse(w) {
      w.fetch = () => Promise.reject(new Error('offline'));
      w.matchMedia = (q) => ({ matches: reduce && q.includes('reduce'), media: q, addEventListener() {}, removeEventListener() {} });
      w.IntersectionObserver = function (cb) { this.observe = (el) => cb([{ isIntersecting: true, target: el }], this); this.unobserve = this.disconnect = () => {}; };
    },
  });
  return { dom, errors };
}

(async () => {
  const { dom, errors } = boot(false);
  const d = dom.window.document;
  check('script runs without errors', errors.length === 0); if (errors.length) console.log(errors);
  check('first icon lit on start', d.querySelector('.sc-chip[data-step="0"]').classList.contains('on'));
  d.querySelector('.sc-chip[data-step="2"]').click();
  await new Promise((r) => setTimeout(r, 900));
  check('clicking the map icon opens the gate and lights it', d.getElementById('sc-screen').classList.contains('open') && d.querySelector('.sc-chip[data-step="2"]').classList.contains('on'));
  check('caption follows the step', d.getElementById('sc-cap').textContent.includes('الخريطة'));
  dom.window.close();

  const r = boot(true);
  const rd = r.dom.window.document;
  check('reduced motion: runs without errors', r.errors.length === 0);
  check('reduced motion: invitation shown open', rd.getElementById('sc-screen').classList.contains('open'));
  r.dom.window.close();

  console.log(failures ? `\n${failures} FAILED` : '\nALL PASSED');
  process.exit(failures ? 1 : 0);
})();
