/// تصدير القالب واستيراده كملف ZIP واحد (للأدمن فقط).
///
/// شكل الملف:
///   template.json   كل بيانات القالب وإعداداته (راجع [TemplatePackage])
///   media/...       الوسائط اللي يستخدمها القالب (غلاف، فيديو، خلفيات...)
///
/// داخل template.json كل رابط وسائط مكتوب كمسار نسبي داخل الملف
/// ("media/cover.jpg")، ووقت الاستيراد ينرفع الملف ويتبدّل المسار برابطه.
/// مسارات assets/... (صور مشحونة مع التطبيق) تبقى كما هي.
///
/// هذا الملف دارت صافي (بدون فلاتر وبدون شبكة) عشان ينختبر لحاله: التحميل
/// والرفع يصيرون بالمتصل (TemplateProvider) عبر دوال تنمرّر له.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../models/event_category.dart';
import '../models/gallery_layout.dart';
import '../models/gate_shapes.dart';
import '../models/invitation_draft.dart';
import '../models/letter_art.dart';
import '../models/overlay_element.dart';
import '../models/particle_shapes.dart';
import '../models/section_styles.dart';
import '../models/template_model.dart' show kPlanTierOrder;
import '../models/title_design_fonts.dart';
import '../theme/font_catalog.dart';

/// رقم إصدار صيغة الملف. أي تغيير يكسر الملفات القديمة يرفعه.
const int kTemplateSchemaVersion = 1;

/// اسم ملف البيانات داخل الـ ZIP، ومجلد الوسائط.
const String kTemplateJsonName = 'template.json';
const String kTemplateMediaDir = 'media';

/// حقول المسودة اللي تخص الدعوة المنشورة مو القالب: ما تنكتب بالتصدير،
/// وتنشال لو جات بملف مستورد.
const Set<String> kTemplateDropKeys = {'baseTemplateId', 'slug', 'isPublished'};

/// نوع الوسائط: يحدد الامتدادات المسموحة والحجم الأقصى ومكان الرفع.
enum MediaKind { image, video, audio }

class MediaRule {
  final List<String> exts;
  final int maxBytes;
  final String bucket;
  final String label;
  const MediaRule(this.exts, this.maxBytes, this.bucket, this.label);
}

/// نفس قواعد الرفع بالتطبيق وخادم الوسائط (media-worker): الصور تتصغّر
/// تلقائياً قبل الرفع فنسمح لها بحجم أكبر هنا (عدا GIF اللي ما يتصغّر).
const Map<MediaKind, MediaRule> kMediaRules = {
  MediaKind.image: MediaRule(['jpg', 'jpeg', 'png', 'webp', 'gif'], 12 * 1024 * 1024, 'covers', 'صورة'),
  MediaKind.video: MediaRule(['mp4', 'mov', 'webm'], 15 * 1024 * 1024, 'videos', 'فيديو'),
  MediaKind.audio: MediaRule(['mp3', 'wav', 'm4a', 'aac', 'ogg'], 8 * 1024 * 1024, 'audio', 'ملف صوتي'),
};

/// GIF ما يتصغّر قبل الرفع، فحده نفس حد الخادم.
const int kGifMaxBytes = 3 * 1024 * 1024;

/// حدود عامة للملف كامل (حماية من ملف مضغوط ينفجر بالحجم).
const int kTemplateZipMaxBytes = 120 * 1024 * 1024;
const int kTemplateMaxEntries = 60;
const int kTemplateJsonMaxBytes = 512 * 1024;

const Map<String, MediaKind> _extKind = {
  'jpg': MediaKind.image,
  'jpeg': MediaKind.image,
  'png': MediaKind.image,
  'webp': MediaKind.image,
  'gif': MediaKind.image,
  'mp4': MediaKind.video,
  'mov': MediaKind.video,
  'webm': MediaKind.video,
  'mp3': MediaKind.audio,
  'wav': MediaKind.audio,
  'm4a': MediaKind.audio,
  'aac': MediaKind.audio,
  'ogg': MediaKind.audio,
};

/// خطأ بالتصدير أو الاستيراد، مع اسم الحقل (أو الملف) اللي فيه المشكلة.
class TemplateTransferError implements Exception {
  final String field;
  final String message;
  const TemplateTransferError(this.field, this.message);

  @override
  String toString() => field.isEmpty ? message : '$field: $message';
}

/// خانة وسائط واحدة بالمسودة.
class MediaSlot {
  /// مسار الحقل بصيغة مقروءة، مثل draft.coverImagePath أو
  /// draft.overlayElements[0].imagePath.
  final String field;

  /// اسم الملف المقترح بالتصدير (بدون امتداد).
  final String role;

  /// الأنواع المقبولة لهذي الخانة.
  final Set<MediaKind> kinds;

  final String? Function() read;
  final void Function(String value) write;

  MediaSlot(this.field, this.role, this.kinds, this.read, this.write);
}

/// كل خانات الوسائط بمسودة (JSON). القائمة الوحيدة اللي يعتمد عليها
/// التصدير والاستيراد، فأي حقل وسائط جديد بالمسودة لازم ينضاف هنا.
List<MediaSlot> mediaSlotsOf(Map<String, dynamic> draft) {
  final slots = <MediaSlot>[];
  void single(String key, String role, Set<MediaKind> kinds) {
    slots.add(MediaSlot('draft.$key', role, kinds, () => draft[key] as String?, (v) => draft[key] = v));
  }

  single('coverImagePath', 'cover', {MediaKind.image});
  single('backgroundImagePath', 'background', {MediaKind.image});
  // فيديو الكشف (بعض القوالب تحط صورة متحركة بداله)
  single('revealVideoPath', 'video', {MediaKind.video, MediaKind.image});
  single('gateImagePath', 'gate', {MediaKind.image});
  single('fallingParticleImagePath', 'particle', {MediaKind.image});
  single('backgroundAudioPath', 'audio', {MediaKind.audio});

  void list(String key, String role) {
    final raw = draft[key];
    if (raw is! List) return;
    for (var i = 0; i < raw.length; i++) {
      final index = i;
      slots.add(MediaSlot('draft.$key[$index]', '$role-${index + 1}', {MediaKind.image},
          () => raw[index] is String ? raw[index] as String : null, (v) => raw[index] = v));
    }
  }

  list('slideshowImagePaths', 'slideshow');
  list('galleryImagePaths', 'gallery');

  final overlays = draft['overlayElements'];
  if (overlays is List) {
    for (var i = 0; i < overlays.length; i++) {
      final e = overlays[i];
      if (e is! Map) continue;
      slots.add(MediaSlot('draft.overlayElements[$i].imagePath', 'overlay-${i + 1}', {MediaKind.image},
          () => e['imagePath'] is String ? e['imagePath'] as String : null, (v) => e['imagePath'] = v));
    }
  }

  final sectionBg = draft['sectionBackgroundImage'];
  if (sectionBg is Map) {
    for (final key in sectionBg.keys.toList()) {
      slots.add(MediaSlot('draft.sectionBackgroundImage.$key', 'section-$key', {MediaKind.image},
          () => sectionBg[key] is String ? sectionBg[key] as String : null, (v) => sectionBg[key] = v));
    }
  }
  return slots;
}

bool _isRemote(String v) => v.startsWith('https://') || v.startsWith('http://');
bool _isBundledAsset(String v) => v.startsWith('assets/') && !v.contains('..');

/// يعرف نوع الملف من أول بايتاته (نفس فحص خادم الوسائط)، أو null.
String? sniffMediaExt(Uint8List b) {
  bool at(int i, List<int> vals) {
    if (b.length < i + vals.length) return false;
    for (var j = 0; j < vals.length; j++) {
      if (b[i + j] != vals[j]) return false;
    }
    return true;
  }

  bool ascii(int i, String s) => at(i, s.codeUnits);

  if (at(0, [0xff, 0xd8, 0xff])) return 'jpg';
  if (at(0, [0x89, 0x50, 0x4e, 0x47])) return 'png';
  if (ascii(0, 'GIF8')) return 'gif';
  if (ascii(0, 'RIFF') && ascii(8, 'WEBP')) return 'webp';
  if (ascii(0, 'RIFF') && ascii(8, 'WAVE')) return 'wav';
  if (ascii(0, 'OggS')) return 'ogg';
  if (at(0, [0x1a, 0x45, 0xdf, 0xa3])) return 'webm';
  if (ascii(4, 'ftyp')) {
    // m4a وmov وmp4 كلها حاوية MP4: نفرّقها بالعلامة بعد ftyp.
    final brand = b.length >= 12 ? String.fromCharCodes(b.sublist(8, 12)) : '';
    if (brand.startsWith('M4A')) return 'm4a';
    if (brand == 'qt  ') return 'mov';
    return 'mp4';
  }
  if (ascii(4, 'moov') || ascii(4, 'wide') || ascii(4, 'mdat') || ascii(4, 'free')) return 'mp4';
  if (ascii(0, 'ID3')) return 'mp3';
  if (b.length >= 2 && b[0] == 0xff && (b[1] & 0xf6) == 0xf0) return 'aac';
  if (b.length >= 2 && b[0] == 0xff && (b[1] & 0xe0) == 0xe0) return 'mp3';
  return null;
}

/// هل محتوى الملف يطابق امتداده؟ (mp4/m4a/mov حاوية وحدة فتتقبل بينها)
bool _contentMatches(String ext, Uint8List bytes) {
  final sniffed = sniffMediaExt(bytes);
  if (sniffed == null) return false;
  const container = {'mp4', 'm4a', 'mov'};
  final e = ext == 'jpeg' ? 'jpg' : ext;
  if (container.contains(e) && container.contains(sniffed)) return true;
  if (e == 'mp3' && sniffed == 'aac') return true;
  return e == sniffed;
}


// ===================================================================
// الألوان: بالملف تنكتب "#RRGGBB" (أو "#AARRGGBB" لو فيها شفافية) عشان
// تنقرأ وتنعدّل بسهولة، والتطبيق يخزنها أرقام. الاستيراد يقبل الصيغتين.
// ===================================================================

bool _isColorKey(String key) => key.endsWith('ColorValue') || key == 'colorValue';

String colorToHex(int value) {
  final v = value & 0xFFFFFFFF;
  final alpha = v >> 24;
  final rgb = (v & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
  return alpha == 0xFF ? '#$rgb' : '#${alpha.toRadixString(16).padLeft(2, '0').toUpperCase()}$rgb';
}

int? colorFromHex(String text) {
  final m = RegExp(r'^#([0-9a-fA-F]{6}|[0-9a-fA-F]{8})$').firstMatch(text.trim());
  if (m == null) return null;
  final hex = m.group(1)!;
  return int.parse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
}

void _colorsToHex(Map<String, dynamic> draft) {
  for (final k in draft.keys.toList()) {
    if (_isColorKey(k) && draft[k] is int) draft[k] = colorToHex(draft[k] as int);
  }
  final overlays = draft['overlayElements'];
  if (overlays is List) {
    for (final o in overlays) {
      if (o is! Map) continue;
      for (final k in o.keys.toList()) {
        if (_isColorKey(k as String) && o[k] is int) o[k] = colorToHex(o[k] as int);
      }
    }
  }
}

void _colorsFromHex(Map<String, dynamic> draft) {
  void fix(Map m, String k, String field) {
    final v = m[k];
    if (v is! String) return;
    final c = colorFromHex(v);
    if (c == null) throw TemplateTransferError(field, 'لون غير صحيح "$v". الصيغة #RRGGBB مثل #17331E.');
    m[k] = c;
  }

  for (final k in draft.keys.toList()) {
    if (_isColorKey(k)) fix(draft, k, 'draft.$k');
  }
  final overlays = draft['overlayElements'];
  if (overlays is List) {
    for (var i = 0; i < overlays.length; i++) {
      final o = overlays[i];
      if (o is! Map) continue;
      for (final k in o.keys.toList()) {
        if (_isColorKey(k as String)) fix(o, k, 'draft.overlayElements[$i].$k');
      }
    }
  }
}

// ===================================================================
// التصدير
// ===================================================================

/// بيانات القالب الأساسية للتصدير.
class TemplateExportInfo {
  final String name;
  final EventCategory category;
  final String requiredPlan;
  const TemplateExportInfo({required this.name, required this.category, required this.requiredPlan});
}

/// يبني ملف ZIP لقالب: يحمّل كل وسائطه عبر [fetch] (رابط → بايتات)،
/// ويحطها بمجلد media، ويكتب template.json بمسارات نسبية. يرمي
/// [TemplateTransferError] باسم الحقل لو تعذّر تحميل ملف.
Future<Uint8List> buildTemplateZip({
  required TemplateExportInfo info,
  required InvitationDraft draft,
  required Future<Uint8List> Function(String url) fetch,
  DateTime? now,
}) async {
  final json = draft.toJson();
  for (final k in kTemplateDropKeys) {
    json.remove(k);
  }

  final archive = Archive();
  final byUrl = <String, String>{}; // نفس الرابط بأكثر من خانة = ملف واحد
  final usedNames = <String>{};

  for (final slot in mediaSlotsOf(json)) {
    final value = slot.read();
    if (value == null || value.isEmpty || _isBundledAsset(value)) continue;
    if (!_isRemote(value)) {
      throw TemplateTransferError(slot.field, 'الملف لسه ما انرفع (احفظ القالب أول وجرّب مرة ثانية).');
    }
    final existing = byUrl[value];
    if (existing != null) {
      slot.write(existing);
      continue;
    }
    Uint8List bytes;
    try {
      bytes = await fetch(value);
    } catch (e) {
      throw TemplateTransferError(slot.field, 'تعذّر تحميل الملف ($e).');
    }
    final ext = sniffMediaExt(bytes) ?? _extFromUrl(value);
    if (ext == null || !_extKind.containsKey(ext)) {
      throw TemplateTransferError(slot.field, 'نوع الملف غير معروف.');
    }
    var name = '${slot.role}.$ext';
    var n = 2;
    while (usedNames.contains(name)) {
      name = '${slot.role}-${n++}.$ext';
    }
    usedNames.add(name);
    final path = '$kTemplateMediaDir/$name';
    byUrl[value] = path;
    slot.write(path);
    archive.addFile(ArchiveFile(path, bytes.length, bytes));
  }

  _colorsToHex(json);
  final doc = <String, dynamic>{
    'schemaVersion': kTemplateSchemaVersion,
    'exportedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
    'name': info.name,
    'category': info.category.name,
    'requiredPlan': info.requiredPlan,
    'draft': json,
  };
  final text = const JsonEncoder.withIndent('  ').convert(doc);
  final jsonBytes = Uint8List.fromList(utf8.encode(text));
  // template.json أول ملف بالأرشيف عشان يبان أول ما ينفتح.
  final ordered = Archive()..addFile(ArchiveFile(kTemplateJsonName, jsonBytes.length, jsonBytes));
  for (final f in archive.files) {
    ordered.addFile(f);
  }
  return Uint8List.fromList(ZipEncoder().encode(ordered));
}

String? _extFromUrl(String url) {
  final path = Uri.tryParse(url)?.path ?? url;
  final dot = path.lastIndexOf('.');
  if (dot == -1) return null;
  final ext = path.substring(dot + 1).toLowerCase();
  return ext == 'jpeg' ? 'jpg' : ext;
}

/// اسم ملف آمن للتصدير من اسم القالب.
String templateZipFileName(String name) {
  final clean = name.replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  final short = clean.length > 60 ? clean.substring(0, 60).trim() : clean;
  return '${short.isEmpty ? 'template' : short}.zip';
}

// ===================================================================
// الاستيراد
// ===================================================================

/// ملف وسائط من الـ ZIP جاهز للرفع.
class TemplateMediaFile {
  final String path; // media/cover.jpg
  final String ext;
  final MediaKind kind;
  final Uint8List bytes;
  const TemplateMediaFile(this.path, this.ext, this.kind, this.bytes);

  String get bucket => kMediaRules[kind]!.bucket;
}

/// قالب مقروء من ZIP وتم التحقق منه كامل.
class TemplatePackage {
  final int schemaVersion;
  final String name;
  final EventCategory category;
  final String requiredPlan;

  /// المسودة (JSON) بمسارات media/... قبل الرفع.
  final Map<String, dynamic> draftJson;

  /// الوسائط بالمسار داخل الملف.
  final Map<String, TemplateMediaFile> media;

  const TemplatePackage({
    required this.schemaVersion,
    required this.name,
    required this.category,
    required this.requiredPlan,
    required this.draftJson,
    required this.media,
  });

  /// يبني المسودة النهائية بعد رفع الوسائط: [uploaded] مسار داخل الملف ←
  /// رابط عام. أي مسار ما له رابط = خطأ (ما نحفظ قالب ناقص).
  InvitationDraft buildDraft(Map<String, String> uploaded) {
    final json = jsonDecode(jsonEncode(draftJson)) as Map<String, dynamic>;
    for (final slot in mediaSlotsOf(json)) {
      final v = slot.read();
      if (v == null || !v.startsWith('$kTemplateMediaDir/')) continue;
      final url = uploaded[v];
      if (url == null || url.isEmpty) {
        throw TemplateTransferError(slot.field, 'الملف $v ما انرفع.');
      }
      slot.write(url);
    }
    return InvitationDraft.fromJson(json)..category = category;
  }
}

/// يقرأ ZIP قالب ويتحقق منه كامل قبل أي رفع أو حفظ. يرمي
/// [TemplateTransferError] باسم الحقل أو الملف عند أول مشكلة.
TemplatePackage parseTemplateZip(Uint8List zipBytes) {
  if (zipBytes.length > kTemplateZipMaxBytes) {
    throw const TemplateTransferError('', 'الملف أكبر من 120 ميقا.');
  }
  Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(zipBytes);
  } catch (_) {
    throw const TemplateTransferError('', 'الملف مو ZIP صالح.');
  }

  final files = archive.files.where((f) => f.isFile).toList();
  if (files.length > kTemplateMaxEntries) {
    throw const TemplateTransferError('', 'الملف فيه ملفات كثيرة (الحد 60).');
  }

  // أسماء الملفات: template.json بالجذر، والباقي داخل media/ بدون مجلدات فرعية.
  final namePattern = RegExp(r'^media/[A-Za-z0-9][A-Za-z0-9._-]{0,80}$');
  ArchiveFile? jsonEntry;
  final mediaEntries = <String, ArchiveFile>{};
  var declaredTotal = 0;
  for (final f in files) {
    final name = f.name.replaceAll('\\', '/');
    // ملفات نظام تنضاف تلقائياً بالماك (مجلد __MACOSX و.DS_Store) نتجاهلها.
    if (name.startsWith('__MACOSX/') || name.endsWith('.DS_Store')) continue;
    if (name.contains('..') || name.startsWith('/')) {
      throw TemplateTransferError(name, 'مسار ملف غير مسموح.');
    }
    declaredTotal += f.size;
    if (declaredTotal > kTemplateZipMaxBytes) {
      throw const TemplateTransferError('', 'محتوى الملف بعد فك الضغط أكبر من 120 ميقا.');
    }
    if (name == kTemplateJsonName) {
      jsonEntry = f;
      continue;
    }
    if (!namePattern.hasMatch(name)) {
      throw TemplateTransferError(name, 'ملف غير متوقع. المسموح template.json وملفات داخل media/ فقط.');
    }
    final ext = name.substring(name.lastIndexOf('.') + 1).toLowerCase();
    final kind = _extKind[ext];
    if (kind == null) {
      throw TemplateTransferError(name, 'نوع ملف غير مسموح ($ext).');
    }
    final rule = kMediaRules[kind]!;
    final max = ext == 'gif' ? kGifMaxBytes : rule.maxBytes;
    if (f.size > max) {
      throw TemplateTransferError(name, '${rule.label} أكبر من ${max ~/ (1024 * 1024)} ميقا.');
    }
    mediaEntries[name] = f;
  }

  if (jsonEntry == null) {
    throw const TemplateTransferError(kTemplateJsonName, 'الملف ناقص: ما فيه template.json بجذر الـ ZIP.');
  }
  if (jsonEntry.size > kTemplateJsonMaxBytes) {
    throw const TemplateTransferError(kTemplateJsonName, 'الملف أكبر من 512 كيلو.');
  }

  Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(jsonEntry.readBytes() ?? const []));
  } catch (_) {
    throw const TemplateTransferError(kTemplateJsonName, 'صيغة JSON غير صحيحة.');
  }
  if (decoded is! Map<String, dynamic>) {
    throw const TemplateTransferError(kTemplateJsonName, 'لازم يكون كائن JSON.');
  }
  final doc = decoded;

  const topKeys = {'schemaVersion', 'exportedAt', 'name', 'category', 'requiredPlan', 'draft'};
  for (final k in doc.keys) {
    if (!topKeys.contains(k)) throw TemplateTransferError(k, 'حقل غير معروف.');
  }

  final version = doc['schemaVersion'];
  if (version is! int) throw const TemplateTransferError('schemaVersion', 'مطلوب رقم صحيح.');
  if (version > kTemplateSchemaVersion) {
    throw TemplateTransferError('schemaVersion', 'الملف بإصدار أحدث ($version) من التطبيق ($kTemplateSchemaVersion). حدّث التطبيق.');
  }
  if (version < 1) throw const TemplateTransferError('schemaVersion', 'إصدار غير معروف.');

  final name = doc['name'];
  if (name is! String || name.trim().isEmpty) throw const TemplateTransferError('name', 'اسم القالب مطلوب.');
  if (name.trim().length > 80) throw const TemplateTransferError('name', 'الاسم أطول من 80 حرف.');

  final categoryKey = doc['category'];
  final categories = EventCategory.values.map((c) => c.name).toList();
  if (categoryKey is! String || !categories.contains(categoryKey)) {
    throw TemplateTransferError('category', 'القيم المسموحة: ${categories.join(', ')}.');
  }

  final plan = doc['requiredPlan'] ?? 'standard';
  if (plan is! String || !kPlanTierOrder.contains(plan)) {
    throw TemplateTransferError('requiredPlan', 'القيم المسموحة: ${kPlanTierOrder.join(', ')}.');
  }

  final rawDraft = doc['draft'];
  if (rawDraft is! Map<String, dynamic>) throw const TemplateTransferError('draft', 'مطلوب كائن فيه إعدادات القالب.');
  // نسخة عميقة: التحويلات تحت ما تلمس الأصل.
  final draft = jsonDecode(jsonEncode(rawDraft)) as Map<String, dynamic>;
  for (final k in kTemplateDropKeys) {
    draft.remove(k);
  }
  _colorsFromHex(draft);
  validateTemplateDraft(draft);

  // الوسائط: كل مسار media/ بالمسودة لازم يكون له ملف، وكل ملف لازم يكون مستخدم.
  final referenced = <String>{};
  for (final slot in mediaSlotsOf(draft)) {
    final v = slot.read();
    if (v == null || v.isEmpty || _isBundledAsset(v)) continue;
    if (!v.startsWith('$kTemplateMediaDir/')) {
      throw TemplateTransferError(slot.field, 'لازم يكون مسار ملف داخل media/ (مثل media/cover.jpg) أو فاضي.');
    }
    final entry = mediaEntries[v];
    if (entry == null) throw TemplateTransferError(slot.field, 'الملف $v مو موجود داخل الـ ZIP.');
    final ext = v.substring(v.lastIndexOf('.') + 1).toLowerCase();
    if (!slot.kinds.contains(_extKind[ext])) {
      final allowed = slot.kinds.map((k) => kMediaRules[k]!.exts.join('/')).join(' أو ');
      throw TemplateTransferError(slot.field, 'نوع الملف $v ما يناسب هذا الحقل (المسموح $allowed).');
    }
    referenced.add(v);
  }
  final media = <String, TemplateMediaFile>{};
  for (final entry in mediaEntries.entries) {
    if (!referenced.contains(entry.key)) {
      throw TemplateTransferError(entry.key, 'ملف غير مستخدم بأي حقل في template.json.');
    }
    final bytes = Uint8List.fromList(entry.value.readBytes() ?? const []);
    final ext = entry.key.substring(entry.key.lastIndexOf('.') + 1).toLowerCase();
    final kind = _extKind[ext]!;
    final max = ext == 'gif' ? kGifMaxBytes : kMediaRules[kind]!.maxBytes;
    if (bytes.length > max) throw TemplateTransferError(entry.key, 'الملف أكبر من المسموح.');
    if (!_contentMatches(ext, bytes)) {
      throw TemplateTransferError(entry.key, 'محتوى الملف ما يطابق امتداده ($ext).');
    }
    media[entry.key] = TemplateMediaFile(entry.key, ext == 'jpeg' ? 'jpg' : ext, kind, bytes);
  }

  // تأكيد أخير إن المسودة تنقرأ فعلاً بنفس كود التطبيق.
  try {
    InvitationDraft.fromJson(jsonDecode(jsonEncode(draft)) as Map<String, dynamic>);
  } catch (e) {
    throw TemplateTransferError('draft', 'تعذّرت قراءة الإعدادات ($e).');
  }

  return TemplatePackage(
    schemaVersion: version,
    name: name.trim(),
    category: EventCategoryLabel.fromKey(categoryKey),
    requiredPlan: plan,
    draftJson: draft,
    media: media,
  );
}

// ===================================================================
// التحقق من حقول المسودة
// ===================================================================

/// القيم المسموحة لكل حقل اختيار. نفس القوائم اللي يعرضها المحرر، فأي
/// خط أو شكل جديد ينضاف للتطبيق ينقبل هنا تلقائياً.
class TemplateAllowedValues {
  TemplateAllowedValues._();

  static List<String> get fonts => [...FontCatalog.availableGoogleFonts, ...FontCatalog.localCategories.expand((c) => c.families)];
  static List<String> get letterFonts => lettersFontFamilies;
  static List<String> get categories => EventCategory.values.map((c) => c.name).toList();
  static List<String> get plans => kPlanTierOrder;
  static List<String> get gateShapes => kGateShapeList.map((s) => s.id).toList();
  static List<String> get particles => kParticleShapes.map((s) => s.id).toList();
  static List<String> get galleryLayouts => GalleryLayout.values.map((e) => e.name).toList();
  static const welcomeAlign = ['right', 'center', 'left', 'justify'];
  static const photoCoverIcons = ['', 'place', 'time', 'heart', 'ring'];
  static List<String> get overlayTypes => OverlayElementType.values.map((e) => e.name).toList();
  static List<String> get overlayAnimations => OverlayAnimationType.values.map((e) => e.name).toList();

  /// الأقسام الحالية (القيم القديمة من البنية السابقة مو مقبولة بقالب جديد).
  static const sections = ['sectionA', 'sectionB', 'sectionC', 'sectionD', 'sectionE', 'sectionF', 'rsvp'];

  static Map<String, List<String>> get sectionStyles => {
        for (final g in SectionStyles.groups) g.key: g.options.map((o) => o.id).toList(),
      };

  static Map<String, List<String>> get titleDesigns => {
        for (final s in TitleDesignFonts.sections) s.fontFamily: s.availableGlyphs,
      };

  /// قيم خرائط "لكل قسم" اللي لها خيارات ثابتة.
  static const sectionMapValues = <String, List<String>>{
    'sectionBackgroundFit': ['cover', 'repeat'],
  };
}

/// حقول القالب المعروفة وأنواعها، مأخوذة من مسودة فاضية بالتطبيق نفسه
/// (فأي حقل جديد بالمسودة يدخل تلقائياً).
Map<String, Object?> _draftDefaults() {
  final json = InvitationDraft(primaryColorValue: 0, secondaryColorValue: 0, backgroundColorValue: 0).toJson();
  for (final k in kTemplateDropKeys) {
    json.remove(k);
  }
  return json;
}

const _requiredKeys = {'primaryColorValue', 'secondaryColorValue', 'backgroundColorValue'};
const _stringLists = {'rulesList', 'slideshowImagePaths', 'galleryImagePaths', 'fallingParticles'};

/// يتحقق من كل حقول المسودة ويرمي خطأ باسم الحقل. ما يعدّل شي.
void validateTemplateDraft(Map<String, dynamic> draft) {
  final defaults = _draftDefaults();

  for (final k in draft.keys) {
    if (!defaults.containsKey(k)) throw TemplateTransferError('draft.$k', 'حقل غير معروف.');
  }
  for (final k in _requiredKeys) {
    if (draft[k] == null) throw TemplateTransferError('draft.$k', 'حقل مطلوب.');
  }

  // 1) النوع العام لكل حقل حسب قيمته الافتراضية.
  for (final entry in draft.entries) {
    final f = 'draft.${entry.key}';
    final v = entry.value;
    final d = defaults[entry.key];
    if (v == null) {
      if (d != null && !_requiredKeys.contains(entry.key)) {
        throw TemplateTransferError(f, 'ما يقبل null (احذف الحقل لو تبي القيمة الافتراضية).');
      }
      continue;
    }
    if (d == null) {
      if (v is! String) throw TemplateTransferError(f, 'لازم نص.');
    } else if (d is bool) {
      if (v is! bool) throw TemplateTransferError(f, 'لازم true أو false.');
    } else if (d is int) {
      if (v is! int) throw TemplateTransferError(f, 'لازم رقم صحيح.');
    } else if (d is num) {
      if (v is! num) throw TemplateTransferError(f, 'لازم رقم.');
    } else if (d is String) {
      if (v is! String) throw TemplateTransferError(f, 'لازم نص.');
    } else if (d is List) {
      if (v is! List) throw TemplateTransferError(f, 'لازم قائمة.');
      if (_stringLists.contains(entry.key)) {
        for (var i = 0; i < v.length; i++) {
          if (v[i] is! String) throw TemplateTransferError('$f[$i]', 'لازم نص.');
        }
      }
    } else if (d is Map) {
      if (v is! Map) throw TemplateTransferError(f, 'لازم كائن.');
      if (entry.key != 'sectionStyles') {
        // خرائط "لكل قسم": المفتاح اسم قسم والقيمة نص.
        for (final e in v.entries) {
          if (!TemplateAllowedValues.sections.contains(e.key)) {
            throw TemplateTransferError('$f.${e.key}', 'اسم قسم غير معروف. المسموح: ${TemplateAllowedValues.sections.join(', ')}.');
          }
          if (e.value is! String) throw TemplateTransferError('$f.${e.key}', 'لازم نص.');
          final allowed = TemplateAllowedValues.sectionMapValues[entry.key];
          if (allowed != null && !allowed.contains(e.value)) {
            throw TemplateTransferError('$f.${e.key}', 'القيم المسموحة: ${allowed.join(', ')}.');
          }
        }
      }
    }
  }

  void oneOf(String key, List<String> allowed) {
    final v = draft[key];
    if (v == null) return;
    if (!allowed.contains(v)) {
      throw TemplateTransferError('draft.$key', 'قيمة غير مسموحة "$v". المسموح: ${allowed.join(', ')}.');
    }
  }

  void range(String key, num min, num max) {
    final v = draft[key];
    if (v is num && (v < min || v > max)) {
      throw TemplateTransferError('draft.$key', 'لازم بين $min و $max.');
    }
  }

  // 2) قيم الاختيار.
  oneOf('category', TemplateAllowedValues.categories);
  oneOf('namesFontFamily', TemplateAllowedValues.fonts);
  oneOf('titlesFontFamily', TemplateAllowedValues.fonts);
  oneOf('bodyFontFamily', TemplateAllowedValues.fonts);
  oneOf('gateShape', TemplateAllowedValues.gateShapes);
  oneOf('welcomeNoteAlign', TemplateAllowedValues.welcomeAlign);
  oneOf('galleryLayout', TemplateAllowedValues.galleryLayouts);

  final designFont = draft['titleDesignFontFamily'] as String?;
  final designChar = draft['titleDesignChar'] as String?;
  if (designFont != null) {
    final glyphs = TemplateAllowedValues.titleDesigns[designFont];
    if (glyphs == null) {
      throw TemplateTransferError('draft.titleDesignFontFamily',
          'قيمة غير مسموحة "$designFont". المسموح: ${TemplateAllowedValues.titleDesigns.keys.join(', ')}.');
    }
    if (designChar == null || !glyphs.contains(designChar)) {
      throw TemplateTransferError('draft.titleDesignChar', 'لازم حرف من حروف خط $designFont: ${glyphs.join('')}.');
    }
  } else if (designChar != null) {
    throw const TemplateTransferError('draft.titleDesignChar', 'ما له معنى بدون titleDesignFontFamily.');
  }

  // 3) الأحجام والأرقام.
  for (final k in draft.keys.where((k) => k.endsWith('FontSize'))) {
    range(k, 6, 200);
  }
  range('fallingAnimationDurationSeconds', 2, 60);
  for (final k in draft.keys.where((k) => k.endsWith('ColorValue'))) {
    range(k, 0, 0xFFFFFFFF);
  }

  final date = draft['eventDate'];
  if (date is String && DateTime.tryParse(date) == null) {
    throw const TemplateTransferError('draft.eventDate', 'تاريخ غير صحيح. الصيغة: 2027-01-15T20:00:00.000');
  }
  final whatsapp = draft['whatsappNumber'];
  if (whatsapp is String && whatsapp.isNotEmpty && !RegExp(r'^[0-9]{6,15}$').hasMatch(whatsapp)) {
    throw const TemplateTransferError('draft.whatsappNumber', 'أرقام فقط بصيغة دولية بدون + (مثل 9677xxxxxxxx).');
  }
  final mapUrl = draft['locationMapUrl'];
  if (mapUrl is String && mapUrl.isNotEmpty && !mapUrl.startsWith('https://')) {
    throw const TemplateTransferError('draft.locationMapUrl', 'لازم رابط يبدأ بـ https://');
  }

  // 4) القوائم والكائنات.
  final particles = draft['fallingParticles'] as List?;
  if (particles != null) {
    for (var i = 0; i < particles.length; i++) {
      if (particleIdFor(particles[i] as String) == null) {
        throw TemplateTransferError('draft.fallingParticles[$i]',
            'شكل غير معروف "${particles[i]}". المسموح: ${TemplateAllowedValues.particles.join(', ')}.');
      }
    }
  }

  final styles = draft['sectionStyles'] as Map?;
  if (styles != null) {
    final allowed = TemplateAllowedValues.sectionStyles;
    for (final e in styles.entries) {
      final options = allowed[e.key];
      if (options == null) {
        throw TemplateTransferError('draft.sectionStyles.${e.key}', 'مجموعة غير معروفة. المسموح: ${allowed.keys.join(', ')}.');
      }
      if (!options.contains(e.value)) {
        throw TemplateTransferError('draft.sectionStyles.${e.key}', 'قيمة غير مسموحة "${e.value}". المسموح: ${options.join(', ')}.');
      }
    }
  }

  final sections = draft['sections'] as List?;
  if (sections != null) {
    final seen = <String>{};
    for (var i = 0; i < sections.length; i++) {
      final s = sections[i];
      final f = 'draft.sections[$i]';
      if (s is! Map) throw TemplateTransferError(f, 'لازم كائن {type, enabled, order}.');
      for (final k in s.keys) {
        if (!const {'type', 'enabled', 'order'}.contains(k)) throw TemplateTransferError('$f.$k', 'حقل غير معروف.');
      }
      if (!TemplateAllowedValues.sections.contains(s['type'])) {
        throw TemplateTransferError('$f.type', 'المسموح: ${TemplateAllowedValues.sections.join(', ')}.');
      }
      if (!seen.add(s['type'] as String)) throw TemplateTransferError('$f.type', 'القسم مكرر.');
      if (s['enabled'] is! bool) throw TemplateTransferError('$f.enabled', 'لازم true أو false.');
      if (s['order'] is! int) throw TemplateTransferError('$f.order', 'لازم رقم صحيح.');
    }
  }

  final program = draft['programItems'] as List?;
  if (program != null) {
    for (var i = 0; i < program.length; i++) {
      final p = program[i];
      final f = 'draft.programItems[$i]';
      if (p is! Map) throw TemplateTransferError(f, 'لازم كائن {id, time, label}.');
      for (final k in p.keys) {
        if (!const {'id', 'time', 'label'}.contains(k)) throw TemplateTransferError('$f.$k', 'حقل غير معروف.');
      }
      if (p['id'] is! String || (p['id'] as String).isEmpty) throw TemplateTransferError('$f.id', 'مطلوب نص مميز لكل فقرة.');
      if (p['time'] != null && p['time'] is! String) throw TemplateTransferError('$f.time', 'لازم نص.');
      if (p['label'] != null && p['label'] is! String) throw TemplateTransferError('$f.label', 'لازم نص.');
    }
  }

  final lines = draft['photoCoverLines'] as List?;
  if (lines != null) {
    if (lines.length > 3) throw const TemplateTransferError('draft.photoCoverLines', 'الحد 3 أسطر.');
    for (var i = 0; i < lines.length; i++) {
      final l = lines[i];
      final f = 'draft.photoCoverLines[$i]';
      if (l is! Map) throw TemplateTransferError(f, 'لازم كائن {text, icon}.');
      for (final k in l.keys) {
        if (!const {'text', 'icon'}.contains(k)) throw TemplateTransferError('$f.$k', 'حقل غير معروف.');
      }
      if (l['text'] is! String) throw TemplateTransferError('$f.text', 'لازم نص.');
      final icon = l['icon'] ?? '';
      if (!TemplateAllowedValues.photoCoverIcons.contains(icon)) {
        throw TemplateTransferError('$f.icon', 'المسموح: "" أو ${TemplateAllowedValues.photoCoverIcons.where((x) => x.isNotEmpty).join(', ')}.');
      }
    }
  }

  final overlays = draft['overlayElements'] as List?;
  if (overlays != null) {
    final overlayDefaults = OverlayElement(id: 'x', type: OverlayElementType.text).toJson();
    var letters = 0;
    for (var i = 0; i < overlays.length; i++) {
      final o = overlays[i];
      final f = 'draft.overlayElements[$i]';
      if (o is! Map) throw TemplateTransferError(f, 'لازم كائن.');
      for (final e in o.entries) {
        final k = e.key as String;
        if (!overlayDefaults.containsKey(k)) throw TemplateTransferError('$f.$k', 'حقل غير معروف.');
        final d = overlayDefaults[k];
        final v = e.value;
        // حقول اختيارية افتراضيها null ونوعها مو نص.
        if (k == 'letterTint') {
          if (v != null && v is! int) throw TemplateTransferError('$f.$k', 'نوع القيمة غير صحيح.');
          continue;
        }
        if (v == null) {
          if (d != null) throw TemplateTransferError('$f.$k', 'ما يقبل null.');
          continue;
        }
        final ok = d == null
            ? v is String
            : d is bool
                ? v is bool
                : d is int
                    ? v is int
                    : d is num
                        ? v is num
                        : v is String;
        if (!ok) throw TemplateTransferError('$f.$k', 'نوع القيمة غير صحيح.');
      }
      if (o['id'] is! String || (o['id'] as String).isEmpty) throw TemplateTransferError('$f.id', 'مطلوب نص مميز.');
      final type = o['type'] ?? 'text';
      if (!TemplateAllowedValues.overlayTypes.contains(type)) {
        throw TemplateTransferError('$f.type', 'المسموح: ${TemplateAllowedValues.overlayTypes.join(', ')}.');
      }
      final anim = o['animationType'] ?? 'fade';
      if (!TemplateAllowedValues.overlayAnimations.contains(anim)) {
        throw TemplateTransferError('$f.animationType', 'المسموح: ${TemplateAllowedValues.overlayAnimations.join(', ')}.');
      }
      final font = o['fontFamily'];
      if (font != null) {
        final allowedFonts = type == 'letters' ? TemplateAllowedValues.letterFonts : TemplateAllowedValues.fonts;
        if (!allowedFonts.contains(font)) {
          throw TemplateTransferError('$f.fontFamily', 'قيمة غير مسموحة "$font". المسموح: ${allowedFonts.join(', ')}.');
        }
      }
      final art = o['letterArt'];
      if (art != null && !kLetterArtFolders.contains(art)) {
        throw TemplateTransferError('$f.letterArt', 'المسموح: ${kLetterArtFolders.join(', ')}.');
      }
      if (type == 'letters') {
        letters++;
        final text = (o['text'] as String?) ?? '';
        if (text.characters > lettersMaxLength) {
          throw TemplateTransferError('$f.text', 'حرف واحد بس لعنصر الأحرف.');
        }
      }
      if (type == 'image' && ((o['imagePath'] as String?) ?? '').isEmpty) {
        throw TemplateTransferError('$f.imagePath', 'عنصر الصورة يحتاج ملف.');
      }
      void r(String k, num min, num max) {
        final v = o[k];
        if (v is num && (v < min || v > max)) throw TemplateTransferError('$f.$k', 'لازم بين $min و $max.');
      }

      r('positionX', -1.5, 1.5);
      r('positionY', -1.5, 1.5);
      r('widthFraction', 0.05, 1.5);
      r('rotationDegrees', -360, 360);
      r('opacity', 0, 1);
      r('startDelaySeconds', 0, 120);
      r('durationSeconds', 0, 60);
      r('fontSize', 4, 400);
      r('shadowBlur', 0, 100);
      r('colorValue', 0, 0xFFFFFFFF);
      r('shadowColorValue', 0, 0xFFFFFFFF);
    }
    if (letters > lettersMaxCount) {
      throw const TemplateTransferError('draft.overlayElements', 'الحد حرفين (عنصرين أحرف).');
    }
  }
}

extension on String {
  /// عدد الحروف الظاهرة تقريباً (يكفي لحرف عربي أو إنجليزي واحد).
  int get characters => runes.length;
}
