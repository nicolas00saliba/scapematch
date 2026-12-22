/// O que a casa vê de uma sala, sem o endereço secreto.
class RoomCalendarLink {
  const RoomCalendarLink({
    required this.id,
    required this.roomId,
    required this.provider,
    required this.enabled,
    required this.intervalMinutes,
    required this.importAllDay,
    required this.horizonDays,
    required this.hasSecret,
    required this.hasExport,
    required this.busyCount,
    required this.groupOverlapCount,
    this.lastSyncedAt,
    this.lastError,
    this.exportUrl,
    this.publicConfig = const {},
    this.upcoming = const [],
  });

  final String id;
  final String roomId;
  final String provider;
  final bool enabled;
  final int intervalMinutes;
  final bool importAllDay;
  final int horizonDays;
  final DateTime? lastSyncedAt;
  final String? lastError;
  final bool hasSecret;
  final bool hasExport;
  final int busyCount;
  final int groupOverlapCount;
  final String? exportUrl;
  final Map<String, String> publicConfig;
  final List<CalendarBusySpan> upcoming;

  RoomCalendarLink copyWith({
    String? exportUrl,
    DateTime? lastSyncedAt,
    String? lastError,
    bool clearError = false,
    int? busyCount,
    int? groupOverlapCount,
    bool? hasExport,
    bool? hasSecret,
    Map<String, String>? publicConfig,
    List<CalendarBusySpan>? upcoming,
  }) {
    return RoomCalendarLink(
      id: id,
      roomId: roomId,
      provider: provider,
      enabled: enabled,
      intervalMinutes: intervalMinutes,
      importAllDay: importAllDay,
      horizonDays: horizonDays,
      hasSecret: hasSecret ?? this.hasSecret,
      hasExport: hasExport ?? this.hasExport,
      busyCount: busyCount ?? this.busyCount,
      groupOverlapCount: groupOverlapCount ?? this.groupOverlapCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastError: clearError ? null : (lastError ?? this.lastError),
      exportUrl: exportUrl ?? this.exportUrl,
      publicConfig: publicConfig ?? this.publicConfig,
      upcoming: upcoming ?? this.upcoming,
    );
  }
}

/// Atividade que a Offstation lista e o EscapeMatch ainda não publica.
class CalendarUnmappedActivity {
  const CalendarUnmappedActivity({
    required this.externalId,
    required this.title,
    required this.fantasyName,
  });

  final String externalId;
  final String title;
  final String fantasyName;
}

class CalendarBusySpan {
  const CalendarBusySpan({required this.startsAt, required this.endsAt});

  final DateTime startsAt;
  final DateTime endsAt;
}

class CalendarRoomChoice {
  const CalendarRoomChoice({
    required this.id,
    required this.name,
    required this.durationMinutes,
    required this.accent,
    this.link,
  });

  final String id;
  final String name;
  final int durationMinutes;
  final int accent;
  final RoomCalendarLink? link;
}
