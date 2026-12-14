import 'dart:html' as html;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

int _nextVideoSurfaceId = 0;

/// A web video element that is sized by Flutter's layout rather than by a
/// transformed `video_player` platform view.
///
/// `video_player_web` creates the underlying `<video>` at its intrinsic pixel
/// dimensions and relies on CSS transforms when it is placed inside a
/// `FittedBox`. That is unreliable for Flutter web platform views. This
/// surface gives the platform view its final frame size and lets the browser
/// perform the cover crop with `object-fit`.
class WebVideoSurface extends StatefulWidget {
  final String path;
  final bool autoplay;
  final Duration startAt;

  const WebVideoSurface({
    super.key,
    required this.path,
    this.autoplay = false,
    this.startAt = Duration.zero,
  });

  @override
  State<WebVideoSurface> createState() => _WebVideoSurfaceState();
}

class _WebVideoSurfaceState extends State<WebVideoSurface> {
  late final String _viewType;
  late final html.VideoElement _video;
  bool _canPlay = false;

  @override
  void initState() {
    super.initState();
    _viewType = 'azzamah-video-surface-${_nextVideoSurfaceId++}';
    _video = html.VideoElement()
      ..src = widget.path
      ..autoplay = false
      ..controls = false
      ..muted = true
      ..loop = false
      ..setAttribute('playsinline', 'true')
      ..style.width = '100%'
      ..style.height = '100%'
      ..style.display = 'block'
      ..style.objectFit = 'cover'
      ..style.backgroundColor = 'black';

    _video.onCanPlay.listen((_) {
      _canPlay = true;
      _seekToStart();
      if (widget.autoplay) _play();
    });
    _video.onLoadedMetadata.listen((_) {
      _canPlay = true;
      _seekToStart();
      if (widget.autoplay) _play();
    });

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _video,
    );
  }

  @override
  void didUpdateWidget(covariant WebVideoSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _canPlay = false;
      _video
        ..pause()
        ..src = widget.path;
      _video.load();
    }
    if (oldWidget.startAt != widget.startAt) {
      _seekToStart();
    }
    if (!oldWidget.autoplay && widget.autoplay) {
      _play();
    } else if (oldWidget.autoplay && !widget.autoplay) {
      _video.pause();
    }
  }

  void _seekToStart() {
    if (!_canPlay) return;
    _video.currentTime = widget.startAt.inMilliseconds / 1000;
  }

  Future<void> _play() async {
    try {
      await _video.play();
    } catch (_) {
      // Muted playback is allowed by browsers after the reveal gesture. If a
      // browser still blocks it, the next user interaction can retry it.
    }
  }

  @override
  void dispose() {
    _video.pause();
    _video.src = '';
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}