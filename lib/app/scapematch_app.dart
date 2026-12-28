import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/app/router.dart';
import 'package:scapematch/app/splash_gate.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/pwa/pwa_frame.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/force_update/presentation/force_update_gate.dart';
import 'package:scapematch/features/auth/presentation/password_recovery_gate.dart';
import 'package:scapematch/features/auth/presentation/profile_session_sync.dart';
import 'package:scapematch/features/groups/presentation/payment_confirmation_listener.dart';
import 'package:scapematch/features/home/presentation/home_cache.dart';
import 'package:scapematch/features/scape_points/presentation/reward_rules_sync.dart';
import 'package:scapematch/features/theme/presentation/theme_choice_controller.dart';

class ScapeMatchApp extends ConsumerWidget {
  const ScapeMatchApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeChoice = ref.watch(themeChoiceProvider);
    ref.watch(homeSessionCacheProvider);
    return MaterialApp.router(
      title: 'EscapeMatch',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: themeChoice.mode,
      themeAnimationDuration: const Duration(milliseconds: 350),
      themeAnimationCurve: Curves.easeInOutCubic,
      builder: (context, child) {
        // No celular, a abertura cobre o primeiro frame. O site largo segue.
        return ForceUpdateGate(
          child: SplashGate(
            child: RewardRulesSync(
              child: ProfileSessionSync(
                child: PaymentConfirmationListener(
                  navigatorKey: router.configuration.navigatorKey,
                  child: PwaFrame(
                    child: PasswordRecoveryGate(
                      requestReset: (email) {
                        return ref
                            .read(authSessionProvider.notifier)
                            .requestPasswordReset(email: email);
                      },
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      routerConfig: router,
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
    );
  }
}
