import 'package:flutter_test/flutter_test.dart';
import 'package:azzamah/providers/auth_provider.dart';
import 'package:azzamah/widgets/password_recovery_listener.dart';

void main() {
  test('Apple sign-in stays hidden until the paid Apple account is set up', () {
    expect(AuthProvider.appleSignInEnabled, isFalse);
  });

  test('reset links always open the web app', () {
    expect(AuthProvider.passwordResetRedirect, 'https://azzamah.com/app/');
  });

  test('detects when the app was opened from an email link', () {
    expect(openedFromAuthLink(Uri.parse('https://azzamah.com/app/?code=abc')), isTrue);
    expect(
      openedFromAuthLink(Uri.parse('https://azzamah.com/app/#access_token=t&type=recovery&expires_in=3600')),
      isTrue,
    );
    expect(
      openedFromAuthLink(Uri.parse('https://azzamah.com/app/#error=access_denied&error_code=otp_expired')),
      isTrue,
    );
    expect(openedFromAuthLink(Uri.parse('https://azzamah.com/app/')), isFalse);
    expect(openedFromAuthLink(Uri.parse('https://azzamah.com/app/?login=1')), isFalse);
    expect(openedFromAuthLink(Uri.parse('https://azzamah.com/app/#/')), isFalse);
  });
}
