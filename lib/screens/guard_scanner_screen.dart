import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../services/supabase_config.dart';
import '../services/guard_offline_cache.dart';
import '../theme/app_theme.dart';

/// شاشة الماسح اللي يستخدمها الحارس عند الباب. مخصصة لهذي الدعوة بس
/// (مربوطة بالرمز السري اللي دخل فيه). لكل باركود يصوّره:
/// 1) نظرة سريعة بدون خصم (guard_peek_ticket) تعرض الاسم + العدد المتبقي
/// 2) الحارس يعدّل عدد الداخلين فعلياً الآن (تنازلياً بس، لا يمكن تجاوز المتبقي)
/// 3) تأكيد -> يخصم فعلياً من الرصيد (guard_checkin) ويسجّل كدخول
///
/// 🆕 دعم أوفلاين (بند 6.1 بالخطة): لو الاتصال بالسيرفر فشل أو تأخر،
/// نرجع لنسخة محلية من قائمة الضيوف (مُحمّلة مسبقاً قبل الحفل عبر
/// GuardEntryScreen) ونسجّل عملية الدخول بطابور محلي يتزامن تلقائياً
/// أول ما يرجع النت. راجع GuardOfflineCache للتفاصيل.
class GuardScannerScreen extends StatefulWidget {
  final String guardCode;
  const GuardScannerScreen({super.key, required this.guardCode});

  @override
  State<GuardScannerScreen> createState() => _GuardScannerScreenState();
}

enum _PanelState { scanning, loading, result, confirming, done }

// أي استدعاء سيرفر يتأخر أكثر من هذي المدة نعتبره فاشلاً وننتقل للنسخة
// المحلية بدل ما نخلي الحارس واقف يستنى قدام طابور الضيوف
const _kNetworkTimeout = Duration(seconds: 5);

class _GuardScannerScreenState extends State<GuardScannerScreen> {
  final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  late final GuardOfflineCache _offlineCache;

  _PanelState _state = _PanelState.scanning;
  String? _lastToken;

  // بيانات نتيجة النظرة الأخيرة
  String? _guestName;
  int? _allowedCount;
  int? _remainingCount;
  int _enteringNow = 0;
  String? _errorMessage;

  // true لو آخر نظرة/تأكيد صار عن طريق النسخة المحلية لا السيرفر مباشرة
  bool _lastActionWasOffline = false;

  int _pendingCount = 0;
  int _reviewCount = 0;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _offlineCache = GuardOfflineCache(widget.guardCode);
    _refreshQueueCounts();
    // مزامنة استباقية عند فتح الشاشة، لو فيه عمليات معلّقة من قبل
    _trySync(silent: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _refreshQueueCounts() async {
    final pending = await _offlineCache.pendingCount();
    final review = await _offlineCache.reviewCount();
    if (!mounted) return;
    setState(() { _pendingCount = pending; _reviewCount = review; });
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_state != _PanelState.scanning) return;
    final token = capture.barcodes.isNotEmpty ? capture.barcodes.first.rawValue : null;
    if (token == null || token.isEmpty || token == _lastToken && _state != _PanelState.scanning) return;

    setState(() { _state = _PanelState.loading; _lastToken = token; _errorMessage = null; });

    try {
      final rows = await supabase.rpc('guard_peek_ticket', params: {
        'p_guard_code': widget.guardCode,
        'p_checkin_token': token,
      }).timeout(_kNetworkTimeout) as List;

      if (!mounted) return;

      if (rows.isEmpty) {
        setState(() { _state = _PanelState.result; _errorMessage = 'باركود غير معروف'; });
        return;
      }

      final row = rows.first as Map<String, dynamic>;
      final status = row['status'] as String;

      if (status == 'invalid_guard_code') {
        setState(() { _state = _PanelState.result; _errorMessage = 'انتهت صلاحية جلستك، أعد فتح الرابط'; });
        return;
      }
      if (status == 'invalid_ticket') {
        setState(() { _state = _PanelState.result; _errorMessage = 'هذا الباركود غير صالح لهذي الدعوة'; });
        return;
      }
      if (status == 'already_used') {
        setState(() {
          _state = _PanelState.result;
          _guestName = row['guest_name'] as String?;
          _errorMessage = 'تم استخدام هذا الباركود مسبقاً بالكامل';
          _lastActionWasOffline = false;
        });
        return;
      }

      // status == ok -- عندنا اتصال فعلي، نحدّث النسخة المحلية بالمناسبة
      // عشان تضل جاهزة لو انقطع النت بعدها بلحظات
      final allowed = row['allowed_count'] as int;
      final remaining = row['remaining_count'] as int;
      final name = row['guest_name'] as String;
      unawaited(_offlineCache.upsertGuest(GuardGuestSnapshot(
        checkinToken: token,
        guestName: name,
        allowedCount: allowed,
        remainingCount: remaining,
      )));

      setState(() {
        _state = _PanelState.result;
        _guestName = name;
        _allowedCount = allowed;
        _remainingCount = remaining;
        _enteringNow = remaining;
        _errorMessage = null;
        _lastActionWasOffline = false;
      });
    } catch (_) {
      // فشل الاتصال أو انتهت المهلة -> نرجع للنسخة المحلية
      if (!mounted) return;
      await _offlinePeek(token);
    }
  }

  Future<void> _offlinePeek(String token) async {
    final local = await _offlineCache.lookupWithPending(token);
    if (!mounted) return;

    if (local == null) {
      setState(() {
        _state = _PanelState.result;
        _errorMessage = 'ما فيه اتصال، وهذا الباركود مو موجود بالنسخة المحلية المحمّلة مسبقاً';
        _lastActionWasOffline = true;
      });
      return;
    }

    if (local.remainingCount <= 0) {
      setState(() {
        _state = _PanelState.result;
        _guestName = local.guestName;
        _errorMessage = 'تم استخدام هذا الباركود مسبقاً (حسب آخر نسخة محلية)';
        _lastActionWasOffline = true;
      });
      return;
    }

    setState(() {
      _state = _PanelState.result;
      _guestName = local.guestName;
      _allowedCount = local.allowedCount;
      _remainingCount = local.remainingCount;
      _enteringNow = local.remainingCount;
      _errorMessage = null;
      _lastActionWasOffline = true;
    });
  }

  Future<void> _confirmCheckin() async {
    if (_lastToken == null || _enteringNow <= 0) return;
    setState(() => _state = _PanelState.confirming);

    if (_lastActionWasOffline) {
      // ما فيه نت أصلاً حسب آخر نظرة - نسجّل العملية محلياً مباشرة
      await _confirmOffline();
      return;
    }

    try {
      final rows = await supabase.rpc('guard_checkin', params: {
        'p_guard_code': widget.guardCode,
        'p_checkin_token': _lastToken,
        'p_entering_now': _enteringNow,
      }).timeout(_kNetworkTimeout) as List;

      if (!mounted) return;

      final row = rows.isNotEmpty ? rows.first as Map<String, dynamic> : null;
      final status = row?['status'] as String?;

      if (status != 'ok') {
        // شخص ثاني سجّل دخول لنفس الباركود قبلنا بأجزاء من الثانية
        setState(() {
          _state = _PanelState.result;
          _errorMessage = status == 'already_used'
              ? 'تم استخدام هذا الباركود للتو من جهاز آخر'
              : 'تعذّر تأكيد الدخول، حاول مرة أخرى';
        });
        return;
      }

      final remainingAfter = row?['remaining_after'] as int?;
      if (remainingAfter != null && _guestName != null && _allowedCount != null) {
        unawaited(_offlineCache.upsertGuest(GuardGuestSnapshot(
          checkinToken: _lastToken!,
          guestName: _guestName!,
          allowedCount: _allowedCount!,
          remainingCount: remainingAfter,
        )));
      }

      setState(() { _state = _PanelState.done; _lastActionWasOffline = false; });
    } catch (_) {
      // كان أونلاين وقت النظرة، لكن النت قطع فجأة وقت التأكيد بالذات.
      // ما نخسر العملية - نسجّلها أوفلاين بدل ما نفشل بالكامل.
      if (!mounted) return;
      await _confirmOffline();
    }
  }

  Future<void> _confirmOffline() async {
    await _offlineCache.addPending(PendingCheckin(
      checkinToken: _lastToken!,
      enteringNow: _enteringNow,
      capturedAt: DateTime.now(),
    ));
    if (!mounted) return;
    await _refreshQueueCounts();
    setState(() { _state = _PanelState.done; _lastActionWasOffline = true; });
  }

  /// يحاول يزامن كل العمليات المعلّقة مع السيرفر بالترتيب. لو صار
  /// تعارض حقيقي (نفس الباركود دخل من جهاز ثاني وقت الانقطاع) نحطه
  /// بقائمة "يحتاج مراجعة" بدل ما نتجاهله بصمت - قرار أمني، مو تجميلي.
  Future<void> _trySync({bool silent = false}) async {
    final pending = await _offlineCache.loadPending();
    final toSync = pending.where((p) => !p.needsReview).toList();
    if (toSync.isEmpty) {
      if (!silent) await _refreshQueueCounts();
      return;
    }

    if (!silent && mounted) setState(() => _syncing = true);

    final stillPending = <PendingCheckin>[
      ...pending.where((p) => p.needsReview),
    ];

    for (final item in toSync) {
      try {
        final rows = await supabase.rpc('guard_checkin', params: {
          'p_guard_code': widget.guardCode,
          'p_checkin_token': item.checkinToken,
          'p_entering_now': item.enteringNow,
        }).timeout(_kNetworkTimeout) as List;

        final row = rows.isNotEmpty ? rows.first as Map<String, dynamic> : null;
        final status = row?['status'] as String?;

        if (status == 'ok') {
          final remainingAfter = row?['remaining_after'] as int?;
          final guestName = row?['guest_name'] as String?;
          final allowed = row?['allowed_count'] as int?;
          if (remainingAfter != null && guestName != null && allowed != null) {
            await _offlineCache.upsertGuest(GuardGuestSnapshot(
              checkinToken: item.checkinToken,
              guestName: guestName,
              allowedCount: allowed,
              remainingCount: remainingAfter,
            ));
          }
          // اتزامنت بنجاح -> ما نضيفها لقائمة stillPending
        } else {
          // تعارض حقيقي: نفس الباركود تسجّل عليه دخول أكثر مما يسمح
          // بينهم فعلياً (على الأغلب جهاز ثاني سجّله وهو أوفلاين برضه)
          item.needsReview = true;
          item.reviewReason = status == 'already_used'
              ? 'صار عليه تسجيل دخول من مصدر ثاني وقت الانقطاع'
              : 'العدد يتجاوز المتبقي الفعلي بالسيرفر - يحتاج مراجعة يدوية';
          stillPending.add(item);
        }
      } catch (_) {
        // لسا ما فيه نت - نوقف المزامنة هنا ونكمل باقي الطابور لاحقاً
        stillPending.add(item);
        final remainingIndex = toSync.indexOf(item) + 1;
        stillPending.addAll(toSync.sublist(remainingIndex));
        break;
      }
    }

    await _offlineCache.savePending(stillPending);
    if (!mounted) return;
    if (!silent) setState(() => _syncing = false);
    await _refreshQueueCounts();
  }

  void _resumeScanning() {
    setState(() {
      _state = _PanelState.scanning;
      _lastToken = null;
      _guestName = null;
      _allowedCount = null;
      _remainingCount = null;
      _enteringNow = 0;
      _errorMessage = null;
      _lastActionWasOffline = false;
    });
    // فرصة كل ما رجع الحارس يمسح ضيف جديد نحاول نزامن الطابور بهدوء
    unawaited(_trySync(silent: true));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('بوابة الحضور'),
        actions: [
          if (_pendingCount > 0 || _reviewCount > 0)
            IconButton(
              icon: _syncing
                  ? const SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Badge(
                      label: Text('$_pendingCount'),
                      isLabelVisible: _pendingCount > 0,
                      child: const Icon(Icons.sync),
                    ),
              tooltip: 'مزامنة العمليات المعلّقة',
              onPressed: _syncing ? null : () => _trySync(),
            ),
          IconButton(
            icon: const Icon(Icons.flash_on),
            onPressed: () => _controller.toggleTorch(),
            tooltip: 'الفلاش',
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
          // إطار توجيه بصري بسيط لمكان الباركود
          IgnorePointer(
            child: Center(
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white70, width: 2),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
          if (_pendingCount > 0 || _reviewCount > 0)
            Positioned(
              top: 0, left: 0, right: 0,
              child: _QueueBanner(pendingCount: _pendingCount, reviewCount: _reviewCount),
            ),
          if (_state == _PanelState.loading)
            const Positioned(
              top: 24, left: 0, right: 0,
              child: Center(child: CircularProgressIndicator(color: Colors.white)),
            ),
          if (_state == _PanelState.result || _state == _PanelState.confirming || _state == _PanelState.done)
            Positioned(
              left: 0, right: 0, bottom: 0,
              child: _ResultPanel(
                guestName: _guestName,
                allowedCount: _allowedCount,
                remainingCount: _remainingCount,
                enteringNow: _enteringNow,
                errorMessage: _errorMessage,
                confirming: _state == _PanelState.confirming,
                done: _state == _PanelState.done,
                isOffline: _lastActionWasOffline,
                onDecrease: _enteringNow > 0 ? () => setState(() => _enteringNow--) : null,
                onIncrease: (_remainingCount != null && _enteringNow < _remainingCount!)
                    ? () => setState(() => _enteringNow++)
                    : null,
                onConfirm: _enteringNow > 0 ? _confirmCheckin : null,
                onDismiss: _resumeScanning,
              ),
            ),
        ],
      ),
    );
  }
}

class _QueueBanner extends StatelessWidget {
  final int pendingCount;
  final int reviewCount;
  const _QueueBanner({required this.pendingCount, required this.reviewCount});

  @override
  Widget build(BuildContext context) {
    final hasReview = reviewCount > 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
      color: hasReview ? AppColors.danger : AppColors.warning,
      child: Text(
        hasReview
            ? '⚠ $reviewCount عملية تحتاج مراجعة يدوية (تعارض بعد انقطاع النت)'
            : '⏳ $pendingCount عملية دخول مسجّلة محلياً، بانتظار المزامنة مع السيرفر',
        textAlign: TextAlign.center,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
      ),
    );
  }
}

class _ResultPanel extends StatelessWidget {
  final String? guestName;
  final int? allowedCount;
  final int? remainingCount;
  final int enteringNow;
  final String? errorMessage;
  final bool confirming;
  final bool done;
  final bool isOffline;
  final VoidCallback? onDecrease;
  final VoidCallback? onIncrease;
  final VoidCallback? onConfirm;
  final VoidCallback onDismiss;

  const _ResultPanel({
    required this.guestName,
    required this.allowedCount,
    required this.remainingCount,
    required this.enteringNow,
    required this.errorMessage,
    required this.confirming,
    required this.done,
    required this.isOffline,
    required this.onDecrease,
    required this.onIncrease,
    required this.onConfirm,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final hasTicketInfo = errorMessage == null && guestName != null;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isOffline)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text(
                '📴 بدون اتصال — تم الاعتماد على النسخة المحلية، وسيتزامن تلقائياً لاحقاً',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.ink),
              ),
            ),
          if (done) ...[
            Icon(Icons.check_circle, color: isOffline ? AppColors.warning : AppColors.success, size: 48),
            const SizedBox(height: 8),
            Text(
              '${guestName ?? ''} — تم الدخول ✓',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onDismiss, child: const Text('مسح التالي')),
          ] else if (!hasTicketInfo) ...[
            Row(
              children: [
                const Icon(Icons.error_outline, color: AppColors.danger, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    errorMessage ?? (guestName != null ? '$guestName — $errorMessage' : 'خطأ غير معروف'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            if (guestName != null) ...[
              const SizedBox(height: 4),
              Text('الضيف: $guestName', style: const TextStyle(color: AppColors.textMuted)),
            ],
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onDismiss, child: const Text('مسح التالي')),
          ] else ...[
            Text(guestName!, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
            const SizedBox(height: 4),
            Text('الحد الأقصى: $allowedCount — المتبقي: $remainingCount', style: const TextStyle(color: AppColors.textMuted), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            const Text('كم عدد الداخلين الآن؟', textAlign: TextAlign.center, style: TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(iconSize: 32, icon: const Icon(Icons.remove_circle_outline), onPressed: onDecrease),
                SizedBox(
                  width: 60,
                  child: Text('$enteringNow', textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold)),
                ),
                IconButton(iconSize: 32, icon: const Icon(Icons.add_circle_outline), onPressed: onIncrease),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: confirming ? null : onDismiss, child: const Text('إلغاء')),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: confirming ? null : onConfirm,
                    child: confirming
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Text('تأكيد الدخول'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
