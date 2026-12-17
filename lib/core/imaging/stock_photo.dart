/// Foto genérica de tema, banco de imagens ou retrato de exemplo.
///
/// Sala, casa e pessoa sem arquivo próprio não usam estes caminhos.
bool isGenericStockAsset(String asset) {
  if (asset.isEmpty) return false;
  return asset.startsWith('assets/images/people/') ||
      asset.startsWith('assets/images/rooms/') ||
      asset.startsWith('assets/images/news/');
}

/// Caminho local que pode aparecer como foto de uma sala ou casa.
///
/// Vazio quando o arquivo é stock ou não existe.
String realPhotoAsset(String asset) {
  if (asset.isEmpty || isGenericStockAsset(asset)) return '';
  return asset;
}
