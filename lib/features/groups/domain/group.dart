import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/game_type.dart';
import 'package:scapematch/features/groups/domain/group_phase.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:scapematch/features/groups/domain/participant.dart';

/// Everything a group screen needs to draw one card or one detail page.
///
/// Names of the city, house, and room are copied onto the group on purpose.
/// The widget then does not have to join tables. A future Supabase
/// repository can do that join and return this same object.
class Group {
  const Group({
    required this.id,
    required this.cityId,
    required this.cityName,
    required this.houseId,
    required this.houseName,
    required this.neighborhood,
    required this.roomId,
    required this.roomName,
    required this.roomTheme,
    required this.roomCapacity,
    this.roomMinimum = 2,
    required this.durationMinutes,
    required this.difficulty,
    required this.slotId,
    required this.startsAt,
    required this.filledSpots,
    required this.totalSpots,
    required this.participants,
    required this.priceCents,
    this.gameType = GameTypes.escapeRoom,
    this.note = '',
    this.cancelledAt,
    this.cancelReason = '',
    this.minimumSpots = 2,
    this.confirmedAt,
    this.closesAt,
    this.cancelWindow = GroupRules.refundDeadline,
    this.phaseOverride,
    this.streetAddress = '',
    this.coverAsset = '',
    this.photoAssets = const [],
    this.photoUrls = const [],
    this.photoPaths = const [],
    this.verticalImagePath = '',
    this.verticalImageUrl = '',
    this.houseAcceptsPayment = true,
    this.entryRules = GroupEntryRules.open,
  });

  final String id;
  final String cityId;
  final String cityName;
  final String houseId;
  final String houseName;
  final String neighborhood;
  final String roomId;
  final String roomName;
  final String roomTheme;
  final int roomCapacity;

  /// Mínimo da sala, copiado do catálogo. O grupo não fecha abaixo disso.
  final int roomMinimum;
  final int durationMinutes;
  final Difficulty difficulty;
  final String slotId;
  final DateTime startsAt;

  /// People already in the group, including the creator.
  /// Cancelled seats are not included.
  final int filledSpots;

  /// Máximo escolhido pelo host. O grupo lota aqui e a fila começa.
  final int totalSpots;
  final List<Participant> participants;

  /// Fictional price per person, in cents, copied from the room.
  final int priceCents;

  /// Tipo fictício do grupo. As salas ainda são todas de escape room.
  final String gameType;

  /// Optional note the creator can edit. Empty when they wrote nothing.
  final String note;

  /// Set when the creator deletes the group, or when it misses the close
  /// deadline. Null while the group is active.
  final DateTime? cancelledAt;

  /// Por que a casa ou a regra encerrou a sessão. Vazio enquanto está ativa.
  final String cancelReason;

  /// Mínimo escolhido pelo host, dentro da faixa da sala.
  ///
  /// Ao chegar aqui o jogo confirma e a cobrança que antes esperava o
  /// fechamento é capturada. O prazo sem atingir este número cancela.
  final int minimumSpots;

  /// Quando o mínimo foi atingido. Não volta atrás se alguém sair depois.
  final DateTime? confirmedAt;

  /// Prazo para atingir [minimumSpots]. Sem data, vale 1 h antes do início.
  final DateTime? closesAt;

  /// Janela de cancelamento com reembolso, copiada da casa.
  final Duration cancelWindow;

  /// Estados do portal (casa e pagamento). Nulo enquanto o app só forma o grupo.
  final GroupPhase? phaseOverride;

  /// Endereço fictício da sala, para o mapa.
  final String streetAddress;

  /// Capa da sala. Vazio quando o grupo de teste não trouxe foto.
  final String coverAsset;

  /// Fotos oficiais já no app (`assets/demo/parceiros/...`). A primeira é a
  /// capa local. Vazio usa [coverAsset].
  final List<String> photoAssets;

  /// Fotos que a casa subiu para a sala, em URL assinada de curta duração.
  /// A primeira é a capa. Vazio usa [coverAsset].
  final List<String> photoUrls;

  /// Fotos na ordem de `sort_order`, misturando `assets/` e URL assinada.
  /// Vazio: a capa e a faixa seguem o comportamento antigo.
  final List<String> photoPaths;

  /// Capa que a casa subiu. Vazio quando a sala não tem foto dela.
  /// Caminho `assets/` em [photoUrls] não entra: isso é arquivo local.
  String get coverUrl {
    if (photoPaths.isNotEmpty) {
      final first = photoPaths.first;
      return first.startsWith('https://') ? first : '';
    }
    for (final url in photoUrls) {
      if (url.startsWith('https://')) return url;
    }
    return '';
  }

  /// Caminho da arte vertical 9:16 da sala. Vazio usa a foto padrão no card.
  final String verticalImagePath;

  /// URL assinada da arte vertical. Vazio quando o caminho é asset local.
  final String verticalImageUrl;

  /// Falso enquanto a casa não tem conta PagBank.
  final bool houseAcceptsPayment;

  /// Quem pode entrar. Aberto quando o organizador não definiu filtro.
  final GroupEntryRules entryRules;

  int get openSeats =>
      GroupRules.openSeats(filledSpots: filledSpots, totalSpots: totalSpots);

  bool get isFull =>
      !GroupRules.canJoin(filledSpots: filledSpots, totalSpots: totalSpots);

  bool get isAlmostFull =>
      GroupRules.isAlmostFull(filledSpots: filledSpots, totalSpots: totalSpots);

  bool get isCancelled => cancelledAt != null;

  /// Prazo gravado, ou 1 h antes do início quando o grupo não tem data.
  DateTime get closesAtResolved =>
      closesAt ?? startsAt.subtract(GroupRules.shortCloseLead);

  /// "Faltam X" e o prazo só enquanto o grupo ainda está se formando.
  bool showCloseDeadline(DateTime now) {
    return phaseAt(now) == GroupPhase.forming && now.isBefore(startsAt);
  }

  GroupPhase phaseAt(DateTime now) {
    final override = phaseOverride;
    if (override != null && isPortalPhase(override)) {
      return override;
    }
    if (isCancelled) {
      return GroupPhase.cancelled;
    }
    if (!isConfirmed &&
        GroupRules.missedMinimum(
          alreadyCancelled: false,
          portalOwned: false,
          filledSpots: filledSpots,
          minimumSpots: minimumSpots,
          closesAt: closesAtResolved,
          startsAt: startsAt,
          now: now,
        )) {
      return GroupPhase.cancelled;
    }
    if (isConfirmed) {
      return GroupPhase.readyToReserve;
    }
    return GroupPhase.forming;
  }

  /// O jogo já confirmou: no mínimo, ou porque [confirmedAt] ficou gravado.
  bool get isConfirmed {
    if (isCancelled) {
      return false;
    }
    if (confirmedAt != null) {
      return true;
    }
    return filledSpots >= minimumSpots;
  }

  /// Pessoas que ainda faltam para o mínimo do host.
  int get spotsUntilConfirm {
    final missing = minimumSpots - filledSpots;
    return missing < 0 ? 0 : missing;
  }

  /// Vagas até o máximo. Zero quando o grupo está lotado.
  int get spotsUntilClose {
    final missing = totalSpots - filledSpots;
    return missing < 0 ? 0 : missing;
  }

  DateTime get endsAt => startsAt.add(Duration(minutes: durationMinutes));

  int get confirmedCount =>
      participants.where((person) => person.isConfirmed).length;

  /// People who still hold a seat. Cancelled seats are not counted.
  int get seatedCount =>
      participants.where((person) => person.occupiesSeat).length;

  /// Cadeiras ocupadas que já pagaram a parte. Só depois que o grupo fecha.
  int get paidSeats => participants
      .where(
        (person) => person.occupiesSeat && person.payment == PaymentStatus.paid,
      )
      .length;

  /// Cadeiras com valor separado, ainda sem captura.
  int get reservedSeats => participants
      .where(
        (person) =>
            person.occupiesSeat && person.payment == PaymentStatus.reserved,
      )
      .length;

  /// Floor for the size the creator may save.
  ///
  /// [filledSpots] can be higher than the roster when a group is marked
  /// full without one person per seat. The edit screen and the repository
  /// both use this number, so the stepper and the saved check cannot drift.
  int get occupiedSpots =>
      filledSpots > seatedCount ? filledSpots : seatedCount;

  bool get joinedByMe =>
      participants.any((person) => person.isLocalUser && person.occupiesSeat);

  Participant? participantForUser(String userId) {
    for (final person in participants) {
      if (person.userId == userId) {
        return person;
      }
    }
    return null;
  }

  bool createdBy(String userId) {
    return participants.any(
      (person) => person.isCreator && person.userId == userId,
    );
  }

  Group copyWith({
    int? filledSpots,
    int? totalSpots,
    List<Participant>? participants,
    String? note,
    DateTime? startsAt,
    DateTime? cancelledAt,
    String? cancelReason,
    String? gameType,
    int? minimumSpots,
    Object? confirmedAt = _absent,
    Object? closesAt = _absent,
    Duration? cancelWindow,
    Object? phaseOverride = _absent,
    String? streetAddress,
    String? coverAsset,
    List<String>? photoAssets,
    List<String>? photoUrls,
    List<String>? photoPaths,
    String? verticalImagePath,
    String? verticalImageUrl,
    bool? houseAcceptsPayment,
    GroupEntryRules? entryRules,
  }) {
    return Group(
      id: id,
      cityId: cityId,
      cityName: cityName,
      houseId: houseId,
      houseName: houseName,
      neighborhood: neighborhood,
      roomId: roomId,
      roomName: roomName,
      roomTheme: roomTheme,
      roomCapacity: roomCapacity,
      roomMinimum: roomMinimum,
      durationMinutes: durationMinutes,
      difficulty: difficulty,
      slotId: slotId,
      startsAt: startsAt ?? this.startsAt,
      filledSpots: filledSpots ?? this.filledSpots,
      totalSpots: totalSpots ?? this.totalSpots,
      participants: participants ?? this.participants,
      priceCents: priceCents,
      gameType: gameType ?? this.gameType,
      note: note ?? this.note,
      cancelledAt: cancelledAt ?? this.cancelledAt,
      cancelReason: cancelReason ?? this.cancelReason,
      minimumSpots: minimumSpots ?? this.minimumSpots,
      confirmedAt: identical(confirmedAt, _absent)
          ? this.confirmedAt
          : confirmedAt as DateTime?,
      closesAt: identical(closesAt, _absent)
          ? this.closesAt
          : closesAt as DateTime?,
      cancelWindow: cancelWindow ?? this.cancelWindow,
      phaseOverride: identical(phaseOverride, _absent)
          ? this.phaseOverride
          : phaseOverride as GroupPhase?,
      streetAddress: streetAddress ?? this.streetAddress,
      coverAsset: coverAsset ?? this.coverAsset,
      photoAssets: photoAssets ?? this.photoAssets,
      photoUrls: photoUrls ?? this.photoUrls,
      photoPaths: photoPaths ?? this.photoPaths,
      verticalImagePath: verticalImagePath ?? this.verticalImagePath,
      verticalImageUrl: verticalImageUrl ?? this.verticalImageUrl,
      houseAcceptsPayment: houseAcceptsPayment ?? this.houseAcceptsPayment,
      entryRules: entryRules ?? this.entryRules,
    );
  }
}

/// Distinguishes "não passou o campo" de "passou nulo" no [Group.copyWith].
const _absent = Object();
