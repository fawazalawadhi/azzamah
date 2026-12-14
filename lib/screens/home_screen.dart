import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/design_provider.dart';
import '../providers/template_provider.dart';
import '../theme/app_theme.dart';
import 'auth/login_screen.dart';
import 'design_screen.dart';
import 'template_gallery_screen.dart';

/// نقطة دخول التطبيق الافتراضية (azzamah.com/app) - شاشة توجيه بسيطة فقط،
/// بلا أي محتوى تسويقي (هذا محتوى الموقع الثابت azzamah.com بالكامل، ولا
/// داعي لتكراره هنا). كل زيارة - سواء عادية بلا أي بارامتر، أو محمّلة بـ
/// ?template=/?plan=/?start=1/?login=1 - تُوجَّه تلقائياً وفوراً لمعرض
/// القوالب أو شاشة التصميم أو شاشة تسجيل الدخول مباشرة، بدون أي نقرة
/// إضافية من الزائر.
///
/// [initialTemplateId] و[initialPlan] قادمين من query parameters بالرابط
/// (مثلاً azzamah.com/app?template=wedding-classic أو ?plan=standard) —
/// راجع _templateIdFromCurrentUrl() و_planFromCurrentUrl() بملف main.dart.
///
/// ✅ لا يوجد أي شرط تسجيل دخول لفتح معرض القوالب أو شاشة التصميم والتعديل
/// الفعلي. التسجيل يُطلب فقط لحظة "حفظ كقالب" أو "نشر الدعوة" (منطق موجود
/// أصلاً بـ design_screen.dart::_requireLogin)، مع الحفاظ الكامل على تصميم
/// المستخدم أثناء ذلك لأن DesignProvider حالة عامة فوق شاشة تسجيل الدخول.
///
/// ⚠️ [initialPlan] حالياً يُستخدم فقط لفتح مسار التصميم (نفس سلوك القالب
/// العادي) لأنه ما فيه شاشة تسعير/دفع فعلية بعد بالكود (هذي المرحلة 5).
/// لاحقاً لما تُبنى شاشة الدفع، تُستبدل هذي النقطة بتوجيه فعلي لها.
class HomeScreen extends StatefulWidget {
  final String? initialTemplateId;
  final String? initialPlan;
  final bool initialStartDesign;
  final bool initialOpenLogin;

  const HomeScreen({
    super.key,
    this.initialTemplateId,
    this.initialPlan,
    this.initialStartDesign = false,
    this.initialOpenLogin = false,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _autoRouteHandled = false;

  @override
  void initState() {
    super.initState();
    // ننتظر أول إطار عشان الـ BuildContext يكون جاهز تماماً (Navigator وProvider)
    // - التوجيه يحصل دائماً بغض النظر عن وجود بارامترات بالرابط أو لا.
    WidgetsBinding.instance.addPostFrameCallback((_) => _handleDeepLink(context));
  }

  /// يوجّه الزائر تلقائياً - إما مباشرة لشاشة تسجيل الدخول (لو موجود
  /// ?login=1، أولوية قصوى لأنه أوضح نية بالرابط)، أو لشاشة التصميم بقالب
  /// محدد (لو موجود ?template=)، أو لمعرض القوالب بكل الحالات الأخرى
  /// (بدون بارامترات، أو ?plan=، أو ?start=1).
  Future<void> _handleDeepLink(BuildContext context) async {
    if (_autoRouteHandled || !context.mounted) return;
    _autoRouteHandled = true;

    if (widget.initialOpenLogin) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
      return;
    }

    final templateId = widget.initialTemplateId;
    if (templateId == null) {
      context.read<TemplateProvider>().loadTemplates();
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const TemplateGalleryScreen()));
      return;
    }

    // فيه template ID محدد: نحمّل القوالب، نلقى القالب المطلوب، ونوجّه
    // المستخدم مباشرة لشاشة التصميم محمّلاً بهذا القالب - بدل ما يرجّعه
    // لمعرض القوالب من الصفر.
    final templateProvider = context.read<TemplateProvider>();
    await templateProvider.loadTemplates();
    if (!context.mounted) return;

    final matches = templateProvider.all.where((t) => t.id == templateId);
    if (matches.isEmpty) {
      // لم يُعثر على القالب (مثلاً رابط قديم أو ID غير صحيح) - نفتح المعرض
      // العادي بدل ما نعلّق المستخدم على شاشة فاضية.
      if (context.mounted) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const TemplateGalleryScreen()));
      }
      return;
    }

    if (context.mounted) {
      context.read<DesignProvider>().loadFromTemplate(matches.first);
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const DesignScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    // شاشة تحميل بسيطة فقط - تظهر للحظة قصيرة جداً أثناء التوجيه التلقائي
    // بالأعلى (تحميل القوالب من Supabase ثم الانتقال). ما فيها أي محتوى
    // تسويقي لأن هذا دور الموقع الثابت (azzamah.com) بالكامل.
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'عزّامة',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.blueDeep, letterSpacing: .5),
            ),
            SizedBox(height: 20),
            CircularProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
