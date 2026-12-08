import 'dart:typed_data';

bool get available => false;

Future<bool> download(
  Uint8List bytes,
  String fileName,
  String mimeType,
) async => false;

Future<Uint8List?> pickJson({required int maxBytes}) async => null;
