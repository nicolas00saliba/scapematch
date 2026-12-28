import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_metrics.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Só o release real publica a URL. A demo corta o ramo e não leva o host.
String? get partnerMetricsRestUrl => kAppMode == AppMode.real
    ? '$scapeSupabaseUrl/functions/v1/partner-metrics-api/metrics'
    : null;

String? get partnerMetricsMcpUrl => kAppMode == AppMode.real
    ? '$scapeSupabaseUrl/functions/v1/partner-metrics-api/mcp'
    : null;

abstract class PartnerMetricsGateway {
  Future<PartnerMetrics> load({
    required String venueId,
    required DateTime from,
    required DateTime to,
  });

  Future<List<VenueApiKeyInfo>> listKeys(String venueId);

  Future<VenueApiKeyInfo> createKey(String venueId, {String label = 'Claude'});

  Future<void> revokeKey(String venueId, String keyId);
}

class MemoryPartnerMetricsGateway implements PartnerMetricsGateway {
  MemoryPartnerMetricsGateway({this.snapshot});

  final PartnerSnapshot? snapshot;
  final List<VenueApiKeyInfo> keys = [];
  var _seq = 0;

  @override
  Future<PartnerMetrics> load({
    required String venueId,
    required DateTime from,
    required DateTime to,
  }) async {
    final snap = snapshot;
    if (snap == null) return PartnerMetrics.empty(from, to);
    return metricsFromSnapshot(snap, from: from, to: to);
  }

  @override
  Future<List<VenueApiKeyInfo>> listKeys(String venueId) async =>
      List.unmodifiable(keys);

  @override
  Future<VenueApiKeyInfo> createKey(
    String venueId, {
    String label = 'Claude',
  }) async {
    _seq += 1;
    final raw = 'emk_demo${_seq.toString().padLeft(4, '0')}abcdef';
    final info = VenueApiKeyInfo(
      id: 'demo-key-$_seq',
      prefix: raw.substring(0, 12),
      label: label,
      createdAt: DateTime.now(),
      plaintextOnce: raw,
    );
    keys.insert(
      0,
      VenueApiKeyInfo(
        id: info.id,
        prefix: info.prefix,
        label: info.label,
        createdAt: info.createdAt,
      ),
    );
    return info;
  }

  @override
  Future<void> revokeKey(String venueId, String keyId) async {
    final index = keys.indexWhere((item) => item.id == keyId);
    if (index < 0) return;
    final current = keys[index];
    keys[index] = VenueApiKeyInfo(
      id: current.id,
      prefix: current.prefix,
      label: current.label,
      createdAt: current.createdAt,
      revokedAt: DateTime.now(),
      lastUsedAt: current.lastUsedAt,
    );
  }
}

class SupabasePartnerMetricsGateway implements PartnerMetricsGateway {
  SupabasePartnerMetricsGateway(this._client);

  final SupabaseClient _client;

  String _day(DateTime value) {
    final local = value.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  Future<PartnerMetrics> load({
    required String venueId,
    required DateTime from,
    required DateTime to,
  }) async {
    final raw = await _client.rpc(
      'venue_partner_metrics',
      params: {'p_venue_id': venueId, 'p_from': _day(from), 'p_to': _day(to)},
    );
    if (raw is Map) {
      return PartnerMetrics.fromJson(Map<String, dynamic>.from(raw));
    }
    return PartnerMetrics.empty(from, to);
  }

  @override
  Future<List<VenueApiKeyInfo>> listKeys(String venueId) async {
    final raw = await _client.rpc(
      'list_venue_api_keys',
      params: {'p_venue_id': venueId},
    );
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) _keyFrom(Map<String, dynamic>.from(item)),
    ];
  }

  @override
  Future<VenueApiKeyInfo> createKey(
    String venueId, {
    String label = 'Claude',
  }) async {
    final raw = await _client.rpc(
      'create_venue_api_key',
      params: {'p_venue_id': venueId, 'p_label': label},
    );
    if (raw is! Map) {
      throw StateError('Não foi possível criar a chave.');
    }
    final map = Map<String, dynamic>.from(raw);
    return VenueApiKeyInfo(
      id: map['id']?.toString() ?? '',
      prefix: map['key_prefix']?.toString() ?? '',
      label: map['label']?.toString() ?? label,
      createdAt: DateTime.now(),
      plaintextOnce: map['api_key']?.toString(),
    );
  }

  @override
  Future<void> revokeKey(String venueId, String keyId) async {
    await _client.rpc(
      'revoke_venue_api_key',
      params: {'p_venue_id': venueId, 'p_key_id': keyId},
    );
  }

  VenueApiKeyInfo _keyFrom(Map<String, dynamic> map) {
    DateTime? parse(Object? raw) =>
        raw == null ? null : DateTime.tryParse(raw.toString());
    return VenueApiKeyInfo(
      id: map['id']?.toString() ?? '',
      prefix: map['key_prefix']?.toString() ?? '',
      label: map['label']?.toString() ?? '',
      createdAt: parse(map['created_at']),
      revokedAt: parse(map['revoked_at']),
      lastUsedAt: parse(map['last_used_at']),
    );
  }
}

PartnerMetricsGateway partnerMetricsGatewayFor(PartnerSnapshot snapshot) {
  if (!scapeUsesLiveBackend) {
    return MemoryPartnerMetricsGateway(snapshot: snapshot);
  }
  return SupabasePartnerMetricsGateway(scapeSupabase);
}

/// Recorte do livro da casa quando o painel ainda está no exemplo.
PartnerMetrics metricsFromSnapshot(
  PartnerSnapshot snapshot, {
  required DateTime from,
  required DateTime to,
}) {
  final start = DateTime(from.year, from.month, from.day);
  final end = DateTime(to.year, to.month, to.day).add(const Duration(days: 1));
  final groups = [
    for (final group in snapshot.groups)
      if (!group.startsAt.isBefore(start) && group.startsAt.isBefore(end))
        group,
  ];
  var confirmed = 0;
  var checkins = 0;
  var gross = 0;
  var commission = 0;
  var net = 0;
  for (final group in groups) {
    confirmed += group.participants
        .where((person) => person.isConfirmed)
        .length;
    checkins += group.participants
        .where((person) => snapshot.checkedIn(group.id, person.id))
        .length;
    final money = snapshot.moneyFor(group.id);
    gross += money.grossCents;
    commission += money.commissionCents;
    net += money.netCents;
  }
  final rooms = [
    for (final room in snapshot.rooms)
      PartnerRoomPerformance(
        roomId: room.id,
        name: room.name,
        roomViews: 0,
        bookingClicks: 0,
        groupsCreated: groups.where((group) => group.roomId == room.id).length,
        checkins: groups
            .where((group) => group.roomId == room.id)
            .fold<int>(
              0,
              (sum, group) =>
                  sum +
                  group.participants
                      .where(
                        (person) => snapshot.checkedIn(group.id, person.id),
                      )
                      .length,
            ),
        conversion: 0,
      ),
  ];
  return PartnerMetrics(
    from: start,
    to: DateTime(to.year, to.month, to.day),
    summary: PartnerMetricsSummary(
      groupsCreated: groups.length,
      confirmedPlayers: confirmed,
      checkins: checkins,
      grossCents: gross,
      commissionCents: commission,
      netCents: net,
      conversionBookingToGroup: 0,
      conversionGroupToCheckin: groups.isEmpty ? 0 : checkins / groups.length,
    ),
    funnel: [
      const PartnerFunnelStep(step: 'venue_views', count: 0),
      const PartnerFunnelStep(step: 'room_views', count: 0),
      const PartnerFunnelStep(step: 'news_clicks', count: 0),
      const PartnerFunnelStep(step: 'booking_clicks', count: 0),
      PartnerFunnelStep(step: 'groups_created', count: groups.length),
      PartnerFunnelStep(step: 'confirmed_players', count: confirmed),
      PartnerFunnelStep(step: 'checkins', count: checkins),
    ],
    daily: const [],
    rooms: rooms,
    events: const [],
  );
}
