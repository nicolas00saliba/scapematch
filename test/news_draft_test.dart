import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/news/domain/news_draft.dart';

void main() {
  test('recusa título vazio, local curto, fim antes do início e link sem http', () {
    expect(
      validateNewsDraft(
        title: ' ',
        summary: 'Resumo válido.',
        location: '',
        startsAt: '',
        endsAt: '',
        imageUrl: '',
        sourceUrl: '',
        eventUrl: '',
      ),
      'O título precisa ter de 2 a 120 caracteres.',
    );
    expect(
      validateNewsDraft(
        title: 'Evento',
        summary: 'Resumo válido.',
        location: 'A',
        startsAt: '',
        endsAt: '',
        imageUrl: '',
        sourceUrl: '',
        eventUrl: '',
      ),
      'O local precisa ter de 2 a 160 caracteres.',
    );
    expect(
      validateNewsDraft(
        title: 'Evento',
        summary: 'Resumo válido.',
        location: 'Píer 21',
        startsAt: '2027-01-31 23:59',
        endsAt: '2027-01-01 00:00',
        imageUrl: '',
        sourceUrl: '',
        eventUrl: '',
      ),
      'A data final não pode ser anterior à inicial.',
    );
    expect(
      validateNewsDraft(
        title: 'Evento',
        summary: 'Resumo válido.',
        location: '',
        startsAt: '',
        endsAt: '',
        imageUrl: '',
        sourceUrl: 'javascript:alert(1)',
        eventUrl: '',
      ),
      'O link de origem precisa começar com http:// ou https://.',
    );
  });

  test('horário digitado é Brasília e a origem do Instagram permanece', () {
    final start = parseNewsBrasilia('2027-01-01 00:00');
    expect(start, DateTime.utc(2027, 1, 1, 3));
    expect(formatNewsBrasilia(start), '2027-01-01 00:00');
    expect(preservedNewsSourceKind('instagram'), 'instagram');
    expect(newsCategoryLabelOf('event'), 'Evento');
  });
}
