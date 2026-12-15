import 'package:flutter/material.dart';

/// Web-only video surface is replaced by a normal placeholder on other
/// platforms. Native platforms continue to use `video_player` directly.
class WebVideoSurface extends StatelessWidget {
  final String path;
  final bool autoplay;
  final Duration startAt;
  final bool muted;

  const WebVideoSurface({
    super.key,
    required this.path,
    this.autoplay = false,
    this.startAt = Duration.zero,
    this.muted = true,
  });

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(color: Colors.black);
  }
}