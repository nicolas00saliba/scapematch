import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/cities/data/selected_city_store.dart';
import 'package:scapematch/features/cities/presentation/selected_city_controller.dart';
import 'package:scapematch/features/auth/presentation/auth_return.dart';
import 'package:scapematch/features/catalog/data/fake_catalog_repository.dart';
import 'package:scapematch/features/catalog/domain/unclaimed_house.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  test('o login pode voltar para a ficha do catálogo', () {
    expect(
      afterAuthLocation('/catalogo/cat-escape-60-cwb'),
      '/catalogo/cat-escape-60-cwb',
    );
    expect(afterAuthLocation('/catalogo/cat-escape-60-cwb?x=1'), '/');
  });

  testWidgets('Curitiba mostra a Escape 60 depois das parceiras', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );

    expect(find.text(outrasCasasTitulo), findsOneWidget);
    final partners = tester.getTopLeft(find.byKey(AppKeys.housesSection)).dy;
    final others = tester.getTopLeft(find.byKey(AppKeys.otherHousesSection)).dy;
    expect(partners, lessThan(others));

    final card = find.byKey(AppKeys.unclaimedCard('cat-escape-60-cwb'));
    await tester.scrollUntilVisible(card, 400, scrollable: verticalScrollable);
    expect(find.text('Escape 60'), findsOneWidget);
    expect(find.text('Curitiba'), findsWidgets);
    expect(find.text(aindaNaoEstaLabel), findsWidgets);
    expect(
      find.descendant(of: card, matching: find.text('Criar grupo')),
      findsNothing,
    );

    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('unclaimed-profile')), findsOneWidget);
    expect(find.text(pecaParaEntrarLabel), findsOneWidget);
    expect(find.text('23 pessoas querem jogar aqui'), findsOneWidget);
    expect(find.byKey(AppKeys.unclaimedVisit), findsOneWidget);
    expect(find.text('Criar grupo'), findsNothing);
    expect(find.text('Reservas em breve'), findsNothing);

    await tester.tap(find.byKey(AppKeys.unclaimedPlay('cat-escape-60-cwb')));
    await tester.pumpAndSettle();
    expect(find.text('24 pessoas querem jogar aqui'), findsWidgets);
    final button = tester.widget<FilledButton>(
      find.byKey(AppKeys.unclaimedPlay('cat-escape-60-cwb')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('São Paulo lista a Charada e esconde o link sem página', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );
    await tester.ensureVisible(find.byKey(AppKeys.citySelector));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.citySelector));
    await tester.pumpAndSettle();
    await tapCityOption(tester, SampleIds.saoPaulo);
    await tester.pumpAndSettle();

    expect(find.text('Charada Escapes'), findsOneWidget);
    expect(find.text(aindaNaoEstaLabel), findsWidgets);

    final hidden = find.byKey(AppKeys.unclaimedCard('cat-sem-link-sp'));
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.otherHousesSection),
      400,
      scrollable: verticalScrollable,
    );
    await tester.pumpAndSettle();
    if (hidden.hitTestable().evaluate().isEmpty) {
      final strip = find.descendant(
        of: find.byKey(AppKeys.carouselFrame('other-houses')),
        matching: find.byWidgetPredicate(
          (widget) => widget is Scrollable && widget.axis == Axis.horizontal,
        ),
      );
      await tester.drag(strip, const Offset(-280, 0));
      await tester.pumpAndSettle();
    }
    await tester.ensureVisible(hidden);
    await tester.pumpAndSettle();
    await tester.tap(hidden);
    await tester.pumpAndSettle();
    expect(find.text('Casa sem página'), findsOneWidget);
    expect(find.byKey(AppKeys.unclaimedVisit), findsNothing);
    expect(find.text('1 pessoa quer jogar aqui'), findsOneWidget);
  });

  testWidgets('prints das outras casas em 390px', (tester) async {
    if (Platform.environment['SCAPEMATCH_OUTRAS_SHOTS'] != '1') return;
    await _loadFonts();
    final dir = Directory('/opt/cursor/artifacts');
    dir.createSync(recursive: true);
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [clockProvider.overrideWithValue(FixedClock(sampleNow))],
    );
    await tester.scrollUntilVisible(
      find.text(outrasCasasTitulo),
      400,
      scrollable: verticalScrollable,
    );
    await tester.pumpAndSettle();
    await _shot(tester, dir, 'outras-curitiba-390.png', const Size(390, 844));

    await tester.tap(find.byKey(AppKeys.unclaimedCard('cat-escape-60-cwb')));
    await tester.pumpAndSettle();
    await _shot(tester, dir, 'outras-perfil-390.png', const Size(390, 844));
  });

  testWidgets('print de São Paulo em 390px', (tester) async {
    if (Platform.environment['SCAPEMATCH_OUTRAS_SHOTS'] != '1') return;
    await _loadFonts();
    final dir = Directory('/opt/cursor/artifacts');
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        selectedCityStoreProvider.overrideWithValue(
          SelectedCityStore(savedCityId: SampleIds.saoPaulo),
        ),
      ],
    );
    await tester.scrollUntilVisible(
      find.text(outrasCasasTitulo),
      400,
      scrollable: verticalScrollable,
    );
    await tester.pumpAndSettle();
    await _shot(tester, dir, 'outras-sao-paulo-390.png', const Size(390, 844));
  });

  testWidgets('falha ao registrar o pedido mostra o aviso', (tester) async {
    final catalog = _ThrowingCatalog(loadSampleDatabase());
    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [
        clockProvider.overrideWithValue(FixedClock(sampleNow)),
        catalogRepositoryProvider.overrideWithValue(catalog),
      ],
    );
    final card = find.byKey(AppKeys.unclaimedCard('cat-escape-60-cwb'));
    await tester.scrollUntilVisible(card, 400, scrollable: verticalScrollable);
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.unclaimedPlay('cat-escape-60-cwb')));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(
      find.text('Não deu para registrar agora. Tente de novo.'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.byKey(AppKeys.unclaimedPlay('cat-escape-60-cwb')),
    );
    expect(button.onPressed, isNotNull);
  });

  test('a casa sem site nem Instagram não inventa visita', () {
    const house = UnclaimedHouse(
      id: 'x',
      name: 'Sem página',
      cityId: SampleIds.saoPaulo,
      cityName: 'São Paulo',
    );
    expect(house.visitUrl, isNull);
  });
}

class _ThrowingCatalog extends FakeCatalogRepository {
  _ThrowingCatalog(super.database) : super(latency: Duration.zero);

  @override
  Future<UnclaimedHouse> requestCatalogPlay(String id) async {
    throw Exception('rede');
  }
}

Future<void> _loadFonts() async {
  const dir = '/home/ubuntu/sdk/flutter/bin/cache/artifacts/material_fonts';
  if (!File('$dir/Roboto-Regular.ttf').existsSync()) return;
  Future<ByteData> bytes(String name) async {
    final data = File('$dir/$name').readAsBytesSync();
    return ByteData.view(Uint8List.fromList(data).buffer);
  }

  final roboto = FontLoader('Roboto')
    ..addFont(bytes('Roboto-Regular.ttf'))
    ..addFont(bytes('Roboto-Medium.ttf'))
    ..addFont(bytes('Roboto-Bold.ttf'));
  final icons = FontLoader('MaterialIcons')
    ..addFont(bytes('MaterialIcons-Regular.otf'));
  await roboto.load();
  await icons.load();
}

Future<void> _shot(
  WidgetTester tester,
  Directory dir,
  String name,
  Size expected,
) async {
  await tester.pump();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer;
  final image = await tester.runAsync(
    () =>
        (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  expect(image!.width, expected.width.round(), reason: name);
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  image.dispose();
}
