import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_google_account.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_login_screen.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_screen.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const account = PartnerAccount(
    email: 'casa@exemplo.com',
    houseId: 'casa-1',
    houseName: 'Ninja',
    userId: 'user-1',
    venueStatus: 'approved',
  );

  ProviderContainer containerCom({
    required _FakeAuth auth,
    required LoadPartnerAccount load,
  }) {
    final previous = scapeUsesLiveBackend;
    scapeUsesLiveBackend = true;
    addTearDown(() => scapeUsesLiveBackend = previous);
    addTearDown(auth.events.close);
    final container = ProviderContainer(
      overrides: [
        partnerAuthGatewayProvider.overrideWithValue(auth),
        partnerAccountLoadProvider.overrideWithValue(load),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('42501 em loadPartnerAccount devolve a sessão para nulo', () async {
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    final container = containerCom(
      auth: auth,
      load: ({String? preferVenueId}) async {
        throw const PostgrestException(
          message: 'permission denied for table venues',
          code: '42501',
        );
      },
    );

    expect(container.read(partnerSessionProvider)?.venueStatus, 'loading');
    await pumpEventQueue();

    expect(container.read(partnerSessionProvider), isNull);
    expect(auth.localSignOuts, 1);
  });

  test('signedOut zera o estado', () async {
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    final container = containerCom(
      auth: auth,
      load: ({String? preferVenueId}) async => account,
    );

    container.read(partnerSessionProvider);
    await pumpEventQueue();
    expect(container.read(partnerSessionProvider)?.houseId, 'casa-1');

    auth.emitSignedOut();
    await pumpEventQueue();

    expect(container.read(partnerSessionProvider), isNull);
  });

  test('outro erro de carga mostra Tentar de novo', () async {
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    final container = containerCom(
      auth: auth,
      load: ({String? preferVenueId}) async {
        throw Exception('timeout');
      },
    );

    container.read(partnerSessionProvider);
    await pumpEventQueue();

    expect(
      container.read(partnerSessionProvider)?.venueStatus,
      partnerSessionFailed,
    );
    expect(auth.localSignOuts, 0);
  });

  test('sessão inválida reconhece JWT morto e o anon sem permissão', () {
    expect(
      partnerSessionExpired(
        const PostgrestException(message: 'JWT expired', code: 'PGRST301'),
      ),
      isTrue,
    );
    expect(
      partnerSessionExpired(
        const AuthException(
          'Invalid Refresh Token',
          code: 'refresh_token_not_found',
        ),
      ),
      isTrue,
    );
    expect(partnerSessionExpired(Exception('refresh_token_not_found')), isTrue);
    expect(partnerSessionExpired(Exception('timeout')), isFalse);
  });

  testWidgets('erro ao abrir a conta depois do Google libera o botão', (
    tester,
  ) async {
    final previous = scapeUsesLiveBackend;
    scapeUsesLiveBackend = true;
    addTearDown(() => scapeUsesLiveBackend = previous);
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    addTearDown(auth.events.close);
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          partnerAuthGatewayProvider.overrideWithValue(auth),
          partnerGoogleSignInProvider.overrideWithValue(() async => null),
          partnerAccountLoadProvider.overrideWithValue(({
            String? preferVenueId,
          }) async {
            throw const PostgrestException(
              message: 'permission denied for table venues',
              code: '42501',
            );
          }),
        ],
        child: const MaterialApp(home: PartnerLoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(PartnerKeys.googleSignIn));
    await tester.pumpAndSettle();

    expect(find.text(PartnerMessages.couldNotOpenAccount), findsOneWidget);
    final button = tester.widget<OutlinedButton>(
      find.descendant(
        of: find.byKey(PartnerKeys.googleSignIn),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(button.onPressed, isNotNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('falha ao abrir a casa mostra Tentar de novo', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [partnerSessionProvider.overrideWith(_FailedSession.new)],
        child: const MaterialApp(home: PartnerScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(PartnerMessages.couldNotOpen), findsOneWidget);
    expect(find.text(PartnerMessages.retry), findsOneWidget);
    expect(find.byKey(AppKeys.retry), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}

class _FakeAuth extends PartnerAuthGateway {
  _FakeAuth({this.userId, this.email});

  @override
  String? userId;

  @override
  final String? email;

  final events = StreamController<AuthState>.broadcast();
  var localSignOuts = 0;

  @override
  Stream<AuthState> get onAuthStateChange => events.stream;

  void emitSignedOut() {
    userId = null;
    events.add(const AuthState(AuthChangeEvent.signedOut, null));
  }

  @override
  Future<void> signOut({SignOutScope scope = SignOutScope.local}) async {
    localSignOuts += 1;
    emitSignedOut();
  }
}

class _FailedSession extends PartnerSessionController {
  @override
  PartnerAccount? build() {
    return const PartnerAccount(
      email: 'casa@exemplo.com',
      houseId: '',
      houseName: '',
      userId: 'user-1',
      venueStatus: partnerSessionFailed,
    );
  }
}
