import 'package:supabase_flutter/supabase_flutter.dart';

/// Bucket PRIVADO onde a casa sobe as fotos das salas (app Parceiro).
const roomPhotosBucket = 'room-photos';

/// Quantas fotos de cada sala entram no app. Segura o tamanho da resposta.
const maxRoomPhotosPerRoom = 6;

/// Validade de cada URL assinada. Curta de propósito: o bucket continua
/// privado e quem não tem acesso pelo RLS nem recebe a URL.
const roomPhotoUrlTtl = Duration(hours: 1);

/// A URL é renovada quando faltar menos que isto para vencer. Reusar a mesma
/// URL entre as leituras também deixa o cache de imagem do Flutter valer.
const roomPhotoUrlRenewMargin = Duration(minutes: 10);

/// Lê `room_photos` e devolve as fotos de cada sala em URLs assinadas.
///
/// Quem pode ver o quê é o RLS que já existe: `room_photos_select` e
/// `room_photos_storage_read` só liberam fotos de casas aprovadas (ou da
/// própria casa e do admin). Uma casa fora da vitrine não devolve linha nem
/// URL. Qualquer falha devolve vazio, e o app cai na imagem do tema.
class RoomPhotoUrls {
  RoomPhotoUrls({
    required this.readRows,
    required this.sign,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  factory RoomPhotoUrls.fromClient(SupabaseClient client) {
    return RoomPhotoUrls(
      readRows: (roomIds) async {
        final rows = await client
            .from('room_photos')
            .select('room_id, storage_path, sort_order, created_at')
            .inFilter('room_id', roomIds);
        return [for (final row in rows) Map<String, dynamic>.from(row)];
      },
      sign: (paths, ttl) async {
        final results = await client.storage
            .from(roomPhotosBucket)
            .createSignedUrlsResult(paths, ttl.inSeconds);
        return {
          for (final result in results)
            if (result is SignedUrlSuccess) result.path: result.signedUrl,
        };
      },
    );
  }

  /// Linhas de `room_photos` das salas pedidas.
  final Future<List<Map<String, dynamic>>> Function(List<String> roomIds)
  readRows;

  /// Caminho no bucket → URL assinada. Caminho que falhar fica de fora.
  final Future<Map<String, String>> Function(List<String> paths, Duration ttl)
  sign;

  final DateTime Function() _clock;
  final Map<String, _Signed> _signed = {};

  /// Esquece as URLs já assinadas. O puxar para atualizar chama isto antes
  /// de reler as telas, para as fotos virem com URL nova, mesmo que a antiga
  /// ainda tenha tempo de validade (foto que não carregou, URL perdida).
  void clearCache() => _signed.clear();

  /// Resolve caminhos `assets/...` e objetos do bucket, no mesmo mecanismo
  /// das fotos da sala. Falha de rede devolve o que já estava em cache.
  Future<Map<String, String>> resolvePaths(Iterable<String> paths) async {
    final unique = <String>{
      for (final path in paths)
        if (path.isNotEmpty) path,
    };
    if (unique.isEmpty) return const {};
    try {
      return await _urlsFor(unique);
    } on Object {
      return {
        for (final path in unique)
          if (path.startsWith('assets/')) path: path,
      };
    }
  }

  /// URLs por sala, na ordem de exibição. A primeira é a capa. Sala sem foto,
  /// ou qualquer erro de rede ou de permissão, fica sem entrada.
  Future<Map<String, List<String>>> forRooms(Iterable<String> roomIds) async {
    final ids = {
      for (final id in roomIds)
        if (id.isNotEmpty) id,
    }.toList();
    if (ids.isEmpty) return const {};
    try {
      final picked = pickRoomPhotoPaths(await readRows(ids));
      final urls = await _urlsFor({for (final list in picked.values) ...list});
      final result = <String, List<String>>{};
      picked.forEach((roomId, paths) {
        final list = [
          for (final path in paths)
            if (urls[path] != null) urls[path]!,
        ];
        if (list.isNotEmpty) result[roomId] = list;
      });
      return result;
    } on Object {
      return const {};
    }
  }

  Future<Map<String, String>> _urlsFor(Set<String> paths) async {
    final now = _clock();
    final fresh = <String, String>{};
    final missing = <String>[];
    for (final path in paths) {
      if (path.startsWith('assets/')) {
        fresh[path] = path;
        continue;
      }
      final known = _signed[path];
      if (known != null &&
          known.expiresAt.difference(now) > roomPhotoUrlRenewMargin) {
        fresh[path] = known.url;
      } else {
        missing.add(path);
      }
    }
    if (missing.isNotEmpty) {
      final signed = await sign(missing, roomPhotoUrlTtl);
      final expiresAt = now.add(roomPhotoUrlTtl);
      signed.forEach((path, url) {
        if (url.isEmpty) return;
        _signed[path] = _Signed(url, expiresAt);
        fresh[path] = url;
      });
    }
    return fresh;
  }
}

class _Signed {
  const _Signed(this.url, this.expiresAt);

  final String url;
  final DateTime expiresAt;
}

/// Escolhe, por sala, os caminhos das fotos na ordem de exibição.
///
/// - Ordem: `sort_order` crescente. A primeira é a capa.
/// - O Parceiro grava `sort_order` pela posição na hora de salvar e nunca
///   apaga a foto antiga. Salvar de novo deixa duas linhas na mesma posição.
///   Por posição fica uma só: a mais recente (`created_at`), e no empate o
///   caminho, para o resultado ser estável.
/// - Caminho repetido conta uma vez.
Map<String, List<String>> pickRoomPhotoPaths(
  Iterable<Map<String, dynamic>> rows, {
  int limit = maxRoomPhotosPerRoom,
}) {
  final byRoom = <String, Map<int, _PhotoRow>>{};
  for (final row in rows) {
    final roomId = _text(row['room_id']);
    final path = _text(row['storage_path']);
    if (roomId.isEmpty || path.isEmpty) continue;
    final order = _int(row['sort_order']);
    final photo = _PhotoRow(
      path: path,
      createdAt: DateTime.tryParse(_text(row['created_at'])),
    );
    final slots = byRoom.putIfAbsent(roomId, () => {});
    final current = slots[order];
    if (current == null || photo.isNewerThan(current)) slots[order] = photo;
  }
  final result = <String, List<String>>{};
  byRoom.forEach((roomId, slots) {
    final orders = slots.keys.toList()..sort();
    final seen = <String>{};
    final paths = <String>[
      for (final order in orders)
        if (seen.add(slots[order]!.path)) slots[order]!.path,
    ];
    if (paths.isNotEmpty) result[roomId] = paths.take(limit).toList();
  });
  return result;
}

class _PhotoRow {
  const _PhotoRow({required this.path, required this.createdAt});

  final String path;
  final DateTime? createdAt;

  bool isNewerThan(_PhotoRow other) {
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
    return path.compareTo(other.path) > 0;
  }
}

String _text(Object? value) => value is String ? value : '';

int _int(Object? value) => value is num ? value.toInt() : 0;

/// Separa o que [RoomPhotoUrls.forRooms] devolve.
///
/// Caminho `assets/` é arquivo do app. O restante é URL assinada da casa.
({List<String> photoAssets, List<String> photoUrls}) splitRoomPhotoSources(
  Iterable<String> paths,
) {
  final photoAssets = <String>[];
  final photoUrls = <String>[];
  for (final path in paths) {
    if (path.isEmpty) continue;
    if (path.startsWith('assets/')) {
      photoAssets.add(path);
    } else {
      photoUrls.add(path);
    }
  }
  return (photoAssets: photoAssets, photoUrls: photoUrls);
}

/// Arte vertical já resolvida: asset local ou URL assinada.
({String path, String asset, String url}) resolvedVerticalArt(
  String path,
  Map<String, String> resolved,
) {
  if (path.isEmpty) return (path: '', asset: '', url: '');
  if (path.startsWith('assets/')) {
    return (path: path, asset: path, url: '');
  }
  final url = resolved[path] ?? '';
  if (url.startsWith('assets/')) {
    return (path: path, asset: url, url: '');
  }
  return (path: path, asset: '', url: url);
}
