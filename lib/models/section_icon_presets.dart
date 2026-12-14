import 'package:flutter/material.dart';
import 'invitation_section.dart';

/// لكل قسم له أيقونة ظاهرة، هذي مجموعة بدائل جاهزة يقدر المستخدم يختار
/// منها بدل الأيقونة الافتراضية. الأقسام غير المذكورة هنا (شعر/ترحيب) ما
/// تعرض أيقونة أصلاً فما تحتاج تخصيص.
final Map<SectionType, List<IconData>> sectionIconPresets = {
  SectionType.hostNames: const [Icons.favorite, Icons.favorite_border, Icons.people_outline, Icons.diversity_3],
  SectionType.gallery: const [Icons.photo_library_outlined, Icons.collections_outlined, Icons.image_outlined, Icons.photo_camera_outlined],
  SectionType.dateTime: const [Icons.event_outlined, Icons.calendar_today_outlined, Icons.calendar_month_outlined, Icons.schedule_outlined],
  SectionType.location: const [Icons.location_on_outlined, Icons.map_outlined, Icons.place_outlined, Icons.pin_drop_outlined],
  SectionType.rules: const [Icons.info_outline, Icons.rule_outlined, Icons.checklist_outlined, Icons.notes_outlined],
  SectionType.countdown: const [Icons.hourglass_bottom, Icons.timer_outlined, Icons.alarm, Icons.watch_later_outlined],
  SectionType.gifts: const [Icons.card_giftcard_outlined, Icons.redeem_outlined, Icons.wallet_giftcard, Icons.volunteer_activism_outlined],
  SectionType.rsvp: const [Icons.check_circle_outline, Icons.how_to_reg_outlined, Icons.event_available_outlined, Icons.task_alt_outlined],
  SectionType.whatsappContact: const [Icons.chat, Icons.phone_outlined, Icons.message_outlined, Icons.contact_phone_outlined],
};

/// يرجع الأيقونة المختارة فعلياً لهذا القسم (أو أول أيقونة افتراضية لو ما فيه اختيار محفوظ)
IconData resolveSectionIcon(SectionType type, Map<String, int> chosenIndexes) {
  final presets = sectionIconPresets[type];
  if (presets == null || presets.isEmpty) return Icons.circle_outlined;
  final idx = chosenIndexes[type.name] ?? 0;
  return presets[idx.clamp(0, presets.length - 1)];
}
