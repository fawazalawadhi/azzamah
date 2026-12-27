import 'package:azzamah/models/event_category.dart';
import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/models/template_model.dart';
import 'package:azzamah/providers/design_provider.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:flutter_test/flutter_test.dart';

const _cover = 'https://media.azzamah.com/covers/a.jpg';
const _video = 'https://media.azzamah.com/videos/v.mp4';

TemplateModel _template() => TemplateModel(
      id: 'tpl-1',
      name: 'قالب',
      category: EventCategory.wedding,
      thumbnailImagePath: _cover,
      isSystemTemplate: true,
      createdAt: DateTime(2026),
      draftSnapshot: InvitationDraft(primaryColorValue: 0xFF8E2A6B, secondaryColorValue: 0xFFC9A24B, backgroundColorValue: 0xFFFFFFFF)
        ..coverImagePath = _cover
        ..revealVideoPath = _video,
    );

void main() {
  test('إلغاء الصورة والفيديو يشيلهم من التصميم المحفوظ وصفحة الضيف', () async {
    final design = DesignProvider()..updateAdmin(true);
    design.loadTemplateForEditing(_template());

    design.clearRevealVideo();
    expect(design.draft.revealVideoPath, isNull);
    expect(design.draft.coverImagePath, _cover);
    var html = await generateInvitationHtml(design.draft, limits: PlanLimits.professional());
    expect(html, isNot(contains(_video)));

    design.clearCoverImage();
    html = await generateInvitationHtml(design.draft, limits: PlanLimits.professional());
    expect(html, isNot(contains(_cover)));
    final saved = InvitationDraft.fromJson(design.draft.toJson());
    expect(saved.coverImagePath, isNull);
    expect(saved.revealVideoPath, isNull);
    // النشر يبقى يطلب صورة غلاف
    expect(design.validate(), 'أضف صورة الغلاف قبل النشر');
    // القالب الأصلي ما يتغير إلا بزر التحديث
    expect(design.editingTemplate!.draftSnapshot!.coverImagePath, _cover);
  });
}
