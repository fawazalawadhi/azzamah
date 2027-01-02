import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/template_model.dart' show planTierLabel, invitationAwaitingPayment, invitationShownTier, invitationReadyToPublish, invitationRejected, rejectedDeletionTime, rejectedNotice;
import '../providers/auth_provider.dart';
import '../providers/design_provider.dart';
import '../screens/admin/admin_awaiting_payment_screen.dart';
import '../screens/admin/admin_home_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/design_screen.dart';
import '../screens/manual_payment_screen.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';
import 'plan_lock_widget.dart';
import 'brand_ui.dart';
import 'social_links_strip.dart';

/// العرض الثابت المفضّل لـDrawer الشريط الجانبي (نفس القيمة تُستخدم بكل
/// شاشة تفتح AccountSidebar عشان يكون العرض موحّد بكل مكان).
const double kAccountSidebarWidth = 280;
// ملاحظة: خريطة تسميات الباقة انتقلت لـkPlanTierLabels/planTierLabel()
// بtemplate_model.dart - كانت هذي الخريطة المحلية ناقصة باقة 'plus'
// بالكامل، فأي عميل دافع لباقة "بلس" كان يشوف الكلمة الإنجليزية الخام
// "plus" هنا بدل اسم عربي (شارة هويته وقسم "باقتك الحالية" بالأسفل).

/// شريط جانبي يعرض هوية صاحب الحساب، إحصائيات سريعة عن دعواته، حالة كل
/// دعوة (بانتظار الدفع / تم الدفع وجاهزة للنشر / منشورة) مع زر الدفع أو
/// النشر لها، واختصارات (الدعم، تسجيل الخروج). زر "ترقية الباقة" العام
/// انشال: ما فيه باقة مجانية تترقّى، والدفع صار لكل دعوة من بطاقتها.
///
/// ⚠️ لا يوجد هنا اختصار "نسخ رابط بوابة الحارس" بالتصميم - رابط بوابة
/// الحارس نفسه ثابت (https://azzamah.com/guard) لكل الدعوات، لكن كل
/// دعوة عندها رمز حارس (guard_access_code) مختلف. المستخدم اللي عنده أكثر
/// من دعوة ما فيه معنى لـ"نسخ الرابط" هنا بدون تحديد أي دعوة بالضبط، فهذا
/// الاختصار مقصود إبقاؤه فقط داخل حوار بوابة الحارس الخاص بكل دعوة على حدة
/// (راجع _showGuardAccessDialog بـ my_invitations_screen.dart) بدل ما يكون
/// هنا بشكل عام وغامض.
///
/// الويدجت لا يفرض عرضاً معيناً على نفسه - يُستخدم دائماً داخل
/// Drawer(width: kAccountSidebarWidth) بأي شاشة تحتاج نفس المعلومات
/// (my_invitations_screen.dart وtemplate_gallery_screen.dart حالياً).
class AccountSidebar extends StatefulWidget {
  const AccountSidebar({super.key});

  @override
  State<AccountSidebar> createState() => _AccountSidebarState();
}

class _AccountSidebarState extends State<AccountSidebar> {
  bool _loading = true;
  bool _notLoggedIn = false;
  String? _errorMessage;

  String _email = '';
  // الباقة صارت لكل دعوة (مو للحساب). الشارة تعرض أعلى باقة مدفوعة بين
  // دعواتك، وقسم "باقة دعواتك" يعرض باقة كل دعوة على حدة.
  String _planTier = 'free';
  List<_InvitationPlan> _plans = [];
  int _invitationsCount = 0;
  int _guestsTotal = 0;
  int _rsvpTotal = 0;
  // الدعوة اللي قاعدين نحمّلها لفتحها (مؤشر بزرها، وما ينضغط زر ثاني).
  String? _openingId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _notLoggedIn = false;
      _errorMessage = null;
    });

    final user = supabase.auth.currentUser;
    if (user == null) {
      setState(() {
        _loading = false;
        _notLoggedIn = true;
      });
      return;
    }

    // عدّاد الشريك يتغيّر بعد كل نشر، فنحدّثه كل ما ينفتح الشريط.
    context.read<AuthProvider>().refreshPartnerStatus();

    try {
      // هوية الحساب
      final profileRow = await supabase
          .from('profiles')
          .select('email')
          .eq('id', user.id)
          .maybeSingle();

      // كل دعوات المستخدم مع باقة كل وحدة (باقة الحساب القديمة ما عاد
      // لها أي أثر).
      // rejected_at من phase32: لو الملف ما انشغّل نقرأ بدونه.
      const columns = 'id, plan_tier, payment_status, requested_plan_tier, reference_code, issued_by_partner, names:draft_json->>closingNamesText, title:draft_json->>titleText, published:draft_json->>isPublished';
      Future<List<dynamic>> readInvitations(String select) =>
          supabase.from('invitations').select(select).eq('owner_user_id', user.id);
      List<dynamic> invitationRows;
      try {
        // requested_gate من phase25: لو مو موجود نقرأ بدونه.
        invitationRows = await readInvitations('$columns, rejected_at, requested_gate');
      } catch (_) {
        try {
          invitationRows = await readInvitations('$columns, rejected_at');
        } catch (_) {
          invitationRows = await readInvitations(columns);
        }
      }

      final rowsList = invitationRows.cast<Map<String, dynamic>>();
      final invitationIds = rowsList.map((row) => row['id'] as String).toList();
      final plans = <_InvitationPlan>[
        for (var i = 0; i < rowsList.length; i++)
          _InvitationPlan(
            id: rowsList[i]['id'] as String,
            name: ((rowsList[i]['names'] as String?)?.trim().isNotEmpty ?? false)
                ? (rowsList[i]['names'] as String).trim()
                : ((rowsList[i]['title'] as String?)?.trim().isNotEmpty ?? false)
                    ? (rowsList[i]['title'] as String).trim()
                    : 'دعوة رقم ${i + 1}',
            tier: invitationShownTier(rowsList[i]),
            requestedTier: rowsList[i]['requested_plan_tier'] as String?,
            requestedGate: rowsList[i]['requested_gate'] == true,
            referenceCode: rowsList[i]['reference_code'] as String?,
            status: _statusOf(rowsList[i]),
            rejectedDeleteAt: rejectedDeletionTime(rowsList[i]),
          ),
      ];
      const order = ['free', 'standard', 'plus', 'professional'];
      var topTier = 'free';
      for (final p in plans) {
        if (p.status != _InvitationStatus.awaitingPayment && p.status != _InvitationStatus.rejected && order.indexOf(p.tier) > order.indexOf(topTier)) topTier = p.tier;
      }

      int guestsTotal = 0;
      int rsvpTotal = 0;

      if (invitationIds.isNotEmpty) {
        // الأعداد من الدالة (تشمل قوائم العملاء بدون أسماء، phase19)، ولو
        // القاعدة أقدم نجمع من الجدول مثل قبل.
        try {
          final sums = await supabase.rpc('owner_guest_summary', params: {
            'p_invitation_ids': invitationIds,
          }) as List;
          for (final row in sums) {
            guestsTotal += ((row['allowed_people'] as num?) ?? 0).toInt();
          }
        } catch (_) {
          final guestRows = await supabase
              .from('invitation_guests')
              .select('allowed_count')
              .inFilter('invitation_id', invitationIds);
          for (final row in (guestRows as List)) {
            guestsTotal += ((row['allowed_count'] as num?) ?? 0).toInt();
          }
        }

        // الأعداد من الدالة (تشمل دعوات العملاء بدون أسماء، phase18)، ولو
        // القاعدة أقدم نعدّ الصفوف مثل قبل.
        try {
          final sums = await supabase.rpc('owner_rsvp_summary', params: {
            'p_invitation_ids': invitationIds,
          }) as List;
          for (final row in sums) {
            rsvpTotal += ((row['responses'] as num?) ?? 0).toInt();
          }
        } catch (_) {
          final rsvpRows = await supabase
              .from('rsvp_responses')
              .select('id')
              .inFilter('invitation_id', invitationIds);
          rsvpTotal = (rsvpRows as List).length;
        }
      }

      if (!mounted) return;
      setState(() {
        _email = (profileRow?['email'] as String?) ?? user.email ?? '';
        _planTier = topTier;
        _plans = plans;
        _invitationsCount = invitationIds.length;
        _guestsTotal = guestsTotal;
        _rsvpTotal = rsvpTotal;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = 'تعذّر تحميل بيانات الحساب:\n$e';
      });
    }
  }

  Future<void> _openAdminPanel() async {
    Navigator.of(context).pop(); // نقفل الدراور أولاً قبل فتح لوحة الأدمن
    Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminHomeScreen()));
  }

  /// نفس منطق بطاقات "دعواتي": بانتظار الدفع، أو تأكد دفعها وصاحبها لسه
  /// ما ضغط نشر، أو منشورة.
  static _InvitationStatus _statusOf(Map row) {
    if (invitationRejected(row)) return _InvitationStatus.rejected;
    if (invitationAwaitingPayment(row)) return _InvitationStatus.awaitingPayment;
    if (invitationReadyToPublish(row, published: row['published'] == 'true')) return _InvitationStatus.readyToPublish;
    return _InvitationStatus.published;
  }

  /// صفحة الدفع لهذي الدعوة بالذات: رقمها المرجعي وباقتها المطلوبة جاهزين.
  void _openPayment(_InvitationPlan p) {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(
      MaterialPageRoute(
        builder: (_) => ManualPaymentScreen(
          referenceCode: p.referenceCode,
          initialTier: p.requestedTier,
          initialGate: p.requestedGate,
          invitationId: p.id,
        ),
      ),
    );
  }

  /// يفتح الدعوة بشاشة التصميم عشان صاحبها يضغط نشر (بعد تأكيد الدفع).
  Future<void> _openInvitation(_InvitationPlan p) async {
    final design = context.read<DesignProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _openingId = p.id);
    try {
      final row = await supabase.from('invitations').select().eq('id', p.id).single();
      await design.loadInvitationForEdit(row);
    } catch (e) {
      debugPrint('open invitation from sidebar failed: $e');
      if (mounted) setState(() => _openingId = null);
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر فتح هذه الدعوة')));
      return;
    }
    if (mounted) setState(() => _openingId = null);
    navigator.pop();
    navigator.push(MaterialPageRoute(builder: (_) => const DesignScreen()));
  }

  void _openAwaitingPayment() {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(MaterialPageRoute(builder: (_) => const AdminAwaitingPaymentScreen()));
  }

  Future<void> _openSupport() async {
    final uri = Uri.parse('https://wa.me/$kAzzamahWhatsapp');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر فتح واتساب')),
      );
    }
  }

  Future<void> _signOut() async {
    await supabase.auth.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
    );
  }

  Future<void> _goToLogin() async {
    Navigator.of(context).pop(); // نقفل الدراور أولاً
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isAdmin = auth.isAdmin;
    final partner = auth.partner;
    return Material(
      color: AppColors.pageBg,
      child: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.mulberry))
          : _notLoggedIn
          ? _NotLoggedInState(onLogin: _goToLogin)
          : _errorMessage != null
          ? SafeArea(child: _ErrorState(message: _errorMessage!, onRetry: _load))
          : ListView(
        padding: EdgeInsets.zero,
        children: [
          _IdentitySection(email: _email, planTier: _planTier),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isAdmin) ...[
                  _AdminShortcutTile(onTap: _openAdminPanel),
                  const SizedBox(height: 10),
                  _AwaitingPaymentShortcut(onTap: _openAwaitingPayment),
                  const SizedBox(height: 16),
                ],
                _StatsSection(
                  invitationsCount: _invitationsCount,
                  guestsTotal: _guestsTotal,
                  rsvpTotal: _rsvpTotal,
                ),
                const SizedBox(height: 16),
                if (partner != null) ...[
                  _PartnerSection(partner: partner),
                  const SizedBox(height: 16),
                ],
                _InvitationsStatusSection(
                  plans: _plans,
                  openingId: _openingId,
                  onPay: _openPayment,
                  onOpen: _openInvitation,
                ),
                const SizedBox(height: 16),
                Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      _ShortcutTile(
                        icon: Icons.support_agent_outlined,
                        label: 'الدعم',
                        onTap: _openSupport,
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.line),
                      _ShortcutTile(
                        icon: Icons.logout_rounded,
                        label: 'تسجيل الخروج',
                        color: AppColors.danger,
                        onTap: _signOut,
                      ),
                    ],
                  ),
                ),
                const SocialLinksStrip(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة اختصار "لوحة التحكم" - تظهر فقط للأدمن، بتصميم ذهبي متدرّج مميّز
/// (نفس درجات الذهبي المعتمدة بالموقع التسويقي) عشان تتميّز بوضوح عن باقي
/// اختصارات الشريط الجانبي العادية (الدعم، تسجيل الخروج).
class _AdminShortcutTile extends StatelessWidget {
  final VoidCallback onTap;
  const _AdminShortcutTile({required this.onTap});


  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            gradient: AppColors.goldGradient,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(color: AppColors.goldLogo.withValues(alpha: .35), blurRadius: 14, offset: const Offset(0, 6)),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.workspace_premium_rounded, color: AppColors.mulberryDeep, size: 20),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'لوحة التحكم',
                  style: TextStyle(color: AppColors.mulberryDeep, fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.mulberryDeep,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'أدمن',
                  style: TextStyle(color: AppColors.goldAccent, fontSize: 10.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// تظهر داخل الشريط الجانبي لما ما يكون فيه مستخدم مسجّل دخول أصلاً -
/// حالة متوقعة وطبيعية (مو خطأ تقني)، فما يصلح لها زر "إعادة المحاولة".
/// بدلها زر "تسجيل الدخول" يوديه فعلياً لشاشة الدخول.
class _NotLoggedInState extends StatelessWidget {
  final VoidCallback onLogin;
  const _NotLoggedInState({required this.onLogin});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SidebarHeader(child: SizedBox.shrink()),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.person_outline_rounded, color: AppColors.mulberrySoft, size: 40),
                  const SizedBox(height: 12),
                  const Text(
                    'سجّل دخولك لعرض حسابك',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.mulberryDeep, fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: onLogin,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.mulberry,
                      minimumSize: const Size(160, 48),
                      shape: const StadiumBorder(),
                    ),
                    child: const Text('تسجيل الدخول'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.textMuted, size: 36),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSoft, fontSize: 13)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
          ],
        ),
      ),
    );
  }
}

/// الرأس التوتي للقائمة: الشعار فوق، وتحته محتوى (هوية الحساب).
class _SidebarHeader extends StatelessWidget {
  final Widget child;
  const _SidebarHeader({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.mulberryDeep,
      padding: EdgeInsets.fromLTRB(18, MediaQuery.of(context).padding.top + 18, 18, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandTitle(iconSize: 32, fontSize: 24, color: AppColors.goldLogo),
          child,
        ],
      ),
    );
  }
}

class _IdentitySection extends StatelessWidget {
  final String email;
  final String planTier;
  const _IdentitySection({required this.email, required this.planTier});

  @override
  Widget build(BuildContext context) {
    final firstLetter = email.isNotEmpty ? email[0].toUpperCase() : '؟';

    return _SidebarHeader(
      child: Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: AppColors.goldAccent,
              child: Text(
                firstLetter,
                style: const TextStyle(color: AppColors.mulberryDeep, fontSize: 20, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    email,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: Colors.white),
                  ),
                  // ما فيه باقة مجانية للبيع، فالشارة تظهر بس لما يكون عنده
                  // دعوة مدفوعة ومفتوحة.
                  if (planTier != 'free') ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .14),
                        border: Border.all(color: AppColors.goldAccent.withValues(alpha: .45)),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'باقة ${planTierLabel(planTier)}',
                        style: const TextStyle(color: AppColors.goldAccent, fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsSection extends StatelessWidget {
  final int invitationsCount;
  final int guestsTotal;
  final int rsvpTotal;
  const _StatsSection({
    required this.invitationsCount,
    required this.guestsTotal,
    required this.rsvpTotal,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: _StatCard(label: 'الدعوات', value: invitationsCount, bg: Colors.white, fg: AppColors.mulberryDeep)),
        const SizedBox(width: 8),
        Expanded(child: _StatCard(label: 'الضيوف', value: guestsTotal, bg: Colors.white, fg: AppColors.mulberryDeep)),
        const SizedBox(width: 8),
        Expanded(child: _StatCard(label: 'الردود', value: rsvpTotal, bg: Colors.white, fg: AppColors.mulberryDeep)),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final int value;
  final Color bg;
  final Color fg;
  const _StatCard({required this.label, required this.value, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      // الثلاث بطاقات بنفس الشكل: أبيض بحلقة ذهبية رفيعة، الرقم توتي غامق.
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.goldLogo.withValues(alpha: .45)),
        boxShadow: [BoxShadow(color: AppColors.mulberryDeep.withValues(alpha: .05), blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Column(
        children: [
          Text('$value', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: fg)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
        ],
      ),
    );
  }
}

enum _InvitationStatus { awaitingPayment, readyToPublish, published, rejected }

class _InvitationPlan {
  final String id;
  final String name;
  final String tier;
  final String? requestedTier;
  final bool requestedGate;
  final String? referenceCode;
  final _InvitationStatus status;
  final DateTime? rejectedDeleteAt;
  const _InvitationPlan({
    required this.id,
    required this.name,
    required this.tier,
    required this.requestedTier,
    this.requestedGate = false,
    required this.referenceCode,
    required this.status,
    this.rejectedDeleteAt,
  });
}

/// "حالة دعواتك": بطاقة لكل دعوة فيها اسمها وباقتها وحالتها، ومعها الخطوة
/// اللي بعدها مباشرة: "إتمام الدفع" لو بانتظار الدفع، و"افتح الدعوة وانشرها"
/// لو تأكد دفعها. المنشورة ما تحتاج زر (إدارتها من "دعواتي").
class _InvitationsStatusSection extends StatelessWidget {
  final List<_InvitationPlan> plans;
  final String? openingId;
  final ValueChanged<_InvitationPlan> onPay;
  final ValueChanged<_InvitationPlan> onOpen;
  const _InvitationsStatusSection({
    required this.plans,
    required this.openingId,
    required this.onPay,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final waiting = plans.where((p) => p.status == _InvitationStatus.awaitingPayment).length;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.goldLogo.withValues(alpha: .35)),
        boxShadow: [BoxShadow(color: AppColors.mulberryDeep.withValues(alpha: .06), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: const BoxDecoration(gradient: AppColors.primaryGradient, shape: BoxShape.circle),
                child: const Icon(Icons.mail_outline_rounded, color: AppColors.goldAccent, size: 16),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('حالة دعواتك', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.mulberryDeep)),
              ),
              if (waiting > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.warningBg, borderRadius: BorderRadius.circular(999)),
                  child: Text(
                    '$waiting بانتظار الدفع',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.warning),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (plans.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text(
                'ما عندك دعوات بعد. اختر قالب وابدأ التصميم.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.5),
              ),
            )
          else
            for (final p in plans)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _InvitationStatusTile(
                  plan: p,
                  opening: openingId == p.id,
                  onPay: () => onPay(p),
                  onOpen: openingId == null ? () => onOpen(p) : null,
                ),
              ),
        ],
      ),
    );
  }
}

class _InvitationStatusTile extends StatelessWidget {
  final _InvitationPlan plan;
  final bool opening;
  final VoidCallback onPay;
  final VoidCallback? onOpen;
  const _InvitationStatusTile({required this.plan, required this.opening, required this.onPay, required this.onOpen});

  static const _amberBg = AppColors.warningBg;
  static const _amberFg = AppColors.warning;
  static const _greenBg = AppColors.successBg;
  static const _greenFg = AppColors.success;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, IconData icon, String statusText, String? hint) = switch (plan.status) {
      _InvitationStatus.awaitingPayment => (
          _amberBg,
          _amberFg,
          Icons.hourglass_top_rounded,
          'بانتظار الدفع',
          'رابطها ينفتح للضيوف بعد تأكيد الدفع',
        ),
      _InvitationStatus.readyToPublish => (
          _greenBg,
          _greenFg,
          Icons.verified_rounded,
          'تم الدفع',
          'افتحها واضغط نشر عشان ينفتح رابطها',
        ),
      _InvitationStatus.rejected => (
          AppColors.danger.withValues(alpha: .08),
          AppColors.danger,
          Icons.block_rounded,
          'مرفوضة',
          rejectedNotice(plan.rejectedDeleteAt),
        ),
      _InvitationStatus.published => (
          AppColors.mulberryTint,
          AppColors.mulberry,
          Icons.check_circle_rounded,
          'منشورة',
          null,
        ),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      // كل البطاقات بنفس الخلفية الفاتحة، والحالة تبين من لون الدائرة والنص
      // (بدل ثلاث خلفيات وردي وأصفر وأخضر).
      decoration: BoxDecoration(
        color: AppColors.pageBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: Border.all(color: fg.withValues(alpha: .25))),
                child: Icon(icon, color: fg, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      plan.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: AppColors.ink),
                    ),
                    const SizedBox(height: 3),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: statusText, style: TextStyle(color: fg, fontWeight: FontWeight.w800)),
                        if (plan.tier != 'free')
                          TextSpan(text: '  ·  باقة ${planTierLabel(plan.tier)}', style: const TextStyle(color: AppColors.textSoft, fontWeight: FontWeight.w600)),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (hint != null) ...[
            const SizedBox(height: 8),
            Text(hint, style: const TextStyle(fontSize: 11.5, color: AppColors.textSoft, height: 1.4)),
          ],
          if (plan.status == _InvitationStatus.awaitingPayment) ...[
            const SizedBox(height: 10),
            _TileButton(
              label: 'إتمام الدفع',
              icon: Icons.account_balance_wallet_outlined,
              gradient: AppColors.goldGradient,
              fg: AppColors.mulberryDeep,
              onTap: onPay,
            ),
          ],
          if (plan.status == _InvitationStatus.readyToPublish) ...[
            const SizedBox(height: 10),
            _TileButton(
              label: 'افتح الدعوة وانشرها',
              icon: Icons.rocket_launch_outlined,
              gradient: AppColors.primaryGradient,
              fg: Colors.white,
              loading: opening,
              onTap: onOpen,
            ),
          ],
        ],
      ),
    );
  }
}

/// زر بطاقة الدعوة: متدرّج، بارتفاع مريح للمس، مع ضغطة تنكمش شوي.
class _TileButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final Gradient gradient;
  final Color fg;
  final bool loading;
  final VoidCallback? onTap;
  const _TileButton({
    required this.label,
    required this.icon,
    required this.gradient,
    required this.fg,
    required this.onTap,
    this.loading = false,
  });

  @override
  State<_TileButton> createState() => _TileButtonState();
}

class _TileButtonState extends State<_TileButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null && !widget.loading;
    return AnimatedScale(
      scale: _pressed ? .97 : 1,
      duration: const Duration(milliseconds: 120),
      child: Opacity(
        opacity: enabled || widget.loading ? 1 : .6,
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              gradient: widget.gradient,
              borderRadius: BorderRadius.circular(999),
              boxShadow: [BoxShadow(color: AppColors.mulberryDeep.withValues(alpha: .14), blurRadius: 8, offset: const Offset(0, 3))],
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: enabled ? widget.onTap : null,
              onHighlightChanged: (v) => setState(() => _pressed = v),
              child: SizedBox(
                height: 44,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (widget.loading)
                      SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: widget.fg))
                    else
                      Icon(widget.icon, size: 18, color: widget.fg),
                    const SizedBox(width: 8),
                    Text(
                      widget.label,
                      style: TextStyle(fontFamily: 'Tajawal', fontSize: 13.5, fontWeight: FontWeight.w800, color: widget.fg),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// اختصار الأدمن لشاشة "بانتظار الدفع" (مفتاح فتح الدعوة لكل وحدة).
class _AwaitingPaymentShortcut extends StatelessWidget {
  final VoidCallback onTap;
  const _AwaitingPaymentShortcut({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.goldLogo.withValues(alpha: .6), width: 1.2),
          ),
          child: const Row(
            children: [
              Icon(Icons.lock_open_rounded, color: AppColors.mulberry, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'بانتظار الدفع · فتح الدعوات',
                  style: TextStyle(color: AppColors.mulberryDeep, fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
              ),
              Icon(Icons.chevron_left_rounded, color: AppColors.mulberrySoft),
            ],
          ),
        ),
      ),
    );
  }
}

/// بطاقة حساب الشريك: الباقة المتفق عليها و"استخدمت X من Y" مع شريط تقدّم،
/// وتنبيه لو الحساب موقوف أو وصل للحد.
class _PartnerSection extends StatelessWidget {
  final PartnerStatus partner;
  const _PartnerSection({required this.partner});

  @override
  Widget build(BuildContext context) {
    final progress = partner.limit <= 0 ? 1.0 : (partner.used / partner.limit).clamp(0.0, 1.0);
    final full = partner.limitReached;
    final String? notice = !partner.active
        ? 'حسابك كشريك موقوف مؤقتاً. تواصل مع عزّامة.'
        : full
            ? 'وصلت للحد المتفق عليه. تواصل مع عزّامة لزيادة العدد.'
            : null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.mulberryTint, width: 1.5),
        boxShadow: [BoxShadow(color: AppColors.mulberryDeep.withValues(alpha: .05), blurRadius: 12, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.handshake_outlined, color: AppColors.mulberry, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('حساب شريك', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.mulberryDeep)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: AppColors.successBg, borderRadius: BorderRadius.circular(999)),
                child: Text(
                  'باقة ${planTierLabel(partner.planTier)}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.success),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'استخدمت ${partner.used} من ${partner.limit} دعوة',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: AppColors.mulberryTint,
              color: full || !partner.active ? AppColors.danger : AppColors.mulberry,
            ),
          ),
          if (notice != null) ...[
            const SizedBox(height: 10),
            Text(notice, style: const TextStyle(fontSize: 12.5, color: AppColors.danger, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => showPartnerContactDialog(context, body: notice),
              icon: const Icon(Icons.chat_outlined, size: 18),
              label: const Text('تواصل مع عزّامة'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.mulberry,
                side: const BorderSide(color: AppColors.mulberry),
                shape: const StadiumBorder(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;
  const _ShortcutTile({required this.icon, required this.label, required this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    final tileColor = color ?? AppColors.mulberryDeep;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      minTileHeight: 52,
      leading: Icon(icon, color: tileColor, size: 21),
      title: Text(label, style: TextStyle(color: tileColor, fontSize: 14, fontWeight: FontWeight.w700)),
      trailing: Icon(Icons.chevron_left_rounded, color: tileColor.withValues(alpha: .5)),
      onTap: onTap,
    );
  }
}
