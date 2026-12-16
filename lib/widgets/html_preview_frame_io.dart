import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// نسخة الجوال: WebView يفتح الصفحة من ملف مؤقت بالجهاز - فالصور
/// والفيديو اللي لسه ما انرفعت (ملفات محلية) تنقرأ منه مباشرة.
///
/// كل تحديث يحمّل الصفحة الجديدة بطبقة مخفية فوق القديمة، وأول ما يكتمل
/// تحميلها تظهر وتنشال القديمة - عشان ما تومض المعاينة مع كل تعديل.
/// أي رابط خارجي (واتساب، الخريطة، التقويم) يفتح برّا التطبيق.
class HtmlPreviewFrame extends StatefulWidget {
  final String html;
  final double borderRadius;
  final ValueChanged<double>? onScroll;

  const HtmlPreviewFrame({super.key, required this.html, this.borderRadius = 0, this.onScroll});

  @override
  State<HtmlPreviewFrame> createState() => _HtmlPreviewFrameState();
}

class _Layer {
  final int id;
  final WebViewController controller;
  final File file;
  bool ready = false;
  _Layer(this.id, this.controller, this.file);
}

class _HtmlPreviewFrameState extends State<HtmlPreviewFrame> {
  final List<_Layer> _layers = [];
  int _nextId = 0;

  @override
  void initState() {
    super.initState();
    _load(widget.html);
  }

  @override
  void didUpdateWidget(covariant HtmlPreviewFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) _load(widget.html);
  }

  Future<void> _load(String source) async {
    final id = _nextId++;
    final dir = Directory('${(await getTemporaryDirectory()).path}/azzamah_preview');
    if (!await dir.exists()) await dir.create(recursive: true);
    final file = File('${dir.path}/preview_$id.html');
    await file.writeAsString(source, flush: true);
    if (!mounted) return;

    late final _Layer layer;
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel('AzPreview', onMessageReceived: (message) {
        final msg = message.message;
        if (!msg.startsWith('scroll:')) return;
        final y = double.tryParse(msg.substring(7));
        if (y != null && _layers.isNotEmpty && identical(_layers.last, layer)) {
          widget.onScroll?.call(y);
        }
      })
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) => _onReady(layer),
        onNavigationRequest: (request) {
          final url = request.url;
          if (url.startsWith('file://') || url == 'about:blank') return NavigationDecision.navigate;
          final uri = Uri.tryParse(url);
          if (uri != null) launchUrl(uri, mode: LaunchMode.externalApplication);
          return NavigationDecision.prevent;
        },
      ));
    layer = _Layer(id, controller, file);
    setState(() => _layers.add(layer));
    await controller.loadFile(file.path);
  }

  void _onReady(_Layer layer) {
    if (!mounted || layer.ready) return;
    final index = _layers.indexOf(layer);
    if (index < 0) return;
    setState(() {
      layer.ready = true;
      // كل طبقة أقدم من هذي تنشال (الأحدث منها تبقى لحد ما تجهز).
      final older = _layers.sublist(0, index);
      _layers.removeRange(0, index);
      for (final old in older) {
        _deleteQuietly(old.file);
      }
    });
  }

  void _deleteQuietly(File file) {
    file.delete().catchError((_) => file);
  }

  @override
  void dispose() {
    for (final layer in _layers) {
      _deleteQuietly(layer.file);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final layer in _layers)
            IgnorePointer(
              key: ValueKey(layer.id),
              ignoring: !layer.ready,
              child: Opacity(
                opacity: layer.ready ? 1 : 0,
                // الصفحة تاخذ السحب كله (فوق/تحت/يمين/يسار) حتى لو كانت
                // داخل شاشة فيها سكرول، عشان الضيف/صاحب الدعوة يتصفحها بحرية.
                child: WebViewWidget(
                  controller: layer.controller,
                  gestureRecognizers: {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())},
                ),
              ),
            ),
        ],
      ),
    );
  }
}
