import 'package:flutter/material.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/features/payments/domain/card_installments.dart';

/// Papel quente do destaque. O restante da tela continua no tema.
const seatPricePaper = Color(0xFFE7E1D6);
const seatPriceInk = Color(0xFF161513);

/// Mesmo tom de #F08A4B, mais escuro. O laranja claro sobre este papel
/// fica em ~1,9:1. Este valor passa de 4,5:1.
const seatPriceEmber = Color(0xFF824B29);

/// Opacidade do valor cheio sobre o papel. Com a tinta #161513, 0,72
/// ainda fica acima de 4,5:1.
const seatPriceFullOpacity = 0.72;

/// Preço da vaga. Com parcela de 3x a partir de R$ 5, o parcelamento
/// fica em destaque e o valor cheio desce. Abaixo disso, só o preço.
class SeatPriceView extends StatelessWidget {
  const SeatPriceView({
    super.key,
    required this.priceCents,
    this.perPerson = true,
    this.align = CrossAxisAlignment.start,
  });

  final int priceCents;

  /// "por pessoa" no valor cheio. O checkout da própria vaga deixa falso.
  final bool perPerson;
  final CrossAxisAlignment align;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parcel = threeInterestFreeInstallmentCents(priceCents);
    final full = perPerson
        ? '${formatPrice(priceCents)} por pessoa'
        : formatPrice(priceCents);
    if (parcel == null) {
      return Text(
        full,
        key: const Key('seat-price-full'),
        textAlign: align == CrossAxisAlignment.end
            ? TextAlign.end
            : TextAlign.start,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w800,
        ),
      );
    }
    final textAlign = align == CrossAxisAlignment.center
        ? TextAlign.center
        : align == CrossAxisAlignment.end
        ? TextAlign.end
        : TextAlign.start;
    return Container(
      key: const Key('seat-price-installments'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: seatPricePaper,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: align,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '3x de ${formatPrice(parcel)} sem juros',
            key: const Key('seat-price-installment-line'),
            textAlign: textAlign,
            style: theme.textTheme.titleMedium?.copyWith(
              color: seatPriceEmber,
              fontWeight: FontWeight.w800,
              height: 1.15,
              letterSpacing: -0.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            full,
            key: const Key('seat-price-full'),
            textAlign: textAlign,
            style: theme.textTheme.bodySmall?.copyWith(
              color: seatPriceInk.withValues(alpha: seatPriceFullOpacity),
              fontWeight: FontWeight.w600,
              height: 1.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// Altura do bloco no cartão, para o carrossel não cortar o preço.
double seatPriceBlockHeight(
  BuildContext context,
  int priceCents, {
  required double maxWidth,
}) {
  final theme = Theme.of(context);
  final scaler = MediaQuery.textScalerOf(context);
  final parcel = threeInterestFreeInstallmentCents(priceCents);
  if (parcel == null) {
    final style = theme.textTheme.titleSmall!.copyWith(
      fontWeight: FontWeight.w800,
    );
    return _lineHeight(
          '${formatPrice(priceCents)} por pessoa',
          style,
          scaler,
          maxWidth,
        ) +
        4;
  }
  final headline = theme.textTheme.titleMedium!.copyWith(
    fontWeight: FontWeight.w800,
    height: 1.15,
  );
  final sub = theme.textTheme.bodySmall!.copyWith(
    fontWeight: FontWeight.w600,
    height: 1.2,
  );
  final inner = maxWidth - 24;
  // Folga para a fonte real e o textScale. O carrossel usa esta altura
  // como teto rígido do cartão.
  return 8 +
      _lineHeight(
        '3x de ${formatPrice(parcel)} sem juros',
        headline,
        scaler,
        inner,
      ) +
      2 +
      _lineHeight('${formatPrice(priceCents)} por pessoa', sub, scaler, inner) +
      8 +
      scaler.scale(20);
}

double _lineHeight(
  String text,
  TextStyle style,
  TextScaler scaler,
  double maxWidth,
) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: scaler,
    maxLines: 2,
  )..layout(maxWidth: maxWidth);
  return painter.height;
}
