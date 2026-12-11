import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/promos/data/escape_match_promos.dart';
import 'package:scapematch/features/promos/presentation/promo_carousel.dart';

import 'support/pump_app.dart';

void main() {
  test('as ofertas usam a regra que o checkout aplica', () {
    const rules = PublicRewardRules();
    final promos = escapeMatchPromos(rules);
    expect(promos.map((promo) => promo.id), ['primeira', 'pontos', 'indique']);
    expect(promos[0].detail, contains('10%'));
    expect(promos[0].detail, contains('20%'));
    expect(promos[0].route, '/cadastro');
    expect(promos[1].title, contains('100 pontos'));
    expect(promos[1].kicker, 'Escape Points');
    expect(promos[1].detail, 'Use para pagar sua vaga.');
    expect(promos[1].detail.length, lessThanOrEqualTo(90));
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

  testWidgets('o toque abre o cadastro e a carteira de pontos', (tester) async {
    await pumpScapeMatch(tester);
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.promoCarousel),
      400,
      scrollable: verticalScrollable,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Criar conta').first);
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.signupReferral), findsOneWidget);
    expect(find.textContaining('20%'), findsWidgets);
    expect(find.textContaining('10%'), findsWidgets);

    await tester.tap(find.byKey(AppKeys.scapeBack));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.promoCarousel),
      400,
      scrollable: verticalScrollable,
    );
    await _advancePromo(tester);
    await tester.tap(find.text('Ver pontos').first);
    await tester.pumpAndSettle();
    expect(find.text('Indique e ganhe'), findsOneWidget);
    expect(find.byKey(const Key('reward-program-line')), findsOneWidget);
  });

  testWidgets('o cartão cabe no texto no celular e no desktop', (tester) async {
    for (final viewport in const [Size(390, 900), Size(1440, 900)]) {
      await pumpScapeMatch(tester, viewport: viewport);
      await tester.scrollUntilVisible(
        find.byKey(AppKeys.promoCarousel),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await _advancePromo(tester);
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
    await _advancePromo(tester);
    _expectPromoCardFits(tester);
  });
}

Future<void> _advancePromo(WidgetTester tester) async {
  final next = find.byKey(AppKeys.carouselNext('promos'));
  if (tester.any(next)) {
    await tester.ensureVisible(next);
    await tester.tap(next);
  } else {
    final frame = find.byKey(AppKeys.carouselFrame('promos'));
    await tester.ensureVisible(frame);
    await tester.drag(frame, const Offset(-280, 0));
  }
  await tester.pumpAndSettle();
}

void _expectPromoCardFits(WidgetTester tester) {
  final detail = find.text('Use para pagar sua vaga.');
  expect(detail, findsWidgets);
  final card = find.ancestor(of: detail, matching: find.byType(Material)).first;
  final cardRect = tester.getRect(card);
  final detailRect = tester.getRect(detail);
  expect(detailRect.top, greaterThanOrEqualTo(cardRect.top));
  expect(detailRect.bottom, lessThanOrEqualTo(cardRect.bottom + 1));
  expect(tester.takeException(), isNull);
}
