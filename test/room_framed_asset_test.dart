import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';

void main() {
  test('a moldura larga troca só a capa que tem arquivo de desktop', () {
    expect(
      roomFramedAsset(
        'assets/demo/parceiros/puzzle/acerto.jpg',
        wide: true,
      ),
      'assets/demo/parceiros/puzzle/acerto-wide.jpg',
    );
    expect(
      roomFramedAsset(
        'assets/demo/parceiros/puzzle/operacao-russia.jpg',
        wide: true,
      ),
      'assets/demo/parceiros/puzzle/operacao-russia-wide.jpg',
    );
    expect(
      roomFramedAsset(
        'assets/demo/parceiros/puzzle/acerto.jpg',
        wide: false,
      ),
      'assets/demo/parceiros/puzzle/acerto.jpg',
    );
    expect(
      roomFramedAsset('assets/demo/parceiros/minos/billy.jpg', wide: true),
      'assets/demo/parceiros/minos/billy.jpg',
    );
  });
}
