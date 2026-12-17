import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/auth/data/google_oauth_flow.dart';
import 'package:scapematch/features/auth/data/supabase_auth_repository.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_login_freshness.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PartnerTotpEnrollment {
  const PartnerTotpEnrollment({
    required this.factorId,
    required this.secret,
    this.qrCode,
    this.uri,
  });

  final String factorId;

  /// Chave para digitar no autenticador. Não é conta PagBank.
  /// Não registrar em log.
  final String secret;

  /// SVG do QR devolvido por `mfa.enroll`. Pode ser nulo. Não registrar em log.
  final String? qrCode;

  /// URI `otpauth://` devolvida pelo servidor. Pode ser nula. Não registrar em log.
  final String? uri;

  /// URI para desenhar o QR quando o servidor não manda [uri].
  /// Não registrar o retorno em log.
  String? get setupUri {
    final given = uri?.trim() ?? '';
    if (given.startsWith('otpauth://')) return given;
    if (secret.trim().isEmpty) return null;
    return partnerTotpSetupUri(secret);
  }
}

/// Monta `otpauth://totp/...` a partir da chave. Não registrar o retorno em log.
String partnerTotpSetupUri(String secret) {
  final label = Uri.encodeComponent('EscapeMatch:Parceiro');
  final query = <String, String>{
    'secret': secret.trim(),
    'issuer': 'EscapeMatch',
    'algorithm': 'SHA1',
    'digits': '6',
    'period': '30',
  };
  final params = query.entries
      .map((entry) => '${entry.key}=${Uri.encodeQueryComponent(entry.value)}')
      .join('&');
  return 'otpauth://totp/$label?$params';
}

abstract class PartnerAccountMfa {
  Future<bool> hasVerifiedTotp();

  /// Conta que só entra com o Google, sem senha.
  Future<bool> googleOnly();

  /// O Google desta abertura é mais novo do que o visto ao pedir a entrada.
  Future<bool> googleReauthReady();

  /// Grava o login Google atual e abre o Google de novo.
  Future<String?> signInWithGoogle();

  /// Nulo quando a senha conferiu, ou quando o Google novo já está na sessão.
  /// A senha vazia só vale no caminho do Google.
  Future<String?> reauthenticateForEnroll({
    required String email,
    required String password,
  });

  /// Nulo quando a senha e o código conferiram.
  Future<String?> reauthenticate({
    required String email,
    required String password,
    required String totp,
  });

  /// Só depois de [reauthenticateForEnroll]. Sem isso devolve nulo.
  Future<PartnerTotpEnrollment?> beginEnroll();

  /// Nulo quando o código do cadastro conferiu.
  Future<String?> confirmEnroll({
    required String factorId,
    required String code,
  });
}

class MemoryPartnerAccountMfa implements PartnerAccountMfa {
  MemoryPartnerAccountMfa({
    this.enrolled = true,
    this.googleOnlyAccount = false,
  });

  bool enrolled;
  final bool googleOnlyAccount;
  var confirmed = false;
  var googleFresh = false;
  var ready = false;
  var notices = 0;

  @override
  Future<bool> hasVerifiedTotp() async => enrolled;

  @override
  Future<bool> googleOnly() async => googleOnlyAccount;

  @override
  Future<bool> googleReauthReady() async => googleFresh;

  @override
  Future<String?> signInWithGoogle() async {
    googleFresh = true;
    return null;
  }

  @override
  Future<String?> reauthenticateForEnroll({
    required String email,
    required String password,
  }) async {
    if (googleOnlyAccount) {
      if (!googleFresh) {
        return 'Entre de novo com o Google para cadastrar o autenticador.';
      }
      ready = true;
      return null;
    }
    if (password.trim().length < 4) return 'Informe a senha de novo.';
    ready = true;
    return null;
  }

  @override
  Future<String?> reauthenticate({
    required String email,
    required String password,
    required String totp,
  }) async {
    if (googleOnlyAccount) {
      if (!googleFresh) {
        return 'Entre de novo com o Google para trocar a conta PagBank.';
      }
      if (totp.trim().length != 6) return 'Informe o código do autenticador.';
      confirmed = true;
      googleFresh = false;
      return null;
    }
    if (password.trim().length < 4) return 'Informe a senha de novo.';
    if (totp.trim().length != 6) return 'Informe o código do autenticador.';
    confirmed = true;
    return null;
  }

  @override
  Future<PartnerTotpEnrollment?> beginEnroll() async {
    if (!ready) return null;
    ready = false;
    return const PartnerTotpEnrollment(
      factorId: 'factor-teste',
      secret: 'TESTSECRETO',
      uri: 'otpauth://totp/EscapeMatch:Parceiro?secret=TESTSECRETO&issuer=EscapeMatch&digits=6&period=30',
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
    notices++;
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
    return await verifyPartnerTotp(totp);
  } on Object {
    return 'Não foi possível confirmar que é você.';
  }
}

/// Código do autenticador já cadastrado. Não pede senha.
Future<String?> verifyPartnerTotp(String? totp) async {
  try {
    final factors = await scapeSupabase.auth.mfa.listFactors();
    final verified = factors.totp
        .where((factor) => factor.status == FactorStatus.verified)
        .toList();
    if (verified.isEmpty) {
      return 'Cadastre o autenticador antes de trocar a conta PagBank.';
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
  /// Uma liberação por senha ou Google. [beginEnroll] consome.
  var _unlocked = false;

  @override
  Future<bool> hasVerifiedTotp() => partnerHasVerifiedTotp();

  @override
  Future<bool> googleOnly() async {
    final user = scapeSupabase.auth.currentUser;
    if (user == null) return false;
    return googleOnlyUser(user);
  }

  @override
  Future<bool> googleReauthReady() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getInt(partnerMfaOAuthSeenKey);
      final token = scapeSupabase.auth.currentSession?.accessToken ?? '';
      if (!oauthReauthAdvanced(seen: seen, current: oauthTimestamp(token))) {
        return false;
      }
      return freshPrimaryLogin(token, nowSec: _nowSec());
    } on Object {
      return false;
    }
  }

  /// Conta só-Google não tem senha. O nonce de `reauthenticate` confirma o
  /// e-mail e não grava `amr` novo, então a PagBank continuaria vendo o
  /// login antigo. Um login Google novo grava `oauth` recente no JWT.
  @override
  Future<String?> signInWithGoogle() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = scapeSupabase.auth.currentSession?.accessToken ?? '';
      await prefs.setInt(partnerMfaOAuthSeenKey, oauthTimestamp(token));
    } on Object {
      return 'Não foi possível confirmar que é você.';
    }
    return startGoogleOAuth(scapeSupabase.auth);
  }

  @override
  Future<String?> reauthenticateForEnroll({
    required String email,
    required String password,
  }) async {
    if (await googleOnly()) {
      if (!await googleReauthReady()) {
        return 'Entre de novo com o Google para cadastrar o autenticador.';
      }
      _unlocked = true;
      return null;
    }
    if (password.trim().length < 4) return 'Informe a senha de novo.';
    try {
      await scapeSupabase.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
    } on Object {
      return 'Não foi possível confirmar que é você.';
    }
    if (!await _sessionPrimaryFresh()) {
      return 'Não foi possível confirmar que é você.';
    }
    _unlocked = true;
    return null;
  }

  @override
  Future<String?> reauthenticate({
    required String email,
    required String password,
    required String totp,
  }) async {
    if (await googleOnly()) {
      if (!await googleReauthReady()) {
        return 'Entre de novo com o Google para trocar a conta PagBank.';
      }
      final error = await verifyPartnerTotp(totp);
      if (error == null) await _clearGoogleMark();
      return error;
    }
    return reauthenticatePartner(
      email: email,
      password: password,
      totp: totp,
      totpRequired: true,
    );
  }

  @override
  Future<PartnerTotpEnrollment?> beginEnroll() async {
    if (!_unlocked) return null;
    _unlocked = false;
    if (!await _sessionPrimaryFresh()) return null;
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
      final totp = enrolled.totp;
      final secret = totp?.secret.trim() ?? '';
      if (totp == null || secret.isEmpty) return null;
      await _clearGoogleMark();
      // qrCode e uri carregam a mesma chave. Não entram em log.
      return PartnerTotpEnrollment(
        factorId: enrolled.id,
        secret: secret,
        qrCode: totp.qrCode,
        uri: totp.uri,
      );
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
    } on Object {
      return 'Não foi possível confirmar que é você.';
    }
    try {
      await scapeSupabase.functions.invoke('mfa-enrolled-notice');
    } on Object {
      // O fator já está verificado. O e-mail do Auth cobre quem pulou o app.
    }
    return null;
  }

  Future<bool> _sessionPrimaryFresh() async {
    final token = scapeSupabase.auth.currentSession?.accessToken ?? '';
    if (token.isEmpty) return false;
    return freshPrimaryLogin(token, nowSec: _nowSec());
  }

  Future<void> _clearGoogleMark() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(partnerMfaOAuthSeenKey);
    } on Object {
      // A marca expira com a janela do login. Sem ela, o próximo cadastro
      // pede o Google de novo.
    }
  }

  int _nowSec() => DateTime.now().millisecondsSinceEpoch ~/ 1000;
}

final partnerAccountMfaProvider = Provider<PartnerAccountMfa>((ref) {
  if (ref.watch(backendPlanProvider).connectsSupabase) {
    return SupabasePartnerAccountMfa();
  }
  return MemoryPartnerAccountMfa();
});
