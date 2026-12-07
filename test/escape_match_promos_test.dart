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
    expect(promos.map((promo) => promo.id), [
      'primeira',
      'pontos',
      'indique',
    ]);
    expect(promos[0].detail, contains('10%'));
    expect(promos[0].detail, contains('20%'));
    expect(promos[0].route, '/cadastro');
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
    await tester.ensureVisible(find.byKey(AppKeys.carouselNext('promos')));
    await tester.tap(find.byKey(AppKeys.carouselNext('promos')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ver pontos').first);
    await tester.pumpAndSettle();
    expect(find.text('Indique e ganhe'), findsOneWidget);
    expect(find.byKey(const Key('reward-program-line')), findsOneWidget);
  });
}
