import 'dart:io';
import 'dart:ui' as ui;

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/groups/presentation/pay_share_sheet.dart';
import 'package:scapematch/features/groups/presentation/payment_confirmation_listener.dart';
import 'package:scapematch/features/groups/presentation/payment_confirmed_view.dart';
import 'package:scapematch/features/payments/data/payment_confirmation_ledger.dart';
import 'package:scapematch/features/payments/data/player_payments_repository.dart';
import 'package:scapematch/features/payments/domain/payment_method.dart';
import 'package:scapematch/features/payments/domain/player_charge.dart';
import 'package:scapematch/features/wallet/presentation/wallet_providers.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pix =
    '00020126580014BR.GOV.BCB.PIX0136pagbank.real.payload520400005303986540590.00';
const _interval = Duration(milliseconds: 40);
final _starts = DateTime(2026, 12, 12, 19, 30);

AwaitingPayment _notice({String id = 'ch-1', String? guest}) {
  return AwaitingPayment(
    chargeId: id,
    amountCents: 9000,
    roomName: 'Sala Iluminati',
    houseName: 'Casa Mistério',
    startsAt: _starts,
    groupId: 'g1',
    guestMemberId: guest,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
  });

  test('a confirmação vista fica gravada e não volta', () async {
    final ledger = PaymentConfirmationLedger(userId: 'conta-a');
    await ledger.load();
    ledger.track(_notice());
    expect(ledger.uncovered, hasLength(1));
    expect(ledger.claim('ch-1'), isTrue);
    expect(ledger.claim('ch-1'), isFalse);
    expect(ledger.uncovered, isEmpty);
    await ledger.flush();

    final again = PaymentConfirmationLedger(userId: 'conta-a');
    await again.load();
    expect(again.isSeen('ch-1'), isTrue);
    again.track(_notice());
    expect(again.uncovered, isEmpty);

    final other = PaymentConfirmationLedger(userId: 'conta-b');
    await other.load();
    expect(other.isSeen('ch-1'), isFalse);
  });

  test('folha aberta cobre a cobrança e falha some da fila', () async {
    final ledger = PaymentConfirmationLedger(userId: 'conta-a');
    await ledger.load();
    ledger.track(_notice());
    ledger.cover('ch-1');
    expect(ledger.uncovered, isEmpty);
    ledger.uncover('ch-1');
    expect(ledger.uncovered, hasLength(1));
    ledger.drop('ch-1');
    expect(ledger.uncovered, isEmpty);
  });

  test('leitura da conta distingue pago, reembolso e ausência', () async {
    final repo = MemoryPlayerPaymentsRepository([
      PlayerCharge(
        id: 'a',
        amountCents: 100,
        roomName: 'Sala',
        chargedAt: _starts,
        status: 'paid',
        refunded: true,
      ),
      PlayerCharge(
        id: 'b',
        amountCents: 100,
        roomName: 'Sala',
        chargedAt: _starts,
        status: 'paid',
        refunded: false,
      ),
    ]);
    expect(await readChargeStatus(repo, 'a'), 'refunded');
    expect(await readChargeStatus(repo, 'b'), 'paid');
    expect(await readChargeStatus(repo, 'c'), isNull);
  });

  testWidgets('o aviso aparece quando o status vira pago com a folha fechada', (
    tester,
  ) async {
    var paid = false;
    final ledger = PaymentConfirmationLedger(userId: 'user-local');
    await ledger.load();
    ledger.track(_notice());
    await _pumpListener(
      tester,
      ledger,
      status: (_) async => paid ? 'paid' : 'pending',
    );

    expect(find.text('Pagamento confirmado!'), findsNothing);
    expect(find.text('grupo'), findsOneWidget);

    paid = true;
    await tester.pump(_interval);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byKey(AppKeys.payConfirmed), findsOneWidget);
    expect(find.text('Pagamento confirmado!'), findsOneWidget);
    expect(find.text('Sua sala está paga.'), findsOneWidget);
    expect(find.text('Pago: ${formatPrice(9000)}'), findsOneWidget);
    expect(find.textContaining('Sala Iluminati'), findsOneWidget);
    expect(find.textContaining('Casa Mistério'), findsOneWidget);
    expect(ledger.isSeen('ch-1'), isTrue);
  });

  testWidgets(
    'o aviso aparece ao abrir com um pagamento já pago e ainda não visto',
    (tester) async {
      final ledger = PaymentConfirmationLedger(userId: 'user-local');
      await ledger.load();
      ledger.track(_notice());
      await _pumpListener(tester, ledger, status: (_) async => 'paid');
      await tester.pumpAndSettle();

      expect(find.text('Pagamento confirmado!'), findsOneWidget);
      expect(find.text('Sua sala está paga.'), findsOneWidget);
      expect(find.text('Ver meu grupo'), findsOneWidget);
      expect(ledger.isSeen('ch-1'), isTrue);
    },
  );

  testWidgets('o aviso não repete', (tester) async {
    final ledger = PaymentConfirmationLedger(userId: 'user-local');
    await ledger.load();
    ledger.track(_notice());
    await _pumpListener(tester, ledger, status: (_) async => 'paid');
    await tester.pumpAndSettle();
    expect(find.text('Pagamento confirmado!'), findsOneWidget);

    await tester.tap(find.text('Ver meu grupo'));
    await tester.pumpAndSettle();
    expect(find.text('Pagamento confirmado!'), findsNothing);

    await tester.pump(_interval * 5);
    expect(find.text('Pagamento confirmado!'), findsNothing);
    expect(ledger.uncovered, isEmpty);
    await ledger.flush();

    final reopened = PaymentConfirmationLedger(userId: 'user-local');
    await reopened.load();
    await _pumpListener(tester, reopened, status: (_) async => 'paid');
    await tester.pumpAndSettle();
    expect(find.text('Pagamento confirmado!'), findsNothing);
    expect(reopened.isSeen('ch-1'), isTrue);
  });

  testWidgets('cobrança que falhou não abre o aviso', (tester) async {
    final ledger = PaymentConfirmationLedger(userId: 'user-local');
    await ledger.load();
    ledger.track(_notice());
    await _pumpListener(tester, ledger, status: (_) async => 'failed');
    await tester.pump();
    await tester.pump(_interval);
    expect(find.text('Pagamento confirmado!'), findsNothing);
    expect(ledger.uncovered, isEmpty);
  });

  testWidgets('a vaga do convidado reabre o mesmo aviso', (tester) async {
    final ledger = PaymentConfirmationLedger(userId: 'user-local');
    await ledger.load();
    ledger.track(_notice(guest: 'guest-1'));
    await _pumpListener(tester, ledger, status: (_) async => 'paid');
    await tester.pumpAndSettle();

    expect(find.text('Pagamento confirmado!'), findsOneWidget);
    expect(find.text('Sua sala está paga.'), findsOneWidget);
    expect(find.text('Pago: ${formatPrice(9000)}'), findsOneWidget);
  });

  testWidgets('visto na tela do Pix, o aviso não aparece de novo', (
    tester,
  ) async {
    var settled = false;
    final ledger = PaymentConfirmationLedger(userId: 'user-local');
    await ledger.load();
    await _pumpPay(
      tester,
      ledger,
      status: (_) async => settled ? 'paid' : 'pending',
      onPay:
          (kind, {savedCardId, installments = 1, expectedAmountCents}) async {
            return const ShareChargeView(pixCode: _pix, chargeId: 'ch-pix');
          },
      isShareSettled: () async => settled,
    );

    await tester.tap(find.byKey(AppKeys.payCharge));
    await tester.pumpAndSettle();
    expect(find.text(_pix), findsOneWidget);
    expect(find.text('Pagamento confirmado!'), findsNothing);
    expect(ledger.isCovered('ch-pix'), isTrue);

    settled = true;
    await tester.pump(_interval);
    await tester.pumpAndSettle();

    expect(find.text('Pagamento confirmado!'), findsOneWidget);
    expect(find.text('Sua sala está paga.'), findsOneWidget);
    expect(ledger.isSeen('ch-pix'), isTrue);

    await tester.tap(find.text('Ver meu grupo'));
    await tester.pumpAndSettle();
    expect(find.text('Pagamento confirmado!'), findsNothing);

    await tester.pump(_interval * 4);
    expect(find.text('Pagamento confirmado!'), findsNothing);
    expect(ledger.uncovered, isEmpty);
  });

  testWidgets(
    'cartão autorizado avisa quando a captura chega com a folha fechada',
    (tester) async {
      var paid = false;
      final ledger = PaymentConfirmationLedger(userId: 'user-local');
      await ledger.load();
      await _pumpPay(
        tester,
        ledger,
        cards: [
          PaymentMethod(
            id: 'card-real',
            brand: CardBrand.visa,
            last4: '1111',
            nickname: 'Pessoal',
          ),
        ],
        status: (_) async => paid ? 'paid' : 'authorized',
        onPay:
            (kind, {savedCardId, installments = 1, expectedAmountCents}) async {
              return const ShareChargeView(
                outcome: PaySheetOutcome.reserved,
                chargeId: 'ch-card',
              );
            },
      );

      await tester.tap(find.byKey(AppKeys.payMethodCard));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AppKeys.payCharge));
      await tester.pumpAndSettle();

      expect(find.text('Valor reservado'), findsOneWidget);
      expect(find.text('Pagamento confirmado!'), findsNothing);
      expect(ledger.isCovered('ch-card'), isTrue);

      paid = true;
      await tester.tap(find.text('Ver meu grupo'));
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.text('Pagamento confirmado!'), findsOneWidget);
      expect(find.text('Sua sala está paga.'), findsOneWidget);
      expect(find.text('Valor reservado'), findsNothing);
      expect(ledger.isSeen('ch-card'), isTrue);

      await tester.tap(find.text('Ver meu grupo'));
      await tester.pumpAndSettle();
      await tester.pump(_interval * 4);
      expect(find.text('Pagamento confirmado!'), findsNothing);
    },
  );

  testWidgets('print do aviso no grupo em 390 px', (tester) async {
    final out = Platform.environment['SCAPEMATCH_PAYMENT_SHOTS'];
    if (out == null || out.isEmpty) return;
    final dir = Directory(out)..createSync(recursive: true);
    await tester.runAsync(_loadFonts);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: const _GroupPaidShot(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pagamento confirmado!'), findsOneWidget);
    expect(find.text('Pago'), findsOneWidget);
    await _shot(tester, dir, 'confirmacao-no-grupo-390.png');
  });
}

class _GroupPaidShot extends StatefulWidget {
  const _GroupPaidShot();

  @override
  State<_GroupPaidShot> createState() => _GroupPaidShotState();
}

class _GroupPaidShotState extends State<_GroupPaidShot> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showPaymentConfirmed(
        context,
        amountLabel: formatPrice(9000),
        roomName: 'Sala Iluminati',
        houseName: 'Casa Mistério',
        startsAt: _starts,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Grupo'), leading: const BackButton()),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const Text(
            'Sala Iluminati',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
          ),
          const SizedBox(height: 4),
          const Text('Casa Mistério'),
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Nícolas',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  child: Text(
                    GroupMessages.paymentStatus(PaymentStatus.paid),
                    style: TextStyle(
                      color: scheme.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> _pumpListener(
  WidgetTester tester,
  PaymentConfirmationLedger ledger, {
  required Future<String?> Function(String chargeId) status,
}) async {
  final key = GlobalKey<NavigatorState>();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        paymentConfirmationLedgerProvider.overrideWithValue(ledger),
        paymentChargeStatusProvider.overrideWithValue(status),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      ],
      child: MaterialApp(
        navigatorKey: key,
        home: PaymentConfirmationListener(
          navigatorKey: key,
          interval: _interval,
          child: const Scaffold(body: Text('grupo')),
        ),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _pumpPay(
  WidgetTester tester,
  PaymentConfirmationLedger ledger, {
  required Future<String?> Function(String chargeId) status,
  required Future<ShareChargeView> Function(
    PaymentMethodKind kind, {
    String? savedCardId,
    int installments,
    int? expectedAmountCents,
  })
  onPay,
  Future<bool> Function()? isShareSettled,
  List<PaymentMethod> cards = const [],
}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final key = GlobalKey<NavigatorState>();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        backendPlanProvider.overrideWithValue(planFor(AppMode.real)),
        paymentConfirmationLedgerProvider.overrideWithValue(ledger),
        paymentChargeStatusProvider.overrideWithValue(status),
        paymentMethodsProvider.overrideWith((ref) async => cards),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      ],
      child: MaterialApp(
        navigatorKey: key,
        home: PaymentConfirmationListener(
          navigatorKey: key,
          interval: _interval,
          child: Scaffold(
            body: Builder(
              builder: (context) {
                return TextButton(
                  onPressed: () => showPayShareSheet(
                    context: context,
                    amountCents: 9000,
                    reference: 'g1',
                    groupId: 'g1',
                    roomName: 'Sala Iluminati',
                    houseName: 'Casa Mistério',
                    startsAt: _starts,
                    isShareSettled: isShareSettled,
                    pixCheckInterval: _interval,
                    onPay: onPay,
                  ),
                  child: const Text('abrir'),
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

Future<void> _shot(WidgetTester tester, Directory dir, String name) async {
  await tester.pump();
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer! as OffsetLayer;
  final image = await tester.runAsync(
    () => layer.toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  File('${dir.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
  image!.dispose();
}

Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? '';
  final dir = '$root/bin/cache/artifacts/material_fonts';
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
