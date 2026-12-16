import 'dart:js_interop';
import 'dart:typed_data';

/// مجلد ملفات الخطوط على الموقع (نسخة من assets/fonts). يقدر ملف الويب
/// يغيّره قبل أول توليد لو الخطوط بمكان ثاني.
String localFontBaseUrl = '/q/fonts/';

@JS('fetch')
external JSPromise<_Response> _fetch(JSString url);

extension type _Response._(JSObject _) implements JSObject {
  external bool get ok;
  external int get status;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

Future<Uint8List> loadLocalFontAsset(String assetPath) async {
  const prefix = 'assets/fonts/';
  final rel = assetPath.startsWith(prefix) ? assetPath.substring(prefix.length) : assetPath;
  final res = await _fetch(Uri.encodeFull('$localFontBaseUrl$rel').toJS).toDart;
  if (!res.ok) throw StateError('font ${res.status}: $rel');
  final buf = await res.arrayBuffer().toDart;
  return buf.toDart.asUint8List();
}
