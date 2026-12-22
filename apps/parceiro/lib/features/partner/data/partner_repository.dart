import 'dart:typed_data';

import 'package:dominio/dominio.dart';
import 'package:scapematch/features/groups/domain/demo_checkin.dart';
import 'package:scapematch/core/data/fake_database.dart';
import 'package:scapematch/core/time/clock.dart';
import 'package:scapematch/features/catalog/data/fake_catalog_repository.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_accent.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch/features/catalog/domain/room_picture.dart';
import 'package:scapematch/features/catalog/domain/time_slot.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/groups/data/fake_group_repository.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch_parceiro/features/partner/data/room_photo_sync.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_statement.dart';

/// O que a tela da casa chama. A memória e o Supabase implementam isto.
abstract class PartnerDesk {
  Future<PartnerSnapshot> load(
    String houseId, {
    VenueFiscalProfile fiscal = demoHouseFiscal,
  });

  Future<AbsenceMark> markAbsence({
    required String houseId,
    required String groupId,
    required String playerId,
  });

  Future<SessionCheckin> confirmAttendance({
    required String houseId,
    required String groupId,
    required String playerId,
  });

  /// Lê o QR ou o código curto e confirma o comparecimento daquela pessoa.
  Future<CheckinRedeemResult> redeemCheckin({
    required String houseId,
    required String code,
  });

  /// Tempo, resultado e, se vier, a foto do grupo.
  /// Nulo quando gravou. A frase pronta quando não deu.
  Future<String?> recordSessionRecap({
    required String houseId,
    required String groupId,
    required int elapsedSeconds,
    required bool escaped,
    Uint8List? photoJpeg,
  });

  Future<SessionRecapDraft?> loadSessionRecap({
    required String houseId,
    required String groupId,
  });

  /// Tira a foto da reserva. Nulo quando saiu.
  Future<String?> clearSessionPhoto({
    required String houseId,
    required String groupId,
  });

  Future<String?> updatePrice({
    required String roomId,
    required int priceCents,
  });

  Future<TimeSlot> addSlot({
    required String roomId,
    required DateTime startsAt,
  });

  /// Tira o horário da grade. Nulo quando saiu. A frase pronta quando
  /// a reserva impede, ou quando a sala não tem esse horário.
  Future<String?> removeSlot({required String roomId, required String slotId});

  Future<String?> openSession({
    required String houseId,
    required String roomId,
    required DateTime startsAt,
    required int priceCents,
  });

  Future<String?> cancelSession({
    required String houseId,
    required String groupId,
    required String reason,
  });

  /// Centavos da vaga do convidado, se a casa ainda pode estornar.
  Future<int?> previewGuestRefund({
    required String groupId,
    required String memberId,
  });

  /// Cancela só o convidado. Nulo quando a vaga saiu.
  Future<String?> cancelGuest({
    required String houseId,
    required String groupId,
    required String memberId,
  });

  Future<RoomSave> saveRoom({
    required String houseId,
    String? roomId,
    required String name,
    required Difficulty difficulty,
    required int durationMinutes,
    required int minimumPlayers,
    required int capacity,
    required int priceCents,
    required int accent,
    String theme = '',
    RoomCategory? category,
    List<RoomPicture>? pictures,
    bool syncPhotos = true,
    Uint8List? verticalArtBytes,
    bool clearVerticalArt = false,
    bool syncVerticalArt = true,
  });

  /// Fotos já salvas da sala, na ordem de exibição (uma por posição, a mais
  /// recente). Lança erro se não conseguir ler.
  Future<List<RoomPicture>> loadRoomPhotos({
    required String houseId,
    required String roomId,
  });

  /// Grava a capa da casa. Nulo quando salvou. A frase pronta quando não deu.
  Future<String?> saveVenueCover({
    required String houseId,
    required Uint8List jpeg,
  });

  /// Tira a capa própria. A casa volta à capa institucional.
  Future<String?> clearVenueCover({required String houseId});

  /// Bytes da capa enviada nesta sessão (demonstração) ou baixados do
  /// Storage. Nulo quando a capa é asset local ou ainda não existe.
  Future<Uint8List?> loadVenueCoverBytes({required String houseId});

  /// Bytes da arte vertical já salva. Nulo quando a sala não tem arte, o
  /// caminho é um asset local, ou a leitura falhou sem arquivo.
  Future<Uint8List?> loadVerticalArt({
    required String houseId,
    required String roomId,
  });
}

/// Gravou a sala, ou devolveu [error]. [roomId] vem preenchido assim que
/// a linha existe, inclusive quando só a foto falha.
class RoomSave {
  const RoomSave({this.error, this.roomId});

  final String? error;
  final String? roomId;
}

/// Leitura da casa. O livro e o catálogo são os mesmos do app do jogador.
class PartnerRepository implements PartnerDesk {
  PartnerRepository({
    required this.groups,
    required this.catalog,
    required this.database,
    required this.clock,
  });

  final FakeGroupRepository groups;
  final FakeCatalogRepository catalog;
  final FakeDatabase database;
  final Clock clock;
  final Map<String, Uint8List> _coverBytes = {};

  /// Bytes da arte vertical enviada nesta sessão de demonstração.
  final _verticalArtBytes = <String, Uint8List>{};

  @override
  Future<PartnerSnapshot> load(
    String houseId, {
    VenueFiscalProfile fiscal = demoHouseFiscal,
  }) async {
    final house = database.houseById(houseId);
    if (house == null) {
      throw StateError('Casa não encontrada.');
    }
    await groups.materializeHouse(houseId);
    final now = clock.now();
    final houseGroups =
        database.groups.where((group) => group.houseId == houseId).toList()
          ..sort((a, b) => _byWhen(a, b, now));
    final rooms =
        database.rooms.where((room) => room.houseId == houseId).toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    final roomIds = rooms.map((room) => room.id).toSet();
    final slotsByRoom = <String, List<TimeSlot>>{};
    for (final slot in database.slots) {
      if (!roomIds.contains(slot.roomId) || !slot.active) {
        continue;
      }
      slotsByRoom.putIfAbsent(slot.roomId, () => []).add(slot);
    }
    for (final slots in slotsByRoom.values) {
      slots.sort((a, b) => a.startsAt.compareTo(b.startsAt));
    }
    final reservations = groups.payments.reservations
        .where((reservation) => reservation.houseId == houseId)
        .toList();
    final moneyByGroup = {
      for (final group in houseGroups)
        group.id: _moneyFor(group.id, reservations),
    };
    final lines = buildStatement(
      entries: groups.payments.entries,
      reservations: reservations,
      groups: houseGroups,
      houseId: houseId,
    );
    final counts = <String, int>{};
    final marks = <String>{};
    final standings = <String, AbsenceStanding>{};
    for (final record in groups.absences.records) {
      if (record.houseId != houseId) {
        continue;
      }
      marks.add('${record.groupId}|${record.playerId}');
      counts[record.playerId] = groups.absences.countOf(record.playerId);
      standings[record.playerId] = groups.absences.standingOf(record.playerId);
    }
    return PartnerSnapshot(
      house: house,
      coverBytes: _coverBytes[houseId],
      now: now,
      grossCents: lines.fold(0, (sum, line) => sum + line.grossCents),
      commissionCents: lines.fold(0, (sum, line) => sum + line.commissionCents),
      netCents: groups.payments.houseBalance(houseId),
      reservedCents: reservedHoldCents(reservations, houseId),
      lines: lines,
      moneyByGroup: moneyByGroup,
      groups: houseGroups,
      rooms: rooms,
      slotsByRoom: slotsByRoom,
      absenceCounts: counts,
      absenceMarks: marks,
      attendanceMarks: {
        for (final key in database.sessionCheckins)
          if (houseGroups.any((group) => key.startsWith('${group.id}|'))) key,
      },
      standings: standings,
      invoices: _invoices(
        houseId: houseId,
        houseName: house.name,
        groups: houseGroups,
        fiscal: fiscal,
      ),
      fiscal: fiscal,
    );
  }

  List<FiscalInvoiceView> _invoices({
    required String houseId,
    required String houseName,
    required List<Group> groups,
    required VenueFiscalProfile fiscal,
  }) {
    final notes = <FiscalInvoiceView>[];
    for (final reservation in this.groups.payments.reservations) {
      if (reservation.houseId != houseId) {
        continue;
      }
      Group? group;
      for (final candidate in groups) {
        if (candidate.id == reservation.groupId) {
          group = candidate;
          break;
        }
      }
      if (group == null) {
        continue;
      }
      for (final share in reservation.shares) {
        if (share.status != ShareStatus.paid) {
          continue;
        }
        notes.addAll(
          planChargeInvoices(
            share: PaidShare(
              chargeId: share.id,
              groupId: group.id,
              venueId: houseId,
              venueName: houseName,
              playerId: share.playerId,
              playerName: _playerName(group, share.playerId),
              amountCents: share.amountCents,
              commissionCents: share.commissionCents,
              paidAt: group.startsAt,
            ),
            venue: fiscal,
          ),
        );
      }
    }
    notes.sort((a, b) {
      final byTime = b.paidAt.compareTo(a.paidAt);
      if (byTime != 0) {
        return byTime;
      }
      final byPlayer = a.playerName.compareTo(b.playerName);
      if (byPlayer != 0) {
        return byPlayer;
      }
      return a.kind == FiscalInvoiceKind.service ? -1 : 1;
    });
    return notes;
  }

  String _playerName(Group group, String playerId) {
    for (final person in group.participants) {
      if (person.userId == playerId || person.id == playerId) {
        return person.displayName;
      }
    }
    return playerId;
  }

  /// Primeira falta avisa. A terceira bloqueia. Repetir o grupo não soma.
  @override
  Future<AbsenceMark> markAbsence({
    required String houseId,
    required String groupId,
    required String playerId,
  }) async {
    final group = _group(houseId, groupId);
    if (group == null) {
      return const AbsenceRejected('Grupo não encontrado nesta casa.');
    }
    if (group.isCancelled) {
      return const AbsenceRejected('Grupo cancelado não registra falta.');
    }
    if (clock.now().isBefore(group.startsAt)) {
      return const AbsenceRejected('A sessão ainda não começou.');
    }
    final seated = group.participants.any(
      (person) => person.occupiesSeat && _playerId(person) == playerId,
    );
    if (!seated) {
      return const AbsenceRejected('Essa pessoa não está no grupo.');
    }
    final standing = groups.absences.markAbsent(
      playerId: playerId,
      groupId: groupId,
      houseId: houseId,
    );
    return AbsenceMarked(standing, groups.absences.countOf(playerId));
  }

  /// A casa confirma o comparecimento a partir do horário da sessão.
  /// Repetir a mesma pessoa não cria outro registro.
  @override
  Future<SessionCheckin> confirmAttendance({
    required String houseId,
    required String groupId,
    required String playerId,
  }) async {
    final group = _group(houseId, groupId);
    if (group == null) {
      return const SessionCheckinRejected('Grupo não encontrado nesta casa.');
    }
    Participant? person;
    for (final candidate in group.participants) {
      if (_playerId(candidate) == playerId) {
        person = candidate;
        break;
      }
    }
    final block = sessionCheckinBlock(
      now: clock.now(),
      startsAt: group.startsAt,
      paid: person?.payment == PaymentStatus.paid,
      refunded: person != null && person.refund != RefundStatus.none,
      seatCancelled: person == null || !person.occupiesSeat,
      groupCancelled: group.isCancelled,
    );
    if (block != null) {
      return SessionCheckinRejected(block);
    }
    final key = '$groupId|$playerId';
    final already = database.sessionCheckins.contains(key);
    database.sessionCheckins.add(key);
    return SessionCheckinRecorded(already: already);
  }

  @override
  Future<CheckinRedeemResult> redeemCheckin({
    required String houseId,
    required String code,
  }) async {
    final decision = decideDemoCheckin(
      houseId: houseId,
      rawCode: code,
      groups: database.groups,
      checkedIn: database.sessionCheckins,
    );
    final key = decision.markKey;
    if (key != null) {
      database.sessionCheckins.add(key);
    }
    return CheckinRedeemResult(
      decision.status,
      playerName: decision.playerName,
    );
  }

  @override
  Future<String?> recordSessionRecap({
    required String houseId,
    required String groupId,
    required int elapsedSeconds,
    required bool escaped,
    Uint8List? photoJpeg,
  }) async {
    final group = _group(houseId, groupId);
    if (group == null) {
      return 'Grupo não encontrado nesta casa.';
    }
    if (group.isCancelled) {
      return 'Grupo cancelado não recebe resultado.';
    }
    if (clock.now().isBefore(group.startsAt)) {
      return 'A sessão ainda não começou.';
    }
    final came = database.sessionCheckins.any(
      (key) => key.startsWith('$groupId|'),
    );
    if (!came) {
      return 'Confirme o check-in de quem veio antes de lançar o resultado.';
    }
    final limit = group.durationMinutes * 60;
    if (elapsedSeconds < 1 || elapsedSeconds > limit) {
      return 'O tempo fica entre 1 segundo e a duração da sala.';
    }
    final previous = database.sessionRecaps[groupId];
    database.sessionRecaps[groupId] = DemoSessionRecap(
      elapsedSeconds: elapsedSeconds,
      escaped: escaped,
      photo: photoJpeg ?? previous?.photo,
    );
    return null;
  }

  @override
  Future<SessionRecapDraft?> loadSessionRecap({
    required String houseId,
    required String groupId,
  }) async {
    if (_group(houseId, groupId) == null) {
      return null;
    }
    final recap = database.sessionRecaps[groupId];
    if (recap == null) {
      return null;
    }
    return SessionRecapDraft(
      elapsedSeconds: recap.elapsedSeconds,
      escaped: recap.escaped,
      hasPhoto: recap.photo != null && recap.photo!.isNotEmpty,
    );
  }

  @override
  Future<String?> clearSessionPhoto({
    required String houseId,
    required String groupId,
  }) async {
    if (_group(houseId, groupId) == null) {
      return 'Grupo não encontrado nesta casa.';
    }
    final recap = database.sessionRecaps[groupId];
    if (recap == null) {
      return null;
    }
    database.sessionRecaps[groupId] = DemoSessionRecap(
      elapsedSeconds: recap.elapsedSeconds,
      escaped: recap.escaped,
    );
    return null;
  }

  @override
  Future<String?> updatePrice({
    required String roomId,
    required int priceCents,
  }) async {
    if (priceCents < 100 || priceCents > 500000) {
      return 'Informe um preço entre R\$ 1,00 e R\$ 5.000,00.';
    }
    await catalog.updatePrice(roomId, priceCents);
    return null;
  }

  @override
  Future<TimeSlot> addSlot({
    required String roomId,
    required DateTime startsAt,
  }) {
    return catalog.addSlot(roomId, startsAt);
  }

  @override
  Future<String?> removeSlot({
    required String roomId,
    required String slotId,
  }) async {
    final slot = database.slotById(slotId);
    if (slot == null || slot.roomId != roomId) {
      return PartnerMessages.slotRemoveFailed;
    }
    if (!slot.active) {
      return null;
    }
    for (final group in database.groups) {
      if (group.slotId != slot.id || group.isCancelled) {
        continue;
      }
      if (_seatHoldsSlot(group)) {
        return PartnerMessages.slotHasReservation;
      }
    }
    final now = clock.now();
    for (var index = 0; index < database.groups.length; index++) {
      final group = database.groups[index];
      if (group.slotId != slot.id || group.isCancelled) {
        continue;
      }
      database.groups[index] = group.copyWith(
        cancelledAt: now,
        cancelReason: 'Horário removido pela casa',
      );
    }
    database.retireSlot(slot.id);
    return null;
  }

  /// Abre uma sessão vazia. O jogador vê o grupo e o horário na sala.
  @override
  Future<String?> openSession({
    required String houseId,
    required String roomId,
    required DateTime startsAt,
    required int priceCents,
  }) async {
    final house = database.houseById(houseId);
    final room = database.roomById(roomId);
    final city = house == null ? null : database.cityById(house.cityId);
    if (house == null ||
        city == null ||
        room == null ||
        room.houseId != house.id) {
      return 'Sala não encontrada nesta casa.';
    }
    if (priceCents < 100 || priceCents > 500000) {
      return 'Informe um preço entre R\$ 1,00 e R\$ 5.000,00.';
    }
    if (!isHouseHour(startsAt)) {
      return 'Escolha 14:00, 16:30, 19:00 ou 21:00.';
    }
    final now = clock.now();
    if (!startsAt.isAfter(now)) {
      return 'Esse horário já passou.';
    }
    final taken = database.groups.any(
      (group) =>
          !group.isCancelled &&
          group.roomId == room.id &&
          group.startsAt == startsAt,
    );
    if (taken) {
      return 'Essa sala já tem sessão nesse horário.';
    }
    final slot = database.addSlot(roomId: room.id, startsAt: startsAt);
    database.groups.add(
      Group(
        id: database.nextGroupId(),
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
        filledSpots: 0,
        totalSpots: room.capacity,
        priceCents: priceCents,
        minimumSpots: room.minimumPlayers,
        closesAt: GroupRules.closeDeadline(startsAt: slot.startsAt, now: now),
        cancelWindow: room.cancelWindow,
        streetAddress: house.streetAddress,
        coverAsset: roomLandscapeAsset(roomCoverAsset(room)),
        photoAssets: room.photoAssets,
        photoUrls: room.photoUrls,
        photoPaths: room.photoPaths,
        verticalImagePath: room.verticalImagePath,
        verticalImageUrl: room.verticalImageUrl,
        participants: const [],
      ),
    );
    return null;
  }

  @override
  Future<String?> cancelSession({
    required String houseId,
    required String groupId,
    required String reason,
  }) {
    return groups.cancelForHouse(
      houseId: houseId,
      groupId: groupId,
      reason: reason,
    );
  }

  @override
  Future<int?> previewGuestRefund({
    required String groupId,
    required String memberId,
  }) async {
    return groups.previewGuestRefundForHouse(groupId, memberId: memberId);
  }

  @override
  Future<String?> cancelGuest({
    required String houseId,
    required String groupId,
    required String memberId,
  }) async {
    final result = await groups.cancelGuestForHouse(
      groupId,
      houseId: houseId,
      memberId: memberId,
    );
    if (result is RemoveMemberSuccess) return null;
    if (result is RemoveMemberFailure) {
      return GroupMessages.removeFailure(result.reason);
    }
    return 'Não foi possível cancelar o convidado.';
  }

  @override
  Future<RoomSave> saveRoom({
    required String houseId,
    String? roomId,
    required String name,
    required Difficulty difficulty,
    required int durationMinutes,
    required int minimumPlayers,
    required int capacity,
    required int priceCents,
    required int accent,
    String theme = '',
    RoomCategory? category,
    List<RoomPicture>? pictures,
    bool syncPhotos = true,
    Uint8List? verticalArtBytes,
    bool clearVerticalArt = false,
    bool syncVerticalArt = true,
  }) async {
    final trimmed = name.trim();
    if (trimmed.length < 2) {
      return const RoomSave(error: 'Dê um nome para a sala.');
    }
    final story = theme.trim();
    if (story.isNotEmpty && (story.length < 8 || story.length > 180)) {
      return const RoomSave(error: 'A história fica entre 8 e 180 caracteres.');
    }
    if (minimumPlayers < 2 || capacity < minimumPlayers || capacity > 12) {
      return const RoomSave(
        error: 'O mínimo e o máximo precisam caber na sala.',
      );
    }
    if (durationMinutes < 30 || durationMinutes > 240) {
      return const RoomSave(error: 'A duração fica entre 30 e 240 minutos.');
    }
    if (priceCents < 100 || priceCents > 500000) {
      return const RoomSave(
        error: 'Informe um preço entre R\$ 1,00 e R\$ 5.000,00.',
      );
    }
    final shown = roomAccentFromColumn(roomAccentForColumn(accent));
    if (roomId == null) {
      final house = database.houseById(houseId);
      if (house == null) {
        return const RoomSave(error: 'Casa não encontrada.');
      }
      final id = 'room-$houseId-${database.rooms.length + 1}';
      database.addRoom(
        EscapeRoom(
          id: id,
          houseId: houseId,
          name: trimmed,
          theme: story.isEmpty ? 'Sala aberta pela casa' : story,
          category: category ?? RoomCategory.mystery,
          pictures: syncPhotos ? pictures ?? const [] : const [],
          capacity: capacity,
          durationMinutes: durationMinutes,
          difficulty: difficulty,
          priceCents: priceCents,
          minimumPlayers: minimumPlayers,
          accent: shown,
        ),
      );
      _applyDemoVerticalArt(
        roomId: id,
        houseId: houseId,
        bytes: verticalArtBytes,
        clear: clearVerticalArt,
        sync: syncVerticalArt,
      );
      return RoomSave(roomId: id);
    }
    final room = database.roomById(roomId);
    if (room == null || room.houseId != houseId) {
      return const RoomSave(error: 'Sala não encontrada nesta casa.');
    }
    database.replaceRoom(
      room.copyWith(
        name: trimmed,
        theme: story.isEmpty ? room.theme : story,
        category: category ?? room.category,
        difficulty: difficulty,
        durationMinutes: durationMinutes,
        minimumPlayers: minimumPlayers,
        capacity: capacity,
        priceCents: priceCents,
        accent: shown,
        pictures: syncPhotos ? pictures ?? room.pictures : room.pictures,
      ),
    );
    _applyDemoVerticalArt(
      roomId: roomId,
      houseId: houseId,
      bytes: verticalArtBytes,
      clear: clearVerticalArt,
      sync: syncVerticalArt,
    );
    return RoomSave(roomId: roomId);
  }

  void _applyDemoVerticalArt({
    required String roomId,
    required String houseId,
    required Uint8List? bytes,
    required bool clear,
    required bool sync,
  }) {
    if (!sync) return;
    final room = database.roomById(roomId);
    if (room == null) return;
    if (clear) {
      _verticalArtBytes.remove(roomId);
      database.replaceRoom(
        room.copyWith(verticalImagePath: '', verticalImageUrl: ''),
      );
      return;
    }
    if (bytes == null || bytes.isEmpty) return;
    _verticalArtBytes[roomId] = bytes;
    database.replaceRoom(
      room.copyWith(
        verticalImagePath: roomVerticalArtObjectPath(houseId, roomId),
        verticalImageUrl: '',
      ),
    );
  }

  @override
  Future<List<RoomPicture>> loadRoomPhotos({
    required String houseId,
    required String roomId,
  }) async {
    final room = database.roomById(roomId);
    if (room == null || room.houseId != houseId) return const [];
    return room.pictures;
  }

  @override
  Future<String?> saveVenueCover({
    required String houseId,
    required Uint8List jpeg,
  }) async {
    final house = database.houseById(houseId);
    if (house == null) return 'Casa não encontrada.';
    _coverBytes[houseId] = jpeg;
    database.replaceHouse(
      house.copyWith(coverImagePath: 'memory', coverUrl: ''),
    );
    return null;
  }

  @override
  Future<String?> clearVenueCover({required String houseId}) async {
    final house = database.houseById(houseId);
    if (house == null) return 'Casa não encontrada.';
    _coverBytes.remove(houseId);
    database.replaceHouse(house.copyWith(coverImagePath: '', coverUrl: ''));
    return null;
  }

  @override
  Future<Uint8List?> loadVenueCoverBytes({required String houseId}) async {
    return _coverBytes[houseId];
  }

  @override
  Future<Uint8List?> loadVerticalArt({
    required String houseId,
    required String roomId,
  }) async {
    final room = database.roomById(roomId);
    if (room == null || room.houseId != houseId) return null;
    return _verticalArtBytes[roomId];
  }

  Group? _group(String houseId, String groupId) {
    for (final group in database.groups) {
      if (group.id == groupId && group.houseId == houseId) {
        return group;
      }
    }
    return null;
  }
}

GroupMoney _moneyFor(String groupId, List<Reservation> reservations) {
  Reservation? reservation;
  for (final item in reservations) {
    if (item.groupId == groupId || item.id == groupId) {
      reservation = item;
      break;
    }
  }
  if (reservation == null) {
    return GroupMoney.zero;
  }
  var gross = 0;
  var commission = 0;
  var net = 0;
  for (final share in reservation.shares) {
    if (share.status != ShareStatus.reserved &&
        share.status != ShareStatus.awaitingConfirmation &&
        share.status != ShareStatus.paid) {
      continue;
    }
    gross += share.amountCents;
    commission += share.commissionCents;
    net += share.netCents;
  }
  return GroupMoney(
    grossCents: gross,
    commissionCents: commission,
    netCents: net,
  );
}

bool _seatHoldsSlot(Group group) {
  for (final person in group.participants) {
    if (!person.occupiesSeat) {
      continue;
    }
    if (person.payment == PaymentStatus.pending ||
        person.payment == PaymentStatus.reserved ||
        person.payment == PaymentStatus.paid) {
      return true;
    }
  }
  return false;
}

bool isHouseHour(DateTime startsAt) {
  const hours = <(int, int)>[(14, 0), (16, 30), (19, 0), (21, 0)];
  for (final (hour, minute) in hours) {
    if (startsAt.hour == hour && startsAt.minute == minute) {
      return true;
    }
  }
  return false;
}

int _byWhen(Group a, Group b, DateTime now) {
  int rank(Group group) {
    if (group.isCancelled) {
      return 2;
    }
    if (group.startsAt.isBefore(now)) {
      return 1;
    }
    return 0;
  }

  final byRank = rank(a).compareTo(rank(b));
  if (byRank != 0) {
    return byRank;
  }
  return a.startsAt.compareTo(b.startsAt);
}

String playerIdOf(Participant person) => _playerId(person);

String _playerId(Participant person) {
  final userId = person.userId;
  if (userId != null && userId.isNotEmpty) {
    return userId;
  }
  return person.id;
}

sealed class AbsenceMark {
  const AbsenceMark();
}

class AbsenceMarked extends AbsenceMark {
  const AbsenceMarked(this.standing, this.count);

  final AbsenceStanding standing;
  final int count;
}

class AbsenceRejected extends AbsenceMark {
  const AbsenceRejected(this.message);

  final String message;
}

sealed class SessionCheckin {
  const SessionCheckin();
}

class SessionCheckinRecorded extends SessionCheckin {
  const SessionCheckinRecorded({required this.already});

  final bool already;
}

class SessionCheckinRejected extends SessionCheckin {
  const SessionCheckinRejected(this.message);

  final String message;
}

class CheckinRedeemResult {
  const CheckinRedeemResult(this.status, {this.playerName});

  final CheckinRedeemStatus status;
  final String? playerName;

  String get message => checkinRedeemMessage(status, playerName: playerName);
}

class SessionRecapDraft {
  const SessionRecapDraft({
    this.elapsedSeconds,
    this.escaped,
    this.hasPhoto = false,
  });

  final int? elapsedSeconds;
  final bool? escaped;
  final bool hasPhoto;
}
