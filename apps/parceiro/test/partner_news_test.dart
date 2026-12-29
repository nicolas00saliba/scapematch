import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_news_screen.dart';

void main() {
  test('a casa grava e apaga só a novidade da própria unidade', () async {
    await PartnerNewsStore.save(
      venueId: 'casa-a',
      id: null,
      title: 'Passaporte de Férias',
      summary: 'Três visitas em janeiro.',
      category: 'event',
      location: 'Píer 21',
      imageUrl: '',
      sourceUrl: 'https://www.60minutosescape.com/',
      eventUrl: 'https://www.60minutosescape.com/',
      startsAt: '2027-01-01 00:00',
      endsAt: '2027-01-31 23:59',
    );
    final own = await PartnerNewsStore.list('casa-a');
    final other = await PartnerNewsStore.list('casa-b');
    expect(own, hasLength(1));
    expect(other, isEmpty);
    await PartnerNewsStore.remove(venueId: 'casa-b', id: own.first['id'] as String);
    expect(await PartnerNewsStore.list('casa-a'), hasLength(1));
    await PartnerNewsStore.remove(venueId: 'casa-a', id: own.first['id'] as String);
    expect(await PartnerNewsStore.list('casa-a'), isEmpty);
  });
}
