part of 'invitation_html_generator.dart';

/// -------- إطار كاميرا الضيف من غلاف الدعوة نفسها --------
/// مقاس ثابت 1080×1920: صورة الغلاف شفافة فوق الكاميرا (أوضح في الأطراف
/// وتبهت للنص)، والكتابة اللي على الغلاف (أسماء، تاريخ، أسطر، أحرف وصور
/// مضافة) تبقى في مكانها. لو الدعوة ما لها صورة غلاف أو ما تحمّلت، ترجع
/// الكاميرا لإطارها العادي.

/// شفافية الغلاف: قد إيش يبقى منه في الأطراف وفي النص.
const double _cameraCoverEdgeAlpha = .9;
const double _cameraCoverCentreAlpha = .2;

/// بيانات الغلاف لسكربت الكاميرا، أو 'null' لو ما فيه صورة غلاف.
String _cameraCoverConfig(InvitationDraft d) {
  final cover = (d.coverImagePath ?? '').trim();
  if (cover.isEmpty) return 'null';

  Map<String, Object?>? photo;
  if (d.photoCover) {
    final names = d.titleText.trim();
    final namesInOverlay = d.overlayElements
        .any((e) => e.type == OverlayElementType.text && e.text.trim() == names);
    photo = {
      'names': namesInOverlay ? '' : names,
      'namesSize': d.titleFontSize * 1.7,
      'date': d.eventDate == null ? '' : DateFormat('EEEE d MMMM yyyy', 'ar').format(d.eventDate!),
      'lines': d.photoCoverLines
          .map((l) => (l['text'] ?? '').trim())
          .where((t) => t.isNotEmpty)
          .take(3)
          .toList(),
    };
  }

  final json = jsonEncode({
    'src': cover,
    'edge': _cameraCoverEdgeAlpha,
    'centre': _cameraCoverCentreAlpha,
    'photo': photo,
  }).replaceAll('<', r'\u003c');
  final overlays = _overlayElementsJs(d.overlayElements).replaceAll('<', r'\x3c');
  return '{base:$json,overlays:$overlays}';
}

const String _cameraCoverJs = r'''
      // يرسم طبقة الغلاف (مرة وحدة) على canvas بمقاس 1080×1920. يرجّع null
      // لو الصورة ما تحمّلت أو المتصفح ما يسمح بحفظها مع الكاميرا.
      function azCameraCover(cover, C) {
        var W = 1080, H = 1920, base = cover.base;
        function load(src) {
          return new Promise(function (resolve) {
            var web = /^https?:/i.test(src), retried = false, img = new Image();
            if (web) img.crossOrigin = 'anonymous';
            img.onload = function () { resolve(img); };
            img.onerror = function () {
              // الصورة محفوظة بالمتصفح من غير إذن القراءة: نطلبها من جديد مرة وحدة.
              if (!web || retried) { resolve(null); return; }
              retried = true;
              img.src = src + (src.indexOf('?') < 0 ? '?' : '&') + 'azcam=1';
            };
            img.src = src;
          });
        }
        function fonts() {
          if (!document.fonts || !document.fonts.load) return Promise.resolve();
          var list = [C.namesFont, C.bodyFont].concat(cover.overlays.map(function (e) { return "'" + e.fontFamily + "'"; }));
          var sample = cover.overlays.map(function (e) { return e.text; }).join(' ') + ' أبجد';
          return Promise.all(list.map(function (f) { return document.fonts.load('700 48px ' + f, sample).catch(function () {}); }));
        }
        var images = cover.overlays.map(function (e) {
          var src = e.art || (e.type === 'image' ? e.image : null);
          return src ? load(src) : Promise.resolve(null);
        });
        return Promise.all([load(base.src), fonts()].concat(images)).then(function (r) {
          var art = r[0];
          if (!art) return null;
          var layer = document.createElement('canvas');
          layer.width = W; layer.height = H;
          var x = layer.getContext('2d');
          var s = Math.max(W / art.naturalWidth, H / art.naturalHeight);
          x.drawImage(art, (W - art.naturalWidth * s) / 2, (H - art.naturalHeight * s) / 2, art.naturalWidth * s, art.naturalHeight * s);
          if (base.photo) shade(x, 0.38);
          fade(x);
          if (base.photo) photoText(x, base.photo);
          cover.overlays.forEach(function (e, i) { overlay(x, e, r[2 + i]); });
          var written = base.photo || cover.overlays.length;
          if (!written) plainText(x);
          mark(x);
          x.getImageData(0, 0, 1, 1); // يرمي خطأ لو الـ canvas صار مقفول
          return layer;
        }).catch(function () { return null; });

        function shade(x, from) {
          var g = x.createLinearGradient(0, H * from, 0, H);
          g.addColorStop(0, 'rgba(0,0,0,0)'); g.addColorStop(0.39, 'rgba(0,0,0,.28)'); g.addColorStop(1, 'rgba(0,0,0,.62)');
          x.fillStyle = g; x.fillRect(0, H * from, W, H * (1 - from));
        }
        // الشفافية: قليلة في الأطراف وتزيد تدريجياً للنص.
        function fade(x) {
          x.save();
          x.globalCompositeOperation = 'destination-in';
          x.translate(W / 2, H * 0.47); x.scale(W / 2, H * 0.5);
          var g = x.createRadialGradient(0, 0, 0, 0, 0, 1);
          [0, 0.35, 0.48, 0.61, 0.74, 0.87, 1].forEach(function (stop) {
            var t = Math.max(0, (stop - 0.35) / 0.65);
            var a = base.centre + (base.edge - base.centre) * t * t * (3 - 2 * t);
            g.addColorStop(stop, 'rgba(0,0,0,' + a.toFixed(3) + ')');
          });
          x.fillStyle = g; x.fillRect(-3, -3, 6, 6);
          x.restore();
        }
        function wrap(x, text, max) {
          var out = [];
          String(text).split('\n').forEach(function (part) {
            var line = '';
            part.split(' ').forEach(function (word) {
              var next = line ? line + ' ' + word : word;
              if (line && x.measureText(next).width > max) { out.push(line); line = word; } else line = next;
            });
            out.push(line);
          });
          return out;
        }
        function setup(x) { x.textAlign = 'center'; x.textBaseline = 'middle'; x.direction = 'rtl'; }
        function glass(x, cy, w, h, radius, fill) {
          var l = (W - w) / 2, t = cy - h / 2, r = Math.min(radius, h / 2);
          x.beginPath();
          x.moveTo(l + r, t); x.arcTo(l + w, t, l + w, t + h, r); x.arcTo(l + w, t + h, l, t + h, r);
          x.arcTo(l, t + h, l, t, r); x.arcTo(l, t, l + w, t, r); x.closePath();
          x.fillStyle = fill; x.fill();
          x.lineWidth = 2; x.strokeStyle = 'rgba(255,255,255,.4)'; x.stroke();
        }
        // أسماء الغلاف بالصورة وتاريخه وأسطره، من تحت لفوق.
        function photoText(x, p) {
          x.save(); setup(x);
          var y = H - 110;
          for (var i = p.lines.length - 1; i >= 0; i--) {
            glass(x, y - 46, 880, 92, 46, 'rgba(255,255,255,.18)');
            x.fillStyle = '#fff'; x.font = '600 38px ' + C.bodyFont; x.fillText(p.lines[i], W / 2, y - 46, 820);
            y -= 116;
          }
          if (p.lines.length) y -= 24;
          if (p.date) {
            x.font = '700 36px ' + C.bodyFont;
            var w = Math.min(900, x.measureText(p.date).width + 96);
            glass(x, y - 38, w, 76, 38, 'rgba(0,0,0,.25)');
            x.fillStyle = '#fff'; x.fillText(p.date, W / 2, y - 38, w - 40);
            y -= 112;
          }
          if (p.names) {
            var size = Math.min(p.namesSize * 2.5, W * 0.19);
            x.font = '700 ' + size + 'px ' + C.namesFont; x.fillStyle = '#fff';
            x.shadowColor = 'rgba(0,0,0,.45)'; x.shadowBlur = 24; x.shadowOffsetY = 5;
            var rows = wrap(x, p.names, W - 130);
            for (var j = rows.length - 1; j >= 0; j--) { x.fillText(rows[j], W / 2, y - size * 0.6, W - 130); y -= size * 1.2; }
          }
          x.restore();
        }
        // العناصر المضافة فوق الغلاف: نفس موضعها ومقاسها في صفحة الدعوة.
        function overlay(x, e, img) {
          var k = W / 480, side = 0;
          x.save();
          x.globalAlpha = Math.max(0, Math.min(1, e.opacity));
          x.translate((e.x + 1) / 2 * W, (e.y + 1) / 2 * H);
          x.rotate(e.rot * Math.PI / 180);
          x.scale(e.flipH ? -1 : 1, e.flipV ? -1 : 1);
          if (e.shadow) { x.shadowColor = e.shadowColor; x.shadowBlur = e.shadowBlur * k; }
          if (e.art) {
            if (img) { side = e.artSide * k; x.drawImage(e.tint ? tinted(img, e.tint) : img, -side / 2, -side / 2, side, side); }
          } else if (e.type === 'text' || e.type === 'letters') {
            var size = e.fontSize * k;
            setup(x);
            x.font = "700 " + size + "px '" + e.fontFamily + "', 'Tajawal', sans-serif";
            x.fillStyle = e.color;
            // كتابة غامقة بلا ظل: هالة فاتحة خفيفة عشان تنقرأ فوق الصورة.
            var dark = !e.shadow && lum(e.color) < 0.45;
            if (dark) { x.shadowColor = 'rgba(255,248,235,.95)'; x.shadowBlur = 18; }
            var m = x.measureText('أبجد');
            var lh = m.fontBoundingBoxAscent ? m.fontBoundingBoxAscent + m.fontBoundingBoxDescent : size * 1.5;
            var rows = wrap(x, e.text, e.w * W);
            for (var pass = 0; pass < (dark ? 2 : 1); pass++) {
              rows.forEach(function (row, i) { x.fillText(row, 0, (i - (rows.length - 1) / 2) * lh); });
            }
          } else if (img) {
            var w = e.w * W, h = w * img.naturalHeight / img.naturalWidth;
            x.drawImage(img, -w / 2, -h / 2, w, h);
          }
          x.restore();
        }
        function lum(hex) {
          var n = parseInt(String(hex).slice(1), 16);
          return (0.299 * (n >> 16 & 255) + 0.587 * (n >> 8 & 255) + 0.114 * (n & 255)) / 255;
        }
        function tinted(img, color) {
          var c = document.createElement('canvas'); c.width = 480; c.height = 480;
          var g = c.getContext('2d');
          g.drawImage(img, 0, 0, 480, 480);
          g.globalCompositeOperation = 'multiply'; g.fillStyle = color; g.fillRect(0, 0, 480, 480);
          g.globalCompositeOperation = 'destination-in'; g.drawImage(img, 0, 0, 480, 480);
          return c;
        }
        // غلاف بدون أي كتابة: نكتب الأسماء والتاريخ والمكان تحت مثل أول.
        function plainText(x) {
          shade(x, 0.66);
          x.save(); setup(x); x.fillStyle = '#fff';
          x.shadowColor = 'rgba(0,0,0,.55)'; x.shadowBlur = 16;
          if (C.names) { x.font = '700 104px ' + C.namesFont; x.fillText(C.names, W / 2, H - 300, W - 160); }
          if (C.date) { x.font = '700 40px ' + C.bodyFont; x.fillText(C.date, W / 2, H - 196, W - 160); }
          if (C.venue) { x.font = '500 34px ' + C.bodyFont; x.fillText(C.venue, W / 2, H - 136, W - 160); }
          x.restore();
        }
        function mark(x) {
          x.save(); setup(x); x.fillStyle = 'rgba(255,255,255,.75)';
          x.shadowColor = 'rgba(0,0,0,.55)'; x.shadowBlur = 10;
          x.font = '600 26px ' + C.bodyFont; x.fillText('عزّامة', W / 2, H - 46);
          x.restore();
        }
      }
''';
