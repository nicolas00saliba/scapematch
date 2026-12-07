/// Ofertas publicadas pelas casas parceiras, conferidas fora do app.
///
/// A chave é o nome da casa e, quando a oferta é de uma sala, o nome da sala.
/// O outro conjunto de dados da demonstração pode trocar o catálogo; este
/// arquivo não depende do id da casa. [promotionsFor] junta os dois pelo nome.
///
/// Isto não muda o preço da reserva. O checkout não lê esta lista.
class PartnerPromotion {
  const PartnerPromotion({
    required this.id,
    required this.venueName,
    required this.city,
    required this.roomName,
    required this.title,
    required this.benefit,
    required this.condition,
    required this.validity,
    required this.sourceUrl,
    required this.checkedAtLabel,
  });

  final String id;

  /// Nome publicado da casa. A junção com o catálogo usa este texto.
  final String venueName;

  final String city;

  /// Sala publicada. Nulo vale para todas as salas da casa.
  final String? roomName;

  final String title;
  final String benefit;
  final String condition;
  final String validity;
  final String sourceUrl;

  /// Data e hora da leitura da fonte, no fuso de Brasília.
  final String checkedAtLabel;

  String get roomLabel => roomName ?? 'todas';
}

/// Leitura dos sites oficiais em 07/12/2026, por volta de 16:17 BRT.
/// Sem oferta ativa e com valor explícito, a casa não entra.
const partnerPromotions = <PartnerPromotion>[
  PartnerPromotion(
    id: 'fabrica-aniversariante',
    venueName: 'Fábrica Escape Room',
    city: 'Londrina',
    roomName: null,
    title: 'Aniversariante joga de graça',
    benefit: 'o aniversariante não paga',
    condition: '4 pessoas pagantes. Vale na semana do aniversário. Envie a foto do documento na reserva pelo WhatsApp.',
    validity: 'sem validade informada',
    sourceUrl: 'https://fabricaescape.com.br/',
    checkedAtLabel: '07/12/2026 16:17 BRT',
  ),
  PartnerPromotion(
    id: 'fabrica-menor-6',
    venueName: 'Fábrica Escape Room',
    city: 'Londrina',
    roomName: 'Projeto Vector',
    title: 'Menores de 6 anos não pagam',
    benefit: 'menores de 6 anos não pagam',
    condition: 'Na sala Projeto Vector. De 6 a 12 anos, é preciso alguém de 12 anos ou mais na equipe.',
    validity: 'sem validade informada',
    sourceUrl: 'https://fabricaescape.com.br/',
    checkedAtLabel: '07/12/2026 16:17 BRT',
  ),
];

/// Promoções da casa. Com [roomName], entram a oferta da sala e as da casa
/// inteira. Sem [roomName], entram todas as ofertas da casa.
List<PartnerPromotion> promotionsFor({
  required String venueName,
  String? roomName,
}) {
  final venue = _fold(venueName);
  return [
    for (final promo in partnerPromotions)
      if (_fold(promo.venueName) == venue &&
          (roomName == null ||
              promo.roomName == null ||
              _fold(promo.roomName!) == _fold(roomName)))
        promo,
  ];
}

String _fold(String value) => value.trim().toLowerCase();
