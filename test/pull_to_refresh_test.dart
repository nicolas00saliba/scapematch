import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/presentation/my_groups_view_model.dart';
import 'package:scapematch/features/news/domain/news_item.dart';
import 'package:scapematch/features/news/presentation/news_section.dart';

import 'support/pump_app.dart';

/// Puxa a lista para baixo como o dedo faz e espera o indicador terminar.
Future<void> pullDown(WidgetTester tester, Finder scrollable) async {
  await tester.drag(scrollable, const Offset(0, 700));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

class _CountingMyGroups extends MyGroupsViewModel {
  _CountingMyGroups(this.onBuild);

  final void Function() onBuild;

  @override
  Future<List<Group>> build() {
    onBuild();
    return super.build();
  }
}

void main() {
  testWidgets('Home: puxar a página para baixo relê as novidades', (
    tester,
  ) async {
    var reads = 0;
    await pumpScapeMatch(
      tester,
      overrides: [
        homeNewsProvider.overrideWith((ref) async {
          reads += 1;
          return const <NewsItem>[];
        }),
      ],
    );
    final before = reads;
    expect(before, greaterThan(0));

    await pullDown(
      tester,
      find
          .descendant(
            of: find.byType(RefreshIndicator),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
    );

    expect(reads, before + 1);
  });

  testWidgets('Meus grupos vazio: o gesto também recarrega', (tester) async {
    var builds = 0;
    await pumpScapeMatch(
      tester,
      overrides: [
        myGroupsViewModelProvider.overrideWith(
          () => _CountingMyGroups(() {
            builds += 1;
          }),
        ),
      ],
    );
    await tester.tap(find.byKey(AppKeys.myGroups));
    await tester.pumpAndSettle();
    expect(find.text('Nenhum grupo marcado'), findsOneWidget);
    final before = builds;

    // O estado vazio rola (PullableFill), então o gesto começa mesmo sem lista.
    await pullDown(
      tester,
      find.descendant(
        of: find.byType(RefreshIndicator),
        matching: find.byType(SingleChildScrollView),
      ),
    );

    expect(builds, before + 1);
    expect(find.text('Nenhum grupo marcado'), findsOneWidget);
    expect(find.text(pullRefreshErrorMessage), findsNothing);
  });

  group('PullToRefresh com reloadProviders', () {
    var calls = 0;

    Future<void> pumpList(WidgetTester tester, {required bool failSecond}) {
      calls = 0;
      final provider = FutureProvider<String>((ref) async {
        calls += 1;
        if (failSecond && calls > 1) throw StateError('sem rede');
        return 'dados atuais $calls';
      });
      return tester.pumpWidget(
        ProviderScope(
          retry: noAutomaticRetry,
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) {
                  return ref
                      .watch(provider)
                      .when(
                        skipError: true,
                        loading: () => const SizedBox.shrink(),
                        error: (error, stack) => const Text('ERRO NA TELA'),
                        data: (value) => PullToRefresh(
                          onRefresh: () =>
                              reloadProviders(ref, [provider.future]),
                          // Conteúdo bem menor que a tela.
                          child: ListView(
                            physics: pullToRefreshPhysics,
                            children: [Text(value)],
                          ),
                        ),
                      );
                },
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('lista pequena rola, relê e mostra o dado novo', (
      tester,
    ) async {
      await pumpList(tester, failSecond: false);
      await tester.pumpAndSettle();
      expect(find.text('dados atuais 1'), findsOneWidget);

      await pullDown(tester, find.byType(ListView));

      expect(calls, 2);
      expect(find.text('dados atuais 2'), findsOneWidget);
    });

    testWidgets('se a leitura falha, avisa e mantém os dados antigos', (
      tester,
    ) async {
      await pumpList(tester, failSecond: true);
      await tester.pumpAndSettle();
      expect(find.text('dados atuais 1'), findsOneWidget);

      await pullDown(tester, find.byType(ListView));

      expect(calls, 2);
      expect(find.text(pullRefreshErrorMessage), findsOneWidget);
      expect(find.text('dados atuais 1'), findsOneWidget);
      expect(find.text('ERRO NA TELA'), findsNothing);
    });
  });
}
