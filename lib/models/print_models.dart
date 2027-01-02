/// نماذج «مطبوعات المناسبات» (security-fix/phase34_print_section.sql).
/// دارت صافي بدون فلاتر.
library;

int? _int(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
String _str(Object? v) => v is String ? v : '';
List<Map<String, dynamic>> _maps(Object? v) =>
    v is List ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : <Map<String, dynamic>>[];
List<String> _strings(Object? v) => v is List ? v.whereType<String>().toList() : <String>[];

/// رقم من حقل كتابة: يقبل الأرقام العربية والفواصل. null لو الحقل فاضي أو
/// ما فيه رقم.
int? parsePrintNumber(String text) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  final b = StringBuffer();
  for (final c in text.split('')) {
    final i = arabic.indexOf(c);
    if (i >= 0) {
      b.write(i);
    } else if (RegExp(r'[0-9]').hasMatch(c)) {
      b.write(c);
    }
  }
  final s = b.toString();
  return s.isEmpty || s.length > 9 ? null : int.parse(s);
}

/// 18000 ← "18,000"
String formatPrintNumber(num n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// باقات الدعوة الإلكترونية اللي تنضم لعرض مطبوعات، بنفس أسمائها في عزّامة.
const Map<String, String> kDigitalPlans = {
  'standard': 'البسيطة',
  'standard_gate': 'البسيطة + البوابة',
  'plus': 'الزفاف',
  'plus_gate': 'الزفاف + البوابة',
};

String digitalPlanLabel(String code) => kDigitalPlans[code] ?? code;

String? _plan(Object? v) => v is String && kDigitalPlans.containsKey(v) ? v : null;

/// قسم (دعوات، توزيعات...) أو مناسبة (زفاف، تخرج...).
class PrintGroup {
  final String? id;
  final String kind; // section | occasion
  final String name;
  final int sortOrder;
  final bool visible;

  const PrintGroup({this.id, required this.kind, required this.name, this.sortOrder = 0, this.visible = true});

  bool get isSection => kind == 'section';

  factory PrintGroup.fromJson(Map<String, dynamic> j) => PrintGroup(
        id: j['id'] as String?,
        kind: _str(j['kind']) == 'occasion' ? 'occasion' : 'section',
        name: _str(j['name']),
        sortOrder: _int(j['sort_order']) ?? 0,
        visible: j['visible'] != false,
      );

  Map<String, dynamic> toRow() => {'kind': kind, 'name': name.trim(), 'sort_order': sortOrder, 'visible': visible};
}

/// سعر أرخص للحبة من عدد معيّن.
class PrintTier {
  final int min;
  final int price;
  const PrintTier({required this.min, required this.price});
  Map<String, dynamic> toJson() => {'min': min, 'price': price};
}

/// إضافة بفلوس: لكل حبة (العميل يختار عددها) أو على الطلبية كلها.
class PrintAddon {
  final String id;
  final String name;
  final int price;
  final bool perUnit;
  final String? digital; // دعوة إلكترونية بسعر (مرة للطلبية)
  const PrintAddon({required this.id, required this.name, required this.price, required this.perUnit, this.digital});
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'price': price,
        'per': perUnit && digital == null ? 'unit' : 'order',
        if (digital != null) 'digital': digital,
      };
}

/// هدية من هدايا العرض المجاني، بعدد ثابت.
class PrintGift {
  final String id;
  final String name;
  final int count;
  final String? image;
  final String? digital; // الهدية دعوة إلكترونية
  const PrintGift({required this.id, required this.name, required this.count, this.image, this.digital});
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'count': digital != null ? 1 : count,
        if (image != null) 'image': image,
        if (digital != null) 'digital': digital,
      };
}

class PrintOffer {
  final bool active;
  final int from;
  final List<PrintGift> gifts;
  const PrintOffer({this.active = false, this.from = 100, this.gifts = const []});

  factory PrintOffer.fromJson(Map<String, dynamic> j) => PrintOffer(
        active: j['active'] == true,
        from: _int(j['from']) ?? 100,
        gifts: _maps(j['gifts'])
            .map((g) => PrintGift(
                  id: _str(g['id']),
                  name: _str(g['name']),
                  count: _int(g['count']) ?? 0,
                  image: g['image'] as String?,
                  digital: _plan(g['digital']),
                ))
            .toList(),
      );

  Map<String, dynamic> toJson() => {'active': active, 'from': from, 'gifts': gifts.map((g) => g.toJson()).toList()};
}

class PrintProduct {
  final String? id;
  final String? categoryId;
  final String name;
  final String description;
  final List<String> images;
  final int? priceYer; // null = السعر حسب الطلب
  final List<PrintTier> tiers;
  final int minQty;
  final int? designFeeYer;
  final List<PrintAddon> addons;
  final PrintOffer offer;
  final List<String> occasions;
  final bool isPackage;
  final String packageContents;
  final bool visible;
  final int sortOrder;
  final String? digital; // دعوة إلكترونية ضمن السعر

  const PrintProduct({
    this.id,
    this.categoryId,
    this.name = '',
    this.description = '',
    this.images = const [],
    this.priceYer,
    this.tiers = const [],
    this.minQty = 1,
    this.designFeeYer,
    this.addons = const [],
    this.offer = const PrintOffer(),
    this.occasions = const [],
    this.isPackage = false,
    this.packageContents = '',
    this.visible = true,
    this.sortOrder = 0,
    this.digital,
  });

  String get unitLabel => isPackage ? 'باكج' : 'حبة';

  factory PrintProduct.fromJson(Map<String, dynamic> j) => PrintProduct(
        id: j['id'] as String?,
        categoryId: j['category_id'] as String?,
        name: _str(j['name']),
        description: _str(j['description']),
        images: _strings(j['images']),
        priceYer: _int(j['price_yer']),
        tiers: _maps(j['tiers'])
            .map((t) => PrintTier(min: _int(t['min']) ?? 0, price: _int(t['price']) ?? 0))
            .toList(),
        minQty: _int(j['min_qty']) ?? 1,
        designFeeYer: _int(j['design_fee_yer']),
        addons: _maps(j['addons'])
            .map((a) => PrintAddon(
                  id: _str(a['id']),
                  name: _str(a['name']),
                  price: _int(a['price']) ?? 0,
                  perUnit: a['per'] == 'unit',
                  digital: _plan(a['digital']),
                ))
            .toList(),
        offer: PrintOffer.fromJson(j['offer'] is Map ? Map<String, dynamic>.from(j['offer'] as Map) : const {}),
        occasions: _strings(j['occasions']),
        isPackage: j['is_package'] == true,
        packageContents: _str(j['package_contents']),
        visible: j['visible'] != false,
        sortOrder: _int(j['sort_order']) ?? 0,
        digital: _plan(j['digital']),
      );

  Map<String, dynamic> toRow() => {
        'category_id': categoryId,
        'name': name.trim(),
        'description': description.trim(),
        'images': images,
        'price_yer': priceYer,
        'tiers': (tiers.toList()..sort((a, b) => a.min.compareTo(b.min))).map((t) => t.toJson()).toList(),
        'min_qty': minQty,
        'design_fee_yer': designFeeYer,
        'addons': addons.map((a) => a.toJson()).toList(),
        'offer': offer.toJson(),
        'occasions': occasions,
        'is_package': isPackage,
        'package_contents': packageContents.trim(),
        'visible': visible,
        'sort_order': sortOrder,
        'digital': digital,
      };

  /// وصف قصير للقائمة.
  String get priceSummary {
    final price = priceYer == null ? 'السعر حسب الطلب' : '${formatPrintNumber(priceYer!)} لل$unitLabel';
    return [
      price,
      if (digital != null) 'مع إلكترونية',
      if (offer.active) 'فيه عرض',
      if (!visible) 'مخفي',
    ].join(' · ');
  }
}

/// حالات الطلب بالترتيب، وأسماؤها للأدمن.
const Map<String, String> kPrintOrderStatuses = {
  'new': 'جديد',
  'deposit': 'وصل العربون',
  'proof': 'التصميم عند العميل',
  'changes': 'يشتي تعديل',
  'approved': 'وافق على التصميم',
  'printing': 'تحت الطباعة',
  'ready': 'جاهز',
  'delivered': 'تم التسليم',
  'cancelled': 'ملغي',
};

String printStatusLabel(String s) => kPrintOrderStatuses[s] ?? s;

class PrintOrder {
  final int id;
  final String token;
  final String productName;
  final String? productImage;
  final String unitLabel;
  final int quantity;
  final List<Map<String, dynamic>> addons;
  final String? giftName;
  final int? giftCount;
  final String? giftDigital;
  final String? digital;
  final String designChoice;
  final int? totalYer;
  final int? deliveryFeeYer;
  final int? agreedTotalYer;
  final int? depositYer;
  final String customerName;
  final String phone;
  final String occasion;
  final DateTime? neededOn;
  final String cardText;
  final String? attachmentPath;
  final String status;
  final String? proofUrl;
  final String? customerNote;
  final String adminNote;
  final DateTime? createdAt;

  const PrintOrder({
    required this.id,
    required this.token,
    required this.productName,
    this.productImage,
    this.unitLabel = 'حبة',
    required this.quantity,
    this.addons = const [],
    this.giftName,
    this.giftCount,
    this.giftDigital,
    this.digital,
    this.designChoice = 'same',
    this.totalYer,
    this.deliveryFeeYer,
    this.agreedTotalYer,
    this.depositYer,
    this.customerName = '',
    this.phone = '',
    this.occasion = '',
    this.neededOn,
    this.cardText = '',
    this.attachmentPath,
    this.status = 'new',
    this.proofUrl,
    this.customerNote,
    this.adminNote = '',
    this.createdAt,
  });

  factory PrintOrder.fromJson(Map<String, dynamic> j) {
    final gift = j['gift'] is Map ? Map<String, dynamic>.from(j['gift'] as Map) : null;
    return PrintOrder(
      id: _int(j['id']) ?? 0,
      token: _str(j['token']),
      productName: _str(j['product_name']),
      productImage: j['product_image'] as String?,
      unitLabel: _str(j['unit_label']).isEmpty ? 'حبة' : _str(j['unit_label']),
      quantity: _int(j['quantity']) ?? 0,
      addons: _maps(j['addons']),
      giftName: gift == null ? null : _str(gift['name']),
      giftCount: gift == null ? null : _int(gift['count']),
      giftDigital: gift == null ? null : _plan(gift['digital']),
      digital: _plan(j['digital']),
      designChoice: _str(j['design_choice']),
      totalYer: _int(j['total_yer']),
      deliveryFeeYer: _int(j['delivery_fee_yer']),
      agreedTotalYer: _int(j['agreed_total_yer']),
      depositYer: _int(j['deposit_yer']),
      customerName: _str(j['customer_name']),
      phone: _str(j['phone']),
      occasion: _str(j['occasion']),
      neededOn: DateTime.tryParse(_str(j['needed_on'])),
      cardText: _str(j['card_text']),
      attachmentPath: j['attachment_path'] as String?,
      status: _str(j['status']),
      proofUrl: j['proof_url'] as String?,
      customerNote: j['customer_note'] as String?,
      adminNote: _str(j['admin_note']),
      createdAt: DateTime.tryParse(_str(j['created_at'])),
    );
  }

  String get designLabel => switch (designChoice) {
        'own' => 'عنده تصميم جاهز',
        'custom' => 'يشتي تصميم خاص',
        _ => 'نفس التصميم بأسمائهم',
      };

  /// سطر الطلب: العدد والإضافات والهدية.
  String get itemsSummary => [
        '$productName · ${formatPrintNumber(quantity)} $unitLabel',
        for (final a in addons) '${_str(a['name'])}${a['per'] == 'unit' ? ' × ${_int(a['count']) ?? 0}' : ''}',
        if (giftName != null) giftDigital != null ? 'هدية: $giftName' : 'هدية: ${giftCount ?? ''} $giftName',
      ].join(' + ');

  /// باقات الدعوة الإلكترونية اللي لازم تتفعّل مع هذا الطلب.
  List<String> get digitalPlans => [
        if (digital != null) digital!,
        for (final a in addons)
          if (_plan(a['digital']) != null) _plan(a['digital'])!,
        if (giftDigital != null) giftDigital!,
      ];

  /// السعر المحسوب مع التوصيل (قبل أي اتفاق).
  int? get quotedTotal => totalYer == null ? null : totalYer! + (deliveryFeeYer ?? 0);

  /// رقم الواتساب بصيغة wa.me: الأرقام اليمنية المحلية ينضاف لها 967.
  String get whatsappNumber {
    var d = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('00')) d = d.substring(2);
    if (d.length == 9 && d.startsWith('7')) d = '967$d';
    return d;
  }
}
