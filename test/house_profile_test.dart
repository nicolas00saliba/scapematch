import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/catalog/presentation/house_profile_screen.dart';
import 'package:scapematch/features/groups/presentation/group_detail_screen.dart';
import 'package:scapematch/features/home/presentation/home_screen.dart';
import 'package:scapematch/features/news/data/sample_news.dart';

import 'support/pump_app.dart';

void main() {
  testWidgets('o nome da casa abre o perfil e o resto do cartão abre o grupo', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    await tester.enterText(find.byKey(AppKeys.groupSearch), 'Missão');
    await tester.pumpAndSettle();

    final card = find.byKey(AppKeys.groupCard(SampleIds.groupCwbCofreAlmost));
    await tester.ensureVisible(card);
    await tester.tap(
      find.byKey(
        AppKeys.houseLink(
          'grupo-${SampleIds.groupCwbCofreAlmost}',
          SampleIds.houseCwbRuaXv,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(HouseProfileScreen), findsOneWidget);
    expect(find.text('Ninja Escape Room'), findsWidgets);
    expect(find.text('Curitiba · Rebouças'), findsOneWidget);
    expect(find.text('Rua 24 de Maio, 1025'), findsOneWidget);
    expect(find.text('Site oficial'), findsOneWidget);
    expect(find.text('Missão Ninja'), findsWidgets);
    expect(find.textContaining('Yakuza'), findsWidgets);
    expect(find.textContaining('60 min'), findsWidgets);
    expect(find.textContaining('avaliação'), findsNothing);
    expect(find.textContaining('funcionamento'), findsNothing);
    expect(find.byKey(AppKeys.openMaps), findsOneWidget);
    final cover = tester.widget<ScapePhoto>(
      find
          .descendant(
            of: find.byKey(AppKeys.houseProfile),
            matching: find.byType(ScapePhoto),
          )
          .first,
    );
    expect(cover.asset, contains('assets/demo/parceiros/ninja/'));
    expect(cover.asset, isNot(contains('logo')));

    await tester.ensureVisible(
      find.byKey(AppKeys.houseRoom(SampleIds.roomCwbCofre)),
    );
    await tester.tap(find.byKey(AppKeys.houseRoom(SampleIds.roomCwbCofre)));
    await tester.pumpAndSettle();
    expect(find.text('Ninja Escape Room · Curitiba'), findsWidgets);
    await tester.tap(find.byKey(AppKeys.scapeBack));
    await tester.pumpAndSettle();
    expect(find.byType(HouseProfileScreen), findsOneWidget);

    final profileCard = find.descendant(
      of: find.byKey(AppKeys.houseProfile),
      matching: find.byKey(AppKeys.groupCard(SampleIds.groupCwbCofreAlmost)),
    );
    final title = find.descendant(
      of: profileCard,
      matching: find.text('Missão Ninja'),
    );
    await tester.ensureVisible(title);
    await tester.tap(title);
    await tester.pumpAndSettle();
    expect(find.byType(GroupDetailScreen), findsOneWidget);
    final stack = GoRouter.of(tester.element(find.byType(GroupDetailScreen)))
        .routerDelegate
        .currentConfiguration
        .matches
        .map((match) => match.matchedLocation)
        .join(' > ');
    expect(stack, contains('/casa/'), reason: stack);

    await tester.tap(find.byKey(AppKeys.scapeBack));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(AppKeys.scapeBack));
    await tester.pumpAndSettle();
    expect(find.byType(HouseProfileScreen), findsNothing);

    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byType(GroupDetailScreen), findsOneWidget);
    expect(find.byKey(AppKeys.houseProfile), findsNothing);
  });

  testWidgets('o nome na sala, na notícia e um id desconhecido', (
    tester,
  ) async {
    await pumpScapeMatch(tester);
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
    router.go('/sala/${SampleIds.roomCwbCofre}');
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        AppKeys.houseLink(
          'detalhe-${SampleIds.roomCwbCofre}',
          SampleIds.houseCwbRuaXv,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.houseProfile), findsOneWidget);
    expect(find.textContaining('Sayonara'), findsWidgets);

    router.go('/news/${SampleNewsIds.cwbCofreHorario}');
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        AppKeys.houseLink(
          'noticia-detalhe-${SampleNewsIds.cwbCofreHorario}',
          SampleIds.houseCwbRuaXv,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ninja Escape Room'), findsWidgets);
    expect(find.byKey(AppKeys.houseWebsite), findsOneWidget);

    router.go('/casa/nao-existe');
    await tester.pumpAndSettle();
    expect(find.byKey(AppKeys.houseMissing), findsOneWidget);
    expect(find.text('Site oficial'), findsNothing);
  });
}
