import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// إذن الكاميرا داخل التطبيق (أندرويد). صفحة الدعوة تفتح داخل WebView،
/// وكاميرا الفلتر فيها ما تشتغل إلا إذا التطبيق نفسه أخذ الإذن من المستخدم.
/// القناة مكتوبة بـ MainActivity.kt.
class CameraPermission {
  static const _channel = MethodChannel('azzamah/camera');

  static bool get _android => !kIsWeb && Platform.isAndroid;

  /// granted / denied (ينفع نسأل) / blocked (رفض نهائي: من الإعدادات بس).
  static Future<String> status() async {
    if (!_android) return 'granted';
    try {
      return await _channel.invokeMethod<String>('status') ?? 'denied';
    } catch (_) {
      return 'denied';
    }
  }

  static Future<String> request() async {
    if (!_android) return 'granted';
    try {
      return await _channel.invokeMethod<String>('request') ?? 'denied';
    } catch (_) {
      return 'denied';
    }
  }

  static Future<void> openSettings() async {
    if (!_android) return;
    try {
      await _channel.invokeMethod('settings');
    } catch (_) {}
  }

  /// يشرح ليش نحتاج الكاميرا، ثم يسأل أندرويد. يرجّع true لو صار مسموح.
  static Future<bool> ensure(BuildContext context) async {
    var current = await status();
    if (current == 'granted') return true;
    if (!context.mounted) return false;
    if (current == 'blocked') {
      await _blockedDialog(context);
      return false;
    }
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.photo_camera_outlined),
        title: const Text('نحتاج الكاميرا'),
        content: const Text(
          'الكاميرا عشان تصوّر صورتك بإطار الدعوة.\nالصورة تبقى بجوالك بس، ما ننرفعها ولا نحفظها عندنا.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('مو الحين')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('متابعة')),
        ],
      ),
    );
    if (go != true) return false;
    current = await request();
    if (current == 'granted') return true;
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: const Text('ما سمحت للكاميرا. تقدر تسمح لها من إعدادات الجوال، أو تختار صورة من الاستوديو.'),
          action: current == 'blocked' ? SnackBarAction(label: 'الإعدادات', onPressed: openSettings) : null,
        ),
      );
    }
    return false;
  }

  static Future<void> _blockedDialog(BuildContext context) async {
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.no_photography_outlined),
        title: const Text('الكاميرا مقفلة للتطبيق'),
        content: const Text(
          'رفضت إذن الكاميرا قبل. افتح إعدادات التطبيق > الأذونات > الكاميرا واسمح لها، أو اختر صورة من الاستوديو.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إغلاق')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('فتح الإعدادات')),
        ],
      ),
    );
    if (open == true) await openSettings();
  }
}
