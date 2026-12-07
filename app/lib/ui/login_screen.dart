import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/cook_avatar.dart';
import 'widgets/paper.dart';

/// Email + password login, on the notebook's first page. Accounts are created
/// by hand in the Supabase dashboard (sign-ups are off), so no email is sent.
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
    return Scaffold(
      backgroundColor: n.table,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => Center(
            child: SizedBox(
              width: math.min(460, box.maxWidth - 24),
              height: math.min(640, box.maxHeight - 32),
              child: PaperSheet(
                child: RuledPaper(
                  child: PageScroll(
                    children: [
                      SizedBox(
                        height: Rules.lines(2),
                        child: Align(alignment: Alignment.bottomLeft, child: AppLogo(size: 48, color: n.ink)),
                      ),
                      PageTitle(l.appTitle),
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
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
