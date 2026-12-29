import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/account/domain/current_user.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/auth/presentation/complete_signup_screen.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/groups/presentation/my_group_card.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/fixed_groups.dart';
import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  testWidgets('prints 390x844', (tester) async {
    final phase = Platform.environment['SCAPEMATCH_A11Y_SHOTS'];
    if (phase != 'antes' && phase != 'depois') return;

    await tester.runAsync(_loadFonts);
    final dir = Directory('/opt/cursor/artifacts')..createSync(recursive: true);

    await pumpScapeMatch(
      tester,
      viewport: const Size(390, 844),
      overrides: [clockProvider.overrideWithValue(loadSampleClock())],
    );
    await _save(tester, '${dir.path}/$phase-home-390.png');

    await tester.ensureVisible(find.byKey(AppKeys.newsSeeAll));
    await tester.pumpAndSettle();
    await _save(tester, '${dir.path}/$phase-home-novidades-390.png');

    final join = find.byWidgetPredicate(
      (widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('one-seat-join-'),
    );
    if (join.evaluate().isNotEmpty) {
      final badge = find.byWidgetPredicate(
        (widget) =>
            widget.key is ValueKey<String> &&
            (widget.key! as ValueKey<String>).value.startsWith(
              'one-seat-badge-',
            ),
      );
      await tester.ensureVisible(badge.first);
      await tester.pumpAndSettle();
      await _save(tester, '${dir.path}/$phase-home-ultima-vaga-390.png');
    }

    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/cadastro');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(AppKeys.signupTerms));
    await tester.pumpAndSettle();
    await _save(tester, '${dir.path}/$phase-cadastro-termos-390.png');

    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpComplete(tester);
    await tester.ensureVisible(find.byKey(AppKeys.signupTerms));
    await tester.pumpAndSettle();
    await _save(tester, '${dir.path}/$phase-completar-cadastro-390.png');

    final group = curitibaSampleGroups().firstWhere(
      (item) => item.id == SampleIds.groupCwbCofreAlmost,
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              MyGroupCard(
                group: group,
                member: group.participants.isEmpty
                    ? null
                    : group.participants.first,
                onTap: () {},
                onInvite: () {},
                onHouse: () {},
                onReview: () {},
              ),
              const SizedBox(height: 16),
              GroupCard(
                group: _oneSeat(),
                now: DateTime(2026, 12, 18, 18, 30),
                onTap: () {},
                onInvite: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _save(tester, '${dir.path}/$phase-cartoes-390.png');
  });
}

Future<void> _pumpComplete(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  final auth = FakeAuthRepository(
    signedIn: const CurrentUser(
      id: 'google-1',
      displayName: 'Ana',
      googleProfilePending: true,
    ),
  );
  final router = GoRouter(
    initialLocation: '/cadastro/completar',
    routes: [
      GoRoute(
        path: '/cadastro/completar',
        builder: (context, state) => const CompleteSignupScreen(),
      ),
      GoRoute(
        path: '/legal/:document',
        builder: (context, state) => const SizedBox.shrink(),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 11, 4, 15))),
        authRepositoryProvider.overrideWithValue(auth),
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        locale: const Locale('pt', 'BR'),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester, String path) async {
  final view = tester.binding.renderViews.first;
  // ignore: invalid_use_of_protected_member
  final layer = view.layer;
  final image = await tester.runAsync(
    () =>
        (layer! as OffsetLayer).toImage(Offset.zero & view.size, pixelRatio: 1),
  );
  final bytes = await tester.runAsync(
    () => image!.toByteData(format: ui.ImageByteFormat.png),
  );
  File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
  image!.dispose();
}

Future<void> _loadFonts() async {
  final root =
      '${Platform.environment['HOME']}/sdks/flutter/bin/cache/artifacts/material_fonts';
  if (!File('$root/Roboto-Regular.ttf').existsSync()) return;
  Future<ByteData> bytes(String name) async {
    final data = File('$root/$name').readAsBytesSync();
    return ByteData.view(Uint8List.fromList(data).buffer);
  }

  final roboto = FontLoader('Roboto')
    ..addFont(bytes('Roboto-Regular.ttf'))
    ..addFont(bytes('Roboto-Medium.ttf'))
    ..addFont(bytes('Roboto-Bold.ttf'));
  final icons = FontLoader('MaterialIcons')
    ..addFont(bytes('MaterialIcons-Regular.otf'));
  await roboto.load();
  await icons.load();
}

Group _oneSeat() {
  return Group(
    id: 'g-one-seat',
    cityId: 'c',
    cityName: 'Curitiba',
    houseId: 'h',
    houseName: 'Ninja',
    neighborhood: 'Centro',
    roomId: 'r',
    roomName: 'O Cofre',
    roomTheme: 'Mistério',
    roomCapacity: 8,
    durationMinutes: 60,
    difficulty: Difficulty.medium,
    slotId: 's',
    startsAt: DateTime(2026, 12, 20, 19),
    filledSpots: 3,
    totalSpots: 6,
    participants: [
      for (var i = 0; i < 3; i++)
        Participant(
          id: 'p$i',
          displayName: 'Pessoa $i',
          isCreator: i == 0,
          isLocalUser: false,
        ),
    ],
    priceCents: 9000,
    minimumSpots: 4,
    closesAt: DateTime(2026, 12, 19, 12),
    coverAsset: 'assets/images/rooms/aventura.jpg',
  );
}
