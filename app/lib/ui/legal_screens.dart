import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/paper.dart';

/// What we keep about people, and who helps. Opened from the login screen and
/// from About, signed in or not.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return _LegalPage(
      title: l.privacyTitle,
      sections: [
        (l.privacyWhoHeading, l.privacyWho),
        (l.privacyWhatHeading, l.privacyWhat),
        (l.privacyHelpersHeading, l.privacyHelpers),
        (l.privacyVisibleHeading, l.privacyVisible),
        (l.privacyKeepHeading, l.privacyKeep),
        (l.privacyRightsHeading, l.privacyRights),
        (l.privacyNoTrackingHeading, l.privacyNoTracking),
      ],
    );
  }
}

/// The house rules: age, what not to post, what the moderator may do.
class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return _LegalPage(
      title: l.rulesTitle,
      sections: [
        (null, l.rulesAge),
        (null, l.rulesContent),
        (null, l.rulesModeration),
        (null, l.rulesReport),
        (null, l.rulesContact),
      ],
    );
  }
}

/// A page outside the notebook (so it also opens signed out), with a way back.
class _LegalPage extends StatelessWidget {
  const _LegalPage({required this.title, required this.sections});

  final String title;
  final List<(String?, String)> sections;

  void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      // Opened by its address: the redirect sends signed-out people to login.
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    return Scaffold(
      backgroundColor: n.table,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: TextButton.icon(
                  onPressed: () => _back(context),
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: Text(l.back),
                ),
              ),
            ),
            Expanded(
              child: PageScroll(
                maxWidth: 520,
                sides: (left: 24, right: 24),
                children: [
                  PageTitle(title),
                  for (final (heading, body) in sections) ...[
                    if (heading != null) SectionHeading(heading),
                    Lines(body),
                    const Gap(),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
