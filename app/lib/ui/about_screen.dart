import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/cook_avatar.dart';
import 'widgets/dialogs.dart';
import 'widgets/paper.dart';

/// "What is this?", written on the notebook's back cover like the blurb on
/// the back of a book: a short note about the cookbook, a place to tell
/// whoever made it what you think, and the logo at the foot.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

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
            PageTitle(l.tabAbout),
            Lines(l.aboutBody),
            const Gap(2),
            const FeedbackNote(),
            const Gap(2),
            OnRules(centre: true, child: Center(child: AppLogo(size: 40, color: n.pencil))),
          ],
        );
      },
    );
  }
}

/// Longest feedback the database accepts.
const maxFeedbackLength = 2000;

/// "Tell us what you think": a few lines that only the app's maker reads.
class FeedbackNote extends StatefulWidget {
  const FeedbackNote({super.key, this.send});

  /// Sends the text; defaults to [Repository.sendFeedback].
  final Future<void> Function(String body)? send;

  @override
  State<FeedbackNote> createState() => _FeedbackNoteState();
}

class _FeedbackNoteState extends State<FeedbackNote> {
  final _text = TextEditingController();
  bool _sending = false;
  bool _sent = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty) return;
    setState(() => _sending = true);
    try {
      await (widget.send ?? Repository.instance.sendFeedback)(body);
      _text.clear();
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final empty = _text.text.trim().isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(l.feedbackHeading),
        Lines(l.feedbackWho, style: n.small),
        RuledField(
          controller: _text,
          hint: l.feedbackHint,
          minLines: 4,
          maxLines: null,
          maxLength: maxFeedbackLength,
          onChanged: (_) => setState(() => _sent = false),
        ),
        const Gap(),
        OnRules(
          child: Row(
            children: [
              FilledButton(
                onPressed: empty || _sending ? null : _send,
                child: Text(l.feedbackSend),
              ),
              const SizedBox(width: 16),
              if (_sent)
                Flexible(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(l.feedbackThanks, style: n.bodyItalic.copyWith(height: 1.3)),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
