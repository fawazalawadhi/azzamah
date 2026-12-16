import 'dart:typed_data';

Future<Uint8List> loadLocalFontAsset(String assetPath) =>
    Future.error(UnsupportedError('local fonts are not available here: $assetPath'));
