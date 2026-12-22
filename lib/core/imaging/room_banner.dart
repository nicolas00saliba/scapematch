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

/// Verdadeiro quando [asset] é um banner cujo letreiro não pode ser cortado.
bool roomPhotoKeepsFullBanner(String asset) {
  return synapseRoomBannerAssets.contains(asset);
}
