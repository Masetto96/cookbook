/// Closing or reloading the tab while something would be lost.
///
/// Web: the browser asks first, in its own words. Elsewhere: does nothing.
library;

export 'page_unload_stub.dart' if (dart.library.js_interop) 'page_unload_web.dart';
