import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/force_update/data/min_version_repository.dart';
import 'package:scapematch/features/force_update/domain/min_version_policy.dart';
import 'package:scapematch/features/force_update/presentation/force_update_gate.dart';
import 'package:scapematch/features/force_update/presentation/force_update_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _androidMin = MinVersionConfig(
  platform: 'android',
  minVersion: '1.2.0',
  storeUrl:
      'https://play.google.com/store/apps/details?id=br.com.escapematch.app',
);

const _androidAllow = MinVersionConfig(
  platform: 'android',
  minVersion: '1.0.0',
  storeUrl:
      'https://play.google.com/store/apps/details?id=br.com.escapematch.app',
);

class _ScriptedRepository extends MinVersionRepository {
  _ScriptedRepository({
    this.cached,
    this.fresh,
    this.cacheError = false,
    this.fetchDelay = Duration.zero,
  });

  MinVersionConfig? cached;
  MinVersionConfig? fresh;
  final bool cacheError;
  final Duration fetchDelay;
  bool fetchError = false;
  int fetchCalls = 0;
  int cacheReads = 0;

  @override
  Future<MinVersionConfig?> readCache(String platform) async {
    cacheReads += 1;
    if (cacheError) throw Exception('cache ilegível');
    return cached;
  }

  @override
  Future<MinVersionConfig?> fetch(String platform) async {
    fetchCalls += 1;
    if (fetchDelay > Duration.zero) {
      await Future<void>.delayed(fetchDelay);
    }
    if (fetchError) throw Exception('sem conexão');
    return fresh;
  }
}

Widget _app(ForceUpdateGate gate) {
  return MaterialApp(theme: buildAppTheme(Brightness.light), home: gate);
}

ForceUpdateGate _gate({
  required MinVersionRepository repository,
  String installed = '1.0.0',
  Duration timeout = const Duration(seconds: 5),
}) {
  return ForceUpdateGate(
    web: false,
    mode: AppMode.real,
    supabaseReady: true,
    platform: TargetPlatform.android,
    installedVersion: installed,
    repository: repository,
    fetchTimeout: timeout,
    child: const Text('conteudo-livre'),
  );
}

void main() {
  test('URL da loja só vale com https e host', () {
    expect(
      forceUpdateStoreUri(
        'https://play.google.com/store/apps/details?id=br.com.escapematch.app',
      ),
      isNotNull,
    );
    expect(forceUpdateStoreUri('http://play.google.com/store'), isNull);
    expect(forceUpdateStoreUri('não é url'), isNull);
    expect(forceUpdateStoreUri('https://'), isNull);
  });

  test(
    'falha ao gravar o cache não descarta a configuração do servidor',
    () async {
      SharedPreferences.setMockInitialValues({});
      final repository = MinVersionRepository(
        preferences: () async => throw Exception('disco cheio'),
      );
      final kept = await repository.cacheFetchedConfig(_androidMin);
      expect(kept.minVersion, '1.2.0');
      expect(await repository.readCache('android'), isNull);
    },
  );

  testWidgets('cache que bloqueia aparece antes da rede lenta', (tester) async {
    final repository = _ScriptedRepository(
      cached: _androidMin,
      fresh: _androidMin,
      fetchDelay: const Duration(seconds: 2),
    );
    await tester.pumpWidget(_app(_gate(repository: repository)));
    await tester.pump();

    expect(find.text('Atualize o app'), findsOneWidget);
    expect(find.text('conteudo-livre'), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Atualize o app'), findsOneWidget);
  });

  testWidgets('timeout do fetch conta como falha de rede', (tester) async {
    final repository = _ScriptedRepository(
      cached: _androidMin,
      fresh: _androidAllow,
      fetchDelay: const Duration(seconds: 2),
    );
    await tester.pumpWidget(
      _app(
        _gate(
          repository: repository,
          timeout: const Duration(milliseconds: 20),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Atualize o app'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 30));
    await tester.pumpAndSettle();
    // Sem resposta a tempo, o cache antigo continua bloqueando.
    expect(find.text('Atualize o app'), findsOneWidget);
    expect(find.text('conteudo-livre'), findsNothing);
    // O fetch atrasado ainda completa depois do timeout; o teste espera o timer.
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('falha ao ler o cache não derruba o gate', (tester) async {
    final repository = _ScriptedRepository(
      cacheError: true,
      fresh: _androidAllow,
    );
    await tester.pumpWidget(
      _app(_gate(repository: repository, installed: '1.0.0')),
    );
    await tester.pumpAndSettle();

    expect(find.text('conteudo-livre'), findsOneWidget);
    expect(find.text('Atualize o app'), findsNothing);
  });

  testWidgets('URL inválida mostra a orientação da loja do aparelho', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: const ForceUpdateScreen(
          minVersion: '1.2.0',
          storeUrl: 'http://loja.exemplo',
        ),
      ),
    );

    expect(find.text('Atualize o app'), findsOneWidget);
    expect(find.byKey(AppKeys.forceUpdateStore), findsNothing);
    expect(
      find.text('Abra a loja do aparelho e atualize o EscapeMatch.'),
      findsOneWidget,
    );
  });

  testWidgets('voltar ao primeiro plano reavalia sem liberar bloqueio', (
    tester,
  ) async {
    final repository = _ScriptedRepository(
      cached: _androidMin,
      fresh: _androidMin,
      fetchDelay: const Duration(milliseconds: 40),
    );
    await tester.pumpWidget(_app(_gate(repository: repository)));
    await tester.pumpAndSettle();
    expect(find.text('Atualize o app'), findsOneWidget);
    final callsAfterStart = repository.fetchCalls;

    repository.fetchError = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('Atualize o app'), findsOneWidget);
    expect(find.text('conteudo-livre'), findsNothing);

    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(repository.fetchCalls, greaterThan(callsAfterStart));
    expect(find.text('Atualize o app'), findsOneWidget);
  });

  testWidgets('resposta nova do servidor prevalece sobre cache atrasado', (
    tester,
  ) async {
    final repository = _SlowCacheRepository();
    await tester.pumpWidget(
      _app(_gate(repository: repository, installed: '1.0.0')),
    );
    await tester.pump();
    // O cache ainda não voltou; a tela livre pode aparecer até a decisão.
    repository.completeCache(_androidMin);
    await tester.pump();
    repository.completeFetch(_androidAllow);
    await tester.pumpAndSettle();

    expect(find.text('conteudo-livre'), findsOneWidget);
    expect(find.text('Atualize o app'), findsNothing);
  });
}

class _SlowCacheRepository extends MinVersionRepository {
  final _cache = Completer<MinVersionConfig?>();
  final _fetch = Completer<MinVersionConfig?>();

  void completeCache(MinVersionConfig? value) {
    if (!_cache.isCompleted) _cache.complete(value);
  }

  void completeFetch(MinVersionConfig? value) {
    if (!_fetch.isCompleted) _fetch.complete(value);
  }

  @override
  Future<MinVersionConfig?> readCache(String platform) => _cache.future;

  @override
  Future<MinVersionConfig?> fetch(String platform) => _fetch.future;
}
