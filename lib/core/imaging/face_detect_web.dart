import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:scapematch/core/imaging/face_box.dart';
import 'package:scapematch/core/imaging/lbp_face_detector.dart';
import 'package:web/web.dart';

LbpFaceDetector? _cached;

/// FaceDetector do navegador quando existe. Safari e Firefox caem no LBP.
Future<List<FaceBox>> detectProfileFaces(img.Image image) async {
  final native = await _detectWithBrowser(image);
  if (native != null) return native;
  try {
    final detector = _cached ??= LbpFaceDetector.parse(
      await rootBundle.loadString('assets/imaging/lbpcascade_frontalface.xml'),
    );
    return detector.detect(image);
  } on Object {
    return const [];
  }
}

Future<List<FaceBox>?> _detectWithBrowser(img.Image image) async {
  try {
    final ctor = window.getProperty('FaceDetector'.toJS);
    if (ctor == null) return null;
    final options = <String, Object>{
      'fastMode': true,
      'maxDetectedFaces': 8,
    }.jsify();
    final detector = (ctor as JSFunction).callAsConstructor(options);
    if (detector == null) return null;
    final canvas = HTMLCanvasElement()
      ..width = image.width
      ..height = image.height;
    final ctx = canvas.context2D;
    final rgba = image.getBytes(order: img.ChannelOrder.rgba);
    final data = ctx.createImageData(image.width.toJS, image.height);
    data.data.toDart.setAll(0, rgba);
    ctx.putImageData(data, 0, 0);
    final pending = (detector as JSObject).callMethod(
      'detect'.toJS,
      canvas,
    );
    if (pending == null) return null;
    final raw = await (pending as JSPromise).toDart;
    if (raw == null) return const [];
    final list = (raw as JSArray).toDart;
    final faces = <FaceBox>[];
    for (final item in list) {
      final box = (item as JSObject).getProperty('boundingBox'.toJS);
      if (box == null) continue;
      final rect = box as JSObject;
      faces.add(
        FaceBox(
          left: _num(rect, 'x'),
          top: _num(rect, 'y'),
          width: _num(rect, 'width'),
          height: _num(rect, 'height'),
        ),
      );
    }
    return faces;
  } on Object {
    return null;
  }
}

double _num(JSObject object, String key) {
  final value = object.getProperty(key.toJS);
  if (value == null) return 0;
  return (value as JSNumber).toDartDouble;
}
