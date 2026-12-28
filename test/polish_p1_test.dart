import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/sample_data.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/compact_cards.dart';
import 'package:scapematch/features/account/presentation/account_messages.dart';
import 'package:scapematch/features/account/presentation/account_screen.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/auth/presentation/signup_screen.dart';
import 'package:scapematch/features/catalog/data/fake_catalog_repository.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/room_listing.dart';
import 'package:scapematch/features/catalog/domain/unclaimed_house.dart';
import 'package:scapematch/features/catalog/presentation/houses_section.dart';
import 'package:scapematch/features/catalog/presentation/other_houses_section.dart';
import 'package:scapematch/features/catalog/presentation/room_catalog_view_model.dart';
import 'package:scapematch/features/catalog/presentation/room_detail_screen.dart';
import 'package:scapematch/features/catalog/presentation/rooms_carousel.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/presentation/find_groups_view_model.dart';
import 'package:scapematch/features/home/presentation/home_cache.dart';
import 'package:scapematch/features/home/presentation/home_screen.dart';
import 'package:scapematch/features/news/data/fake_news_repository.dart';
import 'package:scapematch/features/news/data/sample_news.dart';
import 'package:scapematch/features/news/domain/news_item.dart';
import 'package:scapematch/features/news/presentation/news_section.dart';
import 'package:scapematch/features/payments/domain/card_installments.dart';
import 'package:scapematch/features/scape_points/presentation/rewards_program_view.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  test('salas reserváveis ficam na frente de Reservas em breve', () {
    final open = _room('aberta', bookings: true);
    final soon = _room('breve', bookings: false);
    final split = splitRoomsForShowcase([soon, open, soon]);
    expect(split.open.map((room) => room.room.id), ['aberta']);
    expect(split.soon.map((room) => room.room.id), ['breve', 'breve']);
  });

  test('login e logout relêem grupos e outras casas, sem o catálogo', () async {
    final database = loadSampleDatabase();
    final catalog = _CountingCatalog(database);
    final groups = _CountingGroups(database);
    final news = _CountingNews(buildSampleNews(sampleNow));
    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        fakeDatabaseProvider.overrideWithValue(database),
        catalogRepositoryProvider.overrideWithValue(catalog),
        groupRepositoryProvider.overrideWithValue(groups),
        newsRepositoryProvider.overrideWithValue(news),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      ],
    );
    addTearDown(container.dispose);

    container.read(homeSessionCacheProvider);
    await container.read(findGroupsViewModelProvider.future);
    await container.read(otherHousesProvider.future);
    await container.read(homeHousesProvider.future);
    await container.read(roomCatalogViewModelProvider.future);
    await container.read(homeNewsProvider.future);
    expect(groups.calls, 1);
    expect(catalog.others, 1);
    expect(catalog.houses, 1);
    expect(catalog.rooms, 1);
    expect(news.calls, 1);

    await container.read(authSessionProvider.notifier).signOut();
    await container.read(findGroupsViewModelProvider.future);
    await container.read(otherHousesProvider.future);
    expect(groups.calls, 2);
    expect(catalog.others, 2);
    expect(catalog.houses, 1);
    expect(catalog.rooms, 1);
    expect(news.calls, 1);

    await container
        .read(authSessionProvider.notifier)
        .signIn(email: 'nicolas@exemplo.invalid', password: 'senha-exemplo');
    await container.read(findGroupsViewModelProvider.future);
    await container.read(otherHousesProvider.future);
    expect(groups.calls, 3);
    expect(catalog.others, 3);
    expect(catalog.houses, 1);
    expect(catalog.rooms, 1);
    expect(news.calls, 1);

    container.read(_membershipRefreshProvider);
    await container.read(findGroupsViewModelProvider.future);
    expect(groups.calls, 4);
    expect(catalog.others, 3);
    expect(catalog.rooms, 1);
    expect(news.calls, 1);
  });

  testWidgets('o cartaz e o banner usam o verde da EscapeMatch', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              RewardsBanner(onTap: () {}),
              const RewardsProgramView(),
            ],
          ),
        ),
      ),
    );
    final banner = tester.widget<Material>(
      find.byKey(const Key('rewards-banner')),
    );
    expect(banner.color, const Color(0xFF0F4C4A));
    final poster = tester.widget<DecoratedBox>(
      find.byKey(const Key('rewards-program')),
    );
    final gradient =
        (poster.decoration as BoxDecoration).gradient! as LinearGradient;
    expect(gradient.colors, contains(const Color(0xFF0F4C4A)));
    expect(gradient.colors, contains(const Color(0xFF0D4A45)));
    expect(gradient.colors, isNot(contains(const Color(0xFF2A1460))));
    expect(find.text('Programa de Recompensas'), findsWidgets);
  });

  testWidgets('a conta deslogada recebe a pessoa e oferece criar conta', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    await tester.tap(find.byKey(AppKeys.accountTab));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.accountSignOut),
      400,
      scrollable: find.descendant(
        of: find.byType(AccountScreen),
        matching: verticalScrollable,
      ),
    );
    await tester.tap(find.byKey(AppKeys.accountSignOut));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.dialogConfirm));
    await tester.pumpAndSettle();

    expect(find.text(AccountMessages.signedOutTitle), findsOneWidget);
    expect(find.text('Você saiu da conta'), findsNothing);
    expect(find.text(AccountMessages.perkDiscount), findsOneWidget);
    expect(find.text(AccountMessages.perkPoints), findsOneWidget);
    expect(find.text(AccountMessages.perkPassport), findsOneWidget);
    expect(find.text(AccountMessages.signInAgain), findsOneWidget);
    expect(find.text(AccountMessages.createAccount), findsOneWidget);

    await tester.tap(find.byKey(AppKeys.accountCreateAccount));
    await tester.pumpAndSettle();
    expect(find.byType(SignupScreen), findsOneWidget);
  });

  testWidgets(
    'no site a Home e a Conta ficam em colunas, e a outra casa não estica',
    (tester) async {
      await pumpScapeMatch(tester);
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpAndSettle();

      final column = tester.getSize(find.byKey(AppKeys.findGroup)).width;
      expect(column, lessThanOrEqualTo(AppScaffold.listingMax));
      expect(column, greaterThan(900));

      final card = find.byKey(AppKeys.unclaimedCard('cat-escape-60-cwb'));
      await tester.scrollUntilVisible(
        card,
        500,
        scrollable: verticalScrollable,
      );
      await tester.pumpAndSettle();
      final cardWidth = tester.getSize(card).width;
      final section = tester
          .getSize(find.byKey(AppKeys.otherHousesSection))
          .width;
      expect(cardWidth, lessThanOrEqualTo(compactCardWidth + 1));
      expect(cardWidth, lessThan(section - 80));
      expect(find.text('Escape 60'), findsOneWidget);
      expect(find.text(aindaNaoEstaLabel), findsWidgets);

      await tester.tap(find.byKey(AppKeys.accountTab));
      await tester.pumpAndSettle();
      final account = tester.getSize(
        find.descendant(
          of: find.byType(AccountScreen),
          matching: find.byType(ListView),
        ),
      );
      expect(account.width, lessThanOrEqualTo(AppScaffold.accountColumn));
      expect(account.width, greaterThanOrEqualTo(480));
    },
  );

  testWidgets('o detalhe da sala no site mostra o 3x uma vez, na foto 16:9', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpAndSettle();

    GoRouter.of(tester.element(find.byType(HomeScreen)))
        .go('/sala/${SampleIds.roomCwbCofre}');
    await tester.pumpAndSettle();

    final parcel = threeInterestFreeInstallmentCents(demoPriceCents);
    expect(parcel, isNotNull);
    expect(
      find.descendant(
        of: find.byType(RoomDetailScreen),
        matching: find.text('3x de ${formatPrice(parcel!)} sem juros'),
      ),
      findsOneWidget,
    );
    final hero = tester.getSize(find.byKey(AppKeys.roomHero));
    expect(hero.width / hero.height, closeTo(9 / 16, 0.08));
    expect(hero.width, lessThan(900));
  });
}

final _membershipRefreshProvider = Provider<void>((ref) {
  refreshHomeAfterMembership(ref);
});

RoomListing _room(String id, {required bool bookings}) {
  return RoomListing(
    room: EscapeRoom(
      id: id,
      houseId: 'casa',
      name: id,
      theme: 'Tema',
      category: RoomCategory.mystery,
      capacity: 6,
      durationMinutes: 60,
      difficulty: Difficulty.medium,
      priceCents: 8000,
    ),
    houseId: 'casa',
    houseName: 'Casa',
    cityId: 'curitiba',
    cityName: 'Curitiba',
    acceptsBookings: bookings,
  );
}

class _CountingCatalog extends FakeCatalogRepository {
  _CountingCatalog(super.database) : super(latency: Duration.zero);

  var houses = 0;
  var rooms = 0;
  var others = 0;

  @override
  Future<List<HouseListing>> listHouseListings(String cityId) async {
    houses++;
    return super.listHouseListings(cityId);
  }

  @override
  Future<List<RoomListing>> listRoomsByCity(String cityId) async {
    rooms++;
    return super.listRoomsByCity(cityId);
  }

  @override
  Future<List<UnclaimedHouse>> listUnclaimedByCity(String cityId) async {
    others++;
    return super.listUnclaimedByCity(cityId);
  }
}

class _CountingGroups extends FakeGroupRepository {
  _CountingGroups(super.database)
    : super(clock: FixedClock(sampleNow), latency: Duration.zero);

  var calls = 0;

  @override
  Future<List<Group>> listByCity(
    String cityId, {
    bool almostFullOnly = false,
  }) async {
    calls++;
    return super.listByCity(cityId, almostFullOnly: almostFullOnly);
  }
}

class _CountingNews extends FakeNewsRepository {
  _CountingNews(List<NewsItem> items)
    : super(items: items, latency: Duration.zero);

  var calls = 0;

  @override
  Future<List<NewsItem>> list({
    required String? cityId,
    NewsCategory? category,
    DateTime? now,
  }) async {
    calls++;
    return super.list(cityId: cityId, category: category, now: now);
  }
}
