import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// A fresh temporary file path for the recorder.
Future<String> newRecordingPath(String extension) async {
  final dir = await getTemporaryDirectory();
  return '${dir.path}/voice_recipe_${DateTime.now().microsecondsSinceEpoch}.$extension';
}

/// Reads the recording into memory and deletes the file at once.
/// Returns the bytes and the MIME type (null: decide from the encoder).
Future<(Uint8List, String?)> takeRecording(String path) async {
  final file = File(path);
  try {
    return (await file.readAsBytes(), null);
  } finally {
    await discardRecording(path);
  }
}

/// Deletes the recording, if it is still there.
Future<void> discardRecording(String? path) async {
  if (path == null || path.isEmpty) return;
  try {
    final file = File(path);
    if (await file.exists()) await file.delete();
  } on FileSystemException {
    // Already gone, or the OS will clear its temporary folder.
  }
}
