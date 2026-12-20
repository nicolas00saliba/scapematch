import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/promos/data/escape_match_promos.dart';

import 'support/pump_app.dart';

void main() {
  test('as ofertas usam a regra que o checkout aplica', () {
    const rules = PublicRewardRules();
    final promos = escapeMatchPromos(rules);
    expect(promos.map((promo) => promo.id), ['primeira', 'pontos', 'indique']);
    expect(promos[0].detail, contains('10%'));
    expect(promos[0].detail, contains('20%'));
    expect(promos[0].action, 'Criar conta');
    expect(promos[0].route, '/cadastro');
    expect(promos[1].action, 'Ver pontos');
    expect(promos[2].action, 'Indicar');
    expect(promos[1].title, contains('100 pontos'));
    expect(promos[1].detail, contains('dinheiro, em pontos ou nos dois'));
    expect(promos[1].detail, contains('sala mais barata'));
    expect(promos[1].route, '/account/referral');
    expect(promos[2].detail, contains('1%'));
    expect(promos[2].detail, contains('2,5%'));
    expect(promos[2].detail, contains('5%'));
    expect(promos[2].detail, contains('5'));
    expect(promos[2].detail, contains('8'));
    expect(promos[2].route, '/account/referral');
    final text = promos.map((promo) => '${promo.title} ${promo.detail}').join();
    expect(text, isNot(contains('boas-vindas')));
    expect(text, isNot(contains('Fábrica')));
    expect(text, isNot(contains('Conferido')));
  });

  test('um percentual diferente na regra muda o cartão', () {
    const rules = PublicRewardRules(organicFirstBookingDiscountBps: 1500);
    final first = escapeMatchPromos(rules).first;
    expect(first.title, '15% na primeira reserva');
    expect(first.detail, contains('15%'));
    expect(first.detail, contains('20%'));
  });

  test('conta ativa troca o CTA da primeira sessão e some depois do jogo', () {
    const rules = PublicRewardRules();
    final signedIn = escapeMatchPromos(rules, signedIn: true);
    expect(signedIn.map((promo) => promo.id), ['primeira', 'pontos', 'indique']);
    expect(signedIn[0].action, 'Ver salas');
    expect(signedIn[0].route, '/rooms/popular');
    expect(signedIn[1].action, 'Ver pontos');
    expect(signedIn[1].route, '/account/referral');
    expect(signedIn[2].action, 'Indicar');
    expect(signedIn[2].route, '/account/referral');
    expect(
      signedIn.map((promo) => promo.action),
      isNot(contains('Criar conta')),
    );

    final used = escapeMatchPromos(
      rules,
      signedIn: true,
      firstBookingUsed: true,
    );
    expect(used.map((promo) => promo.id), ['pontos', 'indique']);
    expect(used.map((promo) => promo.action), ['Ver pontos', 'Indicar']);
  });

  test('só o passaporte real com sala jogada marca a primeira reserva', () {
    expect(
      firstBookingUsedFromPassport(
        signedIn: true,
        livePassport: true,
        distinctRooms: 1,
        passportEnabled: true,
      ),
      isTrue,
    );
    expect(
      firstBookingUsedFromPassport(
        signedIn: true,
        livePassport: true,
        distinctRooms: 0,
        passportEnabled: true,
      ),
      isFalse,
    );
    expect(
      firstBookingUsedFromPassport(
        signedIn: false,
        livePassport: true,
        distinctRooms: 2,
        passportEnabled: true,
      ),
      isFalse,
    );
    expect(
      firstBookingUsedFromPassport(
        signedIn: true,
        livePassport: false,
        distinctRooms: 2,
        passportEnabled: true,
      ),
      isFalse,
    );
  });

  testWidgets('visitante vê Criar conta e o toque abre o cadastro', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    await _signOut(tester);
    await _revealPromos(tester);

    expect(find.text('Criar conta'), findsWidgets);
    expect(find.text('Ver salas'), findsNothing);

    await tester.tap(find.text('Criar conta').first);
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.signupReferral), findsOneWidget);
    expect(find.textContaining('20%'), findsWidgets);
    expect(find.textContaining('10%'), findsWidgets);

    await tester.tap(find.byKey(AppKeys.scapeBack));
    await tester.pumpAndSettle();
    await revealCarouselItem(tester, 'promos', find.text('Ver pontos'));
    await tester.tap(find.text('Ver pontos').first);
    await tester.pumpAndSettle();
    expect(find.text('Indique e ganhe'), findsOneWidget);
    expect(find.byKey(const Key('reward-program-line')), findsOneWidget);
  });

  testWidgets('conta ativa não vê Criar conta e Ver salas abre o catálogo', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    await _revealPromos(tester);

    expect(find.text('Criar conta'), findsNothing);
    expect(find.text('Ver salas'), findsWidgets);
    expect(find.text('10% na primeira reserva'), findsWidgets);

    await tester.tap(find.text('Ver salas').first);
    await tester.pumpAndSettle();
    expect(find.text('Salas mais procuradas'), findsOneWidget);

    await tester.tap(find.byKey(AppKeys.scapeBack));
    await tester.pumpAndSettle();
    await revealCarouselItem(tester, 'promos', find.text('Ver pontos'));
    expect(find.text('Criar conta'), findsNothing);
    await tester.tap(find.text('Ver pontos').first);
    await tester.pumpAndSettle();
    expect(find.text('Indique e ganhe'), findsOneWidget);

    await tester.tap(find.byKey(AppKeys.scapeBack));
    await tester.pumpAndSettle();
    await revealCarouselItem(tester, 'promos', find.text('Indicar'));
    expect(find.text('Criar conta'), findsNothing);
    await tester.tap(find.text('Indicar').first);
    await tester.pumpAndSettle();
    expect(find.text('Indique e ganhe'), findsOneWidget);
  });

  testWidgets('o cartão cabe no texto no celular e no desktop', (tester) async {
    for (final viewport in const [Size(390, 900), Size(1440, 900)]) {
      await pumpScapeMatch(tester, viewport: viewport);
      await tester.scrollUntilVisible(
        find.byKey(AppKeys.promoCarousel),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(AppKeys.carouselNext('promos')));
      await tester.pumpAndSettle();
      _expectPromoCardFits(tester);
      expect(find.textContaining('Conferido em'), findsNothing);
      expect(find.text('Validade: sem validade informada'), findsNothing);
      expect(find.textContaining('Oferta da casa'), findsNothing);
      expect(find.text('Sala: todas'), findsNothing);
      expect(find.textContaining('menores de 6'), findsNothing);
    }
  });

  testWidgets('trocar a cidade não esconde a promoção da EscapeMatch', (
    tester,
  ) async {
    await pumpScapeMatch(tester, viewport: const Size(1440, 900));
    expect(find.text('Curitiba'), findsWidgets);
    expect(find.text('10% na primeira reserva'), findsWidgets);

    await tester.ensureVisible(find.byKey(AppKeys.citySelector));
    await tester.tap(find.byKey(AppKeys.citySelector));
    await tester.pumpAndSettle();
    await tapCityOption(tester, 'florianopolis');
    await tester.pumpAndSettle();

    expect(find.text('Florianópolis'), findsWidgets);
    expect(find.text('10% na primeira reserva'), findsWidgets);
    expect(find.textContaining('Londrina'), findsNothing);
    _expectPromoCardFits(tester);
  });
}

Future<void> _revealPromos(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(AppKeys.promoCarousel),
    400,
    scrollable: verticalScrollable,
  );
  await tester.pumpAndSettle();
}

Future<void> _signOut(WidgetTester tester) async {
  final context = tester.element(find.byKey(AppKeys.promoCarousel));
  await ProviderScope.containerOf(
    context,
  ).read(authSessionProvider.notifier).signOut();
  await tester.pumpAndSettle();
}

void _expectPromoCardFits(WidgetTester tester) {
  final detail = find.textContaining('sala mais barata');
  final card = find.ancestor(of: detail, matching: find.byType(Material)).first;
  final cardRect = tester.getRect(card);
  final detailRect = tester.getRect(detail);
  final below = cardRect.bottom - detailRect.bottom;
  expect(detailRect.top, greaterThanOrEqualTo(cardRect.top));
  expect(below, inInclusiveRange(20, 80));
  expect(tester.takeException(), isNull);
}
