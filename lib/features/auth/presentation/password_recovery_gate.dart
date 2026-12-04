import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/auth/data/password_recovery.dart';
import 'package:scapematch/features/auth/presentation/password_recovery_screen.dart';

final recoverPasswordProvider = Provider<Future<String?> Function(String)>(
  (ref) => saveRecoveredPassword,
);

final passwordRecoveryProvider =
    NotifierProvider<PasswordRecoveryController, PasswordRecoveryPhase>(
      PasswordRecoveryController.new,
    );

class PasswordRecoveryController extends Notifier<PasswordRecoveryPhase> {
  @override
  PasswordRecoveryPhase build() {
    void onPhase(PasswordRecoveryPhase phase) {
      state = phase;
    }

    addPasswordRecoveryListener(onPhase);
    ref.onDispose(() => removePasswordRecoveryListener(onPhase));
    return currentPasswordRecoveryPhase;
  }

  void clear() => clearPasswordRecovery();
}

/// Cobre o app enquanto a pessoa escolhe a senha nova ou pede outro link.
class PasswordRecoveryGate extends ConsumerWidget {
  const PasswordRecoveryGate({
    super.key,
    required this.child,
    required this.requestReset,
  });

  final Widget child;
  final Future<String?> Function(String email) requestReset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(passwordRecoveryProvider);
    if (phase == PasswordRecoveryPhase.none) return child;
    final email = scapeSupabaseReady
        ? scapeSupabase.auth.currentUser?.email ?? ''
        : '';
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: PasswordRecoveryScreen(
            phase: phase,
            initialEmail: email,
            savePassword: ref.read(recoverPasswordProvider),
            requestReset: requestReset,
            onContinue: () {
              ref.read(passwordRecoveryProvider.notifier).clear();
            },
          ),
        ),
      ],
    );
  }
}
