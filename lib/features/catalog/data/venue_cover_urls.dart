import 'package:supabase_flutter/supabase_flutter.dart';

/// Bucket privado das capas das casas.
const venueCoversBucket = 'venue-covers';

/// Validade de cada URL assinada. O bucket continua privado.
const venueCoverUrlTtl = Duration(hours: 1);

/// A URL é renovada quando faltar menos que isto para vencer.
const venueCoverUrlRenewMargin = Duration(minutes: 10);

/// Assina as capas que as casas subiram ao Storage.
///
/// Caminho `assets/` não passa por aqui. Falha de rede ou de permissão
/// devolve vazio, e a tela cai na capa institucional.
class VenueCoverUrls {
  VenueCoverUrls({required this.sign, DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  factory VenueCoverUrls.fromClient(SupabaseClient client) {
    return VenueCoverUrls(
      sign: (paths, ttl) async {
        final results = await client.storage
            .from(venueCoversBucket)
            .createSignedUrlsResult(paths, ttl.inSeconds);
        return {
          for (final result in results)
            if (result is SignedUrlSuccess) result.path: result.signedUrl,
        };
      },
    );
  }

  /// Caminho no bucket → URL assinada. Caminho que falhar fica de fora.
  final Future<Map<String, String>> Function(List<String> paths, Duration ttl)
  sign;

  final DateTime Function() _clock;
  final Map<String, _Signed> _signed = {};

  void clearCache() => _signed.clear();

  /// URL assinada de cada caminho de Storage pedido. Asset local e falha
  /// ficam de fora.
  Future<Map<String, String>> forPaths(Iterable<String> paths) async {
    final wanted = <String>{
      for (final path in paths)
        if (path.isNotEmpty && !path.startsWith('assets/')) path,
    }.toList();
    if (wanted.isEmpty) return const {};
    final now = _clock();
    final missing = <String>[];
    final found = <String, String>{};
    for (final path in wanted) {
      final cached = _signed[path];
      if (cached != null &&
          cached.expiresAt.difference(now) > venueCoverUrlRenewMargin) {
        found[path] = cached.url;
      } else {
        missing.add(path);
      }
    }
    if (missing.isEmpty) return found;
    try {
      final signed = await sign(missing, venueCoverUrlTtl);
      final expires = now.add(venueCoverUrlTtl);
      signed.forEach((path, url) {
        if (url.startsWith('https://')) {
          _signed[path] = _Signed(url, expires);
          found[path] = url;
        }
      });
    } on Object {
      // Sem URL, a tela mostra a capa institucional.
    }
    return found;
  }
}

class _Signed {
  const _Signed(this.url, this.expiresAt);

  final String url;
  final DateTime expiresAt;
}
