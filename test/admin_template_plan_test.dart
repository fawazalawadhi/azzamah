import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/models/template_plan_check.dart';
import 'package:azzamah/providers/auth_provider.dart';
import 'package:azzamah/providers/design_provider.dart';
import 'package:azzamah/widgets/admin_template_plan_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuth extends AuthProvider {
  final bool admin;
  final bool isPartnerAcc;
  _FakeAuth({this.admin = false, bool partner = false}) : isPartnerAcc = partner;
  @override
  bool get isAdmin => admin;
  @override
  bool get isPartner => isPartnerAcc;
}

final standard = PlanLimits.fromJson({
  'tier': 'standard', 'max_guests': 50, 'max_rsvp': 50, 'max_qr_tickets': 0, 'max_program_items': 4,
  'max_rules_lines': 5, 'max_gallery_images': 4, 'allow_slideshow': false, 'allow_pdf': false,
  'allow_gifts': true, 'allow_music': true, 'allow_particles': true, 'allow_live_countdown': true,
  'allow_guard_gate': false, 'allow_video': false,
});

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://127.0.0.1:9', anonKey: 'test-anon-key');
  });

  test('template plan mode is for the admin only', () {
    final client = DesignProvider();
    client.setAdminTemplatePlan('standard');
    expect(client.adminTemplatePlan, isNull);

    final partner = DesignProvider()..updatePartnerPlanTier('plus');
    partner.setAdminTemplatePlan('standard');
    expect(partner.adminTemplatePlan, isNull);
    expect(partner.planTier, 'plus');

    final admin = DesignProvider()..updateAdmin(true);
    expect(admin.planTier, 'professional'); // تصميم عادي: كل المميزات مثل قبل
    admin.setAdminTemplatePlan('standard');
    expect(admin.adminTemplatePlan, 'standard');
    expect(admin.planTier, 'standard');
    admin.setAdminTemplatePlan('plus');
    expect(admin.planTier, 'plus');
    admin.resetBlank();
    expect(admin.adminTemplatePlan, isNull);
    expect(admin.planTier, 'professional');

    admin.setAdminTemplatePlan('standard');
    admin.updateAdmin(false); // طلع من حساب الأدمن
    expect(admin.adminTemplatePlan, isNull);
  });

  test('save check lists what is above the template plan', () {
    final d = InvitationDraft.fromJson({
      'titleText': 'x',
      'revealVideoPath': 'https://media.azzamah.com/videos/a.mp4',
      'showPdfButton': true,
      'programItems': [for (var i = 0; i < 6; i++) {'id': '$i', 'time': '', 'label': 'فقرة $i'}],
      'sectionStyles': {'rsvp': 'cards'},
      'primaryColorValue': 0xFF8E2A6B, 'secondaryColorValue': 0xFFF2C35B, 'backgroundColorValue': 0xFFF8F2F6,
    });
    final above = featuresAbovePlan(d, PlanLimits.fromJson({...{'tier': 'standard'}, 'max_program_items': 4, 'allow_video': false, 'allow_pdf': false, 'allow_section_styles': false}));
    expect(above, contains('فيديو الدعوة'));
    expect(above, contains('زر PDF'));
    expect(above.any((a) => a.contains('البرنامج فيه 6')), isTrue);
    expect(above.any((a) => a.startsWith('أشكال الأقسام')), isTrue);
    expect(featuresAbovePlan(d, PlanLimits.professional()), isEmpty);
    expect(lockedFeatures(PlanLimits.professional()), isEmpty);
    expect(lockedFeatures(standard).map((f) => f.label), contains('فيديو الدعوة'));
  });

  Future<void> pumpBar(WidgetTester tester, AuthProvider auth, DesignProvider design) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<DesignProvider>.value(value: design),
      ],
      child: const MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: AdminTemplatePlanBar())),
      ),
    ));
  }

  testWidgets('bar shows for the admin in template mode only', (tester) async {
    final adminDesign = DesignProvider()..updateAdmin(true);
    adminDesign.setAdminTemplatePlan('standard');
    adminDesign.planLimits = standard;
    await pumpBar(tester, _FakeAuth(admin: true), adminDesign);
    expect(find.textContaining('قالب لباقة'), findsOneWidget);
    expect(find.textContaining('مقفولة بهذي الباقة'), findsOneWidget);
    await tester.tap(find.textContaining('مقفولة بهذي الباقة'));
    await tester.pump();
    expect(find.text('فيديو الدعوة · الزفاف'), findsOneWidget);

    // أدمن يصمم دعوة عادية (مو قالب): ما يطلع الشريط
    await pumpBar(tester, _FakeAuth(admin: true), DesignProvider()..updateAdmin(true));
    expect(find.textContaining('قالب لباقة'), findsNothing);

    // شريك وعميل: ما يطلع أبداً
    for (final auth in [_FakeAuth(partner: true), _FakeAuth()]) {
      final d = DesignProvider()..setAdminTemplatePlan('standard');
      await pumpBar(tester, auth, d);
      expect(find.textContaining('قالب لباقة'), findsNothing);
    }
  });
}
