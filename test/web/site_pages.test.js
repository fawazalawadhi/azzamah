// الصفحة الرئيسية وصفحات الخصوصية والأسئلة الشائعة والشروط والأحكام.
// التشغيل من جذر المشروع: npm install --no-save jsdom@24 && node test/web/site_pages.test.js
const fs = require('fs');
const path = require('path');
const { JSDOM, VirtualConsole } = require('jsdom');

const root = path.join(__dirname, '..', '..');
let failures = 0;
function check(name, cond) { console.log((cond ? 'PASS ' : 'FAIL ') + name); if (!cond) failures++; }
const read = (f) => fs.readFileSync(path.join(root, f), 'utf8');

// الصفحة الرئيسية: نسختين متطابقتين، بدون رقم الدعوات، والروابط القانونية موصولة.
const home = read('public/index.html');
check('public/index.html matches marketing-site/index.html', home === read('marketing-site/index.html'));
check('no invitation count on the homepage', !home.includes('2,000') && !home.includes('live-invitation-count"') && !home.includes('fetchLiveInvitationCount'));
check('trust card says جاهزة في دقائق', /trust-num ar">جاهزة <span class="m-br">في دقائق<\/span>/.test(home));
check('governorates card can break on mobile', home.includes('كل محافظات <span class="m-br">اليمن</span>') && /\.m-br\{ display:block; \}/.test(home));
check('footer links to /faq/', home.includes('<a href="/faq/">الأسئلة الشائعة</a>'));
check('footer links to /privacy/', home.includes('<a href="/privacy/">سياسة الخصوصية</a>'));
check('footer links to /terms/', home.includes('<a href="/terms/">الشروط والأحكام</a>'));
check('no dead footer links', !/<a href="#">/.test(home.slice(home.indexOf('<footer>'))));

const firebase = JSON.parse(read('firebase.json'));
const noCache = firebase.hosting.headers.map((h) => h.source);

for (const page of ['privacy', 'faq', 'terms']) {
  const file = `public/${page}/index.html`;
  const html = read(file);
  const errors = [];
  const vc = new VirtualConsole();
  vc.on('jsdomError', (e) => errors.push(e.message));
  const dom = new JSDOM(html, { url: `https://azzamah.com/${page}/`, virtualConsole: vc });
  const doc = dom.window.document;
  check(`${page}: parses without errors`, errors.length === 0);
  check(`${page}: rtl arabic with mobile viewport`, doc.documentElement.dir === 'rtl' && doc.documentElement.lang === 'ar' && !!doc.querySelector('meta[name=viewport]'));
  check(`${page}: has a title and h1`, !!doc.title && !!doc.querySelector('h1'));
  // صفحات ثابتة: ولا سكربت، إلا سكربت الأسئلة الصغير اللي يقرا عرض الإطلاق من plan_limits.
  const scripts = [...doc.querySelectorAll('script')];
  check(`${page}: no scripts (except the faq offer line)`, scripts.length === 0 ||
    (page === 'faq' && scripts.length === 1 && !scripts[0].src && scripts[0].textContent.includes('plan_limits') && scripts[0].textContent.includes('faq-offer')));
  check(`${page}: no-cache header in firebase.json`, noCache.includes(`/${page}/index.html`));
  const links = [...doc.querySelectorAll('a[href]')].map((a) => a.getAttribute('href'));
  const local = links.filter((h) => h.startsWith('/'));
  const missing = local.filter((h) => {
    const p = h.split('#')[0];
    const f = p.endsWith('/') ? p + 'index.html' : p;
    return !fs.existsSync(path.join(root, 'public', f));
  });
  check(`${page}: every local link exists (${local.length})`, missing.length === 0 || console.log('  missing', missing));
  const external = links.filter((h) => !h.startsWith('/'));
  check(`${page}: only WhatsApp and support email outside the site`, external.every((h) => h === 'https://wa.me/967783092182' || h.startsWith('https://wa.me/967783092182?text=') || h === 'mailto:support@azzamah.com'));
  check(`${page}: no em dash`, !html.includes('—'));
}

const faq = read('public/faq/index.html');
check('faq: basic plan official price and launch offer', faq.includes('5,000 ريال يمني قديم (40 ريال سعودي)') && faq.includes('3,500 ريال يمني قديم (25 ريال سعودي)'));
check('home: basic plan shows the launch offer', home.includes('data-tier="standard"') && home.includes('<b>3,500</b>') && home.includes('بدل 5,000 ريال يمني قديم · 40 ريال سعودي'));
check('home: no emoji left', !/[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]/u.test(home.replace(/<!--[\s\S]*?-->/g, '').replace(/\u2713/g, '')));
check('faq: prices match the homepage', ['3,000', '8,000', '+2,500', '+5,000', '+20', '+40'].every((p) => home.includes(p) && faq.includes(p)) && faq.includes('13,000 ريال يمني قديم (100') && !faq.includes('15,000') && !faq.includes('7,000') && !faq.includes('+50'));
const terms = read('public/terms/index.html');
check('terms: refund and activation match the faq', terms.includes('70%') && terms.includes('12 ساعة') && faq.includes('70%') && faq.includes('12 ساعة'));
const privacy = read('public/privacy/index.html');
for (const [name, html] of [['privacy', privacy], ['faq', faq], ['terms', terms]]) {
  check(`${name}: says 30 days after the event`, html.includes('بعد يوم المناسبة بـ 30 يوم'));
  check(`${name}: says 90 days with no event date`, html.includes('بـ 90 يوم'));
}
check('privacy: no longer says data is kept until you delete it', !privacy.includes('تبقى محفوظة لين تحذفها'));
check('home: partner join block always visible', /<section id="partner-join">/.test(home) && !/<section id="partner-join"[^>]*hidden/.test(home));
check('home: partner join goes to WhatsApp', /id="partner-join">[\s\S]*?href="https:\/\/wa\.me\/967783092182\?text=/.test(home));
check('faq: at least 15 questions', (faq.match(/<summary>/g) || []).length >= 15);

// phase22: كل سعر يقول أي ريال، وروابط السوشيل بالفوتر مخفية لحد ما توصل من القاعدة
for (const [name, html] of [['home', home], ['faq', faq]]) {
  check(`${name}: no bare riyal sign`, !html.includes('\ufdfc'));
  check(`${name}: prices name both currencies`, ['3,000 ريال يمني قديم', '25 ريال سعودي', '60 ريال سعودي', '40 ريال سعودي'].every((t) => html.replace(/<\/b><span>/g, ' ').replace(/<div class="price-sar">أو /g, '').includes(t.split(' ')[0]) && html.includes(t.split(' ').slice(1).join(' '))));
}
check('home: social links block hidden by default', /<div class="footer-social" id="footer-social" hidden>/.test(home));
check('home: social links read from public_social_links', home.includes('/rest/v1/rpc/public_social_links'));

console.log(failures ? failures + ' failed' : 'ALL PASSED');
process.exit(failures ? 1 : 0);
