import 'dart:math' as math;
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
import 'auth/login_screen.dart';
import 'design_screen.dart';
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
  final String _userPlanTier = 'free';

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
      appBar: AppBar(
        toolbarHeight: 72, // كانت 56 الافتراضية - المحتوى يلزق بحافة الشاشة العليا فوراً لأن الثيم يخلي الـ AppBar شفافة بدون أي فاصل بصري
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        // خلفية مموّجة بعائلة الوردي فقط: وردي وردة ← وردي فاتح ← أبيض، بحافة
        // متموّجة بثلاث طبقات (راجع _WaveAppBarBackground بآخر الملف). الخلفية فاتحة، فالعنوان
        // وأيقونة القائمة الجانبية بالخمري بدل الأبيض عشان يبانون بوضوح.
        // هذا التخصيص محلي لهذي الشاشة فقط وما يؤثر على أي AppBar ثاني.
        foregroundColor: AppColors.maroon,
        flexibleSpace: const _WaveAppBarBackground(),
        title: const Text('اختر قالبك', style: TextStyle(fontWeight: FontWeight.w800)),
        // 14 أسفل التبويبات: مساحة للحافة المتموّجة عشان ما تقص خط التبويب الذهبي
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(kTextTabBarHeight + 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TabBar(
                controller: _tabController,
                indicatorColor: const Color(0xFFD9708C), // وردي غامق يماشي الخلفية
                indicatorWeight: 3,
                labelColor: AppColors.maroon,
                unselectedLabelColor: Colors.black.withOpacity(0.45),
                labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 14),
                tabs: const [Tab(text: 'القوالب العامة'), Tab(text: 'قوالبي الخاصة')],
              ),
              const SizedBox(height: 14),
            ],
          ),
        ),
      ),
      // الشريط الجانبي (معلومات الحساب) - **تصحيح فجوة:** كان مقفول تماماً
      // (`drawer: null`) لو المستخدم غير مسجّل دخول، فما فيه أي طريقة يوصل
      // فيها زائر لزر "تسجيل الدخول" من صفحة القوالب أصلاً (ولا حتى أيقونة
      // الهامبرغر تظهر بالAppBar وقتها - Flutter يخفيها تلقائياً لو
      // drawer == null). AccountSidebar أصلاً معه حالة "غير مسجّل دخول"
      // كاملة (`_NotLoggedInState` بزر "تسجيل الدخول") - فقط كانت الشاشة
      // ما تعطيه فرصة يظهر. الآن الدراور متاح دايماً بغض النظر عن حالة
      // الدخول.
      drawer: const Drawer(width: kAccountSidebarWidth, child: AccountSidebar()),
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/images/homescreen.jpg'),
            fit: BoxFit.cover,
          ),
        ),        child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: _GhostActionButton(
                    icon: Icons.add_rounded,
                    label: 'ابدأ التصميم',
                    onPressed: () => _startBlank(context),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _GhostActionButton(
                    icon: Icons.mail_outline_rounded,
                    label: 'دعواتي',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const MyInvitationsScreen(),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _SystemTemplatesTab(
                  filter: _filter,
                  onFilterChanged: (c) => setState(() => _filter = c),
                  templates: templates,
                  userPlanTier: _userPlanTier,
                ),
                _MyTemplatesTab(templates: templates, userId: userId),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  void _startBlank(BuildContext context) {
    context.read<DesignProvider>().resetBlank();
    Navigator.push(context, MaterialPageRoute(builder: (_) => const DesignScreen()));
  }
}

/// زر أكشن ثانوي بشكل موحّد (pill خفيف بحدّ ذهبي) بدل OutlinedButton.icon
/// الافتراضي - يماشي هوية عزّامة بدون أي تكلفة أداء إضافية (نفس الودجت،
/// بس بستايل مخصص).
class _GhostActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  const _GhostActionButton({required this.icon, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18, color: AppColors.maroon),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 13),
        backgroundColor: Colors.white.withOpacity(0.75),
        foregroundColor: AppColors.maroon,
        side: BorderSide(color: AppColors.gold.withOpacity(0.6), width: 1.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
      ),
    );
  }
}

class _SystemTemplatesTab extends StatelessWidget {
  final EventCategory? filter;
  final ValueChanged<EventCategory?> onFilterChanged;
  final TemplateProvider templates;
  final String userPlanTier;
  const _SystemTemplatesTab({
    required this.filter,
    required this.onFilterChanged,
    required this.templates,
    required this.userPlanTier,
  });

  @override
  Widget build(BuildContext context) {
    final items = filter == null ? templates.systemTemplates() : templates.byCategory(filter!);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _FilterChipItem(label: 'الكل', selected: filter == null, onTap: () => onFilterChanged(null)),
                ...EventCategory.values.map((c) => _FilterChipItem(
                  label: c.arabicLabel,
                  selected: filter == c,
                  onTap: () => onFilterChanged(c),
                )),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (templates.lastErrorMessage != null)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(8)),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('تعذّر الاتصال بقاعدة البيانات، نعرض قوالب مؤقتة.', style: TextStyle(fontSize: 11, color: Colors.black87)),
                  ),
                ],
              ),
            ),
          Expanded(
            child: templates.isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.gold))
                : items.isEmpty
                ? _EmptyState(icon: Icons.category_outlined, message: 'لا توجد قوالب في هذا التصنيف بعد')
                : _TemplateGrid(
              items: items,
              cardBuilder: (t) {
                final locked = planTierRank(userPlanTier) < planTierRank(t.requiredPlan);
                return _TemplateCard(
                  name: t.name,
                  thumbnailImagePath: t.thumbnailImagePath,
                  categoryLabel: t.category.arabicLabel,
                  locked: locked,
                  // كانت هذي القيمة تُقرأ من خريطة محلية ناقصة 'plus' - قالب
                  // مقفول بباقة "بلس" يطلع بدون شارة اسم باقة إطلاقاً. الآن
                  // تُقرأ من kPlanTierLabels الموحّدة بtemplate_model.dart.
                  lockedPlanLabel: planTierLabel(t.requiredPlan),
                  onTap: () => locked ? _showUpgradeDialog(context, t) : _openInDesigner(context, t),
                  onPreview: () => _openPreview(context, t),
                );
              },
            ),
          ),
        ],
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

class _TemplateGrid extends StatelessWidget {
  final List<TemplateModel> items;
  final Widget Function(TemplateModel t) cardBuilder;
  const _TemplateGrid({required this.items, required this.cardBuilder});

  /// عدد الأعمدة يتكيّف مع عرض الشاشة عشان يظهر 4-5 قوالب بالصف على
  /// الشاشات العريضة (ديسكتوب) بشكل أنيق ومرتب، وينزل تدريجياً للشاشات
  /// الأصغر بدل ما يبقى ثابت على 3 دايماً بغض النظر عن حجم الشاشة.
  int _crossAxisCountFor(double width) {
    if (width >= 1400) return 5;
    if (width >= 1100) return 4;
    if (width >= 820) return 3;
    // أقل شي عمودين دايماً (حتى بأضيق شاشات الموبايل) - قالب واحد يغطي
    // الشاشة كاملة يعطي إحساس تصفح ثقيل وغير سلس على التطبيق.
    return 2;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: _crossAxisCountFor(constraints.maxWidth),
            childAspectRatio: 0.62,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) => cardBuilder(items[index]),
        );
      },
    );
  }
}

class _FilterChipItem extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChipItem({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
        labelStyle: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
          color: selected ? Colors.white : AppColors.maroon.withOpacity(0.8),
        ),
        backgroundColor: Colors.white.withOpacity(0.7),
        selectedColor: AppColors.maroon,
        side: BorderSide(color: selected ? Colors.transparent : AppColors.gold.withOpacity(0.4)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  final String name;
  final String categoryLabel;
  final String? thumbnailImagePath;
  final VoidCallback onTap;
  final VoidCallback? onPreview;
  final VoidCallback? onDelete;
  final bool locked;
  final String? lockedPlanLabel;
  const _TemplateCard({
    required this.name,
    required this.categoryLabel,
    required this.onTap,
    this.thumbnailImagePath,
    this.onPreview,
    this.onDelete,
    this.locked = false,
    this.lockedPlanLabel,
  });

  @override
  Widget build(BuildContext context) {
    final hasThumbnail = (thumbnailImagePath ?? '').isNotEmpty;
    return Card(
      clipBehavior: Clip.none,
      color: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          // إطار الموبايل - نفس فكرة .template-photo بالصفحة الرئيسية
          // (bezel غامق + نوتش فوق + الصورة جوّه بحواف دائرية) بدل
          // الصورة full-bleed القديمة اللي كانت تخلي الكرت يبان مختلف
          // تماماً عن شكل الموقع التسويقي.
          const SizedBox(height: 15,),
          Expanded(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: AspectRatio(
                    aspectRatio: 9 / 17.5,
                    child: InkWell(
                      onTap: onTap,
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1C1C1C),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withOpacity(0.22), blurRadius: 16, offset: const Offset(0, 10)),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(11),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              if (hasThumbnail)
                                SmartImage(path: thumbnailImagePath, fit: BoxFit.cover, errorBuilder: (_) => _placeholder())
                              else
                                _placeholder(),
                              // النوتش العلوي - تفصيلة تجميلية بس (نفس .template-photo::before)
                              Positioned(
                                top: 6,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Container(
                                    width: 36,
                                    height: 5,
                                    decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(4)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // شارة التصنيف الذهبية - تتدلى كوسام صغير فوق حافة الإطار
                // العلوية (نفس فكرة .template-tag: position:absolute;
                // top:-14px) بس بشكل أرقى: تدرج بلمعة، حدّ رفيع فاتح يفصلها
                // بأناقة عن الصورة تحتها، وظل خمري ناعم (بدل الأسود الفج)
                // عشان تتناسق مع باقي هوية التطبيق الذهبي/الخمري.
                Positioned(
                  top: -10,
                  right: 22,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [AppColors.gold, AppColors.goldDeep],
                      ),
                      borderRadius: BorderRadius.circular(100),
                      border: Border.all(color: Colors.white.withOpacity(0.55), width: 1),
                      boxShadow: [
                        BoxShadow(color: AppColors.maroon.withOpacity(0.28), blurRadius: 10, offset: const Offset(0, 3)),
                      ],
                    ),
                    child: Text(
                      categoryLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                        height: 1,
                      ),
                    ),
                  ),
                ),
                // شارة القفل (اسم الباقة) - مكدّسة تحت الشارة الذهبية
                // مباشرة وبنفس الجهة (يمين)، مو بالزاوية المقابلة. كانت
                // overlay أسود كامل يعتّم الصورة، فاستُبدلت بشارة صغيرة
                // (نفس أسلوب ribbon "Pro" بالمواقع المشابهة) تخلي القالب
                // واضح للمستخدم حتى لو مقفول.
                // الأحجام مصغّرة عن السابق: الأيقونة 10، الخط 9.5،
                // والحشو الداخلي أقل، عشان تناسب البطاقة الأصغر.
                if (locked)
                  Positioned(
                    top: 22,
                    right: 22,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [AppColors.maroon, Color(0xFF551017)]),
                        borderRadius: BorderRadius.circular(100),
                        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.18), blurRadius: 6, offset: const Offset(0, 2))],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.lock_outline, color: Colors.white, size: 10),
                          if (lockedPlanLabel != null) ...[
                            const SizedBox(width: 2),
                            Text(
                              lockedPlanLabel!,
                              style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold, height: 1),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                if (onDelete != null)
                  Positioned(
                    top: -6,
                    left: 18,
                    child: Material(
                      color: Colors.black45,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'حذف',
                        iconSize: 18,
                        icon: const Icon(Icons.delete_outline, color: Colors.white),
                        onPressed: onDelete,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            name,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5, color: AppColors.maroon),
          ),
          const SizedBox(height: 8),
          // صف الأزرار - نسّقت الطرفين (زر العين وزر "جرّب هذا القالب")
          // على نفس القواعد بالضبط بدل ما يكون كل واحد له منطق مختلف:
          // • نفس الارتفاع (kActionH) للاثنين، فيصيرون على نفس الخط
          //   البصري تمامًا مهما تغيّر عرض أي منهم.
          // • نفس الظل (kActionShadow) بدل ما يكون وحد بظل ووحد بدونه —
          //   هذا اللي يخلي العين مشتّتة، تحس إن فيه عنصرين من تصميمين
          //   مختلفين.
          // • نفس "لغة الاستدارة": دائرة كاملة للثانوي، Pill كامل للرئيسي
          //   — كلاهما "كامل الاستدارة" فيبقى الشكل عائلة واحدة.
          // • الفرق الوحيد المتعمّد بينهم هو التعبئة (Fill للرئيسي/
          //   Outline للثانوي) عشان يبين واضح مين الفعل الأهم بالعين.
          Builder(builder: (context) {
            const kActionH = 36.0; // ← ارتفاع موحّد للزرّين
            const kPrimaryW = 128.0; // ← عرض زر "جرّب هذا القالب"
            final kActionShadow = [
              BoxShadow(color: AppColors.maroon.withOpacity(0.22), blurRadius: 8, offset: const Offset(0, 3)),
            ];
            return SizedBox(
              height: kActionH,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (onPreview != null) ...[
                    SizedBox(
                      width: kActionH,
                      height: kActionH,
                      child: DecoratedBox(
                        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: kActionShadow),
                        child: OutlinedButton(
                          onPressed: onPreview,
                          style: OutlinedButton.styleFrom(
                            padding: EdgeInsets.zero,
                            backgroundColor: AppColors.surface,
                            side: const BorderSide(color: AppColors.maroon, width: 1.3),
                            foregroundColor: AppColors.maroon,
                            shape: const CircleBorder(),
                          ),
                          child: const Icon(Icons.visibility_outlined, size: 16),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Align(
                    alignment: Alignment.center,
                    child: SizedBox(
                      width: kPrimaryW,
                      height: kActionH,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: [AppColors.goldDeep, AppColors.gold],
                          ),
                          borderRadius: BorderRadius.circular(100),
                          boxShadow: kActionShadow,
                        ),
                        child: ElevatedButton(
                          onPressed: onTap,
                          style: ElevatedButton.styleFrom(
                            padding: EdgeInsets.zero,
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                            textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.1),
                          ),
                          child: Text(locked ? 'مقفل' : 'جرّب هذا القالب', overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _placeholder() => const DecoratedBox(
    decoration: BoxDecoration(gradient: AppColors.primaryGradient),
    child: Center(child: Icon(Icons.card_giftcard, color: Colors.white, size: 40)),
  );
}

/// خلفية الـ AppBar المموّجة بعائلة الوردي والأبيض فقط: ثلاث طبقات موجية
/// (وردي غامق شفاف ← وردي فاتح ← طبقة أمامية بتدرّج وردي وردة إلى أبيض)
/// فتبان الحافة كأنها أقمشة حرير متراكبة. لو تبي تغيّر الألوان عدّل الثوابت هنا فقط.
class _WaveAppBarBackground extends StatelessWidget {
  const _WaveAppBarBackground();

  static const Color _roseDeep = Color(0xFFEFA3B7);
  static const Color _roseSoft = Color(0xFFF6C3D0);
  static const Color _blushTop = Color(0xFFF3B9C8);
  static const Color _blushMid = Color(0xFFF8D2DC);
  static const Color _pearl = Color(0xFFFDEBF0);

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // الطبقة الخلفية: وردي غامق شفاف
        ClipPath(
          clipper: const _WaveClipper(inset: 3, amplitude: 4, phase: 2.2, waves: 1.3),
          child: ColoredBox(color: _roseDeep.withOpacity(0.55)),
        ),
        // الطبقة الوسطى: وردي فاتح
        ClipPath(
          clipper: const _WaveClipper(inset: 5, amplitude: 5, phase: 1.1),
          child: ColoredBox(color: _roseSoft.withOpacity(0.85)),
        ),
        // الطبقة الأمامية: تدرّج وردي وردة ← أبيض
        ClipPath(
          clipper: const _WaveClipper(inset: 8, amplitude: 6, phase: 0),
          child: const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [_blushTop, _blushMid, _pearl, Colors.white],
                stops: [0.0, 0.45, 0.8, 1.0],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// يقص الشكل بحافة سفلية على شكل موجة جيبية ناعمة.
/// [inset]: بعد خط منتصف الموجة عن أسفل الشريط، [amplitude]: ارتفاع الموجة،
/// [phase]: إزاحة بداية الموجة، [waves]: عدد الموجات على عرض الشريط
/// (الطبقات بقيم مختلفة عشان ما تتطابق).
class _WaveClipper extends CustomClipper<Path> {
  final double inset;
  final double amplitude;
  final double phase;
  final double waves;
  const _WaveClipper({required this.inset, required this.amplitude, required this.phase, this.waves = 1.6});

  @override
  Path getClip(Size size) {
    final path = Path()..moveTo(0, 0);
    for (double x = 0; x <= size.width; x += 3) {
      final y = size.height - inset + amplitude * math.sin(2 * math.pi * waves * x / size.width + phase);
      path.lineTo(x, y);
    }
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant _WaveClipper old) =>
      old.inset != inset || old.amplitude != amplitude || old.phase != phase || old.waves != waves;
}