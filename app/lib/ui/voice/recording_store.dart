/// Where a recording lives between "stop" and "upload".
///
/// Mobile: a file in the app's temporary folder, read into memory and deleted
/// straight away. Web: an in-memory blob, read and then released.
library;

export 'recording_store_io.dart' if (dart.library.js_interop) 'recording_store_web.dart';
