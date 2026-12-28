import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/imaging/room_banner.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/news/data/fake_news_repository.dart';
import 'package:scapematch/features/news/data/sample_news.dart';
import 'package:scapematch/features/news/domain/news_item.dart';

import 'support/sample_clock.dart';

void main() {
  test('Brasília mostra o Passaporte e esconde evento encerrado', () async {
    final now = DateTime.utc(2026, 12, 27, 15);
    final repository = FakeNewsRepository(
      items: buildSampleNews(sampleNow),
      latency: Duration.zero,
    );
    final items = await repository.list(cityId: 'brasilia-df', now: now);
    expect(items.map((item) => item.title), contains('Passaporte de Férias'));
    expect(items.map((item) => item.id), isNot(contains('news-bsb-expirado')));
    final passport = items.singleWhere(
      (item) => item.id == 'news-bsb-passaporte',
    );
    expect(passport.location, contains('ParkShopping'));
    expect(passport.eventUrl, 'https://www.60minutosescape.com/');
    expect(passport.startsAt, isNotNull);
    expect(passport.category, NewsCategory.event);
  });

  test('Ribeirão Preto também encontra o Passaporte', () async {
    final repository = FakeNewsRepository(
      items: buildSampleNews(sampleNow),
      latency: Duration.zero,
    );
    final items = await repository.list(
      cityId: 'ribeirao-preto-sp',
      now: DateTime.utc(2026, 12, 27, 15),
    );
    expect(items.single.id, 'news-rp-passaporte');
  });

  test('pôster vertical da 60 Minutos pede a arte inteira', () {
    const poster =
        'assets/demo/parceiros/verticais/60minutos-cativeiro-vertical.jpg';
    expect(roomPhotoKeepsFullBanner(poster), isTrue);
    expect(roomPhotoIsFullPortrait(poster), isTrue);
    expect(
      roomPhotoKeepsFullBanner('assets/demo/parceiros/ninja/yakuza.jpg'),
      isFalse,
    );
    expect(roomFullPortraitAspect(poster), 1024 / 1536);
    expect(
      roomFullPortraitAspect(
        'assets/demo/parceiros/verticais/60minutos-fnaf-vertical.jpg',
      ),
      1122 / 1402,
    );
  });

  test('detalhe esconde evento que já terminou', () async {
    final repository = FakeNewsRepository(
      items: buildSampleNews(sampleNow),
      latency: Duration.zero,
    );
    expect(await repository.getById('news-bsb-expirado'), isNull);
  });
}
