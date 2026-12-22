import 'dart:typed_data';

import 'package:scapematch/core/sharing/save_bytes.dart';

Future<bool> sharePngImpl({
  required String filename,
  required Uint8List bytes,
}) {
  return saveBytes(filename: filename, bytes: bytes, mime: 'image/png');
}
