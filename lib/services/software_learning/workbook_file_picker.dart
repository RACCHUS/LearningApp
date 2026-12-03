import 'dart:typed_data';

import 'workbook_file_picker_stub.dart'
    if (dart.library.js_interop) 'workbook_file_picker_web.dart'
    as impl;

/// A file the learner chose from their device. It stays in memory on this
/// device until it is uploaded for checking; nothing is written to storage.
class PickedWorkbook {
  const PickedWorkbook({required this.name, required this.size, this.bytes});

  final String name;
  final int size;

  /// null when the file is larger than the limit: it is not read at all.
  final Uint8List? bytes;
}

typedef WorkbookPicker =
    Future<PickedWorkbook?> Function({required int maxBytes});

/// Whether this build can open a file chooser (the web app can).
bool get workbookPickerAvailable => impl.pickerAvailable;

/// Opens the device's file chooser for one `.xlsx` file. Returns null when
/// the learner cancels.
Future<PickedWorkbook?> pickWorkbookFile({required int maxBytes}) =>
    impl.pickWorkbookFile(maxBytes: maxBytes);
