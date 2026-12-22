import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch/features/calendar_sync/domain/import_url.dart';
import 'package:scapematch/features/calendar_sync/domain/offstation_schedule.dart';
import 'package:scapematch_parceiro/features/partner/domain/room_calendar.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CalendarConnectDraft {
  const CalendarConnectDraft({
    required this.roomId,
    required this.provider,
    required this.secret,
    required this.intervalMinutes,
    required this.importAllDay,
    required this.horizonDays,
    required this.publicConfig,
  });

  final String roomId;
  final String provider;
  final String secret;
  final int intervalMinutes;
  final bool importAllDay;
  final int horizonDays;
  final Map<String, String> publicConfig;
}

abstract class CalendarSyncRepository {
  Future<List<RoomCalendarLink>> list(String venueId);
  Future<RoomCalendarLink> connect(CalendarConnectDraft draft);
  Future<String> rotateExport(String connectionId);
  Future<void> disconnect(String connectionId);
  Future<void> syncNow(String connectionId);
  Future<List<CalendarBusySpan>> preview(String roomId);
  Future<List<CalendarUnmappedActivity>> unmapped(String venueId);
}

final calendarSyncRepositoryProvider = Provider<CalendarSyncRepository>((ref) {
  // No release de demonstração este if é constante: o compilador corta
  // a classe que cita o endereço do Supabase.
  if (kAppMode == AppMode.demo) {
    return MemoryCalendarSyncRepository();
  }
  if (kAllowSampleData && !ref.watch(backendPlanProvider).connectsSupabase) {
    return MemoryCalendarSyncRepository();
  }
  return SupabaseCalendarSyncRepository();
});

class MemoryCalendarSyncRepository implements CalendarSyncRepository {
  final Map<String, RoomCalendarLink> _links = {};
  final _random = Random.secure();

  @override
  Future<List<RoomCalendarLink>> list(String venueId) async {
    return _links.values.toList();
  }

  @override
  Future<RoomCalendarLink> connect(CalendarConnectDraft draft) async {
    final token = List.generate(
      32,
      (_) => _random.nextInt(16).toRadixString(16),
    ).join();
    final link = RoomCalendarLink(
      id: 'local-${draft.roomId}',
      roomId: draft.roomId,
      provider: draft.provider,
      enabled: true,
      intervalMinutes: draft.intervalMinutes,
      importAllDay: draft.importAllDay,
      horizonDays: draft.horizonDays,
      hasSecret: draft.secret.trim().isNotEmpty,
      hasExport: true,
      publicConfig: draft.publicConfig,
      busyCount: 0,
      groupOverlapCount: 0,
      exportUrl: _demoFeedUrl(token),
    );
    _links[draft.roomId] = link;
    return link;
  }

  @override
  Future<void> disconnect(String connectionId) async {
    _links.removeWhere((_, link) => link.id == connectionId);
  }

  @override
  Future<List<CalendarBusySpan>> preview(String roomId) async => const [];

  @override
  Future<String> rotateExport(String connectionId) async {
    final current = _links.values.where((link) => link.id == connectionId);
    if (current.isEmpty) {
      throw StateError('Conexão não encontrada.');
    }
    final link = current.first;
    final token = List.generate(
      32,
      (_) => _random.nextInt(16).toRadixString(16),
    ).join();
    _links[link.roomId] = link.copyWith(
      exportUrl: _demoFeedUrl(token),
      hasExport: true,
    );
    return _demoFeedUrl(token);
  }

  @override
  Future<List<CalendarUnmappedActivity>> unmapped(String venueId) async {
    return const [];
  }

  @override
  Future<void> syncNow(String connectionId) async {
    final current = _links.values.where((link) => link.id == connectionId);
    if (current.isEmpty) return;
    final link = current.first;
    _links[link.roomId] = link.copyWith(
      lastError:
          'Neste modo de demonstração a agenda não é buscada na internet.',
    );
  }
}

class SupabaseCalendarSyncRepository implements CalendarSyncRepository {
  @override
  Future<List<RoomCalendarLink>> list(String venueId) async {
    final rows = await scapeSupabase.rpc(
      'list_room_calendars',
      params: {'p_venue_id': venueId},
    );
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        if (row is Map<String, dynamic> || row is Map)
          _link(Map<String, dynamic>.from(row)),
    ];
  }

  @override
  Future<RoomCalendarLink> connect(CalendarConnectDraft draft) async {
    final kind = draft.provider == 'google_calendar'
        ? CalendarFeedKind.googleCalendar
        : CalendarFeedKind.ical;
    if (draft.provider == 'offstation_adrena') {
      final problem = validateOffstationLink(
        fantasyName: draft.publicConfig['fantasyName'] ?? '',
        pkAdventure: draft.publicConfig['pkAdventure'] ?? '',
        intervalMinutes: draft.intervalMinutes,
      );
      if (problem != null) throw StateError(problem);
    } else if (draft.provider != 'elementar_firestore') {
      final problem = validateFeedUrl(kind, draft.secret);
      if (problem != null) throw StateError(problem);
    }
    final id = await scapeSupabase.rpc(
      'connect_room_calendar',
      params: {
        'p_room_id': draft.roomId,
        'p_provider': draft.provider,
        'p_secret': draft.secret.trim(),
        'p_sync_interval_minutes': draft.intervalMinutes,
        'p_import_all_day': draft.importAllDay,
        'p_horizon_days': draft.horizonDays,
        'p_public_config': draft.publicConfig,
      },
    );
    return RoomCalendarLink(
      id: '$id',
      roomId: draft.roomId,
      provider: draft.provider,
      enabled: true,
      intervalMinutes: draft.intervalMinutes,
      importAllDay: draft.importAllDay,
      horizonDays: draft.horizonDays,
      hasSecret: draft.secret.trim().isNotEmpty,
      hasExport: false,
      publicConfig: draft.publicConfig,
      busyCount: 0,
      groupOverlapCount: 0,
    );
  }

  @override
  Future<void> disconnect(String connectionId) {
    return scapeSupabase.rpc(
      'disconnect_room_calendar',
      params: {'p_connection_id': connectionId},
    );
  }

  @override
  Future<List<CalendarBusySpan>> preview(String roomId) async {
    final rows = await scapeSupabase.rpc(
      'calendar_busy_preview',
      params: {'p_room_id': roomId},
    );
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        if (row is Map)
          CalendarBusySpan(
            startsAt: DateTime.parse('${row['starts_at']}').toUtc(),
            endsAt: DateTime.parse('${row['ends_at']}').toUtc(),
          ),
    ];
  }

  @override
  Future<String> rotateExport(String connectionId) async {
    final token = await scapeSupabase.rpc(
      'rotate_calendar_export_token',
      params: {'p_connection_id': connectionId},
    );
    return _liveFeedUrl('$token');
  }

  @override
  Future<List<CalendarUnmappedActivity>> unmapped(String venueId) async {
    final rows = await scapeSupabase.rpc(
      'list_calendar_unmapped',
      params: {'p_venue_id': venueId},
    );
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        if (row is Map)
          CalendarUnmappedActivity(
            externalId: '${row['external_id']}',
            title: '${row['title']}',
            fantasyName: '${row['fantasy_name']}',
          ),
    ];
  }

  @override
  Future<void> syncNow(String connectionId) async {
    final response = await scapeSupabase.functions.invoke(
      'calendar-sync-now',
      body: {'connection_id': connectionId},
    );
    if (response.status != 200) {
      final data = response.data;
      final message = data is Map ? data['error'] : null;
      throw StateError(
        message is String && message.isNotEmpty
            ? message
            : 'Não foi possível buscar a agenda agora.',
      );
    }
  }
}

String _demoFeedUrl(String token) {
  return 'https://parceiro-demo.escapematch.com.br/calendar-feed?token=$token';
}

String _liveFeedUrl(String token) {
  return '$scapeSupabaseUrl/functions/v1/calendar-feed?token=$token';
}

RoomCalendarLink _link(Map<String, dynamic> row) {
  final synced = row['last_synced_at'];
  return RoomCalendarLink(
    id: '${row['id']}',
    roomId: '${row['room_id']}',
    provider: '${row['provider']}',
    enabled: row['enabled'] == true,
    intervalMinutes: (row['sync_interval_minutes'] as num?)?.toInt() ?? 15,
    importAllDay: row['import_all_day'] == true,
    horizonDays: (row['horizon_days'] as num?)?.toInt() ?? 90,
    lastSyncedAt: synced == null ? null : DateTime.tryParse('$synced')?.toUtc(),
    lastError: row['last_error'] as String?,
    hasSecret: row['has_secret'] == true,
    hasExport: row['has_export'] == true,
    busyCount: (row['busy_count'] as num?)?.toInt() ?? 0,
    groupOverlapCount: (row['group_overlap_count'] as num?)?.toInt() ?? 0,
    publicConfig: _publicConfig(row['public_config']),
  );
}

Map<String, String> _publicConfig(Object? raw) {
  if (raw is! Map) return const {};
  return {
    for (final entry in raw.entries)
      if (entry.value != null) '${entry.key}': '${entry.value}',
  };
}

String calendarSyncError(Object error) {
  final text = error is PostgrestException
      ? error.message
      : error is FunctionException
      ? '${error.details ?? error.reasonPhrase ?? ''}'
      : '$error';
  final clean = text.trim();
  if (clean.contains('ocupado na agenda da casa')) {
    return 'Esse horário está ocupado na agenda da casa.';
  }
  if (clean.contains('PGRST202') ||
      clean.contains('Could not find the function') ||
      clean.contains('list_room_calendars')) {
    return 'A sincronização ainda não foi ligada neste ambiente.';
  }
  if (clean.contains('Sem permissão') || clean.contains('42501')) {
    return 'Sua conta não pode alterar a agenda desta casa.';
  }
  if (clean.isNotEmpty &&
      clean.length < 180 &&
      !clean.contains('http') &&
      !clean.contains('AIza') &&
      error is PostgrestException) {
    return clean;
  }
  if (error is StateError && clean.isNotEmpty && !clean.contains('http')) {
    return clean.replaceFirst('Bad state: ', '');
  }
  return 'Não foi possível falar com a agenda. Tente de novo.';
}
