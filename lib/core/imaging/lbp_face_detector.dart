import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:scapematch/core/imaging/face_box.dart';

/// Detector LBP do OpenCV (`lbpcascade_frontalface`), licença Apache 2.0.
///
/// A cascade oficial do pico não entra: a licença dela impede uso comercial
/// sem autorização. Esta é o fallback quando o navegador não tem FaceDetector.
class LbpFaceDetector {
  LbpFaceDetector._(this._cascade);

  final _LbpCascade _cascade;

  factory LbpFaceDetector.parse(String xml) {
    return LbpFaceDetector._(_LbpCascade.parse(xml));
  }

  /// Rostos na foto já orientada. Lista vazia quando não há rosto frontal.
  List<FaceBox> detect(img.Image image) {
    if (image.width < 24 || image.height < 24) return const [];
    final longest = math.max(image.width, image.height);
    final scale = longest > 360 ? 360 / longest : 1.0;
    final work = scale < 1
        ? img.copyResize(
            image,
            width: math.max(24, (image.width * scale).round()),
            interpolation: img.Interpolation.linear,
          )
        : image;
    final gray = _gray(work);
    final found = _scan(gray, work.width, work.height);
    if (scale == 1) return found;
    final inv = 1 / scale;
    return [
      for (final face in found)
        FaceBox(
          left: face.left * inv,
          top: face.top * inv,
          width: face.width * inv,
          height: face.height * inv,
          score: face.score,
        ),
    ];
  }

  List<FaceBox> _scan(Uint8List gray, int width, int height) {
    final hits = <_Hit>[];
    var factor = 1.0;
    const stepFactor = 1.2;
    while (true) {
      final win = (24 * factor).round();
      if (win > width || win > height) break;
      final scaledW = math.max(24, (width / factor).round());
      final scaledH = math.max(24, (height / factor).round());
      final scaled = factor == 1
          ? gray
          : _resizeGray(gray, width, height, scaledW, scaledH);
      final integral = _integral(scaled, scaledW, scaledH);
      final yStep = factor >= 2 ? 1 : 2;
      for (var y = 0; y + 24 <= scaledH; y += yStep) {
        for (var x = 0; x + 24 <= scaledW; x += yStep) {
          if (_cascade.passes(integral, scaledW + 1, x, y)) {
            hits.add(
              _Hit(
                x: (x * factor).round(),
                y: (y * factor).round(),
                side: win,
              ),
            );
          }
        }
      }
      factor *= stepFactor;
    }
    return _group(hits);
  }
}

class _Hit {
  const _Hit({required this.x, required this.y, required this.side});
  final int x;
  final int y;
  final int side;
}

class _LbpCascade {
  _LbpCascade({
    required this.features,
    required this.stages,
  });

  final List<_LbpFeature> features;
  final List<_LbpStage> stages;

  factory _LbpCascade.parse(String xml) {
    final features = <_LbpFeature>[];
    final featureBlock = RegExp(
      r'<features>([\s\S]*)</features>',
    ).firstMatch(xml);
    if (featureBlock == null) {
      throw const FormatException('cascade LBP sem features');
    }
    for (final match in RegExp(
      r'<rect>\s*([0-9]+)\s+([0-9]+)\s+([0-9]+)\s+([0-9]+)\s*</rect>',
    ).allMatches(featureBlock.group(1)!)) {
      features.add(
        _LbpFeature(
          x: int.parse(match.group(1)!),
          y: int.parse(match.group(2)!),
          cellW: int.parse(match.group(3)!),
          cellH: int.parse(match.group(4)!),
        ),
      );
    }

    final stages = <_LbpStage>[];
    final stagesBlock = RegExp(r'<stages>([\s\S]*)</stages>').firstMatch(xml);
    if (stagesBlock == null) {
      throw const FormatException('cascade LBP sem stages');
    }
    final stageChunks = stagesBlock.group(1)!.split('<!-- stage');
    for (final chunk in stageChunks.skip(1)) {
      final threshold = double.parse(
        RegExp(r'<stageThreshold>\s*([^<]+)</stageThreshold>')
            .firstMatch(chunk)!
            .group(1)!
            .trim(),
      );
      final stumps = <_LbpStump>[];
      final trees = chunk.split('<internalNodes>');
      for (final tree in trees.skip(1)) {
        final nodeText = tree.split('</internalNodes>').first;
        final nums = nodeText
            .trim()
            .split(RegExp(r'\s+'))
            .map(int.parse)
            .toList();
        if (nums.length < 11) {
          throw const FormatException('nó LBP incompleto');
        }
        final leafText = tree
            .split('<leafValues>')
            .last
            .split('</leafValues>')
            .first;
        final leaves = leafText
            .trim()
            .split(RegExp(r'\s+'))
            .map(double.parse)
            .toList();
        stumps.add(
          _LbpStump(
            featureIdx: nums[2],
            subset: Int32List.fromList(nums.sublist(3, 11)),
            left: leaves[0],
            right: leaves[1],
          ),
        );
      }
      stages.add(_LbpStage(threshold: threshold, stumps: stumps));
    }
    if (features.isEmpty || stages.isEmpty) {
      throw const FormatException('cascade LBP vazia');
    }
    return _LbpCascade(features: features, stages: stages);
  }

  bool passes(Int32List integral, int stride, int originX, int originY) {
    for (final stage in stages) {
      var sum = 0.0;
      for (final stump in stage.stumps) {
        final code = features[stump.featureIdx].code(
          integral,
          stride,
          originX,
          originY,
        );
        final bit = stump.subset[code >> 5] & (1 << (code & 31));
        sum += bit != 0 ? stump.left : stump.right;
      }
      if (sum < stage.threshold) return false;
    }
    return true;
  }
}

class _LbpStage {
  const _LbpStage({required this.threshold, required this.stumps});
  final double threshold;
  final List<_LbpStump> stumps;
}

class _LbpStump {
  const _LbpStump({
    required this.featureIdx,
    required this.subset,
    required this.left,
    required this.right,
  });
  final int featureIdx;
  final Int32List subset;
  final double left;
  final double right;
}

class _LbpFeature {
  const _LbpFeature({
    required this.x,
    required this.y,
    required this.cellW,
    required this.cellH,
  });

  final int x;
  final int y;
  final int cellW;
  final int cellH;

  int code(Int32List integral, int stride, int originX, int originY) {
    final sums = List<int>.filled(9, 0);
    for (var row = 0; row < 3; row++) {
      for (var col = 0; col < 3; col++) {
        sums[row * 3 + col] = _rectSum(
          integral,
          stride,
          originX + x + col * cellW,
          originY + y + row * cellH,
          cellW,
          cellH,
        );
      }
    }
    final center = sums[4];
    var value = 0;
    if (sums[0] >= center) value |= 128;
    if (sums[1] >= center) value |= 64;
    if (sums[2] >= center) value |= 32;
    if (sums[5] >= center) value |= 16;
    if (sums[8] >= center) value |= 8;
    if (sums[7] >= center) value |= 4;
    if (sums[6] >= center) value |= 2;
    if (sums[3] >= center) value |= 1;
    return value;
  }
}

int _rectSum(
  Int32List integral,
  int stride,
  int x,
  int y,
  int w,
  int h,
) {
  final a = integral[y * stride + x];
  final b = integral[y * stride + x + w];
  final c = integral[(y + h) * stride + x];
  final d = integral[(y + h) * stride + x + w];
  return d - b - c + a;
}

Uint8List _gray(img.Image image) {
  final out = Uint8List(image.width * image.height);
  var i = 0;
  for (final pixel in image) {
    out[i++] = img.getLuminance(pixel).round().clamp(0, 255);
  }
  return out;
}

Uint8List _resizeGray(
  Uint8List src,
  int srcW,
  int srcH,
  int dstW,
  int dstH,
) {
  final out = Uint8List(dstW * dstH);
  for (var y = 0; y < dstH; y++) {
    final sy = math.min(srcH - 1, (y * srcH / dstH).floor());
    for (var x = 0; x < dstW; x++) {
      final sx = math.min(srcW - 1, (x * srcW / dstW).floor());
      out[y * dstW + x] = src[sy * srcW + sx];
    }
  }
  return out;
}

Int32List _integral(Uint8List gray, int width, int height) {
  final stride = width + 1;
  final integral = Int32List(stride * (height + 1));
  for (var y = 1; y <= height; y++) {
    var row = 0;
    for (var x = 1; x <= width; x++) {
      row += gray[(y - 1) * width + (x - 1)];
      integral[y * stride + x] = integral[(y - 1) * stride + x] + row;
    }
  }
  return integral;
}

List<FaceBox> _group(List<_Hit> hits) {
  if (hits.isEmpty) return const [];
  final used = List<bool>.filled(hits.length, false);
  final faces = <FaceBox>[];
  for (var i = 0; i < hits.length; i++) {
    if (used[i]) continue;
    var x = hits[i].x.toDouble();
    var y = hits[i].y.toDouble();
    var side = hits[i].side.toDouble();
    var n = 1;
    used[i] = true;
    for (var j = i + 1; j < hits.length; j++) {
      if (used[j]) continue;
      if (_iou(hits[i], hits[j]) < 0.3) continue;
      used[j] = true;
      x += hits[j].x;
      y += hits[j].y;
      side += hits[j].side;
      n += 1;
    }
    if (n < 2) continue;
    faces.add(
      FaceBox(
        left: x / n,
        top: y / n,
        width: side / n,
        height: side / n,
        score: n.toDouble(),
      ),
    );
  }
  return faces;
}

double _iou(_Hit a, _Hit b) {
  final left = math.max(a.x, b.x);
  final top = math.max(a.y, b.y);
  final right = math.min(a.x + a.side, b.x + b.side);
  final bottom = math.min(a.y + a.side, b.y + b.side);
  final w = right - left;
  final h = bottom - top;
  if (w <= 0 || h <= 0) return 0;
  final inter = w * h;
  final union = a.side * a.side + b.side * b.side - inter;
  if (union <= 0) return 0;
  return inter / union;
}
