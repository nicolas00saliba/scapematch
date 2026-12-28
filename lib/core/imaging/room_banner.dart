/// Banners oficiais da Synapse. O letreiro do nome fica na borda da arte
/// 1114×800, então a moldura mostra a arte inteira em vez de cortar.
const synapseRoomBannerAssets = <String>{
  'assets/demo/parceiros/synapse/experimento.jpg',
  'assets/demo/parceiros/synapse/gama-lab.jpg',
  'assets/demo/parceiros/synapse/m4tr1x.jpg',
  'assets/demo/parceiros/synapse/box-reliquias-do-infinito.jpg',
  'assets/demo/parceiros/synapse/sequestro.jpg',
  'assets/demo/parceiros/synapse/teerrifier.jpg',
};

/// Pôsteres verticais oficiais da 60 Minutos. O letreiro fica na borda,
/// então a moldura mostra a arte inteira, sem corte e sem fundo desfocado.
bool roomPhotoIsSixtyMinutosPoster(String asset) {
  return asset.startsWith('assets/demo/parceiros/verticais/60minutos-') &&
      asset.endsWith('-vertical.jpg');
}

/// Proporção real de cada pôster oficial. A moldura 9:16 cortaria o letreiro
/// ou deixaria faixa; cada sala usa a medida do próprio arquivo.
const sixtyMinutosPosterAspect = <String, double>{
  'assets/demo/parceiros/verticais/60minutos-ameaca-zumbi-vertical.jpg':
      1200 / 1490,
  'assets/demo/parceiros/verticais/60minutos-anel-do-poder-vertical.jpg':
      1024 / 1536,
  'assets/demo/parceiros/verticais/60minutos-casa-do-will-vertical.jpg':
      1024 / 1536,
  'assets/demo/parceiros/verticais/60minutos-cativeiro-vertical.jpg':
      1024 / 1536,
  'assets/demo/parceiros/verticais/60minutos-devorador-mentes-vertical.jpg':
      1023 / 1537,
  'assets/demo/parceiros/verticais/60minutos-escape-story-vertical.jpg':
      1024 / 1536,
  'assets/demo/parceiros/verticais/60minutos-fnaf-vertical.jpg': 1122 / 1402,
  'assets/demo/parceiros/verticais/60minutos-hora-zero-vertical.jpg':
      1023 / 1537,
  'assets/demo/parceiros/verticais/60minutos-ilha-dos-piratas-vertical.jpg':
      1023 / 1537,
  'assets/demo/parceiros/verticais/60minutos-matadouro-vertical.jpg':
      1595 / 1994,
  'assets/demo/parceiros/verticais/60minutos-museu-misterios-vertical.jpg':
      1122 / 1402,
  'assets/demo/parceiros/verticais/60minutos-orbe-magico-vertical.jpg':
      1024 / 1536,
  'assets/demo/parceiros/verticais/60minutos-pandemia-k13-vertical.jpg':
      1122 / 1402,
  'assets/demo/parceiros/verticais/60minutos-projeto-chronnos-vertical.jpg':
      1024 / 1536,
  'assets/demo/parceiros/verticais/60minutos-santo-graal-vertical.jpg':
      1023 / 1537,
  'assets/demo/parceiros/verticais/60minutos-scape-wars-vertical.jpg':
      1003 / 1568,
};

/// Verdadeiro quando [asset] é um banner cujo letreiro não pode ser cortado.
bool roomPhotoKeepsFullBanner(String asset) {
  return synapseRoomBannerAssets.contains(asset) ||
      roomPhotoIsSixtyMinutosPoster(asset);
}
