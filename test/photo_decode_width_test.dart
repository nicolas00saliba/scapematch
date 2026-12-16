import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/scape_photo.dart';

void main() {
  test('a largura de decode cabe num celular e não passa de 1080', () {
    expect(photoDecodeWidth(300, 3), 900);
    expect(photoDecodeWidth(800, 3), 1080);
    expect(photoDecodeWidth(double.infinity, 2), 720);
    expect(photoDecodeWidth(0, 2), 720);
    expect(photoDecodeWidth(10, 0), 10);
  });
}
