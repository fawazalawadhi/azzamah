import 'package:azzamah/models/event_category.dart';
import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/template_model.dart';
import 'package:azzamah/models/template_name.dart';
import 'package:azzamah/providers/template_provider.dart';
import 'package:flutter_test/flutter_test.dart';

TemplateModel _t(String id, String name, {bool public = true, String? owner}) => TemplateModel(
      id: id,
      name: name,
      category: EventCategory.wedding,
      thumbnailImagePath: '',
      isSystemTemplate: public,
      ownerUserId: public ? null : owner,
      createdAt: DateTime(2026),
    );

void main() {
  // بدون اتصال: الفحص يعتمد على القوالب المحمّلة.
  TemplateProvider provider() => TemplateProvider()
    ..setTemplatesForTest([
      _t('1', 'أميرة الورد'),
      _t('2', 'ملكي', public: false, owner: 'me'),
      _t('3', 'ذهبي', public: false, owner: 'other'),
    ]);

  test('اختلاف الهمزة والتاء والتشكيل والمسافات نفس الاسم', () {
    expect(templateNameKey('  اميره   الوَرْد '), templateNameKey('أميرة الورد'));
    expect(templateNameKey('مـلكى\u200F'), templateNameKey('ملكي'));
    expect(templateNameKey('Gold A'), templateNameKey('gold a'));
    expect(templateNameKey('ملكي 2'), isNot(templateNameKey('ملكي')));
  });

  test('العام وقوالبي الخاصة تحجز الاسم، وخاص غيري لا', () async {
    final p = provider();
    expect((await p.findNameClash('اميره الورد', userId: 'me'))?.id, '1');
    expect((await p.findNameClash('ملكى', userId: 'me'))?.id, '2');
    expect(await p.findNameClash('ذهبي', userId: 'me'), isNull);
    expect(await p.findNameClash('ملكي', userId: 'me', exceptId: '2'), isNull);
    expect(await p.freeTemplateName('me', 'ملكي'), 'ملكي (2)');
  });

  test('الحفظ بإسم محجوز يترفض قبل أي رفع', () async {
    final p = provider();
    await expectLater(
      p.saveDraftAsTemplate(
        draft: InvitationDraft(
          primaryColorValue: 0,
          secondaryColorValue: 0,
          backgroundColorValue: 0,
        ),
        templateName: 'ملكي',
        userId: 'me',
        isPublicTemplate: false,
        category: EventCategory.wedding,
      ),
      throwsA(isA<TemplateNameTaken>()),
    );
    expect(p.all.length, 3);
  });

  test('إعادة التسمية لاسم محجوز تترفض والاسم القديم يبقى', () async {
    final p = provider();
    await expectLater(p.renameTemplate('1', 'ملكي', userId: 'me'), throwsA(isA<TemplateNameTaken>()));
    expect(p.all.first.name, 'أميرة الورد');
  });
}
