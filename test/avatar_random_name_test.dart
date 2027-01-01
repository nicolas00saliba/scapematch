import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/imaging/avatar_url.dart';

void main() {
  const userId = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
  const host =
      'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars';

  test('o nome novo tem 32 hex aleatórios e .jpg', () {
    final names = {for (var i = 0; i < 200; i++) randomAvatarObjectName()};
    expect(names, hasLength(200));
    for (final name in names) {
      expect(name, matches(RegExp(r'^[0-9a-f]{32}\.jpg$')));
    }
    expect(
      randomAvatarObjectName(Random(1)),
      randomAvatarObjectName(Random(1)),
    );
  });

  test('a URL nova é confiável e o legado continua', () {
    final name = randomAvatarObjectName();
    final url = profileAvatarUrl(userId: userId, objectName: name);
    expect(url, '$host/$userId/$name');
    expect(trustedAvatarUrl(url), url);
    expect(
      trustedAvatarUrl('$host/$userId/avatar.jpg?v=7'),
      '$host/$userId/avatar.jpg?v=7',
    );
  });

  test('nome fora do formato não entra', () {
    const hex = '0123456789abcdef0123456789abcdef';
    for (final bad in [
      '$host/$userId/${hex.toUpperCase()}.jpg',
      '$host/$userId/${hex.substring(1)}.jpg',
      '$host/$userId/$hex.png',
      '$host/$userId/foto.jpg',
      '$host/$userId/sub/$hex.jpg',
      'https://servidor-dela.com/storage/v1/object/public/avatars/$userId/$hex.jpg',
    ]) {
      expect(trustedAvatarUrl(bad), isNull, reason: bad);
    }
  });
}
