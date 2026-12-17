import 'dart:io';

import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// زر PDF: يطلع بس لما يفعّله المصمم وباقة الدعوة تسمح، والسكربت اللي
/// يشغّله سليم (نفحصه بـ node لو موجود).
void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  InvitationDraft draft({bool pdf = true, Map<String, String> styles = const {}}) => InvitationDraft.fromJson({
        'titleText': 'محمد & فاطمة',
        'eventDate': '2027-02-12T20:00:00.000',
        'slug': 'test-slug',
        'showPdfButton': pdf,
        'primaryColorValue': 0xFF8E2A6B,
        'secondaryColorValue': 0xFFF2C35B,
        'backgroundColorValue': 0xFFF8F2F6,
        'sectionStyles': styles,
        'sections': [
          for (final (i, t) in ['sectionA', 'sectionB', 'rsvp'].indexed) {'type': t, 'order': i, 'enabled': true},
        ],
      });

  const plus = PlanLimits(tier: 'plus', allowPdf: true, allowSectionStyles: true);
  const standard = PlanLimits(tier: 'standard', allowPdf: false, allowSectionStyles: false);

  test('PDF button needs both the switch and a plan that allows it', () async {
    expect(await generateInvitationHtml(draft(), limits: plus), contains('__printPdf()'));
    expect(await generateInvitationHtml(draft(), limits: standard), isNot(contains('__printPdf')));
    expect(await generateInvitationHtml(draft(pdf: false), limits: plus), isNot(contains('__printPdf')));
  });

  test('PDF button shows with every buttons style', () async {
    for (final style in ['bar', 'single', 'classic']) {
      final html = await generateInvitationHtml(draft(styles: {'buttons': style}), limits: plus);
      expect(html, contains('onclick="__printPdf()"'), reason: style);
      expect(html, contains('window.__printPdf = function'), reason: style);
    }
  });

  test('page scripts parse (node --check)', () async {
    final node = await Process.run('which', ['node']);
    if (node.exitCode != 0) return; // node مو موجود بهالجهاز
    for (final preview in [false, true]) {
      final html = await generateInvitationHtml(draft(), limits: plus, preview: preview);
      final scripts = RegExp(r'<script(?![^>]*\bsrc=)[^>]*>([\s\S]*?)</script>')
          .allMatches(html)
          .map((m) => m.group(1)!)
          .where((s) => s.trim().isNotEmpty && !s.trimLeft().startsWith('{'));
      final dir = await Directory.systemTemp.createTemp('pdfjs');
      var i = 0;
      for (final js in scripts) {
        final f = File('${dir.path}/s${i++}.js')..writeAsStringSync(js);
        final r = await Process.run('node', ['--check', f.path]);
        expect(r.exitCode, 0, reason: 'preview=$preview script $i: ${r.stderr}');
      }
      expect(i, greaterThan(0));
    }
  });
}
