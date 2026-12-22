import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/features/partner/data/room_photo_sync.dart';

const house = 'casa';
const room = 'sala';

StoredRoomPhoto row(String id, int order, {int minute = 0, String? path}) {
  return StoredRoomPhoto(
    id: id,
    storagePath: path ?? '$house/$room/$id.jpg',
    sortOrder: order,
    createdAt: DateTime.utc(2026, 12, 8, 21, minute),
  );
}

DesiredRoomPhoto saved(StoredRoomPhoto photo) {
  return DesiredRoomPhoto(
    pictureId: 'saved-${photo.id}',
    bytes: Uint8List.fromList([1]),
    storedPath: photo.storagePath,
    storedRowId: photo.id,
  );
}

DesiredRoomPhoto fresh(String id) {
  return DesiredRoomPhoto(pictureId: id, bytes: Uint8List.fromList([2]));
}

RoomPhotoSyncPlan plan(
  List<StoredRoomPhoto> existing,
  List<DesiredRoomPhoto> desired,
) {
  return planRoomPhotoSync(
    houseId: house,
    roomId: room,
    existing: existing,
    desired: desired,
  );
}

class _Store implements RoomPhotoStore {
  _Store(this.rows, {this.failUpload = false, this.failRemove = false});

  final List<StoredRoomPhoto> rows;
  final bool failUpload;
  final bool failRemove;
  final log = <String>[];

  @override
  Future<List<StoredRoomPhoto>> readRows(String roomId) async => rows;

  @override
  Future<void> upload(String path, Uint8List bytes) async {
    log.add('upload $path');
    if (failUpload) throw StateError('falhou');
  }

  @override
  Future<void> insertRow({
    required String roomId,
    required String path,
    required int sortOrder,
  }) async {
    log.add('insert $path @$sortOrder');
  }

  @override
  Future<void> setSortOrder(String rowId, int sortOrder) async {
    log.add('move $rowId @$sortOrder');
  }

  @override
  Future<void> deleteRows(List<String> rowIds) async {
    log.add('deleteRows ${rowIds.join(',')}');
  }

  @override
  Future<void> removeFiles(List<String> paths) async {
    log.add('removeFiles ${paths.join(',')}');
    if (failRemove) throw StateError('falhou');
  }
}

class _MemStore implements RoomPhotoStore {
  _MemStore(this.rows);

  final List<StoredRoomPhoto> rows;
  final files = <String>{};
  bool failDeleteRows = false;
  bool failFinalMoves = false;
  int _n = 0;
  int _clock = 0;

  List<String> snapshot() => [
    for (final r in rows) '${r.id}:${r.storagePath}@${r.sortOrder}',
  ];

  @override
  Future<List<StoredRoomPhoto>> readRows(String roomId) async => [...rows];

  @override
  Future<void> upload(String path, Uint8List bytes) async => files.add(path);

  @override
  Future<void> insertRow({
    required String roomId,
    required String path,
    required int sortOrder,
  }) async {
    _n++;
    _clock++;
    rows.add(
      StoredRoomPhoto(
        id: 'novo$_n',
        storagePath: path,
        sortOrder: sortOrder,
        createdAt: DateTime.utc(2026, 12, 9, 0, _clock),
      ),
    );
  }

  @override
  Future<void> setSortOrder(String rowId, int sortOrder) async {
    if (failFinalMoves && sortOrder < roomPhotoStagingSortOrder) {
      throw StateError('reorder falhou');
    }
    final index = rows.indexWhere((r) => r.id == rowId);
    final old = rows[index];
    rows[index] = StoredRoomPhoto(
      id: old.id,
      storagePath: old.storagePath,
      sortOrder: sortOrder,
      createdAt: old.createdAt,
    );
  }

  @override
  Future<void> deleteRows(List<String> rowIds) async {
    if (failDeleteRows) throw StateError('delete falhou');
    rows.removeWhere((r) => rowIds.contains(r.id));
  }

  @override
  Future<void> removeFiles(List<String> paths) async =>
      files.removeAll(paths);
}

Future<void> _sync(_MemStore store, List<DesiredRoomPhoto> desired) async {
  final plan = planRoomPhotoSync(
    houseId: house,
    roomId: room,
    existing: await store.readRows(room),
    desired: desired,
  );
  await applyRoomPhotoSync(store, plan, roomId: room);
}


void main() {
  test('caminho da arte vertical fica em vertical.jpg da sala', () {
    expect(
      roomVerticalArtObjectPath('casa', 'sala'),
      'casa/sala/vertical.jpg',
    );
    expect(roomVerticalArtIsBucketPath('casa/sala/vertical.jpg'), isTrue);
    expect(
      roomVerticalArtIsBucketPath(
        'assets/demo/parceiros/verticais/minos-freak-circus-vertical.jpg',
      ),
      isFalse,
    );
  });

  group('fotos visíveis', () {
    test('duplicadas na mesma posição: mostra a mais recente', () {
      final older = row('a', 0, minute: 7);
      final newer = row('b', 0, minute: 9);
      expect(visibleRoomPhotos([older, newer]), [newer]);
    });

    test('posições diferentes aparecem em ordem', () {
      final second = row('b', 1);
      final first = row('a', 0);
      expect(visibleRoomPhotos([second, first]), [first, second]);
    });
  });

  group('plano', () {
    test('foto que não mudou não sobe de novo (caso da Ninja)', () {
      final older = row('a', 0, minute: 7);
      final newer = row('b', 0, minute: 9);
      final result = plan([older, newer], [saved(newer)]);
      expect(result.isEmpty, isTrue);
      expect(result.deleteRowIds, isEmpty, reason: 'não limpa duplicada');
    });

    test('sala nova com foto nova: sobe e grava na posição 0', () {
      final result = plan([], [fresh('pic-1')]);
      expect(result.uploads.single.path, '$house/$room/pic-1.jpg');
      expect(result.inserts.single.sortOrder, 0);
      expect(result.deleteRowIds, isEmpty);
    });

    test('foto trocada: sobe a nova e só depois apaga a antiga', () {
      final old = row('a', 0);
      final result = plan([old], [fresh('pic-2')]);
      expect(result.uploads.single.path, '$house/$room/pic-2.jpg');
      expect(result.inserts.single.sortOrder, 0);
      expect(result.deleteRowIds, ['a']);
      expect(result.deletePaths, [old.storagePath]);
    });

    test('foto removida: apaga a linha e o arquivo', () {
      final a = row('a', 0);
      final b = row('b', 1);
      final result = plan([a, b], [saved(a)]);
      expect(result.uploads, isEmpty);
      expect(result.deleteRowIds, ['b']);
      expect(result.deletePaths, [b.storagePath]);
      expect(result.finalMoves, isEmpty);
    });

    test('todas removidas: apaga todas', () {
      final a = row('a', 0);
      final b = row('b', 1);
      final result = plan([a, b], []);
      expect(result.deleteRowIds.toSet(), {'a', 'b'});
    });

    test('remover a foto visível leva junto a duplicada antiga dela', () {
      final older = row('a', 0, minute: 7);
      final newer = row('b', 0, minute: 9);
      final result = plan([older, newer], []);
      expect(result.deleteRowIds.toSet(), {'a', 'b'});
      expect(result.deletePaths.toSet(), {
        older.storagePath,
        newer.storagePath,
      });
    });

    test('trocar a ordem renumera sem subir nada', () {
      final a = row('a', 0);
      final b = row('b', 1);
      final result = plan([a, b], [saved(b), saved(a)]);
      expect(result.uploads, isEmpty);
      expect(result.inserts, isEmpty);
      expect(result.deleteRowIds, isEmpty);
      expect(
        {for (final m in result.finalMoves) m.id: m.sortOrder},
        {'b': 0, 'a': 1},
      );
      for (final m in result.staging) {
        expect(m.sortOrder, greaterThanOrEqualTo(roomPhotoStagingSortOrder));
      }
    });

    test('a duplicada acompanha a posição da foto visível', () {
      final shadow = row('s', 0, minute: 1);
      final a = row('a', 0, minute: 5);
      final b = row('b', 1);
      final result = plan([shadow, a, b], [saved(b), saved(a)]);
      expect(
        {for (final m in result.finalMoves) m.id: m.sortOrder},
        {'b': 0, 'a': 1, 's': 1},
      );
      expect(result.deleteRowIds, isEmpty);
    });

    test('foto nova na frente empurra a salva sem subir a salva', () {
      final a = row('a', 0);
      final result = plan([a], [fresh('pic-9'), saved(a)]);
      expect(result.uploads.single.path, '$house/$room/pic-9.jpg');
      expect(result.inserts.single.sortOrder, 0);
      expect(result.finalMoves.single.id, 'a');
      expect(result.finalMoves.single.sortOrder, 1);
      expect(result.deleteRowIds, isEmpty);
    });

    test('arquivo usado por outra linha que fica não é apagado', () {
      final shared = '$house/$room/igual.jpg';
      final a = row('a', 0, path: shared);
      final b = row('b', 1, path: shared);
      final result = plan([a, b], [saved(a)]);
      expect(result.deleteRowIds, ['b']);
      expect(result.deletePaths, isEmpty);
    });
  });

  group('ordem das operações', () {
    test('envia a nova antes de mexer nas linhas e apaga por último', () async {
      final a = row('a', 0);
      final b = row('b', 1);
      final store = _Store([a, b]);
      final result = plan([a, b], [saved(b), fresh('pic-3')]);
      await applyRoomPhotoSync(store, result, roomId: room);
      expect(store.log, [
        'upload $house/$room/pic-3.jpg',
        'move b @$roomPhotoStagingSortOrder',
        'insert $house/$room/pic-3.jpg @1',
        'move b @0',
        'deleteRows a',
        'removeFiles ${a.storagePath}',
      ]);
    });

    test('envio que falha não apaga nada', () async {
      final a = row('a', 0);
      final store = _Store([a], failUpload: true);
      final result = plan([a], [fresh('pic-3')]);
      await expectLater(
        applyRoomPhotoSync(store, result, roomId: room),
        throwsStateError,
      );
      expect(store.log, ['upload $house/$room/pic-3.jpg']);
    });

    test('renumerar passa por posição temporária antes da final', () async {
      final a = row('a', 0);
      final b = row('b', 1);
      final store = _Store([a, b]);
      await applyRoomPhotoSync(
        store,
        plan([a, b], [saved(b), saved(a)]),
        roomId: room,
      );
      final stagingEnd = store.log.indexWhere(
        (line) =>
            !line.contains('@$roomPhotoStagingSortOrder') &&
            !line.contains('@${roomPhotoStagingSortOrder + 1}'),
      );
      expect(stagingEnd, 2);
      expect(store.log.sublist(2).toSet(), {'move b @0', 'move a @1'});
    });

    test('arquivo que não sai do bucket não derruba o salvar', () async {
      final a = row('a', 0);
      final store = _Store([a], failRemove: true);
      await applyRoomPhotoSync(store, plan([a], []), roomId: room);
      expect(store.log, ['deleteRows a', 'removeFiles ${a.storagePath}']);
    });
  });

  group('falha parcial', () {
    test('salvar → falha parcial → salvar de novo não duplica', () async {
      final store = _MemStore([])..failDeleteRows = true;
      final c = fresh('pic-c');
      // Sala nova: a foto sobe e a linha entra; nada a apagar.
      await _sync(store, [c]);
      expect(store.rows, hasLength(1));

      // Troca por outra foto nova; a linha antiga não consegue sair.
      final d = fresh('pic-d');
      await expectLater(_sync(store, [d]), throwsStateError);
      expect(store.rows, hasLength(2), reason: 'falha parcial deixa as duas');

      // Próximo salvar, com o rascunho ainda sem marca de salvo: a foto nova
      // não é gravada outra vez. A linha antiga, que não saiu, fica como
      // duplicada escondida na mesma posição (limpeza proposta à parte).
      store.failDeleteRows = false;
      await _sync(store, [d]);
      expect(store.rows, hasLength(2));
      expect(
        store.rows.where((r) => r.storagePath == '$house/$room/pic-d.jpg'),
        hasLength(1),
      );
      expect(visibleRoomPhotos(store.rows).single.storagePath,
          '$house/$room/pic-d.jpg');
    });

    test('rascunho sem marca cuja foto já foi gravada não grava de novo', () async {
      final store = _MemStore([]);
      final c = fresh('pic-c');
      await _sync(store, [c]);
      final before = store.snapshot();
      await _sync(store, [c]);
      expect(store.snapshot(), before);
    });

    test('falha depois do staging: o próximo salvar normaliza as posições', () async {
      final a = row('a', 0);
      final b = row('b', 1);
      final store = _MemStore([a, b])..failFinalMoves = true;
      await expectLater(_sync(store, [saved(b), saved(a)]), throwsStateError);
      expect(
        store.rows.every((r) => r.sortOrder >= roomPhotoStagingSortOrder),
        isTrue,
      );

      store.failFinalMoves = false;
      await _sync(store, [saved(b), saved(a)]);
      expect(
        {for (final r in store.rows) r.id: r.sortOrder},
        {'b': 0, 'a': 1},
      );
    });
  });
}
