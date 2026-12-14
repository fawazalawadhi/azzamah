import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// نسخة محلية من ضيف واحد بجهاز الحارس - تُستخدم لما ينقطع النت
/// وقت استقبال الضيوف (بند 6.1 من الخطة).
class GuardGuestSnapshot {
  final String checkinToken;
  final String guestName;
  final int allowedCount;
  int remainingCount; // يتغيّر محلياً بعمليات أوفلاين لحد ما تتزامن

  GuardGuestSnapshot({
    required this.checkinToken,
    required this.guestName,
    required this.allowedCount,
    required this.remainingCount,
  });

  factory GuardGuestSnapshot.fromJson(Map<String, dynamic> j) => GuardGuestSnapshot(
        checkinToken: j['checkin_token'] as String,
        guestName: j['guest_name'] as String,
        allowedCount: j['allowed_count'] as int,
        remainingCount: j['remaining_count'] as int,
      );

  Map<String, dynamic> toJson() => {
        'checkin_token': checkinToken,
        'guest_name': guestName,
        'allowed_count': allowedCount,
        'remaining_count': remainingCount,
      };
}

/// عملية تسجيل دخول صارت وهي أوفلاين، لسا ما اتزامنت مع الخادم.
class PendingCheckin {
  final String checkinToken;
  final int enteringNow;
  final DateTime capturedAt;
  /// لو صار تعارض وقت المزامنة (نفس الباركود دخل من جهاز ثاني بنفس
  /// الفترة) نحطه هنا بدل ما نحذفه بصمت - يحتاج مراجعة يدوية.
  bool needsReview;
  String? reviewReason;

  PendingCheckin({
    required this.checkinToken,
    required this.enteringNow,
    required this.capturedAt,
    this.needsReview = false,
    this.reviewReason,
  });

  factory PendingCheckin.fromJson(Map<String, dynamic> j) => PendingCheckin(
        checkinToken: j['checkin_token'] as String,
        enteringNow: j['entering_now'] as int,
        capturedAt: DateTime.parse(j['captured_at'] as String),
        needsReview: j['needs_review'] as bool? ?? false,
        reviewReason: j['review_reason'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'checkin_token': checkinToken,
        'entering_now': enteringNow,
        'captured_at': capturedAt.toIso8601String(),
        'needs_review': needsReview,
        'review_reason': reviewReason,
      };
}

/// يخزّن نسخة قائمة الضيوف + طابور عمليات الدخول اللي صارت أوفلاين،
/// كل شي مربوط برمز الحارس (guardCode) عشان لو نفس الجهاز استخدمناه
/// لأكثر من دعوة ما تختلط البيانات.
class GuardOfflineCache {
  final String guardCode;
  GuardOfflineCache(this.guardCode);

  String get _snapshotKey => 'guard_snapshot_$guardCode';
  String get _pendingKey => 'guard_pending_$guardCode';

  Future<void> saveSnapshot(List<GuardGuestSnapshot> guests) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(guests.map((g) => g.toJson()).toList());
    await prefs.setString(_snapshotKey, raw);
  }

  Future<List<GuardGuestSnapshot>> loadSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_snapshotKey);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List;
    return list.map((e) => GuardGuestSnapshot.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<DateTime?> lastSnapshotTime() async {
    final prefs = await SharedPreferences.getInstance();
    final ts = prefs.getString('${_snapshotKey}_at');
    return ts == null ? null : DateTime.tryParse(ts);
  }

  Future<void> _touchSnapshotTime() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_snapshotKey}_at', DateTime.now().toIso8601String());
  }

  /// يحدّث/يضيف ضيف واحد بالنسخة المحلية (يُستخدم لما نجيب رد صحيح
  /// من السيرفر وإحنا أونلاين، عشان النسخة المحلية تضل محدّثة).
  Future<void> upsertGuest(GuardGuestSnapshot guest) async {
    final guests = await loadSnapshot();
    final idx = guests.indexWhere((g) => g.checkinToken == guest.checkinToken);
    if (idx >= 0) {
      guests[idx] = guest;
    } else {
      guests.add(guest);
    }
    await saveSnapshot(guests);
  }

  Future<void> replaceSnapshot(List<GuardGuestSnapshot> guests) async {
    await saveSnapshot(guests);
    await _touchSnapshotTime();
  }

  Future<List<PendingCheckin>> loadPending() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_pendingKey);
    if (raw == null) return [];
    final list = jsonDecode(raw) as List;
    return list.map((e) => PendingCheckin.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> savePending(List<PendingCheckin> pending) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = jsonEncode(pending.map((p) => p.toJson()).toList());
    await prefs.setString(_pendingKey, raw);
  }

  Future<void> addPending(PendingCheckin item) async {
    final pending = await loadPending();
    pending.add(item);
    await savePending(pending);
  }

  int _pendingConsumedFor(List<PendingCheckin> pending, String token) {
    return pending
        .where((p) => p.checkinToken == token && !p.needsReview)
        .fold(0, (sum, p) => sum + p.enteringNow);
  }

  /// يعطيك بيانات ضيف من النسخة المحلية، مع طرح أي عمليات دخول
  /// معلّقة (لسا ما اتزامنت) من رصيده المتبقي.
  Future<GuardGuestSnapshot?> lookupWithPending(String token) async {
    final guests = await loadSnapshot();
    GuardGuestSnapshot? guest;
    for (final g in guests) {
      if (g.checkinToken == token) {
        guest = g;
        break;
      }
    }
    if (guest == null) return null;

    final pending = await loadPending();
    final consumed = _pendingConsumedFor(pending, token);
    return GuardGuestSnapshot(
      checkinToken: guest.checkinToken,
      guestName: guest.guestName,
      allowedCount: guest.allowedCount,
      remainingCount: guest.remainingCount - consumed,
    );
  }

  Future<int> pendingCount() async => (await loadPending()).where((p) => !p.needsReview).length;

  Future<int> reviewCount() async => (await loadPending()).where((p) => p.needsReview).length;

  Future<void> clearGuardCodeData() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_snapshotKey);
    await prefs.remove('${_snapshotKey}_at');
    await prefs.remove(_pendingKey);
  }
}
