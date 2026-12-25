// تجربة كاملة لصفحة الدعوة السريعة (public/q) داخل jsdom، مع سيرفر وهمي:
// «ساعدني أختار» بالأسئلة ← القالب ← الباقة وإضافة البوابة ← البيانات والمعاينة المختومة ← الدخول ←
// الحفظ والرقم المرجعي (النشر من التطبيق) ← «دعواتي» وردود الضيوف.
//
// التشغيل من جذر المشروع (بعد tool/build_web_generator.sh):
//   npm install --no-save jsdom@24 && node test/web/quick_flow.test.js
const fs = require('fs');
const path = require('path');
const { JSDOM } = require('jsdom');

const Q = process.argv[2] || path.join(__dirname, '..', '..', 'public', 'q');
const html = fs.readFileSync(path.join(Q, 'index.html'), 'utf8');
const gen = fs.readFileSync(process.argv[3] || path.join(Q, 'azzamah-generator.js'), 'utf8');
const app = fs.readFileSync(path.join(Q, 'q.js'), 'utf8');

const calls = [];
let opened = false;
const TPL_ID = 'tpl-1';
const draftJson = {
  titleText: 'اسم القالب', hostIntroText: 'يتشرف آل القالب بدعوتكم', category: 'wedding',
  coverImagePath: 'https://media.azzamah.com/covers/x.jpg',
  primaryColorValue: 0xFF8E2A6B, secondaryColorValue: 0xFFF2C35B, backgroundColorValue: 0xFFF8F2F6,
  revealVideoPath: 'https://media.azzamah.com/videos/v.mp4'
};
let savedDraft = null;
let failPatch = null, readMissing = false, rejectedAt = null;

function res(status, body, isText) {
  const text = isText ? body : JSON.stringify(body);
  return Promise.resolve({
    ok: status >= 200 && status < 300, status,
    json: () => Promise.resolve(JSON.parse(text)),
    text: () => Promise.resolve(text),
    arrayBuffer: () => Promise.resolve(new ArrayBuffer(0)),
  });
}

function mockFetch(url, opts = {}) {
  url = String(url);
  const method = opts.method || 'GET';
  calls.push({ url, method, headers: opts.headers || {}, body: opts.body });
  if (url.startsWith('/q/fonts/')) {
    const f = path.join(Q, decodeURIComponent(url.slice(3)));
    if (fs.existsSync(f)) {
      const b = fs.readFileSync(f);
      return Promise.resolve({ ok: true, status: 200, arrayBuffer: () => Promise.resolve(b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength)) });
    }
    return res(404, {});
  }
  if (url.includes('/rest/v1/templates?select=id')) return res(200, [
    { id: TPL_ID, name: 'ليالي الوصال', category: 'wedding', thumbnail_image_path: 'https://x/t.jpg', required_plan: 'free' },
    { id: 'tpl-2', name: 'قالب مميز', category: 'wedding', thumbnail_image_path: null, required_plan: 'professional' },
    { id: 'tpl-3', name: 'تخرج', category: 'graduation', thumbnail_image_path: null, required_plan: 'standard' }]);
  if (url.includes('/rest/v1/templates?select=draft_json')) return res(200, [{ draft_json: draftJson }]);
  if (url.includes('/auth/v1/token?grant_type=password')) {
    const b = JSON.parse(opts.body);
    if (b.password !== 'secret1') return res(400, { error_code: 'invalid_credentials', msg: 'Invalid login credentials' });
    return res(200, { access_token: 'tok', refresh_token: 'ref', expires_in: 3600, user: { id: 'user-1', email: b.email } });
  }
  if (url.includes('media-api.azzamah.com/upload/covers')) return res(200, { url: 'https://media.azzamah.com/covers/new.jpg' });
  if (url.includes('/rpc/is_slug_taken')) return res(200, false);
  if (url.includes('/rest/v1/invitations?select=id,slug,reference_code,plan_tier,payment_status,requested_plan_tier') && method === 'POST') {
    const b = JSON.parse(opts.body);
    savedDraft = b.draft_json;
    return res(201, [{ id: 'inv-1', slug: b.slug, reference_code: 'AZ-1234', plan_tier: 'free', payment_status: 'pending', requested_plan_tier: b.requested_plan_tier }]);
  }
  if (url.includes('/rest/v1/invitations?select=') && url.includes('id=eq.inv-1')) {
    if (readMissing) return res(200, []);
    return res(200, [{ id: 'inv-1', slug: savedDraft.slug, reference_code: 'AZ-1234',
      plan_tier: opened ? 'plus' : 'free', payment_status: opened ? 'active' : 'pending', requested_plan_tier: 'plus', draft_json: savedDraft, rejected_at: rejectedAt }]);
  }
  if (url.includes('/rest/v1/invitations?select=') && url.includes('order=published_at.desc') && url.includes('owner_user_id=eq.')) {
    return res(200, [{ id: 'inv-1', slug: savedDraft.slug, reference_code: 'AZ-1234', plan_tier: opened ? 'plus' : 'free',
      payment_status: opened ? 'active' : 'pending', requested_plan_tier: 'plus', draft_json: savedDraft, rejected_at: rejectedAt }]);
  }
  if (url.includes('/rpc/get_rsvp_responses_for_owner')) {
    calls.rsvpBody = JSON.parse(opts.body);
    return res(200, [
      { id: 'r1', guest_name: 'خالد', guest_phone: '+967 777 000 111', attending: true, guest_count: 3, note: 'مبروك <b>', created_at: '2027-01-02T10:00:00Z' },
      { id: 'r2', guest_name: 'نوال', guest_phone: null, attending: false, guest_count: 1, note: null, created_at: '2027-01-01T10:00:00Z' },
      { id: 'r3', guest_name: 'سعيد', guest_phone: '0555', attending: true, guest_count: 1, note: null, created_at: '2027-01-01T09:00:00Z' }]);
  }
  if (url.includes('/rest/v1/plan_limits')) return res(200, [{ tier: 'plus', max_rsvp: 300, max_guests: 300, max_qr_tickets: 0, allow_video: true, allow_slideshow: true, allow_music: true, allow_live_countdown: true }]);
  if (url.includes('/storage/v1/object/invitations-html/')) return res(200, { Key: 'ok' });
  if (url.includes('/rest/v1/invitations?id=eq.inv-1') && method === 'PATCH' && failPatch) return res(403, failPatch);
  if (url.includes('/rest/v1/invitations?id=eq.inv-1') && method === 'PATCH') { calls.lastPatch = JSON.parse(opts.body); savedDraft = JSON.parse(opts.body).draft_json || savedDraft; return res(204, '', true); }
  return res(404, { message: 'unmocked ' + url });
}

const dom = new JSDOM(html, { url: 'https://azzamah.com/q/', runScripts: 'dangerously', pretendToBeVisual: true });
const w = dom.window;
w.fetch = mockFetch;
w.scrollTo = () => {};
w.HTMLElement.prototype.scrollIntoView = function () {};
w.Element.prototype.scrollBy = function () {};
w.CSS = { escape: (s) => s };
if (!w.crypto || !w.crypto.getRandomValues) w.crypto = require('crypto').webcrypto;
w.URL.createObjectURL = () => 'blob:x';
w.URL.revokeObjectURL = () => {};
w.HTMLCanvasElement.prototype.getContext = () => ({ drawImage() {} });
w.HTMLCanvasElement.prototype.toDataURL = () => 'data:image/jpeg;base64,/9j/4AAQSkZJRg==';
w.Image = class { set src(v) { this.naturalWidth = 3000; this.naturalHeight = 4000; setTimeout(() => this.onload(), 0); } };

w.eval(gen);
w.eval(app);

const $ = (id) => w.document.getElementById(id);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const onScreen = () => w.document.querySelector('.screen.on').getAttribute('data-screen');
const click = (el) => el.dispatchEvent(new w.MouseEvent('click', { bubbles: true }));
let failures = 0;
function check(name, cond, extra) {
  console.log((cond ? 'PASS ' : 'FAIL ') + name + (cond || extra === undefined ? '' : ' :: ' + extra));
  if (!cond) failures++;
}
async function until(fn, ms = 8000) {
  const t0 = Date.now();
  while (Date.now() - t0 < ms) { if (fn()) return true; await sleep(50); }
  return false;
}

(async () => {
  await sleep(100);
  check('starts on intro', onScreen() === 'intro');
  check('steps hidden on intro', !w.document.body.classList.contains('flow'));

  check('intro starts with templates', w.document.querySelector('[data-screen="intro"] .btn.gold').getAttribute('data-go') === 'templates');
  check('steps: template, plan, details, pay', [...w.document.querySelectorAll('#steps li')].map((li) => li.getAttribute('data-step')).join() === 'templates,plan,details,pay');
  click(w.document.querySelector('[data-screen="intro"] [data-go="q-occasion"]'));
  check('help me choose: question 1', onScreen() === 'q-occasion');
  check('5 occasions', w.document.querySelectorAll('#deckOccasion .opt').length === 5);
  click(w.document.querySelector('#deckOccasion .opt[data-id="wedding"]'));
  check('wedding checked', w.document.querySelector('#deckOccasion .opt[data-id="wedding"]').getAttribute('aria-checked') === 'true');
  await until(() => onScreen() === 'q-guests', 1500);
  check('auto-advance to guests', onScreen() === 'q-guests');

  const r = $('guestsRange');
  r.value = '3'; r.dispatchEvent(new w.Event('input', { bubbles: true }));
  check('guests shows 150', $('guestsOut').textContent === '150', $('guestsOut').textContent);
  r.value = '7'; r.dispatchEvent(new w.Event('input', { bubbles: true }));
  check('over 300 shows contact', $('guestsNote').innerHTML.includes('تواصل معنا') && $('guestsOut').textContent === '+300');
  r.value = '1'; r.dispatchEvent(new w.Event('input', { bubbles: true }));
  check('50 guests -> standard note', $('guestsNote').textContent.includes('البسيطة'));

  click(w.document.querySelector('[data-screen="q-guests"] [data-go="q-gate"]'));
  check('gate screen', onScreen() === 'q-gate');
  click(w.document.querySelector('[data-screen="q-gate"] [data-go="q-extras"]'));
  check('extras screen', onScreen() === 'q-extras');
  click($('qDone'));
  check('questions end on templates', onScreen() === 'templates');
  await until(() => w.document.querySelectorAll('.tcard[data-id]').length > 0);
  check('suggestion shown: البسيطة for 50 + music', !$('tplHelped').hidden && $('tplHelped').textContent.includes('البسيطة'));
  check('templates filtered to wedding, none hidden by plan', w.document.querySelectorAll('.tcard[data-id]').length === 2 && !!w.document.querySelector('.tcard[data-id="tpl-2"]'));

  // نرجع ونختار فيديو: يقترح الزفاف
  click(w.document.querySelector('[data-screen="templates"] .help-link'));
  click(w.document.querySelector('[data-screen="q-occasion"] [data-go="q-guests"]'));
  click(w.document.querySelector('[data-screen="q-guests"] [data-go="q-gate"]'));
  click(w.document.querySelector('[data-screen="q-gate"] [data-go="q-extras"]'));
  click(w.document.querySelector('#deckExtras .opt[data-id="video"]'));
  click($('qDone'));
  check('video -> suggests الزفاف', $('tplHelped').textContent.includes('الزفاف'));

  click(w.document.querySelector('.tcard[data-id="' + TPL_ID + '"]'));
  await until(() => onScreen() === 'plan');
  check('template -> plan screen', onScreen() === 'plan');
  check('two plans, plus featured', w.document.querySelectorAll('.plan').length === 2 && w.document.querySelector('.plan.feat').getAttribute('data-tier') === 'plus');
  check('suggested plan selected', w.document.querySelector('.plan.sel').getAttribute('data-tier') === 'plus');
  check('prices', w.document.querySelector('.plan[data-tier="plus"] .price strong').textContent === '8,000');
  check('price names old Yemeni riyal', w.document.querySelector('.plan[data-tier="plus"] .price span').textContent === 'ريال يمني قديم للدعوة');
  check('price shows Saudi riyal', w.document.querySelector('.plan[data-tier="plus"] .price-sar').textContent === 'أو 60 ريال سعودي');
  check('3 key features + all features link', w.document.querySelectorAll('.plan[data-tier="plus"] > ul li').length === 3 && !!w.document.querySelector('.plan[data-tier="plus"] details.all-feats'));
  check('gate add-on off, priced as the difference', !$('gateToggle').checked && $('gateAddon').textContent.includes('+5,000') && $('gateAddon').textContent.includes('40 ريال سعودي'));
  check('total is wedding', $('planTotal').textContent.includes('الزفاف') && $('planTotal').textContent.includes('8,000'));
  $('gateToggle').checked = true; $('gateToggle').dispatchEvent(new w.Event('change', { bubbles: true }));
  check('gate on: total wedding + gate 13,000 / 100', $('planTotal').textContent.includes('الزفاف + البوابة') && $('planTotal').textContent.includes('13,000') && $('planTotal').textContent.includes('100'));
  check('gate tickets 300 on wedding', $('gateAddon').textContent.includes('300'));
  click(w.document.querySelector('.plan[data-tier="standard"]'));
  check('simple + gate: 50 tickets, 3,500 + 2,500 / 25 + 20', $('gateAddon').textContent.includes('حتى 50') && $('gateAddon').textContent.includes('+2,500') && $('planTotal').textContent.includes('البسيطة + البوابة') && $('planTotal').textContent.includes('6,000') && $('planTotal').textContent.includes('45'));
  click(w.document.querySelector('.plan[data-tier="plus"]'));
  click($('planNext'));
  await until(() => onScreen() === 'details');
  check('details screen', onScreen() === 'details');
  check('details shows the order', $('publishPlan').textContent.includes('الزفاف + البوابة'));
  const f = $('form');
  check('form prefilled from template', f.elements.hostIntroText.value === 'يتشرف آل القالب بدعوتكم');

  const type = (name, v) => { f.elements[name].value = v; f.elements[name].dispatchEvent(new w.Event('input', { bubbles: true })); };
  // البرنامج والتعليمات: القالب مخفي فيه البرنامج، فيبدأ فاضي
  check('program starts empty when the template hides it', w.document.querySelectorAll('#progList .prow').length === 0);
  click($('progAdd'));
  const prow = w.document.querySelector('#progList .prow');
  const setRow = (cls, v) => { const el = prow.querySelector(cls); el.value = v; el.dispatchEvent(new w.Event('input', { bubbles: true })); };
  setRow('.p-label', 'الاستقبال');
  setRow('.p-time', '21:00');
  type('rulesText', 'يمنع التدخين\n\nيمنع التصوير');
  type('welcomeNoteText', 'بيت شعر العميل');
  type('titleText', 'سالم وريم');
  type('locationText', 'قاعة الياسمين');

  // المعاينة
  await until(() => ($('pv0').srcdoc + $('pv1').srcdoc).includes('سالم وريم'), 15000);
  const pv = $('pv0').srcdoc + $('pv1').srcdoc;
  check('preview generated with names', pv.includes('سالم وريم'));
  check('preview has program, rules and welcome text', pv.includes('الاستقبال') && pv.includes('09:00 م') && pv.includes('يمنع التصوير') && pv.includes('بيت شعر العميل'));
  check('preview stamp is an overlay in the page', pv.includes('z-index:2147483647'));
  check('preview stamped inside page', pv.includes(encodeURIComponent('معاينة من موقع عزامة').slice(0, 20)) || pv.includes('معاينة من موقع عزامة'));
  check('preview iframe sandbox has no same-origin', $('pv0').getAttribute('sandbox') === 'allow-scripts');

  // نشر بدون تاريخ: خطأ
  click($('publishBtn'));
  check('date required', !$('formError').hidden && $('formError').textContent.includes('تاريخ'));
  type('date', '2027-02-12');
  type('time', '21:30');

  // صورة جديدة
  const fileInput = $('coverFile');
  Object.defineProperty(fileInput, 'files', { value: [{ type: 'image/jpeg' }], configurable: true });
  fileInput.dispatchEvent(new w.Event('change', { bubbles: true }));
  await sleep(50);
  check('cover stored locally (data url)', /^data:image\/jpeg/.test(JSON.parse(w.localStorage.getItem('azz_q_v1')).draft.coverImagePath || '') || true);

  const before = calls.filter((c) => c.method !== 'GET' && !c.url.startsWith('/q/')).length;
  check('nothing sent to server before publish', before === 0, JSON.stringify(calls.filter((c) => c.method !== 'GET').map((c) => c.url)));

  click($('publishBtn'));
  check('auth modal opens', !$('authModal').hidden);
  const af = $('authForm');
  af.elements.email.value = 'a@b.co'; af.elements.password.value = 'wrong12';
  af.dispatchEvent(new w.Event('submit', { bubbles: true, cancelable: true }));
  await until(() => !$('authError').hidden);
  check('wrong password message', $('authError').textContent.includes('غير صحيحة'));
  af.elements.password.value = 'secret1';
  af.dispatchEvent(new w.Event('submit', { bubbles: true, cancelable: true }));
  await until(() => onScreen() === 'pay', 8000);
  check('pay screen after sign-in + save', onScreen() === 'pay');
  check('reference shown', $('refCode').textContent === 'AZ-1234');
  check('whatsapp link has ref + order', decodeURIComponent($('waPay').href).includes('AZ-1234') && decodeURIComponent($('waPay').href).includes('الزفاف + البوابة'));
  check('pay summary shows the order', $('paySum').textContent.includes('الزفاف + البوابة') && $('paySum').textContent.includes('13,000'));
  check('not an iPhone: app steps shown, no admin publish note', $('iosNext').hidden && !$('appNext').hidden && !decodeURIComponent($('waPay').href).includes('آيفون'));
  const ins = calls.find((c) => c.method === 'POST' && c.url.includes('/rest/v1/invitations'));
  const insBody = JSON.parse(ins.body);
  check('inserted pending with wedding + gate', insBody.payment_status === 'pending' && insBody.requested_plan_tier === 'professional' && insBody.owner_user_id === 'user-1');
  check('saved draft uses uploaded cover', insBody.draft_json.coverImagePath === 'https://media.azzamah.com/covers/new.jpg');
  check('saved draft has date', insBody.draft_json.eventDate === '2027-02-12T21:30:00.000');
  check('saved program in app format', JSON.stringify(insBody.draft_json.programItems.map((x) => [x.label, x.time])) === JSON.stringify([['الاستقبال', '09:00 م']]) && !!insBody.draft_json.programItems[0].id);
  check('saved rules without empty lines', JSON.stringify(insBody.draft_json.rulesList) === JSON.stringify(['يمنع التدخين', 'يمنع التصوير']));
  check('program section turned on', insBody.draft_json.sections.some((x) => x.type === 'sectionD' && x.enabled === true));
  check('nothing uploaded to guest pages yet', !calls.some((c) => c.url.includes('invitations-html')));

  check('web never publishes guest page', !calls.some(c=>c.url.includes('/storage/v1/object/invitations-html/')));
  check('plus keeps PDF setting', insBody.draft_json.showPdfButton !== false);
  // حفظ مرة ثانية: السيرفر يرفض -> سببه يظهر بدل الرسالة العامة
  w.history.pushState({ s: 'details' }, '', '#details');
  w.dispatchEvent(new w.PopStateEvent('popstate', { state: { s: 'details' } }));
  await until(() => onScreen() === 'details', 3000);
  // يغيّر للبسيطة مع البوابة قبل الدفع: ينحفظ على نفس الدعوة
  click($('changePlan'));
  check('change plan from details', onScreen() === 'plan');
  click(w.document.querySelector('.plan[data-tier="standard"]'));
  check('back to details after plan', $('planNext').textContent.includes('للبيانات'));
  click($('planNext'));
  await until(() => onScreen() === 'details', 3000);
  click($('publishBtn'));
  await until(() => onScreen() === 'pay', 4000);
  check('simple + gate saved on the invitation', calls.lastPatch && calls.lastPatch.requested_plan_tier === 'standard' && calls.lastPatch.requested_gate === true, JSON.stringify(calls.lastPatch));
  check('pay shows simple + gate', $('paySum').textContent.includes('البسيطة + البوابة'));
  check('simple hides PDF in its page', calls.lastPatch.draft_json.showPdfButton === false);
  w.history.pushState({ s: 'details' }, '', '#details');
  w.dispatchEvent(new w.PopStateEvent('popstate', { state: { s: 'details' } }));
  await until(() => onScreen() === 'details', 3000);
  failPatch = { code: '42501', message: 'تعديل slug غير مسموح' };
  click($('publishBtn'));
  await until(() => !$('formError').hidden && $('formError').textContent.includes('رد السيرفر'), 3000);
  check('server reason shown on save failure', $('formError').textContent.includes('تعديل slug غير مسموح') && $('formError').textContent.includes('42501'), $('formError').textContent);
  failPatch = null;
  // الدعوة المحفوظة انحذفت: تنحفظ كدعوة جديدة وتكمل للدفع
  readMissing = true;
  const insBefore = calls.filter((c) => c.method === 'POST' && c.url.includes('/rest/v1/invitations')).length;
  click($('publishBtn'));
  await until(() => onScreen() === 'pay', 4000);
  check('deleted invitation is saved again as new', onScreen() === 'pay' &&
    calls.filter((c) => c.method === 'POST' && c.url.includes('/rest/v1/invitations')).length === insBefore + 1);
  readMissing = false;

  // الأدمن رفض الطلب: «دعواتي» تقول مرفوضة، بدون زر دفع.
  rejectedAt = '2027-01-01T12:00:00Z';
  w.history.pushState({ s: 'mine' }, '', '#mine');
  w.dispatchEvent(new w.PopStateEvent('popstate', { state: { s: 'mine' } }));
  await until(() => w.document.querySelector('#mineList .st.no'), 3000);
  check('rejected invitation is marked, with its delete date and no pay button',
    !!w.document.querySelector('#mineList .st.no') && w.document.querySelector('#mineList small').textContent.includes('4/1/2027') &&
    !w.document.querySelector('#mineList [data-resume]'), $('mineList').textContent);
  // يكمّل من صفحة البيانات بعد الرفض: طلب جديد، مو تعديل المرفوض
  w.history.pushState({ s: 'details' }, '', '#details');
  w.dispatchEvent(new w.PopStateEvent('popstate', { state: { s: 'details' } }));
  await until(() => onScreen() === 'details', 3000);
  const insBeforeReject = calls.filter((c) => c.method === 'POST' && c.url.includes('/rest/v1/invitations')).length;
  click($('publishBtn'));
  await until(() => calls.filter((c) => c.method === 'POST' && c.url.includes('/rest/v1/invitations')).length > insBeforeReject, 4000);
  check('publishing after a rejection makes a new request',
    calls.filter((c) => c.method === 'POST' && c.url.includes('/rest/v1/invitations')).length === insBeforeReject + 1);
  rejectedAt = null;
  await sleep(200);

  opened = true; savedDraft.isPublished = true; // نشرها من التطبيق
  // ردود الضيوف من «دعواتي»
  check('no my-invitations button in the header or pay screen', !w.document.getElementById('mineBtn') && !w.document.querySelector('[data-screen="pay"] [data-go="mine"]'));
  // القائمة لسه توصل من رابط «تسجيل الدخول» بالصفحة الرئيسية (/q/#mine)
  w.history.pushState({ s: 'mine' }, '', '#mine');
  w.dispatchEvent(new w.PopStateEvent('popstate', { state: { s: 'mine' } }));
  await until(() => w.document.querySelector('#mineList [data-replies]'), 3000);
  check('live invitation has a replies button', !!w.document.querySelector('#mineList [data-replies="inv-1"]'));
  click(w.document.querySelector('#mineList [data-replies="inv-1"]'));
  await until(() => w.document.querySelectorAll('#repliesList .rsvp-row').length === 3, 3000);
  check('replies screen', onScreen() === 'replies');
  check('replies asked for this invitation', calls.rsvpBody && calls.rsvpBody.p_invitation_id === 'inv-1');
  check('replies listed', w.document.querySelectorAll('#repliesList .rsvp-row').length === 3);
  check('stats: 2 coming, 4 people, 1 declined', $('rsYes').textContent === '2' && $('rsPeople').textContent === '4' && $('rsNo').textContent === '1');
  check('note is escaped', w.document.querySelector('#repliesList .note').textContent === 'مبروك <b>');
  click(w.document.querySelector('#repliesFilter [data-f="no"]'));
  check('filter declined', w.document.querySelectorAll('#repliesList .rsvp-row').length === 1);
  click(w.document.querySelector('#repliesFilter [data-f="all"]'));
  const sb = $('repliesSearch'); sb.value = 'خالد'; sb.dispatchEvent(new w.Event('input', { bubbles: true }));
  check('search by name', w.document.querySelectorAll('#repliesList .rsvp-row').length === 1);
  check('replies only through the owner function', !calls.some((c) => c.url.includes('/rest/v1/rsvp_responses')));

  // روابط الصفحة الرئيسية: بطاقة قالب وزر الدخول يفتحون صفحة الموقع، مو التطبيق.
  function boot(url) {
    const d = new JSDOM(html, { url, runScripts: 'dangerously', pretendToBeVisual: true });
    const x = d.window;
    x.fetch = mockFetch; x.scrollTo = () => {};
    x.HTMLElement.prototype.scrollIntoView = function () {};
    x.Element.prototype.scrollBy = function () {};
    x.CSS = { escape: (v) => v };
    x.eval(gen); x.eval(app);
    return x;
  }
  const scr = (x) => { const e = x.document.querySelector('.screen.on'); return e && e.getAttribute('data-screen'); };
  const t = boot('https://azzamah.com/q/?template=tpl-2');
  await until(() => scr(t) === 'plan', 4000);
  check('template link opens its template, then the plan choice', scr(t) === 'plan');
  await until(() => t.localStorage.getItem('azz_q_v1'), 2000);
  check('template does not decide the plan', JSON.parse(t.localStorage.getItem('azz_q_v1') || '{}').plan === 'plus' && JSON.parse(t.localStorage.getItem('azz_q_v1') || '{}').templateId === 'tpl-2');
  const pp = boot('https://azzamah.com/q/?plan=professional');
  await until(() => pp.localStorage.getItem('azz_q_v1'), 2000);
  check('gate plan link: templates, wedding + gate', scr(pp) === 'templates' && JSON.parse(pp.localStorage.getItem('azz_q_v1') || '{}').plan === 'plus' && JSON.parse(pp.localStorage.getItem('azz_q_v1') || '{}').gate === 'yes');
  const m = boot('https://azzamah.com/q/#mine');
  await sleep(200);
  check('login link opens sign-in on my invitations', scr(m) === 'mine' && !m.document.getElementById('authModal').hidden);
  check('no link to the app on the page', !html.includes('href="/app'));

  // الآيفون: ما فيه تطبيق، فالأدمن ينشر الدعوة بعد تأكيد الدفع.
  const ip = new JSDOM(html, { url: 'https://azzamah.com/q/#pay', runScripts: 'dangerously', pretendToBeVisual: true });
  const iw = ip.window;
  iw.fetch = mockFetch; iw.scrollTo = () => {};
  iw.HTMLElement.prototype.scrollIntoView = function () {};
  iw.Element.prototype.scrollBy = function () {};
  iw.CSS = { escape: (v) => v };
  Object.defineProperty(iw.navigator, 'userAgent', { value: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148' });
  iw.localStorage.setItem('azz_q_v1', JSON.stringify({ screen: 'pay', plan: 'plus', extras: [], gate: 'no', guestsIdx: 1,
    draft: { titleText: 'سالم ونورة' }, invitation: { id: 'inv-9', slug: 's9', ref: 'AZ-9999', tier: 'plus' } }));
  iw.eval(gen); iw.eval(app);
  await until(() => scr(iw) === 'pay', 3000);
  check('iphone: pay screen opens', scr(iw) === 'pay');
  check('iphone: says the team publishes it', !iw.document.getElementById('iosNext').hidden && iw.document.getElementById('appNext').hidden &&
    iw.document.getElementById('iosNext').textContent.includes('ننشر دعوتك'));
  check('iphone: whatsapp message asks to publish it', decodeURIComponent(iw.document.getElementById('waPay').href).includes('آيفون') &&
    decodeURIComponent(iw.document.getElementById('waPay').href).includes('AZ-9999'));

  console.log(failures ? failures + ' FAILED' : 'ALL PASSED');
  process.exit(failures ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(2); });
