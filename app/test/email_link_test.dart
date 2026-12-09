import 'package:cookbook/ui/email_link.dart';
import 'package:cookbook/ui/login_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuth implements EmailSignIn {
  final links = <String>[];
  Object? linkError;

  @override
  Future<void> verifyLink(String tokenHash) async {
    if (linkError != null) throw linkError!;
    links.add(tokenHash);
  }

  @override
  Future<void> sendCode(String email) async {}

  @override
  Future<void> verifyCode(String email, String code) async {}

  @override
  Future<void> signInWithPassword(String email, String password) async {}
}

void main() {
  setUp(() => expiredLink.value = null);

  const link = EmailLink(tokenHash: 'abc', email: 'lia@example.com');

  test('fromUri reads token_hash and email', () {
    final l = EmailLink.fromUri(
        Uri.parse('https://x/cookbook/?token_hash=abc&email=lia@example.com#/'));
    expect(l!.tokenHash, 'abc');
    expect(l.email, 'lia@example.com');
  });

  test('parses an email with a plus', () {
    final l = EmailLink.fromUri(Uri.parse(
        'https://x/cookbook/?token_hash=abc&email=maria ricette@gmail.com'));
    expect(l!.email, 'maria+ricette@gmail.com');
  });

  test('an escaped plus survives', () {
    final l = EmailLink.fromUri(Uri.parse(
        'https://x/cookbook/?token_hash=abc&email=maria%2Bricette%40gmail.com'));
    expect(l!.email, 'maria+ricette@gmail.com');
  });

  test('no token_hash, no link', () {
    expect(EmailLink.fromUri(Uri.parse('https://x/cookbook/#/mine')), isNull);
    expect(EmailLink.fromUri(Uri.parse('https://x/cookbook/?token_hash=')), isNull);
  });

  test('a good link signs in and leaves expiredLink null', () async {
    final auth = _FakeAuth();
    await openEmailLink(link, auth, signedIn: () => false);
    expect(auth.links, ['abc']);
    expect(expiredLink.value, isNull);
  });

  test('a failed link while signed out sets expiredLink to the email', () async {
    final auth = _FakeAuth()
      ..linkError = AuthApiException('expired', statusCode: '403');
    await openEmailLink(link, auth, signedIn: () => false);
    expect(expiredLink.value, 'lia@example.com');
  });

  test('a failed link while signed in changes nothing', () async {
    final auth = _FakeAuth()
      ..linkError = AuthApiException('expired', statusCode: '403');
    await openEmailLink(link, auth, signedIn: () => true);
    expect(expiredLink.value, isNull);
  });

  test('a network error counts as failed', () async {
    final auth = _FakeAuth()..linkError = Exception('offline');
    await openEmailLink(link, auth, signedIn: () => false);
    expect(expiredLink.value, 'lia@example.com');
  });

  test('a failed link with no email sets an empty string', () async {
    final auth = _FakeAuth()..linkError = Exception('offline');
    await openEmailLink(const EmailLink(tokenHash: 'abc'), auth, signedIn: () => false);
    expect(expiredLink.value, '');
  });
}
