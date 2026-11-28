import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/data/account_data_rights.dart';
import 'package:scapematch/features/account/presentation/account_privacy_screen.dart';

class _FakeRights implements AccountDataRights {
  _FakeRights({this.blockers = const [], this.fail = false});

  final List<String> blockers;
  final bool fail;
  int exports = 0;
  int deletes = 0;

  @override
  Future<String> exportJson() async {
    exports++;
    if (fail) throw const AccountDataUnavailable();
    return '{"account":{"email":"a@b.c","cpf":"52998224725"}}';
  }

  @override
  Future<void> deleteAccount() async {
    deletes++;
    if (blockers.isNotEmpty) throw AccountDeletionBlocked(blockers);
    if (fail) throw const AccountDataUnavailable();
  }
}

Future<void> _pump(
  WidgetTester tester,
  AccountDataRights rights,
  String path,
) async {
  tester.view.physicalSize = const Size(400, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = GoRouter(
    initialLocation: path,
    routes: [
      GoRoute(path: '/data', builder: (_, _) => const AccountDataScreen()),
      GoRoute(
        path: '/delete',
        builder: (_, _) => const AccountDeletionScreen(),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [accountDataRightsProvider.overrideWithValue(rights)],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => scapeUsesLiveBackend = true);
  tearDown(() => scapeUsesLiveBackend = false);

  testWidgets('Meus dados busca a exportação do servidor', (tester) async {
    final rights = _FakeRights();
    await _pump(tester, rights, '/data');
    expect(find.byKey(AppKeys.accountDataJson), findsNothing);
    await tester.tap(find.byKey(AppKeys.accountDataExport));
    await tester.pumpAndSettle();
    expect(rights.exports, 1);
    expect(find.byKey(AppKeys.accountDataJson), findsOneWidget);
    expect(find.textContaining('a@b.c'), findsOneWidget);
    expect(find.byKey(AppKeys.accountDataSave), findsOneWidget);
    expect(find.byKey(const Key('account-data-copy')), findsNothing);
    // O CPF completo não aparece na tela.
    expect(find.textContaining('52998224725'), findsNothing);
    expect(find.textContaining('•••.•••.•••-25'), findsOneWidget);
  });

  testWidgets('Meus dados mostra aviso quando o servidor falha', (
    tester,
  ) async {
    await _pump(tester, _FakeRights(fail: true), '/data');
    await tester.tap(find.byKey(AppKeys.accountDataExport));
    await tester.pumpAndSettle();
    expect(find.textContaining('Não deu para buscar agora'), findsOneWidget);
    expect(find.byKey(AppKeys.accountDataJson), findsNothing);
  });

  testWidgets('excluir só habilita depois de digitar EXCLUIR', (tester) async {
    final rights = _FakeRights();
    await _pump(tester, rights, '/delete');
    FilledButton button() =>
        tester.widget<FilledButton>(find.byKey(AppKeys.accountDeleteConfirm));
    expect(button().onPressed, isNull);
    await tester.enterText(find.byKey(AppKeys.accountDeleteField), 'excluir');
    await tester.pump();
    expect(button().onPressed, isNull);
    await tester.enterText(find.byKey(AppKeys.accountDeleteField), 'EXCLUIR');
    await tester.pump();
    expect(button().onPressed, isNotNull);
    expect(rights.deletes, 0);
  });

  testWidgets('impeditivo aparece em português e a conta continua', (
    tester,
  ) async {
    final rights = _FakeRights(blockers: ['upcoming_session', 'open_payment']);
    await _pump(tester, rights, '/delete');
    await tester.enterText(find.byKey(AppKeys.accountDeleteField), 'EXCLUIR');
    await tester.pump();
    await tester.tap(find.byKey(AppKeys.accountDeleteConfirm));
    await tester.pumpAndSettle();
    expect(rights.deletes, 1);
    expect(find.text('Não dá para excluir agora:'), findsOneWidget);
    expect(find.textContaining('sessão marcada'), findsOneWidget);
    expect(find.textContaining('pagamento em andamento'), findsOneWidget);
  });

  testWidgets('falha de rede deixa repetir o pedido', (tester) async {
    final rights = _FakeRights(fail: true);
    await _pump(tester, rights, '/delete');
    await tester.enterText(find.byKey(AppKeys.accountDeleteField), 'EXCLUIR');
    await tester.pump();
    await tester.tap(find.byKey(AppKeys.accountDeleteConfirm));
    await tester.pumpAndSettle();
    expect(find.textContaining('Toque de novo'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(AppKeys.accountDeleteConfirm))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('na demonstração a exclusão continua sendo só exemplo', (
    tester,
  ) async {
    scapeUsesLiveBackend = false;
    final rights = _FakeRights();
    await _pump(tester, rights, '/delete');
    expect(find.byKey(AppKeys.accountDeleteField), findsNothing);
    expect(find.textContaining('neste exemplo'), findsOneWidget);
    expect(rights.deletes, 0);
  });

  test('a máscara do CPF mantém o resto e ignora JSON estranho', () {
    final masked = maskedExportForScreen(
      '{"account":{"cpf":"52998224725","email":"a@b.c"},"x":1}',
    );
    expect(masked, isNot(contains('52998224725')));
    expect(masked, contains('•••.•••.•••-25'));
    expect(masked, contains('a@b.c'));
    expect(maskedExportForScreen('não é json'), 'não é json');
    expect(maskedExportForScreen('{"account":{}}'), contains('account'));
  });

  test('cada impeditivo tem texto próprio', () {
    for (final code in [
      'owns_venue',
      'upcoming_session',
      'open_payment',
      'pending_refund',
    ]) {
      expect(accountBlockerLabel(code), isNot('Há uma pendência na conta.'));
    }
    expect(accountBlockerLabel('x'), 'Há uma pendência na conta.');
  });
}
