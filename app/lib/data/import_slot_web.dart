import 'package:web/web.dart' as web;

const _key = 'cookbook.import';

/// What [writeImportSlot] last wrote in this tab, or null. Lasts through a
/// reload; closing the tab empties it.
String? readImportSlot() {
  try {
    return web.window.sessionStorage.getItem(_key);
  } catch (_) {
    return null; // storage switched off
  }
}

/// Keeps [value] in this tab; null empties the slot.
void writeImportSlot(String? value) {
  try {
    if (value == null) {
      web.window.sessionStorage.removeItem(_key);
    } else {
      web.window.sessionStorage.setItem(_key, value);
    }
  } catch (_) {
    // Storage full or switched off: a reload then loses the import, as before.
  }
}
