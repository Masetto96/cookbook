import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/cover.dart';
import 'widgets/paper.dart';

/// Email + password login, written on the shut notebook's cover, seen close
/// up: the label with the logo, and the sign-in beside it (under it on
/// phones). Accounts are created by hand in the Supabase dashboard (sign-ups
/// are off), so no email is sent.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    final l = AppLocalizations.of(context);
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = l.loginWrongPassword);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      // The router redirects to home on sign-in.
    } on AuthException {
      if (mounted) setState(() => _error = l.loginWrongPassword);
    } catch (_) {
      if (mounted) setState(() => _error = l.genericError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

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
              Lines(l.loginSubtitle, style: n.small.copyWith(fontSize: 15)),
              const Gap(),
              AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    RuledField(
                      controller: _email,
                      label: l.email,
                      keyboardType: TextInputType.emailAddress,
                      textCapitalization: TextCapitalization.none,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                    ),
                    RuledField(
                      controller: _password,
                      label: l.password,
                      obscureText: true,
                      textCapitalization: TextCapitalization.none,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: (_) => _signIn(),
                    ),
                  ],
                ),
              ),
              if (_error != null) Lines(_error!, style: n.body.copyWith(color: n.error)),
              const Gap(),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(onPressed: _busy ? null : _signIn, child: Text(l.loginSignIn)),
              ),
            ])
              OnRules(child: c),
          ],
        );
      });
}
