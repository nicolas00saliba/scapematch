import 'dart:async';

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_signup_gateway.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_venue_choice.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_google_account.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_login_screen.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_signup_screen.dart';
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

  test('42501 em loadPartnerAccount sem sessão do Auth volta ao login', () async {
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    final container = containerCom(
      auth: auth,
      load: ({String? preferVenueId}) async {
        auth.userId = null; // o refresh falhou e o Auth removeu a sessão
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

  test('erro retentável do Auth mostra Tentar de novo', () async {
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    final container = containerCom(
      auth: auth,
      load: ({String? preferVenueId}) async {
        throw AuthRetryableFetchException(
          message: 'Failed host lookup',
          statusCode: '503',
        );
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

  test('signedOut com currentSession aberta não zera o estado', () async {
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    final container = containerCom(
      auth: auth,
      load: ({String? preferVenueId}) async => account,
    );

    container.read(partnerSessionProvider);
    await pumpEventQueue();
    auth.events.add(const AuthState(AuthChangeEvent.signedOut, null));
    await pumpEventQueue();

    expect(container.read(partnerSessionProvider)?.houseId, 'casa-1');
    expect(auth.localSignOuts, 0);
  });

  test('falha ao salvar a unidade mantém a casa aberta', () async {
    const ninja = PartnerVenueOption(
      id: 'casa-1',
      name: 'Ninja',
      status: 'approved',
    );
    const outra = PartnerVenueOption(
      id: 'casa-2',
      name: 'Outra',
      status: 'approved',
    );
    final duas = PartnerAccount(
      email: 'casa@exemplo.com',
      houseId: 'casa-1',
      houseName: 'Ninja',
      userId: 'user-1',
      venueStatus: 'approved',
      venues: [ninja, outra],
    );
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    final previous = scapeUsesLiveBackend;
    scapeUsesLiveBackend = true;
    addTearDown(() => scapeUsesLiveBackend = previous);
    addTearDown(auth.events.close);
    final container = ProviderContainer(
      overrides: [
        partnerAuthGatewayProvider.overrideWithValue(auth),
        partnerAccountLoadProvider.overrideWithValue(
          ({String? preferVenueId}) async => duas,
        ),
        partnerVenuePreferenceProvider.overrideWithValue((
          userId,
          venueId,
        ) async {
          throw StateError('prefs');
        }),
      ],
    );
    addTearDown(container.dispose);

    container.read(partnerSessionProvider);
    await pumpEventQueue();
    await container.read(partnerSessionProvider.notifier).openVenue('casa-2');

    final session = container.read(partnerSessionProvider);
    expect(session?.houseId, 'casa-2');
    expect(session?.houseName, 'Outra');
    expect(session?.venueStatus, 'approved');
    expect(auth.localSignOuts, 0);
  });

  test(
    'reload com a casa aberta mantém a conta se o erro não é de sessão',
    () async {
      var fail = false;
      final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
      final container = containerCom(
        auth: auth,
        load: ({String? preferVenueId}) async {
          if (fail) throw Exception('timeout');
          return account;
        },
      );

      container.read(partnerSessionProvider);
      await pumpEventQueue();
      expect(container.read(partnerSessionProvider)?.houseId, 'casa-1');

      fail = true;
      await container.read(partnerSessionProvider.notifier).reload();

      final session = container.read(partnerSessionProvider);
      expect(session?.houseId, 'casa-1');
      expect(session?.houseName, 'Ninja');
      expect(session?.venueStatus, 'approved');
      expect(auth.localSignOuts, 0);
      expect(
        container.read(partnerSessionNoticeProvider).text,
        PartnerMessages.couldNotRefresh,
      );
    },
  );

  test('onError do Auth só encerra sessão morta sem currentSession', () async {
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    final container = containerCom(
      auth: auth,
      load: ({String? preferVenueId}) async => account,
    );

    container.read(partnerSessionProvider);
    await pumpEventQueue();
    expect(container.read(partnerSessionProvider)?.houseId, 'casa-1');

    auth.events.addError(
      const AuthException(
        'Invalid Refresh Token',
        code: 'refresh_token_not_found',
      ),
    );
    await pumpEventQueue();
    expect(container.read(partnerSessionProvider)?.houseId, 'casa-1');
    expect(auth.localSignOuts, 0);

    auth.userId = null;
    auth.events.addError(
      AuthRetryableFetchException(
        message: 'Failed host lookup',
        statusCode: '503',
      ),
    );
    await pumpEventQueue();
    expect(container.read(partnerSessionProvider)?.houseId, 'casa-1');
    expect(auth.localSignOuts, 0);

    auth.events.addError(
      const AuthException(
        'Invalid Refresh Token',
        code: 'refresh_token_not_found',
      ),
    );
    await pumpEventQueue();

    expect(container.read(partnerSessionProvider), isNull);
    expect(auth.localSignOuts, 1);
  });

  test('falha clara de autenticação leva ao login mesmo com sessão viva', () {
    const jwt301 = PostgrestException(message: 'JWT expired', code: 'PGRST301');
    const jwt303 = PostgrestException(message: 'JWT expired', code: 'PGRST303');
    const refresh = AuthException(
      'Invalid Refresh Token',
      code: 'refresh_token_not_found',
    );
    for (final hasSession in [true, false]) {
      expect(partnerSessionExpired(jwt301, hasSession: hasSession), isTrue);
      expect(partnerSessionExpired(jwt303, hasSession: hasSession), isTrue);
      expect(partnerSessionExpired(refresh, hasSession: hasSession), isTrue);
      expect(
        partnerSessionExpired(
          Exception('refresh_token_not_found'),
          hasSession: hasSession,
        ),
        isTrue,
      );
      expect(
        partnerSessionExpired(
          const PostgrestException(message: 'JWT expired', code: '401'),
          hasSession: hasSession,
        ),
        isTrue,
      );
      expect(
        partnerSessionExpired(
          const FunctionException(status: 401, reasonPhrase: 'Invalid JWT'),
          hasSession: hasSession,
        ),
        isTrue,
      );
    }
    expect(
      partnerSessionExpired(Exception('timeout'), hasSession: false),
      isFalse,
    );
    expect(
      partnerSessionExpired(
        AuthRetryableFetchException(message: 'SocketException'),
        hasSession: false,
      ),
      isFalse,
    );
    expect(
      partnerSessionExpired(
        const AuthException('bad gateway', statusCode: '502'),
        hasSession: false,
      ),
      isFalse,
    );
  });

  test('42501 e 403 só levam ao login quando a sessão do Auth já sumiu', () {
    const denied = PostgrestException(
      message: 'permission denied for table venues',
      code: '42501',
    );
    const forbidden = PostgrestException(message: 'forbidden', code: '403');
    const fn403 = FunctionException(status: 403);
    for (final error in [denied, forbidden, fn403]) {
      expect(partnerSessionExpired(error, hasSession: true), isFalse);
      expect(partnerSessionExpired(error, hasSession: false), isTrue);
    }
    expect(
      partnerSessionExpired(
        const FunctionException(status: 500),
        hasSession: false,
      ),
      isFalse,
    );
  });

  test('42501 com a sessão viva na carga mostra Tentar de novo sem sair', () async {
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

    container.read(partnerSessionProvider);
    await pumpEventQueue();

    expect(
      container.read(partnerSessionProvider)?.venueStatus,
      partnerSessionFailed,
    );
    expect(auth.localSignOuts, 0);
  });

  test('ticket antigo com 42501 e sessão sumida não derruba a carga nova', () async {
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    final first = Completer<PartnerAccount?>();
    var calls = 0;
    final container = containerCom(
      auth: auth,
      load: ({String? preferVenueId}) {
        calls += 1;
        if (calls == 1) return first.future;
        return Future.value(account);
      },
    );

    container.read(partnerSessionProvider);
    await pumpEventQueue();
    await container.read(partnerSessionProvider.notifier).reload();
    await pumpEventQueue();
    expect(container.read(partnerSessionProvider)?.houseId, 'casa-1');

    first.completeError(
      const PostgrestException(
        message: 'permission denied for table venues',
        code: '42501',
      ),
    );
    await pumpEventQueue();

    expect(container.read(partnerSessionProvider)?.houseId, 'casa-1');
    expect(auth.localSignOuts, 0);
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
    expect(find.text(PartnerMessages.signOut), findsOneWidget);
    expect(find.byKey(AppKeys.retry), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('Tentar de novo recarrega a conta', (tester) async {
    final previousLive = scapeUsesLiveBackend;
    final previousReady = scapeSupabaseReady;
    scapeUsesLiveBackend = true;
    scapeSupabaseReady = false;
    addTearDown(() {
      scapeUsesLiveBackend = previousLive;
      scapeSupabaseReady = previousReady;
    });
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var calls = 0;
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    addTearDown(auth.events.close);
    const pending = PartnerAccount(
      email: 'casa@exemplo.com',
      houseId: 'casa-1',
      houseName: 'Ninja',
      userId: 'user-1',
      venueStatus: 'pending',
    );

    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          partnerAuthGatewayProvider.overrideWithValue(auth),
          partnerAccountLoadProvider.overrideWithValue(({
            String? preferVenueId,
          }) async {
            calls += 1;
            if (calls == 1) throw Exception('timeout');
            return pending;
          }),
        ],
        child: const MaterialApp(home: PartnerScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(PartnerMessages.couldNotOpen), findsOneWidget);
    expect(find.text(PartnerMessages.signOut), findsOneWidget);

    await tester.tap(find.byKey(AppKeys.retry));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text(PartnerMessages.awaitingTitle), findsOneWidget);
    expect(find.text('Ninja'), findsOneWidget);
    expect(find.text(PartnerMessages.couldNotOpen), findsNothing);
  });

  testWidgets('reload com o painel aberto avisa e mantém a casa', (
    tester,
  ) async {
    final previousLive = scapeUsesLiveBackend;
    final previousReady = scapeSupabaseReady;
    scapeUsesLiveBackend = true;
    scapeSupabaseReady = false;
    addTearDown(() {
      scapeUsesLiveBackend = previousLive;
      scapeSupabaseReady = previousReady;
    });
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var fail = false;
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    addTearDown(auth.events.close);
    const pending = PartnerAccount(
      email: 'casa@exemplo.com',
      houseId: 'casa-1',
      houseName: 'Ninja',
      userId: 'user-1',
      venueStatus: 'pending',
    );

    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          partnerAuthGatewayProvider.overrideWithValue(auth),
          partnerAccountLoadProvider.overrideWithValue(({
            String? preferVenueId,
          }) async {
            if (fail) throw Exception('timeout');
            return pending;
          }),
        ],
        child: const MaterialApp(home: PartnerScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.awaitingTitle), findsOneWidget);

    fail = true;
    await tester.tap(find.text(PartnerMessages.refresh));
    await tester.pump();
    await tester.pump();

    expect(find.text(PartnerMessages.couldNotRefresh), findsOneWidget);
    expect(find.text('Ninja'), findsOneWidget);
    expect(find.text(PartnerMessages.awaitingTitle), findsOneWidget);
    expect(find.text(PartnerMessages.couldNotOpen), findsNothing);
    expect(auth.localSignOuts, 0);
  });

  testWidgets('erro que não é de sessão no Google sai do Auth', (tester) async {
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
            throw Exception('timeout');
          }),
        ],
        child: const MaterialApp(home: PartnerLoginScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(PartnerKeys.googleSignIn));
    await tester.pumpAndSettle();

    expect(find.text(PartnerMessages.couldNotOpenAccount), findsOneWidget);
    expect(auth.localSignOuts, greaterThan(0));
    expect(auth.userId, isNull);
  });

  testWidgets('cadastro com falha ao abrir a conta sai do Auth', (
    tester,
  ) async {
    final previous = scapeUsesLiveBackend;
    scapeUsesLiveBackend = true;
    addTearDown(() => scapeUsesLiveBackend = previous);
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    addTearDown(auth.events.close);
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [partnerAuthGatewayProvider.overrideWithValue(auth)],
        child: MaterialApp(
          home: PartnerSignupScreen(gateway: _SignedInGateway()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(PartnerKeys.partnerEmail), 'Casa Lume');
    await tester.enterText(find.byType(TextField).at(1), 'casa@exemplo.com');
    await tester.enterText(
      find.byKey(PartnerKeys.partnerSignupPassword),
      'Casa1234',
    );
    await tester.ensureVisible(find.byKey(PartnerKeys.partnerSignupTerms));
    await tester.tap(find.byKey(PartnerKeys.partnerSignupTerms));
    await tester.pump();
    await tester.tap(find.byKey(PartnerKeys.partnerSubmit));
    await tester.pumpAndSettle();

    expect(find.text(PartnerMessages.couldNotOpenAccount), findsOneWidget);
    expect(auth.localSignOuts, greaterThan(0));
    expect(auth.userId, isNull);
  });

  test('ESCAPEMATCH-PARCEIRO-2: signedOut durante a carga e 42501 depois volta ao login', () async {
    final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
    final gate = Completer<PartnerAccount?>();
    final container = containerCom(
      auth: auth,
      load: ({String? preferVenueId}) => gate.future,
    );

    container.read(partnerSessionProvider);
    await pumpEventQueue();
    expect(container.read(partnerSessionProvider)?.venueStatus, 'loading');

    // O refresh falha (refresh_token_not_found): o Auth remove a sessão.
    auth.emitSignedOut();
    await pumpEventQueue();

    // A consulta de venues sai como anon e o Postgres responde 42501.
    gate.completeError(
      const PostgrestException(
        message: 'permission denied for table venues',
        code: '42501',
      ),
    );
    await pumpEventQueue();

    expect(container.read(partnerSessionProvider), isNull);
  });

  test(
    'sessão do Auth já sumiu: reload não consulta a casa e vai ao login',
    () async {
      final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
      var loads = 0;
      final container = containerCom(
        auth: auth,
        load: ({String? preferVenueId}) async {
          loads += 1;
          return account;
        },
      );

      container.read(partnerSessionProvider);
      await pumpEventQueue();
      expect(container.read(partnerSessionProvider)?.houseId, 'casa-1');
      expect(loads, 1);

      auth.userId = null; // sessão local sumiu sem evento
      await container.read(partnerSessionProvider.notifier).reload();

      expect(loads, 1);
      expect(container.read(partnerSessionProvider), isNull);
    },
  );

  test(
    'carga volta com a sessão do Auth já sumida não reabre a casa',
    () async {
      final auth = _FakeAuth(userId: 'user-1', email: 'casa@exemplo.com');
      final container = containerCom(
        auth: auth,
        load: ({String? preferVenueId}) async {
          auth.userId = null;
          return account;
        },
      );

      container.read(partnerSessionProvider);
      await pumpEventQueue();

      expect(container.read(partnerSessionProvider), isNull);
    },
  );


  testWidgets(
    'painel: 42501 com a sessão viva mostra Não foi possível abrir e não sai',
    (tester) async {
      final previousLive = scapeUsesLiveBackend;
      final previousReady = scapeSupabaseReady;
      scapeUsesLiveBackend = true;
      scapeSupabaseReady = false;
      addTearDown(() {
        scapeUsesLiveBackend = previousLive;
        scapeSupabaseReady = previousReady;
      });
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
            partnerAccountLoadProvider.overrideWithValue(
              ({String? preferVenueId}) async => account,
            ),
            partnerRepositoryProvider.overrideWithValue(_DeniedDesk()),
          ],
          child: const MaterialApp(home: PartnerScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(PartnerMessages.couldNotOpen), findsOneWidget);
      expect(find.text(PartnerMessages.retry), findsOneWidget);
      expect(find.byType(PartnerLoginScreen), findsNothing);
      expect(auth.localSignOuts, 0);
      expect(auth.userId, 'user-1');
    },
  );
}

class _SignedInGateway extends PartnerSignupGateway {
  @override
  Future<({PartnerSignupStatus? status, String? error})> create({
    required String name,
    required String email,
    required String password,
  }) async {
    return (status: PartnerSignupStatus.signedIn, error: null);
  }
}

class _FakeAuth extends PartnerAuthGateway {
  _FakeAuth({this.userId, this.email});

  @override
  String? userId;

  @override
  final String? email;

  @override
  bool get hasCurrentSession => userId != null;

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

class _DeniedDesk implements PartnerDesk {
  @override
  Future<PartnerSnapshot> load(
    String houseId, {
    VenueFiscalProfile fiscal = demoHouseFiscal,
  }) async {
    throw const PostgrestException(
      message: 'permission denied for table venues',
      code: '42501',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
