import 'package:azzamah/models/event_category.dart';
import 'package:azzamah/models/template_model.dart';
import 'package:azzamah/providers/template_provider.dart';
import 'package:azzamah/screens/template_gallery_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

TemplateModel _t(String id, String name) =>
    TemplateModel(id: id, name: name, category: EventCategory.wedding, isSystemTemplate: true, thumbnailImagePath: '', createdAt: DateTime(2026));

Future<void> _pump(WidgetTester tester, TemplateProvider provider, {String? userId, bool isAdmin = false, bool favoritesOnly = false}) async {
  tester.view.physicalSize = const Size(1200, 3200);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: SystemTemplatesTab(
          filter: null,
          onFilterChanged: (_) {},
          query: '',
          onQueryChanged: (_) {},
          plan: null,
          onPlanChanged: (_) {},
          templates: provider,
          userPlanTier: null,
          onStartBlank: () {},
          favoritesOnly: favoritesOnly,
          onFavorites: () {},
          userId: userId,
          isAdmin: isAdmin,
        ),
      ),
    ),
  ));
  await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
  await tester.pump();
}

void main() {
  TemplateProvider provider({Set<String> favorites = const {}, Map<String, int> counts = const {}}) => TemplateProvider()
    ..setTemplatesForTest([_t('a', 'قالب أول'), _t('b', 'قالب ثاني')])
    ..setFavoritesForTest(favorites, counts: counts);

  testWidgets('قلب على كل قالب، وعدد الإعجابات ما يطلع للعميل', (tester) async {
    await _pump(tester, provider(favorites: {'a'}, counts: {'a': 7}), userId: 'u1');
    expect(find.byTooltip('إزالة من المفضلة'), findsOneWidget);
    expect(find.byTooltip('أضف للمفضلة'), findsOneWidget);
    expect(find.text('7'), findsNothing);
  });

  testWidgets('الأدمن يشوف عدد الإعجابات', (tester) async {
    await _pump(tester, provider(counts: {'a': 7}), userId: 'admin', isAdmin: true);
    expect(find.text('7'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
  });

  testWidgets('المفضلة تعرض المحفوظ بس', (tester) async {
    await _pump(tester, provider(favorites: {'b'}), userId: 'u1', favoritesOnly: true);
    expect(find.text('قالب ثاني'), findsOneWidget);
    expect(find.text('قالب أول'), findsNothing);
  });
}
