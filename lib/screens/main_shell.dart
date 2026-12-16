import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/account_sidebar.dart';
import 'my_invitations_screen.dart';
import 'template_gallery_screen.dart';

/// الهيكل الرئيسي للتطبيق: شريط سفلي ثابت فيه ثلاث خانات
/// (القوالب / دعواتي / حسابي)، بدل ما "دعواتي" تنفتح كصفحة فوق المعرض.
/// "حسابي" يفتح القائمة الجانبية (معلومات الحساب والباقات والدعم).
class MainShell extends StatefulWidget {
  final int initialIndex;
  const MainShell({super.key, this.initialIndex = 0});

  /// يرجّع حالة الهيكل لو الشاشة الحالية داخله (null لو مفتوحة لحالها).
  static MainShellState? of(BuildContext context) => context.findAncestorStateOfType<MainShellState>();

  @override
  State<MainShell> createState() => MainShellState();
}

class MainShellState extends State<MainShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late int _index = widget.initialIndex.clamp(0, 1);

  // كل مرة يرجع المستخدم لتبويب "دعواتي" نعيد تحميلها (ممكن نشر دعوة أو
  // سجّل دخول من مكان ثاني بينها).
  int _invitationsVersion = 0;
  bool _invitationsOpened = false;

  /// ينقل لتبويب "دعواتي" (يُستدعى من زر "دعواتي" بالمعرض).
  void showInvitations() => _select(1);

  /// ينقل لتبويب القوالب.
  void showTemplates() => _select(0);

  void _select(int i) {
    if (i == 2) {
      _scaffoldKey.currentState?.openDrawer();
      return;
    }
    setState(() {
      if (i == 1) {
        _invitationsOpened = true;
        _invitationsVersion++;
      }
      _index = i;
    });
  }

  @override
  void initState() {
    super.initState();
    if (_index == 1) _invitationsOpened = true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppColors.pageBg,
      drawer: const Drawer(width: kAccountSidebarWidth, child: AccountSidebar()),
      body: IndexedStack(
        index: _index,
        children: [
          const TemplateGalleryScreen(),
          // ما نبني "دعواتي" إلا لما تنفتح أول مرة (بدون طلبات زيادة عند فتح التطبيق).
          _invitationsOpened ? MyInvitationsScreen(key: ValueKey(_invitationsVersion)) : const SizedBox.shrink(),
        ],
      ),
      // الشريط السفلي: توتي غامق بخط ذهبي رفيع فوقه، والخانة المختارة
      // بالذهبي. ألوان الخانات نفسها من navigationBarTheme بـ app_theme.dart.
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppColors.navGradient,
          border: Border(top: BorderSide(color: AppColors.goldLogo.withValues(alpha: .45), width: 1)),
          boxShadow: [BoxShadow(color: AppColors.mulberryDeep.withValues(alpha: .22), blurRadius: 18, offset: const Offset(0, -4))],
        ),
        child: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _select,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'القوالب'),
              NavigationDestination(icon: Icon(Icons.mail_outline_rounded), selectedIcon: Icon(Icons.mail_rounded), label: 'دعواتي'),
              NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: 'حسابي'),
            ],
          ),
        ),
      ),
    );
  }
}
