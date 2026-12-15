import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

/// تصدير جدول كملف CSV يفتحه Excel بالعربي (نفس طريقة صفحة صاحب الدعوة
/// على الموقع): ترميز UTF-8 مع علامة BOM في أوله عشان Excel يقرأ العربي
/// صح، وحماية من الخلايا اللي تبدأ بـ = + - @ (Excel ممكن يعتبرها معادلة).
///
/// على الجوال يفتح قائمة المشاركة (حفظ في الملفات، واتساب، بريد...)،
/// وعلى المتصفح ينزل الملف مباشرة لو المتصفح ما يدعم المشاركة.
class CsvExport {
  CsvExport._();

  static String _cell(Object? value) {
    var s = value == null ? '' : value.toString();
    if (RegExp(r'^[=+\-@\t\r]').hasMatch(s)) s = "'$s";
    return '"${s.replaceAll('"', '""')}"';
  }

  /// يبني نص الملف (الصف الأول = العناوين).
  static Uint8List build(List<String> headers, List<List<Object?>> rows) {
    final lines = <String>[
      headers.map(_cell).join(','),
      for (final r in rows) r.map(_cell).join(','),
    ];
    return Uint8List.fromList(utf8.encode('﻿${lines.join('\r\n')}'));
  }

  /// اسم ملف آمن من عنوان الدعوة.
  static String fileName(String prefix, String? title) {
    final clean = (title ?? '').replaceAll(RegExp(r'[\\/:*?"<>|\n\r]+'), ' ').trim();
    final short = clean.length > 60 ? clean.substring(0, 60) : clean;
    return short.isEmpty ? '$prefix.csv' : '$prefix - $short.csv';
  }

  /// يشارك الملف أو ينزله. يرجع false ويعرض رسالة لو فشل.
  static Future<bool> share(
    BuildContext context, {
    required Uint8List bytes,
    required String fileName,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final box = context.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'text/csv', name: fileName)],
          fileNameOverrides: [fileName],
          downloadFallbackEnabled: true,
          sharePositionOrigin: box != null && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null,
        ),
      );
      return true;
    } catch (e) {
      debugPrint('csv export failed: $e');
      messenger?.showSnackBar(const SnackBar(content: Text('تعذّر تصدير الملف، حاول مرة ثانية')));
      return false;
    }
  }
}
