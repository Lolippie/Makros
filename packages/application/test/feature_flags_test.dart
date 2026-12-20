import 'package:makros_application/makros_application.dart';
import 'package:test/test.dart';

void main() {
  test('connexion par e-mail éteinte sans --dart-define', () {
    expect(emailSignInEnabled, isFalse);
  });
}
