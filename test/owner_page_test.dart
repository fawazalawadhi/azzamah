import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// صفحة رابط العميل للردود (public/r/index.html): شاشة اختيار كلمة المرور
/// وتنبيه الخصوصية موجودين، والسكربت يشتغل سليم (نفحصه بـ node لو موجود).
void main() {
  final html = File('public/r/index.html').readAsStringSync();

  test('owner page has the password and privacy screens', () {
    for (final id in ['setView', 'passView', 'dataView', 'pinView', 'guestsPanel', 'addForm', 'gatePanel', 'gateTab']) {
      expect(html.contains('id="$id"'), isTrue, reason: id);
    }
    expect(html.contains('owner_view_state'), isTrue);
    expect(html.contains('owner_view_claim'), isTrue);
    expect(html.contains('owner_guests_view'), isTrue);
    expect(html.contains('owner_guest_add'), isTrue);
    expect(html.contains('owner_guest_remove'), isTrue);
    expect(html.contains('owner_gate_view'), isTrue);
    expect(html.contains('owner_gate_change'), isTrue);
    // الصياغة صادقة: "ما يطّلع عليها" مو "ما يقدر"
    expect(html.contains('فريق عزّامة ما يطّلع عليها'), isTrue);
    expect(html.contains('ما يقدر'), isFalse);
  });

  test('owner page script parses (node --check)', () async {
    final node = await Process.run('which', ['node']);
    if (node.exitCode != 0) return; // node مو موجود بهالجهاز
    final script = html.split('<script>')[1].split('</script>')[0];
    final dir = await Directory.systemTemp.createTemp('owner_page');
    final f = File('${dir.path}/r.js')..writeAsStringSync(script);
    final r = await Process.run('node', ['--check', f.path]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
  });
}
