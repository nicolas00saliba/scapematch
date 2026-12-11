import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/data/supabase_catalog_repository.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/presentation/houses_section.dart';
import 'package:scapematch/features/catalog/presentation/room_card.dart';

void main() {
  test('a vitrine esconde quem não é parceira e mantém quem não cobra', () {
    final open = venuesOpenForCatalog([
      {'id': 'parceira', 'receives_payments': false, 'is_partner': true},
      {'id': 'catalogo', 'receives_payments': false, 'is_partner': false},
      {'id': 'pendente', 'status': 'pending', 'is_partner': true},
      {'id': 'teste', 'is_test': true, 'is_partner': true},
    ]);
    expect(open.map((row) => row['id']), ['parceira']);
  });

  testWidgets('o cartão e o botão avisam que a reserva ainda não abre', (
    tester,
  ) async {
    final house = EscapeHouse(
      id: 'puzzle',
      cityId: 'curitiba',
      name: 'Puzzle Room',
      neighborhood: 'Centro',
      latitude: 0,
      longitude: 0,
      receivesPayments: false,
      financeReady: false,
    );
    final listing = HouseListing(
      house: house,
      cityName: 'Curitiba',
      roomCount: 4,
    );
    final room = RoomListing(
      room: EscapeRoom(
        id: 'colecionador',
        houseId: house.id,
        name: 'O Colecionador',
        theme: '',
        category: RoomCategory.terror,
        capacity: 10,
        durationMinutes: 60,
        difficulty: Difficulty.medium,
        priceCents: 0,
        pricePublished: false,
      ),
      houseId: house.id,
      houseName: house.name,
      cityId: house.cityId,
      cityName: 'Curitiba',
      acceptsBookings: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: Column(
            children: [
              SizedBox(width: 280, child: HouseCard(listing: listing)),
              SizedBox(width: 320, child: RoomCard(listing: room)),
            ],
          ),
        ),
      ),
    );

    expect(find.text(reservasEmBreveLabel), findsWidgets);
    expect(find.byKey(AppKeys.houseBookingsClosed('puzzle')), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byKey(AppKeys.roomCreateGroup('colecionador')),
    );
    expect(button.onPressed, isNull);
    expect(find.text('Criar grupo'), findsNothing);
    expect(find.text('Achar grupo'), findsNothing);
  });

  test('sala sem preço não abre reserva mesmo com PagBank', () {
    final listing = RoomListing(
      room: EscapeRoom(
        id: 'yakuza',
        houseId: 'ninja',
        name: 'Incriminados pela Yakuza',
        theme: '',
        category: RoomCategory.mystery,
        capacity: 8,
        durationMinutes: 60,
        difficulty: Difficulty.medium,
        priceCents: 0,
        pricePublished: false,
      ),
      houseId: 'ninja',
      houseName: 'Ninja Escape Room',
      cityId: 'curitiba',
      cityName: 'Curitiba',
      acceptsBookings: true,
    );
    expect(listing.bookingsOpen, isFalse);
    expect(listing.bookingsClosedLabel, reservasEmBreveLabel);
  });

  test('a capa da casa ignora a logo quando há foto de sala', () {
    final room = EscapeRoom(
      id: 'sala',
      houseId: 'casa',
      name: 'Sala',
      theme: '',
      category: RoomCategory.mystery,
      capacity: 4,
      durationMinutes: 60,
      difficulty: Difficulty.medium,
      priceCents: 7800,
      photoAssets: const ['assets/demo/parceiros/elementar/logo.png'],
    );
    expect(houseCoverAssetFromRooms([room]), '');
  });
}
