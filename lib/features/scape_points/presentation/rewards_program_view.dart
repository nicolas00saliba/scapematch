import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';

const _ink = Color(0xFF161513);
const _teal = Color(0xFF0F4C4A);
const _tealDeep = Color(0xFF0D4A45);
const _ladder = Color(0xFF123E3C);
const _cream = Color(0xFFF6F2EA);
const _paper = Color(0xFFE7E1D6);
const _gold = Color(0xFFE8C27A);
const _ember = Color(0xFF824B29);
const _orange = Color(0xFFF08A4B);
const _card = Color(0xFFF6F2EA);
const _cardInk = Color(0xFF161513);
const _cardMuted = Color(0xFF3E3A34);
const _line = Color(0xFFD4CBBC);

/// Cartaz do Programa de Recompensas. Os números saem da regra vigente.
class RewardsProgramView extends StatelessWidget {
  const RewardsProgramView({
    super.key,
    this.rules = PublicRewardRules.fallback,
    this.activeFriendReferrals = 0,
    this.showPersonalProgress = true,
    this.forPartner = false,
    this.onIndicateFriends,
    this.onIndicateHouse,
  });

  final PublicRewardRules rules;
  final int activeFriendReferrals;
  final bool showPersonalProgress;
  final bool forPartner;
  final VoidCallback? onIndicateFriends;
  final VoidCallback? onIndicateHouse;

  @override
  Widget build(BuildContext context) {
    final hundred = formatPrice(rules.pointValueCents * 100);
    final organic = formatBasisPoints(rules.organicFirstBookingDiscountBps);
    final referred = formatBasisPoints(rules.firstBookingDiscountBps);
    final from = formatBasisPoints(rules.c2cFromBps);
    final mid = formatBasisPoints(rules.c2cMidBps);
    final high = formatBasisPoints(rules.c2cHighBps);
    final house = formatBasisPoints(rules.c2bBps);
    final venueHouse = formatBasisPoints(rules.b2bBps);
    final venuePlayer = formatBasisPoints(rules.b2cBps);
    final cashback = formatBasisPoints(rules.cashbackMaxBps);
    final tier = friendReferralTier(activeFriendReferrals, rules);
    return DecoratedBox(
      key: const Key('rewards-program'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_teal, _tealDeep],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 560;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Header(hundred: hundred),
                const SizedBox(height: 16),
                const Text(
                  'Programa de Recompensas',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Jogue, indique, junte pontos e jogue de graça',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Pague em dinheiro, em pontos ou misturando os dois, sem mínimo e sem limite.',
                  style: TextStyle(color: _paper, height: 1.35),
                ),
                const SizedBox(height: 18),
                const _Kicker('VANTAGENS'),
                const SizedBox(height: 8),
                _Pair(
                  wide: wide,
                  left: _PosterCard(
                    icon: Icons.local_offer_outlined,
                    title: '$organic de desconto na primeira reserva',
                    body: 'Para quem cria a conta sem código de indicação.',
                  ),
                  right: const _PosterCard(
                    icon: Icons.credit_card,
                    title: 'Parcelamento em até 3x sem juros',
                    body: 'No cartão, pela PagBank. A parcela mínima é R\$ 5.',
                  ),
                ),
                const SizedBox(height: 18),
                const _Kicker('PARA JOGADORES'),
                const SizedBox(height: 8),
                _Pair(
                  wide: wide,
                  left: _PosterCard(
                    icon: Icons.card_giftcard,
                    title: 'Boas-vindas',
                    body:
                        '$referred com indicação. Na 1ª reserva de quem chega indicado por um amigo. Não soma com os $organic.',
                  ),
                  right: _PosterCard(
                    icon: Icons.toll,
                    title: 'Cashback',
                    body:
                        'Até $cashback em pontos. Em toda reserva paga, por sorteio.',
                  ),
                ),
                const SizedBox(height: 10),
                _FriendLadder(
                  from: from,
                  mid: mid,
                  high: high,
                  midAt: rules.c2cMidActive,
                  highAt: rules.c2cHighActive,
                  current: showPersonalProgress ? tier : null,
                ),
                if (showPersonalProgress) ...[
                  const SizedBox(height: 8),
                  Text(
                    friendReferralProgress(activeFriendReferrals, rules),
                    key: const Key('rewards-tier-progress'),
                    style: const TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                _Pair(
                  wide: wide,
                  left: _PosterCard(
                    icon: Icons.home_work_outlined,
                    title: 'Indique uma casa',
                    body:
                        '$house do que ela vender. Por 1 ano, pelo app, em pontos ou Pix.',
                    onTap: onIndicateHouse,
                  ),
                  right: const _PosterCard(
                    icon: Icons.lock_outline,
                    title: 'Pague com pontos',
                    body: 'Pontos pagam a vaga inteira ou parte dela, sem mínimo e sem limite.',
                  ),
                ),
                const SizedBox(height: 18),
                const _Kicker('PARA CASAS PARCEIRAS'),
                const SizedBox(height: 8),
                _Pair(
                  wide: wide,
                  highlight: forPartner,
                  left: _PosterCard(
                    icon: Icons.handshake_outlined,
                    title: 'Indique uma casa',
                    body:
                        '$venueHouse em crédito, da receita das casas que você indicar, por 1 ano.',
                    onTap: forPartner ? onIndicateHouse : null,
                  ),
                  right: _PosterCard(
                    icon: Icons.campaign_outlined,
                    title: 'Indique jogadores',
                    body:
                        '$venuePlayer em crédito, do que o cliente gastar no aplicativo, por 1 ano.',
                    onTap: forPartner ? onIndicateFriends : null,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Os 5% saem da parte da EscapeMatch. O sorteio do cashback vai de ${formatBasisPoints(rules.cashbackMinBps)} a $cashback. O padrão pesa 0,5%, 1%, 2% e 5%, com média de ${formatBasisPoints(cashbackExpectedBps(defaultCashbackDistribution))}.',
                  style: const TextStyle(
                    color: _paper,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                if (!forPartner &&
                    (onIndicateFriends != null || onIndicateHouse != null)) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (onIndicateFriends != null)
                        _PosterButton(
                          label: 'Indicar amigos',
                          onPressed: onIndicateFriends!,
                        ),
                      if (onIndicateHouse != null)
                        _PosterButton(
                          label: 'Indicar uma casa',
                          onPressed: onIndicateHouse!,
                          filled: false,
                        ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Faixa curta da Home. Abre o cartaz.
class RewardsBanner extends StatelessWidget {
  const RewardsBanner({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const Key('rewards-banner'),
      color: _teal,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: const Padding(
          padding: EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Icon(Icons.emoji_events, color: _gold, size: 28),
              SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Programa de Recompensas',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Indique e ganhe até 5%. Pontos pagam a vaga.',
                      style: TextStyle(color: _paper, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: _paper),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.hundred});

  final String hundred;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.all(Radius.circular(10)),
          ),
          child: Padding(
            padding: EdgeInsets.all(6),
            child: Icon(Icons.location_on, color: _ember, size: 18),
          ),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: 'Escape',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                TextSpan(
                  text: 'Match',
                  style: TextStyle(
                    color: _gold,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: _cream,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _gold),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              '100 pontos = $hundred',
              style: const TextStyle(
                color: _teal,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Kicker extends StatelessWidget {
  const _Kicker(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: _gold,
        fontSize: 12,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _Pair extends StatelessWidget {
  const _Pair({
    required this.wide,
    required this.left,
    required this.right,
    this.highlight = false,
  });

  final bool wide;
  final Widget left;
  final Widget right;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final framed = highlight
        ? DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _gold, width: 1.4),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: _lay(wide, left, right),
            ),
          )
        : _lay(wide, left, right);
    return framed;
  }

  Widget _lay(bool wide, Widget left, Widget right) {
    if (!wide) {
      return Column(children: [left, const SizedBox(height: 8), right]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: 8),
        Expanded(child: right),
      ],
    );
  }
}

class _PosterCard extends StatelessWidget {
  const _PosterCard({
    required this.icon,
    required this.title,
    required this.body,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = DecoratedBox(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: _teal, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _cardInk,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    body,
                    style: const TextStyle(
                      color: _cardMuted,
                      height: 1.3,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: card,
      ),
    );
  }
}

class _FriendLadder extends StatelessWidget {
  const _FriendLadder({
    required this.from,
    required this.mid,
    required this.high,
    required this.midAt,
    required this.highAt,
    required this.current,
  });

  final String from;
  final String mid;
  final String high;
  final int midAt;
  final int highAt;
  final FriendReferralTier? current;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _ladder,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.groups, color: _gold, size: 22),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Indique amigos',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Por 1 ano, em pontos, sobre cada reserva do amigo. O amigo ganha o desconto da primeira reserva.',
              style: TextStyle(color: _paper, height: 1.3, fontSize: 13),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final stacked = constraints.maxWidth < 520;
                final steps = [
                  _Step(
                    percent: from,
                    name: 'Bronze',
                    body: '$from de cada reserva do seu amigo, em pontos',
                    foot: 'desde o 1º indicado',
                    color: _card,
                    light: true,
                    selected: current == FriendReferralTier.bronze,
                    stacked: stacked,
                  ),
                  _Step(
                    percent: mid,
                    name: 'Prata',
                    body: '$mid de cada reserva do seu amigo, em pontos',
                    foot: 'a partir de $midAt',
                    color: _paper,
                    light: true,
                    selected: current == FriendReferralTier.silver,
                    stacked: stacked,
                  ),
                  _Step(
                    percent: high,
                    name: 'Ouro',
                    body: '$high de cada reserva do seu amigo, em pontos',
                    foot: 'a partir de $highAt',
                    color: _teal,
                    light: false,
                    selected: current == FriendReferralTier.gold,
                    stacked: stacked,
                  ),
                ];
                if (stacked) {
                  return Column(
                    children: [
                      for (var index = 0; index < steps.length; index++) ...[
                        if (index > 0) const SizedBox(height: 8),
                        steps[index],
                      ],
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var index = 0; index < steps.length; index++) ...[
                      if (index > 0) const SizedBox(width: 8),
                      Expanded(child: steps[index]),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.percent,
    required this.name,
    required this.body,
    required this.foot,
    required this.color,
    required this.light,
    required this.selected,
    required this.stacked,
  });

  final String percent;
  final String name;
  final String body;
  final String foot;
  final Color color;
  final bool light;
  final bool selected;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final ink = light ? _cardInk : _cream;
    final accent = light ? _ember : _gold;
    final footColor = light ? _cardMuted : _paper;
    final card = Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected
              ? (light ? _teal : _gold)
              : (light ? _line : const Color(0xFF1F5C58)),
          width: selected ? 1.6 : 1,
        ),
      ),
      child: stacked
          ? Row(
              children: [
                SizedBox(
                  width: 72,
                  child: Column(
                    children: [
                      Text(
                        percent,
                        style: TextStyle(
                          color: ink,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        name,
                        style: TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$body. $foot.',
                    style: TextStyle(color: ink, fontSize: 13, height: 1.3),
                  ),
                ),
              ],
            )
          : Column(
              children: [
                Text(
                  percent,
                  style: TextStyle(
                    color: ink,
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  name,
                  style: TextStyle(color: accent, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: ink, fontSize: 13, height: 1.3),
                ),
                const SizedBox(height: 8),
                Text(
                  foot,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: footColor, fontSize: 12),
                ),
              ],
            ),
    );
    return card;
  }
}

class _PosterButton extends StatelessWidget {
  const _PosterButton({
    required this.label,
    required this.onPressed,
    this.filled = true,
  });

  final String label;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final child = Text(label);
    if (!filled) {
      return OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: _paper,
          side: const BorderSide(color: _gold),
          minimumSize: const Size(0, 44),
        ),
        child: child,
      );
    }
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: _orange,
        foregroundColor: _ink,
        minimumSize: const Size(0, 44),
      ),
      child: child,
    );
  }
}
