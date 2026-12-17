import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/geo/geo_point.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/presentation/room_detail_screen.dart';
import 'package:scapematch/features/catalog/presentation/room_groups_screen.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/presentation/find_groups_view_model.dart';
import 'package:scapematch/features/groups/presentation/my_groups_screen.dart';
import 'package:scapematch/features/home/presentation/home_screen.dart';
import 'package:scapematch/features/map/data/user_location.dart';
import 'package:scapematch/features/map/presentation/live_map_messages.dart';
import 'package:scapematch/features/map/presentation/map_tiles.dart';
import 'package:scapematch/features/map/presentation/nearby_screen.dart';
import 'package:scapematch/features/news/data/fake_news_repository.dart';
import 'package:scapematch/features/scape_points/data/player_wallet_gateway.dart';
import 'package:scapematch/features/scape_points/presentation/passport_book_provider.dart';
import 'package:scapematch/features/scape_points/presentation/rewards_program_page.dart';
import 'package:scapematch/features/scape_points/presentation/scape_points_view.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/fixed_groups.dart';
import 'support/memory_tiles.dart';
import 'support/pump_app.dart';

void main() {
  test('o splash largo é creme e sai no primeiro frame', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html, contains('background: #FFFFFF'));
    expect(html, contains('#F6F2EA'));
    expect(html, contains('#E7E1D6'));
    expect(html, contains('border-top-color: #0F4C4A'));
    expect(html, contains('scape-boot-ring'));
    expect(html, contains('scape-splash-keep'));
    expect(html, contains('flutter-first-frame'));
    expect(html, contains('opacity 220ms ease'));
    expect(
      html,
      contains('class="sr-only" href="https://escapematch.com.br/"'),
    );
  });

  test('visitante não dispara my_passport nem my_scape_wallet', () async {
    final calls = <String>[];
    final previous = scapeUsesLiveBackend;
    scapeUsesLiveBackend = true;
    final container = ProviderContainer(
      overrides: [
        backendPlanProvider.overrideWithValue(planFor(AppMode.real)),
        authRepositoryProvider.overrideWithValue(
          FakeAuthRepository(signedIn: null),
        ),
        playerRpcProvider.overrideWithValue((function, {params}) async {
          calls.add(function);
          return const <String, dynamic>{};
        }),
      ],
    );
    addTearDown(() {
      scapeUsesLiveBackend = previous;
      container.dispose();
    });

    expect(await container.read(passportBookProvider.future), isNull);
    expect(
      await container.read(playerWalletGatewayProvider).myScapeWallet(),
      isNull,
    );
    expect(calls, isEmpty);
  });

  testWidgets('as telas de pontos do visitante não chamam a carteira', (
    tester,
  ) async {
    final calls = <String>[];
    final previous = scapeUsesLiveBackend;
    scapeUsesLiveBackend = true;
    addTearDown(() => scapeUsesLiveBackend = previous);
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          backendPlanProvider.overrideWithValue(planFor(AppMode.real)),
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository(signedIn: null),
          ),
          playerRpcProvider.overrideWithValue((function, {params}) async {
            calls.add(function);
            return const <String, dynamic>{};
          }),
        ],
        child: MaterialApp(
          theme: buildAppTheme(Brightness.light),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  _PassportProbe(),
                  RewardsProgramPage(),
                  ScapePointsBody(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(find.text('Entre para ver seus Scape Points.'), findsOneWidget);
    expect(find.text('ok'), findsOneWidget);
  });

  testWidgets('desktop sem grupos não mostra ampulheta e colapsa novidades', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      viewport: const Size(1440, 900),
      overrides: [
        ...fixedGroups(const []),
        newsRepositoryProvider.overrideWithValue(
          FakeNewsRepository(items: const [], latency: Duration.zero),
        ),
      ],
    );

    expect(find.byIcon(Icons.hourglass_empty), findsNothing);
    expect(find.text('Crie um grupo'), findsOneWidget);
    expect(find.text('Novidades'), findsNothing);
    expect(find.textContaining('Ainda não há novidades'), findsNothing);
    expect(find.text('Promoções'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(AppKeys.promoCarousel)).width,
      greaterThan(800),
    );
    await _capture(tester, 'p0-home-desktop');
  });

  testWidgets('a Home guardada não recarrega ao voltar da aba', (tester) async {
    _CountingFind.builds = 0;
    await pumpScapeMatch(
      tester,
      viewport: const Size(1440, 900),
      overrides: [findGroupsViewModelProvider.overrideWith(_CountingFind.new)],
    );
    final afterHome = _CountingFind.builds;
    expect(afterHome, greaterThan(0));
    expect(find.text('Carregando grupos...'), findsNothing);

    await tester.tap(find.byKey(AppKeys.myGroups));
    await tester.pumpAndSettle();
    expect(find.byType(MyGroupsScreen), findsOneWidget);
    expect(
      GoRouter.of(tester.element(find.byType(MyGroupsScreen))).state.uri.path,
      '/groups/mine',
    );

    await tester.tap(find.byKey(AppKeys.homeTab));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('Carregando grupos...'), findsNothing);
    expect(_CountingFind.builds, afterHome);
  });

  testWidgets('Meus grupos a partir da sala e de Achar grupo', (tester) async {
    await pumpScapeMatch(tester, viewport: const Size(1440, 900));
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));

    router.go('/sala/${SampleIds.roomCwbCofre}');
    await tester.pumpAndSettle();
    expect(find.byType(RoomDetailScreen), findsOneWidget);
    expect(router.state.uri.path, '/sala/${SampleIds.roomCwbCofre}');

    await tester.tap(find.byKey(AppKeys.myGroups));
    await tester.pumpAndSettle();
    expect(find.byType(MyGroupsScreen), findsOneWidget);
    expect(find.byType(RoomDetailScreen), findsNothing);
    expect(router.state.uri.path, '/groups/mine');

    router.go('/rooms/${SampleIds.roomCwbCofre}/groups');
    await tester.pumpAndSettle();
    expect(find.byType(RoomGroupsScreen), findsOneWidget);
    expect(router.state.uri.path, '/rooms/${SampleIds.roomCwbCofre}/groups');

    await tester.tap(find.byKey(AppKeys.myGroups));
    await tester.pumpAndSettle();
    expect(find.byType(MyGroupsScreen), findsOneWidget);
    expect(find.byType(RoomGroupsScreen), findsNothing);
    expect(find.byType(HomeScreen), findsNothing);
    expect(router.state.uri.path, '/groups/mine');
  });

  testWidgets('Perto de você abre no centro da cidade sem GPS', (tester) async {
    await pumpScapeMatch(
      tester,
      viewport: const Size(1440, 900),
      overrides: [
        mapTileProvider.overrideWithValue(MemoryTileProvider()),
        userLocationSourceProvider.overrideWithValue(const _HangingLocation()),
      ],
    );
    await tester.tap(find.byKey(AppKeys.nearTab));
    await tester.pumpAndSettle();

    expect(find.text(LiveMapMessages.loading), findsNothing);
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    final curitiba = cityCenters['curitiba']!;
    expect(
      map.options.initialCenter.latitude,
      closeTo(curitiba.latitude, 0.02),
    );
    expect(
      map.options.initialCenter.longitude,
      closeTo(curitiba.longitude, 0.02),
    );
    expect(
      GoRouter.of(tester.element(find.byType(FlutterMap))).state.uri.path,
      '/perto',
    );
    await _capture(tester, 'p0-perto-de-voce');
  });

  testWidgets('o mapa que não abre cai na lista com tentar de novo', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      viewport: const Size(1280, 800),
      overrides: [
        mapTileProvider.overrideWithValue(MemoryTileProvider()),
        userLocationSourceProvider.overrideWithValue(
          const FixedUserLocation.denied(GeoPoint(-25.4284, -49.2733)),
        ),
        nearbyMapCanReadyProvider.overrideWithValue(false),
        nearbyMapLoadTimeoutProvider.overrideWithValue(
          const Duration(milliseconds: 20),
        ),
        nearbyCatalogProvider.overrideWith((ref) async {
          return (
            houses: [
              EscapeHouse(
                id: SampleIds.houseCwbRuaXv,
                cityId: SampleIds.curitiba,
                name: 'Rua XV',
                neighborhood: 'Centro',
                latitude: -25.43,
                longitude: -49.27,
              ),
            ],
            groups: const <Group>[],
          );
        }),
      ],
    );
    await tester.tap(find.byKey(AppKeys.nearTab));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pump();

    expect(find.text(LiveMapMessages.loading), findsNothing);
    expect(find.byKey(AppKeys.nearbyMapFallback), findsOneWidget);
    expect(find.text(LiveMapMessages.tryMapAgain), findsOneWidget);
    expect(find.text(LiveMapMessages.houseListTitle), findsOneWidget);
    expect(find.byType(ListTile), findsWidgets);

    await tester.tap(find.byKey(AppKeys.nearbyMapRetry));
    await tester.pump();
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text(LiveMapMessages.loading), findsNothing);
  });
}

class _PassportProbe extends ConsumerWidget {
  const _PassportProbe();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final book = ref.watch(passportBookProvider);
    return Text(book.hasError ? 'erro' : 'ok');
  }
}

class _CountingFind extends FindGroupsViewModel {
  static var builds = 0;

  @override
  Future<List<Group>> build() {
    builds += 1;
    return super.build();
  }
}

class _HangingLocation implements UserLocationSource {
  const _HangingLocation();

  @override
  Future<UserFix> current({required GeoPoint fallback}) {
    return Completer<UserFix>().future;
  }
}

Future<void> _capture(WidgetTester tester, String name) async {
  await _loadFonts();
  final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(AppKeys.appFrame),
  );
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1));
  if (image == null) return;
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  if (bytes == null) return;
  File('${dir.path}/$name.png').writeAsBytesSync(bytes.buffer.asUint8List());
}

Future<void> _loadFonts() async {
  final dir = _fontDir();
  if (dir == null) return;
  ByteData bytes(String name) =>
      ByteData.view(File('$dir/$name').readAsBytesSync().buffer);
  Future<ByteData> font(String name) async => bytes(name);
  final roboto = FontLoader('Roboto')
    ..addFont(font('Roboto-Regular.ttf'))
    ..addFont(font('Roboto-Medium.ttf'))
    ..addFont(font('Roboto-Bold.ttf'));
  final icons = FontLoader('MaterialIcons')..addFont(font('MaterialIcons-Regular.otf'));
  await roboto.load();
  await icons.load();
}

String? _fontDir() {
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    final candidate = '${dir.path}/artifacts/material_fonts';
    if (File('$candidate/Roboto-Regular.ttf').existsSync()) return candidate;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  const sdk = '/home/ubuntu/sdk/flutter/bin/cache/artifacts/material_fonts';
  if (File('$sdk/Roboto-Regular.ttf').existsSync()) return sdk;
  return null;
}
