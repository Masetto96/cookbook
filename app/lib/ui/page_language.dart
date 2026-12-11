/// The page's language, for the browser and screen readers.
///
/// Web: sets `<html lang>` to the app's language, so a screen reader reads
/// the page with the right voice. Elsewhere: does nothing.
library;

export 'page_language_stub.dart' if (dart.library.js_interop) 'page_language_web.dart';
