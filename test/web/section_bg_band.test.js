// يختبر قص "الشريط بدون فواصل" لخلفيات الأقسام المتكررة (sbg-rep) بدون
// متصفح: يقرأ سكربت الصفحة من المولّد ويشغّل دالة القص على صور مصنوعة.
// الشرط: يقص زخرفة الأطراف لو فيه، ولأي صورة ثانية (بدون زخرفة، تدرّج،
// صورة عادية) ما يقص شي وتتكرر الصورة كاملة.
const fs = require('fs');
const path = require('path');

let failures = 0;
function check(name, ok) {
  console.log((ok ? 'PASS ' : 'FAIL ') + name);
  if (!ok) failures++;
}

const src = fs.readFileSync(path.join(__dirname, '../../lib/services/html_export/invitation_html_generator.dart'), 'utf8');
const fn = src.slice(src.indexOf('String _sectionBgRepeatScript'));
const js = fn.slice(fn.indexOf('<script>') + 8, fn.indexOf('</script>'));
const window = {};
const document = { querySelectorAll: () => [] };
new Function('window', 'document', js)(window, document);
const band = window.azSbgBand;
check('السكربت يعرّف دالة القص', typeof band === 'function');

function img(w, h, color) {
  const px = new Uint8ClampedArray(w * h * 4);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const c = color(x, y), i = (y * w + x) * 4;
    px[i] = c[0]; px[i + 1] = c[1]; px[i + 2] = c[2]; px[i + 3] = 255;
  }
  return px;
}
const W = 64, H = 128, cream = [253, 246, 236], gold = [190, 130, 60];
const isBar = (x) => (x >= 6 && x <= 10) || (x >= 53 && x <= 57);
// نقش خشب خفيف يتغير مع الطول (مثل الأعمدة الحقيقية).
const grain = (x, y) => [gold[0] + ((x * 7 + y * 3) % 11), gold[1] + ((x * 5 + y * 2) % 9), gold[2]];

const ornament = img(W, H, (x, y) => {
  if (isBar(x)) return grain(x, y);
  if (y < 18 && (x === 12 || x === 13 || x === 50 || x === 51)) return gold; // لفّات فوق الأعمدة
  return cream;
});
const b1 = band(ornament, W, H);
check('أعمدة فوقها زخرفة: يقص الزخرفة', Array.isArray(b1) && b1[0] >= 18 && b1[1] > b1[0]);

const plain = img(W, H, (x) => (isBar(x) ? gold : cream));
check('أعمدة بدون زخرفة: ما يقص شي', band(plain, W, H) === null);

const gradient = img(W, H, (x, y) => [y * 2, 100, 255 - y * 2]);
check('تدرّج ألوان: ما يقص شي', band(gradient, W, H) === null);

let seed = 7;
const rnd = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed % 256; };
const photo = img(W, H, () => [rnd(), rnd(), rnd()]);
check('صورة عادية: ما يقص شي', band(photo, W, H) === null);

check('صورة صغيرة جداً: ما يقص شي', band(img(8, 8, () => cream), 8, 8) === null);

if (failures) { console.log(failures + ' failed'); process.exit(1); }
console.log('all passed');
