/// URL que o app pode abrir fora da tela.
///
/// Só `http` e `https` com host. `javascript:`, `intent:`, `file:`, `data:`
/// e qualquer outro esquema ficam de fora, mesmo quando o host não é vazio.
/// O [Uri] já entrega o esquema em minúsculas.
bool isSafeExternalWebUrl(Uri uri) {
  return (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty;
}
