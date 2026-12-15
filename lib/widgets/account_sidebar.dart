import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/template_model.dart' show planTierLabel, invitationAwaitingPayment, invitationShownTier;
import '../providers/auth_provider.dart';
import '../screens/admin/admin_home_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/manual_payment_screen.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';
import 'plan_lock_widget.dart';
import 'brand_ui.dart';

/// العرض الثابت المفضّل لـDrawer الشريط الجانبي (نفس القيمة تُستخدم بكل
/// شاشة تفتح AccountSidebar عشان يكون العرض موحّد بكل مكان).
const double kAccountSidebarWidth = 280;
// ملاحظة: خريطة تسميات الباقة انتقلت لـkPlanTierLabels/planTierLabel()
// بtemplate_model.dart - كانت هذي الخريطة المحلية ناقصة باقة 'plus'
// بالكامل، فأي عميل دافع لباقة "بلس" كان يشوف الكلمة الإنجليزية الخام
// "plus" هنا بدل اسم عربي (شارة هويته وقسم "باقتك الحالية" بالأسفل).

/// شريط جانبي يعرض هوية صاحب الحساب، إحصائيات سريعة عن دعواته، حالة باقته،
/// واختصارات (الدعم، تسجيل الخروج).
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
      final invitationRows = await supabase
          .from('invitations')
          .select('id, plan_tier, payment_status, requested_plan_tier, names:draft_json->>closingNamesText')
          .eq('owner_user_id', user.id);

      final rowsList = (invitationRows as List).cast<Map<String, dynamic>>();
      final invitationIds = rowsList.map((row) => row['id'] as String).toList();
      final plans = <_InvitationPlan>[
        for (var i = 0; i < rowsList.length; i++)
          _InvitationPlan(
            name: ((rowsList[i]['names'] as String?)?.trim().isNotEmpty ?? false)
                ? (rowsList[i]['names'] as String).trim()
                : 'دعوة رقم ${i + 1}',
            tier: invitationShownTier(rowsList[i]),
            awaitingPayment: invitationAwaitingPayment(rowsList[i]),
          ),
      ];
      const order = ['free', 'standard', 'plus', 'professional'];
      var topTier = 'free';
      for (final p in plans) {
        if (!p.awaitingPayment && order.indexOf(p.tier) > order.indexOf(topTier)) topTier = p.tier;
      }

      int guestsTotal = 0;
      int rsvpTotal = 0;

      if (invitationIds.isNotEmpty) {
        final guestRows = await supabase
            .from('invitation_guests')
            .select('allowed_count')
            .inFilter('invitation_id', invitationIds);

        for (final row in (guestRows as List)) {
          guestsTotal += ((row['allowed_count'] as num?) ?? 0).toInt();
        }

        final rsvpRows = await supabase
            .from('rsvp_responses')
            .select('id')
            .inFilter('invitation_id', invitationIds);

        rsvpTotal = (rsvpRows as List).length;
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

  void _showUpgradeDialog() {
    // شاشة الدفع اليدوي اليمني الفعلية (حسابات التحويل + آلية الإثبات +
    // مهلة التفعيل + سياسة الاسترجاع) - حلّت محل رابط واتساب المؤقت بعد
    // قرار الفريق النهائي.
    Navigator.push(context, MaterialPageRoute(builder: (_) => const ManualPaymentScreen()));
  }

  Future<void> _openSupport() async {
    final uri = Uri.parse('mailto:support@azzamah.com');
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر فتح تطبيق البريد')),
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
                _PlanSection(
                  plans: _plans,
                  onUpgrade: _showUpgradeDialog,
                  // الشريك باقته متفق عليها، فما نعرض له زر ترقية.
                  allowUpgrade: partner == null,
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
                      const Divider(height: 1, indent: 16, endIndent: 16, color: Color(0xFFECE3E9)),
                      _ShortcutTile(
                        icon: Icons.logout_rounded,
                        label: 'تسجيل الخروج',
                        color: const Color(0xFFB3261E),
                        onTap: _signOut,
                      ),
                    ],
                  ),
                ),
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

  static const _goldDark = Color(0xFFD9A63F);
  static const _goldLight = AppColors.goldLogo;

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
            gradient: const LinearGradient(
              begin: Alignment.centerRight,
              end: Alignment.centerLeft,
              colors: [_goldDark, _goldLight],
            ),
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(color: _goldDark.withOpacity(0.35), blurRadius: 14, offset: const Offset(0, 6)),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.workspace_premium_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'لوحة التحكم',
                  style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w800),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.25),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'أدمن',
                  style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800),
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
            const Icon(Icons.error_outline, color: Colors.grey, size: 36),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey, fontSize: 13)),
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
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      planTierLabel(planTier),
                      style: const TextStyle(color: AppColors.goldAccent, fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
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
        Expanded(child: _StatCard(label: 'الدعوات', value: invitationsCount, bg: AppColors.mulberryTint, fg: AppColors.mulberry)),
        const SizedBox(width: 8),
        Expanded(child: _StatCard(label: 'الضيوف', value: guestsTotal, bg: const Color(0xFFE3F5EE), fg: const Color(0xFF166534))),
        const SizedBox(width: 8),
        Expanded(child: _StatCard(label: 'الردود', value: rsvpTotal, bg: const Color(0xFFFFF4DC), fg: const Color(0xFF8A5A00))),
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
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          Text('$value', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: fg)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
        ],
      ),
    );
  }
}

class _InvitationPlan {
  final String name;
  final String tier;
  final bool awaitingPayment;
  const _InvitationPlan({required this.name, required this.tier, required this.awaitingPayment});
}

class _PlanSection extends StatelessWidget {
  final List<_InvitationPlan> plans;
  final VoidCallback onUpgrade;
  final bool allowUpgrade;
  const _PlanSection({required this.plans, required this.onUpgrade, this.allowUpgrade = true});

  @override
  Widget build(BuildContext context) {
    // زر الترقية يظهر لو فيه دعوة مجانية (أو ما فيه دعوات أصلاً).
    final canUpgrade = allowUpgrade && (plans.isEmpty || plans.any((p) => p.tier == 'free' && !p.awaitingPayment));
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: AppColors.mulberryDeep.withValues(alpha: .05), blurRadius: 12, offset: const Offset(0, 3))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('باقة دعواتك', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.mulberryDeep)),
          const SizedBox(height: 8),
          if (plans.isEmpty)
            const Text('ما عندك دعوات بعد', style: TextStyle(fontSize: 12.5, color: Color(0xFF8A7D86)))
          else
            for (final p in plans)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: AppColors.ink)),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                      decoration: BoxDecoration(
                        color: p.awaitingPayment
                            ? const Color(0xFFFFF4DC)
                            : (p.tier == 'free' ? AppColors.mulberryTint : const Color(0xFFE3F5EE)),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        p.awaitingPayment ? '${planTierLabel(p.tier)} · بانتظار الدفع' : planTierLabel(p.tier),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: p.awaitingPayment
                              ? const Color(0xFF8A5A00)
                              : (p.tier == 'free' ? AppColors.mulberry : const Color(0xFF166534)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          if (canUpgrade) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onUpgrade,
              icon: const Icon(Icons.workspace_premium_rounded, size: 18),
              label: const Text('ترقية الباقة'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.goldAccent,
                foregroundColor: const Color(0xFF2B1A12),
                minimumSize: const Size.fromHeight(46),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ),
          ],
        ],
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
                decoration: BoxDecoration(color: const Color(0xFFE3F5EE), borderRadius: BorderRadius.circular(999)),
                child: Text(
                  'باقة ${planTierLabel(partner.planTier)}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF166534)),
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
              color: full || !partner.active ? const Color(0xFFB3261E) : AppColors.mulberry,
            ),
          ),
          if (notice != null) ...[
            const SizedBox(height: 10),
            Text(notice, style: const TextStyle(fontSize: 12.5, color: Color(0xFFB3261E), fontWeight: FontWeight.w600)),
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
