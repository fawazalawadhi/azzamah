import 'dart:async';
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

int _nextFrameId = 0;

/// نسخة الويب: iframe بنفس أصل التطبيق (srcdoc) - فروابط blob: للملفات
/// اللي لسه ما انرفعت تشتغل داخله مباشرة.
///
/// كل تحديث يحمّل الصفحة الجديدة بإطار مخفي، وأول ما يكتمل تحميله يظهر
/// ويُحذف القديم - عشان ما يومض الإطار أبيض مع كل تعديل.
class HtmlPreviewFrame extends StatefulWidget {
  final String html;
  final double borderRadius;
  final ValueChanged<double>? onScroll;

  const HtmlPreviewFrame({super.key, required this.html, this.borderRadius = 0, this.onScroll});

  @override
  State<HtmlPreviewFrame> createState() => _HtmlPreviewFrameState();
}

class _HtmlPreviewFrameState extends State<HtmlPreviewFrame> {
  late final String _viewType;
  late final html.DivElement _host;
  html.IFrameElement? _latest;
  StreamSubscription<html.MessageEvent>? _messages;

  @override
  void initState() {
    super.initState();
    _viewType = 'azzamah-html-preview-${_nextFrameId++}';
    _host = html.DivElement()
      ..style.position = 'relative'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.overflow = 'hidden'
      ..style.borderRadius = '${widget.borderRadius}px';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) => _host);
    _messages = html.window.onMessage.listen(_onMessage);
    _load(widget.html);
  }

  void _onMessage(html.MessageEvent event) {
    final data = event.data;
    if (data is! Map) return;
    final msg = data['azPreview'];
    if (msg is! String || !msg.startsWith('scroll:')) return;
    final y = double.tryParse(msg.substring(7));
    if (y != null) widget.onScroll?.call(y);
  }

  void _load(String source) {
    final frame = html.IFrameElement()
      ..style.position = 'absolute'
      ..style.top = '0'
      ..style.left = '0'
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.border = '0'
      ..style.visibility = 'hidden'
      ..setAttribute('allow', 'autoplay; clipboard-write')
      ..setAttribute('title', 'معاينة الدعوة');
    _latest = frame;
    frame.onLoad.first.then((_) {
      if (!mounted || _latest != frame) {
        frame.remove();
        return;
      }
      frame.style.visibility = 'visible';
      for (final child in List<html.Element>.from(_host.children)) {
        if (child != frame) child.remove();
      }
    });
    frame.srcdoc = source;
    _host.append(frame);
  }

  @override
  void didUpdateWidget(covariant HtmlPreviewFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) _load(widget.html);
    if (oldWidget.borderRadius != widget.borderRadius) {
      _host.style.borderRadius = '${widget.borderRadius}px';
    }
  }

  @override
  void dispose() {
    _messages?.cancel();
    for (final child in List<html.Element>.from(_host.children)) {
      child.remove();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _viewType);
}
