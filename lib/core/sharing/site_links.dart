import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/sharing/public_origins.dart';
import 'package:scapematch/core/sharing/web_base.dart';

/// App da casa.
///
/// O Parceiro real mora em [partnerAppOrigin]. A demonstração do jogador
/// aponta para [partnerDemoOrigin], noutro host, para não abrir dentro
/// do PWA da demo. No GitHub Pages antigo o Parceiro continua em
/// [legacyPartnerPath]. Fora da web, o app real ainda usa esse caminho
/// relativo; o build de demonstração usa o host novo.
Uri partnerAppUri({Uri? page}) {
  final current = page ?? Uri.base;
  if (current.host == legacyPagesHost) {
    return Uri(
      scheme: current.scheme.isEmpty ? 'https' : current.scheme,
      host: current.host,
      port: current.hasPort ? current.port : null,
      path: legacyPartnerPath,
    );
  }
  if (_openPartnerDemo(current)) {
    return Uri.parse('$partnerDemoOrigin/');
  }
  if (current.host.isEmpty) {
    return Uri(path: legacyPartnerPath);
  }
  return Uri.parse('$partnerAppOrigin/');
}

/// A demo do jogador abre a demo da casa. O Pages antigo não entra aqui.
bool _openPartnerDemo(Uri current) {
  if (current.host == 'demo.escapematch.com.br') return true;
  if (kAppMode != AppMode.demo) return false;
  if (current.host == 'app.escapematch.com.br' ||
      current.host == 'parceiro.escapematch.com.br') {
    return false;
  }
  return true;
}

/// Página do jogador, para colar num convite.
String playerHomeLink({Uri? page, String? baseHref}) {
  final current = page ?? Uri.base;
  final prefix = _deploymentPrefix(baseHref ?? webBaseHref());
  final path = prefix.isEmpty ? '/' : '$prefix/';
  if (current.host == legacyPagesHost) {
    final legacyPath = prefix.isEmpty ? legacyPlayerPath : '$prefix/';
    return Uri(
      scheme: current.scheme.isEmpty ? 'https' : current.scheme,
      host: current.host,
      port: current.hasPort ? current.port : null,
      path: legacyPath,
    ).toString();
  }
  if (current.host.isEmpty) {
    return path;
  }
  // Nos hosts do produto (app/demo) usa o host atual + base do build.
  if (current.host == 'app.escapematch.com.br' ||
      current.host == 'demo.escapematch.com.br') {
    return Uri(
      scheme: current.scheme.isEmpty ? 'https' : current.scheme,
      host: current.host,
      port: current.hasPort ? current.port : null,
      path: path,
    ).toString();
  }
  return '$playerAppOrigin/';
}

/// Texto para mandar o EscapeMatch a alguém que ainda não tem o app.
String friendInviteText({Uri? page, String? baseHref}) {
  final link = playerHomeLink(page: page, baseHref: baseHref);
  return 'Vem jogar no EscapeMatch comigo. '
      'A gente monta o grupo e divide a sala.\n'
      '$link';
}

/// `/` e `/scapematch/` viram vazio e `/scapematch`.
String _deploymentPrefix(String href) {
  final parsed = href.contains('://') ? Uri.parse(href) : null;
  var path = parsed?.path ?? href;
  if (path.isEmpty || path == '/') {
    return '';
  }
  if (!path.startsWith('/')) {
    path = '/$path';
  }
  while (path.endsWith('/') && path.length > 1) {
    path = path.substring(0, path.length - 1);
  }
  return path == '/' ? '' : path;
}

/// Link do cadastro de casa com o código de indicação preenchido.
Uri partnerReferralSignupUri(String code, {Uri? page}) {
  final normalized = code.trim().toUpperCase();
  final base = partnerAppUri(page: page);
  return base.replace(
    queryParameters: {...base.queryParameters, 'indicacao': normalized},
  );
}

/// Lê o código de indicação de uma casa no link do cadastro, se for válido.
///
/// Aceita `indicacao` ou `codigo` na query. Só devolve 8 letras ou números;
/// convite de parceiro com hífen não entra neste campo.
String? referralCodeFromUri(Uri uri) {
  const keys = {'indicacao', 'codigo'};
  for (final entry in uri.queryParameters.entries) {
    if (!keys.contains(_foldKey(entry.key))) continue;
    final code = _normalizeVenueReferralCode(entry.value);
    if (code != null) return code;
  }
  final fragment = uri.fragment.trim();
  if (fragment.isEmpty) return null;
  final fromFragment = Uri.tryParse(
    fragment.startsWith('http')
        ? fragment
        : 'https://parceiro.escapematch.com.br/${fragment.startsWith('?') ? fragment : '?$fragment'}',
  );
  if (fromFragment == null) return null;
  for (final entry in fromFragment.queryParameters.entries) {
    if (!keys.contains(_foldKey(entry.key))) continue;
    final code = _normalizeVenueReferralCode(entry.value);
    if (code != null) return code;
  }
  return null;
}

String _foldKey(String key) {
  const map = {
    'á': 'a',
    'à': 'a',
    'ã': 'a',
    'â': 'a',
    'é': 'e',
    'ê': 'e',
    'í': 'i',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ú': 'u',
    'ç': 'c',
  };
  final lower = key.trim().toLowerCase();
  final buffer = StringBuffer();
  for (final char in lower.split('')) {
    buffer.write(map[char] ?? char);
  }
  return buffer.toString();
}

String? _normalizeVenueReferralCode(String raw) {
  final code = raw.trim().toUpperCase();
  if (RegExp(r'^[A-Z0-9]{8}$').hasMatch(code)) return code;
  return null;
}
