import 'package:dominio/dominio.dart';
import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/checkin_pass.dart';
import 'package:scapematch/features/groups/domain/demo_checkin.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const sessionPhotosBucket = 'session-photos';

abstract class CheckinGateway {
  Future<CheckinPass> load(String groupId);
}

class MemoryCheckinGateway implements CheckinGateway {
  MemoryCheckinGateway({
    required this.database,
    required this.userId,
  });

  final FakeDatabase database;
  final String userId;

  @override
  Future<CheckinPass> load(String groupId) async {
    Group? group;
    for (final candidate in database.groups) {
      if (candidate.id == groupId) {
        group = candidate;
        break;
      }
    }
    if (group == null) {
      return const CheckinPass(status: CheckinPassStatus.notMember);
    }
    final seat = _seat(group);
    if (seat == null) {
      return const CheckinPass(status: CheckinPassStatus.notMember);
    }
    if (group.isCancelled) {
      return const CheckinPass(status: CheckinPassStatus.cancelled);
    }
    if (!seat.occupiesSeat) {
      return const CheckinPass(status: CheckinPassStatus.seatCancelled);
    }
    if (seat.refund != RefundStatus.none) {
      return const CheckinPass(status: CheckinPassStatus.refunded);
    }
    if (seat.payment != PaymentStatus.paid) {
      return const CheckinPass(status: CheckinPassStatus.unpaid);
    }
    final seatId = checkinSeatId(seat);
    final token = demoCheckinToken(group.id, seatId);
    final checked = database.sessionCheckins.contains('$groupId|$seatId');
    final recap = database.sessionRecaps[group.id];
    return CheckinPass(
      status: checked ? CheckinPassStatus.checkedIn : CheckinPassStatus.ready,
      payload: checkinPayload(token),
      shortCode: demoCheckinShortCode(token),
      checkedIn: checked,
      elapsedSeconds: recap?.elapsedSeconds,
      escaped: recap?.escaped,
      photoBytes: recap?.photo,
    );
  }

  Participant? _seat(Group group) {
    Participant? local;
    for (final person in group.participants) {
      if (person.userId == userId) {
        return person;
      }
      if (person.isLocalUser) {
        local ??= person;
      }
    }
    return local;
  }
}

class SupabaseCheckinGateway implements CheckinGateway {
  SupabaseCheckinGateway(this.client);

  final SupabaseClient client;

  @override
  Future<CheckinPass> load(String groupId) async {
    try {
      final raw = await client.rpc(
        'my_checkin_pass',
        params: {'p_group_id': groupId},
      );
      if (raw is! Map) {
        return const CheckinPass(status: CheckinPassStatus.unavailable);
      }
      final json = Map<String, dynamic>.from(raw);
      final path = json['photo_path'] as String?;
      String? photoUrl;
      if (path != null && path.isNotEmpty) {
        try {
          photoUrl = await client.storage
              .from(sessionPhotosBucket)
              .createSignedUrl(path, 3600);
        } on Object {
          photoUrl = null;
        }
      }
      return CheckinPass.fromRpc(json, photoUrl: photoUrl);
    } on Object {
      return const CheckinPass(
        status: CheckinPassStatus.unavailable,
        message: 'Não foi possível abrir o check-in.',
      );
    }
  }
}
