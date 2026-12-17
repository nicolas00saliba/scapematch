/// The person using the app right now.
///
/// There is no login yet. [sampleCurrentUser] is a stand-in so screens and
/// repositories stop hardcoding a person's name. When accounts exist, the
/// provider that returns this object should read the signed-in user and
/// keep the same fields.
class CurrentUser {
  const CurrentUser({
    required this.id,
    required this.displayName,
    this.username,
    this.birthDate,
    this.cityId,
    this.googleProfilePending = false,
    this.avatarUrl,
  });

  /// Stable id for this person. Today it is local. Tomorrow it is the
  /// account id from the auth provider.
  final String id;

  /// Name other people see on the group. The sample user is Nícolas.
  final String displayName;

  /// Usuário único, sem o @. Nulo até a pessoa escolher um.
  final String? username;

  /// Data informada no cadastro. O usuário de exemplo não tem uma.
  final DateTime? birthDate;

  /// Cidade escolhida no cadastro. O seletor da Home usa este id.
  final String? cityId;

  /// Conta só do Google que ainda não tem nascimento no perfil e no metadado.
  /// O app não abre o resto enquanto isto for verdadeiro.
  final bool googleProfilePending;

  /// Foto própria. Nula mostra o boneco branco.
  final String? avatarUrl;

  CurrentUser copyWith({Object? avatarUrl = _keepAvatar}) {
    return CurrentUser(
      id: id,
      displayName: displayName,
      username: username,
      birthDate: birthDate,
      cityId: cityId,
      googleProfilePending: googleProfilePending,
      avatarUrl: identical(avatarUrl, _keepAvatar)
          ? this.avatarUrl
          : avatarUrl as String?,
    );
  }
}

const _keepAvatar = Object();

/// Fictional signed-in user used until login replaces the provider.
const sampleCurrentUser = CurrentUser(
  id: 'user-local',
  displayName: 'Nícolas',
  username: 'nicolas',
);
