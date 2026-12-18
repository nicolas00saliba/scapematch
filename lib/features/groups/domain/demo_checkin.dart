import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dominio/dominio.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';

/// Id que a casa e o jogador usam no código de demonstração.
/// A conta, quando existe; senão a cadeira.
String checkinSeatId(Participant person) {
  final userId = person.userId;
  if (userId != null && userId.isNotEmpty) {
    return userId;
  }
  return person.id;
}

/// Token estável da demonstração. No modo real o banco sorteia outro.
String demoCheckinToken(String groupId, String seatId) {
  return sha256
      .convert(utf8.encode('escapematch-demo-checkin|$groupId|$seatId'))
      .toString();
}

String demoCheckinShortCode(String token) {
  final digest = sha256.convert(utf8.encode('escapematch-demo-short|$token'));
  final buffer = StringBuffer();
  for (var i = 0; i < 8; i++) {
    buffer.write(checkinShortAlphabet[digest.bytes[i] & 31]);
  }
  return buffer.toString();
}

class DemoSessionRecap {
  const DemoSessionRecap({
    this.elapsedSeconds,
    this.escaped,
    this.photo,
  });

  final int? elapsedSeconds;
  final bool? escaped;
  final Uint8List? photo;

  DemoSessionRecap copyWith({
    int? elapsedSeconds,
    bool? escaped,
    Uint8List? photo,
    bool keepPhoto = true,
  }) {
    return DemoSessionRecap(
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      escaped: escaped ?? this.escaped,
      photo: keepPhoto ? (photo ?? this.photo) : photo,
    );
  }
}

class DemoCheckinDecision {
  const DemoCheckinDecision({
    required this.status,
    this.playerName,
    this.markKey,
  });

  final CheckinRedeemStatus status;
  final String? playerName;

  /// `grupo|cadeira` quando o comparecimento ainda não estava marcado.
  final String? markKey;
}

/// Mesma ordem de [sessionCheckinBlock]. A frase pronta fica na tela.
DemoCheckinDecision decideDemoCheckin({
  required String houseId,
  required String rawCode,
  required Iterable<Group> groups,
  required DateTime now,
  required Set<String> checkedIn,
}) {
  final parsed = parseCheckinCode(rawCode);
  if (parsed == null) {
    return const DemoCheckinDecision(status: CheckinRedeemStatus.notFound);
  }
  for (final group in groups) {
    for (final person in group.participants) {
      final seatId = checkinSeatId(person);
      final token = demoCheckinToken(group.id, seatId);
      final shortCode = demoCheckinShortCode(token);
      final matches = parsed.token == token || parsed.shortCode == shortCode;
      if (!matches) {
        continue;
      }
      if (group.houseId != houseId) {
        return const DemoCheckinDecision(status: CheckinRedeemStatus.wrongHouse);
      }
      if (group.isCancelled) {
        return DemoCheckinDecision(
          status: CheckinRedeemStatus.cancelled,
          playerName: person.displayName,
        );
      }
      if (now.isBefore(group.startsAt)) {
        return DemoCheckinDecision(
          status: CheckinRedeemStatus.sessionNotStarted,
          playerName: person.displayName,
        );
      }
      if (!person.occupiesSeat) {
        return DemoCheckinDecision(
          status: CheckinRedeemStatus.notMember,
          playerName: person.displayName,
        );
      }
      if (person.refund != RefundStatus.none) {
        return DemoCheckinDecision(
          status: CheckinRedeemStatus.refunded,
          playerName: person.displayName,
        );
      }
      if (person.payment != PaymentStatus.paid) {
        return DemoCheckinDecision(
          status: CheckinRedeemStatus.unpaid,
          playerName: person.displayName,
        );
      }
      final key = '${group.id}|$seatId';
      if (checkedIn.contains(key)) {
        return DemoCheckinDecision(
          status: CheckinRedeemStatus.already,
          playerName: person.displayName,
        );
      }
      return DemoCheckinDecision(
        status: CheckinRedeemStatus.checkedIn,
        playerName: person.displayName,
        markKey: key,
      );
    }
  }
  return const DemoCheckinDecision(status: CheckinRedeemStatus.notFound);
}
