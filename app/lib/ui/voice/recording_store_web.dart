import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// On web the recorder keeps the audio in memory and ignores the path.
Future<String> newRecordingPath(String extension) async => '';

/// Reads the in-memory blob behind [path] (a blob: URL) and releases it.
/// Returns the bytes and the blob's MIME type.
Future<(Uint8List, String?)> takeRecording(String path) async {
  try {
    final response = await web.window.fetch(path.toJS).toDart;
    final blob = await response.blob().toDart;
    final buffer = await blob.arrayBuffer().toDart;
    return (buffer.toDart.asUint8List(), blob.type.isEmpty ? null : blob.type);
  } finally {
    await discardRecording(path);
  }
}

/// Releases the blob, so the browser can free the audio.
Future<void> discardRecording(String? path) async {
  if (path != null && path.startsWith('blob:')) web.URL.revokeObjectURL(path);
}
