// خادم وهمي بالذاكرة لشاشات المطبوعات: يكفي لطلبات PostgREST اللي تستخدمها.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:azzamah/theme/app_theme.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final Map<String, List<Map<String, dynamic>>> tables = {};

/// كل كتابة وصلت للخادم: (الطريقة، الجدول، البيانات).
final List<({String method, String table, dynamic body})> writes = [];
int _id = 0;

Future<http.Response> _handle(http.Request r) async {
  final table = r.url.pathSegments.last;
  final rows = tables[table] ??= [];
  final q = r.url.queryParameters;
  bool match(Map<String, dynamic> row) => q.entries.every((e) => !e.value.startsWith('eq.') || '${row[e.key]}' == e.value.substring(3));
  final single = (r.headers['Accept'] ?? r.headers['accept'] ?? '').contains('vnd.pgrst.object');
  http.Response reply(List<Map<String, dynamic>> out, [int code = 200]) => http.Response.bytes(
      utf8.encode(jsonEncode(single ? (out.isEmpty ? null : out.first) : out)), code,
      headers: {'content-type': 'application/json; charset=utf-8'}, request: r);

  if (r.method == 'GET') return reply(rows.where(match).toList());
  final body = r.body.isEmpty ? null : jsonDecode(r.body);
  writes.add((method: r.method, table: table, body: body));
  if (r.method == 'POST') {
    final row = <String, dynamic>{'id': 'new-${++_id}', ...Map<String, dynamic>.from(body as Map)};
    rows.add(row);
    return reply([row], 201);
  }
  if (r.method == 'PATCH') {
    final hit = rows.where(match).toList();
    for (final row in hit) {
      row.addAll(Map<String, dynamic>.from(body as Map));
    }
    return reply(hit);
  }
  if (r.method == 'DELETE') {
    rows.removeWhere(match);
    return reply([]);
  }
  return reply([], 405);
}

Future<void> startBackend() async {
  SharedPreferences.setMockInitialValues({});
  await Supabase.initialize(
    url: 'http://backend.test',
    anonKey: 'test-key',
    httpClient: MockClient(_handle),
    authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(), detectSessionInUri: false, autoRefreshToken: false),
    debug: false,
  );
}

void seed(String image) {
  writes.clear();
  tables
    ..clear()
    ..['print_categories'] = [
      for (final (i, n) in ['دعوات', 'توزيعات', 'زينة'].indexed)
        {'id': 's${i + 1}', 'kind': 'section', 'name': n, 'sort_order': i + 1, 'visible': true},
      for (final (i, n) in ['زفاف', 'خطوبة', 'عقد قران', 'مولود', 'تخرج'].indexed)
        {'id': 'o${i + 1}', 'kind': 'occasion', 'name': n, 'sort_order': i + 1, 'visible': true},
    ]
    ..['print_settings'] = [
      {'id': 1, 'delivery_fee_yer': null},
    ]
    ..['print_products'] = [
      {
        'id': 'p1', 'category_id': 's1', 'name': 'دعوة القوس الأخضر', 'description': 'كرت بقوس وورق شجر.',
        'images': [image], 'price_yer': 100, 'min_qty': 1, 'design_fee_yer': 2000,
        'tiers': [{'min': 200, 'price': 90}, {'min': 300, 'price': 85}],
        'addons': [{'id': 'k', 'name': 'كروت أطفال', 'price': 3000, 'per': 'order'}],
        'offer': {'active': true, 'from': 100, 'gifts': [{'id': 'g1', 'name': 'توزيعات أطفال', 'count': 20}]},
        'occasions': ['o1', 'o2'], 'is_package': false, 'package_contents': '', 'visible': true, 'sort_order': 0,
      },
      {
        'id': 'p2', 'category_id': 's2', 'name': 'تعليقة مولود باسم المولود وتاريخ الميلاد', 'description': '',
        'images': <String>[], 'price_yer': null, 'min_qty': 1, 'tiers': [], 'addons': [], 'offer': {},
        'occasions': [], 'is_package': false, 'visible': false, 'sort_order': 0,
      },
    ]
    ..['print_orders'] = [
      {
        'id': 1002, 'token': '[REDACTED-PAN]', 'product_name': 'دعوة القوس الأخضر',
        'unit_label': 'حبة', 'quantity': 150, 'addons': [{'name': 'كروت أطفال', 'per': 'order', 'count': 1}],
        'gift': {'name': 'توزيعات أطفال', 'count': 20}, 'design_choice': 'same', 'total_yer': 18000,
        'delivery_fee_yer': null, 'customer_name': 'أبو محمد', 'phone': '771234567', 'occasion': 'زفاف',
        'needed_on': '2027-01-22', 'card_text': 'محمد وسارة، الخميس، صنعاء', 'status': 'changes',
        'customer_note': 'غيّروا لون الورق', 'admin_note': '',
      },
      {
        'id': 1001, 'token': '[REDACTED-PAN]', 'product_name': 'تعليقة مولود', 'unit_label': 'حبة',
        'quantity': 60, 'addons': [], 'design_choice': 'own', 'total_yer': null, 'customer_name': 'أم ريم',
        'phone': '733333333', 'occasion': 'مولود', 'needed_on': '2027-01-18', 'status': 'new', 'admin_note': '',
      },
    ];
}

Widget host(Widget screen) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      home: screen,
    );

/// الردود تمر عبر async حقيقي (فك JSON بعزلة منفصلة)، فنعطيها وقت ثم نرسم.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump(const Duration(milliseconds: 120));
  }
}
