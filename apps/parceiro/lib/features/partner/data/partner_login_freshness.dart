import 'dart:convert';

/// A mesma janela do saque e da troca de conta PagBank.
const partnerReauthWindowSec = 300;

/// Relógio do Auth um pouco à frente do aparelho. Não alarga a janela.
const partnerClockSkewSec = 30;

/// Marca do login Google visto antes de pedir o Google de novo.
const partnerMfaOAuthSeenKey = 'parceiro_mfa_oauth_seen';

/// Login primário. Espelha `primaryLoginMethods` em `pagbank_owner_mfa.ts`.
/// `totp` não entra: é o segundo fator. `iat` não entra: o access token
/// renovado muda o `iat` sem senha nem Google novos.
const primaryLoginMethods = {'password', 'oauth', 'otp', 'magiclink'};

Map<String, dynamic>? accessTokenClaims(String jwt) {
  final parts = jwt.split('.');
  if (parts.length < 2 || parts[1].isEmpty) return null;
  try {
    final decoded = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final json = jsonDecode(decoded);
    if (json is Map<String, dynamic>) return json;
    if (json is Map) return Map<String, dynamic>.from(json);
    return null;
  } on Object {
    return null;
  }
}

bool _freshStamp(Object? raw, int nowSec, int windowSec) {
  final timestamp = switch (raw) {
    final num value => value.toInt(),
    final String value => int.tryParse(value),
    _ => null,
  };
  if (timestamp == null || timestamp <= 0) return false;
  return timestamp <= nowSec + partnerClockSkewSec &&
      nowSec - timestamp <= windowSec;
}

/// Senha, Google, otp, magic link ou `auth_time` dentro da janela.
bool freshPrimaryLogin(
  String accessToken, {
  required int nowSec,
  int windowSec = partnerReauthWindowSec,
}) {
  final claims = accessTokenClaims(accessToken);
  if (claims == null) return false;
  if (_freshStamp(claims['auth_time'], nowSec, windowSec)) return true;
  final amr = claims['amr'];
  if (amr is! List) return false;
  for (final item in amr) {
    if (item is! Map) continue;
    final method = item['method'];
    if (method is! String || !primaryLoginMethods.contains(method)) continue;
    if (_freshStamp(item['timestamp'], nowSec, windowSec)) return true;
  }
  return false;
}

/// Instante do `oauth` mais novo no JWT. Zero quando não há.
int oauthTimestamp(String accessToken) {
  final claims = accessTokenClaims(accessToken);
  final amr = claims?['amr'];
  if (amr is! List) return 0;
  var latest = 0;
  for (final item in amr) {
    if (item is! Map || item['method'] != 'oauth') continue;
    final raw = item['timestamp'];
    final timestamp = switch (raw) {
      final num value => value.toInt(),
      final String value => int.tryParse(value) ?? 0,
      _ => 0,
    };
    if (timestamp > latest) latest = timestamp;
  }
  return latest;
}

/// O Google desta sessão é mais novo do que o visto ao pedir a entrada.
bool oauthReauthAdvanced({required int? seen, required int current}) {
  return seen != null && current > seen;
}
