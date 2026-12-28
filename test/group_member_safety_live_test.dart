import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/sample_data.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/community/data/user_report_gateway.dart';
import 'package:scapematch/features/community/domain/community_board.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/groups/domain/party_companion.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/social/data/memory_social_repository.dart';
import 'package:scapematch/features/social/data/social_repository.dart';
import 'package:scapematch/features/social/domain/social_models.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  testWidgets('no modo real o menu chama block_user e report_user', (
    tester,
  ) async {
    final previous = scapeUsesLiveBackend;
    scapeUsesLiveBackend = true;
    addTearDown(() => scapeUsesLiveBackend = previous);

    final board = CommunityBoard();
    final social = _RecordingSocialRepository(
      MemorySocialRepository(board: board, clock: FixedClock(sampleNow)),
    );
    final reports = _RecordingReportGateway();
    await _pumpGroup(tester, board: board, social: social, reports: reports);

    await _openMenu(tester, 'grp-cwb-cofre-almost-p1');
    await tester.tap(find.text(GroupMessages.block));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(social.blocked, ['user-caio']);
    expect(board.isBlocked('user-local', 'user-caio'), isTrue);
    expect(find.text(GroupMessages.blockedSnack), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
        .clearSnackBars();
    await tester.pump();

    await _openMenu(tester, 'grp-cwb-cofre-almost-p2');
    await tester.tap(find.text(GroupMessages.report));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Assédio'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(reports.calls, [
      (
        targetId: 'user-helena',
        groupId: SampleIds.groupCwbCofreAlmost,
        reason: 'Assédio',
      ),
    ]);
    expect(board.reports, isEmpty);
    expect(find.text(GroupMessages.reportedLiveSnack), findsOneWidget);
    expect(find.text(GroupMessages.reportedSnack), findsNothing);
  });

  testWidgets(
    'a demonstração continua gravando denúncia e bloqueio na memória',
    (tester) async {
      final board = CommunityBoard();
      final social = _RecordingSocialRepository(
        MemorySocialRepository(board: board, clock: FixedClock(sampleNow)),
      );
      final reports = _RecordingReportGateway();
      await _pumpGroup(
        tester,
        board: board,
        social: social,
        reports: reports,
        real: false,
      );

      await _openMenu(tester, 'grp-cwb-cofre-almost-p1');
      await tester.tap(find.text(GroupMessages.block));
      await tester.pumpAndSettle();

      expect(social.blocked, isEmpty);
      expect(board.isBlocked('user-local', 'user-caio'), isTrue);
      ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
          .clearSnackBars();
      await tester.pump();

      await _openMenu(tester, 'grp-cwb-cofre-almost-p2');
      await tester.tap(find.text(GroupMessages.report));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Spam'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(reports.calls, isEmpty);
      expect(board.reports, hasLength(1));
      expect(find.text(GroupMessages.reportedSnack), findsOneWidget);
    },
  );

  testWidgets('bloqueio recusado no servidor não esconde a pessoa', (
    tester,
  ) async {
    final previous = scapeUsesLiveBackend;
    scapeUsesLiveBackend = true;
    addTearDown(() => scapeUsesLiveBackend = previous);

    final board = CommunityBoard();
    final social = _RecordingSocialRepository(
      MemorySocialRepository(board: board, clock: FixedClock(sampleNow)),
      failBlock: true,
    );
    await _pumpGroup(
      tester,
      board: board,
      social: social,
      reports: _RecordingReportGateway(),
    );

    await _openMenu(tester, 'grp-cwb-cofre-almost-p1');
    await tester.tap(find.text(GroupMessages.block));
    await tester.pumpAndSettle();

    expect(board.isBlocked('user-local', 'user-caio'), isFalse);
    expect(find.text('Caio'), findsWidgets);
    expect(find.text(GroupMessages.actionFailed), findsOneWidget);
  });
}

Future<void> _openMenu(WidgetTester tester, String seatId) async {
  final menu = find.byKey(AppKeys.memberMenu(seatId));
  await tester.ensureVisible(menu);
  await tester.pumpAndSettle();
  await tester.tap(menu);
  await tester.pumpAndSettle();
}

Future<void> _pumpGroup(
  WidgetTester tester, {
  required CommunityBoard board,
  required SocialRepository social,
  required UserReportGateway reports,
  bool real = true,
}) async {
  final database = buildSampleDatabase(now: sampleNow);
  final groups = FakeGroupRepository(
    database,
    clock: FixedClock(sampleNow),
    latency: Duration.zero,
    board: board,
  );

  await pumpScapeMatch(
    tester,
    overrides: [
      clockProvider.overrideWithValue(FixedClock(sampleNow)),
      fakeDatabaseProvider.overrideWithValue(database),
      communityBoardProvider.overrideWithValue(board),
      groupRepositoryProvider.overrideWithValue(groups),
      socialRepositoryProvider.overrideWithValue(social),
      userReportGatewayProvider.overrideWithValue(reports),
      authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      if (real) backendPlanProvider.overrideWithValue(planFor(AppMode.real)),
    ],
  );
  GoRouter.of(tester.element(find.byKey(AppKeys.homeTab)))
      .go('/groups/${SampleIds.groupCwbCofreAlmost}');
  await tester.pumpAndSettle();
}

class _RecordingReportGateway implements UserReportGateway {
  final calls = <({String targetId, String groupId, String reason})>[];

  @override
  Future<void> reportUser({
    required String targetId,
    required String groupId,
    required String reason,
  }) async {
    calls.add((targetId: targetId, groupId: groupId, reason: reason));
  }
}

class _RecordingSocialRepository implements SocialRepository {
  _RecordingSocialRepository(this._inner, {this.failBlock = false});

  final MemorySocialRepository _inner;
  final bool failBlock;
  final blocked = <String>[];

  @override
  bool areFriends(String a, String b) => _inner.areFriends(a, b);

  @override
  PublicProfile? profileOf(String userId) => _inner.profileOf(userId);

  @override
  Future<SocialView> viewFor(
    String userId, {
    String? displayName,
    String? username,
  }) {
    return _inner.viewFor(userId, displayName: displayName, username: username);
  }

  @override
  Future<SocialResult> requestByUsername({
    required String actorId,
    required String username,
  }) {
    return _inner.requestByUsername(actorId: actorId, username: username);
  }

  @override
  Future<SocialResult> requestByInvite({
    required String actorId,
    required String code,
  }) {
    return _inner.requestByInvite(actorId: actorId, code: code);
  }

  @override
  Future<SocialResult> acceptFriend({
    required String actorId,
    required String friendshipId,
  }) {
    return _inner.acceptFriend(actorId: actorId, friendshipId: friendshipId);
  }

  @override
  Future<SocialResult> declineFriend({
    required String actorId,
    required String friendshipId,
  }) {
    return _inner.declineFriend(actorId: actorId, friendshipId: friendshipId);
  }

  @override
  Future<SocialResult> removeFriend({
    required String actorId,
    required String otherUserId,
  }) {
    return _inner.removeFriend(actorId: actorId, otherUserId: otherUserId);
  }

  @override
  Future<SocialResult> blockUser({
    required String actorId,
    required String otherUserId,
  }) async {
    blocked.add(otherUserId);
    if (failBlock) {
      return const SocialFailure('falhou');
    }
    return _inner.blockUser(actorId: actorId, otherUserId: otherUserId);
  }

  @override
  Future<SocialResult> unblockUser({
    required String actorId,
    required String otherUserId,
  }) {
    return _inner.unblockUser(actorId: actorId, otherUserId: otherUserId);
  }

  @override
  Future<SocialResult> createCrew({
    required String actorId,
    required String name,
    required List<String> friendIds,
    String? photoAsset,
  }) {
    return _inner.createCrew(
      actorId: actorId,
      name: name,
      friendIds: friendIds,
      photoAsset: photoAsset,
    );
  }

  @override
  Future<SocialResult> respondCrew({
    required String actorId,
    required String crewId,
    required bool accept,
  }) {
    return _inner.respondCrew(actorId: actorId, crewId: crewId, accept: accept);
  }

  @override
  Future<SocialResult> leaveCrew({
    required String actorId,
    required String crewId,
  }) {
    return _inner.leaveCrew(actorId: actorId, crewId: crewId);
  }

  @override
  Future<SocialResult> deleteCrew({
    required String actorId,
    required String crewId,
  }) {
    return _inner.deleteCrew(actorId: actorId, crewId: crewId);
  }

  @override
  List<PartyCompanion> companionsForCrew({
    required String actorId,
    required String crewId,
  }) {
    return _inner.companionsForCrew(actorId: actorId, crewId: crewId);
  }
}
