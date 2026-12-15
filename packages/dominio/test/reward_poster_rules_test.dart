import 'package:dominio/dominio.dart';
import 'package:test/test.dart';

void main() {
  const rates = ReferralRates.official;
  final window = AttributionSlice(
    startsAt: DateTime.utc(2026, 3, 1),
    endsAt: attributionEndsAt(DateTime.utc(2026, 3, 1), rates.attributionDays),
  );

  test('100 pontos valem 1 real e a primeira reserva não soma 10% com 20%', () {
    expect(centsFromPoints(100, rates.pointValueCents), 100);
    expect(rates.pointValueCents, 1);
    expect(rates.redeemMinPoints, 0);
    expect(rates.redeemMaxBps, 10000);

    final referred = openingDiscountCents(
      grossCents: 10000,
      arrivedByReferral: true,
      referredBps: rates.firstBookingDiscountBps,
      organicBps: rates.organicFirstBookingDiscountBps,
    );
    final organic = openingDiscountCents(
      grossCents: 10000,
      arrivedByReferral: false,
      referredBps: rates.firstBookingDiscountBps,
      organicBps: rates.organicFirstBookingDiscountBps,
    );
    expect(referred, 2000);
    expect(organic, 1000);
    expect(referred, isNot(3000));
    expect(openingDiscountBps(arrivedByReferral: true), 2000);
  });

  test('níveis de amigo: 1%, 2,5% e 5% por um ano', () {
    expect(rates.c2cRateBps(0), 0);
    expect(rates.c2cRateBps(1), 100);
    expect(rates.c2cRateBps(4), 100);
    expect(rates.c2cRateBps(5), 250);
    expect(rates.c2cRateBps(7), 250);
    expect(rates.c2cRateBps(8), 500);
    expect(rates.attributionDays, 365);
    expect(
      attributionEndsAt(DateTime.utc(2026, 1, 15), 365),
      DateTime.utc(2027, 1, 15),
    );
    expect(attributionCovers(window, DateTime.utc(2027, 2, 28)), isTrue);
    expect(attributionCovers(window, DateTime.utc(2027, 3, 1)), isFalse);

    const rules = PublicRewardRules.fallback;
    expect(friendReferralTier(0, rules), FriendReferralTier.none);
    expect(friendReferralTier(2, rules), FriendReferralTier.bronze);
    expect(friendReferralTier(5, rules), FriendReferralTier.silver);
    expect(friendReferralTier(8, rules), FriendReferralTier.gold);
    expect(
      friendReferralProgress(2, rules),
      'Bronze. Faltam 3 indicados ativos para Prata.',
    );
  });

  test('cashback sorteia até 5% e a média padrão é 0,9%', () {
    expect(cashbackExpectedBps(defaultCashbackDistribution), 90);
    expect(cashbackBpsForRoll(0, defaultCashbackDistribution), 50);
    expect(cashbackBpsForRoll(699, defaultCashbackDistribution), 50);
    expect(cashbackBpsForRoll(700, defaultCashbackDistribution), 100);
    expect(cashbackBpsForRoll(869, defaultCashbackDistribution), 100);
    expect(cashbackBpsForRoll(870, defaultCashbackDistribution), 200);
    expect(cashbackBpsForRoll(959, defaultCashbackDistribution), 200);
    expect(cashbackBpsForRoll(960, defaultCashbackDistribution), 500);
    expect(cashbackBpsForRoll(999, defaultCashbackDistribution), 500);
    expect(PublicRewardRules.fallback.cashbackMinBps, 50);
    expect(PublicRewardRules.fallback.cashbackMaxBps, 500);
  });

  test('pagamento misto e vaga inteira, sem mínimo', () {
    final mixed = quotePointSubsidy(
      grossCents: 10000,
      commissionBps: 2500,
      requestedPoints: 4000,
      availablePoints: 10000,
      rates: rates,
    );
    expect(mixed.points, 4000);
    expect(mixed.subsidyCents, 4000);
    expect(mixed.chargedCents, 6000);
    expect(mixed.pointsOnly, isFalse);

    final full = quotePointSubsidy(
      grossCents: 10000,
      commissionBps: 2500,
      requestedPoints: 10000,
      availablePoints: 10000,
      rates: rates,
    );
    expect(full.points, 10000);
    expect(full.chargedCents, 0);
    expect(full.pointsOnly, isTrue);
  });

  test('5% de casa e de jogador, por um ano, sem autoindicação', () {
    expect(rates.c2bBps, 500);
    expect(rates.b2bBps, 500);
    expect(rates.b2cBps, 500);

    final playerHouse = quoteReferralRewards(
      SpendRewardInput(
        grossCents: 10000,
        commissionBps: 2500,
        paidAt: DateTime.utc(2026, 6, 1),
        venueReferrer: window,
        venueReferrerIsPlayer: true,
      ),
    );
    final houseLine = playerHouse.singleWhere((line) => line.program == 'c2b');
    expect(houseLine.cents, 500);
    expect(houseLine.payee, RewardPayee.playerPoints);

    final houseHouse = quoteReferralRewards(
      SpendRewardInput(
        grossCents: 10000,
        commissionBps: 2500,
        paidAt: DateTime.utc(2026, 6, 1),
        venueReferrer: window,
      ),
    );
    final credit = houseHouse.singleWhere((line) => line.program == 'b2b');
    expect(credit.cents, 500);
    expect(credit.payee, RewardPayee.venueCredit);

    final blocked = quoteReferralRewards(
      SpendRewardInput(
        grossCents: 10000,
        commissionBps: 2500,
        paidAt: DateTime.utc(2026, 6, 1),
        firstBookingDiscountCents: 2000,
        venueReferrer: window,
      ),
    );
    expect(blocked.map((line) => line.program), isNot(contains('b2b')));

    final self = quoteReferralRewards(
      SpendRewardInput(
        grossCents: 10000,
        commissionBps: 2500,
        paidAt: DateTime.utc(2026, 6, 1),
        playerReferrer: window,
        playerPayerIsReferrer: true,
        c2cActiveReferrals: 8,
      ),
    );
    expect(self.map((line) => line.program), isNot(contains('c2c')));

    final friends = quoteReferralRewards(
      SpendRewardInput(
        grossCents: 10000,
        commissionBps: 2500,
        paidAt: DateTime.utc(2026, 6, 1),
        playerReferrer: window,
        c2cActiveReferrals: 8,
      ),
    );
    final gold = friends.singleWhere((line) => line.program == 'c2c');
    expect(gold.cents, 500);
    expect(gold.points, 500);
  });
}
