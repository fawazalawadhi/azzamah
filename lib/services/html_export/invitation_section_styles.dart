part of 'invitation_html_generator.dart';

/// ============================================================
/// أشكال أقسام صفحة الدعوة (اللي يختارها صاحب الدعوة من المحرر).
///
/// قائمة الأشكال نفسها بـ lib/models/section_styles.dart. هنا الرسم الفعلي
/// لكل شكل غير الافتراضي، والـ CSS الخاص فيه. الشكل الافتراضي لكل قسم هو
/// نفس الرسم القديم بالملف الرئيسي بدون أي تغيير، فالدعوات القديمة تطلع
/// بنفس شكلها (ما عدا الأزرار العائمة: صار افتراضيها الشريط السفلي، لأن
/// العمود الجانبي القديم كان يغطي أزرار تأكيد الحضور).
///
/// كل معرّفات عناصر تأكيد الحضور (rsvp-choices/rsvp-form/...) ودوال
/// الـ JavaScript (__rsvpChoose/__rsvpSubmit/...) هي نفسها بكل الأشكال،
/// اللي يتغير هو الشكل فقط.
/// ============================================================

/// الأشكال المختارة لهذي الدعوة، بعد تطبيق حدود الباقة: الباقة اللي ما
/// تسمح باختيار الأشكال (البسيطة) تاخذ الافتراضي لكل شي.
class _Sty {
  final String welcome;
  final String venue;
  final String countdown;
  final String program;
  final String rules;
  final String rsvp;
  final String buttons;
  final bool emoji;

  const _Sty({
    required this.welcome,
    required this.venue,
    required this.countdown,
    required this.program,
    required this.rules,
    required this.rsvp,
    required this.buttons,
    required this.emoji,
  });

  factory _Sty.of(InvitationDraft draft, PlanLimits limits) {
    final allow = limits.allowSectionStyles;
    String s(String key) => draft.styleOf(key, allowChoice: allow);
    return _Sty(
      welcome: s(SectionStyles.welcome),
      venue: s(SectionStyles.venue),
      countdown: s(SectionStyles.countdown),
      program: s(SectionStyles.program),
      rules: s(SectionStyles.rules),
      rsvp: s(SectionStyles.rsvp),
      // الشريط تحت للزفاف وأعلى بس؛ البسيطة عمود جانبي (افتراضيها) أو زر واحد.
      buttons: SectionStyles.buttonsFor(draft.sectionStyles[SectionStyles.buttons], barAllowed: allow),
      // خيار الإيموجي انشال (شكلها ما كان أنيق): أي دعوة محفوظة عليه
      // تطلع بالأيقونات المرسومة بلون الدعوة.
      emoji: false,
    );
  }
}

/// أيقونة مرسومة بلون الدعوة. (الإيموجي انشالت من الصفحة كلها، وبقى
/// الوسيط [emoji] عشان ما تتغيّر أماكن الاستدعاء.)
String _ico(_Sty st, String svg, String emoji) => svg;

String _programIcon(_Sty st, String label) {
  return _programIconSvg(label);
}

/// أيقونة قاعدة من قواعد الحفل، من كلماتها. [no] = قاعدة منع (يمنع/ممنوع/
/// عدم/نرجو عدم) فتنرسم الأيقونة بخط مائل فوقها.
({String svg, String emoji, bool no}) _ruleIcon(String rule) {
  final k = ruleIconKind(rule);
  final svg = switch (k.kind) {
    RuleIconKind.smoking => _iconSmoke,
    RuleIconKind.photo => _iconCamera,
    RuleIconKind.phone => _iconPhone,
    RuleIconKind.children => _iconChild,
    RuleIconKind.dress => _iconDress,
    RuleIconKind.time => _iconClock,
    RuleIconKind.parking => _iconParking,
    RuleIconKind.general => _iconCheckCircle,
  };
  return (svg: svg, emoji: '', no: k.no);
}

// ---------------- الموعد والقاعة ----------------

String _venueActions(InvitationDraft draft, _Sty st) {
  final parts = <String>[];
  final mapUrl = (draft.locationMapUrl ?? '').trim();
  if (mapUrl.isNotEmpty) {
    parts.add('<a class="map-button va-fill" href="${_esc(mapUrl)}" target="_blank" rel="noopener">'
        '${_ico(st, _iconMap, '🗺️')} الخريطة</a>');
  }
  if (draft.eventDate != null) {
    parts.add(_addToCalendarButton(draft));
  }
  if (parts.isEmpty) return '';
  return '<div class="venue-actions">${parts.join()}</div>';
}

String _venueNote(InvitationDraft draft) {
  final note = (draft.venueSectionNoteText ?? '').trim();
  return note.isEmpty ? '' : '<div class="venue-note">${_esc(note)}</div>';
}

String _venueTicket(InvitationDraft draft, _Sty st) {
  final date = draft.eventDate!;
  final venue = (draft.locationText ?? '').trim();
  final cells = <String>[
    '<div class="vt-cell">${_ico(st, _iconClock, '🕗')}<div><div class="vt-l">الوقت</div>'
        '<div class="vt-v">${_esc(DateFormat('hh:mm a', 'ar').format(date))}</div></div></div>',
    if (venue.isNotEmpty)
      '<div class="vt-cell">${_ico(st, _iconLocation, '📍')}<div><div class="vt-l">القاعة</div>'
          '<div class="vt-v">${_esc(venue)}</div></div></div>',
  ];
  return '${_venueNote(draft)}'
      '<div class="venue-ticket">'
      '<div class="vt-top">'
      '<div class="vt-dayname">${_esc(DateFormat('EEEE', 'ar').format(date))}</div>'
      '<div class="vt-day">${_esc(DateFormat('d', 'ar').format(date))}</div>'
      '<div class="vt-month">${_esc(DateFormat('MMMM yyyy', 'ar').format(date))}</div>'
      '</div>'
      '<div class="vt-perf"></div>'
      '<div class="vt-bottom">${cells.join()}</div>'
      '</div>'
      '${_venueActions(draft, st)}';
}

String _venueTiles(InvitationDraft draft, _Sty st) {
  final date = draft.eventDate!;
  final venue = (draft.locationText ?? '').trim();
  String tile(String icon, String emoji, String label, String value) =>
      '<div class="vtl-tile">${_ico(st, icon, emoji)}<div class="vtl-l">$label</div><div class="vtl-v">${_esc(value)}</div></div>';
  final tiles = [
    tile(_iconCalendar, '📅', 'اليوم', DateFormat('EEEE', 'ar').format(date)),
    tile(_iconCalendar, '🗓️', 'التاريخ', DateFormat('d MMMM', 'ar').format(date)),
    tile(_iconClock, '🕗', 'الوقت', DateFormat('hh:mm a', 'ar').format(date)),
  ].join();
  final place = venue.isEmpty
      ? ''
      : '<div class="vtl-place"><div class="vtl-pin">${_ico(st, _iconLocation, '📍')}</div>'
          '<div class="vtl-pill">${_esc(venue)}</div></div>';
  return '${_venueNote(draft)}<div class="vtl-grid">$tiles</div>$place${_venueActions(draft, st)}';
}

// ---------------- العد التنازلي ----------------

String _countdownRings() {
  String ring(String id, String label) => '''
      <div class="cdr-unit">
        <svg viewBox="0 0 80 80" class="cdr-svg"><circle class="cdr-bg" cx="40" cy="40" r="32"/><circle class="cdr-fg" id="cd-r-$id" cx="40" cy="40" r="32"/></svg>
        <div class="cdr-val" id="cd-$id">—</div>
        <div class="unit-label">$label</div>
      </div>''';
  return '''
  <div class="countdown">
    <div class="countdown-title">الوقت المتبقي حتى نلتقي</div>
    <div class="cdr-units">
${ring('days', 'يوم')}${ring('hours', 'ساعة')}${ring('minutes', 'دقيقة')}${ring('seconds', 'ثانية')}
    </div>
  </div>''';
}

String _countdownDigits(InvitationDraft draft) {
  String unit(String id, String label) =>
      '<div class="cdd-unit"><div class="cdd-val" id="cd-$id">—</div><div class="unit-label">$label</div></div>';
  return '''
  <div class="countdown">
    <div class="countdown-title">الوقت المتبقي حتى نلتقي</div>
    <div class="cdd-row">${unit('days', 'يوم')}<span class="cdd-sep">:</span>${unit('hours', 'ساعة')}<span class="cdd-sep">:</span>${unit('minutes', 'دقيقة')}<span class="cdd-sep">:</span>${unit('seconds', 'ثانية')}</div>
    <div class="cdd-date">${_esc(DateFormat('EEEE d MMMM yyyy', 'ar').format(draft.eventDate!))}</div>
  </div>''';
}

// ---------------- برنامج الحفل ----------------

String _programRail(List<ProgramItem> items, _Sty st) {
  final rows = items.map((it) => '''
    <div class="pr-row">
      <div class="pr-time">${_esc(it.time)}</div>
      <div class="pr-node">${_programIcon(st, it.label)}</div>
      <div class="pr-label">${_esc(it.label)}</div>
    </div>''').join();
  return '<div class="program-rail">$rows</div>';
}

String _programCards(List<ProgramItem> items, _Sty st) {
  final cards = items.map((it) => '''
    <div class="pc-card">
      <div class="pc-icon">${_programIcon(st, it.label)}</div>
      ${it.time.trim().isEmpty ? '' : '<div class="pc-time">${_esc(it.time)}</div>'}
      <div class="pc-label">${_esc(it.label)}</div>
    </div>''').join();
  final hint = items.length > 1 ? '<div class="pc-hint">اسحب لتشوف باقي الفقرات</div>' : '';
  return '<div class="program-cards"><div class="pc-track">$cards</div>$hint</div>';
}

String _programAgenda(List<ProgramItem> items, _Sty st) {
  final rows = items.map((it) => '''
    <div class="pa-row">
      <div class="pa-icon">${_programIcon(st, it.label)}</div>
      <div class="pa-label">${_esc(it.label)}</div>
      <div class="pa-time">${_esc(it.time)}</div>
    </div>''').join();
  return '<div class="program-agenda">$rows</div>';
}

// ---------------- قواعد الحفل ----------------

String _rulesGrid(List<String> rules, _Sty st) {
  final items = rules.map((r) {
    final ic = _ruleIcon(r);
    return '<div class="rg-item${ic.no ? ' no' : ''}"><div class="rg-icon">${ic.no ? _noIcon(ic.svg) : ic.svg}</div>'
        '<div class="rg-text">${_esc(r)}</div></div>';
  }).join();
  return '<div class="rules-grid">$items</div>';
}

// ---------------- تأكيد الحضور ----------------

/// محتوى زرّي سأحضر/أعتذر حسب الشكل. نفس الأزرار (.rsvp-choice +
/// data-value + __rsvpChoose) بكل الأشكال.
({String yes, String no}) _rsvpChoiceContent(_Sty st) {
  switch (st.rsvp) {
    case 'cards':
      return (
        yes: '<span class="rc-emoji">$_iconRsvpYes</span><span class="rc-t">سأحضر</span><span class="rc-s">بكون معكم</span>',
        no: '<span class="rc-emoji">$_iconRsvpNo</span><span class="rc-t">أعتذر</span><span class="rc-s">ما أقدر أحضر</span>',
      );
    case 'wide':
      return (
        yes: '$_iconRsvpYes<span>سأحضر بإذن الله</span>',
        no: '$_iconRsvpNo<span>أعتذر عن الحضور</span>',
      );
    case 'question':
      return (yes: '<span>ايوه، بحضر</span>', no: '<span>ما أقدر</span>');
    default:
      return (
        yes: '$_iconRsvpYes<span>سأحضر</span>',
        no: '$_iconRsvpNo<span>أعتذر</span>',
      );
  }
}

// ---------------- الأزرار الثابتة (واتساب/الهدايا/PDF) ----------------

String _floatingBar(
  InvitationDraft draft,
  _Sty st, {
  required bool hasWhatsapp,
  required bool hasGifts,
  required bool hasPdf,
  required bool hasRsvp,
  bool hasCamera = false,
}) {
  final items = <String>[];
  String item(String cls, String onclick, String icon, String label) =>
      '<button type="button" class="fb-item $cls" onclick="$onclick"><span class="fb-ic">$icon</span><span class="fb-label">$label</span></button>';
  final rsvpItem = hasRsvp
      ? item('fb-rsvp', "var r=document.getElementById('rsvp');if(r)r.scrollIntoView({behavior:'smooth',block:'start'});",
          _ico(st, _iconCheckCircle, '✅'), 'الحضور')
      : null;
  final cameraItem = hasCamera ? item('fb-camera', '__openCamera()', _iconCamera, 'صورة') : null;
  if (rsvpItem != null) items.add(rsvpItem);
  if (hasWhatsapp) {
    final digits = draft.whatsappNumber!.replaceAll(RegExp(r'[^0-9]'), '');
    items.add('<a class="fb-item fb-whatsapp" href="https://wa.me/$digits" target="_blank" rel="noopener">'
        '<span class="fb-ic">$_iconWhatsappLine</span><span class="fb-label">واتساب</span></a>');
  }
  if (hasGifts) items.add(item('fb-gifts', '__openGifts()', _ico(st, _iconGift, '🎁'), 'الهدايا'));
  if (hasPdf) items.add(item('fb-pdf', '__printPdf()', _ico(st, _iconPdf, '📄'), 'PDF'));

  if (st.buttons == 'single') {
    if (cameraItem != null) items.add(cameraItem);
    return '<div class="fab-container fab-single" id="fab-single">'
        '<div class="fs-menu">${items.join()}</div>'
        '<button type="button" class="fs-toggle" aria-label="خيارات" '
        'onclick="document.getElementById(\'fab-single\').classList.toggle(\'open\')">$_iconPlus</button>'
        '</div>';
  }
  // الشريط بلون القالب: زر بارز ذهبي بالنص، الكاميرا لو موجودة وإلا الحضور.
  var hero = cameraItem;
  if (hero == null && rsvpItem != null) {
    items.remove(rsvpItem);
    hero = rsvpItem;
  }
  if (hero != null) {
    items.insert((items.length + 1) ~/ 2, hero.replaceFirst('class="fb-item ', 'class="fb-item fb-hero '));
  }
  return '<div class="fab-container fab-bar">${items.join()}</div>';
}

// ---------------- CSS الأشكال ----------------

String _sectionStylesCss(InvitationDraft draft) {
  final body = _cssFontStack(draft.bodyFontFamily);
  final titles = _cssFontStack(draft.titlesFontFamily);
  final a06 = _accentRgba(draft.primaryColorValue, 0.06);
  final a10 = _accentRgba(draft.primaryColorValue, 0.10);
  final a25 = _accentRgba(draft.primaryColorValue, 0.25);
  final a35 = _accentRgba(draft.primaryColorValue, 0.35);
  final d14 = _accentRgba(draft.accentDetailColorValue, 0.14);
  final d35 = _accentRgba(draft.accentDetailColorValue, 0.35);
  final d60 = _accentRgba(draft.accentDetailColorValue, 0.6);
  return '''
    /* -------- أشكال الأقسام (invitation_section_styles.dart) -------- */
    .emo { display: inline-flex; align-items: center; justify-content: center; font-size: 1.15em; line-height: 1; font-style: normal; }

    /* الترحيب: مزخرف */
    .section-shell.sty-framed {
      border: 1.5px solid $d60;
      border-radius: 18px;
      outline: 1px solid $d35;
      outline-offset: -8px;
      padding-top: 30px; padding-bottom: 30px;
    }
    .sty-framed .orn { color: var(--accent2); font-size: 14px; letter-spacing: 10px; display: flex; align-items: center; justify-content: center; gap: 10px; }
    .sty-framed .orn::before, .sty-framed .orn::after { content: ""; height: 1px; width: 46px; background: $d60; }

    /* الموعد والقاعة: أزرار الخريطة والتقويم جنب بعض */
    .venue-actions { display: flex; gap: 10px; width: 100%; }
    .venue-actions .map-button { flex: 1; min-width: 0; margin-top: 0; min-height: 46px; padding: 10px 8px; gap: 6px; font-size: 13.5px; }
    .venue-actions .va-fill { background: var(--accent); color: #fff; border-color: var(--accent); }
    .map-button .emo { font-size: 17px; }

    /* الموعد والقاعة: تذكرة */
    .venue-ticket { width: 100%; border-radius: 20px; overflow: hidden; background: rgba(255,255,255,.6); border: 1px solid $a25; }
    .vt-top { padding: 18px 12px 14px; background: linear-gradient(160deg, var(--accent), var(--accent2)); color: #fff; }
    .vt-dayname { font-family: $titles; font-size: 15px; font-weight: 700; opacity: .9; }
    .vt-day { font-family: $titles; font-size: 54px; font-weight: 800; line-height: 1.1; }
    .vt-month { font-size: 14px; font-weight: 600; opacity: .9; }
    .vt-perf { height: 0; border-top: 2px dashed $a35; margin: 0 14px; position: relative; }
    .vt-bottom { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; padding: 14px; text-align: right; }
    .vt-cell { display: flex; align-items: center; gap: 8px; min-width: 0; }
    .vt-cell > svg, .vt-cell > .emo { flex: none; width: 20px; height: 20px; color: var(--accent2); }
    .vt-l { font-size: 11px; color: var(--muted); font-weight: 600; }
    .vt-v { font-size: 14px; font-weight: 700; color: var(--text); overflow-wrap: anywhere; }

    /* الموعد والقاعة: مربعات */
    .vtl-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 8px; width: 100%; }
    .vtl-tile { padding: 12px 6px; border-radius: 16px; background: $a06; border: 1px solid $a25; display: flex; flex-direction: column; align-items: center; gap: 4px; }
    .vtl-tile > svg, .vtl-tile > .emo { width: 22px; height: 22px; color: var(--accent2); }
    .vtl-l { font-size: 11px; color: var(--muted); font-weight: 600; }
    .vtl-v { font-size: 13.5px; font-weight: 700; color: var(--text); }
    .vtl-place {
      position: relative; width: 100%; height: 120px; border-radius: 18px; overflow: hidden;
      background:
        repeating-linear-gradient(0deg, transparent 0 22px, $a10 22px 23px),
        repeating-linear-gradient(90deg, transparent 0 22px, $a10 22px 23px),
        linear-gradient(160deg, $a06, $d14);
      display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 8px;
      border: 1px solid $a25;
    }
    .vtl-pin { width: 40px; height: 40px; border-radius: 999px; background: var(--accent); color: #fff; display: flex; align-items: center; justify-content: center; box-shadow: 0 6px 16px $a35; }
    .vtl-pin svg { width: 22px; height: 22px; }
    .vtl-pill { padding: 6px 14px; border-radius: 999px; background: rgba(255,255,255,.85); font-size: 13.5px; font-weight: 700; color: var(--text); max-width: 90%; }

    /* العد التنازلي: حلقات */
    .cdr-units { display: flex; justify-content: space-evenly; gap: 6px; }
    .cdr-unit { position: relative; width: 70px; display: flex; flex-direction: column; align-items: center; gap: 4px; }
    .cdr-svg { width: 70px; height: 70px; transform: rotate(-90deg); }
    .cdr-bg, .cdr-fg { fill: none; stroke-width: 6; }
    .cdr-bg { stroke: $d14; }
    .cdr-fg { stroke: var(--accent2); stroke-linecap: round; stroke-dasharray: 201.06; stroke-dashoffset: 201.06; transition: stroke-dashoffset .6s ease; }
    .cdr-val { position: absolute; top: 0; height: 70px; width: 70px; display: flex; align-items: center; justify-content: center; font-family: $body; font-size: 19px; font-weight: 800; color: var(--accent2); }

    /* العد التنازلي: أرقام كبيرة */
    .cdd-row { display: flex; align-items: flex-start; justify-content: center; gap: 4px; direction: ltr; }
    .cdd-unit { display: flex; flex-direction: column; align-items: center; min-width: 52px; }
    .cdd-val { font-family: $titles; font-size: 40px; font-weight: 800; line-height: 1.1; color: var(--accent2); }
    .cdd-sep { font-size: 32px; font-weight: 700; color: $d60; line-height: 1.2; }
    .cdd-date { margin-top: 12px; font-size: 13.5px; font-weight: 600; color: var(--muted); }

    /* البرنامج: قائمة بالوقت */
    .program-rail { position: relative; width: 100%; display: flex; flex-direction: column; gap: 14px; text-align: right; }
    .program-rail::before { content: ""; position: absolute; top: 20px; bottom: 20px; right: 92px; width: 2px; background: $d35; }
    .pr-row { position: relative; display: flex; align-items: center; gap: 12px; }
    .pr-time { flex: none; width: 70px; font-size: 13px; font-weight: 700; color: var(--accent2); text-align: left; }
    .pr-node { flex: none; width: 40px; height: 40px; border-radius: 999px; background: var(--bg); border: 2px solid var(--accent2); color: var(--accent2); display: flex; align-items: center; justify-content: center; z-index: 1; }
    .pr-node svg { width: 20px; height: 20px; }
    .pr-label { flex: 1; min-width: 0; font-size: 14.5px; font-weight: 600; color: var(--text); }

    /* البرنامج: بطاقات تتقلب */
    .program-cards { width: calc(100% + 48px); margin-left: -24px; margin-right: -24px; }
    .pc-track { display: flex; gap: 12px; overflow-x: auto; scroll-snap-type: x mandatory; padding: 4px 24px 8px; scrollbar-width: none; -webkit-overflow-scrolling: touch; }
    .pc-track::-webkit-scrollbar { display: none; }
    .pc-card { flex: 0 0 62%; scroll-snap-align: center; padding: 20px 14px; border-radius: 20px; background: rgba(255,255,255,.6); border: 1px solid $a25; display: flex; flex-direction: column; align-items: center; gap: 8px; }
    .pc-icon { width: 56px; height: 56px; border-radius: 999px; background: $d14; color: var(--accent2); display: flex; align-items: center; justify-content: center; font-size: 28px; }
    .pc-icon svg { width: 28px; height: 28px; }
    .pc-time { font-size: 13px; font-weight: 700; color: var(--accent2); }
    .pc-label { font-size: 15px; font-weight: 700; color: var(--text); }
    .pc-hint { font-size: 11.5px; color: var(--muted); margin-top: 4px; }

    /* البرنامج: مختصر */
    .program-agenda { width: 100%; display: flex; flex-direction: column; gap: 8px; text-align: right; }
    .pa-row { display: flex; align-items: center; gap: 12px; padding: 8px 10px; border-radius: 14px; background: $a06; }
    .pa-icon { flex: none; width: 44px; height: 44px; border-radius: 12px; background: linear-gradient(150deg, var(--accent), var(--accent2)); color: #fff; display: flex; align-items: center; justify-content: center; font-size: 22px; }
    .pa-icon svg { width: 22px; height: 22px; }
    .pa-label { flex: 1; min-width: 0; font-size: 14.5px; font-weight: 600; color: var(--text); }
    .pa-time { flex: none; font-size: 13px; font-weight: 700; color: var(--accent2); }

    /* القواعد: مربعات بأيقونات */
    .rules-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; width: 100%; }
    .rg-item { padding: 14px 8px; border-radius: 16px; background: $a06; border: 1px solid $a25; display: flex; flex-direction: column; align-items: center; gap: 8px; }
    .rg-icon { position: relative; width: 44px; height: 44px; border-radius: 999px; background: $d14; color: var(--accent2); display: flex; align-items: center; justify-content: center; font-size: 22px; }
    .rg-icon svg { width: 22px; height: 22px; }
    .rg-icon svg.no-ic { width: 28px; height: 28px; }
    /* قاعدة منع: شارة حمراء صغيرة بزاوية الدائرة، ما تلمس الأيقونة */
    .rg-text { font-size: 13px; line-height: 1.5; font-weight: 600; color: var(--text); }
    .section-shell > .timeline + .rules-grid,
    .section-shell > .program-rail + .rules-list, .section-shell > .program-rail + .rules-grid,
    .section-shell > .program-cards + .rules-list, .section-shell > .program-cards + .rules-grid,
    .section-shell > .program-agenda + .rules-list, .section-shell > .program-agenda + .rules-grid { margin-top: 24px; }

    /* تأكيد الحضور: كل الأشكال */
    .rsvp-choice { min-height: 64px; }
    .rsvp-choice .emo { font-size: 24px; }
    .rsvp-field { font-size: 16px; }

    /* تأكيد الحضور: بطاقتين كبار */
    .rsvp-s-cards .rsvp-choice { max-width: none; min-height: 128px; border-radius: 22px; background: rgba(255,255,255,.75); border: 1.5px solid $a25; justify-content: center; gap: 4px; }
    .rsvp-s-cards .rc-emoji { display: inline-flex; line-height: 1; margin-bottom: 4px; }
    .rsvp-s-cards .rc-emoji svg { width: 40px; height: 40px; color: currentColor; }
    .rsvp-s-cards .rsvp-choice[data-value="yes"] { background: $a10; border-color: $a35; }
    .rsvp-s-cards .rsvp-choice[data-value="no"] { color: var(--accent); background: $a06; border-color: $a25; }
    .rsvp-s-cards .rc-t { font-size: 16px; font-weight: 800; }
    .rsvp-s-cards .rc-s { font-size: 12px; font-weight: 600; color: var(--muted); }
    .rsvp-s-cards .rsvp-choice[data-value="yes"].active { background: var(--accent); color: ${_onColor(draft.primaryColorValue)}; border-color: var(--accent); }
    .rsvp-s-cards .rsvp-choice[data-value="yes"].active .rc-s { color: inherit; opacity: .85; }
    .rsvp-s-cards .rsvp-choice[data-value="no"].active { background: $a10; border-color: var(--accent); }

    /* تأكيد الحضور: زرين عريضة */
    .rsvp-s-wide .rsvp-choices { flex-direction: column; align-items: stretch; }
    .rsvp-s-wide .rsvp-choice { max-width: none; min-height: 56px; flex-direction: row; justify-content: center; gap: 8px; border-radius: 999px; font-size: 15.5px; }
    .rsvp-s-wide .rsvp-choice[data-value="yes"] { background: linear-gradient(135deg, var(--accent), var(--accent2)); color: ${_onColor(draft.primaryColorValue)}; border: none; box-shadow: 0 8px 20px $a35; }
    .rsvp-s-wide .rsvp-choice[data-value="no"] { min-height: 48px; background: transparent; border: 1.5px solid $a35; }
    .rsvp-s-wide .rsvp-choice.active { outline: 3px solid $a25; outline-offset: 2px; }

    /* تأكيد الحضور: سؤال */
    .rsvp-q { font-family: ${_cssFontStack(draft.namesFontFamily)}; font-size: 26px; color: var(--accent); line-height: 1.4; }
    .rsvp-s-question .rsvp-choices { gap: 0; padding: 5px; border-radius: 999px; background: $a10; border: 1px solid $a25; }
    .rsvp-s-question .rsvp-choice { max-width: none; min-height: 50px; border: none; border-radius: 999px; background: transparent; font-size: 15px; transition: background .25s, color .25s; }
    .rsvp-s-question .rsvp-choice.active { background: var(--accent); color: #fff; box-shadow: 0 4px 12px $a35; }
    .rsvp-s-question .rsvp-choice.active { color: ${_onColor(draft.primaryColorValue)}; }
    .rsvp-s-question .rsvp-choice[data-value="no"].active { background: $a25; color: var(--accent); box-shadow: none; }

    .rsvp-s-cards .rsvp-submit, .rsvp-s-wide .rsvp-submit, .rsvp-s-question .rsvp-submit { min-height: 52px; border-radius: 999px; font-size: 16px; }

    /* الأزرار الثابتة: شريط بلون القالب عائم بعرض الشاشة، أيقونات بيضاء بنص
       صغير، وبالنص زر ذهبي بارز (الكاميرا، أو الحضور لو ما فيه كاميرا). */
    .fab-container.fab-bar {
      left: 12px; right: 12px; bottom: calc(12px + env(safe-area-inset-bottom, 0px));
      flex-direction: row; align-items: center; justify-content: space-around; gap: 2px; padding: 6px 6px;
      min-height: 66px; border-radius: 26px;
      background-color: var(--accent);
      background-image: linear-gradient(135deg, rgba(255,255,255,.10), rgba(0,0,0,.28));
      border: 1px solid rgba(255,255,255,.14);
      box-shadow: 0 18px 36px -12px $a35, 0 4px 10px rgba(0,0,0,.12), inset 0 1px 0 rgba(255,255,255,.16);
      max-width: 520px; margin: 0 auto;
    }
    .fb-item {
      display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px;
      flex: 1 1 0; min-width: 0; max-width: 76px; min-height: 52px; padding: 4px 2px; border-radius: 18px;
      border: none; background: transparent; color: rgba(255,255,255,.9);
      font-family: $body; font-size: 10.5px; font-weight: 600; line-height: 1.1; white-space: nowrap;
      text-decoration: none; cursor: pointer;
      -webkit-tap-highlight-color: transparent; transition: transform .15s ease, background .2s ease;
    }
    .fb-item:active { transform: scale(.94); background: rgba(255,255,255,.12); }
    .fb-item:focus-visible { outline: 2px solid #fff; outline-offset: 2px; }
    .fb-item .fb-ic { display: flex; align-items: center; justify-content: center; }
    .fb-item svg { width: 22px; height: 22px; }
    .fab-bar .fb-hero { flex: none; max-width: none; width: 76px; margin-top: -40px; gap: 5px; color: #fff; font-weight: 700; }
    .fab-bar .fb-hero:active { background: transparent; }
    .fab-bar .fb-hero .fb-ic {
      width: 64px; height: 64px; border-radius: 999px; color: ${_onGold(draft)};
      background: linear-gradient(145deg, #F6DFA0, #CFA34E 55%, #B9893A);
      border: 4px solid var(--bg); box-shadow: 0 10px 22px -6px rgba(0,0,0,.35), inset 0 1px 0 rgba(255,255,255,.5);
      position: relative; overflow: hidden;
    }
    .fab-bar .fb-hero .fb-ic::after { content: ""; position: absolute; top: -20%; bottom: -20%; width: 40%; left: -60%;
      background: linear-gradient(100deg, transparent, rgba(255,255,255,.55), transparent); transform: skewX(-18deg);
      animation: fbShine 4.5s ease-in-out 1.5s infinite; }
    @keyframes fbShine { 0%, 70% { left: -60%; } 100% { left: 130%; } }
    .fab-bar .fb-hero svg { width: 28px; height: 28px; position: relative; z-index: 1; }
    @media (prefers-reduced-motion: reduce) { .fb-item { transition: none; } .fab-bar .fb-hero .fb-ic::after { animation: none; } }
    body.has-fab-bar .page-end { padding-bottom: calc(124px + env(safe-area-inset-bottom, 0px)); }
    body.has-fab-single .page-end { padding-bottom: calc(86px + env(safe-area-inset-bottom, 0px)); }
    body.has-fab-col .page-end { padding-bottom: calc(64px + env(safe-area-inset-bottom, 0px)); }

    /* الأزرار الثابتة: زر واحد */
    .fab-container.fab-single { left: 16px; bottom: 18px; align-items: flex-start; gap: 10px; }
    .fs-toggle { width: 56px; height: 56px; border-radius: 999px; border: none; background: var(--accent); color: #fff; box-shadow: 0 8px 22px $a35; display: flex; align-items: center; justify-content: center; cursor: pointer; transition: transform .25s; }
    .fs-toggle svg { width: 26px; height: 26px; }
    .fab-single.open .fs-toggle { transform: rotate(45deg); }
    .fs-menu { display: none; flex-direction: column; gap: 8px; }
    .fab-single.open .fs-menu { display: flex; }
    .fs-menu .fb-item { flex: none; max-width: none; flex-direction: row; gap: 8px; min-height: 44px; padding: 6px 16px 6px 12px; background: rgba(255,255,255,.92); box-shadow: 0 4px 14px rgba(0,0,0,.15); font-size: 13px; color: var(--accent); }
    .fs-menu .fb-rsvp { background: var(--accent); color: #fff; }
    .fs-menu .fb-item .fb-ic { width: 26px; height: 26px; background: transparent; }

    @media print {
      .fab-bar, .fab-single { display: none !important; }
      .pc-track { flex-wrap: wrap; overflow: visible; }
      body.has-fab-bar .page-end, body.has-fab-single .page-end, body.has-fab-col .page-end { padding-bottom: 16px; }
    }
''';
}

const String _iconSmoke =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<rect x="2" y="14" width="16" height="4" rx="1"/><path d="M21 14v4M18 3c0 2-2 2-2 4s2 2 2 4"/></svg>';
const String _iconPhone =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<rect x="6" y="2" width="12" height="20" rx="2"/><path d="M11 18h2"/></svg>';
const String _iconChild =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<circle cx="12" cy="6" r="3"/><path d="M8 22v-6l-2-4h12l-2 4v6M10 22h4"/></svg>';
const String _iconDress =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    '<path d="M9 2h6l-1 5 4 15H6l4-15Z"/></svg>';
const String _iconPlus =
    '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg>';
