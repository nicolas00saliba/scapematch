import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PartnerTotpEnrollment {
  const PartnerTotpEnrollment({required this.factorId, required this.secret});

  final String factorId;

  /// Chave para digitar no autenticador. Não é conta PagBank.
  final String secret;
}

abstract class PartnerAccountMfa {
  Future<bool> hasVerifiedTotp();

  /// Nulo quando a senha e o código conferiram.
  Future<String?> reauthenticate({
    required String email,
    required String password,
    required String totp,
  });

  Future<PartnerTotpEnrollment?> beginEnroll();

  /// Nulo quando o código do cadastro conferiu.
  Future<String?> confirmEnroll({
    required String factorId,
    required String code,
  });
}

class MemoryPartnerAccountMfa implements PartnerAccountMfa {
  MemoryPartnerAccountMfa({this.enrolled = true});

  bool enrolled;
  var confirmed = false;

  @override
  Future<bool> hasVerifiedTotp() async => enrolled;

  @override
  Future<String?> reauthenticate({
    required String email,
    required String password,
    required String totp,
  }) async {
    if (password.trim().length < 4) return 'Informe a senha de novo.';
    if (totp.trim().length != 6) return 'Informe o código do autenticador.';
    confirmed = true;
    return null;
  }

  @override
  Future<PartnerTotpEnrollment?> beginEnroll() async {
    return const PartnerTotpEnrollment(
      factorId: 'factor-teste',
      secret: 'TESTSECRETO',
    );
  }

  @override
  Future<String?> confirmEnroll({
    required String factorId,
    required String code,
  }) async {
    if (code.trim().length != 6) return 'Informe o código do autenticador.';
    enrolled = true;
    confirmed = true;
    return null;
  }
}

Future<bool> partnerHasVerifiedTotp() async {
  try {
    final factors = await scapeSupabase.auth.mfa.listFactors();
    return factors.totp.any((factor) => factor.status == FactorStatus.verified);
  } on Object {
    return false;
  }
}

/// Mesmo passo do saque: senha e, se houver autenticador, o código.
/// [totpRequired] recusa seguir sem fator verificado.
Future<String?> reauthenticatePartner({
  required String email,
  required String password,
  String? totp,
  bool totpRequired = false,
}) async {
  try {
    await scapeSupabase.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
    final factors = await scapeSupabase.auth.mfa.listFactors();
    final verified = factors.totp
        .where((factor) => factor.status == FactorStatus.verified)
        .toList();
    if (verified.isEmpty) {
      if (totpRequired) {
        return 'Cadastre o autenticador antes de trocar a conta PagBank.';
      }
      return null;
    }
    final code = totp?.trim() ?? '';
    if (code.length != 6) return 'Informe o código do autenticador.';
    final challenge = await scapeSupabase.auth.mfa.challenge(
      factorId: verified.first.id,
    );
    await scapeSupabase.auth.mfa.verify(
      factorId: verified.first.id,
      challengeId: challenge.id,
      code: code,
    );
    return null;
  } on Object {
    return 'Não foi possível confirmar que é você.';
  }
}

class SupabasePartnerAccountMfa implements PartnerAccountMfa {
  @override
  Future<bool> hasVerifiedTotp() => partnerHasVerifiedTotp();

  @override
  Future<String?> reauthenticate({
    required String email,
    required String password,
    required String totp,
  }) {
    return reauthenticatePartner(
      email: email,
      password: password,
      totp: totp,
      totpRequired: true,
    );
  }

  @override
  Future<PartnerTotpEnrollment?> beginEnroll() async {
    try {
      final factors = await scapeSupabase.auth.mfa.listFactors();
      for (final factor in factors.all) {
        if (factor.factorType == FactorType.totp &&
            factor.status == FactorStatus.unverified) {
          await scapeSupabase.auth.mfa.unenroll(factor.id);
        }
      }
      final enrolled = await scapeSupabase.auth.mfa.enroll(
        factorType: FactorType.totp,
        issuer: 'EscapeMatch',
        friendlyName: 'EscapeMatch Parceiro',
      );
      final secret = enrolled.totp?.secret.trim() ?? '';
      if (secret.isEmpty) return null;
      return PartnerTotpEnrollment(factorId: enrolled.id, secret: secret);
    } on Object {
      return null;
    }
  }

  @override
  Future<String?> confirmEnroll({
    required String factorId,
    required String code,
  }) async {
    final trimmed = code.trim();
    if (trimmed.length != 6) return 'Informe o código do autenticador.';
    try {
      final challenge = await scapeSupabase.auth.mfa.challenge(
        factorId: factorId,
      );
      await scapeSupabase.auth.mfa.verify(
        factorId: factorId,
        challengeId: challenge.id,
        code: trimmed,
      );
      return null;
    } on Object {
      return 'Não foi possível confirmar que é você.';
    }
  }
}

final partnerAccountMfaProvider = Provider<PartnerAccountMfa>((ref) {
  if (ref.watch(backendPlanProvider).connectsSupabase) {
    return SupabasePartnerAccountMfa();
  }
  return MemoryPartnerAccountMfa();
});
