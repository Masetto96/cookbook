import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

/// The theme asks for these cuts; google_fonts finds them in the assets by
/// name, so no visitor's address ever goes to Google.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every font the theme asks for is bundled', () async {
    for (final name in [
      'Caveat-Bold.ttf',
      'Nunito-Regular.ttf',
      'Nunito-Bold.ttf',
      'Nunito-ExtraBold.ttf',
      'Nunito-Italic.ttf',
    ]) {
      final data = await rootBundle.load('assets/google_fonts/$name');
      expect(data.lengthInBytes, greaterThan(50000), reason: name);
    }
  });
}
