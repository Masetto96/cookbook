import 'package:material_ui/material_ui.dart';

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

void showError(BuildContext context, [Object? error]) {
  if (error != null) debugPrint('Error: $error');
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(AppLocalizations.of(context).genericError)),
  );
}
