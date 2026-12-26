import 'package:azzamah/models/overlay_element.dart';
import 'package:azzamah/widgets/letter_art_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('اختيار حرف قديم من صورته، على شاشة ضيقة', (tester) async {
    tester.view.physicalSize = const Size(960, 6000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final el = OverlayElement(id: '1', type: OverlayElementType.letters, text: 'م', letterArt: 'gold');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Directionality(
          textDirection: TextDirection.rtl,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: StatefulBuilder(
              builder: (context, setState) => LetterArtPicker(element: el, onUpdate: (change) => setState(() => change(el)), pickCustomColor: (_, __) {}),
            ),
          ),
        ),
      ),
    ));
    expect(find.text('الحروف القديمة'), findsOneWidget);
    await tester.tap(find.text('الخط القديم 1'));
    await tester.pump();
    expect(el.letterArt, 'siraj1');
    expect(el.text, 'م');
    await tester.tap(find.byKey(ValueKey('glyph-siraj1-${'ب'.runes.first}')));
    await tester.pump();
    expect(el.text, 'ب');
    expect(tester.takeException(), isNull);
  });
}
