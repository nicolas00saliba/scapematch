import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/features/account/domain/current_user.dart';
import 'package:scapematch/features/auth/domain/auth_repository.dart';
import 'package:scapematch/features/cities/presentation/selected_city_controller.dart';
import 'package:scapematch/providers/repositories.dart';

/// Sessão atual. Nulo é visitante. O app de exemplo começa com Nícolas.
final authSessionProvider = NotifierProvider<AuthController, CurrentUser?>(
  AuthController.new,
);

class AuthController extends Notifier<CurrentUser?> {
  static const _retryWaits = <Duration>[
    Duration(milliseconds: 250),
    Duration(milliseconds: 700),
    Duration(milliseconds: 1400),
  ];

  var _hydrateGen = 0;
  Future<void>? _hydrating;

  @override
  CurrentUser? build() {
    final user = ref.watch(authRepositoryProvider).signedInUser;
    if (user != null) {
      Future<void>.microtask(hydrateProfile);
    }
    return user;
  }

  /// Busca o perfil sem travar o primeiro quadro. Falha de rede tenta de novo
  /// poucas vezes e não apaga o que já estava na sessão.
  Future<void> hydrateProfile() {
    return _hydrating ??= _hydrate().whenComplete(() => _hydrating = null);
  }

  Future<void> retryProfileIfNeeded() async {
    final repo = ref.read(authRepositoryProvider);
    if (repo.signedInUser == null || repo.profileConfirmed) return;
    await hydrateProfile();
  }

  Future<void> _hydrate() async {
    final gen = ++_hydrateGen;
    final repo = ref.read(authRepositoryProvider);
    await repo.prepare();
    if (!ref.mounted || gen != _hydrateGen) return;
    _publish(repo);
    for (var attempt = 0; attempt <= _retryWaits.length; attempt++) {
      if (!ref.mounted || gen != _hydrateGen) return;
      if (repo.signedInUser == null) {
        state = null;
        return;
      }
      await repo.refresh();
      if (!ref.mounted || gen != _hydrateGen) return;
      _publish(repo);
      if (repo.profileConfirmed || repo.signedInUser == null) return;
      if (attempt == _retryWaits.length) return;
      await Future<void>.delayed(_retryWaits[attempt]);
    }
  }

  void _publish(AuthRepository repo) {
    final next = repo.signedInUser;
    if (next == null) {
      state = null;
      return;
    }
    // Sempre publica de novo: a Conta precisa saber que o servidor confirmou
    // mesmo quando nome, foto e usuário não mudaram.
    state = next.copyWith();
  }

  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    final error = await repo.signIn(email: email, password: password);
    await repo.refresh();
    state = repo.signedInUser;
    _rememberCity();
    return error;
  }

  Future<String?> signUp({
    required String name,
    required String email,
    required String password,
    required DateTime birthDate,
    required bool acceptedTerms,
    String? cityId,
    String? referralCode,
    String? phone,
    String? guardianName,
    String? guardianContact,
    bool guardianConfirmed = false,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    final error = await repo.signUp(
      name: name,
      email: email,
      password: password,
      birthDate: birthDate,
      now: ref.read(clockProvider).now(),
      acceptedTerms: acceptedTerms,
      cityId: cityId,
      referralCode: referralCode,
      phone: phone,
      guardianName: guardianName,
      guardianContact: guardianContact,
      guardianConfirmed: guardianConfirmed,
    );
    await repo.refresh();
    state = repo.signedInUser;
    _rememberCity();
    return error;
  }

  Future<String?> resendSignupEmail({required String email}) {
    return ref.read(authRepositoryProvider).resendSignupEmail(email: email);
  }

  Future<String?> requestPasswordReset({required String email}) {
    return ref.read(authRepositoryProvider).requestPasswordReset(email: email);
  }

  Future<String?> changePassword({required String password}) {
    return ref.read(authRepositoryProvider).changePassword(password: password);
  }

  Future<String?> signInWithGoogle() async {
    final repo = ref.read(authRepositoryProvider);
    final error = await repo.signInWithGoogle();
    await repo.refresh();
    state = repo.signedInUser;
    _rememberCity();
    return error;
  }

  Future<String?> completeGoogleProfile({
    required String name,
    required DateTime birthDate,
    required bool acceptedTerms,
    String? cityId,
    String? referralCode,
    String? phone,
    String? guardianName,
    String? guardianContact,
    bool guardianConfirmed = false,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    final error = await repo.completeGoogleProfile(
      name: name,
      birthDate: birthDate,
      now: ref.read(clockProvider).now(),
      acceptedTerms: acceptedTerms,
      cityId: cityId,
      referralCode: referralCode,
      phone: phone,
      guardianName: guardianName,
      guardianContact: guardianContact,
      guardianConfirmed: guardianConfirmed,
    );
    await repo.refresh();
    state = repo.signedInUser;
    _rememberCity();
    return error;
  }

  Future<String?> saveBirthDate({
    required DateTime birthDate,
    String? guardianName,
    String? guardianContact,
    bool guardianConfirmed = false,
  }) async {
    final repo = ref.read(authRepositoryProvider);
    final error = await repo.saveBirthDate(
      birthDate: birthDate,
      now: ref.read(clockProvider).now(),
      guardianName: guardianName,
      guardianContact: guardianContact,
      guardianConfirmed: guardianConfirmed,
    );
    await repo.refresh();
    state = repo.signedInUser;
    return error;
  }

  Future<void> reload() async {
    final repo = ref.read(authRepositoryProvider);
    await repo.refresh();
    state = repo.signedInUser;
  }

  Future<void> signOut() async {
    _hydrateGen += 1;
    final repo = ref.read(authRepositoryProvider);
    await repo.signOut();
    state = repo.signedInUser;
  }

  void _rememberCity() {
    final cityId = state?.cityId;
    if (cityId == null || cityId.isEmpty) return;
    ref.read(selectedCityIdProvider.notifier).select(cityId);
  }
}
