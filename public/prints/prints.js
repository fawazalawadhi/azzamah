// مطبوعات المناسبات: القائمة ← المنتج ← الطلب ← المتابعة.
//
// - المحتوى (أقسام، منتجات، رسوم التوصيل) يضيفه الأدمن من التطبيق.
// - حساب السعر هنا نسخة من دالة print_place_order بالسيرفر
//   (security-fix/phase34_print_section.sql): اللي ينحفظ هو حساب السيرفر.
(function () {
  'use strict';

  var SB_URL = 'https://sayhaiiirpecqioxhcke.supabase.co';
  var SB_KEY = 'sb_publishable_buDG7DFhKGuB6n7qGyrn4A_JJO2kLTq';
  var WA_NUMBER = '967783092182';
  var ORDERS_KEY = 'azz_prints_orders';
  var CART_KEY = 'azz_prints_cart';
  var LEAD_DAYS = 7;
  var MAX_QTY = 5000;
  var MAX_FILE = 8 * 1024 * 1024;
  var FILE_TYPES = { 'application/pdf': 'pdf', 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' };

  var ICONS = {
    gift: '<rect x="3.5" y="9" width="17" height="11.5" rx="1.5"/><path d="M2.5 9h19M12 9v11.5M12 9c-5 0-6-6-2.5-5.5C11.5 4 12 9 12 9zM12 9c5 0 6-6 2.5-5.5C12.5 4 12 9 12 9z"/>',
    pin: '<path d="M12 21s-7-6.2-7-11.5a7 7 0 0 1 14 0C19 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.5"/>',
    clock: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7v5l3 2"/>',
    eye: '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/>',
    check: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
    next: '<path d="M15 5l-7 7 7 7"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    minus: '<path d="M5 12h14"/>',
    upload: '<path d="M12 16V5M7.5 9.5L12 5l4.5 4.5M4.5 15v4.5h15V15"/>',
    box: '<path d="M3.5 7.5L12 3.5l8.5 4v9L12 20.5l-8.500-4zM3.5 7.5L12 12l8.500-4.500M12 12v8.5"/>',
    image: '<rect x="3.5" y="4.5" width="17" height="15" rx="2.5"/><circle cx="9" cy="10" r="1.8"/><path d="M4 18l5-5 4 4 3-3 4 4"/>'
  };

  // باقات الدعوة الإلكترونية اللي تنضم لعرض (نفس أسماء عزّامة)
  var PLANS = { standard: 'البسيطة', standard_gate: 'البسيطة + البوابة', plus: 'الزفاف', plus_gate: 'الزفاف + البوابة' };

  // باقات المنتج: ضمن السعر، أو إضافة، أو هدية
  function hasDigital(p) {
    var o = p.offer || {};
    return !!(PLANS[p.digital] ||
      (p.addons || []).some(function (a) { return PLANS[a.digital]; }) ||
      (o.active && (o.gifts || []).some(function (g) { return PLANS[g.digital]; })));
  }

  // الدعوات الإلكترونية في طلب محفوظ
  function orderDigital(o) {
    var list = [o.digital].concat((o.addons || []).map(function (a) { return a.digital; }), o.gift ? [o.gift.digital] : []);
    return list.filter(function (code) { return PLANS[code]; });
  }

  function giftLabel(g) { return PLANS[g.digital] ? g.name : fmt(g.count) + ' ' + g.name; }

  // ---------------------------------------------------------------- حساب السعر
  function unitLabel(p) { return p && p.is_package ? 'باكج' : 'حبة'; }

  function clampQty(p, q) {
    var min = (p && p.min_qty) || 1;
    q = Math.floor(Number(q));
    if (!isFinite(q) || q < min) return min;
    return Math.min(q, MAX_QTY);
  }

  function unitPrice(p, qty) {
    if (p.price_yer == null) return null;
    var price = p.price_yer, best = 0;
    (p.tiers || []).forEach(function (t) {
      if (t.min <= qty && t.min >= best) { best = t.min; price = t.price; }
    });
    return price;
  }

  function offerOf(p) {
    var o = p.offer || {};
    return o.active && o.from > 0 && o.gifts && o.gifts.length ? o : null;
  }

  // sel = { qty, addons: {id: count}, gift: id, design: 'same'|'own'|'custom' }
  function quote(p, sel, deliveryFee) {
    var qty = clampQty(p, sel.qty);
    var unit = unitPrice(p, qty);
    var addons = [];
    (p.addons || []).forEach(function (a) {
      if (!sel.addons || sel.addons[a.id] === undefined) return;
      var per = a.per === 'unit' && !a.digital ? 'unit' : 'order';
      var count = per === 'unit' ? Math.min(Math.max(1, Math.floor(sel.addons[a.id]) || 1), MAX_QTY) : 1;
      addons.push({ id: a.id, name: a.name, per: per, count: count, price: a.price, total: a.price * count, digital: a.digital });
    });
    var offer = offerOf(p), gift = null;
    if (offer && qty >= offer.from) {
      gift = offer.gifts.filter(function (g) { return g.id === sel.gift; })[0] || offer.gifts[0];
    }
    var designFee = sel.design === 'custom' && p.design_fee_yer != null ? p.design_fee_yer : null;
    var base = unit == null ? null : unit * qty;
    var total = base == null ? null : addons.reduce(function (s, a) { return s + a.total; }, base) + (designFee || 0);
    var saved = unit == null ? 0 : (p.price_yer - unit) * qty;
    var delivery = deliveryFee == null ? null : deliveryFee;
    return {
      qty: qty, unit: unit, base: base, addons: addons, offer: offer, gift: gift,
      missing: offer && qty < offer.from ? offer.from - qty : 0,
      designFee: designFee, total: total, saved: saved, delivery: delivery,
      grand: total == null ? null : total + (delivery || 0)
    };
  }

  function fmt(n) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ','); }

  // أقرب موعد: أسبوع من اليوم بتوقيت صنعاء
  function minDate(now) {
    var d = new Date((now || Date.now()) + 3 * 3600000 + LEAD_DAYS * 86400000);
    return d.toISOString().slice(0, 10);
  }

  if (typeof module !== 'undefined' && module.exports) {
    module.exports = { quote: quote, unitPrice: unitPrice, clampQty: clampQty, minDate: minDate, fmt: fmt, hasDigital: hasDigital, orderDigital: orderDigital };
  }
  if (typeof document === 'undefined') return;

  // ---------------------------------------------------------------- أدوات
  var $ = function (id) { return document.getElementById(id); };
  var app = $('app'), stick = $('stick'), backLink = $('back');

  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function ic(name) { return '<svg class="ic" viewBox="0 0 24 24" aria-hidden="true">' + ICONS[name] + '</svg>'; }
  function safeUrl(u) { return typeof u === 'string' && /^https:\/\//i.test(u) ? u : ''; }
  function img(url, alt, cls, lazy) {
    return safeUrl(url)
      ? '<img' + (cls ? ' class="' + cls + '"' : '') + ' src="' + esc(url) + '" alt="' + esc(alt) + '"' + (lazy ? ' loading="lazy"' : '') + ' decoding="async">'
      : '<div class="noimg' + (cls ? ' ' + cls : '') + '">' + ic('image') + '</div>';
  }
  function store(key, val, area) {
    try {
      var s = area || window.localStorage;
      if (val === undefined) return JSON.parse(s.getItem(key) || 'null');
      s.setItem(key, JSON.stringify(val));
    } catch (e) { return null; }
    return val;
  }
  function myTokens() { var a = store(ORDERS_KEY); return Array.isArray(a) ? a : []; }
  function toast(msg) {
    var t = $('toast');
    t.textContent = msg; t.hidden = false;
    clearTimeout(toast.timer);
    toast.timer = setTimeout(function () { t.hidden = true; }, 4000);
  }
  function api(path, body) {
    var h = { apikey: SB_KEY, Authorization: 'Bearer ' + SB_KEY };
    if (body !== undefined) h['Content-Type'] = 'application/json';
    return fetch(SB_URL + '/rest/v1/' + path, {
      method: body === undefined ? 'GET' : 'POST', headers: h,
      body: body === undefined ? undefined : JSON.stringify(body)
    }).then(function (r) {
      return r.text().then(function (txt) {
        var j = null;
        try { j = txt ? JSON.parse(txt) : null; } catch (e) { j = null; }
        if (!r.ok) { var err = new Error((j && j.message) || ('http ' + r.status)); err.status = r.status; throw err; }
        return j;
      });
    });
  }
  var ERRORS = {
    product_unavailable: 'هذا المنتج ما عاد متوفر.',
    product_changed: 'تغيّرت خيارات المنتج. ارجع له واختر من جديد.',
    bad_quantity: 'العدد مو مقبول لهذا المنتج.',
    bad_name: 'اكتب اسمك.',
    bad_phone: 'اكتب رقم واتساب صحيح.',
    bad_date: 'أقرب موعد ممكن بعد أسبوع من اليوم.',
    too_long: 'الكلام طويل، اختصره شوية.',
    too_many: 'وصلتنا طلبات كثيرة. كلّمنا على الواتساب.',
    not_waiting: 'حالة الطلب تغيّرت. حدّث الصفحة.',
    note_required: 'اكتب وش تشتي نعدّل.'
  };
  function errorText(e) { return ERRORS[e && e.message] || 'ما قدرنا نكمل. تأكد من الإنترنت وحاول مرة ثانية.'; }
  function waLink(text) { return 'https://wa.me/' + WA_NUMBER + '?text=' + encodeURIComponent(text); }

  // ---------------------------------------------------------------- البيانات
  var data = null, loading = null;
  function load() {
    if (data) return Promise.resolve(data);
    if (loading) return loading;
    loading = Promise.all([
      api('print_categories?select=id,kind,name,sort_order&visible=is.true&order=sort_order,created_at'),
      api('print_products?select=*&visible=is.true&order=sort_order,created_at.desc'),
      api('print_settings?select=delivery_fee_yer')
    ]).then(function (r) {
      var cats = r[0] || [];
      data = {
        sections: cats.filter(function (c) { return c.kind === 'section'; }),
        occasions: cats.filter(function (c) { return c.kind === 'occasion'; }),
        products: r[1] || [],
        delivery: r[2] && r[2][0] ? r[2][0].delivery_fee_yer : null
      };
      return data;
    });
    loading.catch(function () { loading = null; });
    return loading;
  }
  function product(id) { return data.products.filter(function (p) { return p.id === id; })[0]; }

  // ---------------------------------------------------------------- القائمة
  var filter = { section: 'all', occasion: '' };

  function priceLine(p) {
    if (p.price_yer == null) return '<div class="price ask">السعر حسب الطلب</div>';
    return '<div class="price">' + fmt(p.price_yer) + ' <small>ريال قديم لل' + unitLabel(p) + '</small></div>';
  }

  function productCard(p) {
    var offer = offerOf(p);
    var badge = PLANS[p.digital] ? '<span class="badge pack">ورقية + إلكترونية</span>'
      : offer ? '<span class="badge">' + ic('gift') + ' هدية من ' + fmt(offer.from) + '</span>'
      : p.is_package ? '<span class="badge pack">' + ic('box') + ' باكج</span>' : '';
    return '<a class="card prod" href="#p=' + esc(p.id) + '"><div class="ph">' + img((p.images || [])[0], p.name, '', true) + badge +
      '</div><div class="tx"><b>' + esc(p.name) + '</b>' + priceLine(p) + '</div></a>';
  }

  function listProducts() {
    return data.products.filter(function (p) {
      if (filter.section === 'pack' && !p.is_package) return false;
      if (filter.section === 'digital' && !hasDigital(p)) return false;
      if (['all', 'pack', 'digital'].indexOf(filter.section) < 0 && p.category_id !== filter.section) return false;
      if (filter.occasion && (p.occasions || []).length && p.occasions.indexOf(filter.occasion) < 0) return false;
      return true;
    });
  }

  function renderGrid() {
    var list = listProducts();
    $('grid').innerHTML = list.map(productCard).join('');
    $('noMatch').hidden = list.length > 0;
    Array.prototype.forEach.call(document.querySelectorAll('.filters button'), function (b) {
      b.setAttribute('aria-pressed', String(b.getAttribute('data-section') === filter.section));
    });
  }

  function viewList() {
    var head = '<div class="band"><h1>مطبوعات المناسبات</h1><p>اختر التصميم، حدّد العدد، وشوف السعر قدامك.</p>' +
      '<div class="pills"><span class="pill">' + ic('pin') + ' صنعاء حالياً</span><span class="pill">' + ic('clock') + ' اطلب قبل أسبوع</span></div></div>';
    if (!data.products.length) {
      app.innerHTML = head + '<div class="empty"><h2>قريباً</h2><p>نجهّز لكم المطبوعات. تقدر تسألنا على الواتساب.</p></div>' +
        '<div class="wrap narrow">' + ownBox() + '</div>';
      return;
    }
    var chips = [{ id: 'all', name: 'الكل' }].concat(data.sections.filter(function (s) {
      return data.products.some(function (p) { return p.category_id === s.id; });
    }));
    if (data.products.some(function (p) { return p.is_package; })) chips.push({ id: 'pack', name: 'الباكجات' });
    if (data.products.some(hasDigital)) chips.splice(1, 0, { id: 'digital', name: 'مع دعوة إلكترونية' });
    if (!chips.some(function (c) { return c.id === filter.section; })) filter.section = 'all';
    var occ = data.occasions.length
      ? '<label class="occasion"><span>المناسبة:</span><select id="occ"><option value="">كل المناسبات</option>' +
        data.occasions.map(function (o) { return '<option value="' + esc(o.id) + '"' + (o.id === filter.occasion ? ' selected' : '') + '>' + esc(o.name) + '</option>'; }).join('') +
        '</select></label>' : '';
    app.innerHTML = head + '<div class="wrap"><div class="filters" role="group" aria-label="الأقسام">' +
      chips.map(function (c) { return '<button type="button" data-section="' + esc(c.id) + '">' + esc(c.name) + '</button>'; }).join('') +
      '</div>' + occ + '<div class="grid" id="grid"></div><p class="empty" id="noMatch" hidden>مافي منتجات بهذا الاختيار.</p>' + ownBox() + '</div>';
    Array.prototype.forEach.call(document.querySelectorAll('.filters button'), function (b) {
      b.addEventListener('click', function () { filter.section = b.getAttribute('data-section'); renderGrid(); });
    });
    if ($('occ')) $('occ').addEventListener('change', function () { filter.occasion = this.value; renderGrid(); });
    renderGrid();
  }

  function ownBox() {
    return '<div class="card own"><h3>عندك فكرة ثانية؟</h3><p class="muted">اشرح لنا اللي تشتيه أو أرسل تصميمك، ونرد عليك بالسعر.</p>' +
      '<a class="btn btn-line" target="_blank" rel="noopener" href="' + esc(waLink('السلام عليكم، أشتي مطبوعات حسب ذوقي.')) + '">اطلب على الواتساب</a></div>';
  }

  // ---------------------------------------------------------------- المنتج
  var cart = null;

  function newCart(p) {
    var offer = offerOf(p);
    var start = p.is_package ? 1 : (offer ? Math.max(offer.from, 100) : 100);
    return { pid: p.id, qty: clampQty(p, start), addons: {}, gift: offer ? offer.gifts[0].id : null, design: 'same' };
  }
  function saveCart() { store(CART_KEY, cart, window.sessionStorage); }
  function loadCart(pid) {
    if (cart && cart.pid === pid) return cart;
    var saved = store(CART_KEY, undefined, window.sessionStorage);
    return saved && saved.pid === pid ? saved : null;
  }
  function quickQty(p) {
    var base = p.is_package ? [1, 2, 3, 5] : [50, 100, 150, 200, 300];
    var list = base.filter(function (n) { return n >= (p.min_qty || 1); });
    return list.length ? list : [p.min_qty, p.min_qty * 2, p.min_qty * 3].filter(function (n) { return n <= MAX_QTY; });
  }
  function stepOf(p) { return p.is_package ? 1 : 10; }

  function stepper(id, value, label) {
    return '<div class="stepper' + (id === 'qty' ? '' : ' sm') + '" data-for="' + esc(id) + '">' +
      '<button type="button" data-step="1" aria-label="زيادة">' + ic('plus') + '</button>' +
      '<label><input inputmode="numeric" value="' + value + '" aria-label="' + esc(label) + '"><span>' + esc(label) + '</span></label>' +
      '<button type="button" data-step="-1" aria-label="إنقاص">' + ic('minus') + '</button></div>';
  }

  function giftHtml(p, q) {
    if (!q.offer) return '';
    if (q.missing) {
      return '<div class="gift"><div class="gh">' + ic('gift') + ' زيد ' + fmt(q.missing) + ' ' + unitLabel(p) + ' وتحصل على هدية مجانية</div>' +
        '<div class="bar"><i style="width:' + Math.round(q.qty / q.offer.from * 100) + '%"></i></div>' +
        '<button type="button" class="btn btn-gold" id="toOffer">خلّها ' + fmt(q.offer.from) + '</button></div>';
    }
    return '<div class="gift"><div class="gh">' + ic('gift') + ' مبروك، طلبك فيه هدية</div>' +
      '<div class="muted">من ' + fmt(q.offer.from) + ' ' + unitLabel(p) + ' وفوق' + (q.offer.gifts.length > 1 ? '. اختر هديتك:' : '.') + '</div>' +
      q.offer.gifts.map(function (g) {
        var sel = q.gift.id === g.id;
        return '<label class="opt' + (sel ? ' sel' : '') + '"><input type="radio" name="gift" value="' + esc(g.id) + '"' + (sel ? ' checked' : '') + '>' +
          (safeUrl(g.image) ? img(g.image, '', 'th', true) : '') +
          '<span class="tx"><b>' + esc(giftLabel(g)) + '</b></span><span class="free">مجاناً</span></label>';
      }).join('') + '</div>';
  }

  function sumHtml(p, q) {
    if (q.total == null) {
      return '<div class="card sum"><div class="r tot"><span>السعر</span><span>حسب الطلب</span></div>' +
        (PLANS[p.digital] ? '<div class="r ok"><span>دعوة إلكترونية (' + PLANS[p.digital] + ')</span><b>ضمن العرض</b></div>' : '') +
        '<div class="muted">ترسل العدد وتفاصيلك، ونرد عليك بالسعر قبل أي دفع.</div></div>';
    }
    var rows = '<div class="r"><span>' + fmt(q.qty) + ' ' + unitLabel(p) + ' × ' + fmt(q.unit) + '</span><b>' + fmt(q.base) + '</b></div>';
    q.addons.forEach(function (a) {
      rows += '<div class="r"><span>' + esc(a.name) + (a.per === 'unit' ? ' × ' + fmt(a.count) : '') + '</span><b>' + fmt(a.total) + '</b></div>';
    });
    if (PLANS[p.digital]) rows += '<div class="r ok"><span>دعوة إلكترونية (' + PLANS[p.digital] + ')</span><b>ضمن السعر</b></div>';
    if (q.designFee) rows += '<div class="r"><span>تصميم خاص</span><b>' + fmt(q.designFee) + '</b></div>';
    if (q.gift) rows += '<div class="r ok"><span>الهدية: ' + esc(giftLabel(q.gift)) + '</span><b>مجاناً</b></div>';
    if (q.saved > 0) rows += '<div class="r ok"><span>وفّرت</span><b>' + fmt(q.saved) + '</b></div>';
    rows += '<div class="r"><span>التوصيل داخل صنعاء</span><b>' + (q.delivery == null ? 'يتحدد بالواتساب' : q.delivery === 0 ? 'مجاني' : fmt(q.delivery)) + '</b></div>';
    return '<div class="card sum">' + rows + '<div class="r tot"><span>الإجمالي</span><span>' + fmt(q.grand) + ' ريال قديم</span></div></div>';
  }

  function viewProduct(p) {
    cart = loadCart(p.id) || newCart(p);
    var images = (p.images || []).filter(safeUrl);
    var media = '<div class="media"><div class="gallery" id="gallery">' +
      (images.length ? images.map(function (u, i) { return img(u, p.name, '', i > 0); }).join('') : img('', '', '')) + '</div>' +
      (images.length > 1 ? '<div class="thumbs">' + images.map(function (u, i) {
        return '<button type="button" data-i="' + i + '" aria-label="صورة ' + (i + 1) + '" aria-current="' + (i === 0) + '">' + img(u, '', '', true) + '</button>';
      }).join('') + '</div>' : '') + '</div>';
    var addons = (p.addons || []).length ? '<h2 class="sec">زيادات <small>(اختياري)</small></h2><div id="addons">' + p.addons.map(function (a) {
      var on = cart.addons[a.id] !== undefined;
      return '<label class="opt' + (on ? ' sel' : '') + '"><input type="checkbox" value="' + esc(a.id) + '"' + (on ? ' checked' : '') + '>' +
        '<span class="tx"><b>' + esc(a.name) + '</b><span>' + (PLANS[a.digital] ? 'رابط دعوة يوصل لضيوفك' : a.per === 'unit' ? 'لكل حبة، وتختار عددها' : 'على الطلبية كلها') + '</span></span>' +
        '<span class="price">+' + fmt(a.price) + '</span></label>' +
        (a.per === 'unit' && !a.digital ? '<div class="addon-count" data-addon="' + esc(a.id) + '"' + (on ? '' : ' hidden') + '>' + stepper('a:' + a.id, on ? cart.addons[a.id] : 10, 'حبة') + '</div>' : '');
    }).join('') + '</div>' : '';

    app.innerHTML = '<div class="product">' + media + '<div class="info"><h1>' + esc(p.name) + '</h1>' +
      (p.description ? '<p class="muted desc">' + esc(p.description) + '</p>' : '') +
      (p.is_package && p.package_contents ? '<p class="desc"><b>داخل الباكج:</b> ' + esc(p.package_contents) + '</p>' : '') +
      '<div style="margin-top:8px">' + priceLine(p) + '</div><div id="tiers"></div>' +
      (PLANS[p.digital] ? '<div class="card digital"><b>ومعها دعوة إلكترونية، باقة ' + PLANS[p.digital] + '</b>' +
        '<p>رابط دعوة ترسله لضيوفك، داخل في سعر العرض.</p><a href="/#pricing" target="_blank" rel="noopener">وش تشمل الباقة؟</a></div>' : '') +
      '<h2 class="sec">كم تشتي؟</h2><div class="qchips">' + quickQty(p).map(function (n) {
        return '<button type="button" data-qty="' + n + '">' + fmt(n) + '</button>';
      }).join('') + '</div>' + stepper('qty', cart.qty, unitLabel(p)) +
      ((p.min_qty || 1) > 1 ? '<div class="hint">أقل عدد ' + fmt(p.min_qty) + ' ' + unitLabel(p) + '</div>' : '') +
      addons + '<div id="gift"></div><div id="sum"></div>' +
      '<div class="facts"><div>' + ic('eye') + ' تشوف التصميم وتوافق عليه قبل الطباعة</div><div>' + ic('clock') + ' اطلب قبل أسبوع على الأقل</div><div>' + ic('pin') + ' التوصيل في صنعاء فقط حالياً</div></div>' +
      '</div></div>';

    stick.innerHTML = '<div class="stick-in"><div class="t"><span id="stickQty"></span><b id="stickTotal"></b></div>' +
      '<a class="btn btn-pri" href="#order">' + (p.price_yer == null ? 'اطلب السعر' : 'اطلب الآن') + '</a></div>';
    stick.hidden = false;

    var qtyInput = app.querySelector('.stepper[data-for="qty"] input');

    function update(keepTyping) {
      var q = quote(p, cart, data.delivery);
      if (!keepTyping) { cart.qty = q.qty; qtyInput.value = q.qty; }
      saveCart();
      var tiers = (p.tiers || []).slice().sort(function (a, b) { return a.min - b.min; });
      if (p.price_yer != null && tiers.length) {
        var all = [{ min: p.min_qty || 1, price: p.price_yer }].concat(tiers.filter(function (t) { return t.min > (p.min_qty || 1); }));
        $('tiers').innerHTML = '<div class="tiers">' + all.map(function (t, i) {
          var on = q.qty >= t.min && (i === all.length - 1 || q.qty < all[i + 1].min);
          return '<div class="' + (on ? 'on' : '') + '"><span>من ' + fmt(t.min) + ' ' + unitLabel(p) + '</span><b>' + fmt(t.price) + '</b></div>';
        }).join('') + '</div>';
      }
      Array.prototype.forEach.call(app.querySelectorAll('.qchips button'), function (b) {
        b.setAttribute('aria-pressed', String(Number(b.getAttribute('data-qty')) === q.qty));
      });
      $('gift').innerHTML = giftHtml(p, q);
      $('sum').innerHTML = sumHtml(p, q);
      $('stickQty').textContent = fmt(q.qty) + ' ' + unitLabel(p);
      $('stickTotal').textContent = q.grand == null ? 'حسب الطلب' : fmt(q.grand);
      if ($('toOffer')) $('toOffer').addEventListener('click', function () { cart.qty = q.offer.from; update(); });
      Array.prototype.forEach.call(app.querySelectorAll('input[name="gift"]'), function (r) {
        r.addEventListener('change', function () { cart.gift = r.value; update(); });
      });
    }

    function setCount(id, value) {
      if (id === 'qty') cart.qty = value;
      else cart.addons[id.slice(2)] = value;
    }

    Array.prototype.forEach.call(app.querySelectorAll('.stepper'), function (s) {
      var id = s.getAttribute('data-for'), input = s.querySelector('input');
      var min = id === 'qty' ? (p.min_qty || 1) : 1;
      var step = id === 'qty' ? stepOf(p) : 10;
      Array.prototype.forEach.call(s.querySelectorAll('button'), function (b) {
        b.addEventListener('click', function () {
          var v = Number(input.value) || 0, dir = Number(b.getAttribute('data-step'));
          v = Math.min(MAX_QTY, Math.max(min, v + dir * step));
          input.value = v; setCount(id, v); update();
        });
      });
      input.addEventListener('input', function () {
        var v = Number(input.value.replace(/[^0-9]/g, '')) || 0;
        if (v >= min) { setCount(id, Math.min(v, MAX_QTY)); update(true); }
      });
      input.addEventListener('change', function () {
        var v = Math.min(MAX_QTY, Math.max(min, Number(input.value.replace(/[^0-9]/g, '')) || min));
        input.value = v; setCount(id, v); update();
      });
    });
    Array.prototype.forEach.call(app.querySelectorAll('.qchips button'), function (b) {
      b.addEventListener('click', function () { cart.qty = Number(b.getAttribute('data-qty')); update(); });
    });
    Array.prototype.forEach.call(app.querySelectorAll('#addons input[type="checkbox"]'), function (c) {
      c.addEventListener('change', function () {
        var row = app.querySelector('.addon-count[data-addon="' + c.value + '"]');
        if (c.checked) cart.addons[c.value] = row ? Number(row.querySelector('input').value) || 10 : 1;
        else delete cart.addons[c.value];
        if (row) row.hidden = !c.checked;
        c.closest('.opt').classList.toggle('sel', c.checked);
        update();
      });
    });
    var gallery = $('gallery');
    Array.prototype.forEach.call(app.querySelectorAll('.thumbs button'), function (b) {
      b.addEventListener('click', function () {
        var el = gallery.children[Number(b.getAttribute('data-i'))];
        gallery.scrollBy({ left: el.getBoundingClientRect().left - gallery.getBoundingClientRect().left, behavior: 'smooth' });
      });
    });
    gallery.addEventListener('scroll', function () {
      var i = Math.round(Math.abs(gallery.scrollLeft) / (gallery.clientWidth || 1));
      Array.prototype.forEach.call(app.querySelectorAll('.thumbs button'), function (b, n) { b.setAttribute('aria-current', String(n === i)); });
    }, { passive: true });

    update();
  }

  // ---------------------------------------------------------------- الطلب
  var draft = {};

  function viewOrder(p) {
    var occasions = data.occasions.map(function (o) { return o.name; }).concat(['غيرها']);
    var min = minDate();
    function radio(v, title, note, extra) {
      var on = cart.design === v;
      return '<label class="opt' + (on ? ' sel' : '') + '"><input type="radio" name="design" value="' + v + '"' + (on ? ' checked' : '') + '>' +
        '<span class="tx"><b>' + title + '</b>' + (note ? '<span>' + note + '</span>' : '') + '</span>' + (extra ? '<span class="price">' + extra + '</span>' : '') + '</label>';
    }
    app.innerHTML = '<form class="wrap narrow" id="form" novalidate><h1 class="title">أكمل طلبك</h1>' +
      '<div class="card mini" id="mini"></div>' +
      '<div class="field"><label for="fName">اسمك</label><input id="fName" autocomplete="name" maxlength="60" placeholder="الاسم الكامل"></div>' +
      '<div class="field"><label for="fPhone">رقم الواتساب</label><input id="fPhone" type="tel" inputmode="tel" autocomplete="tel" maxlength="20" placeholder="7XXXXXXXX"></div>' +
      '<div class="field"><label for="fOcc">المناسبة</label><select id="fOcc">' + occasions.map(function (o) { return '<option>' + esc(o) + '</option>'; }).join('') + '</select></div>' +
      '<div class="field"><label for="fDate">متى تحتاجها؟</label><input id="fDate" type="date" min="' + min + '"><div class="hint">أقرب موعد ممكن بعد أسبوع من اليوم</div></div>' +
      '<div class="field"><label for="fText">الأسماء والكلام اللي على المطبوعات</label><textarea id="fText" maxlength="1500" placeholder="الأسماء، اليوم، المكان…"></textarea></div>' +
      '<h2 class="sec">التصميم</h2>' +
      radio('same', 'نفس التصميم بأسمائنا', '') +
      radio('own', 'عندي تصميم جاهز', 'ترفعه لنا، وملف PDF أفضل') +
      radio('custom', 'صمّموا لي تصميم خاص', 'نتفق على الفكرة أول', p.design_fee_yer != null && p.price_yer != null ? '+' + fmt(p.design_fee_yer) : '') +
      '<label class="file">' + ic('upload') + '<span id="fileName">أرفق صورة أو ملف PDF (اختياري)</span><input id="fFile" type="file" accept="application/pdf,image/jpeg,image/png,image/webp"></label>' +
      '<div class="card rules"><b>قبل ما ترسل</b><ul><li>نراجع طلبك ونتواصل معك بالواتساب.</li><li>نبدأ بعد دفع العربون.</li><li>تشوف التصميم وتوافق قبل الطباعة.</li><li>بعد ما تبدأ الطباعة ما ينلغي الطلب.</li><li>التوصيل في صنعاء فقط، ونتفق على طريقة الاستلام.</li></ul>' +
      '<label class="opt"><input type="checkbox" id="fAgree"><span>قرأت وموافق</span></label></div>' +
      '<p class="err" id="err" role="alert" hidden></p>' +
      '<div style="margin-top:14px"><button class="btn btn-pri" id="send" type="submit">أرسل الطلب</button></div><p class="muted after">ما تدفع شي الآن</p></form>';

    function mini() {
      var q = quote(p, cart, data.delivery);
      var parts = [fmt(q.qty) + ' ' + unitLabel(p)];
      q.addons.forEach(function (a) { parts.push(a.name + (a.per === 'unit' ? ' × ' + fmt(a.count) : '')); });
      if (PLANS[p.digital]) parts.push('دعوة إلكترونية (' + PLANS[p.digital] + ')');
      if (q.gift) parts.push('هدية: ' + giftLabel(q.gift));
      $('mini').innerHTML = img((p.images || [])[0], p.name, 'th') + '<div><b>' + esc(p.name) + '</b><div class="muted">' + esc(parts.join(' + ')) + '</div>' +
        '<div class="price">' + (q.grand == null ? 'السعر حسب الطلب' : fmt(q.grand) + ' ريال قديم') + '</div></div>';
    }
    mini();

    var fields = { name: 'fName', phone: 'fPhone', occasion: 'fOcc', needed_on: 'fDate', card_text: 'fText' };
    Object.keys(fields).forEach(function (k) {
      var el = $(fields[k]);
      if (draft[k] !== undefined) el.value = draft[k];
      el.addEventListener('input', function () { draft[k] = el.value; });
    });
    var file = null;
    $('fFile').addEventListener('change', function () {
      var f = this.files && this.files[0];
      if (f && (!FILE_TYPES[f.type] || f.size > MAX_FILE)) { toast('الملف لازم يكون صورة أو PDF وأصغر من 8 ميجا.'); this.value = ''; f = null; }
      file = f || null;
      $('fileName').textContent = file ? file.name : 'أرفق صورة أو ملف PDF (اختياري)';
    });
    Array.prototype.forEach.call(app.querySelectorAll('input[name="design"]'), function (r) {
      r.addEventListener('change', function () {
        cart.design = r.value; saveCart();
        Array.prototype.forEach.call(app.querySelectorAll('input[name="design"]'), function (x) { x.closest('.opt').classList.toggle('sel', x.checked); });
        mini();
      });
    });

    var sending = false;
    $('form').addEventListener('submit', function (e) {
      e.preventDefault();
      if (sending) return;
      var err = $('err'), q = quote(p, cart, data.delivery);
      function fail(msg, el) { err.textContent = msg; err.hidden = false; if (el) el.focus(); }
      err.hidden = true;
      var name = $('fName').value.trim();
      var phone = $('fPhone').value.replace(/[٠-٩]/g, function (d) { return '٠١٢٣٤٥٦٧٨٩'.indexOf(d); }).replace(/[^0-9]/g, '');
      if (name.length < 2) return fail(ERRORS.bad_name, $('fName'));
      if (phone.length < 7 || phone.length > 15) return fail(ERRORS.bad_phone, $('fPhone'));
      if (!$('fDate').value) return fail('اختر متى تحتاجها.', $('fDate'));
      if ($('fDate').value < min) return fail(ERRORS.bad_date, $('fDate'));
      if (!$('fAgree').checked) return fail('علّم على «قرأت وموافق».', $('fAgree'));

      sending = true;
      $('send').disabled = true;
      $('send').textContent = 'نرسل طلبك…';
      api('rpc/print_place_order', { p: {
        product_id: p.id, quantity: q.qty,
        addons: q.addons.map(function (a) { return { id: a.id, count: a.count }; }),
        gift_id: q.gift ? q.gift.id : null, design: cart.design,
        name: name, phone: phone, occasion: $('fOcc').value, needed_on: $('fDate').value, card_text: $('fText').value.trim()
      } }).then(function (res) {
        var list = myTokens().filter(function (t) { return t !== res.token; });
        list.unshift(res.token);
        store(ORDERS_KEY, list.slice(0, 20));
        var upload = file ? sendFile(res.token, file) : Promise.resolve(true);
        return upload.then(function (ok) {
          store('azz_prints_new', { token: res.token, fileFailed: !ok }, window.sessionStorage);
          cart = null; draft = {};
          try { window.sessionStorage.removeItem(CART_KEY); } catch (x) { /* ignore */ }
          location.replace('#o=' + res.token);
        });
      }).catch(function (x) {
        sending = false;
        $('send').disabled = false;
        $('send').textContent = 'أرسل الطلب';
        if (x.message === 'product_changed' || x.message === 'product_unavailable') data = null, loading = null;
        fail(errorText(x));
      });
    });
  }

  function sendFile(token, file) {
    var path = token + '/design.' + FILE_TYPES[file.type];
    return fetch(SB_URL + '/storage/v1/object/print-uploads/' + path, {
      method: 'POST',
      headers: { apikey: SB_KEY, Authorization: 'Bearer ' + SB_KEY, 'Content-Type': file.type },
      body: file
    }).then(function (r) {
      if (!r.ok) return false;
      return api('rpc/print_set_attachment', { p_token: token, p_path: path }).then(function () { return true; });
    }).catch(function () { return false; });
  }

  // ---------------------------------------------------------------- المتابعة
  var STEPS = [
    { title: 'استلمنا طلبك', at: ['new'] },
    { title: 'اتفقنا ووصل العربون', at: ['deposit'] },
    { title: 'التصميم جاهز، شوفه', at: ['proof', 'changes', 'approved'] },
    { title: 'تحت الطباعة', at: ['printing'] },
    { title: 'جاهز للتوصيل', at: ['ready'] },
    { title: 'تم التسليم', at: ['delivered'] }
  ];
  var STATUS = {
    new: ['قيد المراجعة', ''], deposit: ['نجهّز التصميم', ''], proof: ['ينتظر موافقتك', 'wait'],
    changes: ['نعدّل التصميم', ''], approved: ['وافقت على التصميم', 'good'], printing: ['تحت الطباعة', ''],
    ready: ['جاهز', 'good'], delivered: ['تم التسليم', 'good'], cancelled: ['ملغي', 'bad']
  };

  function stepIndex(status) {
    for (var i = 0; i < STEPS.length; i++) if (STEPS[i].at.indexOf(status) >= 0) return i;
    return 0;
  }
  function day(iso) {
    var d = new Date(iso);
    if (isNaN(d)) return '';
    return d.toLocaleDateString('ar-YE-u-nu-latn-ca-gregory', { weekday: 'long', day: 'numeric', month: 'long', timeZone: 'Asia/Aden' });
  }

  function timeline(o) {
    var at = stepIndex(o.status);
    return '<ol class="card timeline">' + STEPS.map(function (s, i) {
      var now = i === at && o.status !== 'delivered';
      var done = i < at || o.status === 'delivered' || (i === at && (o.status === 'new' || o.status === 'deposit'));
      var cls = done ? 'done' : now ? 'now' : 'next';
      var hit = (o.history || []).filter(function (h) { return s.at.indexOf(h.status) >= 0; }).pop();
      var when = cls !== 'next' && hit ? '<div class="muted">' + esc(day(hit.at)) + '</div>' : '';
      var title = i === 2 && o.status === 'approved' ? 'وافقت على التصميم' : i === 2 && o.status === 'changes' ? 'نعدّل التصميم' : s.title;
      return '<li class="' + cls + '"><span class="dot">' + (done ? ic('check') : '') + '</span><div class="tb"><b>' + title + '</b>' + when +
        (i === 2 ? proof(o) : '') + '</div></li>';
    }).join('') + '</ol>';
  }

  function proof(o) {
    if (!safeUrl(o.proof_url) || (o.status !== 'proof' && o.status !== 'changes' && o.status !== 'approved')) return '';
    var body = '<div class="card proof"><a href="' + esc(o.proof_url) + '" target="_blank" rel="noopener">' + img(o.proof_url, 'التصميم') + '</a>';
    if (o.status === 'proof') {
      body += '<button type="button" class="btn btn-pri" id="approve">' + ic('check') + ' موافق، اطبعوه</button>' +
        '<button type="button" class="btn btn-line" id="change">أشتي تعديل</button>' +
        '<div id="noteBox" hidden><textarea id="note" maxlength="600" placeholder="وش نعدّل؟"></textarea><button type="button" class="btn btn-pri" id="sendNote">أرسل التعديل</button></div>' +
        '<div class="hint">راجع الأسماء والتاريخ زين. بعد موافقتك تبدأ الطباعة.</div>';
    } else if (o.status === 'changes') {
      body += '<div class="hint">وصلنا طلب التعديل، ونرسل لك التصميم من جديد.</div>';
    }
    return body + '</div>';
  }

  function viewStatus(token, o) {
    var st = STATUS[o.status] || STATUS.new;
    var total = o.total_yer == null ? 'السعر يتحدد بالواتساب' : fmt(o.total_yer + (o.delivery_fee_yer || 0)) + ' ريال قديم';
    var fresh = store('azz_prints_new', undefined, window.sessionStorage);
    var hello = fresh && fresh.token === token
      ? '<div class="card hello"><b>وصلنا طلبك.</b> أرسل لنا رسالة على الواتساب عشان نأكده بسرعة، واحفظ رابط هذي الصفحة للمتابعة.' +
        (fresh.fileFailed ? ' الملف ما انرفع، أرسله لنا على الواتساب.' : '') + '</div>' : '';
    var extras = (o.addons || []).map(function (a) { return a.name + (a.per === 'unit' ? ' × ' + fmt(a.count) : ''); });
    if (PLANS[o.digital]) extras.push('دعوة إلكترونية (' + PLANS[o.digital] + ')');
    if (o.gift) extras.push('هدية: ' + giftLabel(o.gift));
    var digital = orderDigital(o);
    var invite = digital.length && o.status !== 'cancelled'
      ? '<div class="card digital"><b>طلبك فيه دعوة إلكترونية: باقة ' + digital.map(function (c) { return PLANS[c]; }).join('، ') + '</b>' +
        '<p>صمّمها من هنا، ولا تدفع لها: أرسل لنا رقمها المرجعي على الواتساب ونفتحها لك ضمن طلبك.</p>' +
        '<a class="btn btn-gold" href="/q/" target="_blank" rel="noopener">صمّم دعوتك الإلكترونية</a></div>' : '';
    app.innerHTML = '<div class="wrap narrow"><div class="head-row"><h1>طلب رقم ' + esc(o.order_no) + '</h1><span class="state ' + st[1] + '">' + st[0] + '</span></div>' +
      '<p class="muted">' + esc(o.product_name) + ' · ' + fmt(o.quantity) + ' ' + esc(o.unit_label) + ' · ' + total + '</p>' +
      (extras.length ? '<p class="muted">' + esc(extras.join(' + ')) + '</p>' : '') +
      (o.deposit_yer ? '<p class="muted">العربون الواصل: ' + fmt(o.deposit_yer) + ' ريال</p>' : '') + hello + invite +
      (o.status === 'cancelled' ? '<div class="card sum">هذا الطلب ملغي. لو عندك سؤال كلّمنا.</div>' : timeline(o)) +
      '<div class="stack"><a class="btn ' + (hello ? 'btn-pri' : 'btn-line') + '" target="_blank" rel="noopener" href="' +
      esc(waLink('السلام عليكم، بخصوص طلب المطبوعات رقم ' + o.order_no)) + '">كلّمنا على واتساب</a>' +
      '<button type="button" class="btn btn-line" id="copy">انسخ رابط المتابعة</button></div></div>';

    $('copy').addEventListener('click', function () {
      var url = location.origin + location.pathname + '#o=' + token;
      (navigator.clipboard ? navigator.clipboard.writeText(url) : Promise.reject())
        .then(function () { toast('انتسخ الرابط'); }, function () { toast(url); });
    });
    function reply(approve, note, button) {
      button.disabled = true;
      api('rpc/print_customer_reply', { p_token: token, p_approve: approve, p_note: note || null }).then(function (next) {
        viewStatus(token, next);
        toast(approve ? 'تمام، بنبدأ الطباعة' : 'وصلنا طلب التعديل');
      }).catch(function (x) { button.disabled = false; toast(errorText(x)); });
    }
    if ($('approve')) {
      $('approve').addEventListener('click', function () {
        if (window.confirm('متأكد؟ بعد الموافقة تبدأ الطباعة وما ينلغي الطلب.')) reply(true, null, this);
      });
      $('change').addEventListener('click', function () { $('noteBox').hidden = false; $('note').focus(); });
      $('sendNote').addEventListener('click', function () {
        var note = $('note').value.trim();
        if (!note) return toast(ERRORS.note_required);
        reply(false, note, this);
      });
    }
  }

  function viewMine(serial) {
    var tokens = myTokens();
    if (!tokens.length) {
      app.innerHTML = '<div class="empty"><h2>طلباتي</h2><p>ما عندك طلبات من هذا الجهاز.</p></div>';
      return;
    }
    Promise.all(tokens.map(function (t) {
      return api('rpc/print_get_order', { p_token: t }).then(function (o) { return o && { token: t, o: o }; }).catch(function () { return null; });
    })).then(function (rows) {
      if (serial !== routeSerial) return;
      rows = rows.filter(Boolean);
      app.innerHTML = '<div class="wrap narrow"><h1 class="title">طلباتي</h1>' + (rows.length ? rows.map(function (r) {
        var st = STATUS[r.o.status] || STATUS.new;
        return '<a class="card order-row" href="#o=' + esc(r.token) + '"><div class="head-row"><b>رقم ' + esc(r.o.order_no) + '</b><span class="state ' + st[1] + '">' + st[0] + '</span></div>' +
          '<div class="muted">' + esc(r.o.product_name) + ' · ' + fmt(r.o.quantity) + ' ' + esc(r.o.unit_label) + '</div></a>';
      }).join('') : '<p class="empty">ما قدرنا نجيب طلباتك. تأكد من الإنترنت.</p>') + '</div>';
    });
  }

  // ---------------------------------------------------------------- التنقل
  var routeSerial = 0;

  function setBack(href, label) {
    backLink.hidden = !href;
    if (!href) return;
    backLink.setAttribute('href', href);
    backLink.innerHTML = '<span>' + esc(label) + '</span>' + ic('next');
  }

  function failed(serial) {
    return function () {
      if (serial !== routeSerial) return;
      app.innerHTML = '<div class="empty"><h2>ما تحمّلت الصفحة</h2><p>تأكد من الإنترنت.</p></div><div class="wrap narrow"><button type="button" class="btn btn-pri" id="retry">حاول مرة ثانية</button></div>';
      $('retry').addEventListener('click', route);
    };
  }

  function route() {
    var serial = ++routeSerial;
    var hash = location.hash.slice(1);
    stick.hidden = true;
    $('mineLink').hidden = !myTokens().length || hash === 'mine' || hash.indexOf('o=') === 0;
    window.scrollTo(0, 0);
    var spinner = '<div class="loading"><span class="spin"></span></div>';

    if (hash === 'mine') {
      setBack('#', 'المطبوعات');
      app.innerHTML = spinner;
      viewMine(serial);
      return;
    }
    if (hash.indexOf('o=') === 0) {
      var token = hash.slice(2);
      setBack('#mine', 'طلباتي');
      app.innerHTML = spinner;
      if (!/^[0-9a-f-]{36}$/i.test(token)) { app.innerHTML = '<div class="empty"><h2>الرابط مو صحيح</h2></div>'; return; }
      api('rpc/print_get_order', { p_token: token }).then(function (o) {
        if (serial !== routeSerial) return;
        if (!o) { app.innerHTML = '<div class="empty"><h2>ما لقينا الطلب</h2><p>تأكد من الرابط.</p></div>'; return; }
        var list = myTokens();
        if (list.indexOf(token) < 0) store(ORDERS_KEY, [token].concat(list).slice(0, 20));
        viewStatus(token, o);
      }).catch(failed(serial));
      return;
    }
    if (!data) app.innerHTML = spinner;
    load().then(function () {
      if (serial !== routeSerial) return;
      if (hash.indexOf('p=') === 0) {
        var p = product(hash.slice(2));
        if (!p) { location.replace('#'); return; }
        setBack('#', 'المطبوعات');
        viewProduct(p);
        return;
      }
      if (hash === 'order') {
        var saved = cart || store(CART_KEY, undefined, window.sessionStorage);
        var prod = saved && product(saved.pid);
        if (!prod) { location.replace('#'); return; }
        cart = saved;
        setBack('#p=' + prod.id, prod.name.length > 18 ? 'رجوع' : prod.name);
        viewOrder(prod);
        return;
      }
      setBack('', '');
      viewList();
    }).catch(failed(serial));
  }

  window.addEventListener('hashchange', route);
  route();
})();
