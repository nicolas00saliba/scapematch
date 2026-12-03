import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/features/scape_points/domain/free_session_progress.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';
import 'package:scapematch/features/scape_points/presentation/free_session_progress_bar.dart';
import 'package:scapematch/features/scape_points/presentation/scape_points_view.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadFonts();
  });

  test('a tela lê a meta de uma constante só', () {
    expect(freeSessionPointsGoalPlaceholder, 1000);
    final progress = FreeSessionProgress.of(320);
    expect(progress.goalPoints, freeSessionPointsGoalPlaceholder);
    expect(progress.currentPoints, 320);
  });

  test('zero pontos deixa a barra vazia', () {
    final progress = FreeSessionProgress(currentPoints: 0, goalPoints: 1000);
    expect(progress.shownPoints, 0);
    expect(progress.remaining, 1000);
    expect(progress.fraction, 0);
    expect(progress.reached, isFalse);
    expect(progress.ratioLabel, '0 / 1.000 pts');
    expect(progress.caption, 'Faltam 1.000 pts para sua sessão grátis');
    expect(
      progress.semanticsLabel,
      '0 de 1.000 pontos. Faltam 1.000 pontos para a sessão grátis.',
    );
  });

  test('parcial mostra o que já tem e o que falta', () {
    final progress = FreeSessionProgress(currentPoints: 320, goalPoints: 1000);
    expect(progress.remaining, 680);
    expect(progress.fraction, 0.32);
    expect(progress.reached, isFalse);
    expect(progress.ratioLabel, '320 / 1.000 pts');
    expect(progress.caption, 'Faltam 680 pts para sua sessão grátis');
    expect(progress.semanticsLabel, contains('320 de 1.000 pontos'));
    expect(progress.semanticsLabel, contains('680 pontos'));
  });

  test('na meta a barra enche e aponta o resgate', () {
    final progress = FreeSessionProgress(currentPoints: 1000, goalPoints: 1000);
    expect(progress.remaining, 0);
    expect(progress.fraction, 1);
    expect(progress.reached, isTrue);
    expect(progress.ratioLabel, '1.000 / 1.000 pts');
    expect(progress.caption, contains('pagar com pontos'));
    expect(progress.semanticsLabel, contains('Sessão grátis alcançada'));
  });

  test('acima da meta continua cheia e mostra o saldo real', () {
    final progress = FreeSessionProgress(currentPoints: 1500, goalPoints: 1000);
    expect(progress.remaining, 0);
    expect(progress.fraction, 1);
    expect(progress.reached, isTrue);
    expect(progress.ratioLabel, '1.500 / 1.000 pts');
    expect(progress.caption, contains('Sessão grátis liberada'));
  });

  test('saldo negativo conta como zero e meta vazia não quebra', () {
    final negative = FreeSessionProgress(currentPoints: -40, goalPoints: 1000);
    expect(negative.shownPoints, 0);
    expect(negative.fraction, 0);
    expect(negative.ratioLabel, '0 / 1.000 pts');

    final undefined = FreeSessionProgress(currentPoints: 500, goalPoints: 0);
    expect(undefined.hasGoal, isFalse);
    expect(undefined.reached, isFalse);
    expect(undefined.fraction, 0);
    expect(undefined.remaining, 0);
    expect(undefined.caption, contains('ainda não foi definida'));
  });

  testWidgets('a barra anuncia a meta e cabe na largura estreita', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pump(
      tester,
      const Size(320, 320),
      const FreeSessionProgressBar(points: 320),
    );
    expect(find.text('320 / 1.000 pts'), findsOneWidget);
    expect(find.text('Faltam 680 pts para sua sessão grátis'), findsOneWidget);
    expect(find.text('Sessão grátis'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('320 de 1\\.000 pontos')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await _shot(tester, 'free-session-parcial-320');
    handle.dispose();
  });

  testWidgets('o preenchimento anima e respeita reduzir movimento', (
    tester,
  ) async {
    await _pump(
      tester,
      const Size(390, 640),
      const FreeSessionProgressBar(points: 500),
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
      const Size(390, 640),
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: FreeSessionProgressBar(points: 500),
      ),
      settle: false,
    );
    await tester.pump();
    final still = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(still.value, closeTo(0.5, 0.001));
  });

  testWidgets('na meta o texto aponta para pagar com pontos', (tester) async {
    await _pump(
      tester,
      const Size(390, 300),
      const FreeSessionProgressBar(points: 1000),
    );
    expect(find.text('1.000 / 1.000 pts'), findsOneWidget);
    expect(find.textContaining('pagar com pontos'), findsOneWidget);
    expect(find.byIcon(Icons.celebration_outlined), findsOneWidget);
    await _shot(tester, 'free-session-na-meta');
  });

  testWidgets('acima da meta segue na tela de pontos', (tester) async {
    await _pump(
      tester,
      const Size(390, 300),
      const FreeSessionProgressBar(points: 1800),
    );
    expect(find.text('1.800 / 1.000 pts'), findsOneWidget);
    expect(find.textContaining('Sessão grátis liberada'), findsOneWidget);
    await _shot(tester, 'free-session-acima');
  });

  testWidgets('a tela de recompensas mostra a barra do saldo', (tester) async {
    const wallet = ScapeWallet(
      referralCode: 'AMIGO10',
      availablePoints: 320,
      pendingPoints: 40,
      pointValueCents: 1,
      attributed: true,
      canClaim: false,
      entries: [],
    );
    await _pump(
      tester,
      const Size(390, 900),
      const SingleChildScrollView(
        child: ScapePointsView(wallet: wallet, sample: false),
      ),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('free-session-progress')),
      200,
    );
    await tester.pumpAndSettle();
    expect(find.text('320 / 1.000 pts'), findsOneWidget);
    expect(find.textContaining('320 disponíveis'), findsOneWidget);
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
