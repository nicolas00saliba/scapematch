import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/data/profile_avatar_store.dart';
import 'package:scapematch/features/account/presentation/account_screen.dart';
import 'package:scapematch/features/auth/data/supabase_auth_repository.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/auth/presentation/complete_signup_screen.dart';
import 'package:scapematch/features/social/presentation/social_providers.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/pump_app.dart';

const _userA = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const _userB = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
const _photoA =
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/$_userA/avatar.jpg?v=11';
const _photoA2 =
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/$_userA/avatar.jpg?v=22';
const _photoB =
    'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/$_userB/avatar.jpg?v=3';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await profileAvatarStore.load();
  });

  test('reabrir com sessão salva busca a foto e o usuário', () async {
    final harness = await _openSession(
      userId: _userA,
      profile: _profile(avatar: _photoA, username: 'anafoto'),
    );
    expect(harness.repo.signedInUser?.avatarUrl, isNull);
    expect(harness.repo.signedInUser?.username, isNull);

    final container = _container(harness.repo);
    addTearDown(container.dispose);
    expect(container.read(authSessionProvider)?.avatarUrl, isNull);

    await _waitFor(
      () => container.read(authSessionProvider)?.avatarUrl == _photoA,
    );
    expect(container.read(authSessionProvider)?.username, 'anafoto');
    expect(container.read(authSessionProvider)?.displayName, 'Ana Foto');
  });

  testWidgets('a Conta mostra a foto depois de reabrir, sem toque', (
    tester,
  ) async {
    final harness = await _openSession(
      userId: _userA,
      profile: _profile(avatar: _photoA, username: 'anafoto'),
    );
    await pumpScapeMatch(
      tester,
      overrides: [authRepositoryProvider.overrideWithValue(harness.repo)],
    );
    await tester.tap(find.byKey(AppKeys.accountTab));
    await tester.pumpAndSettle();
    expect(find.byType(AccountScreen), findsOneWidget);
    expect(find.text('Sua foto no EscapeMatch'), findsOneWidget);
    expect(find.text('Sem foto ainda'), findsNothing);
    expect(find.text('Alterar foto'), findsOneWidget);
    final image = tester.widget<Image>(
      find.descendant(
        of: find.byKey(AppKeys.accountAvatar),
        matching: find.byType(Image),
      ),
    );
    expect((image.image as NetworkImage).url, _photoA);
  });

  testWidgets('enquanto o perfil não chega, a Conta não diz que não há foto', (
    tester,
  ) async {
    final gate = Completer<void>();
    final harness = await _openSession(
      userId: _userA,
      profile: _profile(avatar: _photoA, username: 'anafoto'),
      hold: gate,
    );
    await pumpScapeMatch(
      tester,
      overrides: [authRepositoryProvider.overrideWithValue(harness.repo)],
    );
    await tester.tap(find.byKey(AppKeys.accountTab));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Sem foto ainda'), findsNothing);
    expect(find.text('Adicionar foto'), findsNothing);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Sua foto no EscapeMatch'), findsOneWidget);
  });

  test(
    'falha de rede na abertura tenta de novo e então mostra a foto',
    () async {
      final harness = await _openSession(
        userId: _userA,
        profile: _profile(avatar: _photoA, username: 'anafoto'),
        failTimes: 1,
      );
      final container = _container(harness.repo);
      addTearDown(container.dispose);
      container.read(authSessionProvider);
      await _waitFor(
        () => container.read(authSessionProvider)?.avatarUrl == _photoA,
      );
      expect(harness.http.profileReads, greaterThanOrEqualTo(2));
    },
  );

  test('refresh com erro mantém a foto e o usuário já carregados', () async {
    final harness = await _openSession(
      userId: _userA,
      profile: _profile(avatar: _photoA, username: 'anafoto'),
    );
    await harness.repo.refresh();
    expect(harness.repo.signedInUser?.avatarUrl, _photoA);
    harness.http.failProfiles = true;
    await harness.repo.refresh();
    expect(harness.repo.signedInUser?.avatarUrl, _photoA);
    expect(harness.repo.signedInUser?.username, 'anafoto');
  });

  testWidgets('servidor confirmando sem foto mostra Sem foto ainda', (
    tester,
  ) async {
    final harness = await _openSession(
      userId: _userA,
      profile: _profile(avatar: null, username: 'anafoto'),
    );
    await pumpScapeMatch(
      tester,
      overrides: [authRepositoryProvider.overrideWithValue(harness.repo)],
    );
    await tester.tap(find.byKey(AppKeys.accountTab));
    await tester.pumpAndSettle();
    expect(find.text('Sem foto ainda'), findsOneWidget);
    expect(find.text('Adicionar foto'), findsOneWidget);
    expect(find.text('Sua foto no EscapeMatch'), findsNothing);
  });

  test(
    'remover a foto apaga o cache e o servidor confirma a ausência',
    () async {
      SharedPreferences.setMockInitialValues({
        'profile_avatar_url_$_userA': _photoA,
      });
      final harness = await _openSession(
        userId: _userA,
        profile: _profile(avatar: _photoA, username: 'anafoto'),
      );
      await harness.repo.refresh();
      expect(harness.repo.signedInUser?.avatarUrl, _photoA);
      harness.http.profile = _profile(avatar: null, username: 'anafoto');
      expect(await harness.repo.saveAvatarUrl(null), isNull);
      expect(harness.repo.signedInUser?.avatarUrl, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('profile_avatar_url_$_userA'), isNull);
    },
  );

  test('logout limpa a foto guardada e a sessão', () async {
    final harness = await _openSession(
      userId: _userA,
      profile: _profile(avatar: _photoA, username: 'anafoto'),
    );
    final container = _container(harness.repo);
    addTearDown(container.dispose);
    await _waitFor(
      () => container.read(authSessionProvider)?.avatarUrl == _photoA,
    );
    await container.read(authSessionProvider.notifier).signOut();
    expect(container.read(authSessionProvider), isNull);
    expect(harness.repo.signedInUser, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('profile_avatar_url_$_userA'), isNull);
  });

  test('a foto de uma conta não aparece na outra', () async {
    SharedPreferences.setMockInitialValues({
      'profile_avatar_url_$_userA': _photoA,
    });
    final harness = await _openSession(
      userId: _userB,
      profile: _profile(avatar: _photoB, username: 'biafoto', name: 'Bia Foto'),
      hold: Completer<void>(),
    );
    expect(harness.repo.signedInUser?.id, _userB);
    expect(harness.repo.signedInUser?.avatarUrl, isNot(_photoA));
  });

  test('resposta atrasada não sobrescreve foto recém-trocada', () async {
    final first = Completer<void>();
    final harness = await _openSession(
      userId: _userA,
      profile: _profile(avatar: _photoA, username: 'anafoto'),
      hold: first,
    );
    final pending = harness.repo.refresh();
    harness.http.profile = _profile(avatar: _photoA2, username: 'anafoto');
    harness.http.hold = null;
    expect(await harness.repo.saveAvatarUrl(_photoA2), isNull);
    expect(harness.repo.signedInUser?.avatarUrl, _photoA2);
    first.complete();
    await pending;
    expect(harness.repo.signedInUser?.avatarUrl, _photoA2);
  });

  test(
    'a última avatar_url válida entra no primeiro quadro da mesma conta',
    () async {
      SharedPreferences.setMockInitialValues({
        'profile_avatar_url_$_userA': _photoA,
      });
      final gate = Completer<void>();
      final harness = await _openSession(
        userId: _userA,
        profile: _profile(avatar: _photoA, username: 'anafoto'),
        hold: gate,
      );
      await harness.repo.prepare();
      expect(harness.repo.signedInUser?.avatarUrl, _photoA);
      expect(harness.repo.signedInUser?.username, isNull);
      gate.complete();
    },
  );

  test('resposta atrasada não volta depois do logout', () async {
    final gate = Completer<void>();
    final harness = await _openSession(
      userId: _userA,
      profile: _profile(avatar: _photoA, username: 'anafoto'),
      hold: gate,
    );
    final pending = harness.repo.refresh();
    await harness.repo.signOut();
    gate.complete();
    await pending;
    expect(harness.repo.signedInUser, isNull);
  });

  test(
    'Google completo não fica pendente só porque o perfil ainda não veio',
    () async {
      final gate = Completer<void>();
      final harness = await _openSession(
        userId: _userA,
        google: true,
        birthDate: '1990-01-15',
        profile: _profile(
          avatar: _photoA,
          username: 'anafoto',
          birthDate: '1990-01-15',
        ),
        hold: gate,
      );
      expect(harness.repo.signedInUser?.googleProfilePending, isFalse);
      final container = _container(harness.repo);
      addTearDown(container.dispose);
      expect(
        container.read(authSessionProvider)?.googleProfilePending,
        isFalse,
      );
      gate.complete();
      await _waitFor(
        () => container.read(authSessionProvider)?.avatarUrl == _photoA,
      );
      expect(
        container.read(authSessionProvider)?.googleProfilePending,
        isFalse,
      );
    },
  );

  testWidgets('Google incompleto continua no completar cadastro', (
    tester,
  ) async {
    final harness = await _openSession(
      userId: _userA,
      google: true,
      profile: _profile(avatar: null, username: null, birthDate: null),
    );
    await pumpScapeMatch(
      tester,
      overrides: [authRepositoryProvider.overrideWithValue(harness.repo)],
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompleteSignupScreen), findsOneWidget);
    expect(harness.repo.signedInUser?.googleProfilePending, isTrue);
  });

  testWidgets('Google completo reaberto não vai para o cadastro', (
    tester,
  ) async {
    final harness = await _openSession(
      userId: _userA,
      google: true,
      birthDate: '1990-01-15',
      profile: _profile(
        avatar: _photoA,
        username: 'anafoto',
        birthDate: '1990-01-15',
      ),
    );
    await pumpScapeMatch(
      tester,
      overrides: [authRepositoryProvider.overrideWithValue(harness.repo)],
    );
    await tester.pumpAndSettle();
    expect(find.byType(CompleteSignupScreen), findsNothing);
    expect(find.byType(AccountScreen), findsNothing);
    await tester.tap(find.byKey(AppKeys.accountTab));
    await tester.pumpAndSettle();
    expect(find.text('Sua foto no EscapeMatch'), findsOneWidget);
  });

  test('o username da sessão chega ao social depois de reabrir', () async {
    final harness = await _openSession(
      userId: _userA,
      profile: _profile(avatar: _photoA, username: 'anafoto'),
    );
    final container = _container(harness.repo);
    addTearDown(container.dispose);
    container.read(authSessionProvider);
    await _waitFor(
      () => container.read(authSessionProvider)?.username == 'anafoto',
    );
    final view = await container.read(socialViewProvider.future);
    expect(view?.me.username, 'anafoto');
  });
}

ProviderContainer _container(SupabaseAuthRepository repo) {
  return ProviderContainer(
    overrides: [authRepositoryProvider.overrideWithValue(repo)],
  );
}

Future<void> _waitFor(bool Function() done) async {
  final end = DateTime.now().add(const Duration(seconds: 3));
  while (DateTime.now().isBefore(end)) {
    if (done()) return;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  fail('a condição não aconteceu a tempo');
}

Map<String, dynamic> _profile({
  required String? avatar,
  required String? username,
  String name = 'Ana Foto',
  String? birthDate = '1991-02-03',
}) {
  return {
    'display_name': name,
    'birth_date': birthDate,
    'username': username,
    'avatar_url': avatar,
  };
}

Future<_Harness> _openSession({
  required String userId,
  required Map<String, dynamic> profile,
  bool google = false,
  String? birthDate,
  Completer<void>? hold,
  int failTimes = 0,
}) async {
  final fake = _ProfileHttp(profile: profile, hold: hold, failTimes: failTimes);
  final client = SupabaseClient(
    'https://example.supabase.co',
    'anon-test',
    httpClient: fake,
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  await client.auth.recoverSession(
    jsonEncode(
      _sessionJson(userId: userId, google: google, birthDate: birthDate),
    ),
  );
  return _Harness(SupabaseAuthRepository(client), fake);
}

Map<String, dynamic> _sessionJson({
  required String userId,
  required bool google,
  String? birthDate,
}) {
  return {
    'access_token': 'token-$userId',
    'token_type': 'bearer',
    'refresh_token': 'refresh-$userId',
    'user': {
      'id': userId,
      'aud': 'authenticated',
      'email': google
          ? 'google-$userId@exemplo.invalid'
          : 'ana@exemplo.invalid',
      'created_at': '2026-01-01T00:00:00Z',
      'app_metadata': {
        'provider': google ? 'google' : 'email',
        'providers': [google ? 'google' : 'email'],
      },
      'user_metadata': {
        'display_name': google ? 'Ana Google' : 'Ana Auth',
        'birth_date': ?birthDate,
      },
      'identities': [
        {
          'id': userId,
          'user_id': userId,
          'identity_id': userId,
          'provider': google ? 'google' : 'email',
          'identity_data': <String, dynamic>{},
          'created_at': '2026-01-01T00:00:00Z',
          'last_sign_in_at': '2026-01-01T00:00:00Z',
        },
      ],
    },
  };
}

class _Harness {
  _Harness(this.repo, this.http);

  final SupabaseAuthRepository repo;
  final _ProfileHttp http;
}

class _ProfileHttp extends http.BaseClient {
  _ProfileHttp({required this.profile, this.hold, this.failTimes = 0});

  Map<String, dynamic> profile;
  Completer<void>? hold;
  int failTimes;
  var failProfiles = false;
  var profileReads = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path;
    if (path.contains('/auth/v1/logout')) {
      return _json(204, '', request: request);
    }
    if (path.contains('/profiles')) {
      profileReads += 1;
      final snapshot = Map<String, dynamic>.from(profile);
      final waiter = hold;
      if (waiter != null) await waiter.future;
      if (failProfiles || failTimes > 0) {
        if (failTimes > 0) failTimes -= 1;
        throw http.ClientException('sem rede', request.url);
      }
      if (request.method == 'PATCH') {
        return _json(200, '[]', request: request);
      }
      return _json(200, jsonEncode([snapshot]), request: request);
    }
    return _json(200, '[]', request: request);
  }

  http.StreamedResponse _json(
    int status,
    String body, {
    http.BaseRequest? request,
  }) {
    return http.StreamedResponse(
      Stream<List<int>>.value(utf8.encode(body)),
      status,
      headers: {'content-type': 'application/json'},
      request: request,
    );
  }
}
