import 'package:scapematch/core/time/region_time.dart';

/// A coleção pública `slots` da agenda em Firebase.
///
/// Documento ocupado: a casa bloqueou o horário (`blocked`) ou há reserva
/// (`bookingId`). Horário sem os dois não tira a grade. O id interno da
/// reserva não entra no EscapeMatch.
bool elementarSlotIsBusy({required bool blocked, required bool hasBooking}) {
  return blocked || hasBooking;
}

/// `date` é `AAAA-MM-DD` e `time` é `HH:mm`, no fuso da casa.
/// Nulo quando o texto não é um horário.
DateTime? elementarSlotStart(String date, String time) {
  final day = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(date.trim());
  final clock = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(time.trim());
  if (day == null || clock == null) return null;
  final year = int.parse(day.group(1)!);
  final month = int.parse(day.group(2)!);
  final dayNum = int.parse(day.group(3)!);
  final hour = int.parse(clock.group(1)!);
  final minute = int.parse(clock.group(2)!);
  if (month < 1 || month > 12 || dayNum < 1 || dayNum > 31) return null;
  if (hour > 23 || minute > 59) return null;
  return RegionTime.current.toUtcInstant(
    DateTime(year, month, dayNum, hour, minute),
  );
}
