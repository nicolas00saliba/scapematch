import 'package:scapematch/core/mode/app_mode.dart';

/// Host oficial só entra no binário real. A demonstração não pode citar
/// `supabase.co`; o compilador corta este ramo quando `APP_MODE=demo`.
const _compileOfficialAvatarHost = kAppMode == AppMode.real;

/// URL pública da própria foto, com cache-buster. O arquivo continua `avatar.jpg`.
String profileAvatarUrl({required String userId, required int version}) {
  if (!_compileOfficialAvatarHost) return '';
  return 'https://eujlhicairvksvmssruz.supabase.co/storage/v1/object/public/avatars/$userId/avatar.jpg?v=$version';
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
    r'/avatar\.jpg(\?v=[0-9]{1,16})?$',
  );
  if (!official.hasMatch(value)) return null;
  return value;
}
