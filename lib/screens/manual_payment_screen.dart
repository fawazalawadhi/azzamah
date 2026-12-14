import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/template_model.dart' show planTierLabel;
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';

/// الأسعار الأساسية للباقات المدفوعة (بالريال اليمني) - تُستخدم لحساب
/// السعر بعد الخصم بقسم كود الخصم. مطابقة تماماً للأسعار المعروضة ببطاقات
/// الباقات أسفل هذا الملف (_PlanDetailCard) - أي تغيير سعر لازم ينعكس بالمكانين.
/// (المجانية مستثناة عمداً - ما فيه "ترقية" لباقة مجانية). التسميات نفسها
/// انتقلت لـplanTierLabel الموحّدة بtemplate_model.dart بدل نسخة محلية ثالثة.
const Map<String, int> _tierBasePrices = {'standard': 3000, 'plus': 7500, 'professional': 15000};

/// شاشة الدفع اليدوي اليمني - نظام الدفع الوحيد والدائم بالإطلاق (بعد قرار
/// الفريق: النشر يبدأ باليمن فقط، لا بوابة دفع آلية بعد). تعرض حسابات
/// التحويل، آلية إثبات الدفع عبر واتساب، مهلة التفعيل، وسياسة الاسترجاع -
/// كلها بالأرقام النهائية التي حسمها الفريق (راجع الخطوات_المتبقية_وأسئلة_القرار.md).
class ManualPaymentScreen extends StatefulWidget {
  const ManualPaymentScreen({super.key, this.referenceCode});

  /// الرقم المرجعي للدعوة اللي المستخدم جاي يرقّيها (لو الشاشة اتفتحت من
  /// سياق دعوة محددة - شاشة التصميم مثلاً). null لو فُتحت الشاشة بشكل عام
  /// من الشريط الجانبي بدون تحديد دعوة معيّنة؛ بهذي الحالة النص لسه يطلب
  /// من المستخدم يذكر رقمه المرجعي بنفسه (يلقاه بشاشة التصميم بعد النشر).
  final String? referenceCode;

  @override
  State<ManualPaymentScreen> createState() => _ManualPaymentScreenState();
}

class _ManualPaymentScreenState extends State<ManualPaymentScreen> {
  static const _whatsappNumber = '967783092182'; // بدون + أو أصفار دولية زائدة

  final _codeController = TextEditingController();
  String _selectedTier = 'standard';
  bool _checkingCode = false;
  String? _codeError;
  // نتيجة آخر تحقق ناجح - null يعني ما فيه كود مطبّق حالياً بالرسالة
  ({String code, String discountType, num discountValue, int finalPrice})? _appliedDiscount;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _checkDiscountCode() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) return;

    setState(() { _checkingCode = true; _codeError = null; _appliedDiscount = null; });

    try {
      final rows = await supabase.rpc('validate_discount_code', params: {
        'p_code': code,
        'p_tier': _selectedTier,
      }) as List;
      final row = rows.first as Map<String, dynamic>;
      if (!mounted) return;

      if (row['valid'] != true) {
        final reasons = {
          'not_found': 'هذا الكود غير موجود',
          'inactive': 'هذا الكود متوقف حالياً',
          'expired': 'انتهت صلاحية هذا الكود',
          'max_uses_reached': 'استُنفد عدد استخدامات هذا الكود',
          'tier_not_applicable': 'هذا الكود لا يطبّق على باقة "${planTierLabel(_selectedTier)}"',
        };
        setState(() {
          _checkingCode = false;
          _codeError = reasons[row['reason']] ?? 'كود غير صالح';
        });
        return;
      }

      final basePrice = _tierBasePrices[_selectedTier]!;
      final discountType = row['discount_type'] as String;
      final discountValue = row['discount_value'] as num;
      final finalPrice = discountType == 'percent'
          ? (basePrice * (1 - discountValue / 100)).round()
          : (basePrice - discountValue).clamp(0, basePrice).round();

      setState(() {
        _checkingCode = false;
        _appliedDiscount = (code: code, discountType: discountType, discountValue: discountValue, finalPrice: finalPrice);
      });
    } on PostgrestException catch (e) {
      if (!mounted) return;
      setState(() { _checkingCode = false; _codeError = 'تعذّر التحقق: ${e.message}'; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _checkingCode = false; _codeError = 'تعذّر التحقق، تأكد من الاتصال'; });
    }
  }

  Future<void> _openWhatsApp(BuildContext context) async {
    final refPart = widget.referenceCode != null ? '\nرقمي المرجعي: ${widget.referenceCode}' : '';
    final discountPart = _appliedDiscount != null
        ? '\nكود الخصم: ${_appliedDiscount!.code} (باقة ${planTierLabel(_selectedTier)} - السعر بعد الخصم: ${_appliedDiscount!.finalPrice} ﷼)'
        : '';
    final uri = Uri.parse(
      'https://wa.me/$_whatsappNumber?text=${Uri.encodeComponent('السلام عليكم، أبي أرقّي باقتي بعزّامة وسأرسل إثبات التحويل.$refPart$discountPart')}',
    );
    final messenger = ScaffoldMessenger.of(context);
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) messenger.showSnackBar(const SnackBar(content: Text('تعذّر فتح واتساب')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر فتح واتساب')));
    }
  }

  void _copy(BuildContext context, String value, String label) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم نسخ $label')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ترقية الباقة - الدفع اليدوي')),
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.softGradient),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (widget.referenceCode != null) ...[
              _SectionCard(
                icon: Icons.tag_outlined,
                title: 'الرقم المرجعي لدعوتك',
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.beige.withOpacity(0.5),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'أرفق هذا الرقم مع إيصال التحويل عشان نفعّل الباقة على دعوتك بالضبط',
                              style: TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                            Text(
                              widget.referenceCode!,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, letterSpacing: 1.5),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.copy_outlined, size: 20),
                        tooltip: 'نسخ',
                        onPressed: () => _copy(context, widget.referenceCode!, 'الرقم المرجعي'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
            ],
            _SectionCard(
              icon: Icons.workspace_premium_outlined,
              title: 'الباقات المتاحة الآن',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  _PlanDetailCard(
                    name: 'المجانية',
                    price: 'مجانية',
                    highlighted: false,
                    features: [
                      _PlanFeature('5 ردود تأكيد حضور (RSVP)', true),
                      _PlanFeature('تذاكر QR', false),
                      _PlanFeature('بوابة الحارس', false),
                      _PlanFeature('عنصرين ببرنامج الحفل', true),
                      _PlanFeature('3 أسطر بقواعد الحفل', true),
                      _PlanFeature('معرض الصور', false),
                      _PlanFeature('عرض الشرائح', false),
                      _PlanFeature('علامة "صنع بواسطة عزّامة" إجبارية', true),
                      _PlanFeature('PDF / هدايا / موسيقى / تساقط / عداد حي', false),
                      _PlanFeature('القوالب المجانية فقط', true),
                    ],
                  ),
                  SizedBox(height: 14),
                  _PlanDetailCard(
                    name: 'الأساسية',
                    price: '3,000 ﷼',
                    highlighted: false,
                    features: [
                      _PlanFeature('25 رد تأكيد حضور (RSVP)', true),
                      _PlanFeature('تذاكر QR', false),
                      _PlanFeature('بوابة الحارس', false),
                      _PlanFeature('4 عناصر ببرنامج الحفل', true),
                      _PlanFeature('5 أسطر بقواعد الحفل', true),
                      _PlanFeature('معرض صور (حتى 4 صور)', true),
                      _PlanFeature('عرض الشرائح', false),
                      _PlanFeature('علامة "صنع بواسطة عزّامة" إجبارية', true),
                      _PlanFeature('PDF / هدايا / موسيقى / تساقط / عداد حي', true),
                      _PlanFeature('القوالب المجانية + القياسية', true),
                    ],
                  ),
                  SizedBox(height: 14),
                  _PlanDetailCard(
                    name: 'بلس',
                    price: '7,500 ﷼',
                    highlighted: true,
                    features: [
                      _PlanFeature('75 رد تأكيد حضور (RSVP)', true),
                      _PlanFeature('5 تذاكر QR', true),
                      _PlanFeature('بوابة الحارس (بحد 5 دخول)', true),
                      _PlanFeature('برنامج حفل غير محدود', true),
                      _PlanFeature('قواعد حفل غير محدودة', true),
                      _PlanFeature('معرض صور غير محدود', true),
                      _PlanFeature('عرض الشرائح', true),
                      _PlanFeature('علامة "صنع بواسطة عزّامة" إجبارية', true),
                      _PlanFeature('PDF / هدايا / موسيقى / تساقط / عداد حي', true),
                      _PlanFeature('كل القوالب (بما فيها الاحترافية)', true),
                    ],
                  ),
                  SizedBox(height: 14),
                  _PlanDetailCard(
                    name: 'برو',
                    price: '15,000 ﷼',
                    highlighted: false,
                    features: [
                      _PlanFeature('250 رد تأكيد حضور (RSVP)', true),
                      _PlanFeature('250 تذكرة QR (ثم تواصل معنا)', true),
                      _PlanFeature('بوابة الحارس كاملة (بدون حد)', true),
                      _PlanFeature('برنامج حفل غير محدود', true),
                      _PlanFeature('قواعد حفل غير محدودة', true),
                      _PlanFeature('معرض صور غير محدود', true),
                      _PlanFeature('عرض الشرائح', true),
                      _PlanFeature('علامة "صنع بواسطة عزّامة" إجبارية', true),
                      _PlanFeature('PDF / هدايا / موسيقى / تساقط / عداد حي', true),
                      _PlanFeature('كل القوالب', true),
                    ],
                  ),
                  SizedBox(height: 10),
                  _OfferBanner(),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _SectionCard(
              icon: Icons.local_offer_outlined,
              title: 'عندك كود خصم؟',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _selectedTier,
                    decoration: const InputDecoration(labelText: 'الباقة اللي بترقّي لها'),
                    items: _tierBasePrices.keys
                        .map((t) => DropdownMenuItem(value: t, child: Text('${planTierLabel(t)} (${_tierBasePrices[t]} ﷼)')))
                        .toList(),
                    onChanged: (v) => setState(() {
                      _selectedTier = v ?? 'standard';
                      _appliedDiscount = null;
                      _codeError = null;
                    }),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _codeController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(labelText: 'كود الخصم'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: _checkingCode ? null : _checkDiscountCode,
                        child: _checkingCode
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Text('تحقق'),
                      ),
                    ],
                  ),
                  if (_codeError != null) ...[
                    const SizedBox(height: 8),
                    Text(_codeError!, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
                  ],
                  if (_appliedDiscount != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.green.withOpacity(0.4)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle, color: Colors.green, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'تم تطبيق الكود "${_appliedDiscount!.code}" - السعر بعد الخصم: ${_appliedDiscount!.finalPrice} ﷼ '
                              '(بدلاً من ${_tierBasePrices[_selectedTier]} ﷼)',
                              style: const TextStyle(fontSize: 12.5, color: Colors.green),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            _SectionCard(
              icon: Icons.account_balance_wallet_outlined,
              title: 'حوّل على أحد الحسابات التالية',
              child: Column(
                children: [
                  _AccountTile(
                    label: 'كريمي (سعودي)',
                    value: '3094132672',
                    onCopy: () => _copy(context, '3094132672', 'رقم كريمي السعودي'),
                  ),
                  const SizedBox(height: 8),
                  _AccountTile(
                    label: 'كريمي (يمني)',
                    value: '3094132737',
                    onCopy: () => _copy(context, '3094132737', 'رقم كريمي اليمني'),
                  ),
                  const SizedBox(height: 8),
                  _AccountTile(
                    label: 'محفظة جيب',
                    value: '966552901337',
                    onCopy: () => _copy(context, '966552901337', 'رقم محفظة جيب'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _SectionCard(
              icon: Icons.check_circle_outline,
              title: 'بعد التحويل',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    '١. أرسل صورة إيصال التحويل على واتساب عزّامة مع الرقم المرجعي لدعوتك (تجده أعلى شاشة التصميم بعد النشر).',
                    style: TextStyle(height: 1.6),
                  ),
                  Text('٢. مراجعة وتفعيل الباقة خلال 12 ساعة كحد أقصى.', style: TextStyle(height: 1.6)),
                  Text('٣. تصلك رسالة تأكيد عبر واتساب أو البريد الإلكتروني عند التفعيل.', style: TextStyle(height: 1.6)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _SectionCard(
              icon: Icons.replay_circle_filled_outlined,
              title: 'سياسة الاسترجاع',
              child: const Text(
                'يمكن استرجاع 70% من قيمة الاشتراك في حال تم نشر الدعوة فعلياً. '
                'قبل النشر يخضع الاسترجاع لتقدير فريق الدعم حسب كل حالة.',
                style: TextStyle(height: 1.6),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _openWhatsApp(context),
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('أرسل إثبات الدفع عبر واتساب'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.blueDeep,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget child;
  const _SectionCard({required this.icon, required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.blueDeep, size: 20),
                const SizedBox(width: 8),
                Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// بند واحد بميزات باقة: نص الميزة + هل هي متاحة (✔) أو غير متاحة (✘)
/// بهذي الباقة تحديداً. مطابق سطراً بسطر للجدول المرجعي بخطة تنفيذ نظام
/// الباقات.
class _PlanFeature {
  final String label;
  final bool included;
  const _PlanFeature(this.label, this.included);
}

/// بطاقة باقة كاملة (اسم + سعر + كل ميزاتها) - تعرض الجدول المرجعي
/// كاملاً بشكل يناسب شاشة الدفع (بدل جدول أفقي ضيق يصعب قراءته بالجوال).
/// [highlighted] لتمييز الباقة الموصى بها بصرياً فقط، بدون أي منطق اختيار
/// فعلي (شاشة الدفع لا ترتبط بباقة محددة مسبقاً).
class _PlanDetailCard extends StatelessWidget {
  final String name;
  final String price;
  final bool highlighted;
  final List<_PlanFeature> features;
  const _PlanDetailCard({required this.name, required this.price, required this.highlighted, required this.features});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: highlighted ? AppColors.pinkDeep.withOpacity(0.06) : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: highlighted ? AppColors.pinkDeep.withOpacity(0.5) : Colors.black12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              const SizedBox(width: 8),
              if (highlighted)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: AppColors.pinkDeep, borderRadius: BorderRadius.circular(20)),
                  child: const Text('الأكثر طلباً', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
              const Spacer(),
              Text(price, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.blueDeep)),
            ],
          ),
          const SizedBox(height: 10),
          for (final f in features)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    f.included ? Icons.check_circle : Icons.cancel_outlined,
                    size: 15,
                    color: f.included ? Colors.green : Colors.grey.shade400,
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(f.label, style: const TextStyle(fontSize: 12.5))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _OfferBanner extends StatelessWidget {
  const _OfferBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Text(
        '🎉 عرض الإطلاق: خصم 25% على الباقة القياسية لأول 50 عميل - لفترة محدودة',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12.5),
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onCopy;
  const _AccountTile({required this.label, required this.value, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.beige.withOpacity(0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy_outlined, size: 20),
            tooltip: 'نسخ',
            onPressed: onCopy,
          ),
        ],
      ),
    );
  }
}
