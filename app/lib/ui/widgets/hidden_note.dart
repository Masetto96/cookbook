import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../l10n/app_localizations.dart';
import '../theme.dart';
import 'paper.dart';

/// What of mine was hidden.
enum HiddenWhat { recipe, comment, profile }

/// A quiet pencil note for authors: the moderator hid this, and why. Only
/// the author ever receives a hidden row, so it is only shown to them.
class HiddenNote extends StatelessWidget {
  const HiddenNote({super.key, required this.reason, required this.what});

  final String reason;
  final HiddenWhat what;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final style = context.notebook.small.copyWith(fontSize: 15);
    final why = switch (hiddenReasonOf(reason)) {
      'offensive' => l.reportReasonOffensive,
      'spam' => l.reportReasonSpam,
      'illegal' => l.reportReasonIllegal,
      _ => l.reportReasonOther,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Lines(l.hiddenBy(why), style: style),
        Lines(what == HiddenWhat.profile ? l.hiddenProfile : l.hiddenAppeal, style: style),
      ],
    );
  }
}
