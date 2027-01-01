import 'dart:math';

import 'package:scapematch/core/mode/app_mode.dart';

/// Host oficial só entra no binário real. A demonstração não pode citar
/// `supabase.co`; o compilador corta este ramo quando `APP_MODE=demo`.
const _compileOfficialAvatarHost = kAppMode == AppMode.real;

/// Nome novo do objeto: 32 hex aleatórios (128 bits) e `.jpg`.
///
/// O caminho antigo `<uid>/avatar.jpg` era previsível: quem soubesse o uuid
/// abria a foto. Com o nome aleatório, a URL só chega a quem o servidor
/// entrega o avatar_url.
String randomAvatarObjectName([Random? random]) {
  final source = random ?? Random.secure();
  final hex = StringBuffer();
  for (var i = 0; i < 16; i++) {
    hex.write(source.nextInt(256).toRadixString(16).padLeft(2, '0'));
  }
  return '$hex.jpg';
}

/// URL pública da própria foto. [objectName] é o nome aleatório; sem ele,
/// o legado `avatar.jpg` (com [version] como cache-buster).
String profileAvatarUrl({
  required String userId,
  int? version,
  String objectName = 'avatar.jpg',
}) {
  if (!_compileOfficialAvatarHost) return '';
  final query = version == null ? '' : '?v=$version';
  return 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/$userId/$objectName$query';
}

/// Nula quando o texto não é a foto deste projeto, neste formato.
///
/// Um domínio externo com o mesmo sufixo não entra: ele capturaria o IP
/// de quem abre o grupo. Na demonstração sempre nula.
String? trustedAvatarUrl(String? raw) {
  if (!_compileOfficialAvatarHost) return null;
  final value = raw?.trim() ?? '';
  final official = RegExp(
    '^https://eujlhicairvksvmssruz\\.supabase\\.co/storage/v1/object/public/avatars/'
    '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
    r'/(avatar|[0-9a-f]{32})\.jpg(\?v=[0-9]{1,16})?$',
  );
  if (!official.hasMatch(value)) return null;
  return value;
}
