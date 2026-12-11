/// Casa do catálogo nacional que ainda não é parceira.
///
/// Não tem sala, preço nem reserva. O endereço, o site e o Instagram
/// só entram quando a coleta pública já os trouxe.
class UnclaimedHouse {
  const UnclaimedHouse({
    required this.id,
    required this.name,
    required this.cityId,
    required this.cityName,
    this.address = '',
    this.website = '',
    this.instagram = '',
    this.interestCount = 0,
    this.requestedByMe = false,
  });

  final String id;
  final String name;
  final String cityId;
  final String cityName;
  final String address;
  final String website;
  final String instagram;
  final int interestCount;
  final bool requestedByMe;

  /// Site público, ou o Instagram quando o site não veio na fonte.
  String? get visitUrl {
    final site = website.trim();
    if (site.startsWith('https://') || site.startsWith('http://')) {
      return site;
    }
    final social = instagram.trim();
    if (social.startsWith('https://') || social.startsWith('http://')) {
      return social;
    }
    return null;
  }

  UnclaimedHouse copyWith({int? interestCount, bool? requestedByMe}) {
    return UnclaimedHouse(
      id: id,
      name: name,
      cityId: cityId,
      cityName: cityName,
      address: address,
      website: website,
      instagram: instagram,
      interestCount: interestCount ?? this.interestCount,
      requestedByMe: requestedByMe ?? this.requestedByMe,
    );
  }
}

const aindaNaoEstaLabel = 'Ainda não está na EscapeMatch';

const pecaParaEntrarLabel =
    'Quer jogar aqui pelo app? Peça para a casa entrar.';

const queroJogarAquiLabel = 'Quero jogar aqui';

const visitarACasaLabel = 'Visitar a casa';

const outrasCasasTitulo = 'Outras casas da cidade';

String pessoasQueremJogar(int count) {
  if (count == 1) return '1 pessoa quer jogar aqui';
  return '$count pessoas querem jogar aqui';
}
