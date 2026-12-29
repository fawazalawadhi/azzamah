import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/plan_catalog.dart';
import '../services/plan_prices.dart';
import '../models/template_model.dart' show kPaidPlanTiers, planTierLabel;
import '../services/supabase_config.dart';
import '../theme/app_theme.dart';
import '../models/order_plan.dart';
import '../services/order_service.dart';
import '../widgets/order_plan_sheet.dart';

/// شاشة الدفع اليدوي اليمني - نظام الدفع الوحيد والدائم بالإطلاق (بعد قرار
/// الفريق: النشر يبدأ باليمن فقط، لا بوابة دفع آلية بعد). تعرض حسابات
/// التحويل، آلية إثبات الدفع عبر واتساب، مهلة التفعيل، وسياسة الاسترجاع -
/// كلها بالأرقام النهائية التي حسمها الفريق (راجع الخطوات_المتبقية_وأسئلة_القرار.md).
class ManualPaymentScreen extends StatefulWidget {
  const ManualPaymentScreen({
    super.key,
    this.referenceCode,
    this.initialTier,
    this.initialGate = false,
    this.invitationId,
    this.upgradeFrom,
  });

  /// العميل أضاف بوابة الحارس (على البسيطة؛ الزفاف مع البوابة = professional).
  final bool initialGate;

  /// الدعوة اللي يدفع لها (لو معروفة): تغيير الباقة هنا ينحفظ عليها.
  final String? invitationId;

  /// ترقية دعوة مدفوعة: باقتها الحالية. الشاشة تعرض الفرق بس.
  final OrderChoice? upgradeFrom;

  /// الباقة اللي العميل طلبها للدعوة (لو معروفة) - المنتقي يفتح عليها.
  /// null = باقة الزفاف (الرئيسية).
  final String? initialTier;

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
  late OrderChoice _order = kPaidPlanTiers.contains(widget.initialTier)
      ? OrderChoice.fromTier(widget.initialTier, requestedGate: widget.initialGate)
      : OrderChoice.wedding;

  String get _selectedTier => _order.tier;

  bool get _upgrading => widget.upgradeFrom != null;

  /// المبلغ المطلوب: سعر الطلب، أو الفرق لو ترقية.
  ({int yer, int sar}) get _due =>
      _upgrading ? upgradeDifference(widget.upgradeFrom!, _order) : (yer: _order.priceYer, sar: _order.priceSar);

  String get _dueText => formatDualPrice(_due.yer, _due.sar);

  Future<void> _changeOrder(OrderChoice next) async {
    if (next == _order) return;
    setState(() {
      _order = next;
      _appliedDiscount = null;
      _codeError = null;
    });
    final id = widget.invitationId;
    if (id == null) return;
    try {
      if (_upgrading) {
        await requestUpgrade(id, next);
      } else {
        await saveRequestedOrder(id, next);
      }
    } catch (_) {
      // ما يوقف الدفع: الباقة مكتوبة برسالة الواتساب كمان.
    }
  }
  bool _checkingCode = false;

  @override
  void initState() {
    super.initState();
    // الأسعار (وعرض الإطلاق) من الجدول، والشاشة تتحدّث لما توصل.
    planPricesRevision.addListener(_onPrices);
    loadPlanPrices();
  }

  void _onPrices() {
    if (mounted) setState(() {});
  }
  String? _codeError;
  // نتيجة آخر تحقق ناجح - null يعني ما فيه كود مطبّق حالياً بالرسالة
  ({String code, String discountType, num discountValue, int finalPrice})? _appliedDiscount;

  @override
  void dispose() {
    planPricesRevision.removeListener(_onPrices);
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

      final basePrice = _due.yer;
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

  /// السعر بعد الخصم. خصم النسبة ينطبق على العملتين، والخصم بمبلغ ثابت
  /// مسجّل باليمني القديم فنعرضه باليمني بس.
  String _discountedPriceText() {
    final d = _appliedDiscount!;
    if (d.discountType == 'percent') {
      final sar = (_due.sar * (1 - d.discountValue / 100)).round();
      return formatDualPrice(d.finalPrice, sar);
    }
    return formatYer(d.finalPrice);
  }

  Future<void> _openWhatsApp(BuildContext context) async {
    final refPart = widget.referenceCode != null ? '\nرقمي المرجعي: ${widget.referenceCode}' : '';
    final offer = _order.basePlan.hasOffer ? ' - $kOfferLabel' : '';
    final planPart = _upgrading
        ? '\nأبي أرقّي دعوتي من ${widget.upgradeFrom!.label} إلى ${_order.label}، والفرق $_dueText'
        : '\nالباقة: ${_order.label} ($_dueText$offer)';
    final discountPart = _appliedDiscount != null
        ? '\nكود الخصم: ${_appliedDiscount!.code} - السعر بعد الخصم: ${_discountedPriceText()}'
        : '';
    final uri = Uri.parse(
      'https://wa.me/$_whatsappNumber?text=${Uri.encodeComponent('السلام عليكم، حوّلت ${_upgrading ? 'فرق الترقية' : 'مبلغ دعوتي'} بعزّامة وبرسل لكم إثبات التحويل.$refPart$planPart$discountPart')}',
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
      appBar: AppBar(title: Text(_upgrading ? 'ترقية الباقة' : 'الدفع وفتح الدعوة')),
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
                              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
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
            _PlansHeader(upgrading: _upgrading),
            const SizedBox(height: 12),
            OrderPlanChooser(value: _order, minimum: widget.upgradeFrom, onChanged: _changeOrder),
            const SizedBox(height: 12),
            _DueCard(label: _order.label, amount: _dueText, upgradeFrom: widget.upgradeFrom?.label),
            const SizedBox(height: 14),
            const _BigEventNote(),
            const SizedBox(height: 18),
            _SectionCard(
              icon: Icons.local_offer_outlined,
              title: 'عندك كود خصم؟',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'على ${_upgrading ? 'فرق الترقية' : 'باقة ${_order.label}'} ($_dueText)',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textSoft),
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
                    Text(_codeError!, style: const TextStyle(color: AppColors.danger, fontSize: 13)),
                  ],
                  if (_appliedDiscount != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.success.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.success.withOpacity(0.4)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle, color: AppColors.success, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'تم تطبيق الكود "${_appliedDiscount!.code}" - السعر بعد الخصم: ${_discountedPriceText()} '
                              '(بدلاً من $_dueText)',
                              style: const TextStyle(fontSize: 12.5, color: AppColors.success),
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
                children: [
                  Text(
                    widget.referenceCode != null
                        ? '١. أرسل صورة إيصال التحويل على واتساب عزّامة مع الرقم المرجعي لدعوتك (فوق بهذي الصفحة).'
                        : '١. أرسل صورة إيصال التحويل على واتساب عزّامة مع الرقم المرجعي لدعوتك (تلقاه بزر «الدفع» على دعوتك في «دعواتي»).',
                    style: const TextStyle(height: 1.6),
                  ),
                  const Text('٢. مراجعة وتفعيل الباقة خلال 12 ساعة كحد أقصى.', style: TextStyle(height: 1.6)),
                  const Text('٣. تصلك رسالة تأكيد عبر واتساب أو البريد الإلكتروني عند التفعيل.', style: TextStyle(height: 1.6)),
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

/// عنوان قسم الباقات: سطر صغير ذهبي فوق عنوان كبير بخط الرقعة.
class _PlansHeader extends StatelessWidget {
  final bool upgrading;
  const _PlansHeader({this.upgrading = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, right: 4, left: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 18, height: 1.4, color: AppColors.goldOnLight),
              const SizedBox(width: 8),
              const Text('الباقات', style: TextStyle(color: AppColors.goldOnLight, fontWeight: FontWeight.w700, fontSize: 12.5, letterSpacing: 0.5)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            upgrading ? 'رقّ باقة دعوتك' : 'اختر باقة دعوتك',
            style: TextStyle(fontFamily: 'Aref Ruqaa Swashes', fontSize: 30, fontWeight: FontWeight.w700, color: AppColors.mulberryDeep, height: 1.2),
          ),
          const SizedBox(height: 4),
          Text(
            upgrading
                ? 'تدفع الفرق بس، وتصميمك يبقى مثل ما هو.'
                : 'دفعة وحدة للدعوة، والعلامة «صنع بواسطة عزّامة» في كل الباقات.',
            style: TextStyle(fontSize: 13, color: AppColors.textSoft),
          ),
        ],
      ),
    );
  }
}

/// المبلغ المطلوب الحين (الطلب كامل، أو فرق الترقية).
class _DueCard extends StatelessWidget {
  final String label;
  final String amount;
  final String? upgradeFrom;
  const _DueCard({required this.label, required this.amount, this.upgradeFrom});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF5A1745), AppColors.mulberryDeep]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(upgradeFrom == null ? 'المطلوب لدعوتك' : 'من $upgradeFrom إلى',
                    style: TextStyle(fontSize: 12, color: Colors.white.withOpacity(0.75))),
                const SizedBox(height: 2),
                Text(label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white)),
              ],
            ),
          ),
          Flexible(
            child: Text(
              upgradeFrom == null ? amount : 'الفرق\n$amount',
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.goldAccent, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}

/// سطر "أكثر من 300 ضيف" تحت البطاقات.
class _BigEventNote extends StatelessWidget {
  const _BigEventNote();

  Future<void> _contact(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri.parse(
      'https://wa.me/${_ManualPaymentScreenState._whatsappNumber}?text=${Uri.encodeComponent('السلام عليكم، حفلي أكثر من 300 ضيف وأبي ترتيب مع عزّامة.')}',
    );
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) messenger.showSnackBar(const SnackBar(content: Text('تعذّر فتح واتساب')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('تعذّر فتح واتساب')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _contact(context),
      child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.goldLogo.withOpacity(0.45)),
      ),
      child: const Row(
        children: [
          Icon(Icons.diamond_outlined, color: AppColors.goldOnLight, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'حفلك أكثر من 300 ضيف؟ تواصل معنا على واتساب ونرتّب لك.',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.mulberryDeep),
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.goldOnLight, size: 20),
        ],
      ),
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
                Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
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
