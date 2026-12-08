import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

bool get available => true;

Future<bool> download(Uint8List bytes, String fileName, String mimeType) async {
  try {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: mimeType),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url
      ..download = fileName
      ..style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    // Give the browser time to read the file before the address is freed.
    Timer(const Duration(seconds: 30), () => web.URL.revokeObjectURL(url));
    return true;
  } catch (_) {
    return false;
  }
}

Future<Uint8List?> pickJson({required int maxBytes}) {
  final completer = Completer<Uint8List?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = '.json,application/json';
  input.style.display = 'none';
  web.document.body?.append(input);

  void finish(Uint8List? bytes) {
    input.remove();
    if (!completer.isCompleted) completer.complete(bytes);
  }

  input.addEventListener(
    'change',
    ((web.Event _) {
      final file = input.files?.item(0);
      if (file == null) return finish(null);
      // Too large to be a résumé: not read, and reported as unreadable.
      if (file.size > maxBytes) return finish(Uint8List(0));
      file.arrayBuffer().toDart.then(
        (buffer) => finish(buffer.toDart.asUint8List()),
        onError: (Object _) => finish(null),
      );
    }).toJS,
  );
  input.addEventListener('cancel', ((web.Event _) => finish(null)).toJS);
  input.click();
  return completer.future;
}
