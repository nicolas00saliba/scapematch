import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/analytics/venue_analytics.dart';
import 'package:scapematch/features/groups/domain/game_type.dart';
import 'package:scapematch/features/news/domain/news_item.dart';

void main() {
  late MemoryVenueAnalytics memory;
  late VenueAnalytics previous;

  setUp(() {
    previous = venueAnalytics;
    memory = MemoryVenueAnalytics();
    venueAnalytics = memory;
  });

  tearDown(() {
    venueAnalytics = previous;
  });

  test('grava visualização, novidade e reserva sem dado pessoal', () {
    recordVenueView('casa-1');
    recordRoomView(venueId: 'casa-1', roomId: 'sala-1');
    recordNewsClick(
      NewsItem(
        id: 'news-1',
        title: 'Noite especial',
        summary: 'Evento da casa',
        category: NewsCategory.event,
        houseName: 'Casa',
        houseId: 'casa-1',
        cityId: 'curitiba',
        cityName: 'Curitiba',
        publishedAt: DateTime(2026, 12, 1),
        sourceKind: NewsSourceKind.manual,
        gameType: GameTypes.escapeRoom,
      ),
    );
    recordNewsClick(
      NewsItem(
        id: 'promo-1',
        title: 'Promoção',
        summary: 'Desconto da casa',
        category: NewsCategory.promotion,
        houseName: 'Casa',
        houseId: 'casa-1',
        cityId: 'curitiba',
        cityName: 'Curitiba',
        publishedAt: DateTime(2026, 12, 1),
        sourceKind: NewsSourceKind.manual,
      ),
    );
    recordBookingClick(venueId: 'casa-1', roomId: 'sala-1');

    expect(memory.events.map((event) => event['event']), [
      'venue_view',
      'room_view',
      'event_click',
      'promo_click',
      'booking_click',
    ]);
    for (final event in memory.events) {
      expect(event.keys, isNot(contains('email')));
      expect(event.keys, isNot(contains('userId')));
      expect(event.values.join(), isNot(contains('@')));
    }
  });
}
