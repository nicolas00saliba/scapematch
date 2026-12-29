/// Métricas agregadas da casa. Sem nome, e-mail ou id de jogador.
class PartnerMetrics {
  const PartnerMetrics({
    required this.from,
    required this.to,
    required this.summary,
    required this.funnel,
    required this.daily,
    required this.rooms,
    required this.events,
  });

  final DateTime from;
  final DateTime to;
  final PartnerMetricsSummary summary;
  final List<PartnerFunnelStep> funnel;
  final List<PartnerDailyPoint> daily;
  final List<PartnerRoomPerformance> rooms;
  final List<PartnerEventPerformance> events;

  factory PartnerMetrics.empty(DateTime from, DateTime to) {
    return PartnerMetrics(
      from: from,
      to: to,
      summary: const PartnerMetricsSummary(),
      funnel: const [
        PartnerFunnelStep(step: 'venue_views', count: 0),
        PartnerFunnelStep(step: 'room_views', count: 0),
        PartnerFunnelStep(step: 'news_clicks', count: 0),
        PartnerFunnelStep(step: 'booking_clicks', count: 0),
        PartnerFunnelStep(step: 'groups_created', count: 0),
        PartnerFunnelStep(step: 'confirmed_players', count: 0),
        PartnerFunnelStep(step: 'checkins', count: 0),
      ],
      daily: const [],
      rooms: const [],
      events: const [],
    );
  }

  factory PartnerMetrics.fromJson(Map<String, dynamic> json) {
    DateTime parseDay(Object? raw) {
      final text = raw?.toString() ?? '';
      return DateTime.tryParse(text) ?? DateTime.fromMillisecondsSinceEpoch(0);
    }

    final summaryRaw = json['summary'];
    return PartnerMetrics(
      from: parseDay(json['from']),
      to: parseDay(json['to']),
      summary: summaryRaw is Map
          ? PartnerMetricsSummary.fromJson(
              Map<String, dynamic>.from(summaryRaw),
            )
          : const PartnerMetricsSummary(),
      funnel: [
        for (final item in (json['funnel'] as List? ?? const []))
          if (item is Map)
            PartnerFunnelStep.fromJson(Map<String, dynamic>.from(item)),
      ],
      daily: [
        for (final item in (json['daily'] as List? ?? const []))
          if (item is Map)
            PartnerDailyPoint.fromJson(Map<String, dynamic>.from(item)),
      ],
      rooms: [
        for (final item in (json['rooms'] as List? ?? const []))
          if (item is Map)
            PartnerRoomPerformance.fromJson(Map<String, dynamic>.from(item)),
      ],
      events: [
        for (final item in (json['events'] as List? ?? const []))
          if (item is Map)
            PartnerEventPerformance.fromJson(Map<String, dynamic>.from(item)),
      ],
    );
  }
}

class PartnerMetricsSummary {
  const PartnerMetricsSummary({
    this.venueViews = 0,
    this.roomViews = 0,
    this.eventClicks = 0,
    this.promoClicks = 0,
    this.newsClicks = 0,
    this.bookingClicks = 0,
    this.groupsCreated = 0,
    this.confirmedPlayers = 0,
    this.checkins = 0,
    this.publishedContents = 0,
    this.grossCents = 0,
    this.commissionCents = 0,
    this.netCents = 0,
    this.conversionViewToBooking = 0,
    this.conversionBookingToGroup = 0,
    this.conversionGroupToCheckin = 0,
  });

  final int venueViews;
  final int roomViews;
  final int eventClicks;
  final int promoClicks;
  final int newsClicks;
  final int bookingClicks;
  final int groupsCreated;
  final int confirmedPlayers;
  final int checkins;
  final int publishedContents;
  final int grossCents;
  final int commissionCents;
  final int netCents;
  final double conversionViewToBooking;
  final double conversionBookingToGroup;
  final double conversionGroupToCheckin;

  factory PartnerMetricsSummary.fromJson(Map<String, dynamic> json) {
    int n(String key) => (json[key] as num?)?.toInt() ?? 0;
    double d(String key) => (json[key] as num?)?.toDouble() ?? 0;
    return PartnerMetricsSummary(
      venueViews: n('venue_views'),
      roomViews: n('room_views'),
      eventClicks: n('event_clicks'),
      promoClicks: n('promo_clicks'),
      newsClicks: n('news_clicks'),
      bookingClicks: n('booking_clicks'),
      groupsCreated: n('groups_created'),
      confirmedPlayers: n('confirmed_players'),
      checkins: n('checkins'),
      publishedContents: n('published_contents'),
      grossCents: n('gross_cents'),
      commissionCents: n('commission_cents'),
      netCents: n('net_cents'),
      conversionViewToBooking: d('conversion_view_to_booking'),
      conversionBookingToGroup: d('conversion_booking_to_group'),
      conversionGroupToCheckin: d('conversion_group_to_checkin'),
    );
  }
}

class PartnerFunnelStep {
  const PartnerFunnelStep({required this.step, required this.count});

  final String step;
  final int count;

  factory PartnerFunnelStep.fromJson(Map<String, dynamic> json) {
    return PartnerFunnelStep(
      step: json['step']?.toString() ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
    );
  }
}

class PartnerDailyPoint {
  const PartnerDailyPoint({
    required this.day,
    required this.venueViews,
    required this.groupsCreated,
  });

  final String day;
  final int venueViews;
  final int groupsCreated;

  factory PartnerDailyPoint.fromJson(Map<String, dynamic> json) {
    return PartnerDailyPoint(
      day: json['day']?.toString() ?? '',
      venueViews: (json['venue_views'] as num?)?.toInt() ?? 0,
      groupsCreated: (json['groups_created'] as num?)?.toInt() ?? 0,
    );
  }
}

class PartnerRoomPerformance {
  const PartnerRoomPerformance({
    required this.roomId,
    required this.name,
    required this.roomViews,
    required this.bookingClicks,
    required this.groupsCreated,
    required this.checkins,
    required this.conversion,
  });

  final String roomId;
  final String name;
  final int roomViews;
  final int bookingClicks;
  final int groupsCreated;
  final int checkins;
  final double conversion;

  factory PartnerRoomPerformance.fromJson(Map<String, dynamic> json) {
    return PartnerRoomPerformance(
      roomId: json['room_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      roomViews: (json['room_views'] as num?)?.toInt() ?? 0,
      bookingClicks: (json['booking_clicks'] as num?)?.toInt() ?? 0,
      groupsCreated: (json['groups_created'] as num?)?.toInt() ?? 0,
      checkins: (json['checkins'] as num?)?.toInt() ?? 0,
      conversion: (json['conversion'] as num?)?.toDouble() ?? 0,
    );
  }
}

class PartnerEventPerformance {
  const PartnerEventPerformance({
    required this.newsId,
    required this.title,
    required this.category,
    required this.clicks,
    required this.conversion,
  });

  final String newsId;
  final String title;
  final String category;
  final int clicks;
  final double conversion;

  factory PartnerEventPerformance.fromJson(Map<String, dynamic> json) {
    return PartnerEventPerformance(
      newsId: json['news_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      clicks: (json['clicks'] as num?)?.toInt() ?? 0,
      conversion: (json['conversion'] as num?)?.toDouble() ?? 0,
    );
  }
}

class VenueApiKeyInfo {
  const VenueApiKeyInfo({
    required this.id,
    required this.prefix,
    required this.label,
    this.createdAt,
    this.revokedAt,
    this.lastUsedAt,
    this.plaintextOnce,
  });

  final String id;
  final String prefix;
  final String label;
  final DateTime? createdAt;
  final DateTime? revokedAt;
  final DateTime? lastUsedAt;
  final String? plaintextOnce;

  bool get revoked => revokedAt != null;
}
