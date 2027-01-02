import 'package:azzamah/screens/admin/admin_print_groups_screen.dart';
import 'package:azzamah/screens/admin/admin_print_orders_screen.dart';
import 'package:azzamah/screens/admin/admin_print_product_screen.dart';
import 'package:azzamah/screens/admin/admin_prints_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/print_backend.dart';

void main() {
  setUpAll(startBackend);
  setUp(() => seed('assets/images/placeholder_wedding.jpg'));

  void phone(WidgetTester tester) {
    // عرض جوال ضيق، وطول كافي يخلي كل النموذج مبني بدون تمرير
    tester.view.physicalSize = const Size(360, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await settle(tester);
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('قائمة المنتجات: إخفاء منتج ورسوم التوصيل', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const AdminPrintsScreen()));
    await settle(tester);
    expect(find.text('دعوة القوس الأخضر'), findsOneWidget);

    await tester.tap(find.byType(Switch).first);
    await settle(tester);
    expect(writes.last.table, 'print_products');
    expect(writes.last.body, {'visible': false});

    await tapText(tester, 'رسوم التوصيل');
    await tester.enterText(find.byType(TextField), '٥٠٠');
    await tapText(tester, 'حفظ');
    expect((writes.last.body as Map)['delivery_fee_yer'], 500);
  });

  testWidgets('منتج جديد: ينحفظ بالسعر والشرائح والعرض', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const AdminPrintProductScreen()));
    await settle(tester);

    await tester.enterText(field('اسم المنتج'), 'دعوة جديدة');
    await tapText(tester, 'توزيعات');
    await tester.enterText(field('سعر الحبة'), '120');
    await tapText(tester, 'أضف سعر لكمية');
    await tester.enterText(field('من عدد'), '200');
    await tester.enterText(field('سعر الحبة').last, '100');
    await tapText(tester, 'شغّل العرض');
    await tester.enterText(field('اسم الهدية'), 'أعواد زينة');
    await tester.enterText(field('عددها'), '10');
    await tapText(tester, 'حفظ المنتج');

    final row = writes.singleWhere((w) => w.table == 'print_products').body as Map;
    expect(row['name'], 'دعوة جديدة');
    expect(row['category_id'], 's2');
    expect(row['price_yer'], 120);
    expect(row['tiers'], [{'min': 200, 'price': 100}]);
    expect((row['offer'] as Map)['active'], true);
    expect(((row['offer'] as Map)['gifts'] as List).single['count'], 10);
    expect(row['visible'], true);
  });

  testWidgets('منتج بدون اسم ما ينحفظ', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const AdminPrintProductScreen()));
    await settle(tester);
    await tapText(tester, 'حفظ المنتج');
    expect(find.text('اكتب اسم المنتج.'), findsOneWidget);
    expect(writes, isEmpty);
  });

  testWidgets('تعديل منتج: القيم محمّلة وتنحفظ على نفس المنتج', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const AdminPrintsScreen()));
    await settle(tester);
    await tapText(tester, 'دعوة القوس الأخضر');
    await tapText(tester, 'حفظ المنتج');
    final write = writes.singleWhere((w) => w.table == 'print_products');
    expect(write.method, 'PATCH');
    final row = write.body as Map;
    expect(row['tiers'], hasLength(2));
    expect(row['occasions'], ['o1', 'o2']);
    expect((row['addons'] as List).single['id'], 'k');
    expect(row['design_fee_yer'], 2000);
  });

  testWidgets('عرض ورقية + إلكترونية: ينضاف من الاختصار بسعر واحد', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const AdminPrintsScreen()));
    await settle(tester);
    await tapText(tester, 'عرض جديد: ورقية + إلكترونية');
    await tester.enterText(field('اسم المنتج'), 'عرض الزفاف');
    await tapText(tester, 'الزفاف + البوابة');
    await tester.enterText(field('سعر الباكج'), '25000');
    await tapText(tester, 'حفظ المنتج');

    final write = writes.singleWhere((w) => w.table == 'print_products');
    expect(write.method, 'POST');
    final row = write.body as Map;
    expect(row['digital'], 'plus_gate');
    expect(row['is_package'], true);
    expect(row['price_yer'], 25000);
  });

  testWidgets('دعوة إلكترونية كإضافة وكهدية، وتنشال', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const AdminPrintProductScreen()));
    await settle(tester);
    await tester.enterText(field('اسم المنتج'), 'دعوة');

    await tapText(tester, 'أضف إضافة');
    await tester.tap(find.text('لا، شي مطبوع'));
    await settle(tester);
    await tester.tap(find.text('باقة الزفاف').last);
    await settle(tester);
    await tester.enterText(field('سعرها'), '4000');

    await tapText(tester, 'شغّل العرض');
    await tester.tap(find.text('لا، شي مطبوع'));
    await settle(tester);
    await tester.tap(find.text('باقة البسيطة').last);
    await settle(tester);
    expect(field('عددها'), findsNothing);
    await tapText(tester, 'حفظ المنتج');

    final row = writes.singleWhere((w) => w.table == 'print_products').body as Map;
    expect((row['addons'] as List).single,
        containsPair('digital', 'plus'));
    expect((row['addons'] as List).single['name'], 'دعوة إلكترونية (الزفاف)');
    expect((row['addons'] as List).single['per'], 'order');
    expect(((row['offer'] as Map)['gifts'] as List).single, containsPair('digital', 'standard'));
    expect(row['digital'], isNull);
  });

  testWidgets('طلب فيه دعوة إلكترونية يبيّنها للأدمن', (tester) async {
    phone(tester);
    tables['print_orders']!.first['digital'] = 'plus';
    await tester.pumpWidget(host(const AdminPrintOrdersScreen()));
    await settle(tester);
    await tester.tap(find.text('#1002 · أبو محمد'));
    await settle(tester);
    expect(find.text('الطلب فيه دعوة إلكترونية: الزفاف'), findsOneWidget);
    expect(find.text('افتح «بانتظار الدفع»'), findsOneWidget);
  });

  testWidgets('الأقسام: إضافة قسم', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const AdminPrintGroupsScreen()));
    await settle(tester);
    await tapText(tester, 'إضافة قسم');
    await tester.enterText(find.byType(TextField), 'لافتات');
    await tapText(tester, 'حفظ');
    expect(writes.single.method, 'POST');
    expect(writes.single.body, {'kind': 'section', 'name': 'لافتات', 'sort_order': 4, 'visible': true});
    expect(find.text('لافتات'), findsOneWidget);
  });

  testWidgets('الطلبات: فتح طلب وتغيير حالته وحفظ العربون', (tester) async {
    phone(tester);
    await tester.pumpWidget(host(const AdminPrintOrdersScreen()));
    await settle(tester);
    await tester.tap(find.text('#1002 · أبو محمد'));
    await settle(tester);
    expect(find.textContaining('غيّروا لون الورق'), findsOneWidget);

    await tester.enterText(field('العربون اللي وصل'), '5000');
    await tapText(tester, 'حفظ المبالغ والملاحظة');
    final money = writes.last.body as Map;
    expect(money['deposit_yer'], 5000);
    expect(money['agreed_total_yer'], isNull);

    await tapText(tester, 'تحت الطباعة');
    expect(writes.last.body, {'status': 'printing'});
  });
}
