import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/app_localizations.dart';
import 'email_link.dart';
import 'theme.dart';
import 'widgets/cover.dart';
import 'widgets/paper.dart';

/// The calls the sign-in makes. Tests stand in for Supabase with their own.
abstract class EmailSignIn {
  /// Emails a 6-digit code. The first time, this also creates the account,
  /// which the invite list allows or refuses (403).
  Future<void> sendCode(String email);

  /// Signs in with the code; the router then leaves the login page.
  Future<void> verifyCode(String email, String code);

  /// Signs in with the token from the button in the email.
  Future<void> verifyLink(String tokenHash);

  /// Signs in with an email and a password.
  Future<void> signInWithPassword(String email, String password);
}

class SupabaseEmailSignIn implements EmailSignIn {
  const SupabaseEmailSignIn();

  GoTrueClient get _auth => Supabase.instance.client.auth;

  @override
  Future<void> sendCode(String email) => _auth.signInWithOtp(email: email);

  @override
  Future<void> verifyCode(String email, String code) =>
      _auth.verifyOTP(type: OtpType.email, email: email, token: code);

  @override
  Future<void> verifyLink(String tokenHash) =>
      _auth.verifyOTP(type: OtpType.email, tokenHash: tokenHash);

  @override
  Future<void> signInWithPassword(String email, String password) =>
      _auth.signInWithPassword(email: email, password: password);
}

/// Sign-in with an email and a password, or with a code sent by email, written
/// on the shut notebook's cover, seen close up: the label with the logo, and
/// the sign-in beside it (under it on phones). Only addresses on the invite
/// list can join (see migration 20261208000011_invite_list.sql). A link from an
/// email that no longer works opens the page with the address filled in and an
/// offer of a new one.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.auth = const SupabaseEmailSignIn()});

  final EmailSignIn auth;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();

  bool _showPassword = false;

  /// Opened from an email link that failed: offer a new one until the person
  /// starts typing a password.
  bool _linkExpired = false;

  /// The address the code went to; null while asking for the email.
  String? _sentTo;
  bool _resent = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final expired = expiredLink.value;
    if (expired != null) {
      _email.text = expired;
      _linkExpired = true;
      expiredLink.value = null;
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String Function(AuthException) onAuthError) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = onAuthError(e));
    } catch (_) {
      if (mounted) setState(() => _error = AppLocalizations.of(context).genericError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The typed email, or null (and the error shown) when it isn't one.
  String? _typedEmail() {
    final email = _email.text.trim();
    if (RegExp(r'^[^@\s]+@[^@\s]+$').hasMatch(email)) return email;
    setState(() => _error = AppLocalizations.of(context).loginBadEmail);
    return null;
  }

  Future<void> _sendCode({bool again = false}) async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    final email = again ? _sentTo! : _typedEmail();
    if (email == null) return;
    await _run(() async {
      await widget.auth.sendCode(email);
      if (!mounted) return;
      setState(() {
        _sentTo = email;
        _resent = again;
        _linkExpired = false;
        _password.clear();
        _code.clear();
      });
    }, (e) {
      // 403: the invite list refused the address. signup_disabled: sign-ups
      // are still off in the project, so nobody new can join yet.
      if (e.statusCode == '403' || e.code == 'signup_disabled') return l.loginNotInvited;
      if (e.statusCode == '429') return l.loginTooSoon;
      debugPrint('sendCode: ${e.statusCode} ${e.code} ${e.message}');
      return l.genericError;
    });
  }

  /// A code that came in an earlier email (the page was reloaded while the
  /// person was reading it, say): straight to the code, nothing is sent.
  void _haveCode() {
    final email = _typedEmail();
    if (email == null) return;
    setState(() {
      _sentTo = email;
      _resent = false;
      _error = null;
      _code.clear();
    });
  }

  Future<void> _logIn() async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    final email = _typedEmail();
    if (email == null) return;
    final password = _password.text;
    if (password.isEmpty) {
      setState(() => _error = l.loginNoPassword);
      return;
    }
    // The router redirects to home on sign-in.
    await _run(() async {
      await widget.auth.signInWithPassword(email, password);
      // Lets the browser offer to save the password.
      TextInput.finishAutofillContext();
    }, (e) {
      if (e.statusCode == '429') return l.loginTooManyTries;
      if (e.code == 'invalid_credentials' || e.code == 'email_not_confirmed') {
        return l.loginWrongPassword;
      }
      debugPrint('signInWithPassword: ${e.statusCode} ${e.code} ${e.message}');
      return l.genericError;
    });
  }

  Future<void> _verify() async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    final code = _code.text.replaceAll(RegExp(r'\s'), '');
    if (code.isEmpty) {
      setState(() => _error = l.loginWrongCode);
      return;
    }
    // The router redirects to home on sign-in.
    await _run(() => widget.auth.verifyCode(_sentTo!, code),
        (e) => e.statusCode == '429' ? l.loginTooManyTries : l.loginWrongCode);
  }

  void _otherEmail() => setState(() {
        _sentTo = null;
        _resent = false;
        _error = null;
        _code.clear();
      });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    const g = CoverGeometry.zoomed();
    return Scaffold(
      backgroundColor: n.table,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 720;
          // Close up on the top of the shut notebook: the cover runs off the
          // bottom of the screen.
          final side = wide ? math.max(32.0, (box.maxWidth - 1080) / 2) : 10.0;
          final top = wide ? 36.0 : 14.0;
          final inside = EdgeInsets.fromLTRB(
            g.spine + (wide ? 64 : 22),
            wide ? Rules.lines(2) : Rules.lines(1),
            g.bandLeft + (wide ? 56 : 18),
            Rules.lines(3),
          );
          final label = CoverLabel(logoSize: wide ? 200 : 120);
          final form = OnCloth(child: _form(l, wide: wide));
          return Stack(
            children: [
              Positioned(
                left: side,
                right: side,
                top: top,
                bottom: -60,
                child: CustomPaint(
                  painter: ClothPainter(n, geometry: g),
                  child: SingleChildScrollView(
                    padding: inside.copyWith(bottom: inside.bottom + 60),
                    child: wide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(padding: const EdgeInsets.only(top: Rules.pitch / 2), child: label),
                              const SizedBox(width: 56),
                              Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400), child: form)),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [Center(child: label), const Gap(), form],
                          ),
                  ),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }

  /// A small pencil link; its first letter lines up with the writing.
  Widget _link(String label, VoidCallback onTap) => Builder(builder: (context) {
        final n = context.notebook;
        return Align(
          alignment: Alignment.centerLeft,
          child: Transform.translate(
            offset: const Offset(-8, 0),
            child: TextButton(
              onPressed: _busy ? null : onTap,
              style: TextButton.styleFrom(foregroundColor: n.pencil, padding: const EdgeInsets.symmetric(horizontal: 8)),
              child: Text(label, style: n.body.copyWith(color: n.pencil, height: 1.3)),
            ),
          ),
        );
      });

  /// "By joining you accept the rules and the privacy page", the two names
  /// being links. The sentence comes from one string per language, so each
  /// keeps its own word order; the placeholders mark where the links go.
  Widget _acceptLine(AppLocalizations l) => Builder(builder: (context) {
        final n = context.notebook;
        const rules = '\u0001', privacy = '\u0002';
        // Dart's split drops what it splits on, so walk the matches instead.
        final sentence = l.loginAccept(rules, privacy);
        final parts = <String>[];
        var from = 0;
        for (final m in RegExp('[$rules$privacy]').allMatches(sentence)) {
          parts..add(sentence.substring(from, m.start))..add(m[0]!);
          from = m.end;
        }
        parts.add(sentence.substring(from));
        InlineSpan link(String label, String path) => WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: TextButton(
                onPressed: () => context.push(path),
                style: TextButton.styleFrom(
                  foregroundColor: n.pencil,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  minimumSize: const Size(0, 48),
                ),
                child: Text(label, style: n.small.copyWith(color: n.pencil, decoration: TextDecoration.underline)),
              ),
            );
        return Text.rich(
          TextSpan(
            style: n.small,
            children: [
              for (final p in parts)
                if (p == rules)
                  link(l.loginAcceptRules, '/rules')
                else if (p == privacy)
                  link(l.loginAcceptPrivacy, '/privacy')
                else
                  TextSpan(text: p),
            ],
          ),
        );
      });

  /// The sign-in, written on the cover next to the label.
  Widget _form(AppLocalizations l, {required bool wide}) => Builder(builder: (context) {
        final n = context.notebook;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final c in [
              Semantics(
                header: true,
                child: Lines(l.appTitle, style: n.title(wide ? 54 : 44), semanticsLabel: l.appTitle),
              ),
              const Gap(),
              if (_sentTo == null) ...[
                if (_linkExpired) Lines(l.loginLinkExpired, style: n.body) else Lines(l.loginIntro, style: n.body),
                AutofillGroup(
                  onDisposeAction: AutofillContextAction.cancel,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OnRules(
                        child: RuledField(
                          controller: _email,
                          label: l.email,
                          keyboardType: TextInputType.emailAddress,
                          textCapitalization: TextCapitalization.none,
                          autofillHints: const [AutofillHints.email],
                          textInputAction: TextInputAction.next,
                        ),
                      ),
                      OnRules(
                        child: RuledField(
                          key: const ValueKey('password'),
                          controller: _password,
                          label: l.password,
                          obscureText: !_showPassword,
                          keyboardType: TextInputType.visiblePassword,
                          textCapitalization: TextCapitalization.none,
                          autofillHints: const [AutofillHints.password],
                          textInputAction: TextInputAction.done,
                          onChanged: (_) {
                            if (_linkExpired) setState(() => _linkExpired = false);
                          },
                          onSubmitted: (_) => _linkExpired ? _sendCode() : _logIn(),
                          suffix: PasswordEye(shown: _showPassword, onChanged: (v) => setState(() => _showPassword = v)),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                Lines(_resent ? l.loginNewCodeSent(_sentTo!) : l.loginCodeSent(_sentTo!), style: n.body),
                RuledField(
                  key: const ValueKey('code'),
                  controller: _code,
                  label: l.loginCode,
                  keyboardType: TextInputType.number,
                  textCapitalization: TextCapitalization.none,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  autofocus: true,
                  onSubmitted: (_) => _verify(),
                ),
              ],
              if (_error != null) ErrorLines(_error!),
              const Gap(),
              Align(
                alignment: Alignment.centerLeft,
                child: _sentTo == null
                    ? _linkExpired
                        ? FilledButton(onPressed: _busy ? null : _sendCode, child: Text(l.loginSendNewLink))
                        : FilledButton(onPressed: _busy ? null : _logIn, child: Text(l.loginWithPassword))
                    : FilledButton(onPressed: _busy ? null : _verify, child: Text(l.loginSignIn)),
              ),
              // The other ways on, quieter, one to a line under the button.
              const Gap(),
              if (_sentTo == null) ...[
                _link(l.loginNoPasswordLink, _sendCode),
                _link(l.loginHaveCode, _haveCode),
              ] else ...[
                _link(l.loginResend, () => _sendCode(again: true)),
                _link(l.loginOtherEmail, _otherEmail),
              ],
              const Gap(),
              _acceptLine(l),
            ])
              OnRules(child: c),
          ],
        );
      });
}
