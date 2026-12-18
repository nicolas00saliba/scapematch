import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/features/account/presentation/current_user_provider.dart';
import 'package:scapematch/features/groups/data/checkin_gateway.dart';
import 'package:scapematch/features/groups/domain/checkin_pass.dart';
import 'package:scapematch/providers/repositories.dart';

final checkinGatewayProvider = Provider<CheckinGateway>((ref) {
  if (kAllowSampleData && !ref.watch(backendPlanProvider).connectsSupabase) {
    return MemoryCheckinGateway(
      database: ref.watch(fakeDatabaseProvider),
      userId: ref.watch(currentUserProvider).id,
    );
  }
  return SupabaseCheckinGateway(ref.watch(supabaseClientProvider));
});

final checkinPassProvider = FutureProvider.family<CheckinPass, String>((
  ref,
  groupId,
) {
  return ref.watch(checkinGatewayProvider).load(groupId);
});
