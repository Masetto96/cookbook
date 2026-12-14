import 'package:material_ui/material_ui.dart';

import '../../data/repository.dart';
import '../../l10n/app_localizations.dart';
import 'dialogs.dart';
import 'paper.dart';

/// Asks why, and for a note if there is one to add. The reason is one of
/// 'offensive', 'spam', 'illegal', 'other'; the note is null when empty.
/// Null when cancelled.
Future<({String reason, String? note})?> showReportDialog(BuildContext context, {String? title}) =>
    showDialog<({String reason, String? note})>(context: context, builder: (_) => _ReportDialog(title: title));

/// Asks what's wrong, sends the report for [kind] / [targetId] and thanks.
Future<void> reportWithDialog(BuildContext context, ReportKind kind, String targetId, {String? title}) async {
  final l = AppLocalizations.of(context);
  final answer = await showReportDialog(context, title: title);
  if (answer == null || !context.mounted) return;
  try {
    await Repository.instance.report(kind, targetId, reason: answer.reason, note: answer.note);
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l.reportThanks)));
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({this.title});

  final String? title;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _note = TextEditingController();
  String? _reason;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title ?? l.reportTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.reportIntro),
            const SizedBox(height: 8),
            WordChoice<String>(
              options: [
                ('offensive', l.reportReasonOffensive),
                ('spam', l.reportReasonSpam),
                ('illegal', l.reportReasonIllegal),
                ('other', l.reportReasonOther),
              ],
              selected: _reason,
              onSelected: (v) => setState(() => _reason = v),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              minLines: 2,
              maxLines: 5,
              maxLength: 500,
              decoration: InputDecoration(hintText: l.reportReasonHint),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.cancel)),
        FilledButton(
          onPressed: _reason == null
              ? null
              : () {
                  final note = _note.text.trim();
                  Navigator.of(context).pop((reason: _reason!, note: note.isEmpty ? null : note));
                },
          child: Text(l.reportSend),
        ),
      ],
    );
  }
}
