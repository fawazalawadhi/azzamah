// حفظ ملف القالب بالجوال (مو مشاركة)، وحالة الدعوة المرفوضة.
import 'dart:typed_data';

import 'package:azzamah/models/template_model.dart';
import 'package:azzamah/widgets/template_transfer_actions.dart';
import 'package:file_picker/file_picker.dart';
// ignore: depend_on_referenced_packages
import 'package:file_picker_platform_interface/file_picker_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePicker extends FilePickerPlatform {
  Uri? result = Uri.parse('content://downloads/1');
  final saved = <String, Uint8List>{};

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    if (result != null) saved[fileName] = bytes;
    return result;
  }
}

void main() {
  late _FakePicker picker;
  setUp(() => FilePickerPlatform.instance = picker = _FakePicker());

  Future<void> run(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => saveZipWithUi(
              context,
              name: 'زمرد المجلس',
              busyText: 'نجهّز',
              errorTitle: 'تعذّر',
              build: () async => Uint8List.fromList([1, 2, 3]),
            ),
            child: const Text('صدّر'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('صدّر'));
    await tester.pumpAndSettle();
  }

  testWidgets('التصدير يحفظ الملف بالجوال ويأكد', (tester) async {
    await run(tester);
    expect(picker.saved.keys.single, 'زمرد المجلس.zip');
    expect(picker.saved.values.single, [1, 2, 3]);
    expect(find.textContaining('انحفظ الملف «زمرد المجلس.zip»'), findsOneWidget);
  });

  testWidgets('لو لغى الحفظ ما تطلع رسالة', (tester) async {
    picker.result = null;
    await run(tester);
    expect(find.byType(SnackBar), findsNothing);
  });

  test('المرفوضة: غير مدفوعة وعليها rejected_at، وتنحذف بعد 3 أيام', () {
    final row = {'payment_status': 'pending', 'plan_tier': 'free', 'rejected_at': '2027-01-01T12:00:00Z'};
    expect(invitationRejected(row), isTrue);
    expect(rejectedDeletionTime(row), DateTime.utc(2027, 1, 4, 12).toLocal());
    expect(rejectedNotice(rejectedDeletionTime(row)), contains('4/1/2027'));
    // انفتحت بعد الرفض: يسقط الرفض.
    expect(invitationRejected({...row, 'plan_tier': 'plus'}), isFalse);
    // قبل تشغيل phase32 ما فيه عمود.
    expect(invitationRejected({'payment_status': 'pending', 'plan_tier': 'free'}), isFalse);
  });
}
