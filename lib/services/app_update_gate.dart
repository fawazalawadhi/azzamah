// lib/services/app_update_gate.dart
//
// شاشة "حدّث التطبيق" لنسخة الأندرويد (APK) فقط.
// - على الويب ما تسوي أي شي (ترجع الشاشة كما هي).
// - تقرأ جدول public.app_config من Supabase مرة وحدة عند فتح التطبيق.
// - لو رقم بناء التطبيق (الرقم بعد + في pubspec.yaml) أقل من android_min_build:
//   تغطي التطبيق بشاشة إجبارية فيها زر التحميل.
// - لو أقل من android_latest_build: شريط صغير تحت "فيه نسخة أحدث" يقدر يقفله.
// - لو فشل الاتصال أو الجدول مو موجود: التطبيق يكمل عادي (ما نقفل على أحد بسبب النت).

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'supabase_config.dart';

class AppUpdateGate extends StatefulWidget {
  final Widget child;
  const AppUpdateGate({super.key, required this.child});

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _UpdateInfo {
  final bool forced;
  final bool available;
  final String? url;
  final String? message;
  const _UpdateInfo({
    required this.forced,
    required this.available,
    this.url,
    this.message,
  });
}

class _AppUpdateGateState extends State<AppUpdateGate> {
  _UpdateInfo? _info;
  bool _bannerDismissed = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _check();
    }
  }

  Future<void> _check() async {
    try {
      final pkg = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(pkg.buildNumber) ?? 0;

      final row = await supabase
          .from('app_config')
          .select(
              'android_min_build, android_latest_build, android_download_url, update_message')
          .eq('id', 1)
          .maybeSingle()
          .timeout(const Duration(seconds: 6));
      if (row == null) return;

      final minBuild = (row['android_min_build'] as num?)?.toInt() ?? 0;
      final latestBuild = (row['android_latest_build'] as num?)?.toInt() ?? 0;
      final url = row['android_download_url'] as String?;
      final message = row['update_message'] as String?;

      if (!mounted) return;
      setState(() {
        _info = _UpdateInfo(
          forced: currentBuild < minBuild,
          available: currentBuild < latestBuild,
          url: url,
          message: message,
        );
      });
    } catch (_) {
      // فشل الاتصال/المهلة/الجدول غير موجود: نخلي التطبيق يشتغل عادي.
    }
  }

  Future<void> _openDownload() async {
    final url = _info?.url;
    if (url == null || !url.startsWith('https://')) return;
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final showForced = info != null && info.forced;
    final showBanner =
        info != null && !info.forced && info.available && !_bannerDismissed;

    // التطبيق دايماً أول عنصر في الـ Stack عشان ما يضيع مكان المستخدم
    // داخل التطبيق لما يظهر الشريط أو يختفي.
    return Stack(
      children: [
        widget.child,
        if (showBanner)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              child: _UpdateBanner(
                message: info!.message,
                canDownload: info.url != null,
                onUpdate: _openDownload,
                onDismiss: () => setState(() => _bannerDismissed = true),
              ),
            ),
          ),
        if (showForced)
          Positioned.fill(
            child: _ForcedUpdateScreen(
              message: info!.message,
              canDownload: info.url != null,
              onUpdate: _openDownload,
            ),
          ),
      ],
    );
  }
}

class _ForcedUpdateScreen extends StatelessWidget {
  final String? message;
  final bool canDownload;
  final VoidCallback onUpdate;
  const _ForcedUpdateScreen({
    required this.message,
    required this.canDownload,
    required this.onUpdate,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.system_update_rounded,
                    size: 72, color: theme.colorScheme.primary),
                const SizedBox(height: 20),
                Text(
                  'حدّث تطبيق عزّامة',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Text(
                  (message != null && message!.trim().isNotEmpty)
                      ? message!
                      : 'هذي النسخة قديمة وما تشتغل بعد الآن. حمّل النسخة الجديدة عشان تكمل.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 28),
                if (canDownload)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: onUpdate,
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('تحميل النسخة الجديدة'),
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

class _UpdateBanner extends StatelessWidget {
  final String? message;
  final bool canDownload;
  final VoidCallback onUpdate;
  final VoidCallback onDismiss;
  const _UpdateBanner({
    required this.message,
    required this.canDownload,
    required this.onUpdate,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(14),
        color: theme.colorScheme.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
          child: Row(
            children: [
              Icon(Icons.system_update_rounded,
                  color: theme.colorScheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  (message != null && message!.trim().isNotEmpty)
                      ? message!
                      : 'فيه نسخة أحدث من التطبيق',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              if (canDownload)
                TextButton(onPressed: onUpdate, child: const Text('تحديث')),
              IconButton(
                onPressed: onDismiss,
                // بدون tooltip: الشريط فوق طبقة التنقل، والضغط المطوّل على
                // زر فيه tooltip هنا يطيّح التطبيق (ما فيه Overlay).
                icon: const Icon(Icons.close_rounded, semanticLabel: 'لاحقاً'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
