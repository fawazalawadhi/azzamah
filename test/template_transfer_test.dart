import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:azzamah/models/event_category.dart';
import 'package:azzamah/models/invitation_draft.dart';
import 'package:azzamah/models/overlay_element.dart';
import 'package:azzamah/models/program_item.dart';
import 'package:azzamah/services/template_transfer.dart';
import 'package:flutter_test/flutter_test.dart';

final _jpg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 4]);
final _png = Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 9, 9]);
final _mp4 = Uint8List.fromList([0, 0, 0, 0x18, ...'ftypmp42'.codeUnits, 0, 0, 0, 0]);
final _mp3 = Uint8List.fromList([...'ID3'.codeUnits, 3, 0, 0, 0, 0]);

InvitationDraft _fullDraft() => InvitationDraft(
      titleText: 'عبدالله ونورة',
      titleDesignFontFamily: 'TitleDesignBasmala',
      titleDesignChar: 'a',
      category: EventCategory.wedding,
      coverImagePath: 'https://media.azzamah.com/covers/cover.jpg',
      backgroundImagePath: 'https://media.azzamah.com/covers/long.png',
      revealVideoPath: 'https://media.azzamah.com/videos/v.mp4',
      backgroundAudioPath: 'https://media.azzamah.com/audio/a.mp3',
      photoCover: true,
      photoCoverLines: [
        {'text': 'قاعة الماسة', 'icon': 'place'},
      ],
      programItems: [ProgramItem(id: 'p1', time: '09:30 م', label: 'الزفة')],
      rulesList: ['يمنع التصوير'],
      eventDate: DateTime(2027, 1, 15, 20),
      whatsappNumber: '967700000000',
      fallingAnimationEnabled: true,
      fallingParticles: ['petal', 'glitter'],
      overlayElements: [
        OverlayElement(id: 'o1', type: OverlayElementType.text, text: 'عبدالله', startDelaySeconds: 2, positionY: -0.3),
      ],
      sectionBackgroundImage: {
        'sectionA': 'https://media.azzamah.com/covers/frame.jpg',
        'sectionB': 'https://media.azzamah.com/covers/frame.jpg',
        'sectionC': 'assets/images/placeholder_wedding.jpg',
      },
      sectionStyles: {'program': 'rose', 'venue': 'ticket'},
      rsvpAllowWish: true,
      namesFontFamily: 'Amiri',
      primaryColorValue: 0xFF8E2A6B,
      secondaryColorValue: 0xFFD4AF37,
      backgroundColorValue: 0xFFFFF8F0,
    );

Future<Uint8List> _fetch(String url) async {
  if (url.endsWith('.jpg')) return _jpg;
  if (url.endsWith('.png')) return _png;
  if (url.endsWith('.mp4')) return _mp4;
  if (url.endsWith('.mp3')) return _mp3;
  throw Exception('404');
}

Future<Uint8List> _export([InvitationDraft? d]) => buildTemplateZip(
      info: const TemplateExportInfo(name: 'قالب الماسة', category: EventCategory.wedding, requiredPlan: 'plus'),
      draft: d ?? _fullDraft(),
      fetch: _fetch,
      now: DateTime.utc(2026, 12, 24),
    );

Map<String, dynamic> _readJson(Uint8List zip) {
  final a = ZipDecoder().decodeBytes(zip);
  return jsonDecode(utf8.decode(a.findFile('template.json')!.readBytes()!)) as Map<String, dynamic>;
}

/// يعيد بناء ZIP بعد تعديل template.json أو الملفات.
Uint8List _rezip(Uint8List zip, {Map<String, dynamic> Function(Map<String, dynamic>)? edit, Map<String, List<int>>? add, Set<String> remove = const {}}) {
  final a = ZipDecoder().decodeBytes(zip);
  final out = Archive();
  for (final f in a.files) {
    if (remove.contains(f.name)) continue;
    if (f.name == 'template.json' && edit != null) {
      final j = edit(jsonDecode(utf8.decode(f.readBytes()!)) as Map<String, dynamic>);
      final b = utf8.encode(jsonEncode(j));
      out.addFile(ArchiveFile('template.json', b.length, b));
    } else {
      final b = f.readBytes()!;
      out.addFile(ArchiveFile(f.name, b.length, b));
    }
  }
  add?.forEach((k, v) => out.addFile(ArchiveFile(k, v.length, v)));
  return Uint8List.fromList(ZipEncoder().encode(out));
}

void _expectError(Uint8List zip, String field) {
  expect(() => parseTemplateZip(zip), throwsA(isA<TemplateTransferError>().having((e) => e.field, 'field', field)));
}

void main() {
  test('export writes template.json first and one file per distinct media url', () async {
    final zip = await _export();
    final a = ZipDecoder().decodeBytes(zip);
    expect(a.files.first.name, 'template.json');
    final names = a.files.map((f) => f.name).toSet();
    expect(names, {
      'template.json',
      'media/cover.jpg',
      'media/background.png',
      'media/video.mp4',
      'media/audio.mp3',
      'media/section-sectionA.jpg',
    });
    final j = _readJson(zip);
    expect(j['schemaVersion'], kTemplateSchemaVersion);
    expect(j['name'], 'قالب الماسة');
    expect(j['requiredPlan'], 'plus');
    final d = j['draft'] as Map<String, dynamic>;
    expect(d['coverImagePath'], 'media/cover.jpg');
    expect(d['sectionBackgroundImage']['sectionB'], 'media/section-sectionA.jpg');
    expect(d['sectionBackgroundImage']['sectionC'], 'assets/images/placeholder_wedding.jpg');
    expect(d.containsKey('slug'), isFalse);
    expect(d.containsKey('isPublished'), isFalse);
    expect(d['primaryColorValue'], '#8E2A6B');
    expect((d['overlayElements'] as List).first['shadowColorValue'], '#99000000');
  });

  test('colors: hex or numbers both import, bad hex names the field', () async {
    final zip = await _export();
    final asInt = _rezip(zip, edit: (j) {
      j['draft']['primaryColorValue'] = 0xFF17331E;
      return j;
    });
    expect(parseTemplateZip(asInt).buildDraft({for (final p in parseTemplateZip(asInt).media.keys) p: 'https://media.azzamah.com/covers/x.jpg'}).primaryColorValue, 0xFF17331E);
    final pkg = parseTemplateZip(zip);
    expect(pkg.draftJson['secondaryColorValue'], 0xFFD4AF37);
    _expectError(_rezip(zip, edit: (j) {
      j['draft']['textColorValue'] = 'gold';
      return j;
    }), 'draft.textColorValue');
    expect(colorFromHex('#80FFFFFF'), 0x80FFFFFF);
    expect(colorToHex(0xFF0A0B0C), '#0A0B0C');
  });

  test('export names the field whose file cannot be fetched', () async {
    final d = _fullDraft()..gateImagePath = 'https://media.azzamah.com/covers/missing.gif';
    expect(() => _export(d), throwsA(isA<TemplateTransferError>().having((e) => e.field, 'field', 'draft.gateImagePath')));
  });

  test('round trip: import gives back the same draft after upload', () async {
    final zip = await _export();
    final pkg = parseTemplateZip(zip);
    expect(pkg.name, 'قالب الماسة');
    expect(pkg.category, EventCategory.wedding);
    expect(pkg.media.keys.length, 5);
    expect(pkg.media['media/video.mp4']!.bucket, 'videos');
    final uploaded = {for (final p in pkg.media.keys) p: 'https://media.azzamah.com/x/${p.split('/').last}'};
    final draft = pkg.buildDraft(uploaded);
    expect(draft.coverImagePath, 'https://media.azzamah.com/x/cover.jpg');
    expect(draft.sectionBackgroundImage['sectionB'], 'https://media.azzamah.com/x/section-sectionA.jpg');
    expect(draft.titleDesignChar, 'a');
    expect(draft.programItems.single.label, 'الزفة');
    expect(draft.overlayElements.single.startDelaySeconds, 2);
    expect(draft.sectionStyles['program'], 'rose');
    expect(draft.fallingParticles, ['petal', 'glitter']);
  });

  test('buildDraft refuses when a media file was not uploaded', () async {
    final pkg = parseTemplateZip(await _export());
    expect(() => pkg.buildDraft({}), throwsA(isA<TemplateTransferError>()));
  });

  test('rejects unexpected files', () async {
    final zip = await _export();
    _expectError(_rezip(zip, add: {'run.sh': 'echo'.codeUnits}), 'run.sh');
    _expectError(_rezip(zip, add: {'media/sub/x.jpg': _jpg}), 'media/sub/x.jpg');
    _expectError(_rezip(zip, add: {'media/page.html': '<html>'.codeUnits}), 'media/page.html');
    _expectError(_rezip(zip, add: {'media/extra.jpg': _jpg}), 'media/extra.jpg');
  });

  test('ignores mac zip clutter', () async {
    final zip = _rezip(await _export(), add: {'__MACOSX/._template.json': [0], '.DS_Store': [0]});
    expect(parseTemplateZip(zip).name, 'قالب الماسة');
  });

  test('rejects a file whose content does not match its extension', () async {
    final zip = _rezip(await _export(), remove: {'media/cover.jpg'}, add: {'media/cover.jpg': '<script>'.codeUnits});
    _expectError(zip, 'media/cover.jpg');
  });

  test('rejects media of the wrong kind for the field', () async {
    final zip = _rezip(await _export(), edit: (j) {
      j['draft']['coverImagePath'] = 'media/video.mp4';
      return j;
    });
    _expectError(zip, 'draft.coverImagePath');
  });

  test('missing referenced file names the field', () async {
    final zip = _rezip(await _export(), remove: {'media/audio.mp3'});
    _expectError(zip, 'draft.backgroundAudioPath');
  });

  test('field errors carry the field name', () async {
    final zip = await _export();
    Uint8List e(void Function(Map<String, dynamic> d) f) => _rezip(zip, edit: (j) {
          f(j['draft'] as Map<String, dynamic>);
          return j;
        });
    _expectError(e((d) => d['namesFontFamily'] = 'Comic Sans'), 'draft.namesFontFamily');
    _expectError(e((d) => d['gateShape'] = 'triangle'), 'draft.gateShape');
    _expectError(e((d) => d['fallingParticles'] = ['bubbles']), 'draft.fallingParticles[0]');
    _expectError(e((d) => d['sectionStyles'] = {'program': 'zigzag'}), 'draft.sectionStyles.program');
    _expectError(e((d) => d['titleDesignChar'] = 'z9'), 'draft.titleDesignChar');
    _expectError(e((d) => d['titleFontSize'] = 'big'), 'draft.titleFontSize');
    _expectError(e((d) => d['titleFontSize'] = 900), 'draft.titleFontSize');
    _expectError(e((d) => d.remove('primaryColorValue')), 'draft.primaryColorValue');
    _expectError(e((d) => d['somethingNew'] = 1), 'draft.somethingNew');
    _expectError(e((d) => d['eventDate'] = 'tomorrow'), 'draft.eventDate');
    _expectError(e((d) => d['whatsappNumber'] = '+967 7'), 'draft.whatsappNumber');
    _expectError(e((d) => (d['overlayElements'] as List).first['animationType'] = 'spin'), 'draft.overlayElements[0].animationType');
    _expectError(e((d) => (d['photoCoverLines'] as List).first['icon'] = 'star'), 'draft.photoCoverLines[0].icon');
    _expectError(e((d) => (d['sections'] as List).first['type'] = 'gallery'), 'draft.sections[0].type');
    _expectError(e((d) => d['sectionBackgroundImage'] = {'footer': 'assets/images/x.jpg'}), 'draft.sectionBackgroundImage.footer');
  });

  test('top level errors carry the field name', () async {
    final zip = await _export();
    _expectError(_rezip(zip, edit: (j) => j..['schemaVersion'] = 99), 'schemaVersion');
    _expectError(_rezip(zip, edit: (j) => j..['name'] = ' '), 'name');
    _expectError(_rezip(zip, edit: (j) => j..['category'] = 'party'), 'category');
    _expectError(_rezip(zip, edit: (j) => j..['requiredPlan'] = 'gold'), 'requiredPlan');
    _expectError(_rezip(zip, remove: {'template.json'}), 'template.json');
  });

  test('not a zip', () {
    expect(() => parseTemplateZip(Uint8List.fromList('hello'.codeUnits)), throwsA(isA<TemplateTransferError>()));
  });

  test('zip file name is safe', () {
    expect(templateZipFileName('قالب: الماسة/الذهبي'), 'قالب الماسة الذهبي.zip');
    expect(templateZipFileName('   '), 'template.zip');
  });
}
