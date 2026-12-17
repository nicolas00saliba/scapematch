/// Para onde ir depois de entrar, quando não há convite pendente.
///
/// Só aceita a Conta, Meus grupos, Criar grupo e o convite de amigo
/// (`/amigos/c/:code`). O resto volta para a Home.
String afterAuthLocation(String? next) {
  if (next == null || next.isEmpty) {
    return '/';
  }
  final uri = Uri.tryParse(next);
  if (uri == null || uri.hasScheme || uri.hasAuthority || uri.hasFragment) {
    return '/';
  }
  if (uri.path == '/indicar') {
    final extra = uri.queryParameters.keys.where((key) => key != 'codigo');
    if (extra.isNotEmpty) return '/';
    return uri.toString();
  }
  if (uri.path == '/account' || uri.path == '/groups/mine') {
    if (uri.hasQuery) {
      return '/';
    }
    return uri.path;
  }
  if (_catalogHousePath.hasMatch(uri.path)) {
    if (uri.hasQuery) {
      return '/';
    }
    return uri.path;
  }
  if (_friendInvitePath.hasMatch(uri.path)) {
    if (uri.hasQuery) {
      return '/';
    }
    return uri.path;
  }
  if (uri.path != '/groups/new') {
    return '/';
  }
  final extra = uri.queryParameters.keys.where((key) => key != 'roomId');
  if (extra.isNotEmpty) {
    return '/';
  }
  return uri.toString();
}

/// Um segmento só, como o código do convite. Sem query e sem outro host.
final _friendInvitePath = RegExp(r'^/amigos/c/[A-Za-z0-9_-]+$');

/// Ficha de uma casa do catálogo que ainda não é parceira.
final _catalogHousePath = RegExp(r'^/catalogo/[A-Za-z0-9_-]+$');

/// Login que, ao concluir, volta para [next] se ele for um destino seguro.
String loginLocation(String next) {
  return '/login?next=${Uri.encodeQueryComponent(next)}';
}

/// Cadastro que, ao concluir, volta para [next] se ele for um destino seguro.
String signupLocation(String next) {
  return '/cadastro?next=${Uri.encodeQueryComponent(next)}';
}
