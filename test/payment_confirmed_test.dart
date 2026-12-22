import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/domain/current_user.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/groups/data/group_repository.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/group_detail_view_model.dart';
import 'package:scapematch/features/groups/presentation/pay_share_sheet.dart';
import 'package:scapematch/features/groups/presentation/payment_confirmed_view.dart';
import 'package:scapematch/features/groups/presentation/pix_paid_watcher.dart';
import 'package:scapematch/features/payments/domain/payment_method.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch/features/wallet/presentation/wallet_providers.dart';

import 'support/choose_pix.dart';

const _pix =
    '00020126580014BR.GOV.BCB.PIX0136pagbank.real.payload520400005303986540590.00';
const _interval = Duration(seconds: 4);
final _startsAt = DateTime(2026, 12, 12, 19, 30);

void main() {
  group('aviso de pagamento confirmado', () {
    testWidgets('Pix confirmado: detecta sozinho e mostra o V verde', (
      tester,
    ) async {
      var reads = 0;
      var paid = false;
      await _open(
        tester,
        onPay: _pixPay,
        isShareSettled: () async {
          reads++;
          return paid;
        },
      );
      await tester.tap(find.byKey(AppKeys.payCharge));
      await tester.pumpAndSettle();

      expect(find.text(_pix), findsOneWidget);
      expect(find.byKey(AppKeys.payWaitingPix), findsOneWidget);
      expect(find.byKey(AppKeys.payConfirmed), findsNothing);

      // Pendente: várias conferências, nenhum aviso.
      await tester.pump(_interval);
      await tester.pump(_interval);
      expect(reads, 2);
      expect(find.byKey(AppKeys.payConfirmed), findsNothing);
      expect(find.text('Pagamento confirmado!'), findsNothing);

      // O Pix cai.
      paid = true;
      await tester.pump(_interval);
      await tester.pumpAndSettle();

      expect(find.byKey(AppKeys.payConfirmed), findsOneWidget);
      expect(find.byKey(AppKeys.payConfirmedCheck), findsOneWidget);
      expect(find.text('Pagamento confirmado!'), findsOneWidget);
      expect(find.text('Sua sala está paga.'), findsOneWidget);
      expect(find.textContaining('Sala Iluminati'), findsOneWidget);
      expect(find.textContaining('Casa Mistério'), findsOneWidget);
      expect(find.textContaining('19:30'), findsOneWidget);
      expect(find.text('Pago: ${formatPrice(9000)}'), findsOneWidget);
      expect(find.text('Ver meu grupo'), findsOneWidget);
      expect(find.byKey(AppKeys.payWaitingPix), findsNothing);
      expect(find.text(_pix), findsNothing);

      // Aparece uma vez só: a conferência parou.
      final after = reads;
      await tester.pump(_interval * 3);
      expect(reads, after);
      expect(find.text('Pagamento confirmado!'), findsOneWidget);
    });

    testWidgets('Pix pendente não mostra aviso e some a espera ao fechar', (
      tester,
    ) async {
      var reads = 0;
      await _open(
        tester,
        onPay: _pixPay,
        isShareSettled: () async {
          reads++;
          return false;
        },
      );
      await tester.tap(find.byKey(AppKeys.payCharge));
      await tester.pumpAndSettle();
      await tester.pump(_interval * 3);

      expect(reads, 3);
      expect(find.byKey(AppKeys.payConfirmed), findsNothing);
      expect(find.text('Pagamento confirmado!'), findsNothing);
      expect(find.text(_pix), findsOneWidget);

      // Fecha a folha: a conferência da folha para.
      await tester.tap(find.byKey(AppKeys.payDone));
      await tester.pumpAndSettle();
      final after = reads;
      await tester.pump(_interval * 3);
      expect(reads, after);
    });

    testWidgets('erro de leitura não vira aviso nem derruba a espera', (
      tester,
    ) async {
      var reads = 0;
      await _open(
        tester,
        onPay: _pixPay,
        isShareSettled: () async {
          reads++;
          if (reads < 3) throw StateError('sem rede');
          return true;
        },
      );
      await tester.tap(find.byKey(AppKeys.payCharge));
      await tester.pumpAndSettle();
      await tester.pump(_interval);
      await tester.pump(_interval);
      expect(find.byKey(AppKeys.payConfirmed), findsNothing);
      await tester.pump(_interval);
      await tester.pumpAndSettle();
      expect(find.text('Pagamento confirmado!'), findsOneWidget);
    });

    testWidgets('cartão aprovado e pago mostra o aviso de pagamento', (
      tester,
    ) async {
      await _open(
        tester,
        cards: [_card],
        onPay:
            (kind, {savedCardId, installments = 1, expectedAmountCents}) async {
              expect(kind, PaymentMethodKind.card);
              return const ShareChargeView(outcome: PaySheetOutcome.paid);
            },
      );
      await tester.tap(find.byKey(AppKeys.payMethodCard));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AppKeys.payCharge));
      await tester.pumpAndSettle();

      expect(find.byKey(AppKeys.payConfirmedCheck), findsOneWidget);
      expect(find.text('Pagamento confirmado!'), findsOneWidget);
      expect(find.text('Sua sala está paga.'), findsOneWidget);
      expect(find.text('Pago: ${formatPrice(9000)}'), findsOneWidget);
      expect(find.textContaining('Sala Iluminati'), findsOneWidget);
    });

    testWidgets('cartão só autorizado não diz que está pago', (tester) async {
      await _open(
        tester,
        cards: [_card],
        onPay:
            (kind, {savedCardId, installments = 1, expectedAmountCents}) async {
              return const ShareChargeView(outcome: PaySheetOutcome.reserved);
            },
      );
      await tester.tap(find.byKey(AppKeys.payMethodCard));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AppKeys.payCharge));
      await tester.pumpAndSettle();

      expect(find.byKey(AppKeys.payConfirmedCheck), findsOneWidget);
      expect(find.text('Valor reservado'), findsOneWidget);
      expect(find.text('Pagamento confirmado!'), findsNothing);
      expect(find.text('Sua sala está paga.'), findsNothing);
      expect(find.text('Reservado: ${formatPrice(9000)}'), findsOneWidget);
    });

    testWidgets('demonstração com Pix não cita cartão', (tester) async {
      await _open(
        tester,
        live: false,
        onPay:
            (kind, {savedCardId, installments = 1, expectedAmountCents}) async {
              expect(kind, PaymentMethodKind.pix);
              return const ShareChargeView(outcome: PaySheetOutcome.reserved);
            },
      );
      await tester.tap(find.byKey(AppKeys.paySimulate));
      await tester.pumpAndSettle();

      expect(find.byKey(AppKeys.payConfirmedCheck), findsOneWidget);
      expect(find.text('Sua vaga está garantida.'), findsOneWidget);
      expect(find.textContaining('Cartão'), findsNothing);
      expect(find.text('Pagamento confirmado!'), findsNothing);
    });

    testWidgets('demonstração com cartão cita o cartão', (tester) async {
      await _open(
        tester,
        live: false,
        onPay:
            (kind, {savedCardId, installments = 1, expectedAmountCents}) async {
              return const ShareChargeView(outcome: PaySheetOutcome.reserved);
            },
      );
      await tester.tap(find.byKey(AppKeys.payMethodCard));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AppKeys.paySimulate));
      await tester.pumpAndSettle();

      expect(
        find.text('Cartão aprovado. Sua vaga está garantida.'),
        findsOneWidget,
      );
    });

    testWidgets('cartão recusado não mostra aviso', (tester) async {
      await _open(
        tester,
        cards: [_card],
        onPay:
            (kind, {savedCardId, installments = 1, expectedAmountCents}) async {
              return const ShareChargeView(message: 'O cartão foi recusado.');
            },
      );
      await tester.tap(find.byKey(AppKeys.payMethodCard));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(AppKeys.payCharge));
      await tester.pumpAndSettle();

      expect(find.text('O cartão foi recusado.'), findsOneWidget);
      expect(find.byKey(AppKeys.payConfirmed), findsNothing);
      expect(find.byKey(AppKeys.payConfirmedCheck), findsNothing);
      expect(find.text('Pagamento confirmado!'), findsNothing);
    });

    testWidgets('Pix recusado não mostra aviso nem espera', (tester) async {
      var reads = 0;
      await _open(
        tester,
        onPay:
            (kind, {savedCardId, installments = 1, expectedAmountCents}) async {
              return const ShareChargeView(
                message: 'A cobrança não foi aceita.',
              );
            },
        isShareSettled: () async {
          reads++;
          return true;
        },
      );
      await tester.tap(find.byKey(AppKeys.payCharge));
      await tester.pumpAndSettle();
      await tester.pump(_interval * 2);

      expect(reads, 0);
      expect(find.text('A cobrança não foi aceita.'), findsOneWidget);
      expect(find.byKey(AppKeys.payConfirmed), findsNothing);
    });

    testWidgets('o botão fecha a folha devolvendo pago', (tester) async {
      PaySheetOutcome? result;
      await _open(
        tester,
        onPay: _pixPay,
        isShareSettled: () async => true,
        onResult: (outcome) => result = outcome,
      );
      await tester.tap(find.byKey(AppKeys.payCharge));
      await tester.pumpAndSettle();
      await tester.pump(_interval);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ver meu grupo'));
      await tester.pumpAndSettle();

      expect(result, PaySheetOutcome.paid);
      expect(find.byKey(AppKeys.payConfirmed), findsNothing);
    });

    testWidgets('a folha avisa o valor do Pix gerado', (tester) async {
      int? issued;
      await _open(
        tester,
        onPay: _pixPay,
        isShareSettled: () async => false,
        onPixIssued: (cents) => issued = cents,
      );
      await tester.tap(find.byKey(AppKeys.payCharge));
      await tester.pumpAndSettle();
      expect(issued, 9000);
    });

    testWidgets('o aviso avulso mostra o resumo e fecha', (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPaymentConfirmed(
                  context,
                  amountLabel: formatPrice(9000),
                  roomName: 'Sala Iluminati',
                  houseName: 'Casa Mistério',
                  startsAt: _startsAt,
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Pagamento confirmado!'), findsOneWidget);
      expect(find.text('Sala Iluminati · Casa Mistério'), findsOneWidget);
      await tester.tap(find.text('Ver meu grupo'));
      await tester.pumpAndSettle();
      expect(find.byKey(AppKeys.payConfirmed), findsNothing);
    });
  });

  group('PixPaidWatcher', () {
    testWidgets('avisa uma vez, para depois de pago e ignora leitura em voo', (
      tester,
    ) async {
      var reads = 0;
      var fired = 0;
      final watcher = PixPaidWatcher(
        interval: const Duration(seconds: 1),
        isPaid: () async {
          reads++;
          return reads >= 2;
        },
        onPaid: () => fired++,
      )..start();
      await tester.pump(const Duration(seconds: 1));
      expect(fired, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(fired, 1);
      await tester.pump(const Duration(seconds: 5));
      expect(reads, 2);
      expect(fired, 1);
      expect(watcher.running, isFalse);
    });

    testWidgets('para sozinho depois do limite de tempo', (tester) async {
      var reads = 0;
      final watcher = PixPaidWatcher(
        interval: const Duration(seconds: 1),
        maxDuration: const Duration(seconds: 3),
        isPaid: () async {
          reads++;
          return false;
        },
        onPaid: () {},
      )..start();
      await tester.pump(const Duration(seconds: 10));
      expect(reads, lessThanOrEqualTo(3));
      expect(watcher.running, isFalse);
    });
  });

  group('isMyShareSettled', () {
    test('só lê e publica quando o pagamento muda', () async {
      final repo = _ChangingRepo(PaymentStatus.pending);
      final container = ProviderContainer(
        retry: noAutomaticRetry,
        overrides: [groupRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);
      final model = groupDetailViewModelProvider('g1');
      container.listen(model, (_, _) {});
      await container.read(model.future);
      final notifier = container.read(model.notifier);

      expect(await notifier.isMyShareSettled(), isFalse);
      repo.payment = PaymentStatus.reserved;
      expect(await notifier.isMyShareSettled(), isFalse);
      expect(
        container.read(model).value!.participants.single.payment,
        PaymentStatus.reserved,
      );
      repo.payment = PaymentStatus.paid;
      expect(await notifier.isMyShareSettled(), isTrue);
      expect(
        container.read(model).value!.participants.single.payment,
        PaymentStatus.paid,
      );
      expect(repo.charges, 0);
    });
  });
}

final _card = PaymentMethod(
  id: 'card-real',
  brand: CardBrand.visa,
  last4: '1111',
  nickname: 'Pessoal',
);

Future<ShareChargeView> _pixPay(
  PaymentMethodKind kind, {
  String? savedCardId,
  int installments = 1,
  int? expectedAmountCents,
}) async {
  return const ShareChargeView(pixCode: _pix);
}

class _ChangingRepo implements GroupRepository {
  _ChangingRepo(this.payment);

  PaymentStatus payment;
  int charges = 0;

  @override
  Future<Group?> getById(String id) async {
    return Group(
      id: 'g1',
      cityId: 'c',
      cityName: 'Curitiba',
      houseId: 'h',
      houseName: 'Casa Mistério',
      neighborhood: 'Centro',
      roomId: 'r',
      roomName: 'Sala Iluminati',
      roomTheme: 'Tema',
      roomCapacity: 8,
      durationMinutes: 60,
      difficulty: Difficulty.easy,
      slotId: 's',
      startsAt: _startsAt,
      filledSpots: 1,
      totalSpots: 8,
      participants: [
        Participant(
          id: 'm1',
          userId: sampleCurrentUser.id,
          displayName: 'Eu',
          isCreator: false,
          isLocalUser: true,
          payment: payment,
        ),
      ],
      priceCents: 9000,
      minimumSpots: 2,
      closesAt: _startsAt.subtract(const Duration(days: 1)),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #payShare ||
        invocation.memberName == #payWithNewCard) {
      charges++;
    }
    return super.noSuchMethod(invocation);
  }
}

Future<void> _open(
  WidgetTester tester, {
  required Future<ShareChargeView> Function(
    PaymentMethodKind kind, {
    String? savedCardId,
    int installments,
    int? expectedAmountCents,
  })
  onPay,
  List<PaymentMethod> cards = const [],
  Future<bool> Function()? isShareSettled,
  void Function(int cents)? onPixIssued,
  void Function(PaySheetOutcome outcome)? onResult,
  bool live = true,
}) async {
  tester.view.physicalSize = const Size(390, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        backendPlanProvider.overrideWithValue(
          planFor(live ? AppMode.real : AppMode.demo),
        ),
        paymentMethodsProvider.overrideWith((ref) async => cards),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () async {
                  final outcome = await showPayShareSheet(
                    context: context,
                    amountCents: 9000,
                    reference: 'group-1',
                    roomName: 'Sala Iluminati',
                    houseName: 'Casa Mistério',
                    startsAt: _startsAt,
                    isShareSettled: isShareSettled,
                    onPixIssued: onPixIssued,
                    pixCheckInterval: _interval,
                    onPay: onPay,
                  );
                  onResult?.call(outcome);
                },
                child: const Text('abrir'),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  await choosePixIfUnset(tester);
}
