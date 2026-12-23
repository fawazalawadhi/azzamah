import 'package:azzamah/main.dart' show wantsWebSemantics;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('screen reader tree only when the link asks for it', () {
    expect(wantsWebSemantics(Uri.parse('https://azzamah.com/app/')), isFalse);
    expect(wantsWebSemantics(Uri.parse('https://azzamah.com/app/?a11y=1')), isTrue);
    expect(wantsWebSemantics(Uri.parse('https://azzamah.com/app/?a11y=true#/x')), isTrue);
    expect(wantsWebSemantics(Uri.parse('https://azzamah.com/app/?a11y=0')), isFalse);
  });
}
