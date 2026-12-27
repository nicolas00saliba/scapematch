import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_news_screen.dart';

void main() {
  test('recusa novidade inválida e preserva a origem do Instagram', () async {
    await expectLater(
      PartnerNewsStore.save(
        venueId: 'casa-validacao',
        id: null,
        title: '',
        summary: 'Resumo válido.',
        category: 'event',
        location: '',
        imageUrl: '',
        sourceUrl: '',
        eventUrl: '',
        startsAt: '',
        endsAt: '',
      ),
      throwsA('O título precisa ter de 2 a 120 caracteres.'),
    );

    await PartnerNewsStore.save(
      venueId: 'casa-validacao',
      id: null,
      title: 'Passaporte de Férias',
      summary: 'Três visitas em janeiro.',
      category: 'event',
      location: 'Píer 21',
      imageUrl: '',
      sourceUrl: 'https://www.instagram.com/60minutos.escape/',
      eventUrl: 'https://www.60minutosescape.com/',
      startsAt: '2027-01-01 00:00',
      endsAt: '2027-01-31 23:59',
      sourceKind: 'instagram',
    );
    final rows = await PartnerNewsStore.list('casa-validacao');
    expect(rows.single['source_kind'], 'instagram');
    expect(rows.single['starts_at'], '2027-01-01T03:00:00.000Z');

    await PartnerNewsStore.save(
      venueId: 'casa-validacao',
      id: rows.single['id'] as String,
      title: 'Passaporte de Férias',
      summary: 'Três visitas em janeiro.',
      category: 'event',
      location: 'Píer 21',
      imageUrl: '',
      sourceUrl: 'https://www.instagram.com/60minutos.escape/',
      eventUrl: 'https://www.60minutosescape.com/',
      startsAt: '2027-01-01 00:00',
      endsAt: '2027-01-31 23:59',
      sourceKind: 'manual',
    );
    final edited = await PartnerNewsStore.list('casa-validacao');
    expect(edited.single['source_kind'], 'instagram');
  });
}
