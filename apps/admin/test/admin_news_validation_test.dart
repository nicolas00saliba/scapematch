import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_admin/admin_news.dart';

void main() {
  test('admin recusa data final anterior e preserva Instagram', () async {
    AdminNewsStore.memory.clear();
    await expectLater(
      AdminNewsStore.save(
        id: null,
        venueId: 'casa-pier',
        title: 'Passaporte de Férias',
        summary: 'Três visitas em janeiro.',
        category: 'event',
        location: 'Píer 21',
        startsAt: '2027-01-31 23:59',
        endsAt: '2027-01-01 00:00',
        imageUrl: '',
        sourceUrl: '',
        eventUrl: '',
      ),
      throwsA('A data final não pode ser anterior à inicial.'),
    );

    await AdminNewsStore.save(
      id: null,
      venueId: 'casa-pier',
      title: 'Passaporte de Férias',
      summary: 'Três visitas em janeiro.',
      category: 'event',
      location: 'Píer 21',
      startsAt: '2027-01-01 00:00',
      endsAt: '2027-01-31 23:59',
      imageUrl: '',
      sourceUrl: 'https://www.instagram.com/60minutos.escape/',
      eventUrl: 'https://www.60minutosescape.com/',
      sourceKind: 'instagram',
    );
    final id = (await AdminNewsStore.list()).single['id'] as String;
    await AdminNewsStore.save(
      id: id,
      venueId: 'casa-pier',
      title: 'Passaporte de Férias',
      summary: 'Três visitas em janeiro.',
      category: 'event',
      location: 'Píer 21',
      startsAt: '2027-01-01 00:00',
      endsAt: '2027-01-31 23:59',
      imageUrl: '',
      sourceUrl: 'https://www.instagram.com/60minutos.escape/',
      eventUrl: 'https://www.60minutosescape.com/',
      sourceKind: 'manual',
    );
    expect((await AdminNewsStore.list()).single['source_kind'], 'instagram');
  });
}
