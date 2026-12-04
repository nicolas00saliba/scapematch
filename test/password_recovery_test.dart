import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/data/password_recovery.dart';
import 'package:scapematch/features/auth/data/password_strength.dart';
import 'package:scapematch/features/auth/presentation/password_recovery_gate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  tearDown(clearPasswordRecovery);

  test('o evento de recuperação abre a escolha de senha', () {
    expect(
      recoveryPhaseFromEvent(AuthChangeEvent.passwordRecovery),
      PasswordRecoveryPhase.choosePassword,
    );
    expect(
      recoveryPhaseFromEvent(AuthChangeEvent.signedIn),
      PasswordRecoveryPhase.none,
    );
    expect(
      recoveryPhaseFromError(
        const AuthException(
          'Code verifier could not be found in local storage.',
        ),
      ),
      PasswordRecoveryPhase.otherDevice,
    );
    expect(
      recoveryPhaseFromError(
        const AuthException(
          'Email link is invalid or has expired',
          code: 'otp_expired',
        ),
      ),
      PasswordRecoveryPhase.expiredLink,
    );
    expect(
      recoveryPhaseFromError(const AuthException('Session expired.')),
      PasswordRecoveryPhase.none,
    );
  });

  test('só o link de senha entra na recuperação; o de cadastro usa o aviso comum', () {
    const description = 'Email+link+is+invalid+or+has+expired';
    final recovery = Uri.parse(
      'https://app.escapematch.com.br/?error=access_denied&error_code=otp_expired&error_description=$description&type=recovery',
    );
    final signup = Uri.parse(
      'https://app.escapematch.com.br/?error=access_denied&error_code=otp_expired&error_description=$description&type=signup',
    );
    final signupFlow = Uri.parse(
      'https://app.escapematch.com.br/#error=access_denied&error_code=flow_state_expired&error_description=$description&type=signup',
    );

    expect(recoveryPhaseFromUri(recovery), PasswordRecoveryPhase.expiredLink);
    expect(expiredEmailLinkNotice(recovery), isNull);

    expect(recoveryPhaseFromUri(signup), PasswordRecoveryPhase.none);
    expect(expiredEmailLinkNotice(signup), expiredEmailLinkMessage);
    expect(recoveryPhaseFromUri(signupFlow), PasswordRecoveryPhase.none);
    expect(expiredEmailLinkNotice(signupFlow), expiredEmailLinkMessage);
    expect(
      recoveryPhaseFromUri(
        Uri.parse(
          'https://app.escapematch.com.br/?error_code=otp_expired&error_description=recovery+link+expired',
        ),
      ),
      PasswordRecoveryPhase.expiredLink,
    );
  });

  test('senha fraca não chega no Auth', () async {
    expect(await saveRecoveredPassword('curta1'), passwordRuleMessage);
    expect(await saveRecoveredPassword('abcdefgh'), passwordRuleMessage);
  });

  testWidgets('a regra aparece antes de salvar e a senha fraca fica na tela', (
    tester,
  ) async {
    var saves = 0;
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          recoverPasswordProvider.overrideWithValue((password) async {
            saves += 1;
            return null;
          }),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(Brightness.light),
          home: const _RecoveryHost(signedInLabel: 'conta aberta'),
        ),
      ),
    );
    presentPasswordRecovery(PasswordRecoveryPhase.choosePassword);
    await tester.pumpAndSettle();

    expect(find.text(recoveryChooseTitle), findsOneWidget);
    expect(find.text(passwordRuleMessage), findsWidgets);
    expect(find.byKey(AppKeys.recoveryRule), findsOneWidget);
    expect(saves, 0);

    await tester.enterText(find.byKey(AppKeys.recoveryPassword), 'curta1');
    await tester.enterText(
      find.byKey(AppKeys.recoveryPasswordConfirm),
      'curta1',
    );
    await tester.tap(find.byKey(AppKeys.recoverySubmit));
    await tester.pumpAndSettle();
    expect(find.text(passwordRuleMessage), findsWidgets);
    expect(find.byKey(AppKeys.recoveryError), findsOneWidget);
    expect(find.text(recoveryChooseTitle), findsOneWidget);
    expect(saves, 0);

    await tester.enterText(find.byKey(AppKeys.recoveryPassword), 'sala1234');
    await tester.enterText(
      find.byKey(AppKeys.recoveryPasswordConfirm),
      'sala9999',
    );
    await tester.tap(find.byKey(AppKeys.recoverySubmit));
    await tester.pumpAndSettle();
    expect(find.text(passwordMismatchMessage), findsOneWidget);
    expect(saves, 0);

    await tester.enterText(
      find.byKey(AppKeys.recoveryPasswordConfirm),
      'sala1234',
    );
    await tester.tap(find.byKey(AppKeys.recoverySubmit));
    await tester.pumpAndSettle();
    expect(find.text(passwordRecoverySavedMessage), findsOneWidget);
    expect(saves, 1);

    await tester.tap(find.byKey(AppKeys.recoveryContinue));
    await tester.pumpAndSettle();
    expect(find.text('conta aberta'), findsOneWidget);
    expect(find.text(recoveryChooseTitle), findsNothing);
  });

  testWidgets('link de outro aparelho explica e oferece outro pedido', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(Brightness.light),
          home: const _RecoveryHost(signedInLabel: 'login'),
        ),
      ),
    );
    presentPasswordRecovery(PasswordRecoveryPhase.otherDevice);
    await tester.pumpAndSettle();
    expect(find.text(recoveryOtherDeviceTitle), findsOneWidget);
    expect(find.text(recoveryOtherDeviceBody), findsOneWidget);
    expect(find.byKey(AppKeys.recoveryRequestAnother), findsOneWidget);
  });
}

class _RecoveryHost extends ConsumerWidget {
  const _RecoveryHost({required this.signedInLabel});

  final String signedInLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PasswordRecoveryGate(
      requestReset: (email) async => null,
      child: Text(signedInLabel),
    );
  }
}
