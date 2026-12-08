import 'dart:typed_data';

import 'resume_files_stub.dart'
    if (dart.library.js_interop) 'resume_files_web.dart'
    as impl;

/// Saving and opening résumé files in the browser. Nothing is uploaded:
/// a save is a browser download, an open reads a file the learner chose.
abstract class ResumeFiles {
  /// Starts a download of [bytes] as [fileName]. False if the browser
  /// refused.
  Future<bool> download(Uint8List bytes, String fileName, String mimeType);

  /// Opens the file chooser for one JSON file. Null when cancelled.
  Future<Uint8List?> pickJson({int maxBytes = 1024 * 1024});

  bool get available;
}

class BrowserResumeFiles implements ResumeFiles {
  const BrowserResumeFiles();

  @override
  bool get available => impl.available;

  @override
  Future<bool> download(Uint8List bytes, String fileName, String mimeType) =>
      impl.download(bytes, fileName, mimeType);

  @override
  Future<Uint8List?> pickJson({int maxBytes = 1024 * 1024}) =>
      impl.pickJson(maxBytes: maxBytes);
}
