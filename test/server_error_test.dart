import 'package:azzamah/services/server_error.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('template plan constraint points to the phase16 file', () {
    const e = PostgrestException(
      message: 'new row for relation "templates" violates check constraint "templates_required_plan_check"',
      code: '23514',
    );
    expect(ServerError.reason(e), contains('phase16_templates_plan_check.sql'));
  });

  test('other server errors show their own text', () {
    const e = PostgrestException(message: 'الحد الأقصى 3 قوالب خاصة لكل مستخدم', code: 'P0001');
    expect(ServerError.reason(e), contains('الحد الأقصى 3 قوالب'));
  });
}
