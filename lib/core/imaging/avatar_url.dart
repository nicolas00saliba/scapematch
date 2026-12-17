/// Host oficial do Storage do EscapeMatch. Foto de perfil não aceita outro.
const avatarPublicHost = 'https://eujlhicairvksvmssruz.supabase.co';

final _trustedAvatar = RegExp(
  '^https://eujlhicairvksvmssruz\\.supabase\\.co/storage/v1/object/public/avatars/'
  '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}'
  r'/avatar\.jpg(\?v=[0-9]{1,16})?$',
);

/// URL pública da própria foto, com cache-buster. O arquivo continua `avatar.jpg`.
String profileAvatarUrl({required String userId, required int version}) {
  return '$avatarPublicHost/storage/v1/object/public/avatars/$userId/avatar.jpg?v=$version';
}

/// Nula quando o texto não é a foto deste projeto, neste formato.
///
/// Um domínio externo com o mesmo sufixo não entra: ele capturaria o IP
/// de quem abre o grupo.
String? trustedAvatarUrl(String? raw) {
  final value = raw?.trim() ?? '';
  if (!_trustedAvatar.hasMatch(value)) return null;
  return value;
}
