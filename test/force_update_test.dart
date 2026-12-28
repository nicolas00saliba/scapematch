import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/force_update/data/min_version_repository.dart';
import 'package:scapematch/features/force_update/domain/app_version.dart';
import 'package:scapematch/features/force_update/domain/min_version_policy.dart';
import 'package:scapematch/features/force_update/presentation/force_update_gate.dart';
import 'package:scapematch/features/force_update/presentation/force_update_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeMinVersionRepository extends MinVersionRepository {
  _FakeMinVersionRepository({this.fresh, this.fail = false, this.cached});

  final MinVersionConfig? fresh;
  final bool fail;
  final MinVersionConfig? cached;

  @override
  Future<MinVersionConfig?> fetch(String platform) async {
    if (fail) throw Exception('sem conexão');
    return fresh;
  }

  @override
  Future<MinVersionConfig?> readCache(String platform) async => cached;
}

void main() {
  const androidMin = MinVersionConfig(
    platform: 'android',
    minVersion: '1.2.0',
    storeUrl:
        'https://play.google.com/store/apps/details?id=br.com.escapematch.app',
  );

  test('compara versão instalada com o mínimo', () {
    expect(compareAppVersions('1.0.0', '1.0.0'), 0);
    expect(isBelowMinimumVersion('1.0.0', '1.0.1'), isTrue);
    expect(isBelowMinimumVersion('1.0.0+1', '1.0.0'), isFalse);
    expect(isBelowMinimumVersion('1.10.0', '1.9.0'), isFalse);
  });

  test('abaixo do mínimo bloqueia', () {
    final decision = decideMinVersion(
      applies: true,
      installedVersion: '1.0.0',
      fresh: androidMin,
      cached: null,
      fetchFailed: false,
    );
    expect(decision.blocked, isTrue);
    expect(decision.minVersion, '1.2.0');
  });

  test('igual ou acima do mínimo segue normalmente', () {
    expect(
      decideMinVersion(
        applies: true,
        installedVersion: '1.2.0',
        fresh: androidMin,
        cached: null,
        fetchFailed: false,
      ).blocked,
      isFalse,
    );
    expect(
      decideMinVersion(
        applies: true,
        installedVersion: '1.3.0',
        fresh: androidMin,
        cached: null,
        fetchFailed: false,
      ).blocked,
      isFalse,
    );
  });

  test('a semente 1.0.0 não bloqueia a versão atual', () {
    const seed = MinVersionConfig(platform: 'android', minVersion: '1.0.0');
    expect(
      decideMinVersion(
        applies: true,
        installedVersion: '1.0.0',
        fresh: seed,
        cached: null,
        fetchFailed: false,
      ).blocked,
      isFalse,
    );
  });

  test('a web nunca entra na trava', () {
    expect(
      minVersionApplies(web: true, mode: AppMode.real, supabaseReady: true),
      isFalse,
    );
    expect(
      decideMinVersion(
        applies: false,
        installedVersion: '0.0.1',
        fresh: androidMin,
        cached: androidMin,
        fetchFailed: false,
      ).blocked,
      isFalse,
    );
  });

  test('sem conexão usa o último mínimo gravado', () {
    final decision = decideMinVersion(
      applies: true,
      installedVersion: '1.0.0',
      fresh: null,
      cached: androidMin,
      fetchFailed: true,
    );
    expect(decision.blocked, isTrue);
  });

  test('sem conexão e sem cache não bloqueia', () {
    final decision = decideMinVersion(
      applies: true,
      installedVersion: '1.0.0',
      fresh: null,
      cached: null,
      fetchFailed: true,
    );
    expect(decision.blocked, isFalse);
  });

  testWidgets('a tela pede para atualizar e mostra o link da loja', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: const ForceUpdateScreen(
          minVersion: '1.2.0',
          storeUrl: 'https://play.google.com/store/apps/details?id=br.com.escapematch.app',
        ),
      ),
    );

    expect(find.text('Atualize o app'), findsOneWidget);
    expect(find.byKey(AppKeys.forceUpdateStore), findsOneWidget);
    expect(find.text('Abrir a loja'), findsOneWidget);
  });

  testWidgets('versão abaixo do mínimo cobre o app', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: ForceUpdateGate(
          web: false,
          mode: AppMode.real,
          supabaseReady: true,
          platform: TargetPlatform.android,
          installedVersion: '1.0.0',
          repository: _FakeMinVersionRepository(fresh: androidMin),
          child: const Text('conteudo-livre'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Atualize o app'), findsOneWidget);
    expect(find.text('conteudo-livre'), findsNothing);
  });

  testWidgets('versão igual ao mínimo deixa o app seguir', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: ForceUpdateGate(
          web: false,
          mode: AppMode.real,
          supabaseReady: true,
          platform: TargetPlatform.android,
          installedVersion: '1.2.0',
          repository: _FakeMinVersionRepository(fresh: androidMin),
          child: const Text('conteudo-livre'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('conteudo-livre'), findsOneWidget);
    expect(find.text('Atualize o app'), findsNothing);
  });

  testWidgets('sem conexão e com cache antigo o gate bloqueia', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: ForceUpdateGate(
          web: false,
          mode: AppMode.real,
          supabaseReady: true,
          platform: TargetPlatform.android,
          installedVersion: '1.0.0',
          repository: _FakeMinVersionRepository(fail: true, cached: androidMin),
          child: const Text('conteudo-livre'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Atualize o app'), findsOneWidget);
    expect(find.text('conteudo-livre'), findsNothing);
  });

  testWidgets('na web o gate não bloqueia versão antiga', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: ForceUpdateGate(
          web: true,
          mode: AppMode.real,
          supabaseReady: true,
          platform: TargetPlatform.android,
          installedVersion: '0.0.1',
          repository: _FakeMinVersionRepository(fresh: androidMin),
          child: const Text('conteudo-livre'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('conteudo-livre'), findsOneWidget);
    expect(find.byKey(AppKeys.forceUpdateScreen), findsNothing);
  });
}
