import 'package:cookbook/data/repository.dart';
import 'package:cookbook/l10n/app_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_repository.dart';
import 'shell_test.dart' show pumpNotebook;

AppLocalizations get _l => lookupAppLocalizations(const Locale('en'));

String _top(GoRouter r) => r.routerDelegate.currentConfiguration.last.matchedLocation;

void main() {
  setUp(() {
    Repository.instance = FakeRepository();
    SharedPreferences.setMockInitialValues({});
  });

  for (final (name, link, route) in [('rules', 'rules', '/rules'), ('privacy', 'privacy', '/privacy')]) {
    testWidgets('login shows the accept line; the $name link opens $route while signed out', (tester) async {
      final router = await pumpNotebook(tester, location: '/login', signedIn: () => false);
      expect(find.textContaining('By joining you accept the'), findsOneWidget);
      await tester.ensureVisible(find.text(link));
      await tester.tap(find.text(link));
      await tester.pumpAndSettle();
      expect(_top(router), route);
      // And back to the login screen.
      await tester.tap(find.text(_l.back));
      await tester.pumpAndSettle();
      expect(_top(router), '/login');
    });
  }

  testWidgets('about page links to both, and back returns to About', (tester) async {
    final router = await pumpNotebook(tester, location: '/about');
    await tester.ensureVisible(find.text(_l.aboutRules));
    await tester.tap(find.text(_l.aboutRules));
    await tester.pumpAndSettle();
    expect(_top(router), '/rules');
    await tester.tap(find.text(_l.back));
    await tester.pumpAndSettle();
    expect(_top(router), '/about');
    await tester.ensureVisible(find.text(_l.aboutPrivacy));
    await tester.tap(find.text(_l.aboutPrivacy));
    await tester.pumpAndSettle();
    expect(_top(router), '/privacy');
  });

  testWidgets('privacy page names the controller and contact', (tester) async {
    await pumpNotebook(tester, location: '/privacy', signedIn: () => false);
    expect(find.textContaining('Stefano Scola'), findsOneWidget);
    expect(find.textContaining('ricettario.cookbook.app@gmail.com'), findsWidgets);
    expect(find.text(_l.privacyVisibleHeading), findsOneWidget);
  });

  testWidgets('rules page says 16', (tester) async {
    await pumpNotebook(tester, location: '/rules', signedIn: () => false);
    expect(find.text(_l.rulesAge), findsOneWidget);
    expect(_l.rulesAge, contains('16'));
  });

  testWidgets('every language has the accept line with both links', (tester) async {
    for (final code in ['it', 'es', 'fr']) {
      final l = lookupAppLocalizations(Locale(code));
      final s = l.loginAccept('RR', 'PP');
      expect(s, contains('RR'));
      expect(s, contains('PP'));
    }
  });
}
