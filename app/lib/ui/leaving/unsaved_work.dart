import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'page_unload.dart';

/// A recipe being written that leaving its page would lose.
///
/// The editor says while it is open whether it holds unsaved work
/// ([watch]); its routes ask before they are left ([mayLeave], as their
/// onExit), and on the web so does closing or reloading the tab.
class UnsavedWork {
  UnsavedWork._();

  static Object? _owner;
  static bool Function()? _pending;

  /// Set once leaving was confirmed, so the routes left with it (the
  /// editor's and /new around it) do not ask again.
  static bool _letGo = false;

  /// The question on screen, so a second tap does not open a second one.
  static Future<bool>? _asking;

  /// [owner] has unsaved work whenever [pending] says so, until [unwatch].
  static void watch(Object owner, bool Function() pending) {
    _owner = owner;
    _pending = pending;
    _letGo = false;
    _asking = null;
    guardPageUnload(() => hasAny);
  }

  static void unwatch(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _pending = null;
    _letGo = false;
    _asking = null;
    guardPageUnload(null);
  }

  static bool get hasAny => !_letGo && (_pending?.call() ?? false);

  /// True when the page may be left: nothing would be lost, or the person
  /// chose to leave it anyway.
  static FutureOr<bool> mayLeave(BuildContext context) {
    if (!hasAny) return true;
    return _asking ??= _ask(context).whenComplete(() => _asking = null);
  }

  static Future<bool> _ask(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.leaveEditorTitle),
        content: Text(l.leaveEditorBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l.leaveEditorLeave)),
          FilledButton(onPressed: () => Navigator.pop(context, false), child: Text(l.leaveEditorStay)),
        ],
      ),
    );
    if (leave == true) _letGo = true;
    return leave == true;
  }
}
