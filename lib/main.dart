import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:azzamah/screens/guest_ticket_screen.dart';
import 'package:azzamah/screens/guard_entry_screen.dart';
import 'providers/auth_provider.dart';
import 'providers/design_provider.dart';
import 'providers/template_provider.dart';
import 'screens/home_screen.dart';
import 'screens/invitation_view_screen.dart';
import 'screens/splash_screen.dart';
import 'services/supabase_config.dart';
import 'services/app_update_gate.dart';
import 'theme/app_theme.dart';
import 'widgets/password_recovery_listener.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // شجرة قارئ الشاشة على الويب: تشتغل بس لو الرابط فيه ?a11y=1 (لأدوات
  // التصفح الآلي والاختبار). تشغيلها للكل بطّأ التمرير بجوال ضعيف (قياس
  // 23 ديسمبر 2026: متوسط الإطار من 68 إلى 107 ملي ثانية). قارئ الشاشة
  // نفسه يقدر يفعّلها بدونها من زر "Enable accessibility" المخفي بفلاتر.
  if (kIsWeb && wantsWebSemantics(Uri.base)) {
    SemanticsBinding.instance.ensureSemantics();
  }
  // تهيئة الاتصال بقاعدة بيانات Supabase (المصادقة + الجداول) + تنسيق
  // التاريخ العربي، ملفوفتين بـtry/catch: بدونه، أي فشل هنا (شبكة، CORS،
  // مفتاح غير صالح على نطاق الاستضافة الفعلي...) يرمي استثناء من main()
  // نفسها قبل ما توصل لـrunApp() إطلاقاً - يعني فليتر ما يرسم ولا بكسل
  // واحد، وبدون أي رسالة خطأ ظاهرة (شاشة بيضاء صامتة تماماً، أُبلِغ عنها
  // فعلياً بعد أحد عمليات النشر). الآن أي فشل يظهر برسالة واضحة على
  // الشاشة نفسها بدل شاشة بيضاء بلا تفسير.
  try {
    await SupabaseConfig.initialize();
    await initializeDateFormatting('ar');
  } catch (e) {
    runApp(_StartupErrorApp(error: e.toString()));
    return;
  }
  final invitationSlug = _slugFromCurrentUrl();

  final guestToken = _guestTokenFromCurrentUrl();
  final isGuardRoute = _isGuardRoute();
  final guardPrefilledCode = _guardCodeFromCurrentUrl();
  final initialTemplateId = _templateIdFromCurrentUrl();
  final initialPlan = _planFromCurrentUrl();
  final initialStartDesign = _startDesignFromCurrentUrl();
  final initialOpenLogin = _openLoginFromCurrentUrl();
  final launchedFromAuthLink = openedFromAuthLink(Uri.base);

  runApp(AzzamahApp(
    invitationSlug: invitationSlug,
    guestToken: guestToken,
    isGuardRoute: isGuardRoute,
    guardPrefilledCode: guardPrefilledCode,
    initialTemplateId: initialTemplateId,
    initialPlan: initialPlan,
    initialStartDesign: initialStartDesign,
    initialOpenLogin: initialOpenLogin,
    launchedFromAuthLink: launchedFromAuthLink,
  ));
}

/// يقرأ مسار الرابط الذي فُتح فيه التطبيق فعلياً بالمتصفح (مثلاً
/// https://azzamah.com/i/ahmad-sara-abc123) ويستخرج الـ slug إن وُجد.
/// يعمل هذا بدون أي حزمة توجيه إضافية لأننا نحتاج فقط قراءة الرابط الأولي
/// مرة واحدة عند الإقلاع، وليس تغييره أثناء تنقل المستخدم داخل التطبيق.
/// شرط استضافة أساسي: يجب أن يكون السيرفر مهيأ لإعادة توجيه كل المسارات
/// إلى index.html (SPA rewrite) وإلا ستحصل صفحة 404 من السيرفر قبل ما
/// يوصل الطلب لتطبيق Flutter أصلاً.
String? _slugFromCurrentUrl() {
  final segments = Uri.base.pathSegments;
  final i = segments.indexOf('i');
  if (i != -1 && i + 1 < segments.length && segments[i + 1].isNotEmpty) {
    return segments[i + 1];
  }
  return null;
}
// جنب دالة _slugFromCurrentUrl الموجودة
String? _guestTokenFromCurrentUrl() {
  final segments = Uri.base.pathSegments;
  final g = segments.indexOf('g');
  if (g != -1 && g + 1 < segments.length && segments[g + 1].isNotEmpty) {
    return segments[g + 1];
  }
  return null;
}

/// رابط بوابة الحارس: azzamah.com/app/guard أو azzamah.com/app/guard/CODE
/// (الرمز اختياري بالرابط - يقدر صاحب الدعوة يرسله منفصل لأمان أكثر)
bool _isGuardRoute() => Uri.base.pathSegments.contains('guard');

String? _guardCodeFromCurrentUrl() {
  final segments = Uri.base.pathSegments;
  final gd = segments.indexOf('guard');
  if (gd != -1 && gd + 1 < segments.length && segments[gd + 1].isNotEmpty) {
    return segments[gd + 1];
  }
  return null;
}

/// يقرأ ?template=ID من رابط الإقلاع - قادم من زر "جرّب هذا القالب" بالصفحة
/// الثابتة (azzamah.com/app?template=wedding-classic). يُستخدم لتوجيه
/// المستخدم مباشرة لشاشة التصميم بهذا القالب بدل ما يرجّعه لمعرض القوالب من
/// الصفر (راجع HomeScreen._handleDeepLink).
String? _templateIdFromCurrentUrl() {
  final id = Uri.base.queryParameters['template'];
  return (id != null && id.isNotEmpty) ? id : null;
}

/// يقرأ ?plan=X من رابط الإقلاع - قادم من زر باقة معيّنة بصفحة التسعير
/// الثابتة (azzamah.com/app?plan=standard). حالياً يُستخدم فقط لفتح مسار
/// التصميم العادي لأنه ما فيه شاشة دفع فعلية بعد (راجع الملاحظة بأعلى
/// HomeScreen).
String? _planFromCurrentUrl() {
  final plan = Uri.base.queryParameters['plan'];
  return (plan != null && plan.isNotEmpty) ? plan : null;
}

/// يقرأ ?start=1 من رابط الإقلاع - قادم من أزرار "ابدأ التصميم"/"صمّم
/// دعوتك" بالصفحة التسويقية الثابتة (azzamah.com/app?start=1) اللي ما
/// عندها قالب أو باقة محددة سلفاً (بخلاف ?template= أو ?plan=). بدونها
/// كان الزائر يهبط بالصفحة الرئيسية لتطبيق فلاتر ويحتاج يضغط "صمّم
/// دعوتك الآن" مرة ثانية - نفس النقرة بالضبط اللي سواها بالموقع التسويقي
/// أصلاً، رحلة مزدوجة بلا داعٍ. الآن يُفتح معرض القوالب مباشرة (راجع
/// HomeScreen._handleDeepLink) بالضبط متل سلوك ?plan= الحالي.
bool _startDesignFromCurrentUrl() => Uri.base.queryParameters['start'] == '1';

/// يقرأ ?login=1 من رابط الإقلاع - قادم من زر "تسجيل الدخول" الجديد
/// بالصفحة التسويقية الثابتة (azzamah.com/app?login=1)، بجانب زر "صمّم
/// دعوتك" مباشرة بشريط التنقل. يفتح شاشة تسجيل الدخول فوراً بدل ما
/// يمرّ الزائر بمعرض القوالب أولاً.
bool _openLoginFromCurrentUrl() => Uri.base.queryParameters['login'] == '1';

class AzzamahApp extends StatelessWidget {
  final String? invitationSlug;
  final String? guestToken;
  final bool isGuardRoute;
  final String? guardPrefilledCode;
  final String? initialTemplateId;
  final String? initialPlan;
  final bool initialStartDesign;
  final bool initialOpenLogin;
  final bool launchedFromAuthLink;
  const AzzamahApp({
    super.key,
    this.invitationSlug,
    this.guestToken,
    this.isGuardRoute = false,
    this.guardPrefilledCode,
    this.initialTemplateId,
    this.initialPlan,
    this.initialStartDesign = false,
    this.initialOpenLogin = false,
    this.launchedFromAuthLink = false,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        // الشريك يبدأ دعواته الجديدة بباقته المتفق عليها بدل المجانية.
        ChangeNotifierProxyProvider<AuthProvider, DesignProvider>(
          create: (_) => DesignProvider(),
          update: (_, auth, design) => design!
            ..updateAdmin(auth.isAdmin)
            ..updatePartnerPlanTier(auth.partner?.planTier),
        ),
        ChangeNotifierProvider(create: (_) => TemplateProvider()),
      ],
      child: MaterialApp(
        title: 'عزّامة',
        navigatorKey: appNavigatorKey,
        scaffoldMessengerKey: appMessengerKey,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        // المنصة عربية بالكامل، لذلك نفرض اتجاه RTL دائماً
        locale: const Locale('ar'),
        // بدون هذي، منتقي التاريخ والوقت وقوائم النسخ واللصق تطلع بالإنجليزي
        // رغم إن لغة التطبيق عربية.
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        // حذفنا خلفية homescreen1.png (كانت 531 كيلوبايت) اللي كانت تترسم
        // هنا خلف كل شاشة بالتطبيق (builder على مستوى MaterialApp بالكامل).
        // تتبعنا فعلياً وطلع إنها ما تظهر أبداً لأي زائر حقيقي: كل شاشة
        // بالمسار العادي (HomeScreen، LoginScreen، TemplateGalleryScreen،
        // DesignScreen، MyInvitationsScreen) عندها أصلاً خلفية homescreen.jpg
        // الخاصة بيها تغطي كامل الشاشة فوق هذي الطبقة - فكانت تتحمّل من
        // الشبكة بلا أي فايدة بصرية فعلية، لكل زيارة بغض النظر عن الصفحة.
        // (الشاشات الوحيدة المستثناة أصلاً - تذكرة الضيف/بوابة الحارس/عرض
        // الدعوة - عندها خلفياتها الخاصة من قبل وما تأثرت بهذا التغيير).
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          // شاشة "حدّث التطبيق" لنسخة الأندرويد فقط (الويب ما يتأثر).
          // ومراقب رابط «نسيت كلمة المرور»: يفتح شاشة الكلمة الجديدة.
          child: PasswordRecoveryListener(
            launchedFromAuthLink: launchedFromAuthLink,
            child: AppUpdateGate(child: child!),
          ),
        ),

        home: guestToken != null
            ? GuestTicketScreen(token: guestToken!)
            : isGuardRoute
                ? GuardEntryScreen(prefilledCode: guardPrefilledCode)
                : (invitationSlug != null
                    ? InvitationViewScreen(slug: invitationSlug!)
                    : HomeScreen(
                        initialTemplateId: initialTemplateId,
                        initialPlan: initialPlan,
                        initialStartDesign: initialStartDesign,
                        initialOpenLogin: initialOpenLogin,
                      )),
      ),
    );
  }
}

/// شاشة احتياطية تظهر بدل الصفحة البيضاء الصامتة لو فشلت تهيئة Supabase أو
/// تنسيق التاريخ عند إقلاع التطبيق (راجع تعليق main() أعلاه). تعرض رسالة
/// الخطأ الفعلية عشان يقدر أي حد يشخّص السبب بمجرد فتح الصفحة، بدون أدوات
/// مطوّرين.
class _StartupErrorApp extends StatelessWidget {
  final String error;
  const _StartupErrorApp({required this.error});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: AppColors.pageBg,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, color: AppColors.danger, size: 44),
                const SizedBox(height: 16),
                const Text(
                  'تعذّر تشغيل التطبيق',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  textDirection: TextDirection.rtl,
                ),
                const SizedBox(height: 8),
                const Text(
                  'صار خطأ أثناء الاتصال بالخادم. جرّب تحديث الصفحة، ولو استمرت المشكلة أرسل النص التالي للدعم الفني:',
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(fontSize: 13, color: AppColors.textSoft),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(
                    error,
                    style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
                    textDirection: TextDirection.ltr,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


/// هل الرابط يطلب تشغيل شجرة قارئ الشاشة دايماً؟ (?a11y=1 أو ?a11y=true)
bool wantsWebSemantics(Uri uri) {
  final v = uri.queryParameters['a11y'];
  return v == '1' || v == 'true';
}
