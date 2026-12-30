// ignore_for_file: invalid_use_of_protected_member

import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/scape_logo.dart';

void main() {
  testWidgets('carregador do pin pode ser enviado para outro isolate', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: ScapeLogo(height: 48, onDark: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final pictures = tester
        .widgetList<SvgPicture>(find.byType(SvgPicture))
        .toList();
    expect(pictures, isNotEmpty);
    for (final picture in pictures) {
      final loader = picture.bytesLoader as SvgLoader;
      await tester.runAsync(() async {
        final message = await loader.prepareMessage(null);
        final result = await Isolate.run(
          () => loader.provideSvg(message).length,
        );
        expect(result, greaterThan(0));
      });
    }
  });

  testWidgets('carregador original do pin funciona em outro isolate', (
    tester,
  ) async {
    const loader = ScapePinLoader(ScapeLogo.markAsset);
    await tester.runAsync(() async {
      final message = await loader.prepareMessage(null);
      final result = await Isolate.run(() => loader.provideSvg(message).length);
      expect(result, greaterThan(0));
    });
  });
}
