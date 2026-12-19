import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;

import '../models/invitation_draft.dart';
import '../models/plan_limits.dart';
import '../models/template_model.dart' show invitationAwaitingPayment;
import 'html_export/invitation_html_generator.dart';
import 'storage_service.dart';
import 'supabase_config.dart';

/// تخصيص الأدمن لدعوة وحدة (security-fix/phase22_admin_plan_social_prices.sql):
/// عدد تذاكر/ضيوف أكبر من الباقة، وإخفاء "صنع بواسطة عزّامة".
///
/// يرجّع صف فيه max_qr_tickets_override و hide_watermark، أو null لو ما
/// انقرأ (مثلاً قبل تشغيل الملف، والأعمدة لسه مو موجودة). استخدمه مع
/// PlanLimits.withOverridesFromRow.
Future<Map<String, dynamic>?> fetchInvitationOverrides(String invitationId) async {
  try {
    return await supabase
        .from('invitations')
        .select('max_qr_tickets_override, hide_watermark')
        .eq('id', invitationId)
        .maybeSingle();
  } catch (e) {
    debugPrint('fetchInvitationOverrides: $e');
    return null;
  }
}

/// يعيد توليد صفحة الضيف لدعوة منشورة من مسودتها المحفوظة، بحدود باقتها
/// وتخصيص الأدمن، ويرفعها بنفس الرابط. للأدمن (يقدر يرفع صفحة أي دعوة).
/// يرجّع false لو الدعوة لسه ما انفتحت للضيوف (ما فيه صفحة نحدّثها).
Future<bool> republishInvitationPage(String invitationId) async {
  final row = await supabase
      .from('invitations')
      .select()
      .eq('id', invitationId)
      .maybeSingle();
  if (row == null) return false;
  final slug = row['slug'] as String?;
  var draftJson = row['draft_json'];
  if (draftJson is String) draftJson = jsonDecode(draftJson);
  if (slug == null || slug.isEmpty || draftJson is! Map) return false;
  if (invitationAwaitingPayment(row) || draftJson['isPublished'] != true) return false;

  final tier = row['plan_tier'] as String? ?? 'free';
  final limitsRow = await supabase.from('plan_limits').select().eq('tier', tier).maybeSingle();
  final limits = (limitsRow == null ? PlanLimits.free() : PlanLimits.fromJson(limitsRow)).withOverridesFromRow(row);

  final draft = InvitationDraft.fromJson(Map<String, dynamic>.from(draftJson))..slug = slug;
  final html = await generateInvitationHtml(draft, limits: limits);
  await StorageService.uploadHtmlBySlug(Uint8List.fromList(utf8.encode(html)), slug);
  return true;
}
