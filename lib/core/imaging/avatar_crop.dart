import 'dart:math' as math;

import 'package:scapematch/core/imaging/face_box.dart';

/// Quadrado de recorte, em pixels da foto original.
class AvatarCrop {
  const AvatarCrop({required this.left, required this.top, required this.side});

  final int left;
  final int top;
  final int side;

  int get right => left + side;
  int get bottom => top + side;

  bool containsBox(FaceBox face, {double slack = 0.5}) {
    return face.left + slack >= left &&
        face.top + slack >= top &&
        face.right - slack <= right &&
        face.bottom - slack <= bottom;
  }
}

/// Escolhe o rosto principal: o maior e, no empate, o mais perto do centro.
FaceBox? primaryFace(List<FaceBox> faces, int width, int height) {
  if (faces.isEmpty) return null;
  final cx = width / 2;
  final cy = height / 2;
  FaceBox best = faces.first;
  for (final face in faces.skip(1)) {
    final areaDelta = face.area - best.area;
    if (areaDelta > 1) {
      best = face;
      continue;
    }
    if (areaDelta < -1) continue;
    final bestDist = _dist2(best.centerX, best.centerY, cx, cy);
    final faceDist = _dist2(face.centerX, face.centerY, cx, cy);
    if (faceDist < bestDist) best = face;
  }
  return best;
}

/// Quadrado que cabe o rosto com folga, sem sair da foto.
///
/// Sem rosto, o recorte é o maior quadrado centrado. Em foto em pé ele
/// sobe um pouco, para o terço de cima de um retrato entrar no círculo.
AvatarCrop avatarCropRect({
  required int width,
  required int height,
  List<FaceBox> faces = const [],
}) {
  final maxSide = math.min(width, height);
  if (maxSide < 1) {
    return const AvatarCrop(left: 0, top: 0, side: 1);
  }
  final face = primaryFace(faces, width, height);
  if (face == null) {
    return _portraitCrop(width, height, maxSide);
  }

  final padX = face.width * 0.42;
  final padTop = face.height * 0.55;
  final padBottom = face.height * 0.38;
  var left = face.left - padX;
  var top = face.top - padTop;
  var right = face.right + padX;
  var bottom = face.bottom + padBottom;

  var side = math.max(right - left, bottom - top);
  // O círculo corta os cantos do quadrado. A folga extra segura testa e queixo.
  side = math.max(side, math.max(face.width, face.height) * 1.85);
  side = math.min(side, maxSide.toDouble());

  var cropLeft = (left + right) / 2 - side / 2;
  var cropTop = (top + bottom) / 2 - side / 2;
  cropLeft = cropLeft.clamp(0, width - side);
  cropTop = cropTop.clamp(0, height - side);

  // Se o rosto ainda vaza, empurra o quadrado para cobri-lo.
  if (face.left < cropLeft) cropLeft = face.left;
  if (face.top < cropTop) cropTop = face.top;
  if (face.right > cropLeft + side) cropLeft = face.right - side;
  if (face.bottom > cropTop + side) cropTop = face.bottom - side;
  cropLeft = cropLeft.clamp(0, width - side);
  cropTop = cropTop.clamp(0, height - side);

  final sidePx = side.round().clamp(1, maxSide);
  return AvatarCrop(
    left: cropLeft.round().clamp(0, width - sidePx),
    top: cropTop.round().clamp(0, height - sidePx),
    side: sidePx,
  );
}

AvatarCrop _portraitCrop(int width, int height, int side) {
  final left = ((width - side) / 2).round();
  final int top;
  if (height > width) {
    top = ((height - side) * 0.18).round().clamp(0, height - side);
  } else {
    top = ((height - side) / 2).round();
  }
  return AvatarCrop(left: left, top: top, side: side);
}

double _dist2(double x1, double y1, double x2, double y2) {
  final dx = x1 - x2;
  final dy = y1 - y2;
  return dx * dx + dy * dy;
}
