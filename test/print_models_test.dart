import 'package:azzamah/models/print_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('الأرقام: عربية وفواصل وفاضي', () {
    expect(parsePrintNumber('١٨,٠٠٠'), 18000);
    expect(parsePrintNumber(' 2,000 '), 2000);
    expect(parsePrintNumber(''), isNull);
    expect(parsePrintNumber('abc'), isNull);
    expect(formatPrintNumber(18000), '18,000');
  });

  test('المنتج يروح ويرجع من صف قاعدة البيانات، والشرائح مرتبة', () {
    final p = PrintProduct.fromJson({
      'id': 'p1',
      'name': ' دعوة ',
      'price_yer': 100,
      'tiers': [
        {'min': 300, 'price': 85},
        {'min': 200, 'price': 90},
      ],
      'addons': [
        {'id': 'a', 'name': 'تعليقات', 'price': 80, 'per': 'unit'},
      ],
      'offer': {
        'active': true,
        'from': 100,
        'gifts': [
          {'id': 'g', 'name': 'توزيعات', 'count': 20},
        ],
      },
    });
    final row = p.toRow();
    expect(row['name'], 'دعوة');
    expect((row['tiers'] as List).first, {'min': 200, 'price': 90});
    expect((row['addons'] as List).single['per'], 'unit');
    expect((row['offer'] as Map)['gifts'], hasLength(1));
    expect(p.priceSummary, '100 للحبة · فيه عرض');
  });

  test('بدون سعر = حسب الطلب', () {
    const p = PrintProduct(name: 'x', visible: false);
    expect(p.priceSummary, 'السعر حسب الطلب · مخفي');
  });

  test('الطلب: ملخص ورقم واتساب ومجموع مع التوصيل', () {
    final o = PrintOrder.fromJson({
      'id': 1001,
      'product_name': 'دعوة',
      'quantity': 150,
      'unit_label': 'حبة',
      'addons': [
        {'name': 'تعليقات', 'per': 'unit', 'count': 10},
      ],
      'gift': {'name': 'أعواد', 'count': 10},
      'total_yer': 18000,
      'delivery_fee_yer': 500,
      'phone': '771234567',
    });
    expect(o.itemsSummary, 'دعوة · 150 حبة + تعليقات × 10 + هدية: 10 أعواد');
    expect(o.whatsappNumber, '967771234567');
    expect(o.quotedTotal, 18500);
  });
}
