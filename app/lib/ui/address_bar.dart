/// Tidying the address bar after an email link has been used.
///
/// Web: replaces the history entry with the same address minus the query, so a
/// used link isn't kept in the bar or reloaded. Elsewhere: does nothing.
library;

export 'address_bar_stub.dart' if (dart.library.js_interop) 'address_bar_web.dart';
