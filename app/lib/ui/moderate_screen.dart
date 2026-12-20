import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../l10n/app_localizations.dart';
import 'theme.dart';
import 'widgets/dialogs.dart';
import 'widgets/paper.dart';

/// The page behind the links in a report email. Opening it only reads: the
/// moderator decides by tapping. [token] comes from `?t=`; [action] from `?a=`
/// ('hide' or 'keep') only decides which button is the filled one.
class ModerateScreen extends StatefulWidget {
  const ModerateScreen({super.key, required this.token, this.action});

  final String? token;
  final String? action;

  @override
  State<ModerateScreen> createState() => _ModerateScreenState();
}

class _ModerateScreenState extends State<ModerateScreen> {
  ModerationReport? _report;
  bool _bad = false;
  bool _busy = false;
  bool _done = false;
  String _reason = 'other';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = widget.token;
    if (token == null || token.isEmpty) {
      setState(() => _bad = true);
      return;
    }
    try {
      final r = await Repository.instance.moderationReport(token);
      if (!mounted) return;
      setState(() {
        _report = r;
        if (const ['offensive', 'spam', 'illegal', 'other'].contains(r.reason)) _reason = r.reason!;
      });
    } catch (e) {
      if (!mounted) return;
      if (isBadToken(e)) {
        setState(() => _bad = true);
      } else {
        showError(context, e);
      }
    }
  }

  Future<void> _send(String action) async {
    if (_busy || _done) return;
    setState(() => _busy = true);
    try {
      await Repository.instance.moderate(widget.token!, action, reason: action == 'hide' ? _reason : null);
      if (mounted) setState(() => _done = true);
    } catch (e) {
      if (!mounted) return;
      if (isBadToken(e)) {
        setState(() => _bad = true);
      } else {
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final n = context.notebook;
    final r = _report;
    final emphasiseKeep = widget.action == 'keep';

    Widget button(String label, String action, {required bool filled}) {
      final onPressed = _busy || _done ? null : () => _send(action);
      return filled ? FilledButton(onPressed: onPressed, child: Text(label)) : OutlinedButton(onPressed: onPressed, child: Text(label));
    }

    return PageScroll(
      maxWidth: 520,
      sides: (left: 24, right: 24),
      children: [
        PageTitle(l.moderateTitle),
        if (_bad)
          Lines(l.moderateBadLink)
        else if (r != null) ...[
          SectionHeading(r.authorName),
          Lines(r.excerpt),
          if (r.note != null && r.note!.isNotEmpty) Lines(r.note!, style: n.small),
          const Gap(),
          if (_done)
            Lines(l.moderateDone, style: n.body.copyWith(fontWeight: FontWeight.w800))
          else if (r.hidden)
            Align(alignment: Alignment.centerLeft, child: button(l.moderateUnhide, 'unhide', filled: true))
          else ...[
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
            const Gap(),
            Wrap(spacing: 12, runSpacing: 8, children: [
              button(l.moderateHide, 'hide', filled: !emphasiseKeep),
              button(l.moderateKeep, 'keep', filled: emphasiseKeep),
            ]),
          ],
        ],
      ],
    );
  }
}
