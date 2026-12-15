import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/event_category.dart';
import '../models/template_model.dart';
import '../providers/auth_provider.dart';
import '../providers/design_provider.dart';
import '../providers/template_provider.dart';
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';
import '../widgets/smart_image.dart';
import '../widgets/account_sidebar.dart';
import '../widgets/brand_ui.dart';
import '../widgets/plan_lock_widget.dart';
import 'auth/login_screen.dart';
import 'design_screen.dart';
import 'main_shell.dart';
import 'manual_payment_screen.dart';
import 'my_invitations_screen.dart';

class TemplateGalleryScreen extends StatefulWidget {
  const TemplateGalleryScreen({super.key});

  @override
  State<TemplateGalleryScreen> createState() => _TemplateGalleryScreenState();
}

class _TemplateGalleryScreenState extends State<TemplateGalleryScreen> with SingleTickerProviderStateMixin {
  EventCategory? _filter; // null = عرض الكل
  late final TabController _tabController;

  // باقة المستخدم الحالي - تُستخدم لقفل القوالب اللي تتطلب باقة أعلى.
  //
  // **تصحيح فجوة:** هذي الشاشة تُفتح قبل إنشاء أي دعوة (اختيار قالب
  // البداية) - كانت تجيب الباقة من `profiles.plan_tier`، وهو عمود من
  // النموذج القديم "باقة على الحساب" اللي تقرر المرحلة 1 التخلي عنه
  // بالكامل لصالح "باقة لكل دعوة". `profiles.plan_tier` يُستخدم مرة
  // وحدة بس بترحيل قاعدة البيانات الأولي وما يتحدّث أبداً بعدها (ترقية
  // دعوة عبر admin_set_invitation_plan تحدّث invitations فقط) - فكانت
  // قراءته هنا قيمة ميتة/مضلِّلة. الصحيح: أي دعوة جديدة تبدأ 'free'
  // دايماً بالتعريف (default 'free' بالسكيما) بغض النظر عن باقات دعوات
  // ثانية للمستخدم نفسه - فالقيمة الثابتة هنا صحيحة فعلياً، مو مجرد
  // قيمة افتراضية مؤقتة.
  // الاستثناء الوحيد: حساب الشريك يبدأ دعواته بباقته المتفق عليها.
  String _userPlanTier(AuthProvider auth) => auth.partner?.planTier ?? 'free';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final templates = context.watch<TemplateProvider>();
    final auth = context.watch<AuthProvider>();
    final userId = auth.userId;

    return Scaffold(
      // الهوية الجديدة (نموذج "توتي وذهبي"): خلفية فاتحة موحّدة بدل صورة
      // homescreen.jpg، وكروت بيضاء فوقها.
      backgroundColor: AppColors.pageBg,
      appBar: AppBar(
        toolbarHeight: 72,
        backgroundColor: AppColors.pageBg,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AppColors.mulberryDeep,
        automaticallyImplyLeading: false,
        titleSpacing: 14,
        // الرأس الموحّد: زر القائمة، الشعار، وزر "دعواتي".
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
            const Expanded(child: Align(alignment: AlignmentDirectional.centerStart, child: BrandTitle())),
            TintPillButton(
              icon: Icons.mail_outline_rounded,
              label: 'دعواتي',
              onPressed: () {
                // داخل الهيكل الرئيسي: نبدّل للتبويب. لو المعرض مفتوح لحاله: نفتح الصفحة.
                final shell = MainShell.of(context);
                if (shell != null) {
                  shell.showInvitations();
                } else {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const MyInvitationsScreen()),
                  );
                }
              },
            ),
          ],
        ),
        bottom: PillTabBar(
          controller: _tabController,
          labels: const ['القوالب العامة', 'قوالبي الخاصة'],
        ),
      ),
      // الشريط الجانبي (معلومات الحساب) متاح دايماً بغض النظر عن حالة الدخول
      // (فيه زر "تسجيل الدخول" للزائر).
      drawer: const Drawer(width: kAccountSidebarWidth, child: AccountSidebar()),
      body: TabBarView(
        controller: _tabController,
        children: [
          _SystemTemplatesTab(
            filter: _filter,
            onFilterChanged: (c) => setState(() => _filter = c),
            templates: templates,
            userPlanTier: _userPlanTier(auth),
            onStartBlank: () => _startBlank(context),
          ),
          _MyTemplatesTab(templates: templates, userId: userId),
        ],
      ),
    );
  }

  void _startBlank(BuildContext context) {
    context.read<DesignProvider>().resetBlank();
    Navigator.push(context, MaterialPageRoute(builder: (_) => const DesignScreen()));
  }
}

/// عدد أعمدة شبكة القوالب حسب عرض الشاشة (عمودين على الجوال، لين 5 على الديسكتوب)
int _gridColumnsFor(double width) {
  if (width >= 1400) return 5;
  if (width >= 1100) return 4;
  if (width >= 820) return 3;
  return 2;
}

SliverGridDelegate _gridDelegateFor(double width) => SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: _gridColumnsFor(width),
      childAspectRatio: 0.62,
      crossAxisSpacing: 12,
      mainAxisSpacing: 14,
    );

/// بانر "صمّم دعوتك في دقائق" بأعلى القوالب العامة (من النموذج): خلفية توتي
/// غامقة، دائرة توتي زخرفية، قوس دعوة أبيض بحدّ ذهبي، وزر ذهبي يبدأ تصميم فاضي.
class _StartBanner extends StatelessWidget {
  final VoidCallback onStart;
  const _StartBanner({required this.onStart});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        color: AppColors.mulberryDeep,
        constraints: const BoxConstraints(minHeight: 150),
        child: Stack(
          children: [
            Positioned(
              left: -30,
              top: -30,
              child: Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(color: AppColors.mulberry.withOpacity(0.55), shape: BoxShape.circle),
              ),
            ),
            Positioned(
              left: 18,
              bottom: -6,
              child: Container(
                width: 82,
                height: 108,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.95),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(41)),
                ),
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.goldAccent, width: 1.5),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(33)),
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'دعوة',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: AppColors.mulberryDeep),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 22, 116, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'صمّم دعوتك في دقائق',
                    style: TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, height: 1.35),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'اختر قالب جاهز أو ابدأ من الصفر',
                    style: TextStyle(color: Colors.white.withOpacity(0.85), fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: onStart,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('ابدأ التصميم'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.goldAccent,
                      foregroundColor: const Color(0xFF2B1A12),
                      elevation: 0,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(fontFamily: 'Tajawal', fontWeight: FontWeight.w700, fontSize: 14),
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

class _SystemTemplatesTab extends StatelessWidget {
  final EventCategory? filter;
  final ValueChanged<EventCategory?> onFilterChanged;
  final TemplateProvider templates;
  final String userPlanTier;
  final VoidCallback onStartBlank;
  const _SystemTemplatesTab({
    required this.filter,
    required this.onFilterChanged,
    required this.templates,
    required this.userPlanTier,
    required this.onStartBlank,
  });

  @override
  Widget build(BuildContext context) {
    final items = filter == null ? templates.systemTemplates() : templates.byCategory(filter!);
    return LayoutBuilder(
      builder: (context, constraints) {
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              sliver: SliverToBoxAdapter(child: _StartBanner(onStart: onStartBlank)),
            ),
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, 10),
              sliver: SliverToBoxAdapter(
                child: Text('المناسبات', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 96,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    _CategoryCircle(
                      label: 'الكل',
                      icon: Icons.apps_rounded,
                      tint: AppColors.mulberryTint,
                      selected: filter == null,
                      onTap: () => onFilterChanged(null),
                    ),
                    ...EventCategory.values.map((c) => _CategoryCircle(
                          label: c.arabicLabel,
                          icon: _categoryIcon(c),
                          tint: _categoryTint(c),
                          selected: filter == c,
                          onTap: () => onFilterChanged(c),
                        )),
                  ],
                ),
              ),
            ),
            if (templates.lastErrorMessage != null)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12)),
                    child: const Row(
                      children: [
                        Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 18),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text('تعذّر الاتصال بقاعدة البيانات، نعرض قوالب مؤقتة.', style: TextStyle(fontSize: 12, color: Colors.black87)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 18, 16, 12),
              sliver: SliverToBoxAdapter(
                child: Text('القوالب', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
              ),
            ),
            if (templates.isLoading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator(color: AppColors.mulberry)),
                ),
              )
            else if (items.isEmpty)
              const SliverToBoxAdapter(
                child: _EmptyState(icon: Icons.category_outlined, message: 'لا توجد قوالب في هذا التصنيف بعد'),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverGrid(
                  gridDelegate: _gridDelegateFor(constraints.maxWidth),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final t = items[index];
                      final locked = planTierRank(userPlanTier) < planTierRank(t.requiredPlan);
                      return _TemplateCard(
                        name: t.name,
                        thumbnailImagePath: t.thumbnailImagePath,
                        categoryLabel: t.category.arabicLabel,
                        locked: locked,
                        // اسم الباقة من kPlanTierLabels الموحّدة بtemplate_model.dart
                        planLabel: locked ? planTierLabel(t.requiredPlan) : 'مجاني',
                        onTap: () => locked ? _showUpgradeDialog(context, t) : _openInDesigner(context, t),
                        onPreview: () => _openPreview(context, t),
                      );
                    },
                    childCount: items.length,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

IconData _categoryIcon(EventCategory c) {
  switch (c) {
    case EventCategory.wedding:
      return Icons.diamond_outlined;
    case EventCategory.engagement:
      return Icons.favorite_border_rounded;
    case EventCategory.newborn:
      return Icons.child_care_rounded;
    case EventCategory.graduation:
      return Icons.school_outlined;
    case EventCategory.general:
      return Icons.auto_awesome_outlined;
  }
}

Color _categoryTint(EventCategory c) {
  switch (c) {
    case EventCategory.wedding:
      return const Color(0xFFFCE4F1);
    case EventCategory.engagement:
      return const Color(0xFFFFE9D6);
    case EventCategory.newborn:
      return const Color(0xFFEFE6FB);
    case EventCategory.graduation:
      return const Color(0xFFE3F5EE);
    case EventCategory.general:
      return const Color(0xFFFFF4D6);
  }
}

/// دائرة تصنيف (من النموذج): أيقونة توتي داخل دائرة ملوّنة خفيفة، والاسم تحتها.
/// المختارة عليها حلقة توتي.
class _CategoryCircle extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color tint;
  final bool selected;
  final VoidCallback onTap;
  const _CategoryCircle({
    required this.label,
    required this.icon,
    required this.tint,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          width: 72,
          child: Column(
            children: [
              const SizedBox(height: 4),
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: tint,
                  shape: BoxShape.circle,
                  border: Border.all(color: selected ? AppColors.mulberry : Colors.transparent, width: 2),
                ),
                child: Icon(icon, color: AppColors.mulberry, size: 26),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.mulberry : const Color(0xFF4A4352),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MyTemplatesTab extends StatelessWidget {
  final TemplateProvider templates;
  final String? userId;
  const _MyTemplatesTab({required this.templates, required this.userId});

  @override
  Widget build(BuildContext context) {
    if (userId == null) {
      return const _EmptyState(
        icon: Icons.lock_outline_rounded,
        message: 'سجّل الدخول لعرض وحفظ قوالبك الخاصة.',
      );
    }
    if (templates.isLoading) return const Center(child: CircularProgressIndicator(color: AppColors.gold));

    final items = templates.userTemplates(userId!);
    if (items.isEmpty) {
      return const _EmptyState(
        icon: Icons.dashboard_customize_outlined,
        message: 'لا توجد قوالب خاصة بعد.\nيمكنك حفظ تصميمك الحالي كقالب من شاشة التصميم (حتى 3 قوالب).',
      );
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: _TemplateGrid(
        items: items,
        cardBuilder: (t) => _TemplateCard(
          name: t.name,
          thumbnailImagePath: t.thumbnailImagePath,
          categoryLabel: t.category.arabicLabel,
          onTap: () => _openInDesigner(context, t),
          // لا يوجد زر معاينة هنا: صفحة المعاينة HTML تُولَّد فقط للقوالب
          // العامة (isSystemTemplate) وقت الحفظ - القوالب الخاصة بلا رابط.
          onDelete: () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('حذف القالب'),
                content: Text('متأكد تبي تحذف "${t.name}"؟'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
                  ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
                ],
              ),
            );
            if (confirmed != true) return;
            final messenger = ScaffoldMessenger.of(context);
            try {
              await context.read<TemplateProvider>().deleteTemplate(t.id);
            } catch (_) {
              messenger.showSnackBar(const SnackBar(content: Text('تعذّر حذف القالب، حاول مرة أخرى.')));
            }
          },
        ),
      ),
    );
  }
}

/// حالة فاضية موحّدة (أيقونة خفيفة + نص) بدل نص عادي بمنتصف الشاشة -
/// تحس الشاشة أقل "فاضية" بصريًا بدون أي تكلفة أداء (Widget ثابت بسيط).
class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  const _EmptyState({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: AppColors.maroon.withOpacity(0.35)),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.black.withOpacity(0.55), fontSize: 13.5, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _showUpgradeDialog(BuildContext context, TemplateModel template) async {
  final planLabel = planTierLabel(template.requiredPlan);
  // الشريك ما يدفع ولا يحجز رقم مرجعي: باقته متفق عليها مع عزّامة.
  if (isPartnerAccount(context)) {
    return showPartnerContactDialog(
      context,
      title: 'قالب خارج باقتك',
      body: 'هذا القالب "${template.name}" يتطلب باقة $planLabel، وهي أعلى من باقة الشراكة المتفق عليها. تواصل مع عزّامة لو تبيه.',
    );
  }
  final currentUser = supabase.auth.currentUser;

  bool generating = false;
  String? error;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) {
        Future<void> generate() async {
          if (currentUser == null) {
            Navigator.pop(ctx);
            Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
            return;
          }
          setDialogState(() { generating = true; error = null; });
          try {
            final templates = context.read<TemplateProvider>();
            final design = context.read<DesignProvider>();
            // اللقطة الكاملة قد ما تكون معبّاة (المعرض يحمّل نسخة مختصرة
            // من القوالب) - نجلبها هنا صراحة قبل إنشاء الدعوة المعلّقة،
            // مستفيدين من نفس مؤشّر التحميل (generating) الموجود أصلاً.
            final draft = await templates.fetchDraftFor(template.id);
            final referenceCode = await design.createPendingInvitationForLockedTemplate(
              template: template.copyWith(draftSnapshot: draft),
              requestedPlanTier: template.requiredPlan,
              ownerUserId: currentUser.id,
            );
            if (!ctx.mounted) return;
            Navigator.pop(ctx);
            Navigator.push(context, MaterialPageRoute(builder: (_) => ManualPaymentScreen(referenceCode: referenceCode)));
          } catch (_) {
            setDialogState(() { generating = false; error = 'تعذّر الحجز، تأكد من الاتصال وحاول مرة أخرى'; });
          }
        }

        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(Icons.workspace_premium, color: AppColors.gold, size: 22),
              const SizedBox(width: 8),
              const Expanded(child: Text('قالب مقفل')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('هذا القالب "${template.name}" يتطلب باقة $planLabel فأعلى.'),
              const SizedBox(height: 10),
              const Text(
                'تقدر تولّد رقم مرجعي الحين وترسل إثبات الدفع عبر واتساب. بمجرد ما نأكد الدفع، الدعوة تنفتح تلقائياً بـ"دعواتي" جاهزة للتعديل والنشر بهذا القالب نفسه.',
                style: TextStyle(fontSize: 12.5, color: Colors.grey),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12.5)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: generating ? null : () => Navigator.pop(ctx),
              child: const Text('إلغاء', style: TextStyle(color: Colors.black54)),
            ),
            ElevatedButton(
              onPressed: generating ? null : generate,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.maroon,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              ),
              child: generating
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('توليد رقم مرجعي للدفع'),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> _openInDesigner(BuildContext context, TemplateModel template) async {
  final templates = context.read<TemplateProvider>();
  final design = context.read<DesignProvider>();
  final navigator = Navigator.of(context);

  // اللقطة الكاملة قد ما تكون معبّاة أصلاً (المعرض يحمّل نسخة مختصرة من
  // القوالب لتسريع فتح الصفحة) - نجلبها هنا فقط، لحظة الضغط الفعلي على
  // "جرّب هذا القالب"، مع مؤشر تحميل صغير بما إنه ما كان فيه أي حالة
  // تحميل بهذا المسار سابقاً.
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(
      child: CircularProgressIndicator(color: AppColors.gold),
    ),
  );
  try {
    final draft = await templates.fetchDraftFor(template.id);
    navigator.pop(); // يقفل مؤشر التحميل
    design.loadFromTemplate(template.copyWith(draftSnapshot: draft));
    navigator.push(MaterialPageRoute(builder: (_) => const DesignScreen()));
  } catch (_) {
    navigator.pop();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر فتح القالب، تأكد من الاتصال وحاول مرة أخرى.')),
      );
    }
  }
}

/// يفتح رابط معاينة القالب الثابت والحقيقي (نفس الرابط المستخدم بالموقع
/// التسويقي أيضاً) - `https://invite.azzamah.com/preview-<template.id>`.
/// هذا الرابط يُولَّد ويُرفَع تلقائياً مرة واحدة وقت حفظ القالب كـ"قالب
/// عام" (راجع TemplateProvider.saveDraftAsTemplate)، فمافي أي توليد أو
/// انتظار هنا - مجرد فتح رابط جاهز، بالضبط متل أي رابط دعوة منشورة فعلياً.
Future<void> _openPreview(BuildContext context, TemplateModel template) async {
  final messenger = ScaffoldMessenger.of(context);
  final url = previewUrlForTemplate(template.id);
  final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  if (!opened) {
    messenger.showSnackBar(const SnackBar(content: Text('تعذّر فتح رابط المعاينة.')));
  }
}

/// شبكة قوالب عادية (تبويب "قوالبي الخاصة")
class _TemplateGrid extends StatelessWidget {
  final List<TemplateModel> items;
  final Widget Function(TemplateModel t) cardBuilder;
  const _TemplateGrid({required this.items, required this.cardBuilder});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => GridView.builder(
        gridDelegate: _gridDelegateFor(constraints.maxWidth),
        itemCount: items.length,
        itemBuilder: (context, index) => cardBuilder(items[index]),
      ),
    );
  }
}

/// بطاقة قالب (من النموذج): كرت أبيض بحواف 20 وظل خفيف، صورة القالب فوق
/// بخلفية توتي فاتحة، وتحتها الاسم والتصنيف وشارة الباقة. الضغط على البطاقة
/// يفتح القالب (أو حوار الترقية لو مقفل)، وزر العين يفتح المعاينة.
class _TemplateCard extends StatelessWidget {
  final String name;
  final String categoryLabel;
  final String? thumbnailImagePath;
  final VoidCallback onTap;
  final VoidCallback? onPreview;
  final VoidCallback? onDelete;
  final bool locked;
  final String? planLabel;
  const _TemplateCard({
    required this.name,
    required this.categoryLabel,
    required this.onTap,
    this.thumbnailImagePath,
    this.onPreview,
    this.onDelete,
    this.locked = false,
    this.planLabel,
  });

  @override
  Widget build(BuildContext context) {
    final hasThumbnail = (thumbnailImagePath ?? '').isNotEmpty;
    // الظل على حاوية خارجية بلون أبيض (لو كان على Ink بدون لون، يبان الظل
    // من خلال البطاقة نفسها ويعكّر لونها).
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: AppColors.mulberryDeep.withOpacity(0.08), blurRadius: 20, offset: const Offset(0, 6))],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      color: AppColors.mulberryTint,
                      child: hasThumbnail
                          ? SmartImage(path: thumbnailImagePath, fit: BoxFit.cover, errorBuilder: (_) => _placeholder())
                          : _placeholder(),
                    ),
                    if (onPreview != null)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: _RoundIconButton(icon: Icons.visibility_outlined, tooltip: 'معاينة', onPressed: onPreview!),
                      ),
                    if (onDelete != null)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: _RoundIconButton(icon: Icons.delete_outline, tooltip: 'حذف', onPressed: onDelete!, danger: true),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppColors.ink),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            categoryLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF6B6474)),
                          ),
                        ),
                        if (planLabel != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: locked ? AppColors.mulberry : AppColors.mulberryTint,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (locked) ...[
                                  const Icon(Icons.lock_outline, size: 11, color: Colors.white),
                                  const SizedBox(width: 3),
                                ],
                                Text(
                                  planLabel!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: locked ? Colors.white : AppColors.mulberry,
                                    height: 1.2,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder() => const DecoratedBox(
        decoration: BoxDecoration(gradient: AppColors.primaryGradient),
        child: Center(child: Icon(Icons.card_giftcard, color: AppColors.goldAccent, size: 40)),
      );
}

/// زر دائري أبيض صغير فوق صورة القالب (معاينة/حذف)
class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool danger;
  const _RoundIconButton({required this.icon, required this.tooltip, required this.onPressed, this.danger = false});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: Colors.black26,
      child: IconButton(
        tooltip: tooltip,
        iconSize: 18,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        padding: EdgeInsets.zero,
        icon: Icon(icon, color: danger ? Colors.red : AppColors.mulberryDeep),
        onPressed: onPressed,
      ),
    );
  }
}
