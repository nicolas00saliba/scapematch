/// Retângulo de um rosto, em pixels da foto já orientada.
class FaceBox {
  const FaceBox({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.score = 1,
  });

  final double left;
  final double top;
  final double width;
  final double height;
  final double score;

  double get right => left + width;
  double get bottom => top + height;
  double get area => width * height;
  double get centerX => left + width / 2;
  double get centerY => top + height / 2;
}
