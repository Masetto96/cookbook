import 'package:cookbook/l10n/app_localizations.dart';
import 'package:cookbook/ui/email_link.dart';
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
  Object? passwordError;
  final passwordLogins = <(String, String)>[];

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
  Future<void> signInWithPassword(String email, String password) async {
    if (passwordError != null) throw passwordError!;
    passwordLogins.add((email, password));
  }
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
  // The email step has two fields; the email is the first.
  await tester.enterText(find.byType(TextField).first, email);
  // On a phone the link is below the fold.
  final link = find.text("Forgot your password, or don't have one? Send me a code by email");
  await tester.ensureVisible(link);
  await tester.tap(link);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('email, then the code: signs in with both', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    expect(find.textContaining("No password? We'll email you a code"), findsOneWidget);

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
    expect(find.text('Log in'), findsOneWidget, reason: 'still asking for the email');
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
    expect(find.text('Log in'), findsOneWidget);
    expect(find.byKey(const ValueKey('code')), findsNothing);
  });

  testWidgets('"I already have a code" goes to the code without sending one', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    await tester.enterText(find.byType(TextField).first, 'maria@example.com');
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

  const codeLink = "Forgot your password, or don't have one? Send me a code by email";

  testWidgets('email and password log in', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    await tester.enterText(find.byType(TextField).first, 'maria@example.com');
    await tester.enterText(find.byType(TextField).last, 'Secret123');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(auth.passwordLogins, [('maria@example.com', 'Secret123')]);
  });

  testWidgets('a wrong password says so without saying which', (tester) async {
    final auth = FakeSignIn()
      ..passwordError = const AuthApiException('x', statusCode: '400', code: 'invalid_credentials');
    await _pump(tester, auth);
    await tester.enterText(find.byType(TextField).first, 'maria@example.com');
    await tester.enterText(find.byType(TextField).last, 'Nope1234');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.textContaining("don't match"), findsOneWidget);
    expect(find.text('maria@example.com'), findsOneWidget);
    expect(find.text('Nope1234'), findsOneWidget);
  });

  testWidgets('too many password tries says to wait', (tester) async {
    final auth = FakeSignIn()..passwordError = const AuthApiException('x', statusCode: '429');
    await _pump(tester, auth);
    await tester.enterText(find.byType(TextField).first, 'maria@example.com');
    await tester.enterText(find.byType(TextField).last, 'Nope1234');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Too many tries'), findsOneWidget);
  });

  testWidgets('no password: asks for one, sends nothing', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    await tester.enterText(find.byType(TextField).first, 'maria@example.com');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Type your password, or get a code by email below.'), findsOneWidget);
    expect(auth.passwordLogins, isEmpty);
    expect(auth.sent, isEmpty);
  });

  testWidgets('the code link sends a code to the typed email', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    await tester.enterText(find.byType(TextField).first, 'maria@example.com');
    await tester.enterText(find.byType(TextField).last, 'Secret123');
    await tester.tap(find.text(codeLink));
    await tester.pumpAndSettle();
    expect(auth.sent, ['maria@example.com']);
    expect(find.byKey(const ValueKey('code')), findsOneWidget);
  });

  testWidgets('the code link with no email sends nothing', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    await tester.tap(find.text(codeLink));
    await tester.pumpAndSettle();
    expect(find.text('Type your email address.'), findsOneWidget);
    expect(auth.sent, isEmpty);
  });

  testWidgets('an expired link opens pre-filled', (tester) async {
    expiredLink.value = 'lia@example.com';
    final auth = FakeSignIn();
    await _pump(tester, auth);
    expect(find.text('lia@example.com'), findsOneWidget);
    expect(find.textContaining('has expired or was already used'), findsOneWidget);
    expect(expiredLink.value, isNull);
    expect(find.text('Log in'), findsNothing);
    await tester.tap(find.text('Send me a new one'));
    await tester.pumpAndSettle();
    expect(auth.sent, ['lia@example.com']);
  });

  testWidgets('typing a password after an expired link brings back Log in', (tester) async {
    expiredLink.value = 'lia@example.com';
    await _pump(tester, FakeSignIn());
    await tester.enterText(find.byType(TextField).last, 'S');
    await tester.pumpAndSettle();
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Send me a new one'), findsNothing);
  });

  testWidgets('sending a code clears the password field', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth);
    await tester.enterText(find.byType(TextField).first, 'maria@example.com');
    await tester.enterText(find.byType(TextField).last, 'Secret123');
    await tester.tap(find.text(codeLink));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use a different email'));
    await tester.pumpAndSettle();
    expect(find.text('Secret123'), findsNothing);
  });

  testWidgets('an unconfirmed email gets the wrong-password message', (tester) async {
    final auth = FakeSignIn()
      ..passwordError = const AuthApiException('x', statusCode: '400', code: 'email_not_confirmed');
    await _pump(tester, auth);
    await tester.enterText(find.byType(TextField).first, 'maria@example.com');
    await tester.enterText(find.byType(TextField).last, 'Secret123');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.textContaining("don't match"), findsOneWidget);
  });

  testWidgets('an unexpected password error says something went wrong', (tester) async {
    final auth = FakeSignIn()..passwordError = const AuthApiException('boom', statusCode: '500');
    await _pump(tester, auth);
    await tester.enterText(find.byType(TextField).first, 'maria@example.com');
    await tester.enterText(find.byType(TextField).last, 'Secret123');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
  });

  testWidgets('another 400 is not taken for a wrong password', (tester) async {
    final auth = FakeSignIn()
      ..passwordError = const AuthApiException('x', statusCode: '400', code: 'validation_failed');
    await _pump(tester, auth);
    await tester.enterText(find.byType(TextField).first, 'maria@example.com');
    await tester.enterText(find.byType(TextField).last, 'Secret123');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.textContaining("don't match"), findsNothing);
    expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
  });

  testWidgets('fits on a phone', (tester) async {
    final auth = FakeSignIn();
    await _pump(tester, auth, size: const Size(360, 740));
    await _askForCode(tester, 'maria@example.com');
    expect(tester.takeException(), isNull);
    expect(find.text('Use a different email'), findsOneWidget);
  });
}
