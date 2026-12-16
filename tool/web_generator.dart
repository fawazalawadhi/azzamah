// نقطة دخول نسخة الويب من مولّد صفحة الدعوة (بدون فلاتر).
//
// يُبنى بـ tool/build_web_generator.sh إلى ملف JavaScript صغير واحد
// (public/q/azzamah-generator.js) تستخدمه صفحات الدعوة السريعة بالموقع،
// عشان المعاينة وصفحة الضيف يطلعون من نفس المولّد اللي في التطبيق بالضبط.
//
// الواجهة في المتصفح:
//   await azzamahGenerator.generate(draftJson, limitsJson, {preview, scrollY, instant})
//     -> نص صفحة HTML كاملة
//   azzamahGenerator.setFontBase('/q/fonts/')  // مكان ملفات الخطوط المحلية
//   azzamahGenerator.ready  // true بعد تجهيز التاريخ العربي
import 'dart:convert';
import 'dart:js_interop';

import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/plan_limits.dart';
import 'package:azzamah/services/html_export/invitation_html_generator.dart';
import 'package:azzamah/services/html_export/local_font_loader_web.dart' as fonts;
import 'package:intl/date_symbol_data_local.dart';

extension type _Options._(JSObject _) implements JSObject {
  external JSBoolean? get preview;
  external JSNumber? get scrollY;
  external JSBoolean? get instant;
}

extension type _Api._(JSObject _) implements JSObject {
  external factory _Api({JSFunction generate, JSFunction setFontBase, JSBoolean ready});
  external set ready(JSBoolean v);
}

@JS('azzamahGenerator')
external set _api(_Api v);

@JS('azzamahGenerator')
external _Api get _apiGet;

Future<void>? _init;

JSPromise<JSString> _generate(JSString draftJson, JSString limitsJson, [_Options? options]) {
  return (() async {
    await (_init ??= initializeDateFormatting('ar'));
    final draft = InvitationDraft.fromJson(jsonDecode(draftJson.toDart) as Map<String, dynamic>);
    final limits = PlanLimits.fromJson(jsonDecode(limitsJson.toDart) as Map<String, dynamic>);
    final html = await generateInvitationHtml(
      draft,
      limits: limits,
      preview: options?.preview?.toDart ?? false,
      previewScrollY: options?.scrollY?.toDartDouble ?? 0,
      previewInstant: options?.instant?.toDart ?? false,
    );
    return html.toJS;
  })().toJS;
}

void _setFontBase(JSString base) {
  var b = base.toDart;
  if (!b.endsWith('/')) b = '$b/';
  fonts.localFontBaseUrl = b;
}

void main() {
  _api = _Api(generate: _generate.toJS, setFontBase: _setFontBase.toJS, ready: false.toJS);
  _init = initializeDateFormatting('ar').then((_) => _apiGet.ready = true.toJS);
}
