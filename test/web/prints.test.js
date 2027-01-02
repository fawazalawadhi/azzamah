// حساب سعر المطبوعات (public/prints/prints.js). التشغيل: node test/web/prints.test.js
const path = require('path');
const { quote, minDate, hasDigital, orderDigital } = require(path.join(__dirname, '..', '..', 'public', 'prints', 'prints.js'));
let failures = 0;
function check(name, cond) { console.log((cond ? 'PASS ' : 'FAIL ') + name); if (!cond) failures++; }

const p = {
  price_yer: 100, min_qty: 1, design_fee_yer: 2000,
  tiers: [{ min: 300, price: 85 }, { min: 200, price: 90 }],
  addons: [{ id: 'k', name: 'كروت', price: 3000, per: 'order' }, { id: 't', name: 'تعليقات', price: 80, per: 'unit' }],
  offer: { active: true, from: 100, gifts: [{ id: 'g1', name: 'توزيعات', count: 20 }, { id: 'g2', name: 'أعواد', count: 10 }] },
};
const q = (sel, fee) => quote(p, Object.assign({ addons: {} }, sel), fee === undefined ? null : fee);

check('base price', q({ qty: 150 }).total === 15000);
check('quantity tiers', q({ qty: 199 }).unit === 100 && q({ qty: 200 }).unit === 90 && q({ qty: 300 }).unit === 85);
check('saving against the base price', q({ qty: 200 }).saved === 2000);
check('per-order and per-unit add-ons', q({ qty: 150, addons: { k: 1, t: 10 } }).total === 18800);
check('gift only from the offer quantity', q({ qty: 99 }).gift === null && q({ qty: 99 }).missing === 1 && q({ qty: 100 }).gift.id === 'g1');
check('chosen gift', q({ qty: 100, gift: 'g2' }).gift.name === 'أعواد');
check('design fee only for a custom design', q({ qty: 10, design: 'custom' }).total === 3000 && q({ qty: 10, design: 'own' }).total === 1000);
check('delivery added to the grand total', q({ qty: 10 }, 500).grand === 1500 && q({ qty: 10 }).delivery === null);
check('price on request', quote(Object.assign({}, p, { price_yer: null }), { qty: 50, addons: {} }, 500).grand === null);
check('quantity is kept inside the limits', quote(Object.assign({}, p, { min_qty: 50 }), { qty: 3, addons: {} }).qty === 50 && q({ qty: 999999 }).qty === 5000);
check('earliest date is a week ahead in Sanaa', minDate(Date.parse('2027-01-01T22:00:00Z')) === '2027-01-09');

const combo = Object.assign({}, p, { digital: null, addons: [{ id: 'd', name: 'دعوة إلكترونية', price: 5000, per: 'unit', digital: 'plus' }], offer: {} });
check('a digital add-on is charged once, not per piece', quote(combo, { qty: 150, addons: { d: 150 } }).total === 20000);
check('products with a digital invitation are found', hasDigital(combo) && hasDigital({ digital: 'plus_gate' }) && !hasDigital(p) &&
  hasDigital({ offer: { active: true, gifts: [{ digital: 'standard' }] } }) && !hasDigital({ offer: { active: false, gifts: [{ digital: 'standard' }] } }));
check('digital plans of a saved order', orderDigital({ digital: 'plus', addons: [{ digital: 'standard' }, {}], gift: { digital: 'x' } }).join() === 'plus,standard');

process.exit(failures ? 1 : 0);
