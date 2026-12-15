import 'package:scapematch/features/calendar_sync/domain/ics_event.dart';

/// Lê um calendário iCal/ICS e devolve os intervalos ocupados.
///
/// Cobre o que as agendas das casas realmente exportam: evento com fim ou
/// duração, fuso de São Paulo e UTC, dia inteiro, recorrência diária,
/// semanal e mensal simples, e EXDATE. O texto do evento (nome do cliente)
/// é descartado.
IcsParseResult parseIcsEvents(String source, IcsParseOptions options) {
  final windowStart = options.now.toUtc().subtract(const Duration(days: 1));
  final windowEnd = options.now.toUtc().add(
    Duration(days: options.horizonDays),
  );
  final unfolded = _unfold(source);
  final parsed = <_ParsedEvent>[];
  final buffer = <String>[];
  var inside = false;
  var skippedUnknownZone = 0;

  for (final rawLine in unfolded.split('\n')) {
    final line = rawLine.trimRight();
    if (line == 'BEGIN:VEVENT') {
      inside = true;
      buffer.clear();
      continue;
    }
    if (line == 'END:VEVENT' && inside) {
      final event = _parseEvent(buffer);
      inside = false;
      buffer.clear();
      if (event == null) {
        skippedUnknownZone++;
        continue;
      }
      if (event.cancelled || event.transparent) continue;
      // O feed de saída usa UID …@escapematch.com.br. Se a casa assina
      // esse feed na mesma agenda que cola aqui, a reserva voltaria como
      // ocupada e sumiria da vitrine.
      if (_isOwnFeedUid(event.baseUid)) continue;
      parsed.add(event);
      continue;
    }
    if (inside && line.isNotEmpty) buffer.add(line);
  }

  final overrides = <String, List<_Occurrence>>{};
  final occurrences = <_Occurrence>[];
  for (final event in parsed) {
    if (event.recurrenceId != null) {
      overrides
          .putIfAbsent(event.baseUid, () => [])
          .add(
            _Occurrence(
              uid: event.baseUid,
              start: event.startUtc,
              end: event.endUtc,
              allDay: event.allDay,
              replaces: event.recurrenceId,
            ),
          );
      continue;
    }
    occurrences.addAll(event.expand(windowStart, windowEnd));
  }

  final replaced = <String>{};
  for (final list in overrides.values) {
    for (final item in list) {
      if (item.replaces != null) {
        replaced.add('${item.uid}|${item.replaces!.toIso8601String()}');
      }
    }
  }

  final events = <IcsEvent>[];
  final seen = <String>{};
  void add(_Occurrence item) {
    if (item.allDay && !options.includeAllDay) return;
    if (!item.start.isBefore(windowEnd) || !item.end.isAfter(windowStart)) {
      return;
    }
    if (!item.end.isAfter(item.start)) return;
    final key = '${item.uid}|${item.start.toIso8601String()}';
    if (replaced.contains(key) || !seen.add(key)) return;
    events.add(
      IcsEvent(
        uid: key,
        startsAt: item.start,
        endsAt: item.end,
        allDay: item.allDay,
      ),
    );
  }

  for (final item in occurrences) {
    add(item);
  }
  for (final list in overrides.values) {
    for (final item in list) {
      add(item);
    }
  }
  events.sort((a, b) => a.startsAt.compareTo(b.startsAt));
  if (events.length > options.maxEvents) {
    return IcsParseResult(
      events: events.sublist(0, options.maxEvents),
      skippedUnknownZone: skippedUnknownZone,
    );
  }
  return IcsParseResult(events: events, skippedUnknownZone: skippedUnknownZone);
}

bool _isOwnFeedUid(String uid) {
  return uid.toLowerCase().endsWith('@escapematch.com.br');
}

String _unfold(String source) {
  final normalized = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final buffer = StringBuffer();
  for (final line in normalized.split('\n')) {
    if ((line.startsWith(' ') || line.startsWith('\t')) && buffer.isNotEmpty) {
      buffer.write(line.substring(1));
    } else {
      if (buffer.isNotEmpty) buffer.write('\n');
      buffer.write(line);
    }
  }
  return buffer.toString();
}

class _Occurrence {
  const _Occurrence({
    required this.uid,
    required this.start,
    required this.end,
    required this.allDay,
    this.replaces,
  });

  final String uid;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final DateTime? replaces;
}

class _ParsedEvent {
  _ParsedEvent({
    required this.baseUid,
    required this.startWall,
    required this.endWall,
    required this.offset,
    required this.allDay,
    required this.cancelled,
    required this.transparent,
    required this.rule,
    required this.exdates,
    required this.recurrenceId,
  });

  final String baseUid;
  final DateTime startWall;
  final DateTime endWall;
  final Duration offset;
  final bool allDay;
  final bool cancelled;
  final bool transparent;
  final _Rule? rule;
  final Set<DateTime> exdates;
  final DateTime? recurrenceId;

  DateTime get startUtc => _toUtc(startWall, offset);
  DateTime get endUtc => _toUtc(endWall, offset);

  List<_Occurrence> expand(DateTime windowStart, DateTime windowEnd) {
    final duration = endWall.difference(startWall);
    if (!duration.isNegative && duration != Duration.zero && rule == null) {
      if (exdates.contains(startUtc)) return const [];
      return [
        _Occurrence(uid: baseUid, start: startUtc, end: endUtc, allDay: allDay),
      ];
    }
    if (rule == null) return const [];
    final out = <_Occurrence>[];
    var produced = 0;
    var steps = 0;
    var cursor = startWall;
    final hardStop = windowEnd.add(const Duration(days: 2));
    while (steps < 4000 && produced < 2000) {
      steps++;
      final utc = _toUtc(cursor, offset);
      if (!utc.isBefore(hardStop) && cursor.isAfter(startWall)) break;
      if (rule!.until != null && utc.isAfter(rule!.until!)) break;
      if (rule!.matches(startWall, cursor)) {
        if (!exdates.contains(utc)) {
          if (rule!.count != null && produced >= rule!.count!) break;
          produced++;
          final end = _toUtc(cursor.add(duration), offset);
          if (end.isAfter(windowStart) && utc.isBefore(windowEnd)) {
            out.add(
              _Occurrence(uid: baseUid, start: utc, end: end, allDay: allDay),
            );
          }
        }
      }
      final next = rule!.advance(cursor);
      if (!next.isAfter(cursor)) break;
      cursor = next;
    }
    return out;
  }
}

class _Rule {
  const _Rule({
    required this.freq,
    required this.interval,
    required this.count,
    required this.until,
    required this.byday,
  });

  final String freq;
  final int interval;
  final int? count;
  final DateTime? until;
  final Set<int> byday;

  bool matches(DateTime start, DateTime cursor) {
    if (cursor.isBefore(start)) return false;
    if (freq == 'DAILY') {
      final days = cursor.difference(start).inDays;
      return days >= 0 && days % interval == 0;
    }
    if (freq == 'WEEKLY') {
      final days = _DateTime.weekdayOf(cursor);
      if (byday.isNotEmpty && !byday.contains(days)) return false;
      if (byday.isEmpty && days != _DateTime.weekdayOf(start)) return false;
      final weeks = _weekIndex(start, cursor);
      return weeks >= 0 && weeks % interval == 0;
    }
    if (freq == 'MONTHLY') {
      if (cursor.day != start.day) return false;
      final months =
          (cursor.year - start.year) * 12 + cursor.month - start.month;
      return months >= 0 && months % interval == 0;
    }
    return false;
  }

  DateTime advance(DateTime cursor) {
    if (freq == 'WEEKLY' && byday.isNotEmpty) {
      return cursor.add(const Duration(days: 1));
    }
    if (freq == 'DAILY') return cursor.add(Duration(days: interval));
    if (freq == 'WEEKLY') return cursor.add(Duration(days: 7 * interval));
    if (freq == 'MONTHLY') return _addMonths(cursor, interval);
    return cursor.add(const Duration(days: 1));
  }
}

int _weekIndex(DateTime start, DateTime cursor) {
  final startMonday = start.subtract(
    Duration(days: _DateTime.weekdayOf(start) - 1),
  );
  final cursorMonday = cursor.subtract(
    Duration(days: _DateTime.weekdayOf(cursor) - 1),
  );
  return cursorMonday.difference(startMonday).inDays ~/ 7;
}

DateTime _addMonths(DateTime value, int months) {
  final monthIndex = value.month - 1 + months;
  final year = value.year + monthIndex ~/ 12;
  final month = monthIndex % 12 + 1;
  final day = value.day;
  final last = DateTime.utc(year, month + 1, 0).day;
  return DateTime.utc(
    year,
    month,
    day > last ? last : day,
    value.hour,
    value.minute,
    value.second,
  );
}

/// Atalho para o dia da semana de um DateTime UTC que guarda hora de parede.
class _DateTime {
  static int weekdayOf(DateTime value) => value.weekday;
}

_ParsedEvent? _parseEvent(List<String> lines) {
  final props = <String, List<_Property>>{};
  for (final line in lines) {
    final property = _property(line);
    if (property == null) continue;
    props.putIfAbsent(property.name, () => []).add(property);
  }
  final uid = props['UID']?.first.value.trim() ?? '';
  if (uid.isEmpty) return null;
  final status = (props['STATUS']?.first.value ?? '').toUpperCase();
  final transp = (props['TRANSP']?.first.value ?? '').toUpperCase();
  final start = _readStamp(props['DTSTART']?.first);
  if (start == null) return null;
  final endProp = props['DTEND']?.first;
  final duration = _readDuration(props['DURATION']?.first.value);
  final _Stamp end;
  if (endProp != null) {
    final parsed = _readStamp(endProp);
    if (parsed == null || parsed.offset != start.offset) return null;
    end = parsed;
  } else if (duration != null) {
    end = _Stamp(
      wall: start.wall.add(duration),
      offset: start.offset,
      allDay: start.allDay,
    );
  } else if (start.allDay) {
    end = _Stamp(
      wall: start.wall.add(const Duration(days: 1)),
      offset: start.offset,
      allDay: true,
    );
  } else {
    return null;
  }
  if (!end.wall.isAfter(start.wall)) return null;

  final rule = _readRule(props['RRULE']?.first.value, start.offset);
  final exdates = <DateTime>{};
  for (final property in props['EXDATE'] ?? const <_Property>[]) {
    for (final piece in property.value.split(',')) {
      final stamp = _readStamp(
        _Property('EXDATE', property.params, piece.trim()),
      );
      if (stamp != null) exdates.add(_toUtc(stamp.wall, stamp.offset));
    }
  }
  DateTime? recurrenceId;
  final recurrence = props['RECURRENCE-ID']?.first;
  if (recurrence != null) {
    final stamp = _readStamp(recurrence);
    if (stamp == null) return null;
    recurrenceId = _toUtc(stamp.wall, stamp.offset);
  }
  return _ParsedEvent(
    baseUid: uid,
    startWall: start.wall,
    endWall: end.wall,
    offset: start.offset,
    allDay: start.allDay,
    cancelled: status == 'CANCELLED',
    transparent: transp == 'TRANSPARENT',
    rule: rule,
    exdates: exdates,
    recurrenceId: recurrenceId,
  );
}

class _Property {
  const _Property(this.name, this.params, this.value);

  final String name;
  final Map<String, String> params;
  final String value;
}

_Property? _property(String line) {
  var quoted = false;
  var colon = -1;
  for (var i = 0; i < line.length; i++) {
    final char = line[i];
    if (char == '"') quoted = !quoted;
    if (char == ':' && !quoted) {
      colon = i;
      break;
    }
  }
  if (colon <= 0) return null;
  final left = line.substring(0, colon);
  final value = _unescape(line.substring(colon + 1));
  final bits = <String>[];
  final current = StringBuffer();
  quoted = false;
  for (final char in left.split('')) {
    if (char == '"') quoted = !quoted;
    if (char == ';' && !quoted) {
      bits.add(current.toString());
      current.clear();
    } else {
      current.write(char);
    }
  }
  bits.add(current.toString());
  if (bits.isEmpty || bits.first.isEmpty) return null;
  final params = <String, String>{};
  for (final bit in bits.skip(1)) {
    final eq = bit.indexOf('=');
    if (eq <= 0) continue;
    final key = bit.substring(0, eq).toUpperCase();
    var param = bit.substring(eq + 1).trim();
    if (param.length >= 2 && param.startsWith('"') && param.endsWith('"')) {
      param = param.substring(1, param.length - 1);
    }
    params[key] = param;
  }
  return _Property(bits.first.toUpperCase(), params, value);
}

String _unescape(String value) {
  final buffer = StringBuffer();
  for (var i = 0; i < value.length; i++) {
    if (value[i] == '\\' && i + 1 < value.length) {
      final next = value[i + 1];
      if (next == 'n' || next == 'N') {
        buffer.write('\n');
      } else {
        buffer.write(next);
      }
      i++;
    } else {
      buffer.write(value[i]);
    }
  }
  return buffer.toString();
}

class _Stamp {
  const _Stamp({
    required this.wall,
    required this.offset,
    required this.allDay,
  });

  final DateTime wall;
  final Duration offset;
  final bool allDay;
}

const _zoneOffsets = <String, Duration>{
  'AMERICA/SAO_PAULO': Duration(hours: -3),
  'AMERICA/FORTALEZA': Duration(hours: -3),
  'AMERICA/RECIFE': Duration(hours: -3),
  'AMERICA/BAHIA': Duration(hours: -3),
  'AMERICA/BELEM': Duration(hours: -3),
  'AMERICA/MACEIO': Duration(hours: -3),
  'AMERICA/ARAGUAINA': Duration(hours: -3),
  'AMERICA/SANTAREM': Duration(hours: -3),
  'AMERICA/MANAUS': Duration(hours: -4),
  'AMERICA/CUIABA': Duration(hours: -4),
  'AMERICA/CAMPO_GRANDE': Duration(hours: -4),
  'AMERICA/PORTO_VELHO': Duration(hours: -4),
  'AMERICA/BOA_VISTA': Duration(hours: -4),
  'AMERICA/RIO_BRANCO': Duration(hours: -5),
  'AMERICA/EIRUNEPE': Duration(hours: -5),
  'AMERICA/NORONHA': Duration(hours: -2),
  'UTC': Duration.zero,
  'ETC/UTC': Duration.zero,
};

_Stamp? _readStamp(_Property? property) {
  if (property == null) return null;
  final raw = property.value.trim();
  final match = RegExp(r'^(\d{8})(T(\d{6})Z?)?$').firstMatch(raw);
  if (match == null) return null;
  final day = match.group(1)!;
  final year = int.parse(day.substring(0, 4));
  final month = int.parse(day.substring(4, 6));
  final date = int.parse(day.substring(6, 8));
  final clock = match.group(3);
  final allDay =
      clock == null || property.params['VALUE']?.toUpperCase() == 'DATE';
  final hour = clock == null ? 0 : int.parse(clock.substring(0, 2));
  final minute = clock == null ? 0 : int.parse(clock.substring(2, 4));
  final second = clock == null ? 0 : int.parse(clock.substring(4, 6));
  if (month < 1 || month > 12 || date < 1 || date > 31 || hour > 23) {
    return null;
  }
  final wall = DateTime.utc(year, month, date, hour, minute, second);
  if (raw.endsWith('Z') && clock != null) {
    return _Stamp(wall: wall, offset: Duration.zero, allDay: false);
  }
  final zone = property.params['TZID']?.toUpperCase();
  if (zone == null || zone.isEmpty) {
    return _Stamp(
      wall: wall,
      offset: const Duration(hours: -3),
      allDay: allDay && clock == null,
    );
  }
  final offset = _zoneOffsets[zone];
  if (offset == null) return null;
  return _Stamp(wall: wall, offset: offset, allDay: allDay && clock == null);
}

Duration? _readDuration(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  final match = RegExp(
    r'^([+-])?P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
  ).firstMatch(raw.trim().toUpperCase());
  if (match == null) return null;
  var duration = Duration(
    days: int.parse(match.group(2) ?? '0'),
    hours: int.parse(match.group(3) ?? '0'),
    minutes: int.parse(match.group(4) ?? '0'),
    seconds: int.parse(match.group(5) ?? '0'),
  );
  if (match.group(1) == '-') duration = -duration;
  if (duration == Duration.zero) return null;
  return duration;
}

_Rule? _readRule(String? raw, Duration offset) {
  if (raw == null || raw.isEmpty) return null;
  final parts = <String, String>{};
  for (final bit in raw.split(';')) {
    final eq = bit.indexOf('=');
    if (eq <= 0) continue;
    parts[bit.substring(0, eq).toUpperCase()] = bit.substring(eq + 1);
  }
  final freq = (parts['FREQ'] ?? '').toUpperCase();
  if (freq != 'DAILY' && freq != 'WEEKLY' && freq != 'MONTHLY') return null;
  final interval = int.tryParse(parts['INTERVAL'] ?? '1') ?? 1;
  if (interval < 1) return null;
  final count = int.tryParse(parts['COUNT'] ?? '');
  DateTime? until;
  final untilRaw = parts['UNTIL'];
  if (untilRaw != null && untilRaw.isNotEmpty) {
    final stamp = _readStamp(_Property('UNTIL', const {}, untilRaw));
    if (stamp == null) return null;
    until = _toUtc(stamp.wall, stamp.offset);
  }
  final byday = <int>{};
  final days = parts['BYDAY'];
  if (days != null && days.isNotEmpty) {
    const names = {
      'MO': 1,
      'TU': 2,
      'WE': 3,
      'TH': 4,
      'FR': 5,
      'SA': 6,
      'SU': 7,
    };
    for (final token in days.split(',')) {
      final name = token.trim().toUpperCase();
      if (RegExp(r'\d').hasMatch(name)) return null;
      final weekday = names[name];
      if (weekday == null) return null;
      byday.add(weekday);
    }
  }
  return _Rule(
    freq: freq,
    interval: interval,
    count: count,
    until: until,
    byday: byday,
  );
}

DateTime _toUtc(DateTime wall, Duration offset) {
  return wall.subtract(offset);
}
