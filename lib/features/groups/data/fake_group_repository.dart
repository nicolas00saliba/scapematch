import 'package:dominio/dominio.dart';
import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/community/domain/community_board.dart';
import 'package:scapematch/features/groups/data/group_repository.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/account/data/play_profile_store.dart';
import 'package:scapematch/features/groups/domain/create_group_request.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/domain/group_phase.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/domain/party_companion.dart';
import 'package:scapematch/features/payments/data/card_payment_flow.dart';
import 'package:scapematch/features/payments/domain/card_installments.dart';
import 'package:scapematch/features/social/data/social_repository.dart';

/// Sample implementation of [GroupRepository].
///
/// [failList] exists so the error screen can be tested. The real app leaves
/// it false. Changes live only inside [FakeDatabase]. Time comes from [clock].
class FakeGroupRepository implements GroupRepository {
  FakeGroupRepository(
    this._database, {
    this.clock = const SystemClock(),
    this.latency = const Duration(milliseconds: 280),
    this.failList = false,
    this.friends,
    CommunityBoard? board,
    PlayProfileStore? playProfiles,
  }) : board = board ?? CommunityBoard(),
       playProfiles = playProfiles ?? MemoryPlayProfileStore(),
       payments = PaymentBook(provider: SimulatedPaymentProvider()),
       absences = AbsenceBook();

  /// Livro da sessão. A tela não soma comissão; ela só lê a cadeira.
  final PaymentBook payments;

  /// Faltas marcadas pela casa. O mesmo livro vale para o app do jogador.
  final AbsenceBook absences;

  final FakeDatabase _database;
  final Clock clock;
  final Duration latency;
  final bool failList;
  final CommunityBoard board;

  /// Amizades da sessão. Sem isto, entrar com turma é recusado.
  final FriendDirectory? friends;

  /// Perfis de brincadeira da demonstração. Sem isto, filtro de grupo
  /// trata a pessoa como quem ainda não informou gênero nem preferência.
  final PlayProfileStore playProfiles;

  @override
  Future<List<Group>> listByCity(
    String cityId, {
    bool almostFullOnly = false,
  }) async {
    await _sweep(clock.now());
    await _pause();
    if (failList) {
      throw Exception('sample list failed');
    }
    final now = clock.now();
    final groups = _database.groups.where((group) {
      if (group.cityId != cityId || !_listed(group, now)) {
        return false;
      }
      if (almostFullOnly && !group.isAlmostFull) {
        return false;
      }
      return true;
    }).toList()..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return List.unmodifiable(groups);
  }

  @override
  Future<List<Group>> listForUser(String userId) async {
    await _sweep(clock.now());
    await _pause();
    final groups =
        _database.groups
            .where((group) => group.participantForUser(userId) != null)
            .toList()
          ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
    return List.unmodifiable(groups);
  }

  @override
  Future<Group?> getById(String id) async {
    await _sweep(clock.now());
    await _pause();
    return _find(id);
  }

  @override
  Future<String?> joinWaitlist({
    required String groupId,
    required String userId,
    required String displayName,
  }) async {
    final group = _find(groupId);
    if (group != null) {
      final blocked = await _entryFailure(group, userId);
      if (blocked != null) {
        return 'Este grupo tem um filtro de entrada e o seu perfil não combina.';
      }
    }
    return board.joinWaitlist(
      groupId: groupId,
      userId: userId,
      displayName: displayName,
      now: clock.now(),
    );
  }

  @override
  Future<JoinResult> acceptWaitlist({
    required String groupId,
    required String userId,
    required String displayName,
  }) async {
    final now = clock.now();
    final entry = board.entryFor(groupId, userId);
    if (entry == null || !board.offerStillOpen(entry, now)) {
      final group = _find(groupId);
      if (group != null) {
        _syncWaitlist(group, now);
      }
      return const JoinFailure(JoinFailureReason.offerExpired);
    }
    final result = await join(
      groupId,
      participantUserId: userId,
      participantName: displayName,
    );
    if (result is JoinSuccess) {
      board.removeWaitlist(groupId, userId);
    }
    return result;
  }

  @override
  Future<void> declineWaitlist({
    required String groupId,
    required String userId,
  }) async {
    final now = clock.now();
    board.removeWaitlist(groupId, userId);
    final group = _find(groupId);
    if (group != null) {
      _syncWaitlist(group, now);
    }
  }

  @override
  Future<JoinResult> join(
    String groupId, {
    required String participantUserId,
    required String participantName,
    bool markAsLocalUser = true,
  }) async {
    await _pause();
    final index = _indexOf(groupId);
    if (index < 0) {
      return const JoinFailure(JoinFailureReason.notFound);
    }
    if (board.restricted(participantUserId, clock.now())) {
      return const JoinFailure(JoinFailureReason.restricted);
    }
    final current = _database.groups[index];
    for (final person in current.participants) {
      final memberId = person.userId;
      if (!person.occupiesSeat || memberId == null || memberId.isEmpty) {
        continue;
      }
      if (board.isBlocked(memberId, participantUserId)) {
        return const JoinFailure(JoinFailureReason.blocked);
      }
    }
    final now = clock.now();
    if (current.isCancelled) {
      return const JoinFailure(JoinFailureReason.groupCancelled);
    }
    if (current.confirmedAt == null &&
        !now.isBefore(current.closesAtResolved)) {
      return const JoinFailure(JoinFailureReason.deadlinePassed);
    }
    if (GroupRules.hasEnded(endsAt: current.endsAt, now: now)) {
      return const JoinFailure(JoinFailureReason.sessionEnded);
    }
    final mine = current.participantForUser(participantUserId);
    if (mine != null && mine.occupiesSeat) {
      return const JoinFailure(JoinFailureReason.alreadyJoined);
    }
    if (mine != null) {
      return const JoinFailure(JoinFailureReason.membershipClosed);
    }
    if (GroupRules.hasStarted(startsAt: current.startsAt, now: now)) {
      return const JoinFailure(JoinFailureReason.alreadyStarted);
    }
    if (_overlaps(
      userId: participantUserId,
      startsAt: current.startsAt,
      durationMinutes: current.durationMinutes,
      ignoringGroupId: current.id,
    )) {
      return const JoinFailure(JoinFailureReason.overlapsAnotherGroup);
    }
    final blocked = await _entryFailure(current, participantUserId);
    if (blocked != null) {
      return blocked;
    }
    if (!GroupRules.canJoin(
      filledSpots: current.filledSpots,
      totalSpots: current.totalSpots,
    )) {
      return const JoinFailure(JoinFailureReason.full);
    }
    final held = board.openOfferCount(
      current.id,
      now,
      exceptUserId: participantUserId,
    );
    if (current.openSeats <= held) {
      return const JoinFailure(JoinFailureReason.seatReserved);
    }
    final people = [
      ...current.participants,
      Participant(
        id: _database.nextParticipantId(),
        userId: participantUserId,
        displayName: participantName,
        isCreator: false,
        isLocalUser: markAsLocalUser,
      ),
    ];
    final updated = await _confirmIfReady(
      current.copyWith(filledSpots: _occupied(people), participants: people),
    );
    _database.groups[index] = updated;
    board.removeWaitlist(groupId, participantUserId);
    return JoinSuccess(updated);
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
    await _pause();
    final index = _indexOf(groupId);
    if (index < 0) {
      return const JoinFailure(JoinFailureReason.notFound);
    }
    final current = _database.groups[index];
    final party = <({String id, String name})>[
      (id: leaderUserId, name: leaderName),
    ];
    final seen = <String>{leaderUserId};
    for (final companion in companions) {
      if (companion.userId == leaderUserId) {
        continue;
      }
      if (!seen.add(companion.userId)) {
        return const JoinFailure(
          JoinFailureReason.companionUnavailable,
          detail: 'A turma tem uma pessoa repetida. Ninguém entrou.',
        );
      }
      party.add((id: companion.userId, name: companion.displayName));
    }
    if (party.length < 2) {
      return join(
        groupId,
        participantUserId: leaderUserId,
        participantName: leaderName,
      );
    }

    final blocked = await _partyBlocked(
      current,
      party: party,
      leaderUserId: leaderUserId,
    );
    if (blocked != null) {
      return blocked;
    }

    final people = [...current.participants];
    for (var indexInParty = 0; indexInParty < party.length; indexInParty++) {
      final person = party[indexInParty];
      people.add(
        Participant(
          id: _database.nextParticipantId(),
          userId: person.id,
          displayName: person.name,
          isCreator: false,
          isLocalUser: indexInParty == 0,
        ),
      );
      board.removeWaitlist(groupId, person.id);
      if (indexInParty > 0) {
        board.postNotice(
          userId: person.id,
          kind: NoticeKind.partySeat,
          title: 'Vaga reservada',
          body:
              '$leaderName reservou sua vaga em ${current.roomName}. Pague a sua parte para confirmar. Se o grupo não confirmar, o Pix é estornado e o cartão não é capturado.',
          at: clock.now(),
          groupId: current.id,
          scope: 'party-${current.id}-${person.id}',
        );
      }
    }
    final updated = await _confirmIfReady(
      current.copyWith(participants: people, filledSpots: _occupied(people)),
    );
    _database.groups[index] = updated;
    return JoinSuccess(updated);
  }

  /// Confere a turma inteira antes de escrever. Qualquer falha devolve
  /// o grupo como estava.
  Future<JoinFailure?> _partyBlocked(
    Group current, {
    required List<({String id, String name})> party,
    required String leaderUserId,
  }) async {
    final now = clock.now();
    if (current.isCancelled) {
      return const JoinFailure(JoinFailureReason.groupCancelled);
    }
    if (current.confirmedAt == null &&
        !now.isBefore(current.closesAtResolved)) {
      return const JoinFailure(JoinFailureReason.deadlinePassed);
    }
    if (GroupRules.hasEnded(endsAt: current.endsAt, now: now)) {
      return const JoinFailure(JoinFailureReason.sessionEnded);
    }
    if (GroupRules.hasStarted(startsAt: current.startsAt, now: now)) {
      return const JoinFailure(JoinFailureReason.alreadyStarted);
    }
    final ids = {for (final person in party) person.id};
    if (current.openSeats < party.length) {
      return JoinFailure(
        JoinFailureReason.partyDoesNotFit,
        detail:
            'Há ${current.openSeats} vaga(s) e a turma precisa de ${party.length}. Ninguém entrou.',
      );
    }
    final held = board.openOfferCount(current.id, now);
    var heldByOthers = held;
    for (final id in ids) {
      final entry = board.entryFor(current.id, id);
      if (entry != null && board.offerStillOpen(entry, now)) {
        heldByOthers -= 1;
      }
    }
    if (heldByOthers < 0) {
      heldByOthers = 0;
    }
    if (current.openSeats - heldByOthers < party.length) {
      return const JoinFailure(JoinFailureReason.seatReserved);
    }

    for (final person in party) {
      if (board.restricted(person.id, now)) {
        return JoinFailure(
          JoinFailureReason.companionUnavailable,
          detail: '${person.name} está em pausa. Ninguém entrou.',
        );
      }
      for (final seated in current.participants) {
        final memberId = seated.userId;
        if (!seated.occupiesSeat || memberId == null || memberId.isEmpty) {
          continue;
        }
        if (board.isBlocked(memberId, person.id)) {
          return JoinFailure(
            JoinFailureReason.companionUnavailable,
            detail: '${person.name} foi bloqueado neste grupo. Ninguém entrou.',
          );
        }
      }
      final mine = current.participantForUser(person.id);
      if (mine != null && mine.occupiesSeat) {
        return JoinFailure(
          JoinFailureReason.companionUnavailable,
          detail: '${person.name} já está neste grupo. Ninguém entrou.',
        );
      }
      if (mine != null) {
        return JoinFailure(
          JoinFailureReason.companionUnavailable,
          detail: '${person.name} já saiu deste grupo. Ninguém entrou.',
        );
      }
      if (_overlaps(
        userId: person.id,
        startsAt: current.startsAt,
        durationMinutes: current.durationMinutes,
        ignoringGroupId: current.id,
      )) {
        return JoinFailure(
          JoinFailureReason.companionUnavailable,
          detail:
              '${person.name} já está em outro grupo nesse horário. Ninguém entrou.',
        );
      }
      if (person.id != leaderUserId) {
        final directory = friends;
        if (directory == null ||
            !directory.areFriends(leaderUserId, person.id)) {
          return JoinFailure(
            JoinFailureReason.companionNotFriend,
            detail: '${person.name} não é um amigo aceito. Ninguém entrou.',
          );
        }
      }
      final blocked = await _entryFailure(current, person.id);
      if (blocked != null) {
        return JoinFailure(
          JoinFailureReason.entryMismatch,
          detail: '${person.name} não entra neste grupo. Ninguém entrou.',
        );
      }
    }
    return null;
  }

  @override
  Future<List<CardInstallmentOption>> quoteCardInstallments(
    int principalCents,
  ) {
    return Future.value(cardInstallmentOptions(principalCents: principalCents));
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
    if (card.number.isEmpty) {
      return Future.value(
        const PayShareFailure(PayShareFailureReason.unavailable),
      );
    }
    return payShare(
      groupId,
      userId: userId,
      kind: PaymentMethodKind.card,
      installments: installments,
      expectedAmountCents: expectedAmountCents,
      points: points,
      memberId: memberId,
    );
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
  }) async {
    assert(installments >= 1);
    assert(expectedAmountCents == null || expectedAmountCents >= 0);
    await _pause();
    final index = _indexOf(groupId);
    if (index < 0) {
      return const PayShareFailure(PayShareFailureReason.notFound);
    }
    final current = _database.groups[index];
    if (current.isCancelled) {
      return const PayShareFailure(PayShareFailureReason.groupCancelled);
    }
    final member = _seatToPay(current, userId, memberId);
    if (member == null) {
      return const PayShareFailure(PayShareFailureReason.notSeated);
    }
    if (member.payment == PaymentStatus.paid ||
        member.payment == PaymentStatus.reserved) {
      return const PayShareFailure(PayShareFailureReason.alreadyPaid);
    }
    final seated = [
      for (final person in current.participants)
        if (person.occupiesSeat) person,
    ];
    var reservation = await _ensureReservation(current, seated);
    var share = _shareFor(reservation, member);
    if (share.status == ShareStatus.refunded ||
        share.status == ShareStatus.released) {
      reservation = payments.addShare(
        reservationId: current.id,
        playerId: _payerId(member),
        amountCents: current.priceCents,
      );
      share = _shareFor(reservation, member);
    }
    final paid = await payments.payShare(
      reservationId: current.id,
      shareId: share.id,
      kind: kind,
      idempotencyKey: 'pay-${share.id}',
    );
    final settled = _shareFor(paid, member);
    if (settled.status != ShareStatus.reserved &&
        settled.status != ShareStatus.paid) {
      return const PayShareFailure(PayShareFailureReason.notSeated);
    }
    final payment = settled.status == ShareStatus.paid
        ? PaymentStatus.paid
        : PaymentStatus.reserved;
    final others = [
      for (final person in current.participants)
        if (person.id != member.id &&
            person.occupiesSeat &&
            (person.payment == PaymentStatus.paid ||
                person.payment == PaymentStatus.reserved))
          person,
    ].length;
    if (others >= current.totalSpots) {
      if (settled.status == ShareStatus.paid) {
        await payments.refundShare(
          reservationId: current.id,
          shareId: settled.id,
          idempotencyKey: 'refund-full-${settled.id}',
        );
      } else {
        await payments.releaseShare(
          reservationId: current.id,
          shareId: settled.id,
          idempotencyKey: 'release-full-${settled.id}',
        );
      }
      final lost = member.copyWith(
        attendance: AttendanceStatus.cancelled,
        payment: payment,
        refund: RefundStatus.refundPending,
        refundReason: RefundReason.groupDidNotClose,
      );
      final people = [
        for (final person in current.participants)
          if (person.id == member.id) lost else person,
      ];
      _database.groups[index] = current.copyWith(
        participants: people,
        filledSpots: _occupied(people),
      );
      return const PayShareFailure(PayShareFailureReason.unavailable);
    }
    var updated = _replaceMember(
      current,
      member.copyWith(
        payment: payment,
        attendance: member.attendance == AttendanceStatus.joined
            ? AttendanceStatus.confirmed
            : member.attendance,
      ),
    );
    updated = updated.copyWith(filledSpots: _occupied(updated.participants));
    updated = await _confirmIfReady(updated);
    _database.groups[index] = updated;
    return PayShareSuccess(updated);
  }

  @override
  Future<CloseGroupResult> closeWithFewer(
    String groupId, {
    required String userId,
  }) async {
    await _pause();
    final index = _indexOf(groupId);
    if (index < 0) {
      return const CloseGroupFailure(CloseGroupFailureReason.notFound);
    }
    final current = _database.groups[index];
    final now = clock.now();
    if (!current.createdBy(userId)) {
      return const CloseGroupFailure(CloseGroupFailureReason.notCreator);
    }
    if (current.isCancelled) {
      return const CloseGroupFailure(CloseGroupFailureReason.alreadyCancelled);
    }
    if (GroupRules.hasStarted(startsAt: current.startsAt, now: now)) {
      return const CloseGroupFailure(CloseGroupFailureReason.sessionStarted);
    }
    final seated = current.occupiedSpots;
    if (seated >= current.totalSpots) {
      return const CloseGroupFailure(
        CloseGroupFailureReason.alreadyPlannedSize,
      );
    }
    return const CloseGroupFailure(CloseGroupFailureReason.staysOpen);
  }

  @override
  Future<CreateGroupResult> create(CreateGroupRequest request) async {
    await _pause();
    final city = _database.cityById(request.cityId);
    final house = _database.houseById(request.houseId);
    final room = _database.roomById(request.roomId);
    final slot = _database.slotById(request.slotId);
    if (city == null ||
        house == null ||
        room == null ||
        slot == null ||
        house.cityId != city.id ||
        room.houseId != house.id ||
        slot.roomId != room.id ||
        !slot.active) {
      return const CreateGroupFailure(
        CreateGroupFailureReason.unknownSelection,
      );
    }

    final maximumPlayers = 1 + request.extraSpots;
    final minimumPlayers = request.minimumPlayers ?? maximumPlayers;
    final validation = GroupRules.validatePlayerBand(
      minimumPlayers: minimumPlayers,
      maximumPlayers: maximumPlayers,
      roomMinimum: room.minimumPlayers,
      roomCapacity: room.capacity,
    );
    switch (validation) {
      case GroupSizeValidation.belowMinimum:
        return const CreateGroupFailure(CreateGroupFailureReason.belowMinimum);
      case GroupSizeValidation.belowRoomMinimum:
        return const CreateGroupFailure(
          CreateGroupFailureReason.belowRoomMinimum,
        );
      case GroupSizeValidation.exceedsRoomCapacity:
        return const CreateGroupFailure(
          CreateGroupFailureReason.exceedsRoomCapacity,
        );
      case GroupSizeValidation.valid:
        break;
    }

    final now = clock.now();
    if (GroupRules.hasStarted(startsAt: slot.startsAt, now: now)) {
      return const CreateGroupFailure(CreateGroupFailureReason.alreadyStarted);
    }

    final taken = GroupRules.roomAndTimeTaken(
      roomId: room.id,
      startsAt: slot.startsAt,
      existing: [
        for (final group in _database.groups)
          if (!group.isCancelled)
            (roomId: group.roomId, startsAt: group.startsAt),
      ],
    );
    if (taken) {
      return const CreateGroupFailure(
        CreateGroupFailureReason.duplicateSession,
      );
    }

    if (_overlaps(
      userId: request.creatorUserId,
      startsAt: slot.startsAt,
      durationMinutes: room.durationMinutes,
    )) {
      return const CreateGroupFailure(
        CreateGroupFailureReason.overlapsAnotherGroup,
      );
    }

    final companions = <PartyCompanion>[];
    final seen = <String>{request.creatorUserId};
    for (final companion in request.companions) {
      if (!seen.add(companion.userId)) {
        return const CreateGroupFailure(
          CreateGroupFailureReason.companionUnavailable,
        );
      }
      final directory = friends;
      if (directory == null ||
          !directory.areFriends(request.creatorUserId, companion.userId)) {
        return const CreateGroupFailure(
          CreateGroupFailureReason.companionNotFriend,
        );
      }
      if (_overlaps(
        userId: companion.userId,
        startsAt: slot.startsAt,
        durationMinutes: room.durationMinutes,
      )) {
        return const CreateGroupFailure(
          CreateGroupFailureReason.companionUnavailable,
        );
      }
      companions.add(companion);
    }
    if (companions.isNotEmpty && companions.length >= request.extraSpots) {
      return const CreateGroupFailure(
        CreateGroupFailureReason.crewLeavesNoOpenSeat,
      );
    }

    final rulesError = validateEntryRules(request.entryRules);
    if (rulesError != null) {
      return const CreateGroupFailure(
        CreateGroupFailureReason.entryRulesInvalid,
      );
    }
    final creatorBlock = entryBlockReason(
      rules: request.entryRules,
      profile: await playProfiles.load(request.creatorUserId),
      now: clock.now(),
    );
    if (creatorBlock != null) {
      return const CreateGroupFailure(CreateGroupFailureReason.entryMismatch);
    }
    for (final companion in companions) {
      final companionBlock = entryBlockReason(
        rules: request.entryRules,
        profile: await playProfiles.load(companion.userId),
        now: clock.now(),
      );
      if (companionBlock != null) {
        return const CreateGroupFailure(
          CreateGroupFailureReason.companionUnavailable,
        );
      }
    }

    final id = _database.nextGroupId();
    final seated = [
      Participant(
        id: _database.nextParticipantId(),
        userId: request.creatorUserId,
        displayName: request.creatorDisplayName,
        isCreator: true,
        isLocalUser: true,
      ),
      for (final companion in companions)
        Participant(
          id: _database.nextParticipantId(),
          userId: companion.userId,
          displayName: companion.displayName,
          isCreator: false,
          isLocalUser: false,
        ),
    ];
    final group = Group(
      id: id,
      cityId: city.id,
      cityName: city.name,
      houseId: house.id,
      houseName: house.name,
      neighborhood: house.neighborhood,
      roomId: room.id,
      roomName: room.name,
      roomTheme: room.theme,
      roomCapacity: room.capacity,
      roomMinimum: room.minimumPlayers,
      durationMinutes: room.durationMinutes,
      difficulty: room.difficulty,
      slotId: slot.id,
      startsAt: slot.startsAt,
      filledSpots: _occupied(seated),
      totalSpots: maximumPlayers,
      priceCents: room.priceCents,
      minimumSpots: minimumPlayers,
      confirmedAt: _occupied(seated) >= minimumPlayers ? now : null,
      cancelWindow: room.cancelWindow,
      streetAddress: house.streetAddress,
      coverAsset: roomLandscapeAsset(roomCoverAsset(room)),
      photoAssets: room.photoAssets,
      photoUrls: room.photoUrls,
      photoPaths: room.photoPaths,
      verticalImagePath: room.verticalImagePath,
      verticalImageUrl: room.verticalImageUrl,
      closesAt: GroupRules.closeDeadline(startsAt: slot.startsAt, now: now),
      participants: seated,
      entryRules: request.entryRules,
    );
    for (final companion in companions) {
      board.postNotice(
        userId: companion.userId,
        kind: NoticeKind.partySeat,
        title: 'Vaga reservada',
        body:
            '${request.creatorDisplayName} criou ${room.name} com você dentro. Pague a sua parte. As outras vagas ficam abertas.',
        at: now,
        groupId: id,
        scope: 'create-$id-${companion.userId}',
      );
    }
    _database.groups.add(group);
    return CreateGroupSuccess(group);
  }

  @override
  Future<ConfirmAttendanceResult> confirmAttendance(
    String groupId, {
    required String userId,
  }) async {
    await _pause();
    switch (_lookupSeat(groupId, userId)) {
      case _SeatProblem(:final kind):
        return ConfirmAttendanceFailure(_confirmProblem(kind));
      case _SeatFound(:final index, :final group, :final member):
        if (member.payment != PaymentStatus.paid &&
            member.payment != PaymentStatus.reserved) {
          return const ConfirmAttendanceFailure(
            ConfirmAttendanceFailureReason.paymentRequired,
          );
        }
        final updated = _replaceMember(
          group,
          member.copyWith(attendance: AttendanceStatus.confirmed),
        );
        _database.groups[index] = updated;
        return ConfirmAttendanceSuccess(updated);
    }
  }

  @override
  Future<LeaveGroupResult> leave(
    String groupId, {
    required String userId,
  }) async {
    await _pause();
    switch (_lookupSeat(groupId, userId)) {
      case _SeatProblem(:final kind):
        return LeaveGroupFailure(_leaveProblem(kind));
      case _SeatFound(
        index: final index,
        group: final current,
        member: final member,
      ):
        if (member.isCreator) {
          return const LeaveGroupFailure(
            LeaveGroupFailureReason.creatorMustDelete,
          );
        }
        final outcome = GroupRules.refundForParticipantCancel(
          startsAt: current.startsAt,
          now: clock.now(),
          window: current.cancelWindow,
        );
        final updatedPeople = <Participant>[];
        for (final person in current.participants) {
          if (person.id == member.id) {
            updatedPeople.add(
              await _closeSeat(
                group: current,
                person: person,
                outcome: outcome,
              ),
            );
          } else {
            updatedPeople.add(person);
          }
        }
        final updated = current.copyWith(
          participants: updatedPeople,
          filledSpots: _occupied(updatedPeople),
        );
        _database.groups[index] = updated;
        _syncWaitlist(updated, clock.now());
        return LeaveGroupSuccess(updated);
    }
  }

  @override
  Future<int?> previewLeaveRefund(
    String groupId, {
    required String userId,
  }) async {
    await _pause();
    switch (_lookupSeat(groupId, userId)) {
      case _SeatProblem():
        return null;
      case _SeatFound(group: final group, member: final member):
        if (member.payment != PaymentStatus.paid) {
          return null;
        }
        if (!GroupRules.refundsOnParticipantCancel(
          startsAt: group.startsAt,
          now: clock.now(),
          window: group.cancelWindow,
        )) {
          return null;
        }
        final cash = _cashPaid(group, userId);
        const pixFeeCents = 199;
        final fee = cash < pixFeeCents ? cash : pixFeeCents;
        return cash - fee;
    }
  }

  int _cashPaid(Group group, String userId) {
    final reservation = payments.lookup(group.id);
    if (reservation != null) {
      for (final share in reservation.shares) {
        if (share.playerId == userId && share.amountCents > 0) {
          return share.amountCents;
        }
      }
    }
    return group.priceCents < 0 ? 0 : group.priceCents;
  }

  @override
  Future<DeleteGroupResult> deleteGroup(
    String groupId, {
    required String userId,
  }) async {
    await _pause();
    final index = _indexOf(groupId);
    if (index < 0) {
      return const DeleteGroupFailure(DeleteGroupFailureReason.notFound);
    }
    final current = _database.groups[index];
    if (!current.createdBy(userId)) {
      return const DeleteGroupFailure(DeleteGroupFailureReason.notCreator);
    }
    if (current.isCancelled) {
      return const DeleteGroupFailure(
        DeleteGroupFailureReason.alreadyCancelled,
      );
    }
    final now = clock.now();
    if (GroupRules.hasEnded(endsAt: current.endsAt, now: now)) {
      return const DeleteGroupFailure(DeleteGroupFailureReason.sessionEnded);
    }
    if (GroupRules.hasStarted(startsAt: current.startsAt, now: now)) {
      return const DeleteGroupFailure(DeleteGroupFailureReason.sessionStarted);
    }
    if (!GroupRules.canDeleteGroup(startsAt: current.startsAt, now: now)) {
      return const DeleteGroupFailure(
        DeleteGroupFailureReason.tooCloseToDelete,
      );
    }
    final outcome = GroupRules.refundForOrganizer(
      RefundReason.organizerCancelledEvent,
    );
    final updated = current.copyWith(
      cancelledAt: now,
      cancelReason: 'organizer',
      filledSpots: 0,
      participants: await _closeOccupants(current, outcome),
    );
    _database.groups[index] = updated;
    return DeleteGroupSuccess(updated);
  }

  /// A casa cancela a sessão. Vale a mesma janela de 2 h do host.
  Future<String?> cancelForHouse({
    required String houseId,
    required String groupId,
    required String reason,
  }) async {
    await _pause();
    final index = _indexOf(groupId);
    if (index < 0) {
      return 'Sessão não encontrada.';
    }
    final current = _database.groups[index];
    if (current.houseId != houseId) {
      return 'Sessão não encontrada.';
    }
    if (current.isCancelled) {
      return 'Essa sessão já está cancelada.';
    }
    final now = clock.now();
    if (!now.isBefore(current.startsAt)) {
      return 'A sessão já começou.';
    }
    if (!GroupRules.canDeleteGroup(startsAt: current.startsAt, now: now)) {
      return 'Exclusão bloqueada (menos de 2 h)';
    }
    final outcome = GroupRules.refundForOrganizer(
      RefundReason.organizerCancelledEvent,
    );
    final text = reason.trim().isEmpty ? 'Cancelada pela casa' : reason.trim();
    _database.groups[index] = current.copyWith(
      cancelledAt: now,
      cancelReason: text,
      filledSpots: 0,
      participants: await _closeOccupants(current, outcome),
    );
    return null;
  }

  @override
  Future<RemoveMemberResult> removeMember(
    String groupId, {
    required String actorUserId,
    required String memberId,
  }) async {
    await _pause();
    final index = _indexOf(groupId);
    if (index < 0) {
      return const RemoveMemberFailure(RemoveMemberFailureReason.notFound);
    }
    final current = _database.groups[index];
    final now = clock.now();
    if (!current.createdBy(actorUserId)) {
      return const RemoveMemberFailure(RemoveMemberFailureReason.notCreator);
    }
    if (current.isCancelled) {
      return const RemoveMemberFailure(
        RemoveMemberFailureReason.groupCancelled,
      );
    }
    if (GroupRules.hasEnded(endsAt: current.endsAt, now: now)) {
      return const RemoveMemberFailure(RemoveMemberFailureReason.sessionEnded);
    }
    if (GroupRules.hasStarted(startsAt: current.startsAt, now: now)) {
      return const RemoveMemberFailure(
        RemoveMemberFailureReason.sessionStarted,
      );
    }
    Participant? target;
    for (final person in current.participants) {
      if (person.id == memberId) {
        target = person;
        break;
      }
    }
    if (target == null || !target.occupiesSeat) {
      return const RemoveMemberFailure(
        RemoveMemberFailureReason.memberNotFound,
      );
    }
    if (target.isCreator) {
      return const RemoveMemberFailure(
        RemoveMemberFailureReason.cannotRemoveCreator,
      );
    }
    final outcome = GroupRules.refundForOrganizer(
      RefundReason.organizerRemovedMember,
    );
    final updatedPeople = <Participant>[];
    for (final person in current.participants) {
      if (person.id == target.id) {
        updatedPeople.add(
          await _closeSeat(group: current, person: person, outcome: outcome),
        );
      } else {
        updatedPeople.add(person);
      }
    }
    final updated = current.copyWith(
      participants: updatedPeople,
      filledSpots: _occupied(updatedPeople),
    );
    _database.groups[index] = updated;
    _syncWaitlist(updated, now);
    return RemoveMemberSuccess(updated);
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
    await _pause();
    final index = _indexOf(groupId);
    if (index < 0) {
      return const AddGuestFailure(AddGuestFailureReason.notFound);
    }
    final current = _database.groups[index];
    final now = clock.now();
    if (current.isCancelled) {
      return const AddGuestFailure(AddGuestFailureReason.groupCancelled);
    }
    if (GroupRules.hasEnded(endsAt: current.endsAt, now: now)) {
      return const AddGuestFailure(AddGuestFailureReason.sessionEnded);
    }
    if (GroupRules.hasStarted(startsAt: current.startsAt, now: now)) {
      return const AddGuestFailure(AddGuestFailureReason.sessionStarted);
    }
    if (current.confirmedAt == null &&
        !now.isBefore(current.closesAtResolved)) {
      return const AddGuestFailure(AddGuestFailureReason.deadlinePassed);
    }
    final host = current.participantForUser(actorUserId);
    if (host == null || !host.occupiesSeat) {
      return const AddGuestFailure(AddGuestFailureReason.notMember);
    }
    final clean = GroupRules.guestName(name);
    if (clean == null) {
      return const AddGuestFailure(AddGuestFailureReason.invalidName);
    }
    final offers = board.openOfferCount(groupId, now);
    if (!GroupRules.guestSeatOpen(
      totalSpots: current.totalSpots,
      people: current.participants,
      waitlistOffers: offers,
    )) {
      return const AddGuestFailure(AddGuestFailureReason.full);
    }
    final guestBlock = entryBlockReason(
      rules: current.entryRules,
      profile: PlayProfile(
        birthDate: guestAge == null
            ? null
            : DateTime(clock.now().year - guestAge, 1, 1),
        gender: guestGender,
        experience: guestExperience,
        language: guestLanguage,
        playStyle: guestPlayStyle,
      ),
      now: clock.now(),
    );
    if (guestBlock != null) {
      return const AddGuestFailure(AddGuestFailureReason.entryMismatch);
    }
    final people = [
      ...current.participants,
      Participant(
        id: _database.nextParticipantId(),
        displayName: clean,
        isCreator: false,
        isLocalUser: false,
        invitedBy: actorUserId,
      ),
    ];
    final updated = current.copyWith(
      participants: people,
      filledSpots: _occupied(people),
    );
    _database.groups[index] = updated;
    return AddGuestSuccess(updated);
  }

  @override
  Future<RemoveMemberResult> removeGuest(
    String groupId, {
    required String actorUserId,
    required String memberId,
  }) async {
    await _pause();
    final index = _indexOf(groupId);
    if (index < 0) {
      return const RemoveMemberFailure(RemoveMemberFailureReason.notFound);
    }
    final current = _database.groups[index];
    final now = clock.now();
    if (current.isCancelled) {
      return const RemoveMemberFailure(
        RemoveMemberFailureReason.groupCancelled,
      );
    }
    if (GroupRules.hasEnded(endsAt: current.endsAt, now: now)) {
      return const RemoveMemberFailure(RemoveMemberFailureReason.sessionEnded);
    }
    if (GroupRules.hasStarted(startsAt: current.startsAt, now: now)) {
      return const RemoveMemberFailure(
        RemoveMemberFailureReason.sessionStarted,
      );
    }
    final host = current.participantForUser(actorUserId);
    if (host == null || !host.occupiesSeat) {
      return const RemoveMemberFailure(RemoveMemberFailureReason.notCreator);
    }
    Participant? target;
    for (final person in current.participants) {
      if (person.id == memberId) {
        target = person;
        break;
      }
    }
    if (target == null ||
        !target.occupiesSeat ||
        !target.isGuest ||
        target.invitedBy != actorUserId) {
      return const RemoveMemberFailure(
        RemoveMemberFailureReason.memberNotFound,
      );
    }
    final outcome = GroupRules.refundForOrganizer(
      RefundReason.organizerRemovedMember,
    );
    final updatedPeople = <Participant>[];
    for (final person in current.participants) {
      if (person.id == target.id) {
        updatedPeople.add(
          await _closeSeat(group: current, person: person, outcome: outcome),
        );
      } else {
        updatedPeople.add(person);
      }
    }
    final updated = current.copyWith(
      participants: updatedPeople,
      filledSpots: _occupied(updatedPeople),
    );
    _database.groups[index] = updated;
    _syncWaitlist(updated, now);
    return RemoveMemberSuccess(updated);
  }

  @override
  Future<int?> previewGuestRefund(
    String groupId, {
    required String userId,
    required String memberId,
  }) async {
    await _pause();
    final seat = _guestSeat(groupId, memberId, actorUserId: userId);
    if (seat == null || seat.payment != PaymentStatus.paid) return null;
    final group = _database.groups[_indexOf(groupId)];
    if (group.isCancelled ||
        GroupRules.hasStarted(startsAt: group.startsAt, now: clock.now())) {
      return null;
    }
    return _guestNet(group.priceCents);
  }

  /// A casa tira o convidado mesmo dentro da janela, até a sessão começar.
  Future<RemoveMemberResult> cancelGuestForHouse(
    String groupId, {
    required String houseId,
    required String memberId,
  }) async {
    await _pause();
    final index = _indexOf(groupId);
    if (index < 0) {
      return const RemoveMemberFailure(RemoveMemberFailureReason.notFound);
    }
    final current = _database.groups[index];
    if (current.houseId != houseId) {
      return const RemoveMemberFailure(
        RemoveMemberFailureReason.memberNotFound,
      );
    }
    final now = clock.now();
    if (current.isCancelled) {
      return const RemoveMemberFailure(
        RemoveMemberFailureReason.groupCancelled,
      );
    }
    if (GroupRules.hasEnded(endsAt: current.endsAt, now: now)) {
      return const RemoveMemberFailure(RemoveMemberFailureReason.sessionEnded);
    }
    if (GroupRules.hasStarted(startsAt: current.startsAt, now: now)) {
      return const RemoveMemberFailure(
        RemoveMemberFailureReason.sessionStarted,
      );
    }
    Participant? target;
    for (final person in current.participants) {
      if (person.id == memberId) target = person;
    }
    if (target == null || !target.occupiesSeat || !target.isGuest) {
      return const RemoveMemberFailure(
        RemoveMemberFailureReason.memberNotFound,
      );
    }
    final outcome = GroupRules.refundForOrganizer(
      RefundReason.organizerRemovedMember,
    );
    final updatedPeople = <Participant>[];
    for (final person in current.participants) {
      if (person.id == target.id) {
        updatedPeople.add(
          await _closeSeat(group: current, person: person, outcome: outcome),
        );
      } else {
        updatedPeople.add(person);
      }
    }
    final updated = current.copyWith(
      participants: updatedPeople,
      filledSpots: _occupied(updatedPeople),
    );
    _database.groups[index] = updated;
    _syncWaitlist(updated, now);
    return RemoveMemberSuccess(updated);
  }

  /// Centavos se a casa ainda pode estornar a vaga paga do convidado.
  int? previewGuestRefundForHouse(String groupId, {required String memberId}) {
    final seat = _guestSeat(groupId, memberId);
    if (seat == null || seat.payment != PaymentStatus.paid) return null;
    final group = _database.groups[_indexOf(groupId)];
    final now = clock.now();
    if (group.isCancelled ||
        GroupRules.hasStarted(startsAt: group.startsAt, now: now)) {
      return null;
    }
    return _guestNet(group.priceCents);
  }

  Participant? _guestSeat(
    String groupId,
    String memberId, {
    String? actorUserId,
  }) {
    final index = _indexOf(groupId);
    if (index < 0) return null;
    for (final person in _database.groups[index].participants) {
      if (person.id != memberId || !person.isGuest || !person.occupiesSeat) {
        continue;
      }
      if (actorUserId != null && person.invitedBy != actorUserId) return null;
      return person;
    }
    return null;
  }

  int _guestNet(int cash) {
    const pixFeeCents = 199;
    final paid = cash < 0 ? 0 : cash;
    final fee = paid < pixFeeCents ? paid : pixFeeCents;
    return paid - fee;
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
    await _pause();
    final index = _indexOf(groupId);
    if (index < 0) {
      return const EditGroupFailure(EditGroupFailureReason.notFound);
    }
    final current = _database.groups[index];
    final now = clock.now();
    if (!current.createdBy(actorUserId)) {
      return const EditGroupFailure(EditGroupFailureReason.notCreator);
    }
    if (current.isCancelled) {
      return const EditGroupFailure(EditGroupFailureReason.groupCancelled);
    }
    if (GroupRules.hasEnded(endsAt: current.endsAt, now: now)) {
      return const EditGroupFailure(EditGroupFailureReason.sessionEnded);
    }
    if (GroupRules.noteTooLong(note)) {
      return const EditGroupFailure(EditGroupFailureReason.noteTooLong);
    }
    final occupied = current.occupiedSpots;
    final minimum = minimumSpots ?? current.minimumSpots;
    if (minimum < current.roomMinimum) {
      return const EditGroupFailure(EditGroupFailureReason.belowRoomMinimum);
    }
    if (minimum > current.roomCapacity) {
      return const EditGroupFailure(EditGroupFailureReason.exceedsRoomCapacity);
    }
    if (entryRules != null && validateEntryRules(entryRules) != null) {
      return const EditGroupFailure(EditGroupFailureReason.entryRulesInvalid);
    }
    final validation = GroupRules.validateTotalSpots(
      totalSpots: totalSpots,
      occupiedSpots: occupied,
      roomCapacity: current.roomCapacity,
      minimumPlayers: minimum,
    );
    switch (validation) {
      case TotalSpotsValidation.belowMinimum:
        return const EditGroupFailure(EditGroupFailureReason.belowMinimum);
      case TotalSpotsValidation.belowRoomMinimum:
        return const EditGroupFailure(EditGroupFailureReason.belowRoomMinimum);
      case TotalSpotsValidation.belowOccupancy:
        return const EditGroupFailure(EditGroupFailureReason.belowOccupancy);
      case TotalSpotsValidation.exceedsRoomCapacity:
        return const EditGroupFailure(
          EditGroupFailureReason.exceedsRoomCapacity,
        );
      case TotalSpotsValidation.valid:
        break;
    }
    final updated = await _confirmIfReady(
      current.copyWith(
        totalSpots: totalSpots,
        minimumSpots: minimum,
        note: GroupRules.normalizeNote(note),
        entryRules: entryRules,
      ),
    );
    _database.groups[index] = updated;
    return EditGroupSuccess(updated);
  }

  void _syncWaitlist(Group group, DateTime now) {
    board.clearExpiredOffers(group.id, now);
    var slack = group.openSeats - board.openOfferCount(group.id, now);
    while (slack > 0) {
      final offered = board.offerNext(groupId: group.id, now: now);
      if (!offered) {
        return;
      }
      slack -= 1;
    }
  }

  Future<void> _sweep(DateTime now) async {
    for (var index = 0; index < _database.groups.length; index++) {
      final group = await _releaseUnpaid(index, _database.groups[index], now);
      final portal =
          group.phaseOverride != null && isPortalPhase(group.phaseOverride!);
      if (GroupRules.missedMinimum(
        alreadyCancelled: group.isCancelled,
        portalOwned: portal,
        filledSpots: group.filledSpots,
        minimumSpots: group.minimumSpots,
        alreadyConfirmed: group.confirmedAt != null,
        closesAt: group.closesAtResolved,
        startsAt: group.startsAt,
        now: now,
      )) {
        final outcome = GroupRules.refundForOrganizer(
          RefundReason.groupDidNotClose,
        );
        final closed = group.copyWith(
          cancelledAt: now,
          cancelReason: 'O grupo não confirmou a tempo',
          filledSpots: 0,
          participants: await _closeOccupants(group, outcome),
        );
        _database.groups[index] = closed;
        board.recordClosedGroup(group, now);
        continue;
      }
      if (!group.isCancelled) {
        _syncWaitlist(group, now);
      }
    }
  }

  bool _listed(Group group, DateTime now) {
    if (group.isCancelled) {
      return false;
    }
    return !GroupRules.hasEnded(endsAt: group.endsAt, now: now);
  }

  bool _overlaps({
    required String userId,
    required DateTime startsAt,
    required int durationMinutes,
    String? ignoringGroupId,
  }) {
    final now = clock.now();
    final window = Duration(minutes: durationMinutes);
    for (final group in _database.groups) {
      if (group.id == ignoringGroupId || group.isCancelled) {
        continue;
      }
      if (GroupRules.hasEnded(endsAt: group.endsAt, now: now)) {
        continue;
      }
      final member = group.participantForUser(userId);
      if (member == null || !member.occupiesSeat) {
        continue;
      }
      if (GroupRules.sessionsOverlap(
        startA: group.startsAt,
        durationA: Duration(minutes: group.durationMinutes),
        startB: startsAt,
        durationB: window,
      )) {
        return true;
      }
    }
    return false;
  }

  _SeatLookup _lookupSeat(String groupId, String userId) {
    final index = _indexOf(groupId);
    if (index < 0) {
      return const _SeatProblem(_SeatKind.notFound);
    }
    final current = _database.groups[index];
    final now = clock.now();
    if (current.isCancelled) {
      return const _SeatProblem(_SeatKind.cancelled);
    }
    if (GroupRules.hasEnded(endsAt: current.endsAt, now: now)) {
      return const _SeatProblem(_SeatKind.ended);
    }
    final member = current.participantForUser(userId);
    if (member == null || !member.occupiesSeat) {
      return const _SeatProblem(_SeatKind.notMember);
    }
    return _SeatFound(index, current, member);
  }

  ConfirmAttendanceFailureReason _confirmProblem(_SeatKind kind) {
    return switch (kind) {
      _SeatKind.notFound => ConfirmAttendanceFailureReason.notFound,
      _SeatKind.cancelled => ConfirmAttendanceFailureReason.groupCancelled,
      _SeatKind.ended => ConfirmAttendanceFailureReason.sessionEnded,
      _SeatKind.notMember => ConfirmAttendanceFailureReason.notMember,
    };
  }

  LeaveGroupFailureReason _leaveProblem(_SeatKind kind) {
    return switch (kind) {
      _SeatKind.notFound => LeaveGroupFailureReason.notFound,
      _SeatKind.cancelled => LeaveGroupFailureReason.groupCancelled,
      _SeatKind.ended => LeaveGroupFailureReason.sessionEnded,
      _SeatKind.notMember => LeaveGroupFailureReason.notMember,
    };
  }

  /// Abre as reservas da casa no livro compartilhado.
  ///
  /// Quem a cadeira já marca como pago é capturado. Quem está reservado
  /// ganha a pré-autorização, sem entrar no extrato.
  Future<void> materializeHouse(String houseId) async {
    await _sweep(clock.now());
    await _pause();
    for (final group in List<Group>.of(_database.groups)) {
      if (group.houseId != houseId || group.isCancelled) {
        continue;
      }
      final seated = [
        for (final person in group.participants)
          if (person.occupiesSeat) person,
      ];
      if (seated.isEmpty) {
        continue;
      }
      var reservation = await _ensureReservation(group, seated);
      for (final person in seated) {
        if (person.payment != PaymentStatus.reserved) {
          continue;
        }
        final share = _shareFor(reservation, person);
        if (share.status != ShareStatus.pending &&
            share.status != ShareStatus.failed) {
          continue;
        }
        reservation = await payments.payShare(
          reservationId: group.id,
          shareId: share.id,
          kind: PaymentMethodKind.pix,
          idempotencyKey: 'seed-hold-${group.id}-${_payerId(person)}',
        );
      }
    }
  }

  /// Cadeira que [userId] vai pagar. Sem [memberId], é a própria.
  Participant? _seatToPay(Group group, String userId, String? memberId) {
    final host = group.participantForUser(userId);
    if (host == null || !host.occupiesSeat) return null;
    if (memberId == null) return host;
    for (final person in group.participants) {
      if (person.id != memberId) continue;
      if (!person.isGuest ||
          person.invitedBy != userId ||
          !person.occupiesSeat) {
        return null;
      }
      return person;
    }
    return null;
  }

  String _payerId(Participant person) {
    final userId = person.userId;
    if (userId != null && userId.isNotEmpty) {
      return userId;
    }
    return person.id;
  }

  ReservationShare _shareFor(Reservation reservation, Participant person) {
    final payerId = _payerId(person);
    ReservationShare? refunded;
    for (final share in reservation.shares) {
      if (share.playerId != payerId) {
        continue;
      }
      if (share.status != ShareStatus.refunded &&
          share.status != ShareStatus.released) {
        return share;
      }
      refunded = share;
    }
    if (refunded != null) {
      return refunded;
    }
    throw StateError('Parte ausente para ${person.displayName}.');
  }

  /// Abre a reserva do grupo e grava como pago quem a cadeira já marca pago.
  Future<Reservation> _ensureReservation(
    Group group,
    List<Participant> seated,
  ) async {
    final ids = [for (final person in seated) _payerId(person)];
    final existing = payments.lookup(group.id);
    var reservation =
        existing ??
        payments.createReservation(
          id: group.id,
          groupId: group.id,
          houseId: group.houseId,
          totalCents: group.priceCents * ids.length,
          playerIds: ids,
        );
    if (existing != null) {
      for (final person in seated) {
        final payerId = _payerId(person);
        final known = reservation.shares.any(
          (share) => share.playerId == payerId,
        );
        if (!known) {
          reservation = payments.addShare(
            reservationId: group.id,
            playerId: payerId,
            amountCents: group.priceCents,
          );
        }
      }
    }
    for (final person in seated) {
      if (person.payment != PaymentStatus.paid) {
        continue;
      }
      final share = _shareFor(reservation, person);
      if (share.status != ShareStatus.pending &&
          share.status != ShareStatus.failed) {
        continue;
      }
      reservation = await payments.payShare(
        reservationId: group.id,
        shareId: share.id,
        kind: PaymentMethodKind.pix,
        idempotencyKey: 'seed-${group.id}-${_payerId(person)}',
      );
      reservation = await payments.captureReservation(
        reservationId: group.id,
        idempotencyKey: 'seed-capture-${group.id}-${_payerId(person)}',
        onlyPlayerIds: [_payerId(person)],
      );
    }
    return reservation;
  }

  /// Captura quem já reservou quando o mínimo foi atingido.
  ///
  /// Quem entra depois paga e a parte dele é capturada na hora.
  /// Quem pagou antes não é reajustado.
  Future<Group> _confirmIfReady(Group group) async {
    if (group.isCancelled) {
      return group;
    }
    final now = clock.now();
    if (group.confirmedAt == null && !now.isBefore(group.closesAtResolved)) {
      return group;
    }
    final ready =
        group.confirmedAt != null || group.filledSpots >= group.minimumSpots;
    if (!ready) {
      return group;
    }
    final captured = await _captureClosed(group);
    if (captured.confirmedAt != null) {
      return captured;
    }
    return captured.copyWith(confirmedAt: clock.now());
  }

  Future<Group> _captureClosed(Group group) async {
    final seated = [
      for (final person in group.participants)
        if (person.occupiesSeat) person,
    ];
    if (seated.isEmpty) {
      return group;
    }
    final reservation = await _ensureReservation(group, seated);
    if (reservation.shares.any(
      (share) => share.status == ShareStatus.reserved,
    )) {
      await payments.captureReservation(
        reservationId: group.id,
        idempotencyKey: 'capture-${group.id}',
      );
    }
    return group.copyWith(
      participants: [
        for (final person in group.participants)
          if (person.occupiesSeat && person.payment == PaymentStatus.reserved)
            person.copyWith(payment: PaymentStatus.paid)
          else
            person,
      ],
    );
  }

  Future<Participant> _closeSeat({
    required Group group,
    required Participant person,
    required RefundOutcome outcome,
  }) async {
    if (!person.occupiesSeat) {
      return person;
    }
    if (person.payment == PaymentStatus.reserved) {
      final seated = [
        for (final member in group.participants)
          if (member.occupiesSeat) member,
      ];
      final reservation = await _ensureReservation(group, seated);
      final share = _shareFor(reservation, person);
      if (share.status == ShareStatus.reserved ||
          share.status == ShareStatus.awaitingConfirmation) {
        await payments.releaseShare(
          reservationId: group.id,
          shareId: share.id,
          idempotencyKey: 'release-${share.id}',
        );
      }
      return person.copyWith(
        attendance: AttendanceStatus.cancelled,
        payment: PaymentStatus.released,
        refundReason: outcome.reason == RefundReason.groupDidNotClose
            ? RefundReason.groupDidNotClose
            : RefundReason.holdReleased,
      );
    }
    if (person.payment != PaymentStatus.paid ||
        outcome.status != RefundStatus.refunded) {
      return person.copyWith(
        attendance: AttendanceStatus.cancelled,
        refund: person.payment == PaymentStatus.paid
            ? outcome.status
            : RefundStatus.none,
        refundReason: person.payment == PaymentStatus.paid
            ? outcome.reason
            : RefundReason.none,
      );
    }
    final seated = [
      for (final member in group.participants)
        if (member.occupiesSeat) member,
    ];
    final reservation = await _ensureReservation(group, seated);
    final share = _shareFor(reservation, person);
    if (share.status == ShareStatus.paid) {
      await payments.refundShare(
        reservationId: group.id,
        shareId: share.id,
        idempotencyKey: 'refund-${share.id}',
      );
    }
    return person.copyWith(
      attendance: AttendanceStatus.cancelled,
      refund: outcome.status,
      refundReason: outcome.reason,
    );
  }

  Future<List<Participant>> _closeOccupants(
    Group group,
    RefundOutcome outcome,
  ) async {
    final next = <Participant>[];
    for (final person in group.participants) {
      if (!person.occupiesSeat) {
        next.add(person);
        continue;
      }
      next.add(
        await _closeSeat(group: group, person: person, outcome: outcome),
      );
    }
    return next;
  }

  /// Quem não pagou até o prazo de fechar perde a vaga. Não há o que estornar.
  Future<Group> _releaseUnpaid(int index, Group group, DateTime now) async {
    if (group.isCancelled || !now.isBefore(group.startsAt)) {
      return group;
    }
    if (now.isBefore(group.closesAtResolved)) {
      return group;
    }
    final next = <Participant>[];
    var changed = false;
    for (final person in group.participants) {
      if (person.occupiesSeat && person.payment == PaymentStatus.pending) {
        changed = true;
        next.add(person.copyWith(attendance: AttendanceStatus.cancelled));
      } else {
        next.add(person);
      }
    }
    if (!changed) {
      return group;
    }
    final updated = group.copyWith(
      participants: next,
      filledSpots: _occupied(next),
    );
    _database.groups[index] = updated;
    return updated;
  }

  Group _replaceMember(Group group, Participant member) {
    return group.copyWith(
      participants: [
        for (final person in group.participants)
          if (person.id == member.id) member else person,
      ],
    );
  }

  int _occupied(List<Participant> people) {
    return people
        .where(
          (person) =>
              person.occupiesSeat &&
              (person.payment == PaymentStatus.paid ||
                  person.payment == PaymentStatus.reserved),
        )
        .length;
  }

  Future<JoinFailure?> _entryFailure(Group group, String userId) async {
    final block = entryBlockReason(
      rules: group.entryRules,
      profile: await playProfiles.load(userId),
      now: clock.now(),
    );
    if (block == null) return null;
    return const JoinFailure(JoinFailureReason.entryMismatch);
  }

  Group? _find(String id) {
    final index = _indexOf(id);
    if (index < 0) {
      return null;
    }
    return _database.groups[index];
  }

  int _indexOf(String id) {
    return _database.groups.indexWhere((group) => group.id == id);
  }

  Future<void> _pause() {
    if (latency == Duration.zero) {
      return Future<void>.value();
    }
    return Future<void>.delayed(latency);
  }
}

enum _SeatKind { notFound, cancelled, ended, notMember }

sealed class _SeatLookup {
  const _SeatLookup();
}

class _SeatProblem extends _SeatLookup {
  const _SeatProblem(this.kind);

  final _SeatKind kind;
}

class _SeatFound extends _SeatLookup {
  const _SeatFound(this.index, this.group, this.member);

  final int index;
  final Group group;
  final Participant member;
}
