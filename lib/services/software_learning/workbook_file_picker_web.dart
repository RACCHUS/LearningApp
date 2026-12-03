import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'workbook_file_picker.dart';

bool get pickerAvailable => true;

Future<PickedWorkbook?> pickWorkbookFile({required int maxBytes}) {
  final completer = Completer<PickedWorkbook?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept =
        '.xlsx,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  input.style.display = 'none';
  web.document.body?.append(input);

  void finish(PickedWorkbook? picked) {
    input.remove();
    if (!completer.isCompleted) completer.complete(picked);
  }

  input.addEventListener(
    'change',
    ((web.Event _) {
      final file = input.files?.item(0);
      if (file == null) return finish(null);
      if (file.size > maxBytes) {
        // Too large to check: say so without reading it.
        return finish(PickedWorkbook(name: file.name, size: file.size));
      }
      file.arrayBuffer().toDart.then(
        (buffer) => finish(
          PickedWorkbook(
            name: file.name,
            size: file.size,
            bytes: buffer.toDart.asUint8List(),
          ),
        ),
        onError: (Object _) => finish(null),
      );
    }).toJS,
  );
  input.addEventListener('cancel', ((web.Event _) => finish(null)).toJS);
  input.click();
  return completer.future;
}
