import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/scape_logo.dart';

void main() {
  testWidgets(
    'se o SVG do pin falha, a marca continua na tela com o fallback',
    (tester) async {
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: _MissingBrandBundle(),
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: ScapeLogo(height: 48, onDark: false),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('EscapeMatch'), findsOneWidget);
      expect(find.byKey(ScapeLogo.pinFallbackKey), findsOneWidget);
    },
  );

  testWidgets(
    'o pin claro também cai no fallback quando o arquivo some',
    (tester) async {
      await tester.pumpWidget(
        DefaultAssetBundle(
          bundle: _MissingBrandBundle(),
          child: const MaterialApp(
            home: Scaffold(
              body: Center(
                child: ScapeLogo(
                  height: 40,
                  onDark: true,
                  variant: ScapeLogoVariant.mark,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(ScapeLogo.pinFallbackKey), findsOneWidget);
    },
  );
}

class _MissingBrandBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    throw FlutterError('Unable to load asset: $key');
  }
}
