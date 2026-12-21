part of 'invitation_html_generator.dart';

/// ============================================================
/// برنامج الحفل كـ«مسار»: خط واحد (غصن/منقّط/متعرّج/مزدوج/موجة) عليه نقاط
/// بأشكال (وردة/ماسة/قوس/ختم/دائرة)، والوقت واسم الفقرة نص جنب كل نقطة بدون
/// بطاقات. الخط ينرسم مع نزول الضيف، وكل نقطة «تتفتّح» لما يوصلها الخط،
/// ونقطة الخط الأخيرة تلمع وهي تمشي. نفس النقاط والنصوص لكل الأشكال، اللي
/// يتغيّر شكل النقطة والخط وحركة الظهور فقط.
/// ============================================================

/// أشكال المسار المتاحة (المعرّفات نفسها اللي بـ SectionStyles.program).
const kProgramPathStyles = ['rose', 'diamond', 'arch', 'star', 'wave'];

/// ارتفاع الفقرة الوحدة بالمسار (بكسل).
const int _ppRow = 104;

String _ppShape(String style) {
  switch (style) {
    case 'rose':
      return '<g class="pp-fill">'
          '<circle cx="25" cy="12" r="11"/><circle cx="36.3" cy="18.5" r="11"/><circle cx="36.3" cy="31.5" r="11"/>'
          '<circle cx="25" cy="38" r="11"/><circle cx="13.7" cy="31.5" r="11"/><circle cx="13.7" cy="18.5" r="11"/>'
          '<circle cx="25" cy="25" r="13"/></g>'
          '<circle class="pp-rim" cx="25" cy="25" r="12.5" fill="none" stroke-width="1.3"/>';
    case 'diamond':
      return '<rect class="pp-fill" x="9" y="9" width="32" height="32" rx="6" transform="rotate(45 25 25)"/>'
          '<rect class="pp-rim" x="13" y="13" width="24" height="24" rx="4" transform="rotate(45 25 25)" fill="none" stroke-width="1.5"/>';
    case 'arch':
      return '<path class="pp-fill" d="M8 45V24a17 17 0 0 1 34 0v21Z"/>'
          '<path class="pp-rim" d="M12.5 41V24a12.5 12.5 0 0 1 25 0v17" fill="none" stroke-width="1.3"/>';
    case 'star':
      return '<polygon class="pp-fill" stroke-linejoin="round" points="25,1 32.3,7.4 42,7 42.6,16.7 49,25 42.6,33.3 42,43 32.3,42.6 25,49 17.7,42.6 8,43 7.4,33.3 1,25 7.4,16.7 8,7 17.7,7.4"/>'
          '<circle class="pp-rim" cx="25" cy="25" r="14.5" fill="none" stroke-width="1.5"/>';
    default: // wave
      return '<circle class="pp-halo" cx="25" cy="25" r="24"/>'
          '<circle class="pp-fill" cx="25" cy="25" r="18"/>'
          '<circle class="pp-rim" cx="25" cy="25" r="14.5" fill="none" stroke-width="1.2"/>';
  }
}

String _programPath(List<ProgramItem> items, _Sty st, String style) {
  final n = items.length;
  final nodes = StringBuffer();
  for (var i = 0; i < n; i++) {
    final it = items[i];
    final y = i * _ppRow + _ppRow ~/ 2;
    final side = i.isEven ? 'pp-a' : 'pp-b';
    final icon = _programIconSvg(it.label);
    nodes.write('<div class="pp-node" style="top:${y}px;--i:$i">'
        '<svg class="pp-shape" viewBox="0 0 50 50" aria-hidden="true">${_ppShape(style)}</svg>'
        '<span class="pp-ic">$icon</span></div>');
    final time = it.time.trim().isEmpty ? '' : '<div class="pp-time">${_esc(it.time)}</div>';
    final label = it.label.trim().isEmpty ? '' : '<div class="pp-label">${_esc(it.label)}</div>';
    nodes.write('<div class="pp-text $side" style="top:${y}px">$time$label</div>');
  }
  return '<div class="pp pp-$style" data-pp="$style" style="height:${n * _ppRow}px">'
      '<svg class="pp-line" aria-hidden="true"></svg>'
      '<span class="pp-spark" aria-hidden="true"></span>'
      '$nodes</div>';
}

String _programPathCss(InvitationDraft draft) {
  final a12 = _accentRgba(draft.primaryColorValue, 0.12);
  final a30 = _accentRgba(draft.primaryColorValue, 0.30);
  final a45 = _accentRgba(draft.primaryColorValue, 0.45);
  final body = _cssFontStack(draft.bodyFontFamily);
  return '''
    /* -------- برنامج الحفل: مسار بأشكال -------- */
    .pp { position: relative; width: 100%; margin: 6px 0 4px; --gold: #CFA75A; --sage: #7E9271; }
    .pp-line { position: absolute; inset: 0; width: 100%; height: 100%; overflow: visible; }
    .pp-node { position: absolute; left: 50%; width: 48px; height: 48px; margin: -24px 0 0 -24px; z-index: 2;
      display: flex; align-items: center; justify-content: center; color: #fff;
      opacity: 0; transform: scale(.25) rotate(-50deg);
      transition: opacity .45s ease, transform .9s cubic-bezier(.34,1.56,.64,1); }
    .pp .pp-node.on { opacity: 1; transform: none; }
    .pp-shape { position: absolute; inset: 0; width: 100%; height: 100%; overflow: visible; filter: drop-shadow(0 6px 10px $a30); }
    .pp-fill { fill: var(--accent); }
    .pp-rim { stroke: rgba(255,255,255,.55); }
    .pp-diamond .pp-rim, .pp-star .pp-rim { stroke: url(#pp-gold); }
    .pp-halo { fill: $a12; transform-origin: 25px 25px; }
    .pp-ic { position: relative; display: flex; width: 21px; height: 21px; }
    .pp-ic svg { width: 21px; height: 21px; }
    /* ظهور النقطة بحلقة تتوسع مرة وحدة */
    .pp-node::after { content: ""; position: absolute; inset: -4px; border-radius: 999px; border: 2px solid var(--gold); opacity: 0; transform: scale(.6); pointer-events: none; }
    .pp-node.on::after { animation: ppRipple 1.1s ease-out .15s 1; }
    @keyframes ppRipple { 0% { opacity: .9; transform: scale(.6); } 100% { opacity: 0; transform: scale(1.8); } }
    /* النقطة الحالية (آخر وحدة وصلها الخط) تتنفّس بهدوء */
    .pp-node.cur .pp-shape { animation: ppBreath 2.6s ease-in-out infinite; }
    @keyframes ppBreath { 0%,100% { transform: scale(1); } 50% { transform: scale(1.07); } }
    .pp-wave .pp-node.on .pp-halo { animation: ppHalo 2.8s ease-in-out infinite; }
    @keyframes ppHalo { 0%,100% { transform: scale(.9); opacity: .9; } 50% { transform: scale(1.12); opacity: .45; } }
    .pp-rose .pp-node { transform: scale(.15) rotate(-120deg); }
    .pp-arch .pp-node { transform: translateY(18px) scale(.5); }
    .pp-star .pp-node { transform: scale(.2) rotate(90deg); }
    .pp-diamond .pp-node { transform: scale(.3) rotateY(90deg); }
    .pp-text { position: absolute; width: calc(50% - 40px); transform: translateY(-50%); opacity: 0;
      transition: opacity .6s ease .25s, transform .7s cubic-bezier(.22,.9,.32,1.1) .2s; }
    .pp-text.pp-a { right: 0; text-align: left; transform: translate(14px, -50%); }
    .pp-text.pp-b { left: 0; text-align: right; transform: translate(-14px, -50%); }
    .pp-text.on { opacity: 1; transform: translate(0, -50%); }
    .pp-time { font-family: $body; font-size: 13px; font-weight: 800; color: var(--accent2); letter-spacing: .3px; }
    .pp-label { margin-top: 3px; font-family: $body; font-size: 16px; font-weight: 600; line-height: 1.35; color: var(--text); }
    .pp-spark { position: absolute; left: 0; top: 0; width: 10px; height: 10px; margin: -5px 0 0 -5px; border-radius: 999px; z-index: 1;
      background: #fff; box-shadow: 0 0 0 3px var(--gold), 0 0 14px 4px var(--gold); opacity: 0; transition: opacity .3s; pointer-events: none; }
    .pp-spark.on { opacity: 1; }
    .pp-line .pp-path { fill: none; stroke-linecap: round; }
    .pp-rose .pp-path { stroke: var(--sage); stroke-width: 2; }
    .pp-rose .pp-leaf { fill: var(--sage); opacity: .85; }
    .pp-diamond .pp-path { stroke: $a45; stroke-width: 3.2; stroke-dasharray: 0 11; }
    .pp-arch .pp-path { stroke: $a45; stroke-width: 2; }
    .pp-star .pp-path { stroke: url(#pp-gold-line); stroke-width: 1.4; }
    .pp-wave .pp-path { stroke: $a45; stroke-width: 2.4; }
    @media (prefers-reduced-motion: reduce) {
      .pp-node, .pp-text { transition: none !important; }
      .pp-node.cur .pp-shape, .pp-wave .pp-node.on .pp-halo, .pp-node.on::after { animation: none !important; }
    }
    @media print { .pp-node, .pp-text { opacity: 1 !important; transform: none !important; } .pp-spark { display: none; } }
''';
}

/// يرسم خط المسار حسب عرض القسم الفعلي، ويربط رسمه بالنزول.
String _programPathScript() {
  return r'''
  <script>
  (function () {
    var roots = document.querySelectorAll('.pp');
    if (!roots.length) return;
    var NS = 'http://www.w3.org/2000/svg';
    var reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    function el(tag, attrs) { var e = document.createElementNS(NS, tag); for (var k in attrs) e.setAttribute(k, attrs[k]); return e; }
    function build(root) {
      var style = root.getAttribute('data-pp');
      var svg = root.querySelector('.pp-line');
      var nodes = Array.prototype.slice.call(root.querySelectorAll('.pp-node'));
      var texts = Array.prototype.slice.call(root.querySelectorAll('.pp-text'));
      var W = root.clientWidth, H = root.clientHeight, cx = W / 2;
      var ys = nodes.map(function (n) { return parseFloat(n.style.top); });
      while (svg.firstChild) svg.removeChild(svg.firstChild);
      svg.setAttribute('viewBox', '0 0 ' + W + ' ' + H);
      var defs = el('defs', {});
      var g1 = el('linearGradient', { id: 'pp-gold', x1: '0', y1: '0', x2: '1', y2: '1' });
      [['0', '#B8893A'], ['.5', '#F6E2A6'], ['1', '#B8893A']].forEach(function (s, i) {
        var st = el('stop', { offset: s[0], 'stop-color': s[1] });
        if (i === 1 && !reduce) st.appendChild(el('animate', { attributeName: 'offset', values: '.1;.9;.1', dur: '3.2s', repeatCount: 'indefinite' }));
        g1.appendChild(st);
      });
      var g2 = el('linearGradient', { id: 'pp-gold-line', gradientUnits: 'userSpaceOnUse', x1: '0', y1: '0', x2: '0', y2: String(H) });
      [['0', '#C99A45'], ['.5', '#F3DDA0'], ['1', '#C99A45']].forEach(function (s, i) {
        var st = el('stop', { offset: s[0], 'stop-color': s[1] });
        if (i === 1 && !reduce) st.appendChild(el('animate', { attributeName: 'offset', values: '0;1;0', dur: '4s', repeatCount: 'indefinite' }));
        g2.appendChild(st);
      });
      defs.appendChild(g1); defs.appendChild(g2);
      var mask = el('mask', { id: 'pp-m-' + Math.random().toString(36).slice(2), maskUnits: 'userSpaceOnUse', x: '0', y: '0', width: String(W), height: String(H) });
      defs.appendChild(mask); svg.appendChild(defs);
      var amp = { rose: 22, arch: 14, wave: 30 }[style] || 0;
      var d = 'M' + cx + ' ' + ys[0];
      for (var i = 0; i < ys.length - 1; i++) {
        var y0 = ys[i], y1 = ys[i + 1], m = (y0 + y1) / 2, dir = i % 2 ? 1 : -1, h = (y1 - y0) / 2;
        if (amp) {
          d += ' C' + (cx + amp * dir) + ' ' + (y0 + h * .55) + ',' + (cx + amp * dir) + ' ' + (m - h * .25) + ',' + cx + ' ' + m;
          d += ' S' + (cx - amp * dir) + ' ' + (y1 - h * .55) + ',' + cx + ' ' + y1;
        } else d += ' L' + cx + ' ' + y1;
      }
      var group = el('g', { mask: 'url(#' + mask.id + ')' });
      if (style === 'star') {
        group.appendChild(el('path', { class: 'pp-path', d: 'M' + (cx - 3) + ' ' + ys[0] + ' V' + ys[ys.length - 1] }));
        group.appendChild(el('path', { class: 'pp-path', d: 'M' + (cx + 3) + ' ' + ys[0] + ' V' + ys[ys.length - 1] }));
      } else group.appendChild(el('path', { class: 'pp-path', d: d }));
      svg.appendChild(group);
      if (style === 'rose' && ys.length > 1) {
        // أوراق صغيرة على الغصن نفسه، بين كل نقطتين ورقتين بجهتين مختلفة
        var vine = group.querySelector('.pp-path'), vl = vine.getTotalLength(), seg = vl / (ys.length - 1);
        for (var k = 0; k < ys.length - 1; k++) {
          [.3, .7].forEach(function (f, j) {
            var at = vine.getPointAtLength(seg * (k + f)), s = (k + j) % 2 ? 1 : -1;
            group.appendChild(el('path', { class: 'pp-leaf', d: 'M' + at.x + ' ' + at.y + ' q' + (11 * s) + ' -10 ' + (20 * s) + ' -4 q' + (-9 * s) + ' 10 ' + (-20 * s) + ' 4Z' }));
          });
        }
      }
      var guide = el('path', { d: d, fill: 'none', stroke: '#fff', 'stroke-width': '40', 'stroke-linecap': 'round' });
      mask.appendChild(guide);
      var len = guide.getTotalLength();
      guide.setAttribute('stroke-dasharray', len + ' ' + len);
      var spark = root.querySelector('.pp-spark');
      root.__pp = { guide: guide, len: len, ys: ys, nodes: nodes, texts: texts, spark: spark, H: H, last: -1 };
      update(root);
    }
    function update(root) {
      var s = root.__pp; if (!s) return;
      var r = root.getBoundingClientRect(), vh = window.innerHeight || 800;
      var p = reduce ? 1 : Math.max(0, Math.min(1, (vh * .78 - r.top) / (s.H * .92)));
      s.guide.setAttribute('stroke-dashoffset', String(s.len * (1 - p)));
      var pt = s.guide.getPointAtLength(s.len * p);
      if (s.spark) {
        s.spark.style.transform = 'translate(' + pt.x + 'px,' + pt.y + 'px)';
        s.spark.classList.toggle('on', p > 0.01 && p < 0.995);
      }
      var reached = -1;
      s.ys.forEach(function (y, i) {
        var on = pt.y >= y - 6 || p >= 0.995;
        s.nodes[i].classList.toggle('on', on); s.texts[i].classList.toggle('on', on);
        if (on) reached = i;
      });
      if (reached !== s.last) {
        s.nodes.forEach(function (n, i) { n.classList.toggle('cur', i === reached); });
        s.last = reached;
      }
    }
    var ticking = false;
    function onScroll() { if (ticking) return; ticking = true; requestAnimationFrame(function () { ticking = false; roots.forEach(update); }); }
    function init() { roots.forEach(build); }
    if (document.readyState === 'complete') init(); else window.addEventListener('load', init);
    window.addEventListener('scroll', onScroll, { passive: true });
    window.addEventListener('resize', function () { roots.forEach(build); });
  })();
  </script>''';
}

// ---------------- أيقونات البرنامج: طقم واحد بنفس الخط والحجم ----------------
String _pIco(String d) =>
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">$d</svg>';

final _kProgramIcons = <ProgramIconKind, String>{
  ProgramIconKind.reception: _pIco('<path d="M5 21V10a7 7 0 0 1 14 0v11"/><path d="M3 21h18M9.5 21v-6a2.5 2.5 0 0 1 5 0v6"/>'),
  ProgramIconKind.zaffa: _pIco('<circle cx="9" cy="14.5" r="5.5"/><circle cx="15" cy="14.5" r="5.5"/><path d="m10.5 4.5 1.5-2 1.5 2-1.5 2Z"/>'),
  ProgramIconKind.dinner: _pIco('<circle cx="12" cy="12" r="5"/><path d="M3 4v5a1.5 1.5 0 0 0 3 0V4M4.5 9v11M21 4c-1.4 0-2.5 1.8-2.5 4.5S19.6 13 21 13m0-9v16"/>'),
  ProgramIconKind.cake: _pIco('<path d="M4 21h16M5 21v-6h14v6M7 15v-4h10v4M12 11V8"/><path d="M12 5.5c.8 0 1.2-.7 1-1.4L12 2.5l-1 1.6c-.2.7.2 1.4 1 1.4Z"/>'),
  ProgramIconKind.gifts: _pIco('<rect x="4" y="9" width="16" height="11" rx="1.5"/><path d="M3 9h18M12 9v11M12 9c-1.5-3-5-4.5-5-2s3 2 5 2c2 0 5 .5 5-2s-3.5-1-5 2"/>'),
  ProgramIconKind.coffee: _pIco('<path d="M5 10h11v4.5a4.5 4.5 0 0 1-4.5 4.5h-2A4.5 4.5 0 0 1 5 14.5Z"/><path d="M16 11h1.5a2.5 2.5 0 0 1 0 5H16M8.5 3.5c-.7.7-.7 1.6 0 2.5M12.5 3.5c-.7.7-.7 1.6 0 2.5M4 21h13"/>'),
  ProgramIconKind.speech: _pIco('<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M6 11a6 6 0 0 0 12 0M12 17v4M9 21h6"/>'),
  ProgramIconKind.shabka: _pIco('<circle cx="12" cy="15" r="6"/><path d="m12 9-2.5-2.5L11 4h2l1.5 2.5Z"/>'),
  ProgramIconKind.farewell: _pIco('<path d="M20 14.5A8 8 0 1 1 9.5 4a6.5 6.5 0 0 0 10.5 10.5Z"/><path d="M17 3.5v3M15.5 5h3"/>'),
  ProgramIconKind.prayer: _pIco('<path d="M3 21h18M6 21v-6.5a6 6 0 0 1 12 0V21M12 8.5V5.5M10.8 4h2.4M10 21v-3a2 2 0 0 1 4 0v3"/>'),
  ProgramIconKind.poetry: _pIco('<path d="M3 5.5C6 4.5 9 4.5 12 6.5c3-2 6-2 9-1V19c-3-1-6-1-9 1-3-2-6-2-9-1Z"/><path d="M12 6.5V20"/>'),
  ProgramIconKind.music: _pIco('<path d="M9 18V5l11-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="17" cy="16" r="3"/>'),
};

/// أيقونة الفقرة من اسمها، أو ماسة صغيرة لو ما عرفنا نوعها.
String _programIconSvg(String label) =>
    _kProgramIcons[programIconKind(label)] ?? _pIco('<path d="M12 6 18 12 12 18 6 12Z"/>');
