import 'package:scapematch/core/supabase/scape_backend.dart';

/// Denúncia no servidor. A demonstração continua no [CommunityBoard].
abstract class UserReportGateway {
  Future<void> reportUser({
    required String targetId,
    required String groupId,
    required String reason,
  });
}

class SupabaseUserReportGateway implements UserReportGateway {
  const SupabaseUserReportGateway();

  @override
  Future<void> reportUser({
    required String targetId,
    required String groupId,
    required String reason,
  }) {
    return scapeSupabase.rpc(
      'report_user',
      params: {'p_target': targetId, 'p_group_id': groupId, 'p_reason': reason},
    );
  }
}

/// Recusa o modo real quando o cliente ainda não subiu.
class UnavailableUserReportGateway implements UserReportGateway {
  const UnavailableUserReportGateway();

  @override
  Future<void> reportUser({
    required String targetId,
    required String groupId,
    required String reason,
  }) {
    throw StateError('A denúncia real precisa do servidor.');
  }
}
