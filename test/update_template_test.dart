import 'package:azzamah/models/event_category.dart';
import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/template_model.dart';
import 'package:azzamah/providers/auth_provider.dart';
import 'package:azzamah/providers/design_provider.dart';
import 'package:azzamah/widgets/admin_template_plan_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuth extends AuthProvider {
  @override
  bool get isAdmin => true;
}

TemplateModel _template({bool gate = false}) => TemplateModel(
      id: 'tpl-1',
      name: 'زمرد المجلس',
      category: EventCategory.wedding,
      thumbnailImagePath: '',
      isSystemTemplate: true,
      createdAt: DateTime(2026, 12, 22),
      requiredPlan: 'standard',
      draftSnapshot: InvitationDraft.fromJson({
        'titleText': 'حفل زواج',
        'openingGate': gate,
        'filterCamera': false,
        'primaryColorValue': 0xFFE8C97A,
        'secondaryColorValue': 0xFFC9A54E,
        'backgroundColorValue': 0xFF17331E,
      }),
    );

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'http://127.0.0.1:9', anonKey: 'test-anon-key');
  });

  test('opening a template to edit keeps it as it is and remembers which one', () {
    final design = DesignProvider()..updateAdmin(true);
    design.loadTemplateForEditing(_template());
    expect(design.isEditingTemplate, isTrue);
    expect(design.editingTemplate!.id, 'tpl-1');
    expect(design.isEditing, isFalse); // مو دعوة
    // التعديل ما يفرض غطاء الفتح والكاميرا مثل الدعوة الجديدة
    expect(design.draft.openingGate, isFalse);
    expect(design.draft.filterCamera, isFalse);
    expect(design.draft.titleText, 'حفل زواج');
    // نسخة: تعديل المحرر ما يغيّر لقطة القالب قبل الحفظ
    design.setTitleText('عرس');
    expect(_template().draftSnapshot!.titleText, 'حفل زواج');
  });

  test('starting an invitation or a blank design leaves template edit mode', () {
    final design = DesignProvider()..updateAdmin(true);
    design.loadTemplateForEditing(_template());
    design.loadFromTemplate(_template());
    expect(design.isEditingTemplate, isFalse);
    expect(design.draft.openingGate, isTrue); // دعوة جديدة: الغطاء دايم

    design.loadTemplateForEditing(_template());
    design.resetBlank();
    expect(design.isEditingTemplate, isFalse);

    design.loadTemplateForEditing(_template());
    design.loadInvitationForEditing(invitationId: 'inv', draft: _template().draftSnapshot!.copy());
    expect(design.isEditingTemplate, isFalse);
  });

  test('after the update, the editor keeps the new name and plan', () {
    final design = DesignProvider()..updateAdmin(true);
    design.loadTemplateForEditing(_template());
    design.markTemplateUpdated(_template().copyWith(requiredPlan: 'plus'));
    expect(design.editingTemplate!.requiredPlan, 'plus');
    // تحديث قالب ثاني ما يأثر
    design.markTemplateUpdated(TemplateModel(
      id: 'other', name: 'x', category: EventCategory.wedding, thumbnailImagePath: '',
      isSystemTemplate: true, createdAt: DateTime(2026),
    ));
    expect(design.editingTemplate!.id, 'tpl-1');
  });

  testWidgets('admin bar names the template being edited', (tester) async {
    final design = DesignProvider()..updateAdmin(true);
    design.loadTemplateForEditing(_template());
    design.setAdminTemplatePlan('standard');
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: _FakeAuth()),
        ChangeNotifierProvider<DesignProvider>.value(value: design),
      ],
      child: const MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: AdminTemplatePlanBar())),
      ),
    ));
    expect(find.text('تعدّل قالب «زمرد المجلس» نفسه'), findsOneWidget);
  });
}
