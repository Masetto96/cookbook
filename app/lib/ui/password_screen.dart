import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/dialogs.dart';
import 'widgets/paper.dart';

/// What the password page and the one-time offer need from the account.
abstract class PasswordAccount {
  /// The member's email, for password managers to save the password under.
  String? get email;

  /// Whether the offer was already made (it is made only once). Asked of the
  /// server, not the session kept on this device, which may predate an offer
  /// made on another device.
  Future<bool> isOffered();
  Future<void> markOffered();
  Future<bool> hasPassword();
  Future<void> setPassword(String password);
}

class SupabasePasswordAccount implements PasswordAccount {
  const SupabasePasswordAccount();

  GoTrueClient get _auth => Supabase.instance.client.auth;

  @override
  String? get email => _auth.currentUser?.email;

  @override
  Future<bool> isOffered() async {
    final user = (await _auth.getUser()).user;
    return user?.userMetadata?['password_offered'] == true;
  }

  @override
  Future<void> markOffered() async {
    await _auth.updateUser(UserAttributes(data: {'password_offered': true}));
  }

  @override
  Future<bool> hasPassword() => Repository.instance.hasPassword();

  @override
  Future<void> setPassword(String password) async {
    await _auth.updateUser(UserAttributes(password: password));
  }
}

/// The same rule the server enforces: 8 or more, with a lowercase letter, a
/// capital letter and a digit.
bool meetsPasswordRule(String p) =>
    p.length >= 8 && RegExp('[a-z]').hasMatch(p) && RegExp('[A-Z]').hasMatch(p) && RegExp('[0-9]').hasMatch(p);

/// Offer only to someone who was not offered yet and has no password.
/// Any error counts as "no": this must never get in the way of the app.
Future<bool> shouldOfferPassword(PasswordAccount a) async {
  try {
    return !await a.isOffered() && !await a.hasPassword();
  } catch (_) {
    return false;
  }
}

/// After signing in: if it is time, take note that the offer was made (first,
/// so it is shown once even if the tab is closed), then show it. If the member
/// went to another page while the checks ran, they are left there and the
/// offer waits for the next sign-in. Being taken from the login page to home
/// on sign-in is not moving: that is the usual case.
Future<void> offerPasswordIfNeeded(GoRouter router, PasswordAccount a) async {
  if (_offering) return;
  _offering = true;
  try {
    String location() {
      final uri = router.routeInformationProvider.value.uri;
      return uri.path == '/login' ? '/' : uri.toString();
    }
    final start = location();
    if (!await shouldOfferPassword(a)) return;
    final here = location();
    if (here != start) return;
    try {
      await a.markOffered();
    } catch (_) {
      // Not marked means it could be offered at every sign-in: skip it instead.
      return;
    }
    final next = (here == '/' || here.startsWith('/password')) ? '' : '&next=${Uri.encodeComponent(here)}';
    router.go('/password?first=1$next');
  } finally {
    _offering = false;
  }
}

bool _offering = false;

/// Choosing a password: offered once after the first sign-in ([first]), and
/// reachable from the profile to set or change it.
class PasswordScreen extends StatefulWidget {
  const PasswordScreen({super.key, this.first = false, this.next, this.account});

  /// Where the person was going when the offer came; the page returns there.
  final String? next;

  final bool first;
  final PasswordAccount? account;

  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  final _password = TextEditingController();
  late final PasswordAccount _account = widget.account ?? const SupabasePasswordAccount();
  late final _email = TextEditingController(text: _account.email ?? '');
  bool _show = false;
  bool _busy = false;
  bool _refused = false;
  bool? _has;

  @override
  void initState() {
    super.initState();
    _account.hasPassword().then((v) {
      if (mounted) setState(() => _has = v);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _password.dispose();
    _email.dispose();
    super.dispose();
  }

  String get _after => (widget.next != null && widget.next!.startsWith('/')) ? widget.next! : '/';

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final router = GoRouter.of(context);
    if (!meetsPasswordRule(_password.text)) {
      setState(() => _refused = true);
      return;
    }
    setState(() {
      _busy = true;
      _refused = false;
    });
    try {
      await _account.setPassword(_password.text);
      // Lets the browser offer to save it (leaving without saving cancels).
      TextInput.finishAutofillContext();
      messenger?.showSnackBar(SnackBar(content: Text(l.passwordSaved)));
      if (!mounted) return;
      if (widget.first) {
        router.go(_after);
      } else if (router.canPop()) {
        router.pop();
      } else {
        router.go('/');
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      if (e.code == 'weak_password') {
        setState(() => _refused = true);
      } else {
        showError(context, e);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final title = widget.first ? l.passwordOfferTitle : (_has == true ? l.passwordChange : l.passwordSet);
    return LayoutBuilder(
      builder: (context, box) {
        final side = box.maxWidth < 420 ? 24.0 : 44.0;
        return PageScroll(
          maxWidth: 460,
          sides: (left: side, right: side),
          children: [
            PageTitle(title),
            if (widget.first) Lines(l.passwordOfferText),
            Lines(l.passwordRule, style: _refused ? n.small.copyWith(color: n.error) : n.small),
            AutofillGroup(
              onDisposeAction: AutofillContextAction.cancel,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Whose password it is, for password managers; not editable.
                  if (_email.text.isNotEmpty)
                    OnRules(
                      child: RuledField(
                        key: const ValueKey('email'),
                        controller: _email,
                        label: l.email,
                        enabled: false,
                        autofillHints: const [AutofillHints.username],
                      ),
                    ),
                  OnRules(
                    child: RuledField(
                      key: const ValueKey('password'),
                      controller: _password,
                      label: l.password,
                      obscureText: !_show,
                      keyboardType: TextInputType.visiblePassword,
                      textCapitalization: TextCapitalization.none,
                      autofillHints: const [AutofillHints.newPassword],
                      textInputAction: TextInputAction.done,
                      onChanged: (_) {
                        if (_refused) setState(() => _refused = false);
                      },
                      onSubmitted: (_) => _busy ? null : _save(),
                      suffix: IconButton(
                        padding: EdgeInsets.zero,
                        iconSize: 20,
                        tooltip: l.passwordShow,
                        icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                        onPressed: () => setState(() => _show = !_show),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Gap(),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(onPressed: _busy ? null : _save, child: Text(l.passwordSave)),
            ),
            if (widget.first) ...[
              const Gap(),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(onPressed: () => context.go(_after), child: Text(l.passwordNotNow)),
              ),
            ],
          ],
        );
      },
    );
  }
}
