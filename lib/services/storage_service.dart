import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import 'package:uuid/uuid.dart';
import 'supabase_config.dart';
import 'public_endpoints.dart';

const _uuid = Uuid();

/// خدمة موحّدة لرفع الملفات (صور/فيديو/صوت) إلى Supabase Storage،
/// وإرجاع رابط عام (Public URL) دائم بدل المسار المحلي المؤقت
/// (blob:) اللي يختفي بمجرد تغيير الجهاز أو المتصفح.
///
/// المخازن (Buckets) المتوقع وجودها بمشروع Supabase (راجع خطوات الإعداد):
/// - covers  : صور الأغلفة، الخلفيات العامة، المعرض، صور التساقط، العناصر المتحركة
/// - videos  : فيديوهات الكشف
/// - audio   : الموسيقى الخلفية
class StorageService {
  StorageService._();

  /// يرفع صورة/فيديو (XFile من image_picker) ويرجع الرابط العام
  static Future<String> uploadXFile(XFile file, {required String bucket}) async {
    final bytes = await file.readAsBytes();
    return _upload(bucket: bucket, bytes: bytes, originalName: file.name);
  }

  /// يرفع بايتات جاهزة (مثلاً من file_picker) ويرجع الرابط العام
  static Future<String> uploadBytes(Uint8List bytes, String originalName, {required String bucket}) {
    return _upload(bucket: bucket, bytes: bytes, originalName: originalName);
  }

  /// نطاق الـCDN (Cloudflare Worker) اللي يقف أمام باكتات الصور/الفيديو/
  /// الصوت العامة (راجع cdn-worker/README.md) - يقلل زمن الاستجابة لزوار
  /// اليمن عبر التخزين المؤقت على حافة شبكة Cloudflare بدل الاتصال
  /// المباشر بمركز بيانات Supabase. **يتطلب ربط DNS + نشر الـWorker يدويًا
  /// من لوحة Cloudflare أولًا (راجع الملف) قبل تفعيل السطر التالي.**
  static const bool _cdnEnabled = false;
  static const String _cdnDomain = 'cdn.azzamah.com';

  /// يبني الرابط العام النهائي لملف مرفوع - عبر الـCDN لو مفعّل، أو رابط
  /// Supabase المباشر كما كان قبل المرحلة 3 لو لسّه ما اتفعّل.
  static String _publicUrl(String bucket, String path) {
    if (_cdnEnabled) return 'https://$_cdnDomain/$bucket/$path';
    return supabase.storage.from(bucket).getPublicUrl(path);
  }

  /// ── Cloudflare R2 (راجع media-worker/README.md) ──
  /// القيم الفعلية بـ[PublicEndpoints] (ملف دارت صافي يشاركه مولّد الدعوة
  /// بنسخة الويب). **لا تقلب r2Enabled إلى true إلا بعد خطوات Cloudflare.**
  static const bool _r2Enabled = PublicEndpoints.r2Enabled;
  static const String _r2PublicDomain = PublicEndpoints.r2PublicDomain;
  static const String _r2ApiBase = PublicEndpoints.r2ApiBase;

  /// رابط عام لملف ثابت معروف المسار (مثل خطوط تصميم العنوان في
  /// text_design): من R2 لو مفعّل، وإلا رابط Supabase المباشر.
  static String publicFileUrl(String bucket, String path) =>
      PublicEndpoints.publicFileUrl(bucket, path);

  /// يرفع البايتات إلى R2 عبر الـ Worker (اللي يتحقق من تسجيل الدخول
  /// والنوع والحجم ويختار اسم الملف بنفسه) ويرجع الرابط العام.
  static Future<String> _uploadToR2({
    required String bucket,
    required Uint8List bytes,
    required String ext,
  }) async {
    final token = supabase.auth.currentSession?.accessToken;
    if (token == null) {
      throw Exception('لازم تسجّل دخولك عشان ترفع ملفات.');
    }
    final response = await http.post(
      Uri.parse('$_r2ApiBase/upload/$bucket?ext=$ext'),
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': _contentTypes[ext] ?? 'application/octet-stream',
      },
      body: bytes,
    );
    if (response.statusCode != 200) {
      throw Exception('تعذّر رفع الملف (كود ${response.statusCode}).');
    }
    final url = (jsonDecode(response.body) as Map<String, dynamic>)['url'];
    if (url is! String || url.isEmpty) {
      throw Exception('تعذّر رفع الملف (رد غير متوقع من الخادم).');
    }
    return url;
  }

  /// يحذف ملف من R2 عبر الـ Worker (يحذف فقط لو المستخدم هو صاحب الملف).
  static Future<void> _deleteFromR2(String bucket, String name) async {
    final token = supabase.auth.currentSession?.accessToken;
    if (token == null) return;
    final encoded = name.split('/').map(Uri.encodeComponent).join('/');
    final response = await http.delete(
      Uri.parse('$_r2ApiBase/object/$bucket/$encoded'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (response.statusCode != 200) {
      throw Exception('تعذّر حذف الملف (كود ${response.statusCode}).');
    }
  }

  /// يرفع صفحة HTML مصدّرة باسم ملف صريح = الـ slug (مو UUID عشوائي)،
  /// عشان Cloudflare Worker (invitation-proxy) يقدر يلقى الملف مباشرة من
  /// الرابط العام لما يوصله زائر بـ /<slug>. لازم يُستخدم فقط مع bucket
  /// invitations-html.
  static Future<String> uploadHtmlBySlug(Uint8List bytes, String slug) async {
    const bucket = 'invitations-html';
    final path = '$slug.html';
    await supabase.storage.from(bucket).uploadBinary(
      path,
      bytes,
      fileOptions: const FileOptions(contentType: 'text/html; charset=utf-8', upsert: true),
    );
    return supabase.storage.from(bucket).getPublicUrl(path);
  }

  /// يولّد نسخة مصغّرة (بعرض [maxWidth] بكسل، الافتراضي 480 - يكفي تماماً
  /// لبطاقة بمعرض القوالب) من صورة أصلية موجودة أصلاً كرابط عام (وليست
  /// بايتات بالذاكرة - الغلاف يترفع بمساره العادي وقت التصميم، فهنا فقط
  /// نعالج نسخة إضافية منه للعرض المصغّر)، ويرفعها لنفس الـ [bucket]
  /// كملف جديد، ويرجع رابطها العام.
  ///
  /// **ملاحظة WebP:** مكتبة image (Dart خالص، تشتغل على الويب) تدعم كتابة
  /// WebP بصيغة lossless فقط - حجمها لصورة فوتوغرافية كبير مقارنة بـJPEG
  /// بجودة مضغوطة. فبدل WebP lossless (يلغي فايدة الضغط الأساسية)، نستخدم
  /// JPEG بجودة 80% بعد التصغير - يعطي نفس الفايدة الفعلية (ملف أصغر
  /// بكثير من الأصل) بحجم أوثق وتوافق أشمل.
  static Future<String> generateAndUploadThumbnail(
    String sourceImageUrl, {
    int maxWidth = 480,
    String bucket = 'covers',
  }) async {
    final response = await http.get(Uri.parse(sourceImageUrl));
    if (response.statusCode != 200) {
      throw Exception('تعذّر تحميل الصورة الأصلية لتوليد المصغّرة (كود ${response.statusCode}).');
    }

    final decoded = img.decodeImage(response.bodyBytes);
    if (decoded == null) {
      throw Exception('تعذّر قراءة صيغة الصورة لتوليد المصغّرة.');
    }

    // لا نكبّر صورة أصغر أصلاً من maxWidth - نعيد ترميزها فقط بجودة مضغوطة.
    final resized = decoded.width > maxWidth ? img.copyResize(decoded, width: maxWidth) : decoded;
    final jpgBytes = Uint8List.fromList(img.encodeJpg(resized, quality: 80));

    if (_r2Enabled) {
      return _uploadToR2(bucket: bucket, bytes: jpgBytes, ext: 'jpg');
    }

    final path = '${_uuid.v4()}_thumb.jpg';
    await supabase.storage.from(bucket).uploadBinary(
      path,
      jpgBytes,
      fileOptions: const FileOptions(
        contentType: 'image/jpeg',
        upsert: true,
        cacheControl: '31536000',
      ),
    );
    return _publicUrl(bucket, path);
  }

  /// الرابط النهائي اللي يوصل للضيف - يفتح ملف الـ HTML الثابت مباشرة عبر
  /// Cloudflare Worker (invite.azzamah.com)، بدون أي تحميل لتطبيق فلاتر.
  /// هذا هو الرابط الوحيد اللي لازم يُعرض/يُرسل للضيوف من الآن (القسم ٦).
  static String guestUrlForSlug(String slug) => PublicEndpoints.guestUrlForSlug(slug);
  // الحذف
  static Future<void> deletePublicUrl(
      String publicUrl, {
        required String bucket,
      }) async {
    if (publicUrl.isEmpty) return;

    final uri = Uri.parse(publicUrl);

    // رابط R2 (media.azzamah.com/<bucket>/<name>) - يشتغل حتى لو المفتاح
    // _r2Enabled رجع false، عشان ما تتيتّم الملفات اللي انرفعت لـ R2.
    if (uri.host == _r2PublicDomain) {
      if (uri.pathSegments.length < 2) return;
      await _deleteFromR2(uri.pathSegments.first, uri.pathSegments.sublist(1).join('/'));
      return;
    }

    // رابط عبر الـCDN (cdn.azzamah.com/<bucket>/<path>) - المسار كامل بعد
    // اسم الباكت مباشرة، بدون segment "public" (خاص بصيغة رابط Supabase
    // المباشر فقط). لازم نميّز الحالتين وإلا الحذف يفشل بصمت لكل ملف
    // مرفوع بعد تفعيل الـCDN (المرحلة 3) - يترك ملفات يتيمة بالمخزن.
    if (_cdnEnabled && uri.host == _cdnDomain) {
      if (uri.pathSegments.length < 2) return;
      final path = uri.pathSegments.sublist(1).join('/');
      await supabase.storage.from(bucket).remove([path]);
      return;
    }

    final index = uri.pathSegments.indexOf('public');
    if (index == -1) return;

    final path = uri.pathSegments.sublist(index + 2).join('/');

    await supabase.storage.from(bucket).remove([path]);
  }

  /// امتدادات مسموحة وحجم أقصى (بالبايت) لكل bucket، لمنع رفع أي نوع/حجم ملف
  /// بلا قيود لمخزن عام (كان بلا أي تحقق سابقاً).
  static const Map<String, List<String>> _allowedExtensions = {
    'covers': ['jpg', 'jpeg', 'png', 'webp', 'gif'],
    'videos': ['mp4', 'mov', 'webm'],
    'audio': ['mp3', 'wav', 'm4a', 'aac', 'ogg'],
  };

  static const Map<String, int> _maxBytes = {
    'covers': 3 * 1024 * 1024, // 3MB
    'videos': 15 * 1024 * 1024, // 15MB
    'audio': 8 * 1024 * 1024, // 8MB
  };

  /// خرائط نوع المحتوى (Content-Type) الصريح لكل امتداد - بدونها Supabase
  /// يخزّن الملف بنوع عام (application/octet-stream) والمتصفح يعرض كود
  /// HTML كنص خام بدل ما "يشغّله" كصفحة فعلية.
  static const Map<String, String> _contentTypes = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'mp4': 'video/mp4',
    'mov': 'video/quicktime',
    'webm': 'video/webm',
    'mp3': 'audio/mpeg',
    'wav': 'audio/wav',
    'm4a': 'audio/mp4',
    'aac': 'audio/aac',
    'ogg': 'audio/ogg',
    'html': 'text/html; charset=utf-8',
  };

  static const Map<String, String> _bucketNamesAr = {
    'covers': 'الصورة',
    'videos': 'الفيديو',
    'audio': 'الملف الصوتي',
  };

  /// يفحص نوع الملف وحجمه لحظة اختياره (قبل الرفع الفعلي وقت النشر)، ويرجع
  /// رسالة عربية لو فيه مشكلة أو null لو الملف مقبول. الصور ما نفحص حجمها
  /// هنا لأنها تتصغّر تلقائياً قبل الرفع.
  static String? checkFile({required String bucket, required String fileName, required int sizeBytes, Uint8List? bytes}) {
    var ext = (fileName.contains('.') ? fileName.split('.').last : '').toLowerCase();
    // الصور: نعتمد على محتوى الملف مو اسمه (بعض الجوالات تعطي PNG باسم
    // ‎.jpg أو العكس، أو بدون امتداد)، والرفع يصلّح الامتداد تلقائياً.
    if (bucket == 'covers' && bytes != null) {
      final sniffed = sniffImageExt(bytes) ?? (_canDecodeImage(bytes) ? 'jpg' : null);
      if (sniffed != null) ext = sniffed;
    }
    final label = _bucketNamesAr[bucket] ?? 'الملف';
    final allowed = _allowedExtensions[bucket];
    if (allowed != null && !allowed.contains(ext)) {
      return 'نوع $label غير مدعوم. الأنواع المسموحة: ${allowed.join('، ')}';
    }
    if (bucket == 'covers') return null;
    final maxBytes = _maxBytes[bucket];
    if (maxBytes != null && sizeBytes > maxBytes) {
      final maxMb = (maxBytes / (1024 * 1024)).toStringAsFixed(0);
      return 'حجم $label أكبر من $maxMb ميقا. اختر ملفاً أصغر أو اضغطه أولاً.';
    }
    return null;
  }

  /// لو الخطأ رسالة عربية من هذا الملف (نوع أو حجم غير مسموح) نرجعها كما
  /// هي للمستخدم، وإلا null عشان يعرض المتصل رسالته العامة.
  static String? userMessage(Object error) {
    final text = error.toString().replaceFirst('Exception: ', '');
    final isOurs = text.startsWith('نوع الملف') || text.startsWith('حجم الملف');
    return isOurs ? text : null;
  }

  /// أطول ضلع للصورة بعد التصغير (بكسل). كان 1600، وهذا يخلّي صورة الغلاف
  /// الطولية عرضها حوالي 740 بكسل، والجوال بدقة 3x يعرضها على 1200 بكسل
  /// فتتمدّد وتطلع مغبّشة. 2560 يغطي شاشات الجوال الحالية بدون تمديد.
  static const int _maxImageSide = 2560;

  /// ما نعيد ترميز صورة أصغر من هذا الحجم وأقصر من [_maxImageSide]، عشان ما
  /// تنضغط مرتين وتخسر وضوحها.
  static const int _shrinkAboveBytes = 2 * 1024 * 1024;

  /// يصغّر الصورة لو كانت أكبر من [_maxImageSide] أو أكبر من 2 ميجا، ويرجع
  /// null لو ما تحتاج تصغير أو تعذّرت قراءتها (نرفعها كما هي وقتها).
  /// - JPG: يرجع JPG بجودة 88.
  /// - PNG أو WebP فيها شفافية: يرجع PNG عشان ما تضيع الشفافية.
  /// - PNG أو WebP بدون شفافية: يرجع JPG لأنه أصغر بكثير للصور.
  /// - GIF: ما نلمسه (ممكن يكون متحرك).
  static ({Uint8List bytes, String ext})? _shrinkImage(Uint8List bytes, String ext) {
    if (!const ['jpg', 'jpeg', 'png', 'webp'].contains(ext)) return null;
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return null;
      final longest = decoded.width > decoded.height ? decoded.width : decoded.height;
      if (longest <= _maxImageSide && bytes.length <= _shrinkAboveBytes) return null;

      // صور الجوال تحفظ الاتجاه في بيانات EXIF، فنطبّقه قبل التصغير وإلا
      // تطلع الصورة مقلوبة بعد إعادة الترميز.
      var image = img.bakeOrientation(decoded);
      if (longest > _maxImageSide) {
        image = image.width >= image.height
            ? img.copyResize(image, width: _maxImageSide, interpolation: img.Interpolation.cubic)
            : img.copyResize(image, height: _maxImageSide, interpolation: img.Interpolation.cubic);
      }

      final keepAlpha = ext != 'jpg' && ext != 'jpeg' && image.hasAlpha;
      final out = keepAlpha
          ? Uint8List.fromList(img.encodePng(image, level: 6))
          : Uint8List.fromList(img.encodeJpg(image, quality: 88));
      // لو الناتج ما صار أصغر (نادر)، نرفع الأصل
      if (out.length >= bytes.length) return null;
      return (bytes: out, ext: keepAlpha ? 'png' : 'jpg');
    } catch (_) {
      return null;
    }
  }

  /// نوع الصورة الحقيقي من أول بايتات الملف (jpg/png/gif/webp)، أو null.
  /// نفس الفحص اللي يسويه media-worker (looksLike)، فالامتداد اللي نرسله
  /// يطابق المحتوى دايماً وما يرجع خطأ 400.
  static String? sniffImageExt(Uint8List b) {
    bool at(int i, List<int> v) => b.length >= i + v.length && List.generate(v.length, (j) => b[i + j] == v[j]).every((x) => x);
    if (at(0, [0xff, 0xd8, 0xff])) return 'jpg';
    if (at(0, [0x89, 0x50, 0x4e, 0x47])) return 'png';
    if (at(0, 'GIF8'.codeUnits)) return 'gif';
    if (at(0, 'RIFF'.codeUnits) && at(8, 'WEBP'.codeUnits)) return 'webp';
    return null;
  }

  static bool _canDecodeImage(Uint8List bytes) {
    try {
      return img.decodeImage(bytes) != null;
    } catch (_) {
      return false;
    }
  }

  static Future<String> _upload({
    required String bucket,
    required Uint8List bytes,
    required String originalName,
  }) async {
    var ext = (originalName.contains('.') ? originalName.split('.').last : 'bin').toLowerCase();

    // الصور: الامتداد من المحتوى نفسه. صورة بصيغة ثانية يقدر يقراها (مثل BMP
    // أو TIFF) نحوّلها JPG بدل ما ننرفض.
    if (bucket == 'covers') {
      final sniffed = sniffImageExt(bytes);
      if (sniffed != null) {
        ext = sniffed;
      } else {
        try {
          final decoded = img.decodeImage(bytes);
          if (decoded != null) {
            bytes = Uint8List.fromList(img.encodeJpg(img.bakeOrientation(decoded), quality: 85));
            ext = 'jpg';
          }
        } catch (_) {}
      }
    }

    final allowed = _allowedExtensions[bucket];
    if (allowed != null && !allowed.contains(ext)) {
      throw Exception('نوع الملف غير مدعوم لهذا المخزن ($bucket). الأنواع المسموحة: ${allowed.join(', ')}');
    }

    // تصغير الصور قبل الرفع: صورة الجوال العادية 4 إلى 8 ميجا، وكانت
    // ترتفع بحجمها (imageQuality في image_picker ما يشتغل على الويب) ثم
    // تنرفض لأنها أكبر من حد 3 ميجا. نصغّرها لأطول ضلع 2560 بكسل بحد أقصى.
    if (bucket == 'covers') {
      final shrunk = _shrinkImage(bytes, ext);
      if (shrunk != null) {
        bytes = shrunk.bytes;
        ext = shrunk.ext;
      }
    }

    final maxBytes = _maxBytes[bucket];
    if (maxBytes != null && bytes.length > maxBytes) {
      final maxMb = (maxBytes / (1024 * 1024)).toStringAsFixed(0);
      throw Exception('حجم الملف أكبر من الحد المسموح ($maxMb ميجابايت) لهذا المخزن.');
    }

    if (_r2Enabled && _allowedExtensions.containsKey(bucket)) {
      return _uploadToR2(bucket: bucket, bytes: bytes, ext: ext);
    }

    final path = '${_uuid.v4()}.$ext';
    await supabase.storage.from(bucket).uploadBinary(
      path,
      bytes,
      // cacheControl بسنة كاملة (31536000 ثانية): كل ملف يترفع باسم UUID
      // فريد ولا يتغيّر محتواه أبداً بعد الرفع - فآمن تماماً نخلي المتصفح/
      // الـ CDN يكاشونه طويل بدل ما يعيدون تحميله بكل زيارة. هذا وحده
      // يغطي أغلب فجوة "التوفير المقدَّر من التخزين المؤقت" اللي رصدها
      // تقرير PageSpeed (~3.9 ميجابايت) - كانت الملفات تترفع بدون أي رأس
      // Cache-Control صريح فترجع لإعداد Supabase الافتراضي القصير.
      fileOptions: FileOptions(
        contentType: _contentTypes[ext],
        upsert: true,
        cacheControl: '31536000',
      ),
    );
    return _publicUrl(bucket, path);
  }
}