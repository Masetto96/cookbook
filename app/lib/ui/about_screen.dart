import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/dialogs.dart';
import 'widgets/paper.dart';

/// "What is this?": a short note about the cookbook on the left page, and on
/// the right a place to tell whoever made it what you think.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final note = [PageTitle(l.tabAbout), Lines(l.aboutBody)];
    const feedback = [FeedbackNote()];
    return NotebookPages(
      left: PageScroll(children: note),
      right: const PageScroll(children: [Gap(3), ...feedback]),
      phone: PageScroll(children: [...note, const Gap(2), ...feedback]),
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
