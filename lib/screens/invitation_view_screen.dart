import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/invitation_draft.dart';
import '../providers/design_provider.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';
import '../widgets/live_preview.dart';

/// شاشة معاينة (للمصمم فقط - القسم ٦): من هذا الرابط
/// (azzamah.com/i/ahmad-sara-abc123 على تطبيق فلاتر نفسه) كانت هذي الشاشة
/// قديماً هي اللي يفتحها الضيف مباشرة. من الآن رابط الضيف الفعلي أصبح
/// ملف HTML ثابت عبر invite.azzamah.com (راجع
/// StorageService.guestUrlForSlug و DesignProvider.publish)، وما عاد
/// يمر بهذا المسار إطلاقاً. أبقيناها موجودة فقط كمعاينة احتياطية داخل
/// تطبيق فلاتر (مثلاً لو المصمم بغى يشوف شكل الدعوة "الحي" بفلاتر
/// قبل ما ينشر) - بدون أي حاجة لتغييرها، تجلب بيانات الدعوة من
/// public.invitations حسب [slug] (سياسة RLS "anyone can view published
/// invitations" تسمح بهذا) وتعرضها للقراءة فقط عبر نفس [LivePreview]
/// المستخدمة أثناء التصميم.
class InvitationViewScreen extends StatefulWidget {
  final String slug;
  const InvitationViewScreen({super.key, required this.slug});

  @override
  State<InvitationViewScreen> createState() => _InvitationViewScreenState();
}

class _InvitationViewScreenState extends State<InvitationViewScreen> {
  bool _loading = true;
  bool _notFound = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      // عبر دالة get_public_invitation (المرحلة 2 من إصلاحات الأمان): ترجع
      // المعرّف ومحتوى الدعوة فقط، بدل قراءة صف الدعوة كامل من الجدول.
      final rows = await supabase.rpc('get_public_invitation', params: {'p_slug': widget.slug}) as List;
      final row = rows.isEmpty ? null : rows.first as Map<String, dynamic>;
      if (!mounted) return;
      if (row == null) {
        setState(() {
          _notFound = true;
          _loading = false;
        });
        return;
      }
      final draft = InvitationDraft.fromJson(row['draft_json'] as Map<String, dynamic>);
      context.read<DesignProvider>().loadDraftForViewing(draft, invitationId: row['id'] as String);
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _notFound = true;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_notFound) {
      return Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: AppColors.softGradient),
          child: const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'هذه الدعوة غير موجودة أو تم حذفها.\nتأكد من الرابط وحاول مرة أخرى.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16),
              ),
            ),
          ),
        ),
      );
    }
    return const Scaffold(body: LivePreview());
  }
}
