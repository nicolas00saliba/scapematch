import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/catalog/data/room_photo_urls.dart';
import 'package:scapematch/features/catalog/data/supabase_catalog_repository.dart';

Map<String, dynamic> _row(
  String room,
  String path, {
  Object? order = 0,
  String created = '2026-12-08 21:07:08.244969+00',
}) {
  return {
    'room_id': room,
    'storage_path': path,
    'sort_order': order,
    'created_at': created,
  };
}

void main() {
  group('pickRoomPhotoPaths', () {
    test(
      'the Ninja case: two rows in position 0 give one cover, the newest',
      () {
        final picked = pickRoomPhotoPaths([
          _row(
            'sala',
            'casa/sala/pic-1.jpg',
            created: '2026-12-08 21:07:08+00',
          ),
          _row(
            'sala',
            'casa/sala/pic-2.jpg',
            created: '2026-12-08 21:09:12+00',
          ),
        ]);
        expect(picked, {
          'sala': ['casa/sala/pic-2.jpg'],
        });
      },
    );

    test('same row in any input order gives the same answer', () {
      final rows = [
        _row('sala', 'a.jpg', created: '2026-12-08 21:07:08+00'),
        _row('sala', 'b.jpg', created: '2026-12-08 21:09:12+00'),
      ];
      expect(
        pickRoomPhotoPaths(rows),
        pickRoomPhotoPaths(rows.reversed.toList()),
      );
    });

    test('the same timestamp breaks the tie by path, never by input order', () {
      final rows = [_row('sala', 'b.jpg'), _row('sala', 'a.jpg')];
      expect(pickRoomPhotoPaths(rows)['sala'], ['b.jpg']);
      expect(pickRoomPhotoPaths(rows.reversed.toList())['sala'], ['b.jpg']);
    });

    test('lowest sort_order is the cover and the rest follow in order', () {
      final picked = pickRoomPhotoPaths([
        _row('sala', 'terceira.jpg', order: 2),
        _row('sala', 'capa.jpg', order: 0),
        _row('sala', 'segunda.jpg', order: 1),
      ]);
      expect(picked['sala'], ['capa.jpg', 'segunda.jpg', 'terceira.jpg']);
    });

    test('a repeated path counts once and rooms stay apart', () {
      final picked = pickRoomPhotoPaths([
        _row('a', 'x.jpg', order: 0),
        _row('a', 'x.jpg', order: 1),
        _row('b', 'y.jpg'),
      ]);
      expect(picked, {
        'a': ['x.jpg'],
        'b': ['y.jpg'],
      });
    });

    test('rows without room or path are ignored and the limit holds', () {
      final picked = pickRoomPhotoPaths([
        _row('', 'sem-sala.jpg'),
        _row('sala', ''),
        for (var i = 0; i < 9; i++) _row('sala', 'f$i.jpg', order: i),
      ], limit: 3);
      expect(picked['sala'], ['f0.jpg', 'f1.jpg', 'f2.jpg']);
      expect(picked.length, 1);
    });

    test('no rows, no entries', () {
      expect(pickRoomPhotoPaths(const []), isEmpty);
    });
  });

  group('RoomPhotoUrls', () {
    late DateTime now;
    late List<List<String>> signedBatches;
    late int reads;

    RoomPhotoUrls build({
      List<Map<String, dynamic>>? rows,
      Set<String> unsignable = const {},
      Object? readError,
      Object? signError,
    }) {
      return RoomPhotoUrls(
        clock: () => now,
        readRows: (ids) async {
          reads += 1;
          if (readError != null) throw readError;
          return rows ?? [];
        },
        sign: (paths, ttl) async {
          signedBatches.add(paths);
          if (signError != null) throw signError;
          expect(ttl, roomPhotoUrlTtl);
          return {
            for (final path in paths)
              if (!unsignable.contains(path))
                path: 'https://x.supabase.co/sign/$path?token=t$reads',
          };
        },
      );
    }

    setUp(() {
      now = DateTime.utc(2026, 12, 8, 12);
      signedBatches = [];
      reads = 0;
    });

    test('signs the cover first and answers by room', () async {
      final photos = build(
        rows: [
          _row('a', 'a/capa.jpg', order: 0),
          _row('a', 'a/outra.jpg', order: 1),
          _row('b', 'b/unica.jpg'),
        ],
      );
      final urls = await photos.forRooms(['a', 'b', 'c']);
      expect(urls.keys, unorderedEquals(['a', 'b']));
      expect(urls['a']!.first, contains('a/capa.jpg'));
      expect(urls['a']!.length, 2);
      expect(urls['b']!.single, contains('b/unica.jpg'));
      expect(signedBatches.single, hasLength(3));
    });

    test(
      'clearCache makes the next read sign new URLs (pull to refresh)',
      () async {
        final photos = build(rows: [_row('a', 'a/capa.jpg')]);
        await photos.forRooms(['a']);
        await photos.forRooms(['a']);
        expect(signedBatches, hasLength(1));

        photos.clearCache();
        final renewed = (await photos.forRooms(['a']))['a']!.single;

        expect(signedBatches, hasLength(2));
        expect(renewed, contains('a/capa.jpg'));
      },
    );

    test('a short lived URL is reused until it is close to expiring', () async {
      final photos = build(rows: [_row('a', 'a/capa.jpg')]);
      final first = (await photos.forRooms(['a']))['a']!.single;

      now = now.add(roomPhotoUrlTtl - const Duration(minutes: 20));
      final second = (await photos.forRooms(['a']))['a']!.single;
      expect(second, first);
      expect(signedBatches, hasLength(1));

      now = now.add(const Duration(minutes: 15));
      final third = (await photos.forRooms(['a']))['a']!.single;
      expect(third, isNot(first));
      expect(signedBatches, hasLength(2));
    });

    test(
      'a path the server could not sign leaves just that photo out',
      () async {
        final photos = build(
          rows: [
            _row('a', 'a/some.jpg', order: 0),
            _row('a', 'a/ok.jpg', order: 1),
            _row('b', 'b/some.jpg'),
          ],
          unsignable: {'a/some.jpg', 'b/some.jpg'},
        );
        final urls = await photos.forRooms(['a', 'b']);
        expect(urls.keys, ['a']);
        expect(urls['a']!.single, contains('a/ok.jpg'));
      },
    );

    test(
      'any failure gives no photos, so the app keeps the theme image',
      () async {
        expect(
          await build(readError: StateError('sem rede')).forRooms(['a']),
          isEmpty,
        );
        expect(
          await build(
            rows: [_row('a', 'a/capa.jpg')],
            signError: StateError('negado'),
          ).forRooms(['a']),
          isEmpty,
        );
      },
    );

    test('no rooms asks for nothing', () async {
      final photos = build();
      expect(await photos.forRooms(const []), isEmpty);
      expect(await photos.forRooms(['']), isEmpty);
      expect(reads, 0);
      expect(signedBatches, isEmpty);
    });

    test('caminho assets da sala parceira não pede URL assinada', () async {
      const path = 'assets/demo/parceiros/minos/freak.jpg';
      final photos = build(rows: [_row('a', path)]);
      final urls = await photos.forRooms(['a']);
      expect(urls['a'], [path]);
      expect(signedBatches, isEmpty);
    });
  });

  test('splitRoomPhotoSources separa asset local e URL assinada', () {
    const asset = 'assets/demo/parceiros/minos/freak.jpg';
    const signed =
        'https://x.supabase.co/storage/v1/object/sign/room-photos/ninja.jpg?token=t';
    final split = splitRoomPhotoSources([asset, signed, '']);
    expect(split.photoAssets, [asset]);
    expect(split.photoUrls, [signed]);
  });

  test('roomFromRow keeps the house photos given by the catalog', () {
    final room = roomFromRow(
      {
        'id': 'sala',
        'venue_id': 'casa',
        'name': 'Sala',
        'category': 'adventure',
        'featured_rank': 3,
      },
      photoUrls: ['https://x.supabase.co/sign/a.jpg'],
    );
    expect(room.photoUrls, ['https://x.supabase.co/sign/a.jpg']);
    expect(room.copyWith(name: 'Outra').photoUrls, room.photoUrls);
    expect(room.copyWith(name: 'Outra').featuredRank, 3);
    expect(roomFromRow({'id': 's', 'venue_id': 'c'}).photoUrls, isEmpty);
  });

  test('roomFromRow lê vertical_image_path', () {
    const asset =
        'assets/demo/parceiros/verticais/minos-freak-circus-vertical.jpg';
    final local = roomFromRow({
      'id': 'sala',
      'venue_id': 'casa',
      'vertical_image_path': asset,
    });
    expect(local.verticalImagePath, asset);
    expect(local.copyWith(name: 'Outra').verticalImagePath, asset);

    final uploaded = roomFromRow(
      {
        'id': 'sala',
        'venue_id': 'casa',
        'vertical_image_path': 'casa/sala/vertical.jpg',
      },
      verticalImageUrl:
          'https://x.supabase.co/storage/v1/object/sign/room-photos/casa/sala/vertical.jpg?token=t',
    );
    expect(uploaded.verticalImagePath, 'casa/sala/vertical.jpg');
    expect(uploaded.verticalImageUrl, contains('vertical.jpg'));
    expect(roomFromRow({'id': 's', 'venue_id': 'c'}).verticalImagePath, isEmpty);
  });

  test('resolvedVerticalArt separa asset local e URL assinada', () {
    const asset =
        'assets/demo/parceiros/verticais/minos-freak-circus-vertical.jpg';
    final local = resolvedVerticalArt(asset, {asset: asset});
    expect(local.asset, asset);
    expect(local.url, isEmpty);

    const path = 'casa/sala/vertical.jpg';
    const signed =
        'https://x.supabase.co/storage/v1/object/sign/room-photos/casa/sala/vertical.jpg?token=t';
    final remote = resolvedVerticalArt(path, {path: signed});
    expect(remote.asset, isEmpty);
    expect(remote.url, signed);
    expect(resolvedVerticalArt('', const {}).path, isEmpty);
  });
}
