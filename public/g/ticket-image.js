/*
 * عزامة - رسم تذكرة الضيف كصورة PNG (بدون أي مكتبة إضافية).
 *
 * تُستخدم في /g/index.html: الضيف يحفظ التذكرة كصورة في جواله، ويفتحها
 * عند البوابة حتى لو ما فيه إنترنت. الباركود في الصورة هو نفس باركود
 * الصفحة (نفس الرمز)، مرسوم بالأسود على أبيض وبحجم كبير عشان يقرأه الحارس.
 *
 * AzzamahTicketImage.draw(makeCanvas, data, qr, icon) -> canvas
 *   makeCanvas(w, h): يرجّع canvas جديد بالمقاس المطلوب.
 *   data: { guestName, hosts, title, day, time, venue, countText }
 *   qr:   كائن من qrcode-generator بعد make().
 *   icon: صورة شعار عزامة (اختياري).
 */
(function (root) {
  'use strict';

  var C = {
    mulberry: '#8E2A6B', deep: '#4A1238', darkest: '#2E0B23', tint: '#F4E8F0',
    gold: '#F2C35B', gold2: '#FFD37A', page: '#F8F5F7', ink: '#2A1B24', muted: '#7A6573'
  };
  var FONT = 'Tajawal, "Segoe UI", Tahoma, "Geeza Pro", sans-serif';

  var W = 1080;          // عرض الصورة
  var OUT = 56;          // هامش حول البطاقة
  var CARD_X = OUT, CARD_W = W - OUT * 2;
  var PAD = 64;          // هامش داخل البطاقة
  var INNER = CARD_W - PAD * 2;
  var QR_BOX = 660;      // مربع الباركود الأبيض
  var FOOT = 124;        // من أسفل البطاقة لأسفل الصورة

  function font(weight, size) { return weight + ' ' + size + 'px ' + FONT; }

  function rrect(ctx, x, y, w, h, r) {
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.lineTo(x + w - r, y);
    ctx.arcTo(x + w, y, x + w, y + r, r);
    ctx.lineTo(x + w, y + h - r);
    ctx.arcTo(x + w, y + h, x + w - r, y + h, r);
    ctx.lineTo(x + r, y + h);
    ctx.arcTo(x, y + h, x, y + h - r, r);
    ctx.lineTo(x, y + r);
    ctx.arcTo(x, y, x + r, y, r);
    ctx.closePath();
  }

  // تقسيم النص لأسطر حسب العرض (كلمة كلمة)
  function wrap(ctx, text, maxW) {
    var words = String(text).replace(/\s+/g, ' ').trim().split(' ');
    var lines = [], cur = '';
    for (var i = 0; i < words.length; i++) {
      var test = cur ? cur + ' ' + words[i] : words[i];
      if (cur && ctx.measureText(test).width > maxW) { lines.push(cur); cur = words[i]; }
      else cur = test;
    }
    if (cur) lines.push(cur);
    return lines;
  }

  // يصغّر الخط لين يدخل النص في عدد أسطر محدد
  function fit(ctx, text, weight, sizes, maxW, maxLines) {
    var lines, size;
    for (var i = 0; i < sizes.length; i++) {
      size = sizes[i];
      ctx.font = font(weight, size);
      lines = wrap(ctx, text, maxW);
      if (lines.length <= maxLines) break;
    }
    return { size: size, lines: lines, weight: weight };
  }

  function calIcon(ctx, x, y, s, color) {
    ctx.save();
    ctx.strokeStyle = color; ctx.lineWidth = s * 0.09; ctx.lineCap = 'round';
    rrect(ctx, x + s * 0.12, y + s * 0.2, s * 0.76, s * 0.68, s * 0.13); ctx.stroke();
    ctx.beginPath();
    ctx.moveTo(x + s * 0.33, y + s * 0.1); ctx.lineTo(x + s * 0.33, y + s * 0.28);
    ctx.moveTo(x + s * 0.67, y + s * 0.1); ctx.lineTo(x + s * 0.67, y + s * 0.28);
    ctx.moveTo(x + s * 0.12, y + s * 0.42); ctx.lineTo(x + s * 0.88, y + s * 0.42);
    ctx.stroke();
    ctx.restore();
  }

  function pinIcon(ctx, x, y, s, color) {
    ctx.save();
    ctx.strokeStyle = color; ctx.lineWidth = s * 0.09; ctx.lineCap = 'round'; ctx.lineJoin = 'round';
    var cx = x + s / 2, cy = y + s * 0.4, r = s * 0.29;
    ctx.beginPath();
    ctx.moveTo(cx, y + s * 0.9);
    ctx.lineTo(cx - r * 0.86, cy + r * 0.5);
    ctx.arc(cx, cy, r, Math.PI * 0.833, Math.PI * 0.167, false);
    ctx.closePath();
    ctx.stroke();
    ctx.beginPath(); ctx.arc(cx, cy, s * 0.1, 0, Math.PI * 2); ctx.stroke();
    ctx.restore();
  }

  function bgGradient(ctx, h) {
    var g = ctx.createLinearGradient(0, 0, 0, h);
    g.addColorStop(0, '#6B1E52');
    g.addColorStop(0.45, C.deep);
    g.addColorStop(1, C.darkest);
    return g;
  }

  /*
   * يمر على التصميم كامل. لو draw=false يحسب الطول بس.
   * ترتيب الرسم من فوق لتحت، والنص من اليمين لليسار.
   */
  function paint(ctx, d, qr, icon, H, draw) {
    var y = OUT;
    var midX = W / 2;
    ctx.direction = 'rtl';
    ctx.textBaseline = 'alphabetic';

    function text(str, x, yy, f, color, align) {
      if (!draw) return;
      ctx.font = f; ctx.fillStyle = color; ctx.textAlign = align || 'center';
      ctx.fillText(str, x, yy);
    }

    if (draw) {
      ctx.fillStyle = bgGradient(ctx, H);
      ctx.fillRect(0, 0, W, H);
    }

    // ---- الشعار ----
    var brandH = 68;
    if (draw) {
      ctx.font = font(700, 40);
      var bw = ctx.measureText('عزامة').width;
      var total = bw + (icon ? brandH + 18 : 0);
      var startX = midX + total / 2; // نبدأ من اليمين
      if (icon) {
        try { ctx.drawImage(icon, startX - brandH, y, brandH, brandH); } catch (e) { /* نكمل بدون الشعار */ }
        startX -= brandH + 18;
      }
      text('عزامة', startX, y + brandH / 2 + 14, font(700, 40), C.gold, 'right');
    }
    y += brandH + 32;

    // ---- البطاقة ----
    var cardTop = y;
    var cardBottom = H - FOOT; // معروف في مرة الرسم (من مرة القياس)
    if (draw) {
      ctx.save();
      ctx.shadowColor = 'rgba(0,0,0,.35)'; ctx.shadowBlur = 50; ctx.shadowOffsetY = 18;
      ctx.fillStyle = '#fff';
      rrect(ctx, CARD_X, cardTop, CARD_W, cardBottom - cardTop, 44);
      ctx.fill();
      ctx.restore();
      ctx.save();
      rrect(ctx, CARD_X, cardTop, CARD_W, cardBottom - cardTop, 44);
      ctx.clip();
    }

    // رأس البطاقة: الترحيب واسم الضيف
    var nameFit = fit(ctx, d.guestName, 800, [78, 68, 58, 50, 44], INNER, 2);
    var nameLH = Math.round(nameFit.size * 1.3);
    var headH = 56 + 46 + 12 + nameFit.lines.length * nameLH + 12 + 48 + 64;
    if (draw) {
      var hg = ctx.createLinearGradient(CARD_X, cardTop, CARD_X + CARD_W * 0.6, cardTop + headH);
      hg.addColorStop(0, C.mulberry); hg.addColorStop(1, C.deep);
      ctx.fillStyle = hg;
      ctx.fillRect(CARD_X, cardTop, CARD_W, headH);
      // حافة مسننة مثل التذاكر
      ctx.fillStyle = '#fff';
      for (var sx = CARD_X + 20; sx < CARD_X + CARD_W; sx += 40) {
        ctx.beginPath(); ctx.arc(sx, cardTop + headH, 14, 0, Math.PI * 2); ctx.fill();
      }
    }
    y = cardTop + 56 + 36;
    text('أهلاً وسهلاً', midX, y, font(500, 34), 'rgba(255,255,255,.85)');
    y += 12;
    for (var i = 0; i < nameFit.lines.length; i++) {
      y += nameLH;
      text(nameFit.lines[i], midX, y - Math.round(nameFit.size * 0.22), font(800, nameFit.size), C.gold2);
    }
    y += 12 + 40;
    text('يسعدنا حضورك ويشرّفنا وجودك معنا', midX, y, font(400, 32), 'rgba(255,255,255,.92)');
    y = cardTop + headH + 64;

    // ---- أصحاب الدعوة والمناسبة ----
    function block(label, value, weight, sizes, color, maxLines) {
      y += 30;
      text(label, midX, y, font(500, 28), C.muted);
      var f = fit(ctx, value, weight, sizes, INNER, maxLines);
      var lh = Math.round(f.size * 1.45);
      y += 8;
      for (var k = 0; k < f.lines.length; k++) {
        y += lh;
        text(f.lines[k], midX, y - Math.round(f.size * 0.3), font(weight, f.size), color);
      }
      y += 26;
    }
    if (d.hosts) block('يتشرّف بدعوتك', d.hosts, 700, [42, 38, 34, 30], C.deep, 3);
    if (d.title) block('لحضور', d.title, 800, [52, 46, 40, 34], C.mulberry, 2);

    // ---- التاريخ والمكان ----
    function infoRow(kind, main, sub) {
      var iconS = 72, rowPad = 26, gap = 24;
      var textW = INNER - rowPad * 2 - iconS - gap;
      ctx.font = font(700, 34);
      var mainLines = wrap(ctx, main, textW).slice(0, 3);
      var h = rowPad * 2 + mainLines.length * 46 + (sub ? 44 : 0);
      h = Math.max(h, iconS + rowPad * 2);
      if (draw) {
        var rx = CARD_X + PAD;
        ctx.fillStyle = C.page;
        rrect(ctx, rx, y, INNER, h, 26); ctx.fill();
        var ix = rx + INNER - rowPad - iconS, iy = y + rowPad;
        ctx.fillStyle = C.tint;
        rrect(ctx, ix, iy, iconS, iconS, 20); ctx.fill();
        (kind === 'cal' ? calIcon : pinIcon)(ctx, ix + 16, iy + 16, iconS - 32, C.mulberry);
        // النص في منتصف الصف عمودياً
        var blockH = mainLines.length * 46 + (sub ? 44 : 0);
        var tx = ix - gap, ty = y + (h - blockH) / 2;
        for (var m = 0; m < mainLines.length; m++) {
          ty += 46;
          text(mainLines[m], tx, ty - 10, font(700, 34), C.ink, 'right');
        }
        if (sub) text(sub, tx, ty + 34, font(500, 30), C.muted, 'right');
      }
      y += h + 18;
    }
    y += 6;
    if (d.day) infoRow('cal', d.day, d.time ? ('الساعة ' + d.time) : null);
    if (d.venue) infoRow('pin', d.venue, null);

    // ---- خط القطع ----
    y += 22;
    if (draw) {
      ctx.save();
      ctx.strokeStyle = '#E3D3DD'; ctx.lineWidth = 4; ctx.setLineDash([16, 14]);
      ctx.beginPath(); ctx.moveTo(CARD_X + 44, y); ctx.lineTo(CARD_X + CARD_W - 44, y); ctx.stroke();
      ctx.restore();
      // دوائر القطع على الطرفين بلون الخلفية
      ctx.restore(); // نطلع من قص البطاقة
      ctx.fillStyle = bgGradient(ctx, H);
      ctx.beginPath(); ctx.arc(CARD_X, y, 26, 0, Math.PI * 2); ctx.fill();
      ctx.beginPath(); ctx.arc(CARD_X + CARD_W, y, 26, 0, Math.PI * 2); ctx.fill();
    }
    y += 48;

    // ---- الباركود ----
    var qx = midX - QR_BOX / 2;
    if (draw) {
      ctx.fillStyle = '#fff';
      rrect(ctx, qx, y, QR_BOX, QR_BOX, 36); ctx.fill();
      ctx.strokeStyle = C.tint; ctx.lineWidth = 5;
      rrect(ctx, qx + 2.5, y + 2.5, QR_BOX - 5, QR_BOX - 5, 34); ctx.stroke();
      var n = qr.getModuleCount();
      var quiet = 4; // منطقة بيضاء حول الباركود (مهمة للقارئ)
      var cell = Math.floor((QR_BOX - 24) / (n + quiet * 2));
      var size = cell * n;
      var ox = Math.round(midX - size / 2), oy = Math.round(y + (QR_BOX - size) / 2);
      ctx.fillStyle = '#000';
      for (var r = 0; r < n; r++) {
        for (var c = 0; c < n; c++) {
          if (qr.isDark(r, c)) ctx.fillRect(ox + c * cell, oy + r * cell, cell, cell);
        }
      }
    }
    y += QR_BOX + 52;
    text('أظهر هذا الباركود عند البوابة', midX, y, font(500, 32), C.muted);
    y += 34;

    if (d.countText) {
      ctx.font = font(700, 34);
      var pw = ctx.measureText(d.countText).width + 72, ph = 70;
      if (draw) {
        ctx.fillStyle = C.tint;
        rrect(ctx, midX - pw / 2, y, pw, ph, ph / 2); ctx.fill();
      }
      text(d.countText, midX, y + 47, font(700, 34), C.mulberry);
      y += ph;
    }
    y += 60;

    // ---- أسفل الصورة ----
    text('دعوات رقمية من عزامة', midX, y + 66, font(500, 28), 'rgba(255,255,255,.6)');
    return y + FOOT; // الطول الكامل للصورة
  }

  function draw(makeCanvas, data, qr, icon) {
    var probe = makeCanvas(10, 10).getContext('2d');
    var H = Math.ceil(paint(probe, data, qr, icon, 0, false)); // مرة قياس
    var canvas = makeCanvas(W, H);
    paint(canvas.getContext('2d'), data, qr, icon, H, true);   // مرة رسم
    return canvas;
  }

  var api = { draw: draw, width: W };
  root.AzzamahTicketImage = api;
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
})(typeof window !== 'undefined' ? window : this);
