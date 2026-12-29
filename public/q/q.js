// الدعوة السريعة من الموقع: أسئلة ← باقة ← قالب ← بيانات ومعاينة ← دخول
// ونشر ← دفع بالواتساب ← فتح الدعوة.
//
// - كل شي قبل "انشر" يصير بالمتصفح بس (حتى الصورة تبقى بالجهاز)، والمعاينة
//   مختومة "معاينة من موقع عزامة" وما تنرفع لأي مكان.
// - عند النشر: تسجيل دخول (نفس حساب التطبيق) ← رفع الصورة ← حفظ الدعوة
//   بحالة "بانتظار الدفع" بالباقة المطلوبة ← رقم مرجعي.
// - السيرفر يرفض أي صفحة ضيوف قبل ما الأدمن يأكد الدفع (phase11/phase12)،
//   والصفحة هنا تتحقق كل شوي، وأول ما تنفتح تولّد صفحة الضيوف وترفعها.
// - مولّد الصفحة نفسه هو مولّد التطبيق (azzamah-generator.js).
(function () {
  'use strict';

  // ---------------------------------------------------------------- إعدادات
  var SB_URL = 'https://sayhaiiirpecqioxhcke.supabase.co';
  var SB_KEY = 'sb_publishable_buDG7DFhKGuB6n7qGyrn4A_JJO2kLTq';
  var MEDIA_API = 'https://media-api.azzamah.com';
  var WA_NUMBER = '967783092182';
  var STORE_KEY = 'azz_q_v1';
  var SESSION_KEY = 'azz_q_session';

  var GUEST_STEPS = [25, 50, 100, 150, 200, 250, 300, 301];

  var OCCASIONS = [
    { id: 'wedding', label: 'زفاف', sub: 'ليلة العمر، بقوالب فخمة تليق فيها', names: 'محمد وفاطمة',
      icon: '<circle cx="9" cy="14" r="5"/><circle cx="15" cy="14" r="5"/><path d="M10 5l2-2 2 2-2 2z"/>' },
    { id: 'engagement', label: 'خطوبة وملكة', sub: 'بداية الحكاية بلمسة ناعمة', names: 'عبدالله وريم',
      icon: '<path d="M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z"/>' },
    { id: 'newborn', label: 'مولود', sub: 'بشارة وفرحة للعائلة', names: 'سالم',
      icon: '<path d="M12 3l2.3 4.7 5.2.8-3.8 3.6.9 5.1L12 14.8 7.4 17.2l.9-5.1-3.8-3.6 5.2-.8z"/>' },
    { id: 'graduation', label: 'تخرج', sub: 'احتفل بإنجازك مع أحبابك', names: 'حفل تخرج نورة',
      icon: '<path d="M2 9l10-5 10 5-10 5z"/><path d="M6 11v5c0 1.7 2.7 3 6 3s6-1.3 6-3v-5"/><path d="M22 9v6"/>' },
    { id: 'general', label: 'مناسبة عامة', sub: 'عزيمة، افتتاح، أو أي مناسبة', names: 'عزيمة آل فلان',
      icon: '<rect x="4" y="5" width="16" height="15" rx="2"/><path d="M4 10h16M9 3v4M15 3v4"/>' }
  ];

  var GATE = [
    { id: 'no', label: 'لا، بس تأكيد حضور', sub: 'الضيف يفتح الدعوة ويأكد حضوره، وتشوف الردود عندك.',
      icon: '<path d="M4 12.5l4.5 4.5L20 6"/>' },
    { id: 'yes', label: 'نعم، تذاكر وحارس', sub: 'تذكرة باركود لكل ضيف، والحارس يمسحها عند الباب حتى بدون نت.',
      icon: '<rect x="3" y="6" width="18" height="12" rx="2"/><path d="M7 10v4M10 10v4M13 10v4M16 10v4"/>' }
  ];

  var EXTRAS = [
    { id: 'music', label: 'موسيقى', sub: 'صوت هادي يشتغل مع فتح الدعوة.', needs: 'standard',
      icon: '<path d="M9 18V5l11-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="17" cy="16" r="3"/>' },
    { id: 'countdown', label: 'عدّ تنازلي', sub: 'كم باقي على الموعد بالأيام والساعات.', needs: 'standard',
      icon: '<circle cx="12" cy="13" r="8"/><path d="M12 9v4l3 2M9 2h6"/>' },
    { id: 'gifts', label: 'التهاني والهدايا', sub: 'دفتر تهاني وحسابات الهدايا.', needs: 'standard',
      icon: '<rect x="3" y="8" width="18" height="13" rx="2"/><path d="M12 8v13M3 12h18M12 8c-2-4-6-4-6-1s6 1 6 1zm0 0c2-4 6-4 6-1s-6 1-6 1z"/>' },
    { id: 'video', label: 'فيديو الدعوة', sub: 'فيديو افتتاحي قبل ما تنفتح الدعوة.', needs: 'plus',
      icon: '<rect x="3" y="6" width="13" height="12" rx="2"/><path d="M16 10l5-3v10l-5-3z"/>' },
    { id: 'slideshow', label: 'عرض صور', sub: 'صور تتقلب بحركة ناعمة.', needs: 'plus',
      icon: '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M21 16l-5-5-8 8"/>' },
    { id: 'pdf', label: 'PDF وخلفيات', sub: 'نسخة PDF وخلفيات للأقسام.', needs: 'plus',
      icon: '<path d="M6 2h9l5 5v15H6z"/><path d="M14 2v6h6"/>' }
  ];

  var TIER_RANK = { free: 0, standard: 1, plus: 2, professional: 3 };
  var PLANS = [
    // price/priceSar = السعر الرسمي. offer = عرض السعر (يتحدّث من plan_limits).
    { tier: 'standard', name: 'البسيطة', price: 5000, priceSar: 40, offer: { active: true, price: 3500, priceSar: 25 }, gate: { price: 2500, priceSar: 20 }, tagline: 'دعوة أنيقة لمناسبة صغيرة', features: [
      ['حتى 50 رد تأكيد حضور'], ['كل القوالب، بشكل البسيطة'], ['موسيقى وعدّ تنازلي ورابط الخريطة'],
      ['دفتر التهاني والهدايا ورابط الردود لك'], ['قائمة ضيوف حتى 50 وتصديرها'],
      ['فيديو الدعوة وعرض الصور', false], ['تذاكر الباركود والحارس', false]] },
    { tier: 'plus', name: 'الزفاف', price: 8000, priceSar: 60, gate: { price: 5000, priceSar: 40 }, featured: true, tagline: 'كل شي لزفاف كامل', features: [
      ['حتى 300 رد تأكيد حضور'], ['كل القوالب'], ['فيديو الدعوة وعرض الصور'], ['PDF وخلفيات الأقسام'],
      ['برنامج ومعرض وقواعد بدون حدود'], ['قائمة ضيوف حتى 300 وتصديرها'], ['تذاكر الباركود والحارس', false]] },
    { tier: 'professional', name: 'الزفاف + البوابة', price: 13000, priceSar: 100, tagline: 'الزفاف ومعه ضبط الباب', features: [
      ['كل مزايا الزفاف'], ['تذكرة باركود لكل ضيف (حتى 300)'], ['الحارس من أي عدد جوالات على الباب'],
      ['يشتغل حتى بدون نت'], ['تشوف من دخل وكم باقي']] }
  ];

  // نفس قيم plan_limits في security-fix (phase13، والتأثير المتساقط phase30). للمعاينة بس:
  // النشر الفعلي يقرأ حدود الباقة من السيرفر.
  var LIMITS = {
    standard: { tier: 'standard', max_guests: 50, max_rsvp: 50, max_qr_tickets: 0, max_program_items: 4,
      max_rules_lines: 5, max_gallery_images: 4, allow_slideshow: false, allow_watermark_removal: false,
      allow_pdf: false, allow_gifts: true, allow_music: true, allow_particles: false, allow_live_countdown: true,
      allow_guard_gate: false, allow_video: false },
    plus: { tier: 'plus', max_guests: 300, max_rsvp: 300, max_qr_tickets: 0, max_program_items: null,
      max_rules_lines: null, max_gallery_images: 4, allow_slideshow: true, allow_watermark_removal: false,
      allow_pdf: true, allow_gifts: true, allow_music: true, allow_particles: true, allow_live_countdown: true,
      allow_guard_gate: false, allow_video: true },
    professional: { tier: 'professional', max_guests: 300, max_rsvp: 300, max_qr_tickets: 300, max_program_items: null,
      max_rules_lines: null, max_gallery_images: 4, allow_slideshow: true, allow_watermark_removal: false,
      allow_pdf: true, allow_gifts: true, allow_music: true, allow_particles: true, allow_live_countdown: true,
      allow_guard_gate: true, allow_video: true }
  };

  // الرحلة: القالب (أو «ساعدني أختار» بالأسئلة) ← الباقة + إضافة البوابة ← البيانات ← الدفع.
  // القالب ما له باقة: أي قالب يشتغل مع البسيطة والزفاف.
  var SCREENS_ORDER = ['intro', 'templates', 'q-occasion', 'q-guests', 'q-gate', 'q-extras', 'plan', 'details', 'pay', 'mine', 'replies'];
  var STEP_ORDER = ['templates', 'plan', 'details', 'pay'];
  var BASES = ['standard', 'plus'];
  var KEY_FEATURES = {
    standard: ['حتى 50 ضيف ورد حضور', 'موسيقى وعدّ تنازلي ورابط الخريطة', 'دفتر التهاني والهدايا'],
    plus: ['حتى 300 ضيف ورد حضور', 'فيديو الدعوة وعرض الصور', 'أشكال الأقسام وملف PDF']
  };
  var GATE_TICKETS = { standard: 50, plus: 300 };

  // ---------------------------------------------------------------- أدوات
  var $ = function (id) { return document.getElementById(id); };
  var qsa = function (sel, root) { return Array.prototype.slice.call((root || document).querySelectorAll(sel)); };

  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function fmt(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ','); }
  // أي سعر يطلع بالعملتين: "3,000 ريال يمني قديم · 25 ريال سعودي"
  var YER = 'ريال يمني قديم', SAR = 'ريال سعودي';
  var OFFER_LABEL = 'عرض الإطلاق';
  function hasOffer(p) { return !!(p.offer && p.offer.active && p.offer.price > 0 && p.offer.priceSar > 0 && p.offer.price < p.price); }
  function curPrice(p) { return hasOffer(p) ? p.offer.price : p.price; }
  function curSar(p) { return hasOffer(p) ? p.offer.priceSar : p.priceSar; }
  // السعر الحالي (العرض لو شغّال) بالعملتين
  function dualPrice(p) { return fmt(curPrice(p)) + ' ' + YER + ' · ' + fmt(curSar(p)) + ' ' + SAR; }
  function officialPrice(p) { return fmt(p.price) + ' ' + YER + ' · ' + fmt(p.priceSar) + ' ' + SAR; }
  // الأسعار وعرض الإطلاق من plan_limits (الأدمن يعدّلها من التطبيق).
  function loadPrices() {
    return rest('plan_limits?select=*').then(function (rows) {
      if (!Array.isArray(rows)) return;
      rows.forEach(function (r) {
        var p = PLANS.filter(function (x) { return x.tier === r.tier; })[0];
        if (!p || typeof r.price_sar !== 'number') return;
        p.price = r.price_sar;
        if (typeof r.price_saudi === 'number') p.priceSar = r.price_saudi;
        if ('offer_active' in r) p.offer = { active: !!r.offer_active, price: r.offer_price_yer, priceSar: r.offer_price_saudi };
        // سعر إضافة البوابة على هذي الباقة (phase26)
        if (p.gate && typeof r.gate_addon_yer === 'number' && typeof r.gate_addon_saudi === 'number') p.gate = { price: r.gate_addon_yer, priceSar: r.gate_addon_saudi };
        if (LIMITS[r.tier] && 'max_gallery_images' in r) LIMITS[r.tier].max_gallery_images = r.max_gallery_images;
      });
      if (state.screen === 'plan') renderPlans();
      if (state.screen === 'pay') enterPay();
      if (state.screen === 'details' && $('publishPlan') && state.draft) fillForm();
    }).catch(function () {});
  }
  function plan(tier) { return PLANS.filter(function (p) { return p.tier === tier; })[0] || PLANS[1]; }

  // ---- الطلب = باقة (البسيطة/الزفاف) + إضافة البوابة ----
  // الزفاف مع البوابة ينحفظ 'professional'، والبسيطة مع البوابة 'standard'
  // + requested_gate (phase25)، والأدمن يعطيها 50 تذكرة.
  function baseOf(tier) { return tier === 'plus' || tier === 'professional' ? 'plus' : 'standard'; }
  function wantsGate() { return state.gate === 'yes'; }
  function orderTier() { return state.plan === 'plus' && wantsGate() ? 'professional' : (state.plan || 'plus'); }
  function orderName(base, gate) { return (base === 'plus' ? 'الزفاف' : 'البسيطة') + (gate ? ' + البوابة' : ''); }
  // سعر إضافة البوابة يختلف حسب الباقة (البسيطة 2,500 / 20، الزفاف 5,000 / 40)
  function addonYer(base) { var g = plan(baseOf(base)).gate; return g ? g.price : 0; }
  function addonSar(base) { var g = plan(baseOf(base)).gate; return g ? g.priceSar : 0; }
  function addonText(base) { return '+' + fmt(addonYer(base)) + ' ' + YER + ' · ' + fmt(addonSar(base)) + ' ' + SAR; }
  function orderYer(base, gate) { return curPrice(plan(base)) + (gate ? addonYer(base) : 0); }
  function orderSar(base, gate) { return curSar(plan(base)) + (gate ? addonSar(base) : 0); }
  function orderPrice(base, gate) { return fmt(orderYer(base, gate)) + ' ' + YER + ' · ' + fmt(orderSar(base, gate)) + ' ' + SAR; }
  // من باقة مخزّنة (دعوة قديمة أو رابط ?plan=professional).
  function setOrderFromTier(tier, gate) {
    state.plan = baseOf(tier);
    state.gate = tier === 'professional' || gate ? 'yes' : 'no';
  }
  function rank(tier) { return TIER_RANK[tier] || 0; }
  function svg(paths, cls) { return '<svg viewBox="0 0 24 24" class="' + (cls || '') + '" aria-hidden="true">' + paths + '</svg>'; }
  var TICK = '<span class="tick"><svg viewBox="0 0 24 24"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg></span>';

  var toastTimer;
  function toast(msg) {
    var t = $('toast');
    t.textContent = msg;
    t.classList.add('on');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () { t.classList.remove('on'); }, 3200);
  }

  function waLink(text) { return 'https://wa.me/' + WA_NUMBER + '?text=' + encodeURIComponent(text); }

  // ---------------------------------------------------------------- الحالة
  var state = load() || freshState();
  function freshState() {
    return {
      screen: 'intro', occasion: null, guestsIdx: 1, gate: 'no', extras: ['music', 'countdown'],
      plan: null, planTouched: false, templateId: null, templateName: null, templateTier: 'standard',
      draft: null, coverData: null, coverDirty: false, date: '', time: '',
      invitation: null, pendingPublish: false, fresh: false, authReturn: null
    };
  }
  function load() {
    try { var s = JSON.parse(localStorage.getItem(STORE_KEY)); return s && typeof s === 'object' ? s : null; } catch (e) { return null; }
  }
  var saveTimer;
  function save() {
    clearTimeout(saveTimer);
    saveTimer = setTimeout(function () {
      try { localStorage.setItem(STORE_KEY, JSON.stringify(state)); } catch (e) {
        // الصورة كبيرة على التخزين المحلي: نحفظ الباقي بدونها.
        try { var s = Object.assign({}, state, { coverData: null }); localStorage.setItem(STORE_KEY, JSON.stringify(s)); } catch (e2) {}
      }
    }, 250);
  }

  // ---------------------------------------------------------------- الدخول
  var session = null;
  try { session = JSON.parse(localStorage.getItem(SESSION_KEY)); } catch (e) { session = null; }
  function setSession(s) {
    session = s;
    try { if (s) localStorage.setItem(SESSION_KEY, JSON.stringify(s)); else localStorage.removeItem(SESSION_KEY); } catch (e) {}
    renderAccount();
  }
  function sessionFrom(data) {
    return {
      access_token: data.access_token,
      refresh_token: data.refresh_token,
      expires_at: data.expires_at || Math.floor(Date.now() / 1000) + (data.expires_in || 3600),
      user: data.user ? { id: data.user.id, email: data.user.email } : null
    };
  }

  function authFetch(path, body) {
    return fetch(SB_URL + '/auth/v1/' + path, {
      method: 'POST',
      headers: { apikey: SB_KEY, 'Content-Type': 'application/json' },
      body: JSON.stringify(body)
    }).then(function (r) {
      return r.json().catch(function () { return {}; }).then(function (j) {
        if (!r.ok) { var e = new Error(j.msg || j.error_description || j.message || ('http ' + r.status)); e.code = j.error_code || j.code || j.error; throw e; }
        return j;
      });
    });
  }

  function token() {
    if (!session || !session.access_token) return Promise.resolve(null);
    if (session.expires_at - 60 > Date.now() / 1000) return Promise.resolve(session.access_token);
    return authFetch('token?grant_type=refresh_token', { refresh_token: session.refresh_token }).then(function (d) {
      setSession(sessionFrom(d));
      return session.access_token;
    }, function () { setSession(null); return null; });
  }

  function fetchUser(accessToken) {
    return fetch(SB_URL + '/auth/v1/user', { headers: { apikey: SB_KEY, Authorization: 'Bearer ' + accessToken } })
      .then(function (r) { if (!r.ok) throw new Error('user ' + r.status); return r.json(); });
  }

  // رجوع من جوجل: الجلسة توصل بعد علامة # بالرابط.
  function readOAuthReturn() {
    // رابط بريد منتهي أو مستخدم قبل (تأكيد الحساب): Supabase يرجّع خطأ بعد #.
    if (location.hash && location.hash.indexOf('error_code=') >= 0) {
      history.replaceState(null, '', location.pathname + location.search);
      setTimeout(function () { toast('الرابط انتهت صلاحيته أو انستخدم قبل. سجّل دخولك، ولو ما قدرت اطلب رابط جديد.'); }, 400);
      return Promise.resolve(false);
    }
    if (!location.hash || location.hash.indexOf('access_token=') < 0) return Promise.resolve(false);
    var p = new URLSearchParams(location.hash.slice(1));
    var data = { access_token: p.get('access_token'), refresh_token: p.get('refresh_token'),
      expires_at: +p.get('expires_at') || 0, expires_in: +p.get('expires_in') || 3600 };
    history.replaceState(null, '', location.pathname + location.search);
    return fetchUser(data.access_token).then(function (u) {
      data.user = u;
      setSession(sessionFrom(data));
      return true;
    }, function () { return false; });
  }

  function authMessage(e) {
    var m = String((e && e.message) || '').toLowerCase();
    var c = String((e && e.code) || '').toLowerCase();
    if (c === 'invalid_credentials' || m.indexOf('invalid login') >= 0) return 'البريد أو كلمة المرور غير صحيحة';
    if (c === 'email_not_confirmed' || m.indexOf('not confirmed') >= 0) return 'أكّد بريدك من الرسالة اللي وصلتك، ثم سجّل دخولك';
    if (c === 'user_already_exists' || m.indexOf('already registered') >= 0) return 'هذا البريد مسجّل من قبل، سجّل دخولك';
    if (c === 'weak_password' || m.indexOf('password') >= 0) return 'كلمة المرور قصيرة، خلها 6 أحرف أو أكثر';
    if (c === 'over_email_send_rate_limit' || m.indexOf('rate') >= 0 || m.indexOf('only request this after') >= 0) return 'محاولات كثيرة، انتظر شوي وحاول مرة ثانية';
    return 'تعذّر تسجيل الدخول، تأكد من الاتصال وحاول مرة ثانية';
  }

  var authMode = 'in';
  var afterAuth = null;
  function openAuth(then, lead) {
    afterAuth = then || null;
    $('authLead').textContent = lead || 'بنفس حسابك في تطبيق عزّامة.';
    $('authError').hidden = true;
    $('authOk').hidden = true;
    $('authModal').hidden = false;
    setTimeout(function () { $('authForm').elements.email.focus(); }, 50);
  }
  function closeAuth() { $('authModal').hidden = true; afterAuth = null; }
  function setAuthMode(m) {
    authMode = m;
    $('authTitle').textContent = m === 'in' ? 'سجّل دخولك' : 'حساب جديد';
    $('authSubmit').textContent = m === 'in' ? 'دخول' : 'إنشاء الحساب';
    $('authSwitch').textContent = m === 'in' ? 'ما عندك حساب؟ أنشئ حساب جديد' : 'عندك حساب؟ سجّل دخولك';
    $('authForm').elements.password.autocomplete = m === 'in' ? 'current-password' : 'new-password';
    $('authForgot').hidden = m !== 'in';
  }
  function authDone() {
    var then = afterAuth;
    $('authModal').hidden = true;
    afterAuth = null;
    toast('أهلاً فيك');
    if (then) then();
    else if ((current === 'mine' || current === 'replies') && enterHooks[current]) enterHooks[current]();
  }

  function renderAccount() {
    var inn = !!(session && session.access_token);
    $('loginBtn').hidden = inn;
    $('logoutBtn').hidden = !inn;
    $('mineBtn').hidden = !inn;
    if (templates && current === 'templates') renderTemplates();
  }

  // ---------------------------------------------------------------- الشبكة
  function rest(path, opts) {
    opts = opts || {};
    return token().then(function (t) {
      var h = { apikey: SB_KEY, Authorization: 'Bearer ' + (t || SB_KEY) };
      if (opts.body !== undefined) h['Content-Type'] = 'application/json';
      if (opts.prefer) h.Prefer = opts.prefer;
      return fetch(SB_URL + '/rest/v1/' + path, {
        method: opts.method || 'GET', headers: h,
        body: opts.body === undefined ? undefined : JSON.stringify(opts.body)
      });
    }).then(function (r) {
      return r.text().then(function (txt) {
        var j = null;
        try { j = txt ? JSON.parse(txt) : null; } catch (e) { j = null; }
        if (!r.ok) { var e = new Error((j && (j.message || j.hint)) || ('http ' + r.status)); e.status = r.status; e.body = j; throw e; }
        return j;
      });
    });
  }

  // ---------------------------------------------------------------- الشاشات
  var current = null;
  function show(name, opts) {
    opts = opts || {};
    if (SCREENS_ORDER.indexOf(name) < 0) name = 'intro';
    var prev = current;
    qsa('.screen').forEach(function (s) {
      var on = s.getAttribute('data-screen') === name;
      s.classList.toggle('on', on);
      if (on) s.classList.toggle('back', !!prev && SCREENS_ORDER.indexOf(name) < SCREENS_ORDER.indexOf(prev));
    });
    current = name;
    state.screen = name;
    save();

    var sec = document.querySelector('[data-screen="' + name + '"]');
    var step = sec && sec.getAttribute('data-step');
    document.body.classList.toggle('flow', !!step);
    var si = STEP_ORDER.indexOf(step);
    qsa('#steps li').forEach(function (li, i) {
      li.classList.toggle('on', i === si);
      li.classList.toggle('past', si >= 0 && i < si);
    });

    if (!opts.noHistory) {
      try { history.pushState({ s: name }, '', '#' + name); } catch (e) {}
    }
    window.scrollTo({ top: 0, behavior: prev ? 'smooth' : 'auto' });
    if (enterHooks[name]) enterHooks[name]();
  }

  var enterHooks = {
    'q-occasion': function () { syncDeck('deckOccasion'); },
    'q-gate': function () { syncDeck('deckGate'); },
    'q-extras': function () { syncDeck('deckExtras'); },
    'plan': renderPlans,
    'templates': loadTemplates,
    'details': enterDetails,
    'pay': enterPay,
    'mine': loadMine,
    'replies': loadReplies
  };

  window.addEventListener('popstate', function (e) {
    var n = (e.state && e.state.s) || (location.hash || '').slice(1) || 'intro';
    if (n === 'details' && !state.draft) n = 'templates';
    show(n, { noHistory: true });
  });

  document.addEventListener('click', function (e) {
    var go = e.target.closest('[data-go]');
    if (go && !go.disabled) {
      // «ابدأ دعوتك» و«ساعدني أختار» = دعوة جديدة، مو تعديل المحفوظة.
      if (go.hasAttribute('data-fresh')) { state.fresh = true; save(); }
      show(go.getAttribute('data-go'));
      return;
    }
    var ar = e.target.closest('.arrow');
    if (ar) {
      var deck = $(ar.getAttribute('data-deck'));
      var card = deck.querySelector('.opt');
      var w = card ? card.getBoundingClientRect().width + 20 : 280;
      // الصفحة من اليمين لليسار: "التالي" يمشي لليسار.
      deck.scrollBy({ left: ar.getAttribute('data-dir') === 'next' ? -w : w, behavior: 'smooth' });
    }
  });

  // ---------------------------------------------------------------- البطاقات القابلة للسحب
  function optCard(o, role, on) {
    return '<button type="button" class="opt" role="' + role + '" aria-checked="' + on + '" data-id="' + o.id + '">' +
      TICK + '<span class="art">' + svg(o.icon) + '</span>' +
      '<b>' + esc(o.label) + '</b><small>' + esc(o.sub) + '</small>' +
      (o.needs === 'plus' ? '<span class="tag">باقة الزفاف</span>' : '') + '</button>';
  }

  function buildDecks() {
    $('deckOccasion').innerHTML = OCCASIONS.map(function (o) { return optCard(o, 'radio', state.occasion === o.id); }).join('');
    $('deckGate').innerHTML = GATE.map(function (o) { return optCard(o, 'radio', state.gate === o.id); }).join('');
    $('deckExtras').innerHTML = EXTRAS.map(function (o) { return optCard(o, 'checkbox', state.extras.indexOf(o.id) >= 0); }).join('');
    $('occNext').disabled = !state.occasion;

    $('deckOccasion').addEventListener('click', function (e) {
      var b = e.target.closest('.opt'); if (!b) return;
      state.occasion = b.getAttribute('data-id');
      setChecked('deckOccasion', state.occasion);
      $('occNext').disabled = false;
      save();
      setTimeout(function () { if (current === 'q-occasion') show('q-guests'); }, 380);
    });
    $('deckGate').addEventListener('click', function (e) {
      var b = e.target.closest('.opt'); if (!b) return;
      state.gate = b.getAttribute('data-id');
      setChecked('deckGate', state.gate);
      state.planTouched = false;
      save();
    });
    $('deckExtras').addEventListener('click', function (e) {
      var b = e.target.closest('.opt'); if (!b) return;
      var id = b.getAttribute('data-id');
      var i = state.extras.indexOf(id);
      if (i >= 0) state.extras.splice(i, 1); else state.extras.push(id);
      b.setAttribute('aria-checked', i < 0);
      state.planTouched = false;
      save();
    });
    ['deckOccasion', 'deckExtras', 'deckGate'].forEach(function (id) {
      var d = $(id);
      d.addEventListener('scroll', function () { requestAnimationFrame(function () { depth(d); }); }, { passive: true });
    });
    window.addEventListener('resize', function () { ['deckOccasion', 'deckExtras', 'deckGate'].forEach(function (id) { depth($(id)); }); });
  }

  function setChecked(deckId, id) {
    qsa('.opt', $(deckId)).forEach(function (b) { b.setAttribute('aria-checked', b.getAttribute('data-id') === id); });
  }

  // البطاقات البعيدة عن الوسط تصغر وتبهت شوي: إحساس "شرائح" بالجوال.
  function depth(deck) {
    if (!deck || deck.scrollWidth <= deck.clientWidth + 4) {
      qsa('.opt', deck).forEach(function (c) { c.style.removeProperty('--s'); c.style.removeProperty('--o'); });
      return;
    }
    var box = deck.getBoundingClientRect();
    var mid = box.left + box.width / 2;
    qsa('.opt', deck).forEach(function (c) {
      var r = c.getBoundingClientRect();
      var d = Math.min(1, Math.abs(r.left + r.width / 2 - mid) / box.width);
      c.style.setProperty('--s', (1 - d * 0.1).toFixed(3));
      c.style.setProperty('--o', (1 - d * 0.35).toFixed(3));
    });
  }
  function syncDeck(id) {
    var d = $(id);
    var sel = d.querySelector('[aria-checked="true"]');
    if (sel && d.scrollWidth > d.clientWidth + 4) sel.scrollIntoView({ block: 'nearest', inline: 'center' });
    requestAnimationFrame(function () { depth(d); });
  }

  // ---------------------------------------------------------------- عدد الضيوف
  function guestsCount() { return GUEST_STEPS[state.guestsIdx] || 50; }
  function renderGuests(bump) {
    var r = $('guestsRange');
    r.value = state.guestsIdx;
    r.style.setProperty('--p', (state.guestsIdx / (GUEST_STEPS.length - 1) * 100) + '%');
    var n = guestsCount();
    var out = $('guestsOut');
    out.textContent = n > 300 ? '+300' : String(n);
    if (bump) { out.classList.remove('bump'); void out.offsetWidth; out.classList.add('bump'); }
    var note = $('guestsNote');
    if (n > 300) {
      note.innerHTML = 'حفلك كبير. <a target="_blank" rel="noopener" href="' + esc(waLink('السلام عليكم، حفلي أكثر من 300 ضيف وأبي دعوة من عزّامة')) + '">تواصل معنا</a> ونجهّز لك عرض خاص.';
    } else if (n <= 50) {
      note.textContent = 'تكفيك باقة البسيطة';
    } else {
      note.textContent = 'تحتاج باقة الزفاف أو البوابة';
    }
  }

  // ---------------------------------------------------------------- الباقة
  // «ساعدني أختار»: الأسئلة تقترح الباقة والبوابة.
  function suggestedBase() {
    var needPlus = guestsCount() > 50 || state.extras.some(function (x) {
      return EXTRAS.some(function (e) { return e.id === x && e.needs === 'plus'; });
    });
    return needPlus ? 'plus' : 'standard';
  }
  function whySuggested() {
    var b = suggestedBase(), why;
    if (b === 'plus') why = guestsCount() > 50 ? 'لأن ضيوفك أكثر من 50' : 'لأنها تشمل الإضافات اللي اخترتها';
    else why = 'لأنها تكفي إجاباتك';
    return 'اقترحنا لك ' + orderName(b, wantsGate()) + ' ' + why + (wantsGate() ? '، ومعها البوابة لأنك تبي تذاكر وحارس' : '');
  }
  // نهاية الأسئلة: نحط الاقتراح ونرجع للقوالب.
  function applySuggestion() {
    state.plan = suggestedBase();
    state.planTouched = false;
    state.helped = true;
    if (state.occasion) tplFilter = state.occasion;
    save();
  }

  function renderPlans() {
    if (!state.plan || BASES.indexOf(state.plan) < 0) setOrderFromTier(state.plan || 'plus', wantsGate());
    $('planWhy').textContent = state.helped && !state.planTouched ? whySuggested()
      : (state.templateName ? 'قالب «' + state.templateName + '» يشتغل مع الباقتين' : 'كل القوالب تشتغل مع الباقتين');
    $('bigLink').href = waLink('السلام عليكم، حفلي أكثر من 300 ضيف وأبي دعوة من عزّامة');
    $('plans').innerHTML = BASES.map(function (t) {
      var p = plan(t);
      var sel = t === state.plan;
      return '<article class="plan' + (p.featured ? ' feat' : '') + (sel ? ' sel' : '') + '" data-tier="' + t + '">' +
        (p.featured ? '<span class="badge">الأكثر طلباً</span>' : '') +
        '<span class="p-eyebrow">' + esc(p.tagline) + '</span>' +
        '<h3>' + esc(p.name) + '</h3>' +
        '<div class="price"><strong>' + fmt(curPrice(p)) + '</strong><span>' + YER + ' للدعوة</span></div>' +
        '<div class="price-sar">أو ' + fmt(curSar(p)) + ' ' + SAR + '</div>' +
        (hasOffer(p) ? '<div class="price-offer"><span class="offer-tag">' + OFFER_LABEL + '</span><s>بدل ' + officialPrice(p) + '</s></div>' : '') +
        '<ul>' + KEY_FEATURES[t].map(function (f) { return '<li><i></i>' + esc(f) + '</li>'; }).join('') + '</ul>' +
        '<details class="all-feats"><summary>شوف كل المزايا</summary><ul>' + p.features.map(function (f) {
          return '<li' + (f[1] === false ? ' class="off"' : '') + '><i></i>' + esc(f[0]) + '</li>';
        }).join('') + '</ul></details>' +
        '<button type="button" class="btn ' + (sel ? 'gold' : 'ghost') + ' pick" data-tier="' + t + '" aria-pressed="' + sel + '">' +
        (sel ? 'مختارة' : 'اختر ' + esc(p.name)) + '</button></article>';
    }).join('');
    $('plansDots').innerHTML = BASES.map(function (t) { return '<span' + (t === state.plan ? ' class="on"' : '') + '></span>'; }).join('');
    var g = wantsGate();
    $('gateAddon').className = 'gate-addon' + (g ? ' on' : '');
    $('gateAddon').innerHTML =
      '<label class="ga-row"><span class="ga-ic" aria-hidden="true">' + svg('<rect x="3" y="6" width="18" height="12" rx="2"/><path d="M7 10v4M10 10v4M13 10v4M16 10v4"/>') + '</span>' +
      '<span class="ga-txt"><b>أضف بوابة الحارس والتذاكر</b><em>' + addonText(state.plan) + '</em></span>' +
      '<input type="checkbox" id="gateToggle" role="switch"' + (g ? ' checked' : '') + ' aria-label="أضف بوابة الحارس والتذاكر"><span class="ga-sw" aria-hidden="true"></span></label>' +
      '<ul><li>تذكرة باركود لكل ضيف (حتى ' + GATE_TICKETS[state.plan] + ')</li><li>الحارس يمسحها على الباب من أي جوال</li><li>يشتغل حتى بدون نت، وتشوف من دخل</li></ul>';
    $('gateToggle').onchange = function () { pickGate(this.checked); };
    $('planTotal').innerHTML = '<span>' + esc(orderName(state.plan, g)) + '</span><strong>' + orderPrice(state.plan, g) + '</strong>';
    $('planNext').textContent = state.draft && !state.needTemplate ? 'كمّل للبيانات' : 'اختر القالب';
    save();
    var sel = document.querySelector('.plan.sel');
    var wrap = $('plans');
    if (sel && wrap.scrollWidth > wrap.clientWidth + 4) sel.scrollIntoView({ block: 'nearest', inline: 'center' });
  }

  // القالب ما يتقيّد بالباقة: الباقة تحدد شكل الدعوة بس (اللي فوقها يختفي
  // من المعاينة ويبقى محفوظ بالتصميم).
  function dropTemplateAbovePlan() { return false; }
  function pickPlan(tier) {
    state.plan = baseOf(tier);
    if (tier === 'professional') state.gate = 'yes';
    state.planTouched = true;
    renderPlans();
    renderPublishPlan();
    if (current === 'details') refreshPreview();
  }
  function pickGate(on) {
    state.gate = on ? 'yes' : 'no';
    state.planTouched = true;
    setChecked('deckGate', state.gate);
    renderPlans();
    renderPublishPlan();
  }
  function planAllows() { return true; }

  // ---------------------------------------------------------------- القوالب
  var templates = null;
  var tplFilter = null;
  var tplQuery = '';
  // يوحّد الحروف للبحث: بدون تشكيل، والألف والتاء المربوطة والياء بشكل وحد.
  function normAr(x) {
    return String(x || '').toLowerCase().replace(/[\u064B-\u0652\u0640]/g, '')
      .replace(/[أإآٱ]/g, 'ا').replace(/ة/g, 'ه').replace(/ى/g, 'ي').replace(/\s+/g, ' ').trim();
  }
  var wantTemplate = null;

  // ---------------------------------------------------------------- المفضلة
  // قلب على القالب يحفظه في حساب العميل (security-fix/phase33_template_favorites.sql).
  var favs = {};
  var favsReady = false;
  var favsOwner = null;
  var favsLoad = null;
  function ownerId() { return session && session.user ? session.user.id : null; }
  function loadFavorites() {
    var id = ownerId();
    if (id === favsOwner) return favsLoad || Promise.resolve();
    favsOwner = id; favs = {}; favsReady = false; favsLoad = null;
    if (!id) return Promise.resolve();
    favsLoad = rest('template_favorites?select=template_id&user_id=eq.' + encodeURIComponent(id)).then(function (rows) {
      if (favsOwner !== id) return;
      (rows || []).forEach(function (r) { favs[r.template_id] = true; });
      favsReady = true;
      if (templates) renderTemplates();
    }).catch(function () { /* الجدول مو موجود أو ما فيه اتصال: القلوب تبقى مخفية */ });
    return favsLoad;
  }
  function toggleFavorite(tplId) {
    if (!ownerId()) {
      openAuth(function () { loadFavorites().then(function () { if (favsReady && !favs[tplId]) toggleFavorite(tplId); }); },
        'سجّل دخولك عشان تحفظ القالب في المفضلة.');
      return;
    }
    var id = ownerId();
    var add = !favs[tplId];
    function apply(on) { if (on) favs[tplId] = true; else delete favs[tplId]; renderTemplates(); }
    apply(add);
    var req = add
      ? rest('template_favorites?on_conflict=user_id,template_id', { method: 'POST', body: { user_id: id, template_id: tplId }, prefer: 'resolution=ignore-duplicates,return=minimal' })
      : rest('template_favorites?user_id=eq.' + encodeURIComponent(id) + '&template_id=eq.' + encodeURIComponent(tplId), { method: 'DELETE' });
    req.catch(function () { apply(!add); toast('تعذّر حفظ المفضلة، حاول مرة ثانية'); });
  }

  function loadTemplates() {
    if (tplFilter === null) tplFilter = state.occasion || 'all';
    loadFavorites();
    if (templates) { renderTemplates(); return; }
    $('tplGrid').innerHTML = new Array(8).join('<div class="tcard skeleton"><div class="shot"></div></div>');
    rest('templates?select=id,name,category,thumbnail_image_path,required_plan&is_system_template=eq.true&order=created_at.desc')
      .then(function (rows) {
        templates = Array.isArray(rows) ? rows : [];
        var w = wantTemplate; wantTemplate = null;
        var hit = w && templates.filter(function (t) { return t.id === w; })[0];
        if (hit) {
          tplFilter = 'all';
          if (!state.occasion && hit.category) state.occasion = hit.category;

        }
        renderTemplates();
        if (hit) chooseTemplate(hit.id);
      })
      .catch(function () {
        $('tplGrid').innerHTML = '<div class="empty">تعذّر تحميل القوالب. تأكد من الاتصال <button type="button" class="link-btn" id="tplRetry">وحاول مرة ثانية</button></div>';
        $('tplRetry').onclick = loadTemplates;
      });
  }
  function catLabel(c) {
    var o = OCCASIONS.filter(function (x) { return x.id === c; })[0];
    return o ? o.label : 'مناسبة عامة';
  }
  function renderTemplates() {
    var cats = ['all'].concat(OCCASIONS.map(function (o) { return o.id; }).filter(function (c) {
      return templates.some(function (t) { return (t.category || 'general') === c; });
    }));
    if (ownerId() !== favsOwner) loadFavorites();
    // الزائر يشوف القلب (ويُطلب منه الدخول)، والمسجّل يشوفه لما تنقرأ مفضلته.
    var hearts = !ownerId() || favsReady;
    if (hearts) cats.splice(1, 0, 'fav');
    if (cats.indexOf(tplFilter) < 0) tplFilter = 'all';
    $('tplFilter').innerHTML = cats.map(function (c) {
      var label = c === 'all' ? 'كل القوالب' : c === 'fav' ? '♥ المفضلة' : esc(catLabel(c));
      return '<button type="button" role="tab" data-cat="' + c + '" aria-selected="' + (c === tplFilter) + '">' + label + '</button>';
    }).join('');
    var q = normAr(tplQuery);
    var inCat = templates.filter(function (t) {
      var inTab = tplFilter === 'all' || (tplFilter === 'fav' ? !!favs[t.id] : (t.category || 'general') === tplFilter);
      return inTab && (!q || normAr(t.name).indexOf(q) >= 0);
    });
    var list = inCat;
    var more = '';
    $('tplHelped').hidden = !state.helped;
    if (state.helped) $('tplHelped').innerHTML = esc(whySuggested()) + '. اختر القالب اللي يعجبك، وتقدر تغيّر الباقة بعده.';
    if (!list.length) {
      $('tplGrid').innerHTML = more || (q
        ? '<div class="empty">مافي قوالب تطابق بحثك. <button type="button" class="link-btn" id="tplClear">امسح البحث</button></div>'
        : tplFilter === 'fav'
          ? '<div class="empty">' + (ownerId() ? 'مفضلتك فاضية. اضغط القلب على أي قالب يعجبك.' : 'سجّل دخولك عشان تحفظ القوالب في المفضلة.') + '</div>'
          : '<div class="empty">مافي قوالب بهذا التصنيف حالياً.</div>');
      return;
    }
    $('tplGrid').innerHTML = list.map(function (t) {
      var img = t.thumbnail_image_path ? '<img loading="lazy" alt="" src="' + esc(t.thumbnail_image_path) + '">' : '';
      var on = !!favs[t.id];
      var heart = hearts ? '<button type="button" class="fav" data-fav="' + esc(t.id) + '" aria-pressed="' + on + '" aria-label="' +
        (on ? 'إزالة من المفضلة' : 'أضف للمفضلة') + '">' + (on ? '♥' : '♡') + '</button>' : '';
      return '<div class="tbox"><button type="button" class="tcard" data-id="' + esc(t.id) + '">' +
        '<span class="shot">' + img + '<span class="use">استخدم القالب</span></span>' +
        '<b>' + esc(t.name || 'قالب') + '</b><small>' + esc(catLabel(t.category)) + '</small></button>' + heart + '</div>';
    }).join('') + more;
  }
  function normTier(t) { return rank(t) >= 1 ? t : 'standard'; }

  function chooseTemplate(id) {
    var t = (templates || []).filter(function (x) { return x.id === id; })[0];
    if (!t) return;
    var card = document.querySelector('.tcard[data-id="' + CSS.escape(id) + '"] .use');
    if (card) card.textContent = 'لحظة...';
    rest('templates?select=draft_json&id=eq.' + encodeURIComponent(id)).then(function (rows) {
      var d = rows && rows[0] && rows[0].draft_json;
      if (!d) throw new Error('empty');
      startDraft(t, d);
    }).catch(function () {
      if (card) card.textContent = 'استخدم القالب';
      toast('تعذّر فتح القالب، حاول مرة ثانية');
    });
  }

  function startDraft(t, d) {
    var keep = state.draft;
    d = JSON.parse(JSON.stringify(d));
    d.slug = null;
    d.isPublished = false;
    d.baseTemplateId = t.id;
    // دعوة جديدة = تبدأ بغطاء الفتح (الضيف يضغط الشكل فتنفتح الدعوة بالصوت).
    d.openingGate = true;
    d.filterCamera = true;
    if (['heart', 'circle', 'square', 'arch', 'oval', 'seal', 'star'].indexOf(d.gateShape) < 0) d.gateShape = 'heart';
    // لو العميل كتب بياناته من قبل، تنتقل للقالب الجديد.
    var carry = !!(keep && (state.templateId || state.needTemplate));
    var ed = (carry && state.edited) || {};
    state.edited = { program: !!ed.program, rules: !!ed.rules };
    if (carry) {
      FIELDS.concat(['eventDate']).forEach(function (k) { if (keep[k]) d[k] = keep[k]; });
      // البرنامج والتعليمات: تنتقل بس لو العميل عدّلها (وإلا ياخذ اللي بالقالب الجديد).
      if (ed.program) d.programItems = keep.programItems || [];
      if (ed.rules) d.rulesList = keep.rulesList || [];
    }
    // قالب مخفي فيه البرنامج: نفضّي فقراته التجريبية (ما تطلع للضيف أصلاً)،
    // عشان ما ترجع تطلع لو العميل أضاف فقرة.
    if (!sectionDOn(d)) {
      if (!ed.program) d.programItems = [];
      if (!ed.rules) d.rulesList = [];
    }
    if ((d.programItems || []).length || (d.rulesList || []).length) enableSectionD(d);
    if (state.coverData) d.coverImagePath = state.coverData;
    state.templateId = t.id;
    state.templateName = t.name;
    state.needTemplate = false;
    state.draft = d;
    fillForm();
    save();
    // بعد القالب: الباقة وإضافة البوابة، وبعدها البيانات.
    show('plan');
  }

  // ---------------------------------------------------------------- البيانات
  var FIELDS = ['titleText', 'welcomeNoteText', 'hostIntroText', 'hostFamilyLine1', 'hostFamilyLine2', 'attendanceNoteText',
    'locationText', 'locationMapUrl', 'closingNamesText', 'whatsappNumber'];

  // ---------------------------------------------------------------- البرنامج والتعليمات
  // نفس حقول التطبيق: programItems = [{id, time, label}] و rulesList = [نص]،
  // والوقت بنفس صيغة محرر التطبيق «09:30 م». حد الباقة (البسيطة 4 فقرات
  // و5 تعليمات) يطبّقه المولّد بصفحة الضيف، وهنا نعرضه للعميل بس.
  var PROGRAM_SUGGESTIONS = ['الاستقبال', 'كلمة الترحيب', 'الشبكة', 'الزفة', 'العشاء', 'قطع الكيك', 'فقرة شعرية', 'صلاة العشاء', 'الوداع'];
  var PROGRAM_UI_MAX = 15;

  function planLimit(key) {
    var v = (LIMITS[state.plan] || LIMITS.plus)[key];
    return typeof v === 'number' ? v : null;
  }

  // القسم D (البرنامج والتعليمات) مقفول افتراضياً بالدعوات الجديدة، فنفعّله
  // أول ما يصير فيه برنامج أو تعليمات (نفس _ensureSectionEnabled بالتطبيق).
  var DEFAULT_SECTIONS = ['sectionA', 'sectionB', 'sectionC', 'sectionD', 'sectionE', 'sectionF', 'rsvp'];
  function sectionDOn(d) {
    if (!Array.isArray(d.sections) || !d.sections.length) return false;
    var s = d.sections.filter(function (x) { return x && x.type === 'sectionD'; })[0];
    return !!(s && s.enabled);
  }
  function enableSectionD(d) {
    if (!Array.isArray(d.sections) || !d.sections.length) {
      d.sections = DEFAULT_SECTIONS.map(function (t, i) { return { type: t, enabled: t !== 'sectionE', order: i }; });
      return;
    }
    var s = d.sections.filter(function (x) { return x && x.type === 'sectionD'; })[0];
    if (s) s.enabled = true;
    else d.sections.push({ type: 'sectionD', enabled: true, order: d.sections.length });
  }

  function toLatinDigits(s) {
    return String(s || '').replace(/[٠-٩]/g, function (c) { return String(c.charCodeAt(0) - 0x0660); })
      .replace(/[۰-۹]/g, function (c) { return String(c.charCodeAt(0) - 0x06F0); });
  }
  // «09:30 م» -> «21:30» لحقل الوقت. نص حر (مثل «بعد العشاء») يرجّع ''.
  function timeToInput(t) {
    var m = toLatinDigits(t).trim().match(/^(\d{1,2}):(\d{2})\s*(ص|م|AM|PM|am|pm)?$/);
    if (!m) return '';
    var h = +m[1], min = +m[2];
    if (h > 23 || min > 59) return '';
    var pm = m[3] === 'م' || /pm/i.test(m[3] || ''), am = m[3] === 'ص' || /am/i.test(m[3] || '');
    if (pm && h < 12) h += 12;
    if (am && h === 12) h = 0;
    return (h < 10 ? '0' : '') + h + ':' + m[2];
  }
  // «21:30» -> «09:30 م» (نفس DateFormat('hh:mm a', 'ar') بالتطبيق).
  function inputToTime(v) {
    var m = String(v || '').match(/^(\d{2}):(\d{2})/);
    if (!m) return '';
    var h = +m[1], ap = h < 12 ? 'ص' : 'م';
    h = h % 12 || 12;
    return (h < 10 ? '0' : '') + h + ':' + m[2] + ' ' + ap;
  }

  function newProgramId() { return 'prog_q' + Date.now().toString(36) + Math.random().toString(36).slice(2, 6); }

  function renderProgram() {
    var d = state.draft || {};
    var items = Array.isArray(d.programItems) ? d.programItems : [];
    var max = planLimit('max_program_items');
    $('progList').innerHTML = items.map(function (it, i) {
      var tv = timeToInput(it.time);
      var free = !tv && String(it.time || '').trim();
      return '<div class="prow' + (max != null && i >= max ? ' over' : '') + '" data-id="' + esc(it.id) + '">' +
        '<input class="p-label" list="progSug" maxlength="80" placeholder="الفقرة، مثل الاستقبال" aria-label="الفقرة" value="' + esc(it.label) + '">' +
        '<input class="p-time" type="time" aria-label="وقت الفقرة" value="' + esc(tv) + '"' + (free ? ' title="' + esc(it.time) + '"' : '') + '>' +
        '<button type="button" class="p-del" aria-label="احذف الفقرة">×</button></div>';
    }).join('');
    if (!$('progSug').children.length) {
      $('progSug').innerHTML = PROGRAM_SUGGESTIONS.map(function (x) { return '<option value="' + esc(x) + '">'; }).join('');
    }
    var cap = max != null ? max : PROGRAM_UI_MAX;
    $('progAdd').disabled = items.length >= cap;
    $('progLimit').textContent = max == null ? '' :
      (items.length > max ? 'باقتك تعرض أول ' + max + ' فقرات بس' : 'باقتك تعرض حتى ' + max + ' فقرات');
    renderRulesLimit();
  }

  function renderRulesLimit() {
    var d = state.draft || {};
    var max = planLimit('max_rules_lines');
    var n = (d.rulesList || []).filter(function (r) { return String(r).trim(); }).length;
    $('rulesLimit').textContent = max == null ? '' :
      (n > max ? 'باقتك تعرض أول ' + max + ' تعليمات بس' : 'باقتك تعرض حتى ' + max + ' تعليمات');
  }

  function markEdited(k) {
    state.edited = state.edited || {};
    state.edited[k] = true;
  }

  function onProgramInput(row, el) {
    var d = state.draft;
    var it = (d.programItems || []).filter(function (x) { return x.id === row.getAttribute('data-id'); })[0];
    if (!it) return;
    if (el.classList.contains('p-label')) it.label = el.value;
    else if (el.classList.contains('p-time')) { it.time = inputToTime(el.value); el.removeAttribute('title'); }
    markEdited('program');
    enableSectionD(d);
  }

  function onProgramClick(e) {
    if (!state.draft) return;
    var d = state.draft;
    if (!Array.isArray(d.programItems)) d.programItems = [];
    if (e.target.closest('#progAdd')) {
      d.programItems.push({ id: newProgramId(), time: '', label: '' });
    } else {
      var del = e.target.closest('.p-del');
      if (!del) return;
      var id = del.closest('.prow').getAttribute('data-id');
      d.programItems = d.programItems.filter(function (x) { return x.id !== id; });
    }
    markEdited('program');
    enableSectionD(d);
    renderProgram();
    if (e.target.closest('#progAdd')) {
      var last = qsa('.prow .p-label', $('progList')).pop();
      if (last) last.focus();
    }
    save();
    refreshPreview();
  }

  // الصفوف الفاضية تنحذف قبل الحفظ (المولّد يتجاهلها أصلاً).
  function cleanProgramAndRules(d) {
    if (Array.isArray(d.programItems)) {
      d.programItems = d.programItems.filter(function (x) { return String(x.label || '').trim() || String(x.time || '').trim(); });
    }
    if (Array.isArray(d.rulesList)) {
      d.rulesList = d.rulesList.map(function (r) { return String(r).trim(); }).filter(Boolean);
    }
  }

  function fillForm() {
    var f = $('form'), d = state.draft || {};
    FIELDS.forEach(function (k) { if (f.elements[k]) f.elements[k].value = d[k] || ''; });
    f.elements.rulesText.value = (Array.isArray(d.rulesList) ? d.rulesList : []).join('\n');
    renderProgram();
    var occ = OCCASIONS.filter(function (o) { return o.id === (d.category || state.occasion); })[0];
    if (occ) f.elements.titleText.placeholder = occ.names;
    if (d.eventDate) {
      var m = String(d.eventDate).match(/^(\d{4}-\d{2}-\d{2})T(\d{2}:\d{2})/);
      if (m) { f.elements.date.value = m[1]; f.elements.time.value = m[2]; }
    } else { f.elements.date.value = state.date || ''; f.elements.time.value = state.time || ''; }
    f.elements.date.min = todayIso();
    renderCover();
    renderPublishPlan();
  }

  function onFormInput(e) {
    var el = e.target;
    if (!state.draft || !el.name) return;
    if (el.name === 'date' || el.name === 'time') {
      var f = $('form');
      state.date = f.elements.date.value; state.time = f.elements.time.value;
      state.draft.eventDate = f.elements.date.value ? f.elements.date.value + 'T' + (f.elements.time.value || '20:00') + ':00.000' : null;
    } else if (FIELDS.indexOf(el.name) >= 0) {
      state.draft[el.name] = el.value;
    } else if (el.name === 'rulesText') {
      state.draft.rulesList = el.value.split('\n');
      markEdited('rules');
      if (el.value.trim()) enableSectionD(state.draft);
      renderRulesLimit();
    } else if (el.closest && el.closest('.prow')) {
      onProgramInput(el.closest('.prow'), el);
    } else {
      return;
    }
    $('formError').hidden = true;
    save();
    refreshPreview();
  }

  function renderCover() {
    var src = (state.draft && state.draft.coverImagePath) || '';
    var th = $('coverThumb');
    th.style.backgroundImage = src ? 'url("' + src.replace(/"/g, '%22') + '")' : '';
    th.classList.toggle('has', !!src);
    $('coverRemove').hidden = !src;
  }

  function removeCover() {
    state.coverData = null;
    state.coverDirty = false;
    if (state.draft) state.draft.coverImagePath = null;
    renderCover();
    save();
    refreshPreview();
  }

  // نصغّر الصورة بالمتصفح (أقصى ضلع 1600) قبل أي شي، فتبقى خفيفة بالمعاينة
  // وبالرفع (حد مخزن الأغلفة 3 ميجا).
  function shrinkImage(file) {
    return new Promise(function (resolve, reject) {
      var url = URL.createObjectURL(file);
      var img = new Image();
      img.onload = function () {
        var max = 1600, w = img.naturalWidth, h = img.naturalHeight;
        var k = Math.min(1, max / Math.max(w, h));
        var c = document.createElement('canvas');
        c.width = Math.round(w * k); c.height = Math.round(h * k);
        c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
        URL.revokeObjectURL(url);
        resolve(c.toDataURL('image/jpeg', 0.86));
      };
      img.onerror = function () { URL.revokeObjectURL(url); reject(new Error('image')); };
      img.src = url;
    });
  }

  function onCover(e) {
    var file = e.target.files && e.target.files[0];
    e.target.value = '';
    if (!file) return;
    if (!/^image\//.test(file.type)) { toast('اختر صورة (JPG أو PNG)'); return; }
    shrinkImage(file).then(function (data) {
      state.coverData = data;
      state.coverDirty = true;
      if (state.draft) state.draft.coverImagePath = data;
      renderCover();
      save();
      refreshPreview();
    }, function () { toast('تعذّر قراءة الصورة، جرّب صورة ثانية'); });
  }

  function renderPublishPlan() {
    if (!$('publishPlan')) return;
    var b = state.plan || 'plus', g = wantsGate();
    $('publishPlan').innerHTML = '<div><b>' + esc(orderName(b, g)) + '</b> <button type="button" id="changePlan">تغيير</button></div><span>' + orderPrice(b, g) + '</span>';
    $('changePlan').onclick = function () { show('plan'); };
    var btn = $('publishBtn');
    var editing = state.invitation && !(state.fresh && state.invitation.ready);
    btn.textContent = !editing ? 'احفظ الدعوة وكمّل للدفع'
      : state.invitation.ready ? 'احفظ التعديلات' : 'احفظ التعديلات وكمّل للدفع';
  }

  function enterDetails() {
    if (!state.draft || state.needTemplate) { show('templates', { noHistory: true }); return; }
    fillForm();
    refreshPreview(true);
  }

  // ---------------------------------------------------------------- المعاينة
  var STAMP_HTML = '<div aria-hidden="true" style="position:fixed;inset:0;z-index:2147483647;pointer-events:none;' +
    'background-image:url(&quot;data:image/svg+xml;utf8,' + encodeURIComponent(
      '<svg xmlns="http://www.w3.org/2000/svg" width="260" height="200"><text x="130" y="110" text-anchor="middle" ' +
      'font-family="Tahoma,Arial,sans-serif" font-size="17" font-weight="700" fill="rgba(142,42,107,0.16)" ' +
      'transform="rotate(-28 130 100)">معاينة من موقع عزامة</text></svg>').replace(/'/g, '%27') +
    '&quot;);background-repeat:repeat"></div>';

  var pvTimer, pvSeq = 0, pvScroll = 0, pvFront = 0, pvFirst = true;
  function generatorReady() {
    return new Promise(function (resolve, reject) {
      var tries = 0;
      (function wait() {
        var g = window.azzamahGenerator;
        if (g && g.ready) return resolve(g);
        if (++tries > 200) return reject(new Error('generator'));
        setTimeout(wait, 50);
      })();
    });
  }

  // عرض جوال حقيقي للمعاينة، والإطار يصغّرها على قده.
  var PV_PHONE_W = 390;
  function fitPreview() {
    var box = $('previewBox');
    if (!box || !box.clientWidth) return;
    var k = Math.min(1, box.clientWidth / PV_PHONE_W);
    box.style.setProperty('--pvk', String(k));
    box.style.setProperty('--pvw', k < 1 ? PV_PHONE_W + 'px' : '100%');
  }
  window.addEventListener('resize', fitPreview);

  function refreshPreview(now) {
    fitPreview();
    clearTimeout(pvTimer);
    pvTimer = setTimeout(renderPreview, now ? 0 : 450);
  }

  function previewDraft() {
    var d = withCustomerText(JSON.parse(JSON.stringify(state.draft)));
    d.slug = null;
    d.isPublished = false;
    return d;
  }

  // بعض القوالب فيها نصوص تجريبية ما لها حقل بالموقع: أسماء متحركة فوق
  // الفيديو (مثل «مريم & يوسف») وأسطر غلاف الصورة (العائلة والموعد والقاعة).
  // نبنيها من بيانات العميل، عشان ما تطلع أسماء ومواعيد القالب في دعوته.
  var AR_DAYS = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];
  var AR_MONTHS = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
  function whenLine(iso) {
    var m = String(iso || '').match(/^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})/);
    if (!m) return '';
    var dt = new Date(+m[1], +m[2] - 1, +m[3]);
    var h = +m[4], ampm = h < 12 ? 'ص' : 'م';
    h = h % 12 || 12;
    return AR_DAYS[dt.getDay()] + ' ' + (+m[3]) + ' ' + AR_MONTHS[+m[2] - 1] + ' ' + m[1] + ' · الساعة ' + h + ':' + m[5] + ' ' + ampm;
  }
  function withCustomerText(d) {
    var names = String(d.titleText || '').trim();
    if (Array.isArray(d.overlayElements)) {
      d.overlayElements.forEach(function (e) {
        // نص الأسماء بالقالب فيه «&» (الأدعية والعبارات الثانية تبقى مثل ما هي).
        if (e && e.type === 'text' && (e.namesSlot || /&/.test(e.text || ''))) {
          e.namesSlot = true;
          e.text = names;
        }
      });
    }
    if (d.photoCover && Array.isArray(d.photoCoverLines)) {
      var from = {
        heart: String(d.hostIntroText || '').trim(),
        ring: String(d.hostIntroText || '').trim(),
        time: whenLine(d.eventDate),
        place: String(d.locationText || '').trim()
      };
      d.photoCoverLines = d.photoCoverLines.map(function (l) {
        var icon = l && l.icon;
        return { icon: icon, text: from[icon] || '' };
      });
    }
    return d;
  }

  function renderPreview() {
    if (!state.draft) return;
    var seq = ++pvSeq;
    if (pvFirst) $('pvLoading').classList.remove('off');
    generatorReady().then(function (g) {
      g.setFontBase('/q/fonts/');
      return g.generate(JSON.stringify(previewDraft()), JSON.stringify(LIMITS[state.plan] || LIMITS.plus),
        { preview: true, scrollY: pvScroll, instant: !pvFirst });
    }).then(function (html) {
      if (seq !== pvSeq) return;
      // الختم داخل الصفحة نفسها كمان، عشان أي نسخة منها تبقى مختومة.
      html = html.replace(/<\/body>/i, STAMP_HTML + '</body>');
      fitPreview();
      var back = $('pv' + (1 - pvFront));
      back.onload = null;
      back.srcdoc = html;
    }).catch(function () {
      $('pvLoading').innerHTML = 'تعذّر تجهيز المعاينة. حدّث الصفحة وحاول مرة ثانية.';
    });
  }

  window.addEventListener('message', function (e) {
    var m = e.data && e.data.azPreview;
    if (typeof m !== 'string') return;
    var from = e.source;
    var front = $('pv' + pvFront), back = $('pv' + (1 - pvFront));
    if (m.indexOf('scroll:') === 0) {
      if (front.contentWindow === from) pvScroll = +m.slice(7) || 0;
    } else if (m === 'ready' && back.contentWindow === from) {
      back.classList.remove('off');
      front.classList.add('off');
      pvFront = 1 - pvFront;
      pvFirst = false;
      $('pvLoading').classList.add('off');
    }
  });

  // ---------------------------------------------------------------- النشر
  function validate() {
    var d = state.draft || {};
    // العنوان الرئيسي (الأسماء) اختياري: الدعوة تنشر بدونه.
    if (!d.coverImagePath) return 'أضف صورة الغلاف';
    if (!d.eventDate) return 'اختر تاريخ المناسبة';
    // تاريخ فات (غالباً تاريخ القالب التجريبي): ما ينحفظ.
    if (String(d.eventDate).slice(0, 10) < todayIso()) return 'تاريخ المناسبة فات، اختر التاريخ الصحيح';
    if (!String(d.locationText || '').trim()) return 'اكتب اسم المكان';
    return null;
  }

  function todayIso() {
    var n = new Date();
    return n.getFullYear() + '-' + ('0' + (n.getMonth() + 1)).slice(-2) + '-' + ('0' + n.getDate()).slice(-2);
  }

  function showFormError(msg) {
    var el = $('formError');
    el.textContent = msg;
    el.hidden = false;
    el.scrollIntoView({ block: 'center', behavior: 'smooth' });
  }

  var publishing = false;
  function publish() {
    if (publishing) return;
    if (dropTemplateAbovePlan() || state.needTemplate) { save(); show('templates'); return; }
    var err = validate();
    if (err) { showFormError(err); return; }
    if (!session || !session.access_token) {
      state.pendingPublish = true;
      save();
      openAuth(publish, 'سجّل دخولك عشان نحفظ دعوتك باسمك. بنفس حسابك في تطبيق عزّامة.');
      return;
    }
    state.pendingPublish = false;
    publishing = true;
    var btn = $('publishBtn');
    btn.disabled = true;
    btn.textContent = 'نحفظ دعوتك...';
    // زر PDF يتبع الباقة (البسيطة ما فيها PDF)، ونفس الشي يسويه السيرفر.
    if (state.draft && !(LIMITS[state.plan] || {}).allow_pdf) state.draft.showPdfButton = false;
    if (state.draft) cleanProgramAndRules(state.draft);
    uploadCoverIfNeeded().then(function () {
      if (!state.invitation) return insertInvitation();
      return updateInvitation().catch(function (e) {
        // الدعوة المحفوظة بهالجهاز انحذفت (أو ما صارت تخص هالحساب): نحفظها كدعوة جديدة.
        if (e && e.status === 404) { state.invitation = null; return insertInvitation(); }
        throw e;
      });
    }).then(function () {
      state.fresh = false;
      save();
      show('pay');
    }).catch(function (e) {
      if (e && e.status === 401) { setSession(null); openAuth(publish, 'انتهت جلستك، سجّل دخولك مرة ثانية.'); return; }
      if (window.console) console.error('publish failed', e, e && e.body);
      showFormError(saveErrorText(e));
    }).then(function () {
      publishing = false;
      btn.disabled = false;
      renderPublishPlan();
    });
  }

  // سبب فشل الحفظ كما رجع من السيرفر، عشان نعرف المشكلة بدل رسالة عامة.
  function saveErrorText(e) {
    if (e && e.userMessage) return e.userMessage;
    var b = e && e.body;
    var reason = b && (b.message || b.hint || b.details || b.error_description || b.error);
    if (reason) {
      var code = b.code ? ' (' + b.code + ')' : (e.status ? ' (' + e.status + ')' : '');
      return 'تعذّر حفظ الدعوة. رد السيرفر: ' + String(reason).slice(0, 220) + code;
    }
    if (e && e.status === 413) return 'تعذّر حفظ الدعوة: حجم الدعوة كبير. جرّب صور أقل أو أصغر.';
    if (e && e.status) return 'تعذّر حفظ الدعوة (خطأ ' + e.status + '). حاول مرة ثانية.';
    var msg = e && e.message ? String(e.message) : '';
    if (!msg || /fetch|network|load failed|internet/i.test(msg)) return 'تعذّر حفظ الدعوة. تأكد من الاتصال وحاول مرة ثانية.';
    return 'تعذّر حفظ الدعوة (' + msg.slice(0, 120) + '). حاول مرة ثانية.';
  }

  function dataUrlToBlob(data) {
    var parts = data.split(','), bin = atob(parts[1]), arr = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);
    return new Blob([arr], { type: 'image/jpeg' });
  }

  function uploadCoverIfNeeded() {
    var d = state.draft;
    if (!d || !/^data:image\//.test(d.coverImagePath || '')) return Promise.resolve();
    return token().then(function (t) {
      if (!t) { var e = new Error('auth'); e.status = 401; throw e; }
      return fetch(MEDIA_API + '/upload/covers?ext=jpg', {
        method: 'POST', headers: { Authorization: 'Bearer ' + t, 'Content-Type': 'image/jpeg' },
        body: dataUrlToBlob(d.coverImagePath)
      });
    }).then(function (r) {
      if (r.status === 401) { var e = new Error('auth'); e.status = 401; throw e; }
      if (!r.ok) { var e2 = new Error('upload ' + r.status); e2.userMessage = 'تعذّر رفع صورة الغلاف. جرّب صورة أصغر أو حاول مرة ثانية.'; throw e2; }
      return r.json();
    }).then(function (j) {
      if (!j || !j.url) throw new Error('upload');
      d.coverImagePath = j.url;
      state.coverData = null;
      state.coverDirty = false;
      save();
    });
  }

  function randomSlug() {
    var chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789', out = '';
    var buf = new Uint32Array(10);
    crypto.getRandomValues(buf);
    for (var i = 0; i < 10; i++) out += chars[buf[i] % chars.length];
    return out;
  }
  function uniqueSlug(tries) {
    var s = randomSlug();
    return rest('rpc/is_slug_taken', { method: 'POST', body: { p_slug: s } }).then(function (taken) {
      if (!taken) return s;
      if ((tries || 0) > 5) throw new Error('slug');
      return uniqueSlug((tries || 0) + 1);
    });
  }

  function insertInvitation() {
    return uniqueSlug().then(function (slug) {
      var d = state.draft;
      d.slug = slug;
      d.isPublished = false;
      withCustomerText(d);
      var body = { slug: slug, owner_user_id: session.user && session.user.id, draft_json: d,
        payment_status: 'pending', requested_plan_tier: orderTier() };
      // البسيطة مع البوابة: عمود requested_gate (phase25). لو الملف ما انشغّل
      // نحفظ بدونه، والأدمن يعرف من رسالة الواتساب.
      if (state.plan === 'standard' && wantsGate()) body.requested_gate = true;
      var post = function (b) {
        return rest('invitations?select=id,slug,reference_code,plan_tier,payment_status,requested_plan_tier', {
          method: 'POST', prefer: 'return=representation', body: b
        });
      };
      return post(body).catch(function (e) {
        if (body.requested_gate && missingGateColumn(e)) { delete body.requested_gate; return post(body); }
        throw e;
      });
    }).then(function (rows) {
      var row = rows && rows[0];
      if (!row) throw new Error('insert');
      // حساب الشريك: السيرفر يفعّلها على طول، فما عليها دفع.
      state.invitation = { id: row.id, slug: row.slug, ref: row.reference_code, tier: row.requested_plan_tier || orderTier(), gate: wantsGate(), ready: !awaiting(row) };
    });
  }

  function updateInvitation() {
    var inv = state.invitation;
    state.draft.slug = inv.slug;
    withCustomerText(state.draft);
    return readInvitation(inv.id).then(function (row) {
      // طلبها السابق مرفوض: اللي يكمّل الحين طلب جديد (نفس مسار الدعوة المحذوفة).
      if (rejected(row)) { var gone = new Error('rejected'); gone.status = 404; throw gone; }
      // بدأ دعوة جديدة والمحفوظة مدفوعة: ما نكتب فوقها، ننشئ وحدة ثانية.
      if (state.fresh && !awaiting(row)) { var other = new Error('fresh'); other.status = 404; throw other; }
      inv.ready = !awaiting(row);
      inv.live = isLive(row);
      var body = { draft_json: state.draft };
      // الباقة المطلوبة تتغيّر بس قبل تأكيد الدفع.
      if (awaiting(row)) {
        body.requested_plan_tier = orderTier();
        body.requested_gate = state.plan === 'standard' && wantsGate();
        inv.tier = orderTier();
        inv.gate = wantsGate();
      }
      if (!awaiting(row)) state.draft.isPublished = row.draft_json && row.draft_json.isPublished === true;
      return rest('invitations?id=eq.' + encodeURIComponent(inv.id), { method: 'PATCH', body: body, prefer: 'return=minimal' })
        .catch(function (e) {
          // لو السيرفر رفض البوابة (قبل phase25) أو الباقة، نحفظ اللي نقدر عليه.
          if (body.requested_plan_tier && missingGateColumn(e)) {
            return rest('invitations?id=eq.' + encodeURIComponent(inv.id), { method: 'PATCH',
              body: { draft_json: state.draft, requested_plan_tier: body.requested_plan_tier }, prefer: 'return=minimal' });
          }
          if (body.requested_plan_tier) {
            return rest('invitations?id=eq.' + encodeURIComponent(inv.id), { method: 'PATCH', body: { draft_json: state.draft }, prefer: 'return=minimal' });
          }
          throw e;
        });
    });
  }

  function readInvitation(id) {
    // كل الأعمدة: rejected_at (phase32) ممكن ما يكون موجود بقاعدة البيانات.
    return rest('invitations?select=*&id=eq.' + encodeURIComponent(id))
      .then(function (rows) { if (!rows || !rows[0]) { var e = new Error('missing'); e.status = 404; throw e; } return rows[0]; });
  }
  function awaiting(row) { return row.payment_status === 'pending' && (row.plan_tier || 'free') === 'free'; }
  function isLive(row) { return !awaiting(row) && !!(row.draft_json && row.draft_json.isPublished === true); }
  // الأدمن رفض طلبها وهي ما اندفعت: تصميمها ينحذف بعد 3 أيام (phase32).
  var REJECTED_KEEP_DAYS = 3;
  function rejected(row) { return awaiting(row) && !!row.rejected_at; }
  function rejectedText(row) {
    var d = new Date(row.rejected_at);
    if (isNaN(d)) return 'طلبك انرفض، والتصميم ينحذف بعد ' + REJECTED_KEEP_DAYS + ' أيام';
    d.setDate(d.getDate() + REJECTED_KEEP_DAYS);
    return 'طلبك انرفض. التصميم باقي لين ' + d.getDate() + '/' + (d.getMonth() + 1) + '/' + d.getFullYear() + ' وبعدها ينحذف';
  }
  function missingGateColumn(e) { return /requested_gate/.test(JSON.stringify((e && e.body) || '') + String(e && e.message)); }

  // ---------------------------------------------------------------- الدفع ثم التطبيق
  // رحلة الويب تخلص هنا: رقم مرجعي + واتساب للإيصال + الانتقال للتطبيق.
  // الموقع ما ينشر الدعوة ولا يعطي رابط للضيوف؛ بعد ما نأكد الدفع ينشرها
  // صاحبها من التطبيق.
  var APP_PACKAGE = 'com.azzamah.app';
  var DOWNLOAD_URL = 'https://azzamah.com/download/';
  function isAndroid() { return /Android/i.test(navigator.userAgent || ''); }
  // الآيفون ما له تطبيق للحين: الأدمن ينشر الدعوة لصاحبها بعد تأكيد الدفع.
  function isIOS() {
    var ua = navigator.userAgent || '';
    return /iPhone|iPad|iPod/i.test(ua) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  }
  // أندرويد: يفتح التطبيق لو منزّل، ولو مو منزّل يروح لصفحة التحميل.
  function appIntentUrl() {
    return 'intent://open#Intent;scheme=azzamah;package=' + APP_PACKAGE +
      ';S.browser_fallback_url=' + encodeURIComponent(DOWNLOAD_URL) + ';end';
  }

  function waPublishLink(ref, title) {
    return waLink('السلام عليكم، جوالي آيفون وأبيكم تنشرون دعوتي.\nالرقم المرجعي: ' + (ref || '') + (title ? '\nالدعوة: ' + title : ''));
  }

  function enterPay() {
    var inv = state.invitation;
    if (!inv) { show(state.draft ? 'details' : 'intro', { noHistory: true }); return; }
    if (session) {
      readInvitation(inv.id).then(function (row) {
        if (!state.invitation || state.invitation.id !== inv.id) return;
        if (!rejected(row)) {
          // تأكد الدفع أو انتشرت من التطبيق: ما نرجع نطلب منه يدفع.
          var ready = !awaiting(row), live = isLive(row);
          if (ready !== !!state.invitation.ready || live !== !!state.invitation.live) {
            state.invitation.ready = ready;
            state.invitation.live = live;
            save();
            if (current === 'pay') enterPay();
          }
          return;
        }
        state.invitation = null;
        save();
        toast('طلبك السابق انرفض، لا تدفع عليه.');
        show('mine', { noHistory: true });
      }).catch(function () {});
    }
    var base = baseOf(inv.tier || orderTier());
    var gate = inv.tier === 'professional' || !!inv.gate;
    var p = plan(base);
    var name = orderName(base, gate), price = orderPrice(base, gate);
    $('refCode').textContent = inv.ref || '—';
    $('paySum').innerHTML = '<span>باقة <b>' + esc(name) + '</b></span><strong>' + price + '</strong>';
    var title = (state.draft && state.draft.titleText) || '';
    $('waPay').href = waLink('السلام عليكم، دفعت لدعوتي في عزّامة وهذا الإيصال.\nالرقم المرجعي: ' + (inv.ref || '') +
      '\nالباقة: ' + name + ' (' + price + (hasOffer(p) ? ' - ' + OFFER_LABEL : '') + ')' + (title ? '\nالدعوة: ' + title : '') +
      (isIOS() ? '\nجوالي آيفون، أبيكم تنشرون الدعوة لي.' : ''));
    var ios = isIOS();
    var ready = !!inv.ready;
    // دعوة مفعّلة (حساب شريك): ما فيه دفع، بس لازم تنشر من التطبيق عشان
    // ينرفع رابطها.
    qsa('.pay-only').forEach(function (el) { el.hidden = ready; });
    $('readyNext').hidden = !ready;
    $('iosNext').hidden = ready || !ios;
    $('appNext').hidden = ready || ios;
    if (ready) {
      $('waReady').hidden = !ios;
      $('waReady').href = waPublishLink(inv.ref, title);
      $('readyTitle').textContent = inv.live ? 'باقي خطوة: انشر التعديلات' : 'باقي خطوة: انشر دعوتك';
      $('readyText').textContent = inv.live
        ? (ios ? 'دعوتك منشورة. عشان تطلع التعديلات للضيوف أرسل لنا على واتساب وننشرها لك.'
          : 'دعوتك منشورة. عشان تطلع التعديلات للضيوف على نفس الرابط، افتح تطبيق عزّامة ومن «دعواتي» افتحها واضغط «نشر».')
        : ios
        ? 'رابطها ما ينفتح للضيوف لين تنشر. عندك آيفون؟ أرسل لنا على واتساب وننشرها لك، أو انشرها من تطبيق عزّامة على جوال أندرويد بنفس حسابك.'
        : 'رابطها ما ينفتح للضيوف لين تنشر. افتح تطبيق عزّامة بنفس حسابك، ومن «دعواتي» اضغط «نشر».';
      $('readyApp').hidden = ios;
      $('readyApp').href = isAndroid() ? appIntentUrl() : '/download/';
    }
    var android = isAndroid();
    $('openApp').hidden = !android;
    if (android) $('openApp').href = appIntentUrl();
  }

  function copy(text, okMsg) {
    (navigator.clipboard ? navigator.clipboard.writeText(text) : Promise.reject()).then(function () { toast(okMsg); }, function () {
      var ta = document.createElement('textarea');
      ta.value = text; document.body.appendChild(ta); ta.select();
      try { document.execCommand('copy'); toast(okMsg); } catch (e) {}
      ta.remove();
    });
  }

  // ---------------------------------------------------------------- دعواتي
  function loadMine() {
    var box = $('mineList');
    if (!session) { box.innerHTML = '<div class="empty">سجّل دخولك عشان تشوف دعواتك.</div>'; openAuth(loadMine); return; }
    box.innerHTML = '<div class="empty"><span class="spinner"></span></div>';
    // جدول الدعوات ما فيه created_at (فيه published_at)، والترتيب بعمود غير
    // موجود كان يرجع خطأ فتطلع «تعذّر تحميل دعواتك». ونحدد صاحب الدعوة صراحة
    // عشان حساب الأدمن (يشوف كل الدعوات بالسياسة) يطلع له دعواته هو بس.
    var uid = session.user && session.user.id;
    rest('invitations?select=*' + (uid ? '&owner_user_id=eq.' + encodeURIComponent(uid) : '') + '&order=published_at.desc&limit=30')
      .then(function (rows) {
        rows = rows || [];
        if (!rows.length) { box.innerHTML = '<div class="empty">ما عندك دعوات للحين. <button type="button" class="link-btn" data-go="templates" data-fresh>ابدأ دعوتك</button></div>'; return; }
        box.innerHTML = rows.map(function (r) {
          var d = r.draft_json || {};
          var live = isLive(r);
          var ios = isIOS();
          var name = d.titleText || d.closingNamesText || 'دعوة';
          var st = rejected(r) ? '<span class="st no">مرفوضة</span>' : awaiting(r) ? '<span class="st">بانتظار الدفع</span>' : live ? '<span class="st live">منشورة</span>' : '<span class="st">' + (ios ? 'جاهزة، ننشرها لك' : r.issued_by_partner ? 'ما انرفعت، انشرها من التطبيق' : 'تأكد الدفع، انشرها من التطبيق') + '</span>';
          // النشر ورابط الضيوف من التطبيق، فالموقع يودّي له بعد الدفع.
          // الآيفون ما له تطبيق: بدل «حمّل التطبيق» يطلب مننا ننشرها.
          var appBtn = ios
            ? (live ? '' : '<a class="btn whatsapp small" target="_blank" rel="noopener" href="' + esc(waPublishLink(r.reference_code, d.titleText)) + '">أرسل لنا ننشرها</a>')
            : '<a class="btn ghost small" href="' + esc(isAndroid() ? appIntentUrl() : '/download/') + '">' +
              (isAndroid() ? 'افتح في التطبيق' : 'حمّل التطبيق') + '</a>';
          var act = rejected(r) ? '' : awaiting(r)
            ? '<button type="button" class="btn primary small" data-resume="' + esc(r.id) + '">الدفع</button>'
            : (live ? '<button type="button" class="btn primary small" data-replies="' + esc(r.id) + '">الردود</button>' : '') + appBtn;
          return '<div class="mine-row"><b>' + esc(name) + '</b>' + st +
            (rejected(r) ? '<small>' + esc(rejectedText(r)) + '.</small>' : '') +
            '<span class="sp">' + act + '</span></div>';
        }).join('');
        box._rows = rows;
      }).catch(function () { box.innerHTML = '<div class="empty">تعذّر تحميل دعواتك، حاول مرة ثانية.</div>'; });
  }

  function resume(id) {
    var rows = $('mineList')._rows || [];
    var r = rows.filter(function (x) { return x.id === id; })[0];
    if (!r) return;
    var tier = awaiting(r) ? r.requested_plan_tier : r.plan_tier;
    var gate = awaiting(r) ? r.requested_gate === true : (r.max_qr_tickets_override || 0) > 0;
    state.invitation = { id: r.id, slug: r.slug, ref: r.reference_code, tier: tier, gate: gate || tier === 'professional' };
    state.draft = r.draft_json;
    // هذي دعوة محفوظة نكمّلها: ننسى صورة وموعد أي مسودة ثانية.
    state.fresh = false;
    state.needTemplate = false;
    state.coverData = null;
    state.coverDirty = false;
    state.date = '';
    state.time = '';
    // برنامجها وتعليماتها كتبها العميل، فتبقى لو غيّر القالب.
    state.edited = { program: true, rules: true };
    if (tier) setOrderFromTier(tier, gate);
    save();
    show('pay');
  }

  // ---------------------------------------------------------------- ردود الضيوف (للعرض فقط)
  // نفس دالة التطبيق: ترجع ردود دعوة صاحب الحساب فقط، وبحد باقته.
  var replies = { id: null, title: '', rows: [], filter: 'all', q: '' };

  function openReplies(id) {
    var rows = $('mineList')._rows || [];
    var r = rows.filter(function (x) { return x.id === id; })[0];
    replies.id = id;
    replies.title = r ? ((r.draft_json || {}).titleText || 'دعوة') : '';
    state.repliesId = id;
    state.repliesTitle = replies.title;
    save();
    show('replies');
  }

  function loadReplies() {
    if (!replies.id && state.repliesId) { replies.id = state.repliesId; replies.title = state.repliesTitle || ''; }
    var list = $('repliesList');
    $('repliesTitle').textContent = replies.title || '—';
    if (!replies.id) { show('mine'); return; }
    if (!session) { list.innerHTML = '<div class="empty">سجّل دخولك عشان تشوف الردود.</div>'; openAuth(loadReplies); return; }
    $('repliesStats').hidden = true; $('repliesTools').hidden = true; $('repliesCap').hidden = true;
    list.innerHTML = '<div class="empty"><span class="spinner"></span></div>';
    rest('rpc/get_rsvp_responses_for_owner', { method: 'POST', body: { p_invitation_id: replies.id } })
      .then(function (rows) {
        replies.rows = Array.isArray(rows) ? rows : [];
        renderReplies();
      })
      .catch(function (e) {
        if (e && e.status === 401) { setSession(null); openAuth(loadReplies, 'انتهت جلستك، سجّل دخولك مرة ثانية.'); return; }
        list.innerHTML = '<div class="empty">تعذّر تحميل الردود. <button type="button" class="link-btn" id="repliesRetry">حاول مرة ثانية</button></div>';
        $('repliesRetry').onclick = loadReplies;
      });
  }

  function replyTime(raw) {
    var d = new Date(raw);
    if (isNaN(d)) return '';
    try { return d.toLocaleString('ar-u-ca-gregory-nu-latn', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' }); }
    catch (e) { return d.toISOString().slice(0, 16).replace('T', ' '); }
  }

  function renderReplies() {
    var all = replies.rows, list = $('repliesList');
    if (!all.length) {
      list.innerHTML = '<div class="empty">مافي ردود للحين. شارك رابط الدعوة مع ضيوفك.</div>';
      return;
    }
    var yes = all.filter(function (r) { return r.attending === true; });
    $('rsYes').textContent = yes.length;
    $('rsNo').textContent = all.filter(function (r) { return r.attending === false; }).length;
    $('rsPeople').textContent = yes.reduce(function (n, r) { return n + (+r.guest_count || 1); }, 0);
    $('repliesStats').hidden = false;
    $('repliesTools').hidden = false;
    var total = all[0] && all[0].total_responses ? +all[0].total_responses : 0;
    $('repliesCap').hidden = !(total > all.length);
    if (total > all.length) $('repliesCap').textContent = 'يظهر ' + all.length + ' رد من ' + total + ' حسب باقتك.';

    var q = replies.q.trim().toLowerCase();
    var shown = all.filter(function (r) {
      if (replies.filter === 'yes' && r.attending !== true) return false;
      if (replies.filter === 'no' && r.attending !== false) return false;
      if (!q) return true;
      return String(r.guest_name || '').toLowerCase().indexOf(q) >= 0 || String(r.guest_phone || '').indexOf(q) >= 0;
    });
    if (!shown.length) { list.innerHTML = '<div class="empty">مافي ردود تطابق البحث.</div>'; return; }
    list.innerHTML = shown.map(function (r) {
      var ok = r.attending === true;
      var st = ok ? '<span class="st live">سيحضر' + ((+r.guest_count || 1) > 1 ? ' · ' + (+r.guest_count) : '') + '</span>' : '<span class="st no">اعتذر</span>';
      var phone = r.guest_phone ? '<a class="ph" dir="ltr" href="tel:' + esc(String(r.guest_phone).replace(/[^\d+]/g, '')) + '">' + esc(r.guest_phone) + '</a>' : '';
      var note = r.note ? '<p class="note">' + esc(r.note) + '</p>' : '';
      return '<div class="rsvp-row"><div class="top"><b>' + esc(r.guest_name || 'ضيف') + '</b>' + st +
        '<small>' + esc(replyTime(r.created_at)) + '</small></div>' + phone + note + '</div>';
    }).join('');
  }

  // ---------------------------------------------------------------- التشغيل
  function bind() {
    buildDecks();
    var r = $('guestsRange');
    r.addEventListener('input', function () { state.guestsIdx = +r.value; state.planTouched = false; renderGuests(true); save(); });
    renderGuests(false);

    $('plans').addEventListener('click', function (e) {
      var card = e.target.closest('.plan');
      if (card) pickPlan(card.getAttribute('data-tier'));
    });
    $('plans').addEventListener('scroll', function () {
      var wrap = $('plans');
      if (wrap.scrollWidth <= wrap.clientWidth + 4) return;
      var mid = wrap.getBoundingClientRect().left + wrap.clientWidth / 2, best = 0, bestD = 1e9;
      qsa('.plan', wrap).forEach(function (c, i) {
        var b = c.getBoundingClientRect(), dd = Math.abs(b.left + b.width / 2 - mid);
        if (dd < bestD) { bestD = dd; best = i; }
      });
      qsa('span', $('plansDots')).forEach(function (s, i) { s.classList.toggle('on', i === best); });
    }, { passive: true });

    // نهاية «ساعدني أختار»: الاقتراح جاهز، ويرجع يختار القالب.
    $('qDone').addEventListener('click', function () { applySuggestion(); show('templates'); });
    $('planNext').addEventListener('click', function () { show(state.draft && !state.needTemplate ? 'details' : 'templates'); });

    $('tplSearch').addEventListener('input', function (e) {
      tplQuery = e.target.value;
      if (templates) renderTemplates();
    });
    $('tplGrid').addEventListener('click', function (e) {
      if (e.target && e.target.id === 'tplClear') { tplQuery = ''; $('tplSearch').value = ''; renderTemplates(); }
    });
    $('tplFilter').addEventListener('click', function (e) {
      var b = e.target.closest('[data-cat]'); if (!b) return;
      tplFilter = b.getAttribute('data-cat');
      renderTemplates();
    });
    $('tplGrid').addEventListener('click', function (e) {
      var f = e.target.closest('[data-fav]'); if (f) { toggleFavorite(f.getAttribute('data-fav')); return; }
      var b = e.target.closest('.tcard[data-id]'); if (b) chooseTemplate(b.getAttribute('data-id'));
    });

    $('form').addEventListener('input', onFormInput);
    $('form').addEventListener('change', function (e) { if (e.target.classList && e.target.classList.contains('p-time')) onFormInput(e); });
    $('progGroup').addEventListener('click', onProgramClick);
    $('form').addEventListener('submit', function (e) { e.preventDefault(); });
    $('coverFile').addEventListener('change', onCover);
    $('coverRemove').addEventListener('click', removeCover);
    $('publishBtn').addEventListener('click', publish);

    $('copyRef').addEventListener('click', function () { if (state.invitation) copy(state.invitation.ref || '', 'نسخنا الرقم المرجعي'); });
    $('editAgain').addEventListener('click', function () {
      state.fresh = false;
      if (!state.templateId && state.draft) state.templateId = state.draft.baseTemplateId || 'saved';
      show('details');
    });
    $('mineList').addEventListener('click', function (e) {
      var b = e.target.closest('[data-replies]'); if (b) openReplies(b.getAttribute('data-replies'));
    });
    $('repliesSearch').addEventListener('input', function (e) { replies.q = e.target.value; renderReplies(); });
    $('repliesFilter').addEventListener('click', function (e) {
      var b = e.target.closest('[data-f]'); if (!b) return;
      replies.filter = b.getAttribute('data-f');
      qsa('button', $('repliesFilter')).forEach(function (x) { x.setAttribute('aria-selected', String(x === b)); });
      renderReplies();
    });
    $('repliesRefresh').addEventListener('click', loadReplies);
    $('mineList').addEventListener('click', function (e) {
      var b = e.target.closest('[data-resume]'); if (b) resume(b.getAttribute('data-resume'));
    });

    $('loginBtn').addEventListener('click', function () { openAuth(null); });
    $('logoutBtn').addEventListener('click', function () {
      var t = session && session.access_token;
      if (t) fetch(SB_URL + '/auth/v1/logout', { method: 'POST', headers: { apikey: SB_KEY, Authorization: 'Bearer ' + t } }).catch(function () {});
      setSession(null);
      toast('سجّلت خروجك');
      if (current === 'mine' || current === 'pay' || current === 'replies') show('intro');
    });
    $('authClose').addEventListener('click', closeAuth);
    $('authModal').addEventListener('click', function (e) { if (e.target === $('authModal')) closeAuth(); });
    document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && !$('authModal').hidden) closeAuth(); });
    $('authSwitch').addEventListener('click', function () { setAuthMode(authMode === 'in' ? 'up' : 'in'); $('authError').hidden = true; $('authOk').hidden = true; });
    // نسيت كلمة المرور: Supabase يرسل رابط على البريد، والرابط يفتح تطبيق
    // عزّامة على الويب (/app/) وهو اللي يعرض خانة الكلمة الجديدة. يرد بنجاح
    // حتى لو البريد غير مسجّل، فالرسالة تقول «إذا البريد مسجّل».
    $('authForgot').addEventListener('click', function () {
      var errBox = $('authError'), okBox = $('authOk'), btn = $('authForgot');
      var email = $('authForm').elements.email.value.trim();
      errBox.hidden = true; okBox.hidden = true;
      if (!/^\S+@\S+\.\S+$/.test(email)) {
        errBox.textContent = 'اكتب بريدك فوق، ثم اضغط «نسيت كلمة المرور؟»';
        errBox.hidden = false;
        return;
      }
      btn.disabled = true;
      authFetch('recover?redirect_to=' + encodeURIComponent(location.origin + '/app/'), { email: email }).then(function () {
        okBox.textContent = 'إذا البريد مسجّل عندنا بيوصلك رابط تغيير كلمة المرور خلال دقائق. لو ما لقيته شيّك على الرسائل غير المرغوبة (Spam).';
        okBox.hidden = false;
      }, function (err) {
        var m = String((err && err.message) || '').toLowerCase(), c = String((err && err.code) || '').toLowerCase();
        errBox.textContent = (c.indexOf('rate') >= 0 || m.indexOf('rate') >= 0 || m.indexOf('only request this after') >= 0)
          ? 'طلبت رابط قبل شوي. انتظر دقيقة ثم حاول مرة ثانية، وشيّك على بريدك لأن الرابط ممكن وصل.'
          : 'تعذّر إرسال الرابط الحين، حاول بعد شوي.';
        errBox.hidden = false;
      }).then(function () { btn.disabled = false; });
    });
    $('googleBtn').addEventListener('click', function () {
      if (afterAuth) state.pendingPublish = state.pendingPublish || current === 'details';
      state.authReturn = current;
      try { localStorage.setItem(STORE_KEY, JSON.stringify(state)); } catch (e) {}
      location.href = SB_URL + '/auth/v1/authorize?provider=google&redirect_to=' + encodeURIComponent(location.origin + '/q/');
    });
    $('authForm').addEventListener('submit', function (e) {
      e.preventDefault();
      var f = e.target, email = f.elements.email.value.trim(), pw = f.elements.password.value;
      var errBox = $('authError');
      $('authOk').hidden = true;
      if (!/^\S+@\S+\.\S+$/.test(email)) { errBox.textContent = 'اكتب بريد صحيح'; errBox.hidden = false; return; }
      if (pw.length < 6) { errBox.textContent = 'كلمة المرور 6 أحرف أو أكثر'; errBox.hidden = false; return; }
      var btn = $('authSubmit');
      btn.disabled = true;
      var call = authMode === 'in'
        ? authFetch('token?grant_type=password', { email: email, password: pw })
        : authFetch('signup?redirect_to=' + encodeURIComponent(location.origin + '/q/'), { email: email, password: pw });
      call.then(function (d) {
        if (d.access_token) { setSession(sessionFrom(d)); authDone(); return; }
        // البريد مسجّل من قبل: Supabase يرد بنجاح بدون هويات، وما يرسل أي رسالة.
        var ids = d.identities || (d.user && d.user.identities);
        if (Array.isArray(ids) && !ids.length) {
          setAuthMode('in');
          errBox.textContent = 'هذا البريد مسجّل من قبل. سجّل دخولك، أو اضغط «نسيت كلمة المرور؟» (ولو سجّلت بجوجل، ادخل بزر جوجل).';
          errBox.hidden = false;
          return;
        }
        state.authReturn = current;
        save();
        // التسجيل يحتاج تأكيد البريد أول.
        setAuthMode('in');
        $('authOk').textContent = 'أرسلنا لك رسالة تأكيد على بريدك. اضغط الرابط اللي فيها وترجع هنا داخل حسابك. لو ما لقيتها شيّك على الرسائل غير المرغوبة (Spam).';
        $('authOk').hidden = false;
      }, function (err) {
        errBox.textContent = authMessage(err);
        errBox.hidden = false;
      }).then(function () { btn.disabled = false; });
    });

    $('resumeBtn').addEventListener('click', function () {
      var s = state.screen;
      show(s && s !== 'intro' && s !== 'done' ? s : (state.draft ? 'details' : 'templates'));
    });
  }

  function fillDecksFromState() {
    setChecked('deckOccasion', state.occasion);
    setChecked('deckGate', state.gate);
    qsa('.opt', $('deckExtras')).forEach(function (b) { b.setAttribute('aria-checked', state.extras.indexOf(b.getAttribute('data-id')) >= 0); });
    $('occNext').disabled = !state.occasion;
    renderGuests(false);
  }

  function start() {
    bind();
    renderAccount();
    loadPrices();
    $('resumeBtn').hidden = !(state.occasion || state.draft) || state.screen === 'done';
    readOAuthReturn().then(function (back) {
      var params = new URLSearchParams(location.search);
      var wanted = (location.hash || '').slice(1);
      var target = 'intro';
      // جاي من الصفحة الرئيسية بقالب أو باقة = دعوة جديدة.
      if (params.get('template') || params.get('plan')) state.fresh = true;
      if (back && state.pendingPublish && state.draft) {
        target = 'details';
      } else if (SCREENS_ORDER.indexOf(wanted) >= 0) {
        target = wanted;
      } else if (back && state.authReturn && ['templates', 'mine', 'replies', 'pay', 'details', 'plan'].indexOf(state.authReturn) >= 0) {
        // رجع من جوجل أو من رابط التأكيد: نرجّعه للشاشة اللي كان فيها.
        target = state.authReturn;
      } else if (params.get('template')) {
        // جاي من بطاقة قالب بالصفحة الرئيسية: نفتح القوالب ونختاره أول ما تتحمّل.
        wantTemplate = params.get('template');
        target = 'templates';
      } else if (params.get('plan') && PLANS.some(function (p) { return p.tier === params.get('plan'); })) {
        // من زر باقة بالصفحة الرئيسية: الباقة جاهزة، ويختار القالب.
        setOrderFromTier(params.get('plan'), params.get('gate') === '1');
        state.planTouched = true;
        fillDecksFromState();
        target = 'templates';
      }
      if ((target === 'details' || target === 'plan') && !state.draft) target = 'templates';
      if ((target === 'pay' || target === 'done') && !state.invitation) target = 'intro';
      if (target === 'done') target = 'pay';
      if (back) state.authReturn = null;
      try { history.replaceState({ s: target }, '', '#' + target); } catch (e) {}
      show(target, { noHistory: true });
      if (back) {
        toast('أهلاً فيك');
        if (state.pendingPublish && state.draft) setTimeout(publish, 400);
      }
    });
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
})();
