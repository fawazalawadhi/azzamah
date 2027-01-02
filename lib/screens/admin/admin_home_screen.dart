import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/template_provider.dart';
import '../../services/supabase_config.dart';
import '../../theme/app_theme.dart';
import 'admin_audio_presets_screen.dart';
import 'admin_awaiting_payment_screen.dart';
import 'admin_discount_codes_screen.dart';
import 'admin_partners_screen.dart';
import 'admin_plans_screen.dart';
import 'admin_print_orders_screen.dart';
import 'admin_prices_screen.dart';
import 'admin_prints_screen.dart';
import 'admin_social_links_screen.dart';
import 'admin_templates_screen.dart';

/// لوحة الأدمن: عدّاد الدعوات فوق، وتحته الأدوات مقسّمة بأربع مجموعات
/// واضحة (الدعوات والدفع، الأسعار والعروض، المحتوى، الحسابات). كل الأدوات
/// هنا للأدمن بس: الدوال اللي وراها تتحقق من azz_is_admin بالسيرفر.
class AdminHomeScreen extends StatelessWidget {
  const AdminHomeScreen({super.key});

  void _go(BuildContext context, Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة الأدمن')),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            const AdminStatsCard(),
            const _GroupTitle('الدعوات والدفع'),
            _AdminCard(
              icon: Icons.lock_open_rounded,
              title: 'بانتظار الدفع',
              subtitle: 'الدعوات اللي تنتظر الدفع، وفتحها للنشر بعد ما يوصل المبلغ',
              onTap: () => _go(context, const AdminAwaitingPaymentScreen()),
            ),
            _AdminCard(
              icon: Icons.workspace_premium_outlined,
              title: 'باقة دعوة وتخصيصها',
              subtitle: 'تبحث عن دعوة، تفعّل باقتها، وتزيد تذاكرها أو تشيل «صنع بواسطة عزّامة»',
              onTap: () => _go(context, const AdminPlansScreen()),
            ),
            const _GroupTitle('الأسعار والعروض'),
            _AdminCard(
              icon: Icons.sell_outlined,
              title: 'الأسعار وعرض الإطلاق',
              subtitle: 'سعر كل باقة بالعملتين، وتشغيل العرض أو إيقافه في كل مكان',
              onTap: () => _go(context, const AdminPricesScreen()),
            ),
            _AdminCard(
              icon: Icons.local_offer_outlined,
              title: 'أكواد الخصم',
              subtitle: 'كوبونات بنسبة أو مبلغ، وباقاتها وعدد استخداماتها',
              onTap: () => _go(context, const AdminDiscountCodesScreen()),
            ),
            const _GroupTitle('المحتوى'),
            _AdminCard(
              icon: Icons.dashboard_customize_outlined,
              title: 'القوالب العامة',
              subtitle: 'إضافة وتعديل وحذف القوالب اللي يشوفها الكل',
              onTap: () {
                context.read<TemplateProvider>().loadTemplates();
                _go(context, const AdminTemplatesScreen());
              },
            ),
            _AdminCard(
              icon: Icons.print_outlined,
              title: 'مطبوعات المناسبات',
              subtitle: 'المنتجات وأسعارها وعروضها، والأقسام والتوصيل',
              onTap: () => _go(context, const AdminPrintsScreen()),
            ),
            _AdminCard(
              icon: Icons.shopping_bag_outlined,
              title: 'طلبات المطبوعات',
              subtitle: 'الطلبات الجديدة وحالة كل طلب',
              onTap: () => _go(context, const AdminPrintOrdersScreen()),
            ),
            _AdminCard(
              icon: Icons.library_music_outlined,
              title: 'الأصوات الجاهزة',
              subtitle: 'الأصوات اللي يختار منها أصحاب الدعوات الموسيقى',
              onTap: () => _go(context, const AdminAudioPresetsScreen()),
            ),
            _AdminCard(
              icon: Icons.share_outlined,
              title: 'روابط السوشيل ميديا',
              subtitle: 'حسابات عزّامة في فوتر الموقع وقائمة التطبيق',
              onTap: () => _go(context, const AdminSocialLinksScreen()),
            ),
            const _GroupTitle('الحسابات'),
            _AdminCard(
              icon: Icons.handshake_outlined,
              title: 'الشركاء',
              subtitle: 'تحويل حساب لشريك، وباقته وعدد دعواته وظهوره بالموقع',
              onTap: () => _go(context, const AdminPartnersScreen()),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  final String text;
  const _GroupTitle(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 22, 4, 8),
        child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textSoft, letterSpacing: .3)),
      );
}

/// عدّاد الدعوات: الكل، المدفوعة، بانتظار الدفع، اليوم وآخر 7 أيام، وحسب
/// الباقة. من admin_invitation_stats (phase23، للأدمن بس).
class AdminStatsCard extends StatefulWidget {
  const AdminStatsCard({super.key});

  @override
  State<AdminStatsCard> createState() => _AdminStatsCardState();
}

class _AdminStatsCardState extends State<AdminStatsCard> {
  Map<String, dynamic>? _stats;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await supabase.rpc('admin_invitation_stats');
      if (!mounted) return;
      setState(() => _stats = Map<String, dynamic>.from(r as Map));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString().contains('admin_invitation_stats')
          ? 'العدّاد يحتاج ملف phase23_launch_offer_stats.sql في Supabase.'
          : 'تعذّر جلب العدّاد. اسحب للتحديث أو حاول بعدين.');
    }
  }

  int _n(String k) => (_stats?[k] as num?)?.toInt() ?? 0;

  @override
  Widget build(BuildContext context) {
    final byPlan = Map<String, dynamic>.from((_stats?['by_plan'] as Map?) ?? const {});
    int plan(String t) => (byPlan[t] as num?)?.toInt() ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(child: Text('عدّاد الدعوات', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                IconButton(tooltip: 'تحديث', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
              ],
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(fontSize: 12.5, color: AppColors.danger))
            else if (_stats == null)
              const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator()))
            else ...[
              Row(
                children: [
                  _Big(label: 'كل الدعوات', value: _n('total')),
                  _Big(label: 'مدفوعة', value: _n('paid')),
                  _Big(label: 'بانتظار الدفع', value: _n('awaiting')),
                ],
              ),
              const Divider(height: 24),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _Chip('اليوم', _n('today')),
                  _Chip('آخر 7 أيام', _n('last7')),
                  _Chip('البسيطة', plan('standard')),
                  _Chip('الزفاف', plan('plus')),
                  _Chip('البوابة', plan('professional')),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Big extends StatelessWidget {
  final String label;
  final int value;
  const _Big({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          children: [
            Text('$value', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.mulberryDeep)),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSoft)),
          ],
        ),
      );
}

class _Chip extends StatelessWidget {
  final String label;
  final int value;
  const _Chip(this.label, this.value);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: AppColors.mulberryTint, borderRadius: BorderRadius.circular(999)),
        child: Text('$label: $value', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.mulberryDeep)),
      );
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
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(backgroundColor: AppColors.blueDeep, child: Icon(icon, color: Colors.white)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_left),
        onTap: onTap,
      ),
    );
  }
}
