import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'password_screen.dart';
import 'session.dart';
import 'theme.dart';
import 'widgets/dialogs.dart';
import 'widgets/paper.dart';

/// The name new members get until they pick one (set by the database).
const placeholderName = 'Cook';

/// After signing in: a member who has not picked a name yet is taken to the
/// page that asks for it. Like the password offer, someone who went to
/// another page meanwhile is brought back there afterwards ([NameScreen.next]).
/// Reads [myProfile], so reload it first.
Future<void> askForNameIfNeeded(GoRouter router) async {
  final me = myProfile.value;
  if (me == null || me.nameChosen) return;
  final uri = router.routeInformationProvider.value.uri;
  if (uri.path == '/name') return;
  final here = uri.path == '/login' || uri.path == '/' ? '' : '?next=${Uri.encodeComponent(uri.toString())}';
  router.go('/name$here');
}

/// On sign-in and on start-up with a restored session: load my profile, ask a
/// member without a name for one (the name page then offers the password), and
/// otherwise offer the password. One run at a time, so the two triggers can't
/// race and put the password offer before the name.
Future<void> afterSignIn(
  GoRouter router, {
  PasswordAccount account = const SupabasePasswordAccount(),
  Future<void> Function() loadProfile = reloadMyProfile,
}) async {
  if (_runningAfterSignIn) return;
  _runningAfterSignIn = true;
  try {
    await loadProfile();
    await askForNameIfNeeded(router);
    if (myProfile.value?.nameChosen == false) return;
    await offerPasswordIfNeeded(router, account);
  } finally {
    _runningAfterSignIn = false;
  }
}

bool _runningAfterSignIn = false;

/// "What should we call you?": the name shown next to recipes and comments.
class NameScreen extends StatefulWidget {
  const NameScreen({super.key, this.next, this.account});

  /// Where the person was going; the page returns there once the name is saved.
  final String? next;
  final PasswordAccount? account;

  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  late final _name = TextEditingController(text: _current());
  bool _busy = false;
  bool _refused = false;

  /// The current name, unless it is still the placeholder.
  static String _current() {
    final name = myProfile.value?.displayName.trim() ?? '';
    return name == placeholderName ? '' : name;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _after => (widget.next != null && widget.next!.startsWith('/')) ? widget.next! : '/';

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _refused = true);
      announce(context, AppLocalizations.of(context).nameRequired);
      return;
    }
    final router = GoRouter.of(context);
    setState(() {
      _busy = true;
      _refused = false;
    });
    try {
      await Repository.instance.updateMyProfile(displayName: name, nameChosen: true);
      await reloadMyProfile();
      if (!mounted) return;
      router.go(_after);
      offerPasswordIfNeeded(router, widget.account ?? const SupabasePasswordAccount());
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
    return LayoutBuilder(
      builder: (context, box) {
        final side = box.maxWidth < 420 ? 24.0 : 44.0;
        return PageScroll(
          maxWidth: 460,
          sides: (left: side, right: side),
          children: [
            PageTitle(l.nameTitle),
            Lines(l.nameIntro),
            OnRules(
              child: RuledField(
                key: const ValueKey('name'),
                controller: _name,
                label: l.displayName,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) {
                  if (_refused) setState(() => _refused = false);
                },
                onSubmitted: (_) => _busy ? null : _save(),
              ),
            ),
            if (_refused) Lines(l.nameRequired, style: n.small.copyWith(color: n.error, fontWeight: FontWeight.w800)),
            const Gap(),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(onPressed: _busy ? null : _save, child: Text(l.save)),
            ),
          ],
        );
      },
    );
  }
}
