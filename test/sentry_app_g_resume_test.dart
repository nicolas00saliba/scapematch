import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/onboarding/data/onboarding_store.dart';
import 'package:scapematch/features/onboarding/presentation/onboarding_controller.dart';
import 'package:scapematch/features/onboarding/presentation/onboarding_messages.dart';
import 'package:scapematch/features/onboarding/presentation/onboarding_screen.dart';

import 'support/pump_app.dart';

/// ESCAPEMATCH-APP-G: LateInitializationError no Android com animações
/// desligadas, no arranque e ao voltar do fundo. O toque em Próximo
/// não pode chamar animateTo/nextPage com Duration.zero.
void main() {
  testWidgets(
    'arranque e resume com animações desligadas não disparam LateInitializationError',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      await pumpScapeMatch(
        tester,
        showOnboarding: true,
        viewport: const Size(390, 844),
        overrides: [
          onboardingStoreProvider.overrideWithValue(
            OnboardingStore(seen: false),
          ),
        ],
      );

      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(AppKeys.onboardingNext));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(OnboardingMessages.nearBody), findsOneWidget);
    },
  );
}
