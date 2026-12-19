import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/template_provider.dart';
import '../../theme/app_theme.dart';
import 'admin_audio_presets_screen.dart';
import 'admin_awaiting_payment_screen.dart';
import 'admin_discount_codes_screen.dart';
import 'admin_partners_screen.dart';
import 'admin_plans_screen.dart';
import 'admin_social_links_screen.dart';
import 'admin_templates_screen.dart';

/// نقطة الدخول الموحّدة للوحة الأدمن - حالياً قسمان (القوالب العامة،
/// وباقات المستخدمين)، وأي أداة أدمن مستقبلية (مثل لوحة تحليلات المرحلة
/// 6.6) تُضاف هنا كبطاقة ثالثة بدل فتح مسار جديد من الصفحة الرئيسية.
class AdminHomeScreen extends StatelessWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة الأدمن')),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            _AdminCard(
              icon: Icons.lock_open_rounded,
              title: 'بانتظار الدفع',
              subtitle: 'الدعوات المحفوظة اللي تنتظر الدفع، وفتحها للنشر بعد ما يوصل المبلغ',
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAwaitingPaymentScreen()));
              },
            ),
            const SizedBox(height: 12),
            _AdminCard(
              icon: Icons.card_giftcard,
              title: 'القوالب العامة',
              subtitle: 'إضافة/تعديل/حذف القوالب الظاهرة للجميع بالمعرض',
              onTap: () {
                context.read<TemplateProvider>().loadTemplates();
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminTemplatesScreen()));
              },
            ),
            const SizedBox(height: 12),
            _AdminCard(
              icon: Icons.workspace_premium_outlined,
              title: 'باقات المستخدمين',
              subtitle: 'البحث عن دعوة وتفعيل باقتها بعد الدفع (البسيطة/الزفاف/البوابة)',
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPlansScreen()));
              },
            ),
            const SizedBox(height: 12),
            _AdminCard(
              icon: Icons.handshake_outlined,
              title: 'الشركاء',
              subtitle: 'تحويل حساب لشريك وتحديد باقته وعدد دعواته وظهوره بالموقع',
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminPartnersScreen()));
              },
            ),
            const SizedBox(height: 12),
            _AdminCard(
              icon: Icons.local_offer_outlined,
              title: 'أكواد الخصم',
              subtitle: 'إنشاء كوبونات عامة وتحديد نسبتها وباقاتها وعدد استخداماتها',
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminDiscountCodesScreen()));
              },
            ),
            const SizedBox(height: 12),
            _AdminCard(
              icon: Icons.share_outlined,
              title: 'روابط السوشيل ميديا',
              subtitle: 'حسابات عزّامة اللي تطلع بفوتر الموقع وبقائمة التطبيق (إضافة، ترتيب، إخفاء)',
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminSocialLinksScreen()));
              },
            ),
            const SizedBox(height: 12),
            _AdminCard(
              icon: Icons.library_music_outlined,
              title: 'الأصوات الجاهزة',
              subtitle: 'رفع الأصوات اللي يختار منها أصحاب الدعوات الموسيقى الخلفية',
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAudioPresetsScreen()));
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _AdminCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: CircleAvatar(backgroundColor: AppColors.blueDeep, child: Icon(icon, color: Colors.white)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_left),
        onTap: onTap,
      ),
    );
  }
}
