import 'dart:io';
import 'dart:ui' as ui;

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/features/scape_points/domain/free_session_progress.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';
import 'package:scapematch/features/scape_points/presentation/free_session_progress_bar.dart';
import 'package:scapematch/features/scape_points/presentation/scape_points_view.dart';

/// R$ 89,00 por pessoa. Com 1 ponto = 1 centavo, a meta é 8.900 pontos.
const _roomCents = 8900;
const _goal = 8900;

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
  });

  test('a meta é o preço da sala mais barata, em pontos', () {
    expect(
      cheapestRoomPriceCents([12900, _roomCents, 10900, 0, -5]),
      _roomCents,
    );
    expect(cheapestRoomPriceCents(const []), isNull);
    expect(cheapestRoomPriceCents(const [0, -1]), isNull);

    final goal = freeSessionGoalPoints(
      priceCents: _roomCents,
      pointValueCents: 1,
    );
    expect(goal, pointsFromCents(_roomCents, 1));
    expect(goal, _goal);
    expect(
      freeSessionGoalPoints(priceCents: _roomCents, pointValueCents: 2),
      pointsFromCents(_roomCents, 2),
    );
    expect(freeSessionGoalPoints(priceCents: null, pointValueCents: 1), isNull);
    expect(
      freeSessionGoalPoints(priceCents: _roomCents, pointValueCents: 0),
      isNull,
    );
  });

  test('sem preço confirmado a meta não existe', () {
    expect(
      quoteFreeSession(
        read: RoomPriceRead.loading,
        priceCents: const [_roomCents],
        pointValueCents: 1,
      ).kind,
      FreeSessionQuoteKind.loading,
    );
    expect(
      quoteFreeSession(
        read: RoomPriceRead.failed,
        priceCents: const [_roomCents],
        pointValueCents: 1,
      ).kind,
      FreeSessionQuoteKind.failed,
    );
    final empty = quoteFreeSession(
      read: RoomPriceRead.ready,
      priceCents: const [0],
      pointValueCents: 1,
    );
    expect(empty.kind, FreeSessionQuoteKind.empty);
    expect(empty.goalPoints, isNull);

    final ready = quoteFreeSession(
      read: RoomPriceRead.ready,
      priceCents: const [10900, _roomCents],
      pointValueCents: 1,
    );
    expect(ready.kind, FreeSessionQuoteKind.ready);
    expect(ready.goalPoints, _goal);
  });

  test('zero pontos deixa a barra vazia', () {
    final progress = FreeSessionProgress(currentPoints: 0, goalPoints: _goal);
    expect(progress.shownPoints, 0);
    expect(progress.remaining, _goal);
    expect(progress.fraction, 0);
    expect(progress.reached, isFalse);
    expect(progress.ratioLabel, '0 / 8.900 pts');
    expect(progress.caption, 'Faltam 8.900 pts para jogar sua sala grátis');
    expect(
      progress.semanticsLabel,
      '0 de 8.900 pontos. Faltam 8.900 pontos para jogar sua sala grátis.',
    );
  });

  test('parcial mostra o que já tem e o que falta', () {
    final progress = FreeSessionProgress(currentPoints: 320, goalPoints: _goal);
    expect(progress.remaining, 8580);
    expect(progress.fraction, closeTo(320 / _goal, 0.000001));
    expect(progress.reached, isFalse);
    expect(progress.ratioLabel, '320 / 8.900 pts');
    expect(progress.caption, 'Faltam 8.580 pts para jogar sua sala grátis');
    expect(progress.semanticsLabel, contains('320 de 8.900 pontos'));
    expect(progress.semanticsLabel, contains('8.580 pontos'));
  });

  test('na meta a barra enche e aponta o resgate', () {
    final progress = FreeSessionProgress(
      currentPoints: _goal,
      goalPoints: _goal,
    );
    expect(progress.remaining, 0);
    expect(progress.fraction, 1);
    expect(progress.reached, isTrue);
    expect(progress.ratioLabel, '8.900 / 8.900 pts');
    expect(progress.caption, contains('pagar com pontos'));
    expect(progress.semanticsLabel, contains('Sala grátis alcançada'));
  });

  test('acima da meta continua cheia e mostra o saldo real', () {
    final progress = FreeSessionProgress(
      currentPoints: 10000,
      goalPoints: _goal,
    );
    expect(progress.remaining, 0);
    expect(progress.fraction, 1);
    expect(progress.reached, isTrue);
    expect(progress.ratioLabel, '10.000 / 8.900 pts');
    expect(progress.caption, contains('Sala grátis liberada'));
  });

  test('saldo negativo conta como zero e meta vazia não libera', () {
    final negative = FreeSessionProgress(currentPoints: -40, goalPoints: _goal);
    expect(negative.shownPoints, 0);
    expect(negative.fraction, 0);
    expect(negative.ratioLabel, '0 / 8.900 pts');

    final undefined = FreeSessionProgress(currentPoints: 50000, goalPoints: 0);
    expect(undefined.hasGoal, isFalse);
    expect(undefined.reached, isFalse);
    expect(undefined.caption, isEmpty);
  });

  testWidgets('a barra anuncia a meta e cabe na largura estreita', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const Size(320, 360),
      const FreeSessionProgressBar(points: 3200, goalPoints: _goal),
    );
    expect(find.text('3.200 / 8.900 pts'), findsOneWidget);
    expect(
      find.text('Faltam 5.700 pts para jogar sua sala grátis'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('3\\.200 de 8\\.900 pontos')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await _shot(tester, 'free-session-parcial');
    handle.dispose();
  });

  testWidgets('o preenchimento anima e respeita reduzir movimento', (
    tester,
  ) async {
    await _pump(
      tester,
      const Size(390, 360),
      const FreeSessionProgressBar(points: 4450, goalPoints: _goal),
      settle: false,
    );
    await tester.pump();
    final midway = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(midway.value!, lessThan(0.5));
    await tester.pump(const Duration(milliseconds: 800));
    final done = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(done.value, closeTo(0.5, 0.01));

    await _pump(
      tester,
      const Size(390, 360),
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: FreeSessionProgressBar(points: 4450, goalPoints: _goal),
      ),
      settle: false,
    );
    await tester.pump();
    final still = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(still.value, closeTo(4450 / _goal, 0.001));
  });

  testWidgets('na meta o texto aponta para pagar com pontos', (tester) async {
    await _pump(
      tester,
      const Size(390, 340),
      const FreeSessionProgressBar(points: _goal, goalPoints: _goal),
    );
    expect(find.text('8.900 / 8.900 pts'), findsOneWidget);
    expect(find.textContaining('pagar com pontos'), findsOneWidget);
    expect(find.byIcon(Icons.celebration_outlined), findsOneWidget);
    await _shot(tester, 'free-session-na-meta');
  });

  testWidgets('acima da meta mostra o saldo e a sala liberada', (tester) async {
    await _pump(
      tester,
      const Size(390, 340),
      const FreeSessionProgressBar(points: 10000, goalPoints: _goal),
    );
    expect(find.text('10.000 / 8.900 pts'), findsOneWidget);
    expect(find.textContaining('Sala grátis liberada'), findsOneWidget);
    await _shot(tester, 'free-session-acima');
  });

  testWidgets('carregando, erro e sem sala não liberam a sala', (tester) async {
    await _pump(
      tester,
      const Size(390, 240),
      const FreeSessionGoalView(
        points: 50000,
        quote: FreeSessionQuote.loading(),
      ),
    );
    expect(find.byKey(const Key('free-session-loading')), findsOneWidget);
    expect(find.textContaining('liberada'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await _pump(
      tester,
      const Size(390, 240),
      const FreeSessionGoalView(
        points: 50000,
        quote: FreeSessionQuote.failed(),
      ),
    );
    expect(find.byKey(const Key('free-session-error')), findsOneWidget);
    expect(find.textContaining('liberada'), findsNothing);

    await _pump(
      tester,
      const Size(390, 240),
      const FreeSessionGoalView(points: 50000, quote: FreeSessionQuote.empty()),
    );
    expect(find.byKey(const Key('free-session-progress')), findsNothing);
    expect(find.textContaining('liberada'), findsNothing);
    expect(find.textContaining('sala grátis'), findsNothing);
  });

  testWidgets('a tela de recompensas mostra a barra do saldo', (tester) async {
    const wallet = ScapeWallet(
      referralCode: 'AMIGO10',
      availablePoints: 3200,
      pendingPoints: 40,
      pointValueCents: 1,
      attributed: true,
      canClaim: false,
      entries: [],
    );
    await _pump(
      tester,
      const Size(390, 980),
      const SingleChildScrollView(
        child: ScapePointsView(
          wallet: wallet,
          sample: false,
          freeSessionQuote: FreeSessionQuote.ready(_goal),
        ),
      ),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('free-session-progress')),
      200,
    );
    await tester.pumpAndSettle();
    expect(find.text('3.200 / 8.900 pts'), findsOneWidget);
    expect(find.textContaining('3.200 disponíveis'), findsOneWidget);
    expect(
      find.text('Faltam 5.700 pts para jogar sua sala grátis'),
      findsOneWidget,
    );
    await _shot(tester, 'free-session-na-tela-de-pontos');
  });
}

Future<void> _pump(
  WidgetTester tester,
  Size size,
  Widget body, {
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light).copyWith(
        textTheme: buildAppTheme(Brightness.light).textTheme
            .apply(fontFamily: 'Roboto'),
      ),
      locale: const Locale('pt', 'BR'),
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(20), child: body),
      ),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

Future<void> _shot(WidgetTester tester, String name) async {
  final boundary = tester.renderObject(find.byType(RepaintBoundary).first);
  if (boundary is! RenderRepaintBoundary) return;
  final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2));
  if (image == null) return;
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.png),
  );
  if (bytes == null) return;
  try {
    final file = File('/opt/cursor/artifacts/$name.png');
    await tester.runAsync(() async {
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes.buffer.asUint8List());
    });
  } on Object {
    // O arquivo é só o retrato local. A asserção da tela fica no teste.
  }
}

Future<void> _loadFonts() async {
  final dir = _fontDir();
  if (dir == null) return;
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

String? _fontDir() {
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    final candidate = '${dir.path}/artifacts/material_fonts';
    if (File('$candidate/Roboto-Regular.ttf').existsSync()) return candidate;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}
