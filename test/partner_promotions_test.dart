import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/promos/data/partner_promotions.dart';
import 'package:scapematch/features/promos/presentation/promo_carousel.dart';

import 'support/pump_app.dart';

void main() {
  test('a lista só tem oferta com casa, condição, validade e fonte', () {
    expect(partnerPromotions, isNotEmpty);
    for (final promo in partnerPromotions) {
      expect(promo.venueName.trim(), isNotEmpty);
      expect(promo.benefit.trim(), isNotEmpty);
      expect(promo.condition.trim(), isNotEmpty);
      expect(promo.validity, 'sem validade informada');
      expect(promo.sourceUrl, startsWith('https://'));
      expect(Uri.parse(promo.sourceUrl).host, isNotEmpty);
      expect(promo.checkedAtLabel, contains('07/12/2026'));
    }
  });

  test('a junção é pelo nome da casa e da sala', () {
    expect(
      promotionsFor(venueName: '  fábrica escape room '),
      partnerPromotions,
    );
    expect(
      promotionsFor(
        venueName: 'Fábrica Escape Room',
        roomName: 'Projeto Vector',
      ).map((promo) => promo.id),
      ['fabrica-aniversariante', 'fabrica-menor-6'],
    );
    expect(
      promotionsFor(
        venueName: 'Fábrica Escape Room',
        roomName: 'Crime no Sertão',
      ).map((promo) => promo.id),
      ['fabrica-aniversariante'],
    );
    expect(promotionsFor(venueName: 'Ninja Escape Room'), isEmpty);
  });

  testWidgets('a demonstração mostra a fonte, a validade e o aviso', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    await tester.scrollUntilVisible(
      find.byKey(AppKeys.promoCarousel),
      240,
      scrollable: verticalScrollable,
    );
    await tester.pumpAndSettle();

    expect(find.text('Fábrica Escape Room · Londrina'), findsWidgets);
    expect(find.text('Sala: todas'), findsWidgets);
    expect(find.text('Validade: sem validade informada'), findsWidgets);
    expect(find.text('Fonte: fabricaescape.com.br'), findsWidgets);
    expect(find.text(promoCheckoutDisclaimer), findsWidgets);
    expect(find.text('2 por 1 às quartas'), findsNothing);
    expect(find.text('10% off no primeiro jogo'), findsNothing);
  });
}
