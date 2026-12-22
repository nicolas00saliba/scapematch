import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:scapematch/core/sharing/save_bytes.dart';

@JS('navigator')
external JSObject get _navigator;

@JS('File')
external JSFunction get _file;

/// Compartilha o PNG. Se o navegador não aceitar arquivo, baixa.
Future<bool> sharePngImpl({
  required String filename,
  required Uint8List bytes,
}) async {
  try {
    final share = _navigator['share'];
    final canShare = _navigator['canShare'];
    if (share != null && canShare != null) {
      final file = _file.callAsConstructor(
        [bytes.toJS].toJS,
        filename.toJS,
        {'type': 'image/png'}.jsify(),
      );
      final data = {
        'files': <JSAny?>[file].toJS,
        'title': 'EscapeMatch',
      }.jsify();
      final allowed = (canShare as JSFunction).callAsFunction(
        _navigator,
        data,
      );
      if (allowed == true) {
        final result = (share as JSFunction).callAsFunction(_navigator, data);
        if (result != null && result.isA<JSPromise>()) {
          await (result as JSPromise).toDart;
        }
        return true;
      }
    }
  } catch (_) {}
  return saveBytes(filename: filename, bytes: bytes, mime: 'image/png');
}
