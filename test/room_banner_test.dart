import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/sample_data.dart';
import 'package:scapematch/core/imaging/room_banner.dart';
import 'package:scapematch/core/ui/scape_photo.dart';

void main() {
  test('os banners oficiais da Synapse pedem a arte inteira', () {
    expect(
      roomPhotoKeepsFullBanner('assets/demo/parceiros/synapse/experimento.jpg'),
      isTrue,
    );
    expect(
      roomPhotoKeepsFullBanner('assets/demo/parceiros/synapse/gama-lab.jpg'),
      isTrue,
    );
    expect(
      roomPhotoKeepsFullBanner('assets/demo/parceiros/puzzle/acerto.jpg'),
      isFalse,
    );
  });

  test('as salas da Synapse usam o banner oficial e mantêm a vertical', () {
    final db = buildSampleDatabase(now: DateTime(2026, 12, 20, 12));
    final rooms = {
      for (final room in db.rooms)
        if (room.houseId == 'arapoti-synapse') room.name: room,
    };
    expect(rooms['Experimento']!.photoAssets, [
      'assets/demo/parceiros/synapse/experimento.jpg',
    ]);
    expect(rooms['Sequestro']!.photoAssets, [
      'assets/demo/parceiros/synapse/sequestro.jpg',
    ]);
    expect(rooms['Box Relíquias do Infinito']!.photoAssets, [
      'assets/demo/parceiros/synapse/box-reliquias-do-infinito.jpg',
    ]);
    expect(rooms['Gama Lab']!.photoAssets, [
      'assets/demo/parceiros/synapse/gama-lab.jpg',
    ]);
    expect(rooms['M4tr1x']!.photoAssets, [
      'assets/demo/parceiros/synapse/m4tr1x.jpg',
    ]);
    expect(rooms['Teerrifier']!.photoAssets, [
      'assets/demo/parceiros/synapse/teerrifier.jpg',
    ]);
    expect(
      rooms['Experimento']!.verticalImagePath,
      'assets/demo/parceiros/verticais/synapse-logo-vertical.jpg',
    );
    expect(
      rooms['Gama Lab']!.verticalImagePath,
      'assets/demo/parceiros/verticais/synapse-gama-lab-vertical.jpg',
    );
    final house = db.houses.firstWhere((item) => item.id == 'arapoti-synapse');
    expect(house.coverImagePath, 'assets/images/venues/synapse-cover.jpg');
  });

  testWidgets('o banner da sala cabe inteiro na moldura', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 300,
          height: 168,
          child: ScapePhoto(
            asset: 'assets/demo/parceiros/synapse/experimento.jpg',
          ),
        ),
      ),
    );
    await tester.pump();
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.contain);
  });
}
