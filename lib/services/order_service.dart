import 'package:flutter/foundation.dart' show debugPrint;

import '../models/order_plan.dart';
import 'supabase_config.dart';

/// هل الخطأ لأن عمود من أعمدة الطلب (phase25) لسه مو موجود بقاعدة البيانات؟
/// يخلّي التطبيق يشتغل قبل تشغيل الملف (يحفظ الباقة بدون علامة البوابة).
bool isMissingOrderColumn(Object e) {
  final s = e.toString();
  return s.contains('requested_gate') || s.contains('upgrade_requested_at');
}

/// يحفظ الباقة اللي يبيها العميل لدعوة لسه ما تأكد دفعها. العميل يقدر
/// يغيّرها بحرية قبل الدفع (العمود requested_plan_tier مو محمي).
Future<void> saveRequestedOrder(String invitationId, OrderChoice order) async {
  try {
    await supabase.from('invitations').update({
      'requested_plan_tier': order.tier,
      'requested_gate': order.gate,
    }).eq('id', invitationId);
  } catch (e) {
    if (!isMissingOrderColumn(e)) rethrow;
    debugPrint('saveRequestedOrder without requested_gate: $e');
    await supabase.from('invitations').update({'requested_plan_tier': order.tier}).eq('id', invitationId);
  }
}

/// طلب ترقية لدعوة مدفوعة: يسجّل الباقة الجديدة ووقت الطلب، والأدمن
/// يشوفه بقائمة "الطلبات" ويفعّله بعد ما يوصل الفرق. يرجّع false لو ما
/// انحفظ (العميل يقدر يكمّل بالواتساب برقمه المرجعي).
Future<bool> requestUpgrade(String invitationId, OrderChoice to) async {
  try {
    await supabase.from('invitations').update({
      'requested_plan_tier': to.tier,
      'requested_gate': to.gate,
      'upgrade_requested_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', invitationId);
    return true;
  } catch (e) {
    debugPrint('requestUpgrade: $e');
    return false;
  }
}

/// للأدمن: يرفض طلب دعوة ما اندفعت (phase32_reject_invitation.sql). التصميم
/// ينحذف تلقائياً بعد 3 أيام.
Future<void> adminRejectInvitation(String invitationId) async {
  await supabase.rpc('admin_reject_invitation', params: {'p_invitation_id': invitationId});
}

/// للأدمن: يفعّل طلب دعوة (أول دفع أو ترقية) بالباقة والبوابة. يستخدم
/// admin_activate_order (phase25)، ولو الملف ما انشغّل يرجع للدوال
/// القديمة: admin_open_invitation ثم تخصيص التذاكر للبسيطة مع البوابة.
Future<void> adminActivateOrder({
  required String referenceCode,
  required String invitationId,
  required OrderChoice order,
}) async {
  try {
    await supabase.rpc('admin_activate_order', params: {
      'p_reference_code': referenceCode,
      'p_base': order.base,
      'p_gate': order.gate,
    });
    return;
  } catch (e) {
    final s = e.toString();
    final missing = s.contains('admin_activate_order') && (s.contains('PGRST202') || s.contains('does not exist') || s.contains('Could not find'));
    if (!missing) rethrow;
  }
  await supabase.rpc('admin_open_invitation', params: {'p_reference_code': referenceCode, 'p_plan_tier': order.tier});
  final row = await supabase.from('invitations').select('max_qr_tickets_override, hide_watermark').eq('id', invitationId).maybeSingle();
  final hide = row?['hide_watermark'] == true;
  final current = row?['max_qr_tickets_override'];
  int? tickets;
  if (order.needsTicketOverride) {
    tickets = current is num && current > 0 ? current.toInt() : order.gateTickets;
  } else if (order.tier == 'professional') {
    tickets = current is num ? current.toInt() : null;
  }
  await supabase.rpc('admin_set_invitation_overrides', params: {
    'p_invitation_id': invitationId,
    'p_max_qr_tickets': tickets,
    'p_hide_watermark': hide,
  });
}
