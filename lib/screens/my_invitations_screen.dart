import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:azzamah/screens/rsvp_responses_screen.dart';
import '../providers/auth_provider.dart';
import '../providers/design_provider.dart';
import '../services/storage_service.dart';
import '../services/supabase_config.dart';
import 'auth/login_screen.dart';
import 'design_screen.dart';
import 'guest_list_manager_screen.dart';
import 'manual_payment_screen.dart';
import '../theme/app_theme.dart';
import '../models/order_plan.dart';
import '../widgets/customer_plan_bar.dart';
import '../widgets/account_sidebar.dart';
import '../widgets/brand_ui.dart';
import '../widgets/smart_image.dart';
import '../models/template_model.dart';

class MyInvitationsScreen extends StatefulWidget {
  const MyInvitationsScreen({super.key});

  @override
  State<MyInvitationsScreen> createState() => _MyInvitationsScreenState();
}

class _MyInvitationsScreenState extends State<MyInvitationsScreen> {
  bool loading = true;
  bool _notLoggedIn = false;
  bool _loadFailed = false;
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
        if (!mounted) return;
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

      if (!mounted) return;
      setState(() {
        _notLoggedIn = false;
        _loadFailed = false;
        invitations = rows;
        loading = false;
      });
    } catch (e) {
      debugPrint(e.toString());

      if (!mounted) return;
      // لو القائمة ظاهرة (سحب للتحديث) نخليها ونكتفي برسالة.
      if (invitations.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذّر تحديث الدعوات')));
      }
      setState(() {
        loading = false;
        _loadFailed = invitations.isEmpty;
      });
    }
  }

  Future<void> _showGuardAccessDialog(Map invitation) async {
    // دعوة عميل اختار كلمة مروره على رابطه: رمز البوابة صار عنده
    // (phase20_client_gate.sql) ورمز الدعوة القديم ما يفتح البوابة.
    final isClient = ((invitation['client_name'] as String?) ?? '').trim().isNotEmpty;
    if (isClient && invitation['owner_view_claimed_at'] != null) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('رمز البوابة عند العميل'),
          content: const Text(
            'العميل استلم رابطه واختار كلمة مروره، فصار رمز بوابة الحارس عنده على رابطه، '
            'يرسله للحارس ويقدر يغيّره. الرمز القديم لهذي الدعوة ما يفتح البوابة الحين.',
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('حسناً'))],
        ),
      );
      return;
    }
    if (_allowGuardGateByTier.isEmpty) {
      await _loadPlanGuardGateFlags();
      if (!mounted) return;
    }
    final tier = invitation['plan_tier'] as String? ?? 'free';
    var allowed = _allowGuardGateByTier[tier] ?? false;
    // الأدمن أعطى هذي الدعوة تذاكر باركود فوق باقتها (phase22)
    final qrOverride = invitation['max_qr_tickets_override'];
    if (qrOverride is num && qrOverride > 0) allowed = true;
    if (!allowed && invitation['guard_access_code'] != null) {
      // دعوة قديمة عندها تذاكر قبل التسعيرة الجديدة: الخادم يسمح لها
      // بالحارس (guard_gate_allowed، المرحلة 13) حتى لو باقتها ما فيها حارس.
      try {
        allowed = await supabase.rpc('guard_gate_allowed', params: {'p_guard_code': invitation['guard_access_code']}) as bool? ?? false;
      } catch (_) {}
      if (!mounted) return;
    }
    if (!allowed) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('بوابة الحارس إضافة على باقتك'),
          content: Text(
            'تذكرة باركود لكل ضيف، والحارس يمسحها على الباب من أي عدد جوالات، حتى بدون نت. '
            'تضيفها لدعوتك بـ${gateAddonTextFor(_orderOf(invitation).base)}، وتدفع الفرق بس.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_canUpgrade(invitation) && !_canShareWithClient ? 'لاحقاً' : 'حسناً')),
            if (_canUpgrade(invitation) && !_canShareWithClient)
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _startUpgrade(invitation);
                },
                child: const Text('أضف البوابة'),
              ),
          ],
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
              style: TextStyle(fontSize: 13, color: AppColors.textMuted),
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
            if (isClient) ...[
              const SizedBox(height: 16),
              const Text(
                'هذي دعوة عميل: أول ما يختار العميل كلمة مروره على رابطه، هذا الرمز يوقف ويصير له رمز خاص فيه.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
              ),
            ],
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
    // claimed: العميل اختار كلمة مرور خاصة فيه والرمز القديم وقف (phase18).
    final claimed = row['claimed'] == true;
    final pin = (row['pin'] as String?) ?? '';
    final message = claimed
        ? 'رابط ردود ضيوفك وقائمة ضيوفك:\n$link\n\nادخل بكلمة المرور اللي اخترتها.'
        : 'رابط ردود ضيوفك وقائمة ضيوفك:\n$link\n\nالرمز: $pin\n\n'
            'أول ما تفتح الرابط اكتب الرمز واختر كلمة مرور خاصة فيك. الردود وبيانات ضيوفك خاصة فيك، وفريق عزّامة ما يطّلع عليها.';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('رابط العميل للردود'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              claimed
                  ? 'العميل اختار كلمة مرور خاصة فيه، والرمز القديم وقف. الردود تظهر له بس على هذا الرابط.'
                  : 'أرسل الرابط والرمز لصاحب المناسبة. أول ما يفتح الرابط يكتب الرمز ويختار كلمة مرور خاصة فيه، وبعدها يشوف الردود أول بأول ويحمّلها كملف Excel، بدون ما يسجّل حساب.',
              style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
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
            if (!claimed && pin.isNotEmpty) ...[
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
            ],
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
                  content: Text(claimed
                      ? 'الرابط الحالي وكلمة مرور العميل بيوقفون، ولازم ترسل له الرابط والرمز الجديدين.'
                      : 'الرابط القديم بيوقف يشتغل، ولازم ترسل الجديد للعميل.'),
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

  /// يوم حذف بيانات الدعوة تلقائياً، بنفس قاعدة السيرفر
  /// (azz_deletion_date في security-fix/phase21_auto_delete_all.sql):
  /// بعد يوم المناسبة بـ 30 يوم، وبدون تاريخ مناسبة: بعد النشر بـ 90 يوم
  /// (أو 30 يوم لو لسه بانتظار الدفع). null = ما تنحذف.
  DateTime? _deletionDate(Map invitation) {
    final draft = _draftOf(invitation);
    final raw = draft?['eventDate'];
    if (raw is String && raw.length >= 10) {
      final event = DateTime.tryParse(raw.substring(0, 10));
      if (event != null) return event.add(const Duration(days: 30));
    }
    final publishedRaw = invitation['published_at'];
    final published = publishedRaw is String ? DateTime.tryParse(publishedRaw)?.toLocal() : null;
    if (published == null) return null;
    final day = DateTime(published.year, published.month, published.day);
    return day.add(Duration(days: invitationAwaitingPayment(invitation) ? 30 : 90));
  }

  /// تنبيه الحذف التلقائي: ما يطلع شي لو باقي أكثر من 7 أيام، وبآخر 7 أيام
  /// يطلع مربع واضح "باقي X أيام" عشان صاحب الدعوة يحمّل الردود قبلها.
  /// موعد الحذف نفسه ما تغيّر (السيرفر هو اللي يحذف).
  Widget? _deletionNotice(Map invitation) {
    // المرفوضة لها سطرها الخاص تحت، وما فيها ردود تتحمّل.
    if (invitationRejected(invitation)) return null;
    final deleteOn = _deletionDate(invitation);
    if (deleteOn == null) return null;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final daysLeft = DateTime(deleteOn.year, deleteOn.month, deleteOn.day).difference(today).inDays;
    if (daysLeft > 7) return null;

    final from = _canShareWithClient ? '«رابط العميل للردود»' : 'زر Excel بشاشة الردود';
    final String headline;
    if (daysLeft <= 0) {
      headline = 'بيانات هذي الدعوة تنحذف اليوم';
    } else if (daysLeft == 1) {
      headline = 'باقي يوم واحد وتنحذف بيانات هذي الدعوة';
    } else if (daysLeft == 2) {
      headline = 'باقي يومين وتنحذف بيانات هذي الدعوة';
    } else {
      headline = 'باقي $daysLeft أيام وتنحذف بيانات هذي الدعوة';
    }
    final dateText = '${deleteOn.day}/${deleteOn.month}/${deleteOn.year}';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warningBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withOpacity(0.55), width: 1.2),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, size: 22, color: AppColors.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, height: 1.4, color: AppColors.warning),
                ),
                const SizedBox(height: 4),
                Text(
                  'الضيوف والردود والصور تنحذف تلقائياً${daysLeft > 0 ? ' يوم $dateText' : ''}. حمّل الردود الآن من $from.',
                  style: const TextStyle(fontSize: 12.5, height: 1.5, color: AppColors.ink),
                ),
              ],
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
              backgroundColor: AppColors.danger,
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

      if (!mounted) return;
      Navigator.pop(context); // إغلاق مؤشر التحميل

      setState(() {
        invitations.removeWhere((e) => e['id'] == invitation['id']);
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم حذف الدعوة بنجاح'),
        ),
      );
    } catch (e) {
      debugPrint('delete invitation failed: $e');
      if (!mounted) return;
      Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذّر حذف الدعوة، تحقق من الاتصال وحاول مرة أخرى'),
        ),
      );
    }

  }

  /// «رابط العميل للردود» للأدمن والشركاء بس: هم اللي يصممون لغيرهم
  /// ويرسلون للعميل رابط ردوده. العميل اللي صمم دعوته بنفسه يشوف ردوده
  /// بالتطبيق، فما له أحد يرسل له.
  bool _canShareWithClient = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    _canShareWithClient = auth.isAdmin || auth.isPartner;
    if (loading) {
      return const Scaffold(
        backgroundColor: AppColors.pageBg,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.mulberry),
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
        toolbarHeight: 68,
        backgroundColor: AppColors.pageBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AppColors.mulberryDeep,
        automaticallyImplyLeading: false,
        titleSpacing: 14,
        title: Row(
          children: [
            Builder(
              builder: (ctx) => RoundIconButton(
                icon: Icons.menu_rounded,
                tooltip: 'القائمة',
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('دعواتي', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 20, color: AppColors.mulberryDeep)),
            ),
            if (Navigator.canPop(context))
              RoundIconButton(icon: Icons.arrow_back_rounded, tooltip: 'رجوع', onPressed: () => Navigator.maybePop(context)),
          ],
        ),
      ),
      drawer: const Drawer(width: kAccountSidebarWidth, child: AccountSidebar()),
      backgroundColor: AppColors.pageBg,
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
      final title = (draftJson['titleText'] as String?)?.trim();
      if (title != null && title.isNotEmpty) return title;
    }
    return "دعوة رقم ${index + 1}";
  }

  /// draft_json كـMap (يوصل أحياناً كنص JSON).
  Map? _draftOf(Map invitation) {
    var draft = invitation['draft_json'];
    if (draft is String) {
      try {
        draft = jsonDecode(draft);
      } catch (_) {
        return null;
      }
    }
    return draft is Map ? draft : null;
  }

  static const List<String> _arWeekdays = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];
  static const List<String> _arMonths = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  /// سطر التاريخ والباقة تحت اسم الدعوة: "الخميس 24 ديسمبر · باقة الزفاف".
  String _subtitleFor(Map invitation) {
    final parts = <String>[];
    final raw = _draftOf(invitation)?['eventDate'];
    if (raw is String && raw.length >= 10) {
      final d = DateTime.tryParse(raw.substring(0, 10));
      if (d != null) parts.add('${_arWeekdays[d.weekday - 1]} ${d.day} ${_arMonths[d.month - 1]}');
    }
    parts.add('باقة ${_orderOf(invitation).label}');
    return parts.join(' · ');
  }

  /// باقة الدعوة كما يشوفها العميل: المطلوبة قبل الدفع، والفعلية بعده.
  OrderChoice _orderOf(Map invitation) =>
      invitationAwaitingPayment(invitation) ? OrderChoice.requestedFromRow(invitation) : OrderChoice.activeFromRow(invitation);

  bool _canUpgrade(Map invitation) =>
      !invitationAwaitingPayment(invitation) &&
      (invitation['plan_tier'] as String? ?? 'free') != 'free' &&
      _orderOf(invitation).rank < const OrderChoice('plus', gate: true).rank;

  Future<void> _startUpgrade(Map invitation) async {
    await startUpgradeFlow(
      context,
      invitationId: invitation['id'] as String,
      referenceCode: invitation['reference_code'] as String?,
      current: _orderOf(invitation),
    );
    if (mounted) loadInvitations();
  }

  void _copyGuestLink(Map invitation) {
    Clipboard.setData(ClipboardData(text: StorageService.guestUrlForSlug(invitation["slug"])));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("تم نسخ رابط الدعوة")));
  }

  Future<void> _openEditor(Map invitation) async {
    final design = context.read<DesignProvider>();
    try {
      await design.loadInvitationForEdit(invitation);
    } catch (e) {
      debugPrint('open editor failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر فتح هذه الدعوة للتعديل')),
        );
      }
      return;
    }
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const DesignScreen()));
    // نحدّث القائمة بعد الرجوع عشان يظهر أي تعديل أو نشر جديد.
    if (mounted) loadInvitations();
  }

  void _openResponses(Map invitation) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => RsvpResponsesScreen(slug: invitation["slug"])),
    );
  }

  void _openGuestList(Map invitation) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GuestListManagerScreen(
          invitationId: invitation["id"],
          invitationSlug: invitation["slug"],
        ),
      ),
    );
  }

  Widget _buildInvitationsList() {
    if (_notLoggedIn) {
      return _CenteredMessage(
        icon: Icons.person_outline_rounded,
        title: "سجّل دخولك لعرض دعواتك",
        action: FilledButton(
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LoginScreen()),
            );
            // بعد الرجوع من شاشة الدخول نعيد التحميل عشان تظهر الدعوات.
            if (mounted) loadInvitations();
          },
          child: const Text('تسجيل الدخول'),
        ),
      );
    }
    if (_loadFailed) {
      // خطأ الاتصال مو معناه إن ما عندك دعوات.
      return _CenteredMessage(
        icon: Icons.wifi_off_rounded,
        title: "تعذّر تحميل دعواتك، تأكد من الاتصال",
        action: FilledButton(
          onPressed: () {
            setState(() {
              loading = true;
              _loadFailed = false;
            });
            loadInvitations();
          },
          child: const Text('إعادة المحاولة'),
        ),
      );
    }
    if (invitations.isEmpty) {
      return _CenteredMessage(
        icon: Icons.mail_outline_rounded,
        title: "ما عندك دعوات للحين",
        action: Navigator.canPop(context)
            ? FilledButton(onPressed: () => Navigator.maybePop(context), child: const Text('اختر قالب وصمّم دعوتك'))
            : null,
      );
    }

    final awaitingCount = invitations.where((e) => invitationAwaitingPayment(e as Map)).length;
    final pendingCount = awaitingCount - invitations.where((e) => invitationRejected(e as Map)).length;
    final publishedCount = invitations.where((e) {
      final m = e as Map;
      return !invitationAwaitingPayment(m) && !invitationReadyToPublish(m, published: _draftOf(m)?['isPublished'] == true);
    }).length;

    return RefreshIndicator(
      onRefresh: loadInvitations,
      child: ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: invitations.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 14),
      itemBuilder: (_, i) {
        if (i == 0) {
          return Row(
            children: [
              Expanded(child: _StatTile(value: invitations.length, label: 'كل الدعوات', bg: AppColors.mulberryTint, fg: AppColors.mulberry)),
              const SizedBox(width: 8),
              Expanded(child: _StatTile(value: publishedCount, label: 'منشورة', bg: AppColors.successBg, fg: AppColors.success)),
              const SizedBox(width: 8),
              Expanded(child: _StatTile(value: pendingCount, label: 'بانتظار الدفع', bg: AppColors.warningBg, fg: AppColors.warning)),
            ],
          );
        }
        final index = i - 1;
        final invitation = invitations[index];
        return _buildInvitationCard(invitation, index);
      },
    ),
    );
  }

  Widget _buildInvitationCard(Map invitation, int index) {
    final isPending = invitationAwaitingPayment(invitation);
    final isRejected = invitationRejected(invitation);
    // انحجزت بطلب باقة وتأكد دفعها، أو دعوة شريك (ما عندها طلب باقة)، بس
    // صفحتها ما انرفعت: الرابط ما انفتح للضيوف بعد.
    final readyToPublish = invitationReadyToPublish(invitation, published: _draftOf(invitation)?['isPublished'] == true);
    final partnerIssued = invitation['issued_by_partner'] == true;
    final cover = _draftOf(invitation)?['coverImagePath'] as String?;
    final notice = _deletionNotice(invitation);

    final card = Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: AppColors.mulberryDeep.withOpacity(0.08), blurRadius: 20, offset: const Offset(0, 6))],
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: isPending ? null : () => _openResponses(invitation),
            child: Row(
              children: [
                _InvitationThumb(path: cover),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _displayNameFor(invitation, index),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _StatusChip(pending: isPending, rejected: isRejected, ready: readyToPublish),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _subtitleFor(invitation),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: AppColors.textSoft),
                      ),
                      // لو التصميم مسوّى لعميل، يظهر اسمه هنا.
                      if (((invitation['client_name'] as String?) ?? '').trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(color: AppColors.warningBg, borderRadius: BorderRadius.circular(999)),
                          child: Text(
                            'لعميل: ${(invitation['client_name'] as String).trim()}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.warning),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'خيارات أكثر',
                  icon: const Icon(Icons.more_vert_rounded, color: AppColors.textSoft),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  onSelected: (v) {
                    switch (v) {
                      case 'edit':
                        _openEditor(invitation);
                        break;
                      case 'owner':
                        _showOwnerLinkDialog(invitation);
                        break;
                      case 'upgrade':
                        _startUpgrade(invitation);
                        break;
                      case 'delete':
                        _confirmDelete(invitation);
                        break;
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: _MenuRow(icon: Icons.edit_outlined, label: 'تعديل الدعوة')),
                    if (!_canShareWithClient && _canUpgrade(invitation))
                      const PopupMenuItem(value: 'upgrade', child: _MenuRow(icon: Icons.workspace_premium_outlined, label: 'ترقية الباقة')),
                    if (_canShareWithClient && !isPending && !readyToPublish)
                      const PopupMenuItem(value: 'owner', child: _MenuRow(icon: Icons.link_rounded, label: 'رابط العميل للردود')),
                    const PopupMenuItem(value: 'delete', child: _MenuRow(icon: Icons.delete_outline, label: 'حذف الدعوة', danger: true)),
                  ],
                ),
              ],
            ),
          ),
          if (notice != null) ...[
            const SizedBox(height: 10),
            notice,
          ],
          const SizedBox(height: 12),
          if (isPending || readyToPublish)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isRejected
                    ? AppColors.danger.withOpacity(0.08)
                    : isPending
                        ? AppColors.warningBg
                        : AppColors.successBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    isRejected
                        ? Icons.block_rounded
                        : isPending
                            ? Icons.lock_clock_outlined
                            : Icons.verified_outlined,
                    size: 18,
                    color: isRejected
                        ? AppColors.danger
                        : isPending
                            ? AppColors.warning
                            : AppColors.success,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isRejected
                          ? rejectedNotice(rejectedDeletionTime(invitation))
                          : isPending
                          ? 'محفوظة، ورابطها ينفتح للضيوف بعد تأكيد الدفع'
                          : partnerIssued
                              ? 'دعوتك محفوظة وما انرفعت صفحتها. افتحها واضغط نشر عشان ينفتح رابطها'
                              : 'تأكد الدفع. افتح الدعوة واضغط نشر عشان ينفتح رابطها',
                      style: TextStyle(
                        fontSize: 13,
                        color: isRejected
                            ? AppColors.danger
                            : isPending
                                ? AppColors.warning
                                : AppColors.success,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (isPending && !isRejected)
                    TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ManualPaymentScreen(
                            referenceCode: invitation['reference_code'] as String?,
                            initialTier: invitation['requested_plan_tier'] as String?,
                            initialGate: invitation['requested_gate'] == true,
                            invitationId: invitation['id'] as String?,
                          ),
                        ),
                      ),
                      child: const Text('الدفع'),
                    ),
                  TextButton(
                    onPressed: () => _openEditor(invitation),
                    child: Text(isPending ? 'التصميم' : 'نشر'),
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(child: _ActionTile(icon: Icons.copy_rounded, label: 'نسخ الرابط', onTap: () => _copyGuestLink(invitation))),
                const SizedBox(width: 8),
                Expanded(child: _ActionTile(icon: Icons.bar_chart_rounded, label: 'الردود', onTap: () => _openResponses(invitation))),
                const SizedBox(width: 8),
                Expanded(child: _ActionTile(icon: Icons.people_outline, label: 'الضيوف', onTap: () => _openGuestList(invitation))),
                const SizedBox(width: 8),
                Expanded(child: _ActionTile(icon: Icons.shield_outlined, label: 'الحارس', onTap: () => _showGuardAccessDialog(invitation))),
              ],
            ),
        ],
      ),
    );
    return card;
  }

}

/// مربع رقم صغير بأعلى "دعواتي" (كل الدعوات / منشورة / بانتظار الدفع)
class _StatTile extends StatelessWidget {
  final int value;
  final String label;
  final Color bg;
  final Color fg;
  const _StatTile({required this.value, required this.label, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$value', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: fg, height: 1.2)),
          const SizedBox(height: 2),
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.ink)),
        ],
      ),
    );
  }
}

/// صورة الدعوة المصغّرة (الغلاف) أو قوس توتي لو ما فيه غلاف
class _InvitationThumb extends StatelessWidget {
  final String? path;
  const _InvitationThumb({this.path});

  Widget _placeholder() => const DecoratedBox(
        decoration: BoxDecoration(gradient: AppColors.primaryGradient),
        child: Center(child: Icon(Icons.mail_outline_rounded, color: AppColors.goldAccent, size: 26)),
      );

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 64,
        height: 78,
        child: (path ?? '').isNotEmpty
            ? SmartImage(path: path, fit: BoxFit.cover, errorBuilder: (_) => _placeholder())
            : _placeholder(),
      ),
    );
  }
}

/// شارة الحالة: منشورة (أخضر) أو بانتظار الدفع (عنبري)
class _StatusChip extends StatelessWidget {
  final bool pending;
  final bool rejected;
  final bool ready;
  const _StatusChip({required this.pending, this.rejected = false, this.ready = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: rejected
            ? AppColors.danger.withOpacity(0.08)
            : pending
                ? AppColors.warningBg
                : AppColors.successBg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        rejected
            ? 'مرفوضة'
            : pending
                ? 'بانتظار الدفع'
                : ready
                    ? 'جاهزة للنشر'
                    : 'منشورة',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: rejected
              ? AppColors.danger
              : pending
                  ? AppColors.warning
                  : AppColors.success,
        ),
      ),
    );
  }
}

/// زر أكشن بالبطاقة: أيقونة توتي فوق نص صغير، بخلفية رمادية فاتحة
class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionTile({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.pageBg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: AppColors.mulberry),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool danger;
  const _MenuRow({required this.icon, required this.label, this.danger = false});

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.danger : AppColors.ink;
    return Row(
      children: [
        Icon(icon, size: 20, color: danger ? AppColors.danger : AppColors.mulberry),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: color)),
      ],
    );
  }
}

/// رسالة بمنتصف الشاشة (غير مسجّل / ما فيه دعوات)
class _CenteredMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? action;
  const _CenteredMessage({required this.icon, required this.title, this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: const BoxDecoration(color: AppColors.mulberryTint, shape: BoxShape.circle),
              child: Icon(icon, size: 44, color: AppColors.mulberry),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, color: AppColors.ink, fontWeight: FontWeight.w700),
            ),
            if (action != null) ...[
              const SizedBox(height: 20),
              action!,
            ],
          ],
        ),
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