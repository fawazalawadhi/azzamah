import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/event_category.dart';
import '../models/order_plan.dart';
import '../models/template_model.dart';
import '../providers/auth_provider.dart';
import '../providers/design_provider.dart';
import '../providers/template_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/smart_image.dart';
import '../widgets/account_sidebar.dart';
import '../widgets/brand_ui.dart';
import '../widgets/order_plan_sheet.dart';
import '../widgets/template_transfer_actions.dart';
import 'design_screen.dart';
import 'main_shell.dart';
import 'my_invitations_screen.dart';
import 'auth/login_screen.dart';

class TemplateGalleryScreen extends StatefulWidget {
  const TemplateGalleryScreen({super.key});

  @override
  State<TemplateGalleryScreen> createState() => _TemplateGalleryScreenState();
}

class _TemplateGalleryScreenState extends State<TemplateGalleryScreen> with SingleTickerProviderStateMixin {
  EventCategory? _filter; // null = عرض الكل
  String _query = '';
  String? _plan; // null = كل الباقات
  bool _favoritesOnly = false;
  late final TabController _tabController;

  // ما فيه نشر مجاني: الحساب العادي يفتح أي قالب ويصمم ويعاين، والدفع
  // يكون وقت النشر بباقة القالب (أقلها الأساسية). القفل باقي بس للشريك،
  // لأن دعواته تاخذ باقته المتفق عليها، فالقالب الأعلى منها مقفول عليه.
  // null = حساب عادي (ما فيه قفل).
  String? _userPlanTier(AuthProvider auth) => auth.partner?.planTier;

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
    final isAdmin = auth.isAdmin;
    // بعد الرسم: القراءة تنادي notifyListeners.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) templates.syncFavorites(userId: userId, isAdmin: isAdmin);
    });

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
          SystemTemplatesTab(
            filter: _filter,
            onFilterChanged: (c) => setState(() {
              _filter = c;
              _favoritesOnly = false;
            }),
            favoritesOnly: _favoritesOnly,
            onFavorites: () => setState(() {
              _filter = null;
              _favoritesOnly = true;
            }),
            userId: userId,
            isAdmin: isAdmin,
            query: _query,
            onQueryChanged: (q) => setState(() => _query = q),
            plan: _plan,
            onPlanChanged: (p) => setState(() => _plan = p),
            templates: templates,
            userPlanTier: _userPlanTier(auth),
            onStartBlank: () => _startBlank(context),
          ),
          _MyTemplatesTab(templates: templates, userId: userId, isAdmin: auth.isAdmin),
        ],
      ),
    );
  }

  Future<void> _startBlank(BuildContext context) async {
    final design = context.read<DesignProvider>();
    final auth = context.read<AuthProvider>();
    OrderChoice? order;
    if (!auth.isAdmin && !auth.isPartner) {
      order = await showOrderPlanSheet(context);
      if (order == null || !context.mounted) return;
    }
    design.resetBlank();
    if (order != null) await design.setOrder(order);
    if (!context.mounted) return;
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
                      foregroundColor: AppColors.mulberryDeep,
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

class SystemTemplatesTab extends StatelessWidget {
  final EventCategory? filter;
  final ValueChanged<EventCategory?> onFilterChanged;
  final String query;
  final ValueChanged<String> onQueryChanged;
  final String? plan;
  final ValueChanged<String?> onPlanChanged;
  final TemplateProvider templates;
  final String? userPlanTier;
  final VoidCallback onStartBlank;
  final bool favoritesOnly;
  final VoidCallback? onFavorites;
  final String? userId;
  final bool isAdmin;
  const SystemTemplatesTab({
    required this.filter,
    required this.onFilterChanged,
    required this.query,
    required this.onQueryChanged,
    required this.plan,
    required this.onPlanChanged,
    required this.templates,
    required this.userPlanTier,
    required this.onStartBlank,
    this.favoritesOnly = false,
    this.onFavorites,
    this.userId,
    this.isAdmin = false,
  });

  @override
  Widget build(BuildContext context) {
    // الزائر يشوف القلب (ويُطلب منه الدخول)، والمسجّل يشوفه لما تنقرأ مفضلته.
    final showHearts = onFavorites != null && (userId == null || templates.favoritesReady);
    final base = filter == null ? templates.systemTemplates() : templates.byCategory(filter!);
    final inCategory = favoritesOnly ? base.where((t) => templates.isFavorite(t.id)).toList() : base;
    final q = normalizeArabicSearch(query);
    final items = inCategory
        .where((t) => q.isEmpty || normalizeArabicSearch(t.name).contains(q))
        .toList();
    final searching = q.isNotEmpty;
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
                      tint: AppColors.surface,
                      selected: filter == null && !favoritesOnly,
                      onTap: () => onFilterChanged(null),
                    ),
                    if (onFavorites != null)
                      _CategoryCircle(
                        label: 'المفضلة',
                        icon: Icons.favorite_rounded,
                        tint: AppColors.surface,
                        selected: favoritesOnly,
                        onTap: onFavorites!,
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
                    decoration: BoxDecoration(color: AppColors.warningBg, borderRadius: BorderRadius.circular(12)),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 18),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text('تعذّر تحميل القوالب، نعرض قوالب مؤقتة. تأكد من الاتصال.', style: TextStyle(fontSize: 12, color: AppColors.ink)),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: AppColors.mulberry),
                          onPressed: () => templates.loadTemplates(userId: userId),
                          child: const Text('إعادة المحاولة', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Row(
                  children: [
                    const Text('القوالب', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
                    const SizedBox(width: 8),
                    if (!templates.isLoading)
                      Text('${items.length}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textMuted)),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              sliver: SliverToBoxAdapter(
                child: _TemplateSearchField(query: query, onChanged: onQueryChanged),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              sliver: SliverToBoxAdapter(
                // القوالب ما لها باقة: أي قالب يشتغل مع البسيطة والزفاف،
                // والعميل يختار باقته بعد ما يختار القالب.
                child: Row(
                  children: const [
                    Icon(Icons.auto_awesome_outlined, size: 16, color: AppColors.mulberry),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'كل القوالب تشتغل مع كل الباقات. اختر اللي يعجبك، وبعدها تختار باقتك.',
                        style: TextStyle(fontSize: 12.5, color: AppColors.textSoft, height: 1.4),
                      ),
                    ),
                  ],
                ),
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
              SliverToBoxAdapter(
                child: searching
                    ? Column(
                        children: [
                          const _EmptyState(icon: Icons.search_off_rounded, message: 'ما فيه قوالب تطابق بحثك'),
                          TextButton(
                            onPressed: () {
                              onQueryChanged('');
                            },
                            child: const Text('امسح البحث'),
                          ),
                        ],
                      )
                    : favoritesOnly
                        ? _EmptyState(
                            icon: Icons.favorite_border_rounded,
                            message: userId == null ? 'سجّل الدخول عشان تحفظ القوالب في المفضلة.' : 'مفضلتك فاضية. اضغط القلب على أي قالب يعجبك.',
                            action: userId == null ? const _LoginButton() : null,
                          )
                        : const _EmptyState(icon: Icons.category_outlined, message: 'لا توجد قوالب في هذا التصنيف بعد'),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverGrid(
                  gridDelegate: _gridDelegateFor(constraints.maxWidth),
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final t = items[index];
                      return _TemplateCard(
                        name: t.name,
                        thumbnailImagePath: t.thumbnailImagePath,
                        categoryLabel: t.category.arabicLabel,
                        onTap: () => _openInDesigner(context, t),
                        onPreview: () => _openPreview(context, t),
                        favorite: showHearts ? templates.isFavorite(t.id) : null,
                        onFavorite: showHearts ? () => _toggleFavorite(context, templates, t.id, userId) : null,
                        likes: isAdmin && templates.favoritesReady ? templates.likeCount(t.id) : null,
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

Future<void> _toggleFavorite(BuildContext context, TemplateProvider templates, String templateId, String? userId) async {
  if (userId == null) {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
    return;
  }
  final messenger = ScaffoldMessenger.of(context);
  if (!await templates.toggleFavorite(templateId, userId)) {
    messenger.showSnackBar(const SnackBar(content: Text('تعذّر حفظ المفضلة، تأكد من الاتصال وحاول مرة أخرى.')));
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

// كانت كل مناسبة بلون فاتح مختلف (وردي، برتقالي، بنفسجي، أخضر، أصفر)،
// وصارت كلها بيضاء بحلقة ذهبية عشان تمشي مع هوية التوتي والذهبي.
Color _categoryTint(EventCategory c) => AppColors.surface;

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
              // دائرة بيضاء بحلقة ذهبية رفيعة، والمختارة توتي غامق بأيقونة ذهبية.
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: selected ? null : tint,
                  gradient: selected ? AppColors.primaryGradient : null,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? AppColors.goldLogo : AppColors.goldLogo.withValues(alpha: .45),
                    width: selected ? 1.6 : 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.mulberryDeep.withValues(alpha: selected ? .22 : .06),
                      blurRadius: selected ? 12 : 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Icon(icon, color: selected ? AppColors.goldAccent : AppColors.mulberry, size: 26),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.mulberry : AppColors.ink,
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
  /// الأدمن: زر "استيراد قالب" فوق القائمة وزر تصدير على كل قالب.
  final bool isAdmin;
  const _MyTemplatesTab({required this.templates, required this.userId, this.isAdmin = false});

  @override
  Widget build(BuildContext context) {
    if (userId == null) {
      return const _EmptyState(
        icon: Icons.lock_outline_rounded,
        message: 'سجّل الدخول لعرض وحفظ قوالبك الخاصة.',
        action: _LoginButton(),
      );
    }
    if (templates.isLoading) return const Center(child: CircularProgressIndicator(color: AppColors.gold));

    final items = templates.userTemplates(userId!);
    final importBar = !isAdmin
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                icon: const Icon(Icons.file_upload_outlined),
                label: const Text('استيراد قالب'),
                onPressed: () => importTemplateWithUi(context),
              ),
            ),
          );
    if (items.isEmpty) {
      // الشريك ممكن يكون له حد أعلى يحدده الأدمن، فما نكتب له رقم.
      final empty = _EmptyState(
        icon: Icons.dashboard_customize_outlined,
        message: context.watch<AuthProvider>().isPartner
            ? 'لا توجد قوالب خاصة بعد.\nيمكنك حفظ تصميمك الحالي كقالب من شاشة التصميم.'
            : 'لا توجد قوالب خاصة بعد.\nيمكنك حفظ تصميمك الحالي كقالب من شاشة التصميم (حتى 3 قوالب).',
      );
      if (importBar == null) return empty;
      return Column(children: [importBar, Expanded(child: empty)]);
    }

    final grid = Padding(
      padding: const EdgeInsets.all(16),
      child: _TemplateGrid(
        items: items,
        cardBuilder: (t) => _TemplateCard(
          name: t.name,
          thumbnailImagePath: t.thumbnailImagePath,
          categoryLabel: t.category.arabicLabel,
          onTap: () => _openInDesigner(context, t),
          onEdit: () => _openTemplateForEditing(context, t),
          onExport: isAdmin ? () => exportTemplateWithUi(context, t) : null,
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
    if (importBar == null) return grid;
    return Column(children: [importBar, Expanded(child: grid)]);
  }
}

/// حالة فاضية موحّدة (أيقونة خفيفة + نص) بدل نص عادي بمنتصف الشاشة -
/// تحس الشاشة أقل "فاضية" بصريًا بدون أي تكلفة أداء (Widget ثابت بسيط).
class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  /// زر تحت النص (مثلاً «تسجيل الدخول») بدل رسالة بلا خطوة تالية.
  final Widget? action;
  const _EmptyState({required this.icon, required this.message, this.action});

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
            if (action != null) ...[
              const SizedBox(height: 14),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

class _LoginButton extends StatelessWidget {
  const _LoginButton();

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
      child: const Text('تسجيل الدخول'),
    );
  }
}

Future<void> _openInDesigner(BuildContext context, TemplateModel template) async {
  final templates = context.read<TemplateProvider>();
  final design = context.read<DesignProvider>();
  final navigator = Navigator.of(context);
  final auth = context.read<AuthProvider>();

  // العميل يختار باقته بعد القالب (الأدمن والشريك عندهم باقتهم).
  var order = OrderChoice.wedding;
  if (!auth.isAdmin && !auth.isPartner) {
    final picked = await showOrderPlanSheet(context, subtitle: 'قالب «${template.name}» يشتغل مع الباقتين، والباقة تحدد وش يطلع في دعوتك. تقدر تغيّرها قبل الدفع.');
    if (picked == null || !context.mounted) return;
    order = picked;
  }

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
    design.loadFromTemplate(template.copyWith(draftSnapshot: draft), order: order);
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

/// يفتح قالب خاص للتعديل هو نفسه: زر النشر يصير "تحديث القالب" والحفظ
/// يكتب فوقه بدل ما ينشئ دعوة أو قالب جديد.
Future<void> _openTemplateForEditing(BuildContext context, TemplateModel template) async {
  final templates = context.read<TemplateProvider>();
  final design = context.read<DesignProvider>();
  final navigator = Navigator.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator(color: AppColors.gold)),
  );
  try {
    final draft = await templates.fetchDraftFor(template.id);
    navigator.pop();
    design.loadTemplateForEditing(template.copyWith(draftSnapshot: draft));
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
  /// يفتح القالب نفسه للتعديل (قوالبي الخاصة)، والحفظ يحدّثه بزر "تحديث القالب".
  final VoidCallback? onEdit;
  /// الأدمن: تصدير القالب كملف ZIP.
  final VoidCallback? onExport;
  /// قلب المفضلة (null = ما يظهر).
  final bool? favorite;
  final VoidCallback? onFavorite;
  /// عدد الإعجابات، للأدمن بس.
  final int? likes;
  const _TemplateCard({
    required this.name,
    required this.categoryLabel,
    required this.onTap,
    this.thumbnailImagePath,
    this.onPreview,
    this.onDelete,
    this.onEdit,
    this.onExport,
    this.favorite,
    this.onFavorite,
    this.likes,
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
                    if (onFavorite != null)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: _RoundIconButton(
                          icon: favorite == true ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          tooltip: favorite == true ? 'إزالة من المفضلة' : 'أضف للمفضلة',
                          onPressed: onFavorite!,
                          danger: favorite == true,
                        ),
                      ),
                    if (onEdit != null)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: _RoundIconButton(icon: Icons.edit_outlined, tooltip: 'تعديل القالب', onPressed: onEdit!),
                      ),
                    if (onExport != null)
                      Positioned(
                        top: 56,
                        right: 8,
                        child: _RoundIconButton(icon: Icons.file_download_outlined, tooltip: 'تصدير القالب', onPressed: onExport!),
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
                            style: const TextStyle(fontSize: 12, color: AppColors.textSoft),
                          ),
                        ),
                        if (likes != null) ...[
                          const Icon(Icons.favorite_rounded, size: 13, color: AppColors.mulberry),
                          const SizedBox(width: 3),
                          Text('$likes', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mulberry)),
                        ],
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
        icon: Icon(icon, color: danger ? AppColors.danger : AppColors.mulberryDeep),
        onPressed: onPressed,
      ),
    );
  }
}


/// يوحّد الحروف العربية للبحث: يشيل التشكيل والتطويل، ويوحّد الألف والتاء
/// المربوطة والياء، عشان «قاعه» تلقى «قاعة».
String normalizeArabicSearch(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class _TemplateSearchField extends StatefulWidget {
  final String query;
  final ValueChanged<String> onChanged;
  const _TemplateSearchField({required this.query, required this.onChanged});

  @override
  State<_TemplateSearchField> createState() => _TemplateSearchFieldState();
}

class _TemplateSearchFieldState extends State<_TemplateSearchField> {
  late final TextEditingController _c = TextEditingController(text: widget.query);

  @override
  void didUpdateWidget(covariant _TemplateSearchField old) {
    super.didUpdateWidget(old);
    if (widget.query != _c.text) _c.text = widget.query;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _c,
      onChanged: widget.onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'ابحث باسم القالب',
        prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textMuted),
        suffixIcon: _c.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'مسح',
                icon: const Icon(Icons.close_rounded, size: 20),
                onPressed: () {
                  _c.clear();
                  widget.onChanged('');
                },
              ),
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: AppColors.mulberry.withValues(alpha: .12))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: AppColors.mulberry, width: 1.4)),
      ),
    );
  }
}
