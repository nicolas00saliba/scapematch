import 'package:dominio/dominio.dart';
import 'package:scapematch/core/imaging/avatar_url.dart';
import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/core/supabase/row_values.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/features/catalog/data/room_photo_urls.dart';
import 'package:scapematch/features/catalog/data/supabase_catalog_repository.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/cities/domain/city.dart';
import 'package:scapematch/features/groups/data/group_repository.dart';
import 'package:scapematch/features/groups/data/group_rpc_errors.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/create_group_request.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/domain/party_companion.dart';
import 'package:scapematch/features/payments/data/card_payment_flow.dart';
import 'package:scapematch/features/payments/domain/card_installments.dart';
import 'package:scapematch/features/payments/domain/live_charge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const groupColumns =
    'id, city_id, venue_id, room_id, session_id, starts_at, total_spots, '
    'minimum_spots, price_cents, note, cancel_window_minutes, created_by, '
    'cancelled_at, cancel_reason, confirmed_at, closed_at, closes_at, filled_spots, '
    'confirmed_count, entry_min_age, entry_max_age, entry_genders, '
    'entry_experiences, entry_languages, entry_play_styles';

const groupColumnsBeforeEntry =
    'id, city_id, venue_id, room_id, session_id, starts_at, total_spots, '
    'minimum_spots, price_cents, note, cancel_window_minutes, created_by, '
    'cancelled_at, cancel_reason, confirmed_at, closed_at, closes_at, filled_spots, '
    'confirmed_count';

const memberColumns =
    'id, group_id, user_id, display_name, is_creator, attendance, '
    'payment_status, refund_status, refund_reason, invited_by';

const memberColumnsWithAvatar = '$memberColumns, profile_avatar_url';

/// Vitrine, convite e quem ainda não sentou. Sem user_id nem pagamento.
const publicMemberRpc = 'group_members_public';

/// Grupos lidos de `groups_with_counts`. Escrita só pelas funções.
class SupabaseGroupRepository implements GroupRepository {
  SupabaseGroupRepository({
    required this.client,
    required this.clock,
    RoomPhotoUrls? photos,
  }) : photos = photos ?? RoomPhotoUrls.fromClient(client);

  final SupabaseClient client;
  final Clock clock;

  /// Fotos que as casas subiram. Falha aqui não derruba a lista de grupos.
  final RoomPhotoUrls photos;

  String? get _userId => client.auth.currentUser?.id;

  @override
  Future<List<Group>> listByCity(
    String cityId, {
    bool almostFullOnly = false,
  }) async {
    final rows = await _groupRows(
      (columns) => client
          .from('groups_with_counts')
          .select(columns)
          .eq('city_id', cityId)
          .isFilter('cancelled_at', null)
          .order('starts_at'),
    );
    final groups = await _hydrate(rows, hideWithoutPayout: true);
    final now = clock.now();
    return [
      for (final group in groups)
        if (!GroupRules.hasEnded(endsAt: group.endsAt, now: now) &&
            (!almostFullOnly || group.isAlmostFull))
          group,
    ];
  }

  @override
  Future<Group?> getById(String id) async {
    final row = await _groupRow(id);
    if (row == null) return null;
    final groups = await _hydrate([row]);
    return groups.isEmpty ? null : groups.first;
  }

  @override
  Future<List<Group>> listForUser(String userId) async {
    final memberships = await client
        .from('group_members')
        .select('group_id')
        .eq('user_id', userId);
    final ids = <String>{
      for (final row in memberships) row['group_id'] as String,
    };
    if (ids.isEmpty) return const [];
    final rows = await _groupRows(
      (columns) => client
          .from('groups_with_counts')
          .select(columns)
          .inFilter('id', ids.toList())
          .order('starts_at'),
    );
    return _hydrate(rows);
  }

  @override
  Future<JoinResult> join(
    String groupId, {
    required String participantUserId,
    required String participantName,
    bool markAsLocalUser = true,
  }) {
    return _joinCall(groupId);
  }

  @override
  Future<JoinResult> joinParty(
    String groupId, {
    required String leaderUserId,
    required String leaderName,
    required List<PartyCompanion> companions,
  }) async {
    if (companions.isEmpty) {
      return join(
        groupId,
        participantUserId: leaderUserId,
        participantName: leaderName,
      );
    }
    try {
      await client.rpc(
        'join_group_with_party',
        params: {
          'p_group_id': groupId,
          'p_companion_ids': [for (final person in companions) person.userId],
        },
      );
    } on PostgrestException catch (error) {
      return JoinFailure(
        partyFailure(rpcText(code: error.code, message: error.message)),
      );
    }
    final group = await getById(groupId);
    if (group == null) return const JoinFailure(JoinFailureReason.notFound);
    if (_shouldSettle(group)) {
      await _settleClosed(groupId);
    }
    return JoinSuccess(group);
  }

  @override
  Future<JoinResult> acceptWaitlist({
    required String groupId,
    required String userId,
    required String displayName,
  }) {
    return _joinCall(groupId, function: 'accept_waitlist');
  }

  Future<JoinResult> _joinCall(
    String groupId, {
    String function = 'join_group',
  }) async {
    try {
      await client.rpc(function, params: {'p_group_id': groupId});
    } on PostgrestException catch (error) {
      return JoinFailure(
        joinFailure(rpcText(code: error.code, message: error.message)),
      );
    }
    final group = await getById(groupId);
    if (group == null) return const JoinFailure(JoinFailureReason.notFound);
    if (_shouldSettle(group)) {
      await _settleClosed(groupId);
    }
    return JoinSuccess(group);
  }

  @override
  Future<String?> joinWaitlist({
    required String groupId,
    required String userId,
    required String displayName,
  }) async {
    try {
      await client.rpc('join_waitlist', params: {'p_group_id': groupId});
      return null;
    } on PostgrestException catch (error) {
      return waitlistError(rpcText(code: error.code, message: error.message));
    }
  }

  @override
  Future<void> declineWaitlist({
    required String groupId,
    required String userId,
  }) async {
    await client.rpc('decline_waitlist', params: {'p_group_id': groupId});
  }

  @override
  Future<List<CardInstallmentOption>> quoteCardInstallments(
    int principalCents,
  ) {
    return CardPaymentFlow(_invoke).quoteInstallments(principalCents);
  }

  @override
  Future<PayShareResult> payShare(
    String groupId, {
    required String userId,
    required PaymentMethodKind kind,
    String? savedCardId,
    int points = 0,
    int installments = 1,
    int? expectedAmountCents,
    String? memberId,
  }) {
    if (kind == PaymentMethodKind.card &&
        (savedCardId == null || savedCardId.isEmpty)) {
      return Future.value(
        const PayShareFailure(
          PayShareFailureReason.unavailable,
          message: liveChooseCard,
        ),
      );
    }
    final seatKey = memberId ?? userId;
    return _charge(groupId, userId, () {
      return CardPaymentFlow(_invoke).charge(
        groupId: groupId,
        idempotencyKey: _chargeKey(groupId, seatKey),
        kind: kind,
        savedCardId: savedCardId,
        points: memberId == null ? points : 0,
        installments: installments,
        expectedAmountCents: expectedAmountCents,
        memberId: memberId,
      );
    });
  }

  @override
  Future<PayShareResult> payWithNewCard(
    String groupId, {
    required String userId,
    required CardDraft card,
    int installments = 1,
    int? expectedAmountCents,
    int points = 0,
    String? memberId,
  }) {
    final seatKey = memberId ?? userId;
    return _charge(groupId, userId, () {
      return CardPaymentFlow(_invoke).payWithNewCard(
        card: card,
        groupId: groupId,
        idempotencyKey: _chargeKey(groupId, seatKey),
        installments: installments,
        expectedAmountCents: expectedAmountCents,
        points: memberId == null ? points : 0,
        memberId: memberId,
      );
    });
  }

  @override
  Future<AddGuestResult> addGuest(
    String groupId, {
    required String actorUserId,
    required String name,
    int? guestAge,
    String? guestGender,
    String? guestExperience,
    String? guestLanguage,
    String? guestPlayStyle,
  }) async {
    if (_userId == null || _userId != actorUserId) {
      return const AddGuestFailure(AddGuestFailureReason.notMember);
    }
    final clean = GroupRules.guestName(name);
    if (clean == null) {
      return const AddGuestFailure(AddGuestFailureReason.invalidName);
    }
    try {
      await client.rpc(
        'add_group_guest',
        params: {
          'p_group_id': groupId,
          'p_name': clean,
          'p_avatar_path': null,
          'p_guest_age': ?guestAge,
          'p_guest_gender': ?guestGender,
          'p_guest_experience': ?guestExperience,
          'p_guest_language': ?guestLanguage,
          'p_guest_play_style': ?guestPlayStyle,
        },
      );
    } on PostgrestException catch (error) {
      return AddGuestFailure(_guestFailure(error));
    } on Object {
      return const AddGuestFailure(AddGuestFailureReason.unavailable);
    }
    final group = await getById(groupId);
    if (group == null) {
      return const AddGuestFailure(AddGuestFailureReason.notFound);
    }
    return AddGuestSuccess(group);
  }

  @override
  Future<RemoveMemberResult> removeGuest(
    String groupId, {
    required String actorUserId,
    required String memberId,
  }) async {
    if (_userId == null || _userId != actorUserId) {
      return const RemoveMemberFailure(RemoveMemberFailureReason.notCreator);
    }
    try {
      await client.rpc(
        'remove_own_guest',
        params: {'p_group_id': groupId, 'p_member_id': memberId},
      );
      await _kickMemberRefund(groupId);
    } on PostgrestException catch (error) {
      return RemoveMemberFailure(_guestRemoveFailure(error));
    }
    final group = await getById(groupId);
    if (group == null) {
      return const RemoveMemberFailure(RemoveMemberFailureReason.notFound);
    }
    return RemoveMemberSuccess(group);
  }

  @override
  Future<int?> previewGuestRefund(
    String groupId, {
    required String userId,
    required String memberId,
  }) async {
    if (_userId == null || _userId != userId || memberId.isEmpty) {
      return null;
    }
    try {
      final data = await client.rpc(
        'preview_guest_refund',
        params: {'p_group_id': groupId, 'p_member_id': memberId},
      );
      if (data == null) return null;
      if (data is int) return data;
      if (data is num) return data.round();
      return int.tryParse('$data');
    } on PostgrestException {
      return null;
    }
  }

  RemoveMemberFailureReason _guestRemoveFailure(PostgrestException error) {
    final text = rpcText(code: error.code, message: error.message);
    if (text.contains('session started')) {
      return RemoveMemberFailureReason.sessionStarted;
    }
    if (text.contains('session ended')) {
      return RemoveMemberFailureReason.sessionEnded;
    }
    if (text.contains('group cancelled')) {
      return RemoveMemberFailureReason.groupCancelled;
    }
    return RemoveMemberFailureReason.memberNotFound;
  }

  AddGuestFailureReason _guestFailure(PostgrestException error) {
    final text = rpcText(code: error.code, message: error.message);
    if (text.contains('group full') || text.contains('seat reserved')) {
      return AddGuestFailureReason.full;
    }
    if (text.contains('invalid name')) return AddGuestFailureReason.invalidName;
    if (text.contains('not member') || text.contains('42501')) {
      return AddGuestFailureReason.notMember;
    }
    if (text.contains('group cancelled')) {
      return AddGuestFailureReason.groupCancelled;
    }
    if (text.contains('session ended')) {
      return AddGuestFailureReason.sessionEnded;
    }
    if (text.contains('session started')) {
      return AddGuestFailureReason.sessionStarted;
    }
    if (text.contains('prazo') || text.contains('deadline')) {
      return AddGuestFailureReason.deadlinePassed;
    }
    if (text.contains('not found') || text.contains('P0002')) {
      return AddGuestFailureReason.notFound;
    }
    if (text.contains('entry_') ||
        text.contains('menor de 13') ||
        text.contains('menor de 18') ||
        text.contains('responsavel_required')) {
      return AddGuestFailureReason.entryMismatch;
    }
    return AddGuestFailureReason.unavailable;
  }

  /// Lê o corpo de `create-charge`. Pix sem copia-e-cola não vira sucesso.
  Future<PayShareResult> _charge(
    String groupId,
    String userId,
    Future<Map<String, dynamic>> Function() call,
  ) async {
    if (_userId == null || _userId != userId) {
      return const PayShareFailure(
        PayShareFailureReason.unavailable,
        message: liveChargeFailed,
      );
    }
    try {
      final body = await call();
      if (body['error'] != null) {
        return PayShareFailure(
          PayShareFailureReason.unavailable,
          message: liveChargeErrorMessage(body),
        );
      }
      final charge = LiveCharge.fromBody(body);
      final rejection = charge.rejectionMessage;
      if (rejection != null) {
        return PayShareFailure(
          PayShareFailureReason.unavailable,
          message: rejection,
        );
      }
      final group = await getById(groupId);
      if (group == null) {
        return const PayShareFailure(
          PayShareFailureReason.notFound,
          message: 'Não encontramos esse grupo.',
        );
      }
      if (_shouldSettle(group)) {
        await _settleClosed(groupId);
      }
      return PayShareSuccess(group, charge: charge);
    } on FunctionException catch (error) {
      return PayShareFailure(
        PayShareFailureReason.unavailable,
        message: liveChargeErrorMessage(error.details),
      );
    } on Object {
      return const PayShareFailure(
        PayShareFailureReason.unavailable,
        message: liveChargeFailed,
      );
    }
  }

  Future<Map<String, dynamic>> _invoke(
    String name,
    Map<String, dynamic> body,
  ) async {
    final response = await client.functions.invoke(name, body: body);
    final data = response.data;
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    return {};
  }

  String _chargeKey(String groupId, String userId) {
    final stamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    return 'pay-$groupId-$userId-$stamp';
  }

  @override
  Future<CreateGroupResult> create(CreateGroupRequest request) async {
    try {
      final companions = request.companions;
      final rules = request.entryRules.isOpen
          ? null
          : request.entryRules.toJson();
      final id = companions.isEmpty
          ? await client.rpc(
              'create_group',
              params: {
                'p_session_id': request.slotId,
                'p_total_spots': 1 + request.extraSpots,
                'p_note': '',
                'p_minimum_spots': request.minimumPlayers,
                'p_entry_rules': ?rules,
              },
            )
          : await client.rpc(
              'create_group_with_party',
              params: {
                'p_session_id': request.slotId,
                'p_open_spots': request.extraSpots - companions.length,
                'p_note': '',
                'p_companion_ids': [
                  for (final person in companions) person.userId,
                ],
                'p_minimum_spots': request.minimumPlayers,
                'p_entry_rules': ?rules,
              },
            );
      final group = await getById(id.toString());
      if (group == null) {
        return const CreateGroupFailure(
          CreateGroupFailureReason.unknownSelection,
        );
      }
      return CreateGroupSuccess(group);
    } on PostgrestException catch (error) {
      final text = rpcText(code: error.code, message: error.message);
      return CreateGroupFailure(
        request.companions.isEmpty
            ? createGroupFailure(text)
            : partyCreateFailure(text),
      );
    }
  }

  @override
  Future<ConfirmAttendanceResult> confirmAttendance(
    String groupId, {
    required String userId,
  }) async {
    try {
      await client.rpc('confirm_attendance', params: {'p_group_id': groupId});
    } on PostgrestException catch (error) {
      return ConfirmAttendanceFailure(
        confirmFailure(rpcText(code: error.code, message: error.message)),
      );
    }
    final group = await getById(groupId);
    if (group == null) {
      return const ConfirmAttendanceFailure(
        ConfirmAttendanceFailureReason.notFound,
      );
    }
    return ConfirmAttendanceSuccess(group);
  }

  @override
  Future<LeaveGroupResult> leave(
    String groupId, {
    required String userId,
  }) async {
    try {
      await client.rpc('leave_group', params: {'p_group_id': groupId});
      await _kickMemberRefund(groupId);
    } on PostgrestException catch (error) {
      return LeaveGroupFailure(
        leaveFailure(rpcText(code: error.code, message: error.message)),
      );
    }
    final group = await getById(groupId);
    if (group == null) {
      return const LeaveGroupFailure(LeaveGroupFailureReason.notFound);
    }
    return LeaveGroupSuccess(group);
  }

  @override
  Future<int?> previewLeaveRefund(
    String groupId, {
    required String userId,
  }) async {
    if (userId.isEmpty) {
      return null;
    }
    try {
      final data = await client.rpc(
        'preview_member_refund',
        params: {'p_group_id': groupId},
      );
      if (data == null) {
        return null;
      }
      if (data is int) {
        return data;
      }
      if (data is num) {
        return data.round();
      }
      return int.tryParse('$data');
    } on PostgrestException {
      return null;
    }
  }

  @override
  Future<CloseGroupResult> closeWithFewer(
    String groupId, {
    required String userId,
  }) async {
    try {
      await client.rpc(
        'close_group_with_fewer',
        params: {'p_group_id': groupId},
      );
    } on PostgrestException catch (error) {
      return CloseGroupFailure(
        closeFailure(rpcText(code: error.code, message: error.message)),
      );
    }
    await _settleClosed(groupId);
    final group = await getById(groupId);
    if (group == null) {
      return const CloseGroupFailure(CloseGroupFailureReason.notFound);
    }
    return CloseGroupSuccess(group);
  }

  @override
  Future<DeleteGroupResult> deleteGroup(
    String groupId, {
    required String userId,
  }) async {
    try {
      await client.rpc('delete_group', params: {'p_group_id': groupId});
      try {
        await client.functions.invoke(
          'cancel-house-group',
          body: {'group_id': groupId, 'action': 'release'},
        );
      } on Object {
        // O grupo já foi cancelado. A cobrança fica pending até o estorno.
      }
    } on PostgrestException catch (error) {
      return DeleteGroupFailure(
        deleteFailure(rpcText(code: error.code, message: error.message)),
      );
    }
    final group = await getById(groupId);
    if (group == null) {
      return const DeleteGroupFailure(DeleteGroupFailureReason.notFound);
    }
    return DeleteGroupSuccess(group);
  }

  @override
  Future<RemoveMemberResult> removeMember(
    String groupId, {
    required String actorUserId,
    required String memberId,
  }) async {
    try {
      await client.rpc(
        'remove_member',
        params: {'p_group_id': groupId, 'p_member_id': memberId},
      );
      await _kickMemberRefund(groupId);
    } on PostgrestException catch (error) {
      return RemoveMemberFailure(
        removeFailure(rpcText(code: error.code, message: error.message)),
      );
    }
    final group = await getById(groupId);
    if (group == null) {
      return const RemoveMemberFailure(RemoveMemberFailureReason.notFound);
    }
    return RemoveMemberSuccess(group);
  }

  @override
  Future<EditGroupResult> edit(
    String groupId, {
    required String actorUserId,
    required int totalSpots,
    required String note,
    int? minimumSpots,
    GroupEntryRules? entryRules,
  }) async {
    try {
      await client.rpc(
        'edit_group',
        params: {
          'p_group_id': groupId,
          'p_total_spots': totalSpots,
          'p_note': note,
          'p_minimum_spots': minimumSpots,
        },
      );
      if (entryRules != null) {
        await client.rpc(
          'set_group_entry_rules',
          params: {
            'p_group_id': groupId,
            'p_rules': entryRules.isOpen ? <String, Object?>{} : entryRules.toJson(),
          },
        );
      }
    } on PostgrestException catch (error) {
      return EditGroupFailure(
        editFailure(rpcText(code: error.code, message: error.message)),
      );
    }
    final group = await getById(groupId);
    if (group == null) {
      return const EditGroupFailure(EditGroupFailureReason.notFound);
    }
    if (_shouldSettle(group)) {
      await _settleClosed(groupId);
    }
    return EditGroupSuccess(group);
  }

  bool _shouldSettle(Group group) {
    return !group.isCancelled && (group.isConfirmed || group.isFull);
  }

  /// Captura o cartão quando o grupo confirma ou lota.
  /// Se a chamada falhar, a rotina de reconcile tenta de novo.
  /// Pede o estorno na PagBank. Se falhar, a reconciliação tenta de novo.
  Future<void> _kickMemberRefund(String groupId) async {
    try {
      await client.functions.invoke(
        'settle-charges',
        body: {'group_id': groupId, 'member_refund': true},
      );
    } on Object {
      // A saída já ficou na fila. O cron estorna.
    }
  }

  Future<void> _settleClosed(String groupId) async {
    try {
      await client.functions.invoke(
        'settle-charges',
        body: {'group_id': groupId},
      );
    } on Object {
      // O grupo já fechou. A captura segue na próxima reconciliação.
    }
  }

  Future<List<dynamic>> _groupRows(
    Future<dynamic> Function(String columns) query,
  ) async {
    try {
      return await query(groupColumns) as List<dynamic>;
    } on PostgrestException {
      return await query(groupColumnsBeforeEntry) as List<dynamic>;
    }
  }

  Future<Map<String, dynamic>?> _groupRow(String id) async {
    try {
      final row = await client
          .from('groups_with_counts')
          .select(groupColumns)
          .eq('id', id)
          .maybeSingle();
      return row;
    } on PostgrestException {
      return client
          .from('groups_with_counts')
          .select(groupColumnsBeforeEntry)
          .eq('id', id)
          .maybeSingle();
    }
  }

  /// A coluna nova pode ainda não existir no banco. Sem ela, o grupo abre
  /// com o boneco branco em vez de derrubar a lista.
  ///
  /// Sem login, ou num grupo em que a pessoa não sentou, a tabela
  /// `group_members` não devolve linha. A vitrine e o convite chamam
  /// `group_members_public` (nome, avatar, criador e presença). Membro,
  /// criador, dono da casa e admin continuam na tabela, com pagamento
  /// e user_id. As duas listas saem por `joined_at`, depois `id`.
  Future<List<dynamic>> _memberRows(List<String> groupIds) async {
    if (groupIds.isEmpty) return const [];
    if (_userId == null) {
      return _publicMemberRows(groupIds);
    }
    final privileged = await _privilegedMemberRows(groupIds);
    final seen = <String>{
      for (final raw in privileged)
        textOf(Map<String, dynamic>.from(raw as Map)['group_id']),
    };
    final missing = [
      for (final id in groupIds)
        if (!seen.contains(id)) id,
    ];
    if (missing.isEmpty) return privileged;
    final open = await _publicMemberRows(missing);
    return [...privileged, ...open];
  }

  Future<List<dynamic>> _privilegedMemberRows(List<String> groupIds) async {
    try {
      return await client
          .from('group_members')
          .select(memberColumnsWithAvatar)
          .inFilter('group_id', groupIds)
          .order('joined_at')
          .order('id');
    } on PostgrestException {
      return client
          .from('group_members')
          .select(memberColumns)
          .inFilter('group_id', groupIds)
          .order('joined_at')
          .order('id');
    }
  }

  Future<List<dynamic>> _publicMemberRows(List<String> groupIds) async {
    final raw = await client.rpc(
      publicMemberRpc,
      params: {'p_group_ids': groupIds},
    );
    final rows = raw is List ? raw : const <dynamic>[];
    return [
      for (var i = 0; i < rows.length; i++)
        publicMemberRow(Map<String, dynamic>.from(rows[i] as Map), i),
    ];
  }

  Future<List<Group>> _hydrate(
    List<dynamic> rawRows, {
    bool hideWithoutPayout = false,
  }) async {
    final rows = [
      for (final row in rawRows) Map<String, dynamic>.from(row as Map),
    ];
    if (rows.isEmpty) return const [];
    final venueIds = <String>{for (final row in rows) textOf(row['venue_id'])};
    final roomIds = <String>{for (final row in rows) textOf(row['room_id'])};
    final cityIds = <String>{for (final row in rows) textOf(row['city_id'])};
    final groupIds = <String>[for (final row in rows) row['id'] as String];
    final venues = await client
        .from('venues_vitrine')
        .select(venueVitrineColumns)
        .inFilter('id', venueIds.toList());
    final rooms = await client
        .from('rooms')
        .select(roomColumns)
        .inFilter('id', roomIds.toList());
    final cities = await client
        .from('cities')
        .select('id, name, state_code, state_name')
        .inFilter('id', cityIds.toList());
    final roomPhotos = await photos.forRooms(roomIds);
    final verticalResolved = await photos.resolvePaths([
      for (final row in rooms) textOf(row['vertical_image_path']),
    ]);
    final members = await _memberRows(groupIds);
    final blockedVenues = <String>{
      for (final row in venues)
        if (!venueReceivesGroups(row)) row['id'] as String,
    };
    final houses = <String, EscapeHouse>{
      for (final row in venues)
        if (!hideWithoutPayout || venueReceivesGroups(row))
          row['id'] as String: houseFromRow(row),
    };
    final roomById = <String, EscapeRoom>{
      for (final row in rooms)
        row['id'] as String: roomFromRow(
          row,
          verticalImageUrl: resolvedVerticalArt(
            textOf(row['vertical_image_path']),
            verticalResolved,
          ).url,
        ),
    };
    final cityById = <String, City>{
      for (final row in cities) row['id'] as String: cityFromRow(row),
    };
    final byGroup = <String, List<Map<String, dynamic>>>{};
    for (final raw in members) {
      final row = Map<String, dynamic>.from(raw as Map);
      byGroup.putIfAbsent(row['group_id'] as String, () => []).add(row);
    }
    return [
      for (final row in rows)
        if (!hideWithoutPayout ||
            !blockedVenues.contains(textOf(row['venue_id'])))
          _group(
            row,
            house: houses[textOf(row['venue_id'])],
            room: roomById[textOf(row['room_id'])],
            roomPhotos: roomPhotos[textOf(row['room_id'])] ?? const [],
            city: cityById[textOf(row['city_id'])],
            members: byGroup[row['id'] as String] ?? const [],
          ),
    ];
  }

  Group _group(
    Map<String, dynamic> row, {
    required EscapeHouse? house,
    required EscapeRoom? room,
    List<String> roomPhotos = const [],
    required City? city,
    required List<Map<String, dynamic>> members,
  }) {
    final local = _userId;
    final participants = [
      for (final member in members)
        participantFromRow(member, localUserId: local),
    ];
    final startsAt = dateTimeOf(row['starts_at']) ?? DateTime.now();
    final photos = groupRoomPhotoFields(roomPhotos, room: room);
    return Group(
      id: row['id'] as String,
      cityId: textOf(row['city_id']),
      cityName: city?.name ?? textOf(row['city_id']),
      houseId: textOf(row['venue_id']),
      houseName: house?.name ?? 'Casa',
      neighborhood: house?.neighborhood ?? '',
      roomId: textOf(row['room_id']),
      roomName: room?.name ?? 'Sala',
      roomTheme: room?.theme ?? '',
      roomCapacity: room?.capacity ?? intOf(row['total_spots'], fallback: 2),
      roomMinimum:
          room?.minimumPlayers ?? intOf(row['minimum_spots'], fallback: 2),
      durationMinutes: room?.durationMinutes ?? 60,
      difficulty: room?.difficulty ?? difficultyOf('medium'),
      slotId: textOf(row['session_id']),
      startsAt: startsAt,
      filledSpots: intOf(row['filled_spots']),
      totalSpots: intOf(row['total_spots'], fallback: 2),
      participants: participants,
      priceCents: intOf(row['price_cents']),
      gameType: room?.gameType ?? 'escape-room',
      note: textOf(row['note']),
      cancelledAt: dateTimeOf(row['cancelled_at']),
      cancelReason: textOf(row['cancel_reason']),
      minimumSpots: intOf(row['minimum_spots'], fallback: 2),
      confirmedAt: dateTimeOf(row['confirmed_at']),
      closesAt: dateTimeOf(row['closes_at']),
      cancelWindow: Duration(
        minutes: intOf(row['cancel_window_minutes'], fallback: 120),
      ),
      streetAddress: house?.streetAddress ?? '',
      houseAcceptsPayment: house?.financeReady ?? true,
      coverAsset: photos.coverAsset,
      photoAssets: photos.photoAssets,
      photoUrls: photos.photoUrls,
      photoPaths: photos.photoPaths,
      verticalImagePath: room?.verticalImagePath ?? '',
      verticalImageUrl: room?.verticalImageUrl ?? '',
      entryRules: GroupEntryRules.fromRow(row),
    );
  }
}

/// Fotos da sala no grupo, no formato de produção.
///
/// `room_photos.storage_path` pode ser `assets/demo/parceiros/...` (arquivo
/// do app) ou um objeto do bucket, que [RoomPhotoUrls] devolve como `https://`.
({
  String coverAsset,
  List<String> photoAssets,
  List<String> photoUrls,
  List<String> photoPaths,
})
groupRoomPhotoFields(List<String> sources, {EscapeRoom? room}) {
  final split = splitRoomPhotoSources(sources);
  final photoPaths = [
    for (final path in sources)
      if (path.isNotEmpty) path,
  ];
  var cover = '';
  if (photoPaths.isNotEmpty && !photoPaths.first.startsWith('https://')) {
    cover = roomLandscapeAsset(photoPaths.first);
  } else if (photoPaths.isEmpty) {
    for (final asset in split.photoAssets) {
      final real = realPhotoAsset(asset);
      if (real.isNotEmpty) {
        cover = roomLandscapeAsset(real);
        break;
      }
    }
  }
  if (cover.isEmpty && photoPaths.isEmpty && room != null) {
    cover = roomLandscapeAsset(roomCoverAsset(room));
  }
  return (
    coverAsset: cover,
    photoAssets: split.photoAssets,
    photoUrls: split.photoUrls,
    photoPaths: photoPaths,
  );
}

/// Linha da função pública no formato que [participantFromRow] já lê.
/// O id é só da lista: a função não devolve a cadeira nem a conta.
Map<String, dynamic> publicMemberRow(Map<String, dynamic> row, int index) {
  final groupId = textOf(row['group_id']);
  return {
    'id': 'publico-$groupId-$index',
    'group_id': groupId,
    'display_name': row['display_name'],
    'profile_avatar_url': row['avatar'],
    'is_creator': row['is_creator'] == true,
    'attendance': row['confirmed'] == true ? 'confirmed' : 'joined',
  };
}

Participant participantFromRow(
  Map<String, dynamic> row, {
  required String? localUserId,
}) {
  final rawUser = textOf(row['user_id']);
  final userId = rawUser.isEmpty ? null : rawUser;
  final invited = textOf(row['invited_by']);
  return Participant(
    id: row['id'] as String,
    userId: userId,
    displayName: textOf(row['display_name']),
    isCreator: row['is_creator'] == true,
    isLocalUser: localUserId != null && userId == localUserId,
    invitedBy: invited.isEmpty ? null : invited,
    attendance: attendanceOf(textOf(row['attendance'])),
    payment: paymentOf(textOf(row['payment_status'])),
    refund: refundOf(textOf(row['refund_status'])),
    refundReason: refundReasonOf(textOf(row['refund_reason'])),
    avatarUrl: trustedAvatarUrl(textOf(row['profile_avatar_url'])),
  );
}

AttendanceStatus attendanceOf(String raw) {
  return switch (raw) {
    'confirmed' => AttendanceStatus.confirmed,
    'cancelled' => AttendanceStatus.cancelled,
    _ => AttendanceStatus.joined,
  };
}

PaymentStatus paymentOf(String raw) {
  return switch (raw) {
    'reserved' => PaymentStatus.reserved,
    'paid' => PaymentStatus.paid,
    'released' => PaymentStatus.released,
    _ => PaymentStatus.pending,
  };
}

RefundStatus refundOf(String raw) {
  return switch (raw) {
    'refund_pending' => RefundStatus.refundPending,
    'refunded' => RefundStatus.refunded,
    'denied' => RefundStatus.denied,
    _ => RefundStatus.none,
  };
}

RefundReason refundReasonOf(String raw) {
  return switch (raw) {
    'cancelled_in_time' => RefundReason.cancelledInTime,
    'cancelled_too_late' => RefundReason.cancelledTooLate,
    'organizer_cancelled_event' => RefundReason.organizerCancelledEvent,
    'organizer_removed_member' => RefundReason.organizerRemovedMember,
    'group_did_not_close' => RefundReason.groupDidNotClose,
    'hold_released' => RefundReason.holdReleased,
    _ => RefundReason.none,
  };
}
