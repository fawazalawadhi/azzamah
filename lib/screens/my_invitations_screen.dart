import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:azzamah/screens/rsvp_responses_screen.dart';
import '../providers/design_provider.dart';
import '../services/storage_service.dart';
import '../services/supabase_config.dart';
import 'auth/login_screen.dart';
import 'design_screen.dart';
import 'guest_list_manager_screen.dart';
import '../theme/app_theme.dart';
import '../widgets/account_sidebar.dart';

class MyInvitationsScreen extends StatefulWidget {
  const MyInvitationsScreen({super.key});

  @override
  State<MyInvitationsScreen> createState() => _MyInvitationsScreenState();
}

class _MyInvitationsScreenState extends State<MyInvitationsScreen> {
  bool loading = true;
  bool _notLoggedIn = false;
  List invitations = [];

  // نظام الباقات (باقة لكل دعوة) - بند 3 بالمرحلة 3 بخطة التنفيذ: كل
  // دعوة عندها guard_access_code افتراضياً بغض النظر عن باقتها (عمود
  // بقاعدة البيانات بقيمة افتراضية دايماً)، فالتحقق الوحيد من إن باقة
  // الدعوة أصلاً تسمح ببوابة الحارس (بلس/احترافية) لازم يصير هنا بالتطبيق
  // قبل ما نعرض الرمز/الرابط لصاحب الدعوة أصلاً.
  Map<String, bool> _allowGuardGateByTier = {};

  @override
  void initState() {
    super.initState();
    loadInvitations();
    _loadPlanGuardGateFlags();
  }

  Future<void> _loadPlanGuardGateFlags() async {
    try {
      final rows = await supabase.from('plan_limits').select('tier, allow_guard_gate');
      final map = <String, bool>{};
      for (final r in (rows as List)) {
        map[r['tier'] as String] = r['allow_guard_gate'] as bool? ?? false;
      }
      if (mounted) setState(() => _allowGuardGateByTier = map);
    } catch (_) {
      // فشل التحميل: نترك الخريطة فاضية - _showGuardAccessDialog تعيد
      // المحاولة عند أول ضغطة بدل ما تفتح البوابة بالخطأ لغير المخوّل.
    }
  }

  Future<void> loadInvitations() async {
    try {
      final user = supabase.auth.currentUser;

      if (user == null) {
        setState(() {
          loading = false;
          _notLoggedIn = true;
        });
        return;
      }

      final rows = await supabase
          .from('invitations')
          .select()
          .eq('owner_user_id', user.id);

      setState(() {
        invitations = rows;
        loading = false;
      });
    } catch (e) {
      debugPrint(e.toString());

      setState(() {
        loading = false;
      });
    }
  }

  Future<void> _showGuardAccessDialog(Map invitation) async {
    if (_allowGuardGateByTier.isEmpty) {
      await _loadPlanGuardGateFlags();
      if (!mounted) return;
    }
    final tier = invitation['plan_tier'] as String? ?? 'free';
    final allowed = _allowGuardGateByTier[tier] ?? false;
    if (!allowed) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('بوابة الحارس غير متاحة لباقتك الحالية'),
          content: const Text(
            'بوابة الحارس متاحة بالباقة بلس (بحد 5 تذاكر) أو الباقة الاحترافية (بحد كامل). '
            'رقّي باقة هذي الدعوة للاستفادة منها.',
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('حسناً'))],
        ),
      );
      return;
    }

    final code = invitation['guard_access_code'] as String?;
    if (code == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هذه الدعوة ما فيها رمز حارس، حدّث الصفحة وحاول مرة ثانية')),
      );
      return;
    }
    const guardLink = 'https://azzamah.com/guard';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('بوابة الحارس'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'أرسل هذين الشيئين لحارس القاعة (يفضّل كل واحد برسالة منفصلة لأمان أكثر):',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            const Text('١) رابط بوابة الحضور:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            const SizedBox(height: 4),
            _CopyRow(
              value: guardLink,
              onCopy: () {
                Clipboard.setData(const ClipboardData(text: guardLink));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الرابط')));
              },
            ),
            const SizedBox(height: 16),
            const Text('٢) الرمز السري لهذي الدعوة:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            const SizedBox(height: 4),
            _CopyRow(
              value: code,
              onCopy: () {
                Clipboard.setData(ClipboardData(text: code));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الرمز')));
              },
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  /// رابط سري لصاحب المناسبة (العميل اللي ما عنده حساب) يشوف فيه الردود
  /// برمز من 4 أرقام. الرابط والرمز ينشؤون أول مرة من السيرفر
  /// (owner_link_get في security-fix/phase4_owner_link.sql).
  Future<void> _showOwnerLinkDialog(Map invitation, {bool reset = false}) async {
    Map<String, dynamic>? row;
    try {
      final rows = await supabase.rpc('owner_link_get', params: {
        'p_invitation_id': invitation['id'],
        'p_reset': reset,
      }) as List;
      if (rows.isNotEmpty) row = rows.first as Map<String, dynamic>;
    } catch (e) {
      debugPrint(e.toString());
    }
    if (!mounted) return;
    if (row == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر تجهيز رابط العميل، حاول مرة ثانية')),
      );
      return;
    }
    final link = 'https://azzamah.com/r/${row['token']}';
    final pin = '${row['pin']}';
    final message = 'رابط متابعة ردود ضيوفك:\n$link\n\nالرمز: $pin';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رابط العميل للردود'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'أرسل الرابط والرمز لصاحب المناسبة. يفتح الرابط ويكتب الرمز ويشوف الردود أول بأول ويحمّلها كملف Excel، بدون ما يسجّل حساب.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 16),
            const Text('الرابط:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            const SizedBox(height: 4),
            _CopyRow(
              value: link,
              onCopy: () {
                Clipboard.setData(ClipboardData(text: link));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الرابط')));
              },
            ),
            const SizedBox(height: 12),
            const Text('الرمز:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
            const SizedBox(height: 4),
            _CopyRow(
              value: pin,
              onCopy: () {
                Clipboard.setData(ClipboardData(text: pin));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الرمز')));
              },
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.send_outlined, size: 18),
                label: const Text('نسخ رسالة جاهزة للواتساب'),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: message));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الرسالة')));
                },
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: ctx,
                builder: (c) => AlertDialog(
                  title: const Text('تغيير الرابط والرمز؟'),
                  content: const Text('الرابط القديم بيوقف يشتغل، ولازم ترسل الجديد للعميل.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('غيّرهم')),
                  ],
                ),
              );
              if (ok != true || !ctx.mounted) return;
              Navigator.pop(ctx);
              await _showOwnerLinkDialog(invitation, reset: true);
            },
            child: const Text('تغيير الرابط والرمز'),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  /// بيانات الدعوة تنحذف تلقائياً بعد يوم المناسبة بـ 30 يوم
  /// (security-fix/phase5_auto_delete.sql + media-worker). نعرض التاريخ بعد
  /// المناسبة عشان صاحب الحساب يحمّل الردود قبلها.
  Widget? _deletionNotice(Map invitation) {
    var draft = invitation['draft_json'];
    if (draft is String) {
      try {
        draft = jsonDecode(draft);
      } catch (_) {
        return null;
      }
    }
    if (draft is! Map) return null;
    final raw = draft['eventDate'];
    if (raw is! String || raw.length < 10) return null;
    final event = DateTime.tryParse(raw.substring(0, 10));
    if (event == null) return null;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (!today.isAfter(event)) return null;

    final deleteOn = event.add(const Duration(days: 30));
    final daysLeft = deleteOn.difference(today).inDays;
    final soon = daysLeft <= 7;
    final dateText = '${deleteOn.day}/${deleteOn.month}/${deleteOn.year}';
    final text = daysLeft <= 0
        ? 'بيانات هذي الدعوة بتنحذف خلال يوم. حمّل الردود الآن من «رابط العميل للردود».'
        : 'بيانات هذي الدعوة (الضيوف والردود والصور) بتنحذف تلقائياً يوم $dateText. حمّل الردود قبلها من «رابط العميل للردود».';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: soon ? const Color(0xFFFFF4DC) : AppColors.mulberryTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.schedule_rounded, size: 18, color: soon ? const Color(0xFF8A5A00) : AppColors.mulberry),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12.5, height: 1.5, color: soon ? const Color(0xFF8A5A00) : AppColors.ink),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(Map invitation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الدعوة'),
        content: const Text(
          'هل أنت متأكد من حذف الدعوة؟\n\nلا يمكن التراجع عن هذه العملية.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

// إظهار مؤشر التحميل
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(),
      ),
    );

    final design = context.read<DesignProvider>();

    try {
      await design.deleteInvitation(invitation['id'], invitationRow: invitation is Map<String, dynamic> ? invitation : Map<String, dynamic>.from(invitation));

      if (mounted) Navigator.pop(context); // إغلاق مؤشر التحميل

      setState(() {
        invitations.removeWhere((e) => e['id'] == invitation['id']);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حذف الدعوة بنجاح'),
        ),
      );
    } catch (e) {
      if (mounted) Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('فشل الحذف: $e'),
        ),
      );
    }

  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    // الشريط الجانبي دائماً Drawer قابل للسحب (بغض النظر عن عرض الشاشة) -
    // يُفتح من زر الهامبرغر بالـ AppBar. **ملاحظة مهمة:** بمجرد تعريف
    // drawer هنا، فلاتر يعطي أولوية تلقائية لأيقونة الهامبرغر على سهم
    // الرجوع التلقائي بالـ leading - حتى مع كون هذي الشاشة مفتوحة دائماً
    // بـNavigator.push من معرض القوالب (يعني ما فيه سهم رجوع كان يظهر
    // إطلاقاً رغم قابلية الرجوع فعلياً). الحل: سهم رجوع صريح بـleading،
    // وأيقونة القائمة انتقلت لـactions بدل ما تختفي.
    return Scaffold(
      appBar: AppBar(
        leading: Navigator.canPop(context) ? const BackButton() : null,
        title: const Text("دعواتي"),
        actions: [
          Builder(
            builder: (ctx) => IconButton(
              icon: const Icon(Icons.menu),
              tooltip: 'القائمة',
              onPressed: () => Scaffold.of(ctx).openDrawer(),
            ),
          ),
        ],
      ),
      drawer: const Drawer(width: kAccountSidebarWidth, child: AccountSidebar()),
      body: _buildInvitationsList(),
    );
  }

  /// اسم العرض لبطاقة الدعوة: اسم/أسماء صاحب المناسبة الفعلي كما كتبه
  /// بالقسم الثاني بالتصميم (قسم "اسم/أسماء صاحب المناسبة" -
  /// closingNamesText، مثال: "أحمد & سارة") بدل رقم تسلسلي عام بلا معنى
  /// ("دعوة رقم 3") ما يفرّق فيه المستخدم بين دعواته المتعددة أبداً.
  /// يرجع للترقيم القديم فقط لو الاسم فاضي فعلاً (دعوة لسه ما كُتب فيها
  /// اسم بهذا القسم).
  String _displayNameFor(Map invitation, int index) {
    final draftJson = invitation['draft_json'];
    if (draftJson is Map) {
      final names = (draftJson['closingNamesText'] as String?)?.trim();
      if (names != null && names.isNotEmpty) return names;
    }
    return "دعوة رقم ${index + 1}";
  }

  Widget _buildInvitationsList() {
    return Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/homescreen.jpg'),
            fit: BoxFit.cover,
          ),
        ),
        child: _notLoggedIn
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.person_outline_rounded, size: 70, color: Colors.white70),
                    const SizedBox(height: 16),
                    const Text(
                      "سجّل دخولك لعرض دعواتك",
                      style: TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                      ),
                      child: const Text('تسجيل الدخول'),
                    ),
                  ],
                ),
              )
            : invitations.isEmpty
            ? const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.mail_outline_rounded,
                size: 70,
                color: Colors.white70,
              ),
              SizedBox(height: 16),
              Text(
                "ليس لديك أي دعوات منشورة",
                style: TextStyle(
                  fontSize: 18,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        )
            : ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: invitations.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (_, index) {
            final invitation = invitations[index];
            final isPending = invitation['payment_status'] == 'pending';

            return Stack(
              children: [
                Card(
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: isPending ? null : () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RsvpResponsesScreen(
                        slug: invitation["slug"],
                      ),
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const CircleAvatar(
                            radius: 22,
                            child: Icon(Icons.mail_outline),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _displayNameFor(invitation, index),
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),

                      const SizedBox(height: 16),

                      Text(
                        StorageService.guestUrlForSlug(invitation["slug"]),
                        style: const TextStyle(
                          color: Colors.grey,
                          fontSize: 13,
                        ),
                      ),

                      if (_deletionNotice(invitation) != null) ...[
                        const SizedBox(height: 10),
                        _deletionNotice(invitation)!,
                      ],

                      const SizedBox(height: 14),

                      Row(
                        children: [
                          Icon(
                            Icons.bar_chart_rounded,
                            size: 18,
                            color: Colors.blue,
                          ),
                          const SizedBox(width: 6),
                          const Text("عرض الردود"),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          IconButton(
                            tooltip: "قائمة الضيوف",
                            icon: const Icon(Icons.people_outline),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => GuestListManagerScreen(
                                    invitationId: invitation["id"],
                                    invitationSlug: invitation["slug"],
                                  ),
                                ),
                              );
                            },
                          ),
                          IconButton(
                            tooltip: "رابط العميل للردود",
                            icon: const Icon(Icons.link_rounded),
                            onPressed: isPending ? null : () => _showOwnerLinkDialog(invitation),
                          ),
                          IconButton(
                            tooltip: "بوابة الحارس",
                            icon: const Icon(Icons.shield_outlined, color: AppColors.blueDeep),
                            onPressed: () => _showGuardAccessDialog(invitation),
                          ),
                          IconButton(
                            tooltip: "تعديل",
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () async {
                              final design = context.read<DesignProvider>();

                              await design.loadInvitationForEdit(invitation);

                              if (!context.mounted) return;

                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const DesignScreen(),
                                ),
                              );
                            },
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Colors.red,
                            ),
                            tooltip: 'حذف',
                            onPressed: () => _confirmDelete(invitation),
                          ),
                          IconButton(
                            tooltip: "نسخ الرابط",
                            icon: const Icon(Icons.copy_rounded),
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(
                                  text: StorageService.guestUrlForSlug(invitation["slug"]),
                                ),
                              );

                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("تم نسخ الرابط"),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
                if (isPending)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('سيتم إتاحة الدعوة بعد تأكيد الدفع')),
                        );
                      },
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Container(
                          color: Colors.black.withOpacity(0.6),
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 20),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(Icons.lock, color: Colors.redAccent, size: 34),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'سيتم إتاحة الدعوة بعد تأكيد الدفع',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  const SizedBox(height: 14),
                                  // زر حذف صريح بجانب حالة القفل - قبل هذا
                                  // ما كان فيه أي طريقة لحذف دعوة معلَّقة
                                  // (بانتظار تأكيد الدفع) غير أزرار البطاقة
                                  // اللي القفل يغطيها بالكامل. onPressed هنا
                                  // يستدعي نفس _confirmDelete اللي يحذف صف
                                  // القاعدة + كل الأصول المرفوعة (صور/فيديو/
                                  // صوت) معاً - راجع تصحيح deleteInvitation
                                  // بـdesign_provider.dart.
                                  OutlinedButton.icon(
                                    onPressed: () => _confirmDelete(invitation),
                                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 18),
                                    label: const Text('حذف الدعوة', style: TextStyle(color: Colors.white)),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: Colors.redAccent),
                                      backgroundColor: Colors.white.withOpacity(0.08),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      );
  }

}

/// سطر يعرض قيمة (رابط أو رمز) مع زر نسخ بجانبها - يُستخدم بحوار بوابة الحارس
class _CopyRow extends StatelessWidget {
  final String value;
  final VoidCallback onCopy;
  const _CopyRow({required this.value, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.beige,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(icon: const Icon(Icons.copy, size: 18), onPressed: onCopy),
        ],
      ),
    );
  }
}