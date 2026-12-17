import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/payments/presentation/seat_price_view.dart';

void main() {
  test('a parcela e o valor cheio passam de 4,5:1 no papel', () {
    final installment = contrastRatio(seatPriceEmber, seatPricePaper);
    final full = contrastRatio(
      compositeOver(seatPriceInk.withValues(alpha: seatPriceFullOpacity), seatPricePaper),
      seatPricePaper,
    );

    expect(installment, greaterThanOrEqualTo(4.5));
    expect(full, greaterThanOrEqualTo(4.5));
  });
}

/// Razão WCAG entre duas cores opacas. O canal claro fica no numerador.
double contrastRatio(Color foreground, Color background) {
  final lighter = math.max(_luminance(foreground), _luminance(background));
  final darker = math.min(_luminance(foreground), _luminance(background));
  return (lighter + 0.05) / (darker + 0.05);
}

/// Cor resultante de pintar [foreground] por cima de [background].
Color compositeOver(Color foreground, Color background) {
  final alpha = foreground.a;
  return Color.from(
    alpha: 1,
    red: foreground.r * alpha + background.r * (1 - alpha),
    green: foreground.g * alpha + background.g * (1 - alpha),
    blue: foreground.b * alpha + background.b * (1 - alpha),
  );
}

double _luminance(Color color) {
  double channel(double value) {
    return value <= 0.04045
        ? value / 12.92
        : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}
