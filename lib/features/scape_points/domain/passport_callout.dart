import 'package:scapematch/features/scape_points/domain/passport_book.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';

/// "Faltam N salas para X pontos." Nulo com a flag desligada, sem próximo
/// marco, ou quando o marco já foi alcançado. Os números saem do caderno.
String? passportProgressLine(PassportBook book) {
  if (!book.enabled) return null;
  final rooms = book.nextRooms;
  final points = book.nextPoints;
  if (rooms == null || points == null || rooms <= book.distinctRooms) {
    return null;
  }
  final missing = rooms - book.distinctRooms;
  final reward = formatPoints(points);
  if (missing == 1) {
    return 'Falta 1 sala para $reward pontos.';
  }
  return 'Faltam $missing salas para $reward pontos.';
}
