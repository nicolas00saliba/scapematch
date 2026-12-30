import 'package:dominio/dominio.dart';
import 'package:scapematch/core/imaging/avatar_url.dart';
import 'package:scapematch/features/account/data/profile_avatar_store.dart';
import 'package:scapematch/features/account/domain/current_user.dart';
import 'package:scapematch/core/device/install_id.dart';
import 'package:scapematch/features/auth/data/auth_messages.dart';
import 'package:scapematch/features/auth/data/auth_redirect.dart';
import 'package:scapematch/features/auth/data/google_oauth.dart';
import 'package:scapematch/features/auth/data/google_oauth_flow.dart';
import 'package:scapematch/features/auth/data/password_strength.dart';
import 'package:scapematch/features/auth/data/signup_confirmation.dart';
import 'package:scapematch/features/auth/domain/auth_repository.dart';
import 'package:scapematch/features/auth/domain/guardian_consent.dart';
import 'package:scapematch/features/auth/domain/signup_result.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/legal/legal_documents.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Conta real. O perfil nasce no gatilho `handle_new_user`.
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, {ProfileAvatarStore? avatars})
    : _avatars = avatars ?? profileAvatarStore;

  final SupabaseClient _client;
  final ProfileAvatarStore _avatars;
  CurrentUser? _profile;
  var _profileConfirmed = false;
  var _epoch = 0;

  @override
  bool get profileConfirmed => _profileConfirmed;

  @override
  Future<void> prepare() => _avatars.load();

  @override
  CurrentUser? get signedInUser {
    final user = _client.auth.currentUser;
    if (user == null) {
      _profile = null;
      _profileConfirmed = false;
      return null;
    }
    final cached = _profile;
    if (cached != null && cached.id == user.id) return cached;
    if (cached != null && cached.id != user.id) {
      _profileConfirmed = false;
    }
    return _profile = _withCachedAvatar(currentUserFromAuth(user));
  }

  @override
  Future<void> refresh() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      _profile = null;
      _profileConfirmed = false;
      return;
    }
    final epoch = _epoch;
    final userId = user.id;
    try {
      final row = await _client
          .from('profiles')
          .select(
            'display_name, birth_date, username, avatar_url, guardian_name, guardian_contact, guardian_consent_at',
          )
          .eq('id', user.id)
          .maybeSingle();
      if (!_stillCurrent(epoch, userId)) return;
      if (row == null) {
        _keepLoadedOrAuth(user);
        return;
      }
      final birth = row['birth_date'];
      final username = (row['username'] as String?)?.trim();
      final fromAuth = currentUserFromAuth(user);
      final profileBirth = birth == null
          ? null
          : DateTime.parse(birth.toString());
      final avatarUrl = _avatarUrl(row['avatar_url']);
      _profile = CurrentUser(
        id: user.id,
        displayName: (row['display_name'] as String?)?.trim().isNotEmpty == true
            ? (row['display_name'] as String).trim()
            : fromAuth.displayName,
        username: username == null || username.isEmpty ? null : username,
        birthDate: profileBirth ?? fromAuth.birthDate,
        cityId: cityIdOf(user),
        googleProfilePending:
            googleOnlyUser(user) &&
            (profileBirth == null || fromAuth.birthDate == null),
        avatarUrl: avatarUrl,
        guardianName: _text(row['guardian_name']),
        guardianContact: _text(row['guardian_contact']),
        guardianConsentAt: _time(row['guardian_consent_at']),
      );
      _profileConfirmed = true;
      await _avatars.remember(user.id, avatarUrl);
    } on Object {
      if (!_stillCurrent(epoch, userId)) return;
      _keepLoadedOrAuth(user);
    }
  }

  bool _stillCurrent(int epoch, String userId) {
    if (epoch != _epoch) return false;
    return _client.auth.currentUser?.id == userId;
  }

  void _keepLoadedOrAuth(User user) {
    final cached = _profile;
    if (cached != null && cached.id == user.id) return;
    _profile = _withCachedAvatar(currentUserFromAuth(user));
  }

  CurrentUser _withCachedAvatar(CurrentUser user) {
    final cached = _avatars.urlFor(user.id);
    if (cached == null) return user;
    return user.copyWith(avatarUrl: cached);
  }

  @override
  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      await _client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      await refresh();
      return null;
    } on Object catch (error) {
      return authErrorMessage(
        error,
        fallback: 'Não foi possível entrar agora. Tente de novo.',
      );
    }
  }

  @override
  Future<String?> signUp({
    required String name,
    required String email,
    required String password,
    required DateTime birthDate,
    required DateTime now,
    required bool acceptedTerms,
    String? cityId,
    String? referralCode,
    String? phone,
    String? guardianName,
    String? guardianContact,
    bool guardianConfirmed = false,
  }) async {
    if (!acceptedTerms) return LegalDocuments.termsRequired;
    final ageError = accountAgeError(
      birthDate: birthDate,
      now: now,
      guardian: GuardianConsent(
        name: guardianName ?? '',
        contact: guardianContact ?? '',
        confirmed: guardianConfirmed,
      ),
    );
    if (ageError != null) return ageError;
    final rejected = await rejectPassword(password);
    if (rejected != null) return rejected;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Informe o nome.';
    final phoneDigits = _phoneDigits(phone);
    try {
      final response = await _client.auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo: webAuthRedirect(),
        data: {
          'display_name': trimmed,
          'birth_date': _isoDate(birthDate),
          if (cityId != null && cityId.isNotEmpty) 'city_id': cityId,
          if (referralCode != null && referralCode.trim().isNotEmpty)
            'referral_code': referralCode.trim(),
          'phone': ?phoneDigits,
          'device_install_id': ?await InstallId.readOrCreate(),
          if (GroupRules.needsGuardian(birthDate: birthDate, now: now)) ...{
            'guardian_name': guardianName!.trim(),
            'guardian_contact': normalizeGuardianContact(guardianContact!),
            'guardian_consent': true,
          },
        },
      );
      if (response.session == null) {
        return signupAwaitingEmailConfirmation;
      }
      await _client.rpc('accept_terms', params: {'p_audience': 'player'});
      await refresh();
      return null;
    } on Object catch (error) {
      return authErrorMessage(
        error,
        fallback: 'Não foi possível criar a conta. Tente de novo.',
      );
    }
  }

  @override
  Future<String?> resendSignupEmail({required String email}) {
    return resendSignupConfirmation(
      client: _client,
      email: email,
      emailRedirectTo: webAuthRedirect(),
    );
  }

  @override
  Future<String?> requestHouseReferralCode({
    required String name,
    required String email,
  }) async {
    final trimmedName = name.trim();
    final trimmedEmail = email.trim();
    if (trimmedName.length < 2) return 'Informe o nome.';
    if (!trimmedEmail.contains('@')) return 'Informe um e-mail válido.';
    try {
      await _client.auth.signInWithOtp(
        email: trimmedEmail,
        shouldCreateUser: true,
        emailRedirectTo: webAuthRedirect(),
        data: {'display_name': trimmedName},
      );
      return null;
    } on Object catch (error) {
      return authErrorMessage(
        error,
        fallback: 'Não deu para enviar o e-mail agora. Tente de novo.',
      );
    }
  }

  @override
  Future<String?> changePassword({required String password}) async {
    if (_client.auth.currentUser == null) {
      return 'Entre para trocar a senha.';
    }
    final rejected = await rejectPassword(password);
    if (rejected != null) return rejected;
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
      return null;
    } on Object catch (error) {
      return authErrorMessage(
        error,
        fallback: 'Não foi possível trocar a senha. Tente de novo.',
      );
    }
  }

  @override
  Future<String?> requestPasswordReset({required String email}) async {
    final trimmed = email.trim();
    if (!trimmed.contains('@')) return 'Informe um e-mail válido.';
    try {
      await _client.auth.resetPasswordForEmail(
        trimmed,
        redirectTo: webAuthRedirect(),
      );
      return null;
    } on Object catch (error) {
      if (authResetLooksAbsent(error)) return null;
      return authErrorMessage(
        error,
        fallback: 'Não foi possível enviar o e-mail. Tente de novo.',
      );
    }
  }

  @override
  Future<String?> signInWithGoogle() => startGoogleOAuth(_client.auth);

  @override
  Future<String?> completeGoogleProfile({
    required String name,
    required DateTime birthDate,
    required DateTime now,
    required bool acceptedTerms,
    String? cityId,
    String? referralCode,
    String? phone,
    String? guardianName,
    String? guardianContact,
    bool guardianConfirmed = false,
  }) async {
    if (!acceptedTerms) return LegalDocuments.termsRequired;
    final ageError = accountAgeError(
      birthDate: birthDate,
      now: now,
      guardian: GuardianConsent(
        name: guardianName ?? '',
        contact: guardianContact ?? '',
        confirmed: guardianConfirmed,
      ),
    );
    if (ageError != null) return ageError;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Informe o nome.';
    if (trimmed.length > 80) {
      return 'O nome pode ter no máximo 80 caracteres.';
    }
    final user = _client.auth.currentUser;
    if (user == null) return 'Entre para concluir o cadastro.';
    final phoneDigits = _phoneDigits(phone);
    if (phone != null && phone.trim().isNotEmpty && phoneDigits == null) {
      return 'Informe o telefone com DDD, só números.';
    }
    final referral = referralCode?.trim();
    final iso = _isoDate(birthDate);
    try {
      if (referral != null && referral.isNotEmpty) {
        final status = await _client.rpc(
          'claim_referral_code',
          params: {'p_code': referral},
        );
        final claim = referralClaimMessage('${status ?? 'invalid'}');
        if (claim != null) return claim;
      }
      await _client.rpc('accept_terms', params: {'p_audience': 'player'});
      final teen = GroupRules.needsGuardian(birthDate: birthDate, now: now);
      await _client
          .from('profiles')
          .update({
            'display_name': trimmed,
            'birth_date': iso,
            if (teen) ...{
              'guardian_name': guardianName!.trim(),
              'guardian_contact': normalizeGuardianContact(guardianContact!),
              'guardian_consent_at': now.toUtc().toIso8601String(),
            },
          })
          .eq('id', user.id);
      await _client.auth.updateUser(
        UserAttributes(
          data: {
            'display_name': trimmed,
            'birth_date': iso,
            if (teen) ...{
              'guardian_name': guardianName!.trim(),
              'guardian_contact': normalizeGuardianContact(guardianContact!),
              'guardian_consent': true,
            },
            if (cityId != null && cityId.isNotEmpty) 'city_id': cityId,
            'phone': ?phoneDigits,
            if (referral != null && referral.isNotEmpty)
              'referral_code': referral,
            'device_install_id': ?await InstallId.readOrCreate(),
          },
        ),
      );
      try {
        await _client.rpc('apply_signup_meta');
      } on Object {
        // Telefone e aparelho são opcionais. Sem a migração, o cadastro
        // obrigatório já ficou no perfil e no aceite.
      }
      await refresh();
      return null;
    } on Object catch (error) {
      return authErrorMessage(
        error,
        fallback: 'Não foi possível concluir o cadastro. Tente de novo.',
      );
    }
  }

  @override
  String get suggestedName {
    final user = _client.auth.currentUser;
    return suggestedOAuthName(user?.userMetadata, user?.email);
  }

  @override
  String? get sessionEmail => _client.auth.currentUser?.email;

  @override
  List<LegalAcceptance> get acceptances => const [];

  @override
  Future<String?> saveBirthDate({
    required DateTime birthDate,
    required DateTime now,
    String? guardianName,
    String? guardianContact,
    bool guardianConfirmed = false,
  }) async {
    final ageError = accountAgeError(
      birthDate: birthDate,
      now: now,
      guardian: GuardianConsent(
        name: guardianName ?? '',
        contact: guardianContact ?? '',
        confirmed: guardianConfirmed,
      ),
    );
    if (ageError != null) return ageError;
    final user = _client.auth.currentUser;
    if (user == null) {
      return 'Entre para informar a data de nascimento.';
    }
    final iso = _isoDate(birthDate);
    final teen = GroupRules.needsGuardian(birthDate: birthDate, now: now);
    try {
      await _client
          .from('profiles')
          .update({
            'birth_date': iso,
            if (teen) ...{
              'guardian_name': guardianName!.trim(),
              'guardian_contact': normalizeGuardianContact(guardianContact!),
              'guardian_consent_at': now.toUtc().toIso8601String(),
            },
          })
          .eq('id', user.id);
      await _client.auth.updateUser(
        UserAttributes(
          data: {
            'birth_date': iso,
            if (teen) ...{
              'guardian_name': guardianName!.trim(),
              'guardian_contact': normalizeGuardianContact(guardianContact!),
              'guardian_consent': true,
            },
          },
        ),
      );
      await refresh();
      return null;
    } on Object catch (error) {
      return authErrorMessage(
        error,
        fallback:
            'Não foi possível gravar a data de nascimento. Tente de novo.',
      );
    }
  }

  @override
  Future<String?> saveAvatarUrl(String? url) async {
    final user = _client.auth.currentUser;
    if (user == null) return 'Entre na conta para trocar a foto.';
    final clean = url?.trim();
    _epoch += 1;
    try {
      await _client
          .from('profiles')
          .update({'avatar_url': clean == null || clean.isEmpty ? null : clean})
          .eq('id', user.id);
      if (clean == null || clean.isEmpty) {
        await _avatars.clear(user.id);
      }
      await refresh();
      return null;
    } on Object catch (error) {
      return authErrorMessage(
        error,
        fallback: 'Não foi possível salvar a foto. Tente de novo.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    final userId = _client.auth.currentUser?.id ?? _profile?.id;
    _epoch += 1;
    _profile = null;
    _profileConfirmed = false;
    if (userId != null) {
      await _avatars.clear(userId);
    }
    await _client.auth.signOut();
  }

  static String? _avatarUrl(Object? raw) {
    return trustedAvatarUrl(raw is String ? raw : null);
  }

  static String? _text(Object? raw) {
    final text = raw?.toString().trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }

  static DateTime? _time(Object? raw) {
    if (raw == null) return null;
    return DateTime.tryParse(raw.toString());
  }

  static String _isoDate(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}

CurrentUser currentUserFromAuth(User user) {
  final meta = user.userMetadata ?? const <String, dynamic>{};
  final name = suggestedOAuthName(meta, user.email);
  DateTime? birth;
  final rawBirth = meta['birth_date'];
  if (rawBirth is String && rawBirth.isNotEmpty) {
    birth = DateTime.tryParse(rawBirth);
  }
  final googleOnly = googleOnlyUser(user);
  return CurrentUser(
    id: user.id,
    displayName: name.length > 80 ? name.substring(0, 80) : name,
    birthDate: birth,
    cityId: cityIdOf(user),
    googleProfilePending: googleOnly && birth == null,
  );
}

/// Só a identidade Google. E-mail junto com Google é a conta que já existia.
bool googleOnlyUser(User user) {
  final identities = user.identities;
  if (identities != null && identities.isNotEmpty) {
    return googleOnlyProviders(identities.map((identity) => identity.provider));
  }
  final provider = user.appMetadata['provider'];
  if (provider is String && provider.isNotEmpty) {
    return provider == 'google';
  }
  final providers = user.appMetadata['providers'];
  if (providers is List) {
    return googleOnlyProviders(providers.whereType<String>());
  }
  return false;
}

String? _phoneDigits(String? phone) {
  if (phone == null || phone.trim().isEmpty) return null;
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (!RegExp(r'^[0-9]{10,13}$').hasMatch(digits)) return null;
  return digits;
}

String? cityIdOf(User user) {
  final value = user.userMetadata?['city_id'];
  if (value is! String || value.trim().isEmpty) return null;
  return value.trim();
}
