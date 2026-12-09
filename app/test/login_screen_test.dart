import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/login_screen.dart';
import 'package:cookbook/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Records the calls and answers with whatever the test set up.
class FakeSignIn implements EmailSignIn {
  final sent = <String>[];
  final verified = <(String, String)>[];
  Object? sendError;
  Object? verifyError;

  @override
  Future<void> sendCode(String email) async {
    if (sendError != null) throw sendError!;
    sent.add(email);
  }

  @override
  Future<void> verifyCode(String email, String code) async {
    if (verifyError != null) throw verifyError!;
    verified.add((email, code));
  }

  @override
  Future<void> verifyLink(String tokenHash) async {}

  @override
  Future<void> signInWithPassword(String email, String password) async {}
}

Future<void> _pump(WidgetTester tester, FakeSignIn auth, {Size size = const Size(1440, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: buildNotebookTheme(Brightness.light),
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: LoginScreen(auth: auth),
  ));
  await tester.pumpAndSettle();
}

Future<void> _askForCode(WidgetTester tester, String email) async {
  // The email step has one field.
  await tester.enterText(find.byType(TextField), email);
  await tester.tap(find.text('Send me a code'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('email, then the code: signs in with both', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    expect(find.textContaining('No password needed'), findsOneWidget);

    await _askForCode(tester, '  maria@example.com ');
    expect(auth.sent, ['maria@example.com']);
    expect(find.textContaining('We sent a code to maria@example.com'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('code')), '123 456');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(auth.verified, [('maria@example.com', '123456')]);
  });

  testWidgets('an address that is not invited is told so', (tester) async {
    final auth = FakeSignIn()..sendError = const AuthApiException('invite-only', statusCode: '403');
    await _pump(tester, auth);
    await _askForCode(tester, 'eve@example.com');
    expect(find.textContaining('invite-only'), findsOneWidget);
    expect(find.text('Send me a code'), findsOneWidget, reason: 'still asking for the email');
  });

  testWidgets('a typo in the email is caught before anything is sent', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    await _askForCode(tester, 'maria.example.com');
    expect(auth.sent, isEmpty);
    expect(find.text('Type your email address.'), findsOneWidget);
  });

  testWidgets('asking again too soon says to wait', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    await _askForCode(tester, 'maria@example.com');
    auth.sendError = const AuthApiException('rate limit', statusCode: '429');
    await tester.tap(find.text('Send a new code'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Wait a minute'), findsOneWidget);
  });

  testWidgets('a new code is sent to the same address', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    await _askForCode(tester, 'maria@example.com');
    await tester.tap(find.text('Send a new code'));
    await tester.pumpAndSettle();
    expect(auth.sent, ['maria@example.com', 'maria@example.com']);
    expect(find.textContaining('We sent a new code'), findsOneWidget);
  });

  testWidgets('a wrong code says so and keeps the email', (tester) async {
    final auth = FakeSignIn()..verifyError = const AuthApiException('Token has expired or is invalid', statusCode: '403');
    await _pump(tester, auth);
    await _askForCode(tester, 'maria@example.com');
    await tester.enterText(find.byKey(const ValueKey('code')), '000000');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.textContaining("That code isn't right"), findsOneWidget);
    expect(find.textContaining('maria@example.com'), findsOneWidget);
  });

  testWidgets('"Use a different email" goes back to the email', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    await _askForCode(tester, 'maria@example.com');
    await tester.tap(find.text('Use a different email'));
    await tester.pumpAndSettle();
    expect(find.text('Send me a code'), findsOneWidget);
    expect(find.byKey(const ValueKey('code')), findsNothing);
  });

  testWidgets('"I already have a code" goes to the code without sending one', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    await tester.enterText(find.byType(TextField), 'maria@example.com');
    await tester.tap(find.text('I already have a code'));
    await tester.pumpAndSettle();
    expect(auth.sent, isEmpty);
    await tester.enterText(find.byKey(const ValueKey('code')), '123456');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(auth.verified, [('maria@example.com', '123456')]);
  });

  testWidgets('too many wrong codes says to wait, not that a code was sent', (tester) async {
    final auth = FakeSignIn()..verifyError = const AuthApiException('too many', statusCode: '429');
    await _pump(tester, auth);
    await _askForCode(tester, 'maria@example.com');
    await tester.enterText(find.byKey(const ValueKey('code')), '000000');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Too many tries'), findsOneWidget);
  });

  testWidgets('with sign-ups still off, a new address is told it is not invited', (tester) async {
    final auth = FakeSignIn()
      ..sendError = const AuthApiException('Signups not allowed for otp', statusCode: '422', code: 'signup_disabled');
    await _pump(tester, auth);
    await _askForCode(tester, 'maria@example.com');
    expect(find.textContaining('invite-only'), findsOneWidget);
  });

  testWidgets('fits on a phone', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth, size: const Size(360, 740));
    await _askForCode(tester, 'maria@example.com');
    expect(tester.takeException(), isNull);
    expect(find.text('Use a different email'), findsOneWidget);
  });
}
