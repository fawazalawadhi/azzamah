import 'dart:convert';

import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/particle_images.dart';
import 'package:azzamah/models/particle_shapes.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:azzamah/widgets/falling_particles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

InvitationDraft _draft(List<String> particles) => InvitationDraft.fromJson({
      'titleText': 'سالم & ريم',
      'slug': 'demo',
      'locationText': 'قاعة النخيل',
      'eventDate': '2026-12-24T20:00:00.000',
      'primaryColorValue': 0xFF6B1F4F,
      'secondaryColorValue': 0xFFF2C35B,
      'backgroundColorValue': 0xFFF8F2F6,
      'sections': [
        for (final e in ['sectionA', 'sectionB', 'rsvp'].asMap().entries)
          {'type': e.value, 'enabled': true, 'order': e.key},
      ],
      'fallingAnimationEnabled': true,
      'fallingParticles': particles,
    });

String _script(String h) => RegExp(r'var emojis = \[(.*?)\];', dotAll: true).firstMatch(h)!.group(1)!;

void main() {
  setUpAll(() => initializeDateFormatting('ar'));

  group('أشكال الوهج بالتأثير المتساقط', () {
    test('الثلاثة موجودة كخيارات ولها صور WebP صغيرة', () {
      for (final id in ['rays', 'flare', 'cream_star']) {
        final s = particleShapeFor(id);
        expect(s, isNotNull, reason: id);
        expect(s!.twinkles, isTrue);
        final uri = s.imageUri!;
        expect(uri, startsWith('data:image/webp;base64,'));
        final bytes = base64Decode(uri.substring(uri.indexOf(',') + 1));
        expect(bytes.length, lessThan(12 * 1024), reason: '$id خفيفة');
        expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WEBP');
      }
      expect(kParticleImages.keys, containsAll(['rays', 'flare', 'cream_star']));
    });

    test('الأشكال القديمة ما تغيّرت', () {
      expect(normalizeParticleIds(['🌹', '✨', 'flare', 'flare']), ['flower', 'glitter', 'flare']);
      expect(particleShapeFor('petal')!.twinkles, isFalse);
    });

    test('صفحة الضيف تضمّن الصورة المختارة فقط', () async {
      final h = await generateInvitationHtml(_draft(['flare']), limits: PlanLimits.professional());
      final script = _script(h);
      expect(script, contains('img:"data:image/webp;base64,'));
      expect(script, contains('sc:1.5'));
      expect(h, contains(particleShapeFor('flare')!.imageUri!));
      expect(h, isNot(contains(particleShapeFor('rays')!.imageUri!)));
      expect(h, contains('@keyframes fallTwinkle'));
    });

    test('خلط وهج مع أشكال مرسومة', () async {
      final h = await generateInvitationHtml(_draft(['rays', 'petal', 'cream_star']), limits: PlanLimits.professional());
      final script = _script(h);
      expect('img:"'.allMatches(script).length, 2);
      expect(script, contains('<svg'));
      expect(script, contains('warm:true'));
    });

    testWidgets('التطبيق يرسم صورة الوهج والشريحة', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(children: [
            ParticleGlyph(particleShapeFor('flare')!, size: 30),
            ParticleGlyph(particleShapeFor('rays')!, size: 30),
            ParticleGlyph(particleShapeFor('petal')!, size: 30),
            const SizedBox(height: 300, width: 300, child: FallingParticles(emojis: ['rays', 'flare', 'cream_star'])),
          ]),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(Image), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });
}
