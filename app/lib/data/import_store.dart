import 'dart:convert';
import 'dart:math';

import 'import_slot.dart';
import 'recipe_draft.dart';

/// The latest imported recipe, kept for this browser tab so that a reload or
/// back/forward on the web (which drop go_router's extra) can fill the editor
/// again. One at a time: a newer import replaces it, saving forgets it.

final _random = Random();
const _alphabet = '0123456789abcdefghijklmnopqrstuvwxyz';

/// A short id for an import, to put in the editor's address.
String newImportId() => String.fromCharCodes([for (var i = 0; i < 8; i++) _alphabet.codeUnitAt(_random.nextInt(36))]);

/// Keeps [imported] under [id], in place of any earlier import.
void keepImport(String id, ImportedDraft imported) =>
    writeImportSlot(jsonEncode({'id': id, 'imported': imported.toJson()}));

/// The import kept under [id], or null: none kept, another one, or unreadable.
ImportedDraft? keptImport(String? id) {
  if (id == null) return null;
  final raw = readImportSlot();
  if (raw == null) return null;
  try {
    final slot = jsonDecode(raw);
    if (slot is! Map<String, dynamic> || slot['id'] != id) return null;
    final imported = slot['imported'];
    return imported is Map<String, dynamic> ? ImportedDraft.fromJson(imported) : null;
  } catch (_) {
    return null;
  }
}

/// Empties the slot.
void forgetImport() => writeImportSlot(null);
