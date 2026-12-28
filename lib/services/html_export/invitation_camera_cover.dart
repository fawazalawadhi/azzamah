part of 'invitation_html_generator.dart';

/// -------- إطار كاميرا الضيف --------
/// مقاس ثابت 1080×1920: من غلاف الدعوة تظهر الزاويتين العلويتين فقط، والنص
/// مكشوف بالكامل للكاميرا، وتحت تدرّج أسود عليه الكتابة (الأسماء، التاريخ،
/// والمكان أو أسطر الغلاف بالصورة). لو الدعوة ما لها صورة غلاف أو ما
/// تحمّلت، يطلع نفس الإطار بدون الزوايا.

/// حجم كل زاوية من الغلاف كنسبة من عرض وطول الصورة.
const double _cameraCornerWidth = .40;
const double _cameraCornerHeight = .22;

/// صورة الغلاف والأسطر اللي تنكتب تحت التاريخ.
String _cameraCoverConfig(InvitationDraft d) {
  var lines = <String>[
    if (d.photoCover)
      ...d.photoCoverLines.map((l) => (l['text'] ?? '').trim()).where((t) => t.isNotEmpty).take(3),
  ];
  final venue = (d.locationText ?? '').trim();
  if (lines.isEmpty && venue.isNotEmpty) lines = [venue];
  return jsonEncode({
    'src': (d.coverImagePath ?? '').trim(),
    'cornerW': _cameraCornerWidth,
    'cornerH': _cameraCornerHeight,
    'lines': lines,
  }).replaceAll('<', r'\u003c');
}

const String _cameraCoverJs = r'''
      // يرسم طبقة الإطار (مرة وحدة) على canvas بمقاس 1080×1920.
      function azCameraCover(cover, C) {
        var W = 1080, H = 1920;
        function load(src) {
          return new Promise(function (resolve) {
            if (!src) { resolve(null); return; }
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
          var sample = [C.names, C.date].concat(cover.lines).join(' ') + ' أبجد';
          return Promise.all([C.namesFont, C.bodyFont].map(function (f) {
            return document.fonts.load('700 48px ' + f, sample).catch(function () {});
          }));
        }
        return Promise.all([load(cover.src), fonts()]).then(function (r) {
          try { return draw(r[0]); } catch (e) { return draw(null); }
        });

        function draw(art) {
          var layer = document.createElement('canvas');
          layer.width = W; layer.height = H;
          var x = layer.getContext('2d');
          if (art) {
            corners(x, art);
            x.getImageData(0, 0, 1, 1); // يرمي خطأ لو الـ canvas صار مقفول
          }
          shade(x);
          writing(x);
          return layer;
        }
        // الزاويتين العلويتين من الغلاف، تتلاشى أطرافها للداخل.
        function corners(x, art) {
          var mask = document.createElement('canvas');
          mask.width = W; mask.height = H;
          var m = mask.getContext('2d');
          [0, W].forEach(function (cx) {
            m.save();
            m.translate(cx, 0); m.scale(W * cover.cornerW, H * cover.cornerH);
            var g = m.createRadialGradient(0, 0, 0, 0, 0, 1);
            g.addColorStop(0, '#000'); g.addColorStop(0.55, '#000'); g.addColorStop(0.75, 'rgba(0,0,0,.5)'); g.addColorStop(1, 'rgba(0,0,0,0)');
            m.fillStyle = g; m.beginPath(); m.arc(0, 0, 1, 0, Math.PI * 2); m.fill();
            m.restore();
          });
          var s = Math.max(W / art.naturalWidth, H / art.naturalHeight);
          x.drawImage(art, (W - art.naturalWidth * s) / 2, (H - art.naturalHeight * s) / 2, art.naturalWidth * s, art.naturalHeight * s);
          x.globalCompositeOperation = 'destination-in';
          x.drawImage(mask, 0, 0);
          x.globalCompositeOperation = 'source-over';
        }
        function shade(x) {
          var g = x.createLinearGradient(0, H * 0.56, 0, H);
          g.addColorStop(0, 'rgba(0,0,0,0)');
          g.addColorStop(0.32, 'rgba(0,0,0,.66)');
          g.addColorStop(0.6, 'rgba(0,0,0,.9)');
          g.addColorStop(1, 'rgba(0,0,0,.97)');
          x.fillStyle = g; x.fillRect(0, H * 0.56, W, H * 0.44);
        }
        // الكتابة من تحت لفوق: العلامة، الأسطر، التاريخ، الأسماء.
        function writing(x) {
          x.save();
          x.textAlign = 'center'; x.textBaseline = 'middle'; x.direction = 'rtl';
          x.fillStyle = 'rgba(255,255,255,.6)'; x.font = '600 26px ' + C.bodyFont;
          x.fillText('عزّامة', W / 2, H - 50);
          var y = H - 130;
          x.fillStyle = 'rgba(255,255,255,.85)'; x.font = '500 36px ' + C.bodyFont;
          for (var i = cover.lines.length - 1; i >= 0; i--) { x.fillText(cover.lines[i], W / 2, y, W - 140); y -= 62; }
          if (C.date) {
            x.fillStyle = '#fff'; x.font = '700 42px ' + C.bodyFont;
            x.fillText(C.date, W / 2, y - 8, W - 140); y -= 100;
          }
          if (C.names) {
            x.fillStyle = '#fff'; x.font = '700 108px ' + C.namesFont;
            x.fillText(C.names, W / 2, y - 40, W - 140);
          }
          x.restore();
        }
      }
''';
