import 'package:dominio/dominio.dart' as dominio;
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/participant.dart';

/// Product rules that do not depend on Flutter or on where data is stored.
///
/// Screens and repositories both call these functions. When the fake data
/// source is replaced, the rules stay here and do not need to be rewritten.
///
/// Provisional product choices (free join, the almost-full limit, one group
/// per room and time, the refund window) are recorded in `docs/DECISOES.md`.
class GroupRules {
  const GroupRules._();

  /// "Quase cheios" means the group can still be joined and only a few
  /// seats are left. Change this constant to retune the filter.
  /// A full group is excluded: the filter is for people who can still enter.
  static const almostFullMaxOpenSeats = 2;

  /// The creator is already seated, so the form must ask for at least one
  /// more person. A group of one is not a group.
  static const minExtraSpots = 1;

  /// Creator plus at least one other person.
  static const minGroupSize = minExtraSpots + 1;

  /// Leaving at least this long before the start refunds the simulated
  /// payment. Exactly this duration still refunds. Less than this does not.
  /// The organizer cancelling or removing someone always refunds, and that
  /// path does not read this constant.
  static const refundDeadline = Duration(hours: 2);

  /// O host exclui o grupo até este prazo antes do início.
  static const deleteLead = Duration(hours: 2);

  /// Creator note stored on the group. Longer text is rejected.
  static const maxNoteLength = 280;

  static int openSeats({required int filledSpots, required int totalSpots}) {
    return totalSpots - filledSpots;
  }

  static bool canJoin({required int filledSpots, required int totalSpots}) {
    return filledSpots < totalSpots;
  }

  /// Nome do convidado, já sem espaços sobrando. Nulo quando não serve.
  static const maxGuestNameLength = 80;

  static String? guestName(String raw) {
    final name = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty || name.runes.length > maxGuestNameLength) {
      return null;
    }
    if (name.runes.any((rune) => rune < 0x20 || rune == 0x7f)) {
      return null;
    }
    return name;
  }

  /// Cabe mais um convidado. Vaga paga ou reservada ocupa lugar, e o
  /// convidado também ocupa assim que entra, mesmo antes do pagamento.
  /// Quem tem conta e ainda não pagou não entra nesta conta: é a mesma
  /// regra de [canJoin] para integrantes.
  static bool guestSeatOpen({
    required int totalSpots,
    required Iterable<Participant> people,
    int waitlistOffers = 0,
  }) {
    var holding = 0;
    for (final person in people) {
      if (!person.occupiesSeat) continue;
      final paid =
          person.payment == PaymentStatus.paid ||
          person.payment == PaymentStatus.reserved;
      if (paid || person.isGuest) holding++;
    }
    return holding + waitlistOffers < totalSpots;
  }

  static bool isAlmostFull({
    required int filledSpots,
    required int totalSpots,
  }) {
    final open = openSeats(filledSpots: filledSpots, totalSpots: totalSpots);
    return open >= 1 && open <= almostFullMaxOpenSeats;
  }

  /// Extra seats the creator may ask for once a room is known.
  ///
  /// The creator already occupies one seat, so the ceiling is
  /// `roomCapacity - 1`. Null means no room has been chosen yet: the form
  /// must not invent a fixed ceiling such as 12.
  static int? maxExtraSpots({required int? roomCapacity}) {
    if (roomCapacity == null) {
      return null;
    }
    return roomCapacity - 1;
  }

  /// Pulls [value] into the allowed range.
  ///
  /// The floor is [minExtraSpots]. The ceiling is [maxExtraSpots] when a
  /// room is known. Without a room, only the floor applies.
  static int clampExtraSpots(
    int value, {
    int? roomCapacity,
    int minimumPlayers = minGroupSize,
  }) {
    final floor = minimumExtraSpots(minimumPlayers: minimumPlayers);
    var spots = value < floor ? floor : value;
    final max = maxExtraSpots(roomCapacity: roomCapacity);
    if (max != null && max >= floor && spots > max) {
      spots = max;
    }
    return spots;
  }

  /// [extraSpots] is how many people the creator is still looking for.
  /// The creator already takes one seat, so creator + extraSpots must fit
  /// in the room.
  /// Vagas além do criador para o grupo caber no mínimo da sala.
  static int minimumExtraSpots({int minimumPlayers = minGroupSize}) {
    final needed = minimumPlayers - 1;
    if (needed < minExtraSpots) {
      return minExtraSpots;
    }
    return needed;
  }

  /// Mínimo e máximo do host, os dois dentro da faixa da sala.
  static GroupSizeValidation validatePlayerBand({
    required int minimumPlayers,
    required int maximumPlayers,
    required int roomMinimum,
    required int roomCapacity,
  }) {
    if (minimumPlayers < minGroupSize || maximumPlayers < minGroupSize) {
      return GroupSizeValidation.belowMinimum;
    }
    if (minimumPlayers > maximumPlayers) {
      return GroupSizeValidation.belowMinimum;
    }
    if (minimumPlayers < roomMinimum || maximumPlayers < roomMinimum) {
      return GroupSizeValidation.belowRoomMinimum;
    }
    if (minimumPlayers > roomCapacity || maximumPlayers > roomCapacity) {
      return GroupSizeValidation.exceedsRoomCapacity;
    }
    return GroupSizeValidation.valid;
  }

  static GroupSizeValidation validateGroupSize({
    required int extraSpots,
    required int roomCapacity,
    int minimumPlayers = minGroupSize,
  }) {
    if (extraSpots < minExtraSpots) {
      return GroupSizeValidation.belowMinimum;
    }
    if (1 + extraSpots < minimumPlayers) {
      return GroupSizeValidation.belowRoomMinimum;
    }
    if (1 + extraSpots > roomCapacity) {
      return GroupSizeValidation.exceedsRoomCapacity;
    }
    return GroupSizeValidation.valid;
  }

  /// Two groups cannot book the same room at the same start time.
  ///
  /// A different room at that time is fine. The same room at another time
  /// is fine. The comparison is the clock time, not the slot id, so two
  /// slot records that share a start still conflict.
  static bool roomAndTimeTaken({
    required String roomId,
    required DateTime startsAt,
    required Iterable<({String roomId, DateTime startsAt})> existing,
  }) {
    for (final session in existing) {
      // == also compares isUtc, so the same instant stored as UTC and as
      // local would look free. The room is taken when the moments match.
      if (session.roomId == roomId &&
          session.startsAt.isAtSameMomentAs(startsAt)) {
        return true;
      }
    }
    return false;
  }

  /// True once [now] is the start instant or later.
  static bool hasStarted({required DateTime startsAt, required DateTime now}) {
    return !now.isBefore(startsAt);
  }

  /// True once [now] is the end instant or later.
  static bool canDeleteGroup({
    required DateTime startsAt,
    required DateTime now,
    Duration? window,
  }) {
    return dominio.canDeleteGroup(
      startsAt: startsAt,
      now: now,
      lead: window ?? deleteLead,
    );
  }

  static bool canCloseWithFewer({
    required int seated,
    required int roomMinimum,
    required int planned,
  }) {
    return dominio.canCloseWithFewer(
      seated: seated,
      roomMinimum: roomMinimum,
      planned: planned,
    );
  }

  static bool hasEnded({required DateTime endsAt, required DateTime now}) {
    return !now.isBefore(endsAt);
  }

  /// Volunteer cancellation refunds when the session is at least
  /// [refundDeadline] away. Exactly [refundDeadline] refunds. A session
  /// that starts in less than that, or that already started, does not.
  static bool refundsOnParticipantCancel({
    required DateTime startsAt,
    required DateTime now,
    Duration? window,
  }) {
    return startsAt.difference(now) >= (window ?? refundDeadline);
  }

  static RefundOutcome refundForParticipantCancel({
    required DateTime startsAt,
    required DateTime now,
    Duration? window,
  }) {
    if (refundsOnParticipantCancel(
      startsAt: startsAt,
      now: now,
      window: window,
    )) {
      return const RefundOutcome(
        status: RefundStatus.refunded,
        reason: RefundReason.cancelledInTime,
      );
    }
    return const RefundOutcome(
      status: RefundStatus.denied,
      reason: RefundReason.cancelledTooLate,
    );
  }

  /// 24 h antes do início, quando o grupo nasce com essa folga.
  static const closeLead = Duration(hours: 24);

  /// 1 h antes do início, quando falta menos de [closeLead] para a sessão.
  static const shortCloseLead = Duration(hours: 1);

  /// Lembrete "em até 24 h". O piso é [reminder2h], não a janela de reembolso.
  static const reminder24h = Duration(hours: 24);

  /// Lembrete "em até 2 h".
  static const reminder2h = Duration(hours: 2);

  /// Prazo para atingir o mínimo. Nunca fica no passado.
  ///
  /// Com mais de 24 h de antecedência, o prazo é 24 h antes. Com mais de
  /// 1 h e até 24 h, é 1 h antes. Com 1 h ou menos, o prazo é o início:
  /// a reserva entra assim mesmo e o grupo não nasce já cancelado.
  static DateTime closeDeadline({
    required DateTime startsAt,
    required DateTime now,
  }) {
    final dayBefore = startsAt.subtract(closeLead);
    if (dayBefore.isAfter(now)) {
      return dayBefore;
    }
    final hourBefore = startsAt.subtract(shortCloseLead);
    if (hourBefore.isAfter(now)) {
      return hourBefore;
    }
    return startsAt;
  }

  /// A sessão ainda não começou e falta no máximo [shortCloseLead].
  ///
  /// Exatamente 1 h também entra. Não bloqueia mais a reserva: o horário
  /// aparece em vermelho e o cancelamento do jogador não reembolsa,
  /// porque já está dentro da janela de 2 h.
  static bool tooCloseToCreate({
    required DateTime startsAt,
    required DateTime now,
  }) {
    if (!now.isBefore(startsAt)) {
      return false;
    }
    return startsAt.difference(now) <= shortCloseLead;
  }

  /// O prazo passou e o mínimo não foi atingido. O portal da casa não entra aqui.
  ///
  /// Depois do início a sessão não vira "não fechou": o prazo já ficou para
  /// trás e quem abre o grupo vê que ele começou.
  static bool missedMinimum({
    required bool alreadyCancelled,
    required bool portalOwned,
    required int filledSpots,
    required int minimumSpots,
    bool alreadyConfirmed = false,
    required DateTime closesAt,
    required DateTime startsAt,
    required DateTime now,
  }) {
    if (alreadyCancelled || portalOwned || alreadyConfirmed) {
      return false;
    }
    // Sessão já começada não vira "não fechou": ela só não aceita mais gente.
    if (!now.isBefore(startsAt)) {
      return false;
    }
    return !now.isBefore(closesAt) && filledSpots < minimumSpots;
  }

  static const noShowWindow = Duration(days: 60);
  static const noShowLimit = 3;
  static const noShowRestriction = Duration(days: 30);
  static const waitlistAcceptWindow = Duration(hours: 2);
  static const paymentReminderWindow = Duration(hours: 6);

  static List<DateTime> noShowsInWindow(List<DateTime> dates, DateTime now) {
    final start = now.subtract(noShowWindow);
    return [
      for (final date in dates)
        if (!date.isBefore(start) && !date.isAfter(now)) date,
    ]..sort();
  }

  /// Três faltas na janela travam novas entradas por [noShowRestriction]
  /// a partir da falta mais recente.
  static bool joinRestricted(List<DateTime> dates, DateTime now) {
    final recent = noShowsInWindow(dates, now);
    if (recent.length < noShowLimit) {
      return false;
    }
    return now.isBefore(recent.last.add(noShowRestriction));
  }

  static bool isAdult({required DateTime birthDate, required DateTime now}) {
    return _reachedAge(birthDate: birthDate, now: now, years: 18);
  }

  /// Idade mínima para criar conta e entrar em grupo.
  static const minimumAccountAge = 13;

  static bool meetsMinimumAge({
    required DateTime birthDate,
    required DateTime now,
  }) {
    return _reachedAge(
      birthDate: birthDate,
      now: now,
      years: minimumAccountAge,
    );
  }

  /// De 13 a 17 anos a conta precisa do responsável legal.
  static bool needsGuardian({
    required DateTime birthDate,
    required DateTime now,
  }) {
    return meetsMinimumAge(birthDate: birthDate, now: now) &&
        !isAdult(birthDate: birthDate, now: now);
  }

  static bool _reachedAge({
    required DateTime birthDate,
    required DateTime now,
    required int years,
  }) {
    final reached = DateTime(
      birthDate.year + years,
      birthDate.month,
      birthDate.day,
    );
    return !now.isBefore(reached);
  }

  /// The organizer cancelled the event or removed the person. The simulated
  /// payment is returned in full even inside [refundDeadline].
  static RefundOutcome refundForOrganizer(RefundReason reason) {
    return RefundOutcome(status: RefundStatus.refunded, reason: reason);
  }

  /// Half-open intervals: a session that ends at the next session's start
  /// does not overlap it.
  static bool sessionsOverlap({
    required DateTime startA,
    required Duration durationA,
    required DateTime startB,
    required Duration durationB,
  }) {
    final endA = startA.add(durationA);
    final endB = startB.add(durationB);
    return startA.isBefore(endB) && startB.isBefore(endA);
  }

  /// Smallest group size the creator may save.
  ///
  /// It cannot drop below the people already seated, and it cannot drop
  /// below [minGroupSize] while the creator is still looking for someone.
  static int minimumTotalSpots({required int occupiedSpots}) {
    if (occupiedSpots < minGroupSize) {
      return minGroupSize;
    }
    return occupiedSpots;
  }

  static TotalSpotsValidation validateTotalSpots({
    required int totalSpots,
    required int occupiedSpots,
    required int roomCapacity,
    int minimumPlayers = minGroupSize,
  }) {
    if (totalSpots > roomCapacity) {
      return TotalSpotsValidation.exceedsRoomCapacity;
    }
    if (totalSpots < occupiedSpots) {
      return TotalSpotsValidation.belowOccupancy;
    }
    if (totalSpots < minGroupSize) {
      return TotalSpotsValidation.belowMinimum;
    }
    if (totalSpots < minimumPlayers) {
      return TotalSpotsValidation.belowRoomMinimum;
    }
    return TotalSpotsValidation.valid;
  }

  static String normalizeNote(String value) => value.trim();

  static bool noteTooLong(String value) =>
      normalizeNote(value).length > maxNoteLength;

  /// Where one membership appears in Meus grupos.
  ///
  /// Upcoming: the person still has a seat, the group is not cancelled,
  /// and the session has not ended (a session in progress stays here).
  /// Past: the session ended and the group was not cancelled.
  /// Cancelled: the organizer deleted the group, or the person left or
  /// was removed. A cancelled group stays here even if the session later
  /// ends.
  static GroupListBucket bucketForMember({
    required bool groupCancelled,
    required bool memberActive,
    required DateTime endsAt,
    required DateTime now,
  }) {
    if (groupCancelled || !memberActive) {
      return GroupListBucket.cancelled;
    }
    if (hasEnded(endsAt: endsAt, now: now)) {
      return GroupListBucket.past;
    }
    return GroupListBucket.upcoming;
  }

  /// Upcoming membership: the group is still on, the person still has a
  /// seat, and the session has not ended.
  static bool isUpcomingForMember({
    required bool groupCancelled,
    required bool memberActive,
    required DateTime endsAt,
    required DateTime now,
  }) {
    return bucketForMember(
          groupCancelled: groupCancelled,
          memberActive: memberActive,
          endsAt: endsAt,
          now: now,
        ) ==
        GroupListBucket.upcoming;
  }
}

enum GroupListBucket { upcoming, past, cancelled }

enum GroupSizeValidation {
  valid,
  belowMinimum,
  belowRoomMinimum,
  exceedsRoomCapacity,
}

enum TotalSpotsValidation {
  valid,
  belowMinimum,
  belowRoomMinimum,
  belowOccupancy,
  exceedsRoomCapacity,
}
