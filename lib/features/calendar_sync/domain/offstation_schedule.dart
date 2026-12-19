import 'package:scapematch/core/time/region_time.dart';

/// Intervalo mínimo da Offstation. Chamadas mais apertadas podem
/// bloquear o IP no firewall deles.
const offstationMinIntervalMinutes = 15;

final _fantasyName = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');
final _pkAdventure = RegExp(r'^[1-9][0-9]{0,9}$');

/// Nome da casa é o slug da URL (`puzzle-room-curitiba`).
/// Código da sala é o `pkAdventure`.
String? validateOffstationLink({
  required String fantasyName,
  required String pkAdventure,
  required int intervalMinutes,
}) {
  final name = fantasyName.trim();
  final pk = pkAdventure.trim();
  if (name.length < 3 ||
      name.length > 80 ||
      !_fantasyName.hasMatch(name) ||
      !_pkAdventure.hasMatch(pk)) {
    return 'Informe o nome da casa na Offstation e o código da sala.';
  }
  if (intervalMinutes < offstationMinIntervalMinutes) {
    return 'A Offstation pede no mínimo 15 minutos entre buscas.';
  }
  return null;
}

/// `GC_marked` nulo não ocupa. Ocupado é bloqueado ou marcado.
bool offstationSlotIsBusy({required bool blocked, required bool gcMarked}) {
  return blocked || gcMarked;
}

class OffstationMonth {
  const OffstationMonth({required this.year, required this.month});

  final int year;
  final int month;
}

/// Meses civis de São Paulo que cruzam o horizonte, inclusive a virada.
List<OffstationMonth> offstationMonths(DateTime now, int horizonDays) {
  final window = _window(now, horizonDays);
  var year = window.from.year;
  var month = window.from.month;
  final out = <OffstationMonth>[];
  for (var step = 0; step < 14; step++) {
    out.add(OffstationMonth(year: year, month: month));
    if (year == window.to.year && month == window.to.month) break;
    month += 1;
    if (month == 13) {
      month = 1;
      year += 1;
    }
  }
  return out;
}

/// `date` é `AAAA-MM-DD` e `time` é `HH:mm`, no fuso da casa.
DateTime? offstationSlotStart(String date, String time) {
  final day = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(date.trim());
  final clock = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(time.trim());
  if (day == null || clock == null) return null;
  final year = int.parse(day.group(1)!);
  final month = int.parse(day.group(2)!);
  final dayNum = int.parse(day.group(3)!);
  final hour = int.parse(clock.group(1)!);
  final minute = int.parse(clock.group(2)!);
  if (month < 1 || month > 12 || hour > 23 || minute > 59) return null;
  final probe = DateTime.utc(year, month, dayNum);
  if (probe.year != year || probe.month != month || probe.day != dayNum) {
    return null;
  }
  return RegionTime.current.toUtcInstant(
    DateTime(year, month, dayNum, hour, minute),
  );
}

class OffstationActivity {
  const OffstationActivity({required this.pk, required this.title});

  final String pk;
  final String title;
}

/// Atividades da casa cujo código ainda não está numa sala ligada.
/// Não cria sala.
List<OffstationActivity> offstationUnmapped(
  Iterable<OffstationActivity> activities,
  Iterable<String> mappedPks,
) {
  final mapped = mappedPks.toSet();
  return [
    for (final activity in activities)
      if (!mapped.contains(activity.pk)) activity,
  ];
}

({DateTime from, DateTime to}) _window(DateTime now, int horizonDays) {
  final clock = RegionTime.current;
  final start = clock.calendarDay(
    now.toUtc().subtract(const Duration(days: 1)),
  );
  final end = clock.calendarDay(now.toUtc().add(Duration(days: horizonDays)));
  return (from: start, to: end);
}
