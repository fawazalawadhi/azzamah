// صفحة الدعوة السريعة لازم ما تكون أعرض من شاشة الجوال.
// ما عندنا متصفح هنا، فنتأكد من القواعد اللي تمنع الزيادة بالعرض.
const fs = require('fs');
const path = require('path');
const css = fs.readFileSync(path.join(__dirname, '..', '..', 'public', 'q', 'q.css'), 'utf8')
  .replace(/\/\*[\s\S]*?\*\//g, '');
let failures = 0;
function check(name, ok) { if (!ok) failures++; console.log((ok ? 'ok   ' : 'FAIL ') + name); }

// الشاشات تدخل بانزلاق أفقي، فالحاوي لازم يقص الزايد
const slides = /@keyframes\s+enter\s*\{[^}]*translateX/.test(css);
check('screens still slide in (sanity)', slides);
check('#app clips horizontal overflow', /#app\s*\{[^}]*overflow-x:\s*clip/.test(css));
check('#app does not become a scroll container (keeps sticky preview)', !/#app\s*\{[^}]*overflow(-x)?:\s*(hidden|auto|scroll)/.test(css));
check('fallback without clip: fade only', /@supports\s+not\s*\(overflow-x:\s*clip\)\s*\{[^}]*animation-name:\s*fadeIn/.test(css)
  && /@keyframes\s+fadeIn\s*\{(?:[^{}]|\{[^}]*\})*\}/.test(css) && !/@keyframes\s+fadeIn\s*\{(?:[^{}]|\{[^}]*\})*translate/.test(css));

// بالجوال: أزرار التالي/رجوع تنزل سطر بدل ما تطلع برا الشاشة
const small = css.slice(css.indexOf('@media (max-width: 520px)'));
check('phone: nav buttons can wrap', /\.q-nav\s*\{[^}]*flex-wrap:\s*wrap/.test(small));

// ولا شي بعرض ثابت أكبر من ٣٦٠ يبقى بدون حد بالجوال
const fixedWide = [...css.matchAll(/([^{}]+)\{[^}]*?(?<![-\w])width:\s*(\d+)px/g)]
  .filter((m) => +m[2] > 340 && !/@media/.test(m[1]))
  .map((m) => m[1].trim());
for (const sel of fixedWide) {
  const capped = new RegExp(sel.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '\\s*\\{[^}]*width:\\s*min\\(').test(css)
    || /^\.intro-arcs$/.test(sel); // داخل .intro اللي overflow: hidden
  check('phone cap for ' + sel, capped);
}

console.log(failures ? failures + ' FAILED' : 'ALL PASSED');
process.exit(failures ? 1 : 0);
