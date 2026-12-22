import 'package:scapematch/core/formatting/money_format.dart';

/// Textos do mapa ao vivo.
abstract final class LiveMapMessages {
  static const nearTab = 'Perto de você';
  static const tryAgain = 'Tentar de novo';
  static const seeGroup = 'Ver o grupo';
  static const emptyRadius = 'Nenhum grupo com vagas neste raio.';
  static const list = 'Lista';
  static const map = 'Mapa';
  static const sheetTitle = 'Grupos nesta cidade';
  static const emptySheet = 'Nenhum grupo nesta cidade.';
  static const showOnMap = 'Mostrar no mapa';
  static const attribution = '© OpenStreetMap';

  static String attributionFor({required bool dark}) => attribution;

  static const loading = 'Carregando o mapa...';
  static const loadError = 'Não foi possível carregar o mapa.';
  static const tryMapAgain = 'Tentar mapa novamente';
  static const houseListTitle = 'Casas nesta cidade';
  static const loadingHouses = 'Carregando casas...';

  static String noHouses(String city) => 'Nenhuma casa listada em $city.';

  static const osmCopyright = 'https://www.openstreetmap.org/copyright';

  static String seeCity(String city) => 'Ver grupos em $city';

  static String locationDenied(String city) {
    return 'Sem permissão de localização. Mostrando o centro de $city.';
  }

  static String locationUnavailable(String city) {
    return 'Localização indisponível. Mostrando o centro de $city.';
  }

  static String radiusLabel(int kilometers) => '$kilometers km';

  static String nearbyCount(int count) {
    if (count <= 0) {
      return emptyRadius;
    }
    if (count == 1) {
      return '1 grupo com vagas';
    }
    return '$count grupos com vagas';
  }

  static String forming(int count, String city) {
    if (count == 0) {
      return 'Nenhum grupo com vagas agora em $city';
    }
    if (count == 1) {
      return '1 grupo com vagas agora em $city';
    }
    return '$count grupos com vagas agora em $city';
  }

  static String joined(String name, String room) => '$name entrou em $room';

  /// Preço curto do pino. 10900 vira “R$ 109”.
  static String pinPrice(int priceCents) {
    final reais = (priceCents / 100).round();
    return 'R\$ $reais';
  }

  static String pinSemantics({
    required String house,
    required int formingCount,
    required int? priceCents,
  }) {
    if (formingCount > 0) {
      final noun = formingCount == 1 ? 'grupo com vagas' : 'grupos com vagas';
      return '$house, $formingCount $noun';
    }
    if (priceCents != null) {
      return '$house, ${formatPrice(priceCents)} por pessoa';
    }
    return house;
  }
}
