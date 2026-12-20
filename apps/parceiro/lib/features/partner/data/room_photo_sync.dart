/// Sincroniza as fotos da sala com o que a casa vê no formulário do Parceiro.
///
/// Antes, cada "Salvar" subia a foto de novo e inseria outra linha em
/// `room_photos`, sem apagar a antiga. A sala da Ninja ficou com duas linhas
/// na posição 0 e dois arquivos iguais no bucket `room-photos`.
///
/// Regras:
/// - Foto que já estava salva e continua no formulário: não sobe de novo. Só
///   o `sort_order` muda, se a casa mudou a ordem.
/// - Foto nova: o arquivo sobe antes de qualquer linha ser gravada. Se o
///   envio falha, nada é apagado.
/// - Foto tirada do formulário: a linha e o arquivo saem, mas só no fim,
///   depois que as fotos que ficam já estão gravadas.
/// - Linhas antigas na mesma posição de uma foto visível (as duplicadas) são
///   "sombras": acompanham a posição da foto visível e só saem junto com ela.
///   Este código não limpa as duplicadas que já existem.
/// - Arquivo que outra linha ainda usa nunca é apagado.
library;

import 'dart:typed_data';

/// Bucket privado das fotos das salas.
const roomPhotosBucketId = 'room-photos';

/// Primeira posição temporária usada ao renumerar. Fica longe das posições
/// reais para nenhuma linha passar por uma posição de outra no meio do
/// caminho (o app do jogador mostra uma foto por posição, a mais recente).
const roomPhotoStagingSortOrder = 1000000;

/// Linha de `public.room_photos`.
class StoredRoomPhoto {
  const StoredRoomPhoto({
    required this.id,
    required this.storagePath,
    required this.sortOrder,
    this.createdAt,
  });

  final String id;
  final String storagePath;
  final int sortOrder;
  final DateTime? createdAt;

  /// Mesma regra do app do jogador (`pickRoomPhotoPaths`): a mais recente
  /// vence; no empate, o caminho maior.
  bool isNewerThan(StoredRoomPhoto other) {
    final mine = createdAt;
    final theirs = other.createdAt;
    if (mine != null && theirs != null) {
      final compared = mine.compareTo(theirs);
      if (compared != 0) return compared > 0;
    } else if (mine != null) {
      return true;
    } else if (theirs != null) {
      return false;
    }
    return storagePath.compareTo(other.storagePath) > 0;
  }
}

/// Foto que a casa deixou no formulário, na ordem em que aparece.
class DesiredRoomPhoto {
  const DesiredRoomPhoto({
    required this.pictureId,
    required this.bytes,
    this.storedPath,
    this.storedRowId,
  });

  /// Id da foto no formulário. Vira o nome do arquivo quando ela é nova.
  final String pictureId;
  final Uint8List bytes;

  /// Caminho no bucket, se esta foto já estava salva.
  final String? storedPath;

  /// Linha de `room_photos` desta foto, se já estava salva.
  final String? storedRowId;
}

/// Caminho do arquivo de uma foto nova: `<casa>/<sala>/<foto>.jpg`.
String roomPhotoObjectPath(String houseId, String roomId, String pictureId) =>
    '$houseId/$roomId/$pictureId.jpg';

/// Arte vertical 9:16 do card: `<casa>/<sala>/vertical.jpg`.
String roomVerticalArtObjectPath(String houseId, String roomId) =>
    '$houseId/$roomId/vertical.jpg';

/// Caminho `assets/` fica no app. Qualquer outro caminho da arte vertical
/// é objeto do bucket `room-photos` e pode ser apagado pela casa.
bool roomVerticalArtIsBucketPath(String path) =>
    path.isNotEmpty && !path.startsWith('assets/');

/// Uma posição da sala: a foto visível e as sombras (duplicadas antigas).
class RoomPhotoSlot {
  RoomPhotoSlot(this.visible) : shadows = [];

  final StoredRoomPhoto visible;
  final List<StoredRoomPhoto> shadows;

  List<StoredRoomPhoto> get rows => [visible, ...shadows];
}

/// Agrupa as linhas por posição e escolhe a visível de cada uma, como o app
/// do jogador. Devolve as posições em ordem crescente de `sort_order`.
List<RoomPhotoSlot> groupRoomPhotoSlots(Iterable<StoredRoomPhoto> rows) {
  final byOrder = <int, List<StoredRoomPhoto>>{};
  for (final row in rows) {
    byOrder.putIfAbsent(row.sortOrder, () => []).add(row);
  }
  final orders = byOrder.keys.toList()..sort();
  final slots = <RoomPhotoSlot>[];
  for (final order in orders) {
    final group = byOrder[order]!;
    var visible = group.first;
    for (final row in group.skip(1)) {
      if (row.isNewerThan(visible)) visible = row;
    }
    final slot = RoomPhotoSlot(visible);
    for (final row in group) {
      if (row.id != visible.id) slot.shadows.add(row);
    }
    slots.add(slot);
  }
  return slots;
}

/// Fotos visíveis, na ordem de exibição. É o que o formulário mostra.
List<StoredRoomPhoto> visibleRoomPhotos(Iterable<StoredRoomPhoto> rows) => [
  for (final slot in groupRoomPhotoSlots(rows)) slot.visible,
];

class RoomPhotoUpload {
  const RoomPhotoUpload(this.path, this.bytes);

  final String path;
  final Uint8List bytes;
}

class RoomPhotoInsert {
  const RoomPhotoInsert(this.path, this.sortOrder);

  final String path;
  final int sortOrder;
}

class RoomPhotoRowMove {
  const RoomPhotoRowMove(this.id, this.sortOrder);

  final String id;
  final int sortOrder;
}

/// O que fazer, em ordem segura.
class RoomPhotoSyncPlan {
  const RoomPhotoSyncPlan({
    required this.uploads,
    required this.inserts,
    required this.staging,
    required this.finalMoves,
    required this.deleteRowIds,
    required this.deletePaths,
  });

  /// 1. Arquivos novos. Se um falhar, nada mais roda.
  final List<RoomPhotoUpload> uploads;

  /// Linhas que mudam de posição vão antes para posições temporárias.
  final List<RoomPhotoRowMove> staging;

  /// Linhas novas, já na posição final.
  final List<RoomPhotoInsert> inserts;

  /// Posição final de cada linha que mudou.
  final List<RoomPhotoRowMove> finalMoves;

  /// Linhas das fotos tiradas.
  final List<String> deleteRowIds;

  /// Arquivos das fotos tiradas, se nenhuma linha restante os usa.
  final List<String> deletePaths;

  bool get isEmpty =>
      uploads.isEmpty &&
      inserts.isEmpty &&
      finalMoves.isEmpty &&
      deleteRowIds.isEmpty &&
      deletePaths.isEmpty;
}

/// Posição ainda livre cuja foto visível está em [path].
RoomPhotoSlot? _freeSlotWithPath(
  List<RoomPhotoSlot> slots,
  Set<RoomPhotoSlot> used,
  String? path,
) {
  if (path == null) return null;
  for (final slot in slots) {
    if (slot.visible.storagePath == path && !used.contains(slot)) return slot;
  }
  return null;
}

/// Monta o plano para deixar a sala com as fotos [desired], nesta ordem.
RoomPhotoSyncPlan planRoomPhotoSync({
  required String houseId,
  required String roomId,
  required List<StoredRoomPhoto> existing,
  required List<DesiredRoomPhoto> desired,
}) {
  final slots = groupRoomPhotoSlots(existing);
  // Casa pela linha, não pelo caminho: duas linhas podem apontar para o
  // mesmo arquivo.
  final slotByVisibleId = <String, RoomPhotoSlot>{
    for (final slot in slots) slot.visible.id: slot,
  };
  final slotByVisiblePath = <String, RoomPhotoSlot>{};
  for (final slot in slots) {
    slotByVisiblePath.putIfAbsent(slot.visible.storagePath, () => slot);
  }

  // Cada foto desejada: posição existente que ela mantém, ou caminho novo.
  final kept = <RoomPhotoSlot?>[];
  final uploads = <RoomPhotoUpload>[];
  final inserts = <RoomPhotoInsert>[];
  final usedSlots = <RoomPhotoSlot>{};
  final usedNewPaths = <String>{};

  for (var index = 0; index < desired.length; index++) {
    final photo = desired[index];
    final stored = photo.storedPath;
    final rowId = photo.storedRowId;
    RoomPhotoSlot? slot;
    if (rowId != null) {
      slot = slotByVisibleId[rowId] ??
          _freeSlotWithPath(slots, usedSlots, stored);
    } else if (stored != null) {
      slot = slotByVisiblePath[stored];
    }
    // Rascunho sem marca de salvo, mas o arquivo com o id dele já está
    // gravado numa posição (salvar anterior parou no meio, ou a foto foi
    // salva nesta mesma tela): é a mesma foto, não sobe nem grava de novo.
    final ownPath = roomPhotoObjectPath(houseId, roomId, photo.pictureId);
    if (slot == null && rowId == null && stored == null) {
      slot = slotByVisiblePath[ownPath];
    }
    if (slot != null && usedSlots.add(slot)) {
      kept.add(slot);
      continue;
    }
    kept.add(null);
    // Foto nova, ou foto salva repetida no formulário (não deveria
    // acontecer): ganha arquivo novo com o id do formulário.
    var path = ownPath;
    if (!usedNewPaths.add(path)) {
      path = roomPhotoObjectPath(houseId, roomId, '${photo.pictureId}-$index');
      usedNewPaths.add(path);
    }
    uploads.add(RoomPhotoUpload(path, photo.bytes));
    inserts.add(RoomPhotoInsert(path, index));
  }

  // Posição final de cada linha que fica.
  final target = <String, int>{};
  for (var index = 0; index < kept.length; index++) {
    final slot = kept[index];
    if (slot == null) continue;
    for (final row in slot.rows) {
      target[row.id] = index;
    }
  }

  final staging = <RoomPhotoRowMove>[];
  final finalMoves = <RoomPhotoRowMove>[];
  var stage = roomPhotoStagingSortOrder;
  for (final row in existing) {
    final to = target[row.id];
    if (to == null || to == row.sortOrder) continue;
    staging.add(RoomPhotoRowMove(row.id, stage++));
    finalMoves.add(RoomPhotoRowMove(row.id, to));
  }

  final deleteRowIds = <String>[];
  final removedPaths = <String>[];
  for (final slot in slots) {
    if (usedSlots.contains(slot)) continue;
    for (final row in slot.rows) {
      deleteRowIds.add(row.id);
      removedPaths.add(row.storagePath);
    }
  }

  final stillUsed = <String>{
    for (final row in existing)
      if (target.containsKey(row.id)) row.storagePath,
    for (final insert in inserts) insert.path,
  };
  final deletePaths = <String>[
    for (final path in removedPaths.toSet())
      if (!stillUsed.contains(path)) path,
  ];

  return RoomPhotoSyncPlan(
    uploads: uploads,
    inserts: inserts,
    staging: staging,
    finalMoves: finalMoves,
    deleteRowIds: deleteRowIds,
    deletePaths: deletePaths,
  );
}

/// Acesso ao banco e ao bucket. Separado para testar a ordem das operações.
abstract class RoomPhotoStore {
  Future<List<StoredRoomPhoto>> readRows(String roomId);

  Future<void> upload(String path, Uint8List bytes);

  Future<void> insertRow({
    required String roomId,
    required String path,
    required int sortOrder,
  });

  Future<void> setSortOrder(String rowId, int sortOrder);

  Future<void> deleteRows(List<String> rowIds);

  Future<void> removeFiles(List<String> paths);
}

/// Aplica o plano, nesta ordem:
/// 1. envia os arquivos novos (se um falhar, nada mais roda e nada é apagado);
/// 2. tira das posições finais as linhas que vão mudar de lugar;
/// 3. grava as linhas novas, já na posição final;
/// 4. põe as linhas movidas na posição final;
/// 5. apaga as linhas das fotos tiradas;
/// 6. apaga os arquivos dessas fotos.
Future<void> applyRoomPhotoSync(
  RoomPhotoStore store,
  RoomPhotoSyncPlan plan, {
  required String roomId,
}) async {
  for (final upload in plan.uploads) {
    await store.upload(upload.path, upload.bytes);
  }
  for (final move in plan.staging) {
    await store.setSortOrder(move.id, move.sortOrder);
  }
  for (final insert in plan.inserts) {
    await store.insertRow(
      roomId: roomId,
      path: insert.path,
      sortOrder: insert.sortOrder,
    );
  }
  for (final move in plan.finalMoves) {
    await store.setSortOrder(move.id, move.sortOrder);
  }
  if (plan.deleteRowIds.isNotEmpty) {
    await store.deleteRows(plan.deleteRowIds);
  }
  if (plan.deletePaths.isNotEmpty) {
    try {
      await store.removeFiles(plan.deletePaths);
    } on Object {
      // Arquivo órfão no bucket não aparece para ninguém: a linha já saiu.
    }
  }
}
