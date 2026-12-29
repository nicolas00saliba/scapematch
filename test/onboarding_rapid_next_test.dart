import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/onboarding/data/onboarding_store.dart';
import 'package:scapematch/features/onboarding/presentation/onboarding_controller.dart';
import 'package:scapematch/features/onboarding/presentation/onboarding_messages.dart';
import 'package:scapematch/features/onboarding/presentation/onboarding_screen.dart';

import 'support/pump_app.dart';

void main() {
  testWidgets(
    'Próximo com animações desligadas avança sem LateInitializationError',
    (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );

      await pumpScapeMatch(
        tester,
        showOnboarding: true,
        overrides: [
          onboardingStoreProvider.overrideWithValue(
            OnboardingStore(seen: false),
          ),
        ],
      );

      expect(find.byType(OnboardingScreen), findsOneWidget);
      expect(find.text(OnboardingMessages.findBody), findsOneWidget);

      await tester.tap(find.byKey(AppKeys.onboardingNext));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(OnboardingMessages.nearBody), findsOneWidget);
    },
  );

  testWidgets('toques repetidos em Próximo não quebram a introdução', (
    tester,
  ) async {
    await pumpScapeMatch(
      tester,
      showOnboarding: true,
      overrides: [
        onboardingStoreProvider.overrideWithValue(OnboardingStore(seen: false)),
      ],
    );

    final next = find.byKey(AppKeys.onboardingNext);
    await tester.tap(next);
    await tester.tap(next);
    await tester.tap(next);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(find.byKey(AppKeys.onboardingNext), findsOneWidget);
  });

  testWidgets(
    'Próximo depois de sair da introdução não usa o controller descartado',
    (tester) async {
      await pumpScapeMatch(
        tester,
        showOnboarding: true,
        overrides: [
          onboardingStoreProvider.overrideWithValue(
            OnboardingStore(seen: false),
          ),
        ],
      );

      await tester.tap(find.byKey(AppKeys.onboardingSkip));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
