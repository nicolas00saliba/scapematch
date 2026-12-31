import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_admin/admin_news.dart';

void main() {
  test('admin grava evento com data, local, imagem e link', () async {
    AdminNewsStore.memory.clear();
    await AdminNewsStore.save(
      id: null,
      venueId: 'casa-pier',
      title: 'Passaporte de Férias',
      summary: 'Três visitas em janeiro.',
      category: 'event',
      location: 'Píer 21, Brasília',
      startsAt: '2027-01-01 00:00',
      endsAt: '2027-01-31 23:59',
      imageUrl: 'assets/images/venues/60minutos-news.jpg',
      sourceUrl: 'https://www.instagram.com/60minutos.escape/',
      eventUrl: 'https://www.60minutosescape.com/',
    );
    final rows = await AdminNewsStore.list();
    expect(rows, hasLength(1));
    expect(rows.first['location'], 'Píer 21, Brasília');
    expect(rows.first['event_url'], 'https://www.60minutosescape.com/');
    expect(rows.first['ends_at'], isNotNull);
    expect(rows.first['category'], 'event');
    await AdminNewsStore.remove(rows.first['id'] as String);
    expect(await AdminNewsStore.list(), isEmpty);
  });
}
