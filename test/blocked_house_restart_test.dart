import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/data/sample_data.dart';
import 'package:scapematch/core/data/sample_ids.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:scapematch/features/community/domain/community_board.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/social/data/memory_social_repository.dart';
import 'package:scapematch/providers/repositories.dart';

import 'support/pump_app.dart';
import 'support/sample_clock.dart';

void main() {
  testWidgets(
    'depois de reiniciar, a casa também esconde o grupo de quem está bloqueado',
    (tester) async {
      final previous = scapeUsesLiveBackend;
      scapeUsesLiveBackend = true;
      addTearDown(() => scapeUsesLiveBackend = previous);

      final board = CommunityBoard();
      final social = MemorySocialRepository(
        board: CommunityBoard(),
        clock: FixedClock(sampleNow),
      );
      await social.blockUser(actorId: 'user-local', otherUserId: 'user-caio');

      final database = buildSampleDatabase(now: sampleNow);
      await pumpScapeMatch(
        tester,
        overrides: [
          clockProvider.overrideWithValue(FixedClock(sampleNow)),
          fakeDatabaseProvider.overrideWithValue(database),
          communityBoardProvider.overrideWithValue(board),
          groupRepositoryProvider.overrideWithValue(
            FakeGroupRepository(
              database,
              clock: FixedClock(sampleNow),
              latency: Duration.zero,
              board: board,
            ),
          ),
          socialRepositoryProvider.overrideWithValue(social),
          authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
          backendPlanProvider.overrideWithValue(planFor(AppMode.real)),
        ],
      );

      GoRouter.of(tester.element(find.byKey(AppKeys.homeTab)))
          .go('/casa/${SampleIds.houseCwbRuaXv}');
      await tester.pumpAndSettle();
      expect(
        find.byKey(AppKeys.groupCard(SampleIds.groupCwbCofreAlmost)),
        findsNothing,
      );
    },
  );
}
