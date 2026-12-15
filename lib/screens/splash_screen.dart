import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/woven_ribbon.dart';

/// شاشة البداية (Splash) — تعرض لوقو التطبيق بحركة نبض مستمرة لثانيتين
/// تقريباً، ثم تنتقل تلقائياً لـ [nextScreen] (الرئيسية أو صفحة دعوة مباشرة
/// حسب الرابط). تظهر لأي زائر بغض النظر عن نوع الدخول - مجرد لحظة علامة
/// تجارية قصيرة، مو محتوى تسويقي.
class SplashScreen extends StatefulWidget {
  final Widget nextScreen;
  const SplashScreen({super.key, required this.nextScreen});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.92, end: 1.08).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

    Future.delayed(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => widget.nextScreen));
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
        child: Column(
          children: [
            const WovenRibbon(),
            Expanded(
              child: Center(
                child: ScaleTransition(
                  scale: _pulse,
                  child: Image.asset('assets/images/logo_full.png', width: 200),
                ),
              ),
            ),
            const WovenRibbon(),
          ],
        ),
      ),
    );
  }
}
