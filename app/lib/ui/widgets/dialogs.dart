import 'package:material_ui/material_ui.dart';

import '../../data/repository.dart';
import '../../l10n/app_localizations.dart';

/// Small reusable text prompt dialog.
Future<String?> askForText(BuildContext context, String title, {String initial = ''}) {
  final controller = TextEditingController(text: initial);
  final l = AppLocalizations.of(context);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        onSubmitted: (v) => Navigator.pop(context, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.cancel)),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          child: Text(l.save),
        ),
      ],
    ),
  );
}

/// Yes/no confirmation; returns true when confirmed.
Future<bool> confirm(BuildContext context, String title, {String? confirmLabel}) async {
  final l = AppLocalizations.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.cancel)),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(confirmLabel ?? l.delete)),
      ],
    ),
  );
  return ok == true;
}

/// What to tell the person about [error], in plain words.
/// A word refused by the database's word filter is named.
String errorMessage(AppLocalizations l, Object? error) {
  if (error != null) {
    switch (dailyLimitOf(error)) {
      case 'recipes':
        return l.dailyLimitRecipes;
      case 'comments':
        return l.dailyLimitComments;
      case 'reports':
        return l.dailyLimitReports;
      case 'feedback':
        return l.dailyLimitFeedback;
    }
  }
  final word = error == null ? null : bannedWordOf(error);
  if (word == null) return l.genericError;
  return word.isEmpty ? l.bannedWordGeneric : l.bannedWord(word);
}

void showError(BuildContext context, [Object? error]) {
  if (error != null) debugPrint('Error: $error');
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(errorMessage(AppLocalizations.of(context), error))),
  );
}
