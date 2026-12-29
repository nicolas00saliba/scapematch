import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/news/domain/news_item.dart';

/// Tipos gravados em `venue_analytics_events`. Sem dado pessoal.
enum VenueAnalyticsEvent {
  venueView('venue_view'),
  roomView('room_view'),
  eventClick('event_click'),
  promoClick('promo_click'),
  bookingClick('booking_click');

  const VenueAnalyticsEvent(this.rpcName);
  final String rpcName;
}

/// Envio leve: não espera a rede e não derruba a tela se falhar.
abstract class VenueAnalytics {
  void record({
    required String venueId,
    required VenueAnalyticsEvent event,
    String? roomId,
    String? newsId,
  });
}

class NoopVenueAnalytics implements VenueAnalytics {
  const NoopVenueAnalytics();

  @override
  void record({
    required String venueId,
    required VenueAnalyticsEvent event,
    String? roomId,
    String? newsId,
  }) {}
}

class MemoryVenueAnalytics implements VenueAnalytics {
  final List<Map<String, String?>> events = [];

  @override
  void record({
    required String venueId,
    required VenueAnalyticsEvent event,
    String? roomId,
    String? newsId,
  }) {
    events.add({
      'venueId': venueId,
      'event': event.rpcName,
      'roomId': roomId,
      'newsId': newsId,
    });
  }
}

class SupabaseVenueAnalytics implements VenueAnalytics {
  const SupabaseVenueAnalytics();

  static final _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  @override
  void record({
    required String venueId,
    required VenueAnalyticsEvent event,
    String? roomId,
    String? newsId,
  }) {
    if (kAppMode != AppMode.real) return;
    if (!scapeUsesLiveBackend || !scapeSupabaseReady) return;
    if (!_uuid.hasMatch(venueId)) return;
    if (roomId != null && roomId.isNotEmpty && !_uuid.hasMatch(roomId)) return;
    if (newsId != null && newsId.isNotEmpty && !_uuid.hasMatch(newsId)) return;
    unawaited(_send(venueId, event, roomId, newsId));
  }

  Future<void> _send(
    String venueId,
    VenueAnalyticsEvent event,
    String? roomId,
    String? newsId,
  ) async {
    try {
      await scapeSupabase.rpc(
        'record_venue_analytics_event',
        params: {
          'p_venue_id': venueId,
          'p_event_type': event.rpcName,
          'p_room_id': roomId,
          'p_news_id': newsId,
        },
      );
    } on Object {
      // A métrica não pode travar a navegação.
    }
  }
}

VenueAnalytics venueAnalytics = const SupabaseVenueAnalytics();

void recordVenueView(String venueId) {
  venueAnalytics.record(venueId: venueId, event: VenueAnalyticsEvent.venueView);
}

void recordRoomView({required String venueId, required String roomId}) {
  venueAnalytics.record(
    venueId: venueId,
    event: VenueAnalyticsEvent.roomView,
    roomId: roomId,
  );
}

void recordNewsClick(NewsItem item) {
  if (item.houseId.isEmpty) return;
  final event = item.category == NewsCategory.promotion
      ? VenueAnalyticsEvent.promoClick
      : VenueAnalyticsEvent.eventClick;
  venueAnalytics.record(venueId: item.houseId, event: event, newsId: item.id);
}

void recordBookingClick({required String venueId, String? roomId}) {
  venueAnalytics.record(
    venueId: venueId,
    event: VenueAnalyticsEvent.bookingClick,
    roomId: roomId,
  );
}

/// Dispara [onRecord] uma vez, sem atrasar o primeiro frame.
class RecordAnalyticsOnce extends StatefulWidget {
  const RecordAnalyticsOnce({
    super.key,
    required this.onRecord,
    required this.child,
  });

  final VoidCallback onRecord;
  final Widget child;

  @override
  State<RecordAnalyticsOnce> createState() => _RecordAnalyticsOnceState();
}

class _RecordAnalyticsOnceState extends State<RecordAnalyticsOnce> {
  @override
  void initState() {
    super.initState();
    widget.onRecord();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
