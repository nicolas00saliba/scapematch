import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:scapematch/core/imaging/face_box.dart';
import 'package:scapematch/core/imaging/lbp_face_detector.dart';

LbpFaceDetector? _cached;

/// Fora da web não há FaceDetector. O detector LBP embutido cobre o recorte.
Future<List<FaceBox>> detectProfileFaces(img.Image image) async {
  try {
    final detector = _cached ??= LbpFaceDetector.parse(
      await rootBundle.loadString('assets/imaging/lbpcascade_frontalface.xml'),
    );
    return detector.detect(image);
  } on Object {
    return const [];
  }
}
