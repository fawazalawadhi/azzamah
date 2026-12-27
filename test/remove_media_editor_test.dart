import 'package:azzamah/models/event_category.dart';
import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/template_model.dart';
import 'package:azzamah/providers/auth_provider.dart';
import 'package:azzamah/providers/design_provider.dart';
import 'package:azzamah/providers/template_provider.dart';
import 'package:azzamah/screens/design_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuth extends AuthProvider {
  @override
  bool get isAdmin => true;
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://127.0.0.1:9', anonKey: 'test-anon-key');
  });
  testWidgets('المحرر: زرين يلغون الصورة والفيديو، ويختفون بعدها', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final design = DesignProvider()..updateAdmin(true);
    design.loadTemplateForEditing(TemplateModel(
      id: 't', name: 'قالب', category: EventCategory.wedding, thumbnailImagePath: '', isSystemTemplate: true, createdAt: DateTime(2026),
      draftSnapshot: InvitationDraft(primaryColorValue: 0xFF8E2A6B, secondaryColorValue: 0xFFC9A24B, backgroundColorValue: 0xFFFFFFFF)
        ..coverImagePath = 'https://media.azzamah.com/covers/a.jpg'
        ..revealVideoPath = 'https://media.azzamah.com/videos/v.mp4',
    ));
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth()),
        ChangeNotifierProvider<DesignProvider>.value(value: design),
        ChangeNotifierProvider<TemplateProvider>(create: (_) => TemplateProvider()),
      ],
      child: MaterialApp(home: const Directionality(textDirection: TextDirection.rtl, child: DesignScreen())),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.ensureVisible(find.text('الوسائط'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('الوسائط'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('إلغاء الصورة'), findsOneWidget);
    await tester.ensureVisible(find.text('إلغاء الفيديو'));
    await tester.tap(find.text('إلغاء الفيديو'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('إلغاء الصورة'));
    await tester.pump(const Duration(seconds: 1));
    expect(design.draft.coverImagePath, isNull);
    expect(design.draft.revealVideoPath, isNull);
    expect(find.text('إلغاء الصورة'), findsNothing);
    expect(find.text('إلغاء الفيديو'), findsNothing);
  });
}
