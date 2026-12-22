/// Casa de escape room em uma cidade.
class EscapeHouse {
  const EscapeHouse({
    required this.id,
    required this.cityId,
    required this.name,
    required this.neighborhood,
    required this.latitude,
    required this.longitude,
    this.streetAddress = '',
    this.logoAsset = '',
    this.logoOnDark = false,
    this.website = '',
    this.receivesPayments = true,
    this.financeReady = true,
    this.featuredRank,
    this.coverImagePath = '',
    this.coverUrl = '',
  });

  final String id;
  final String cityId;
  final String name;
  final String neighborhood;

  /// Rua e número. O mapa usa isso junto com o bairro e a cidade.
  final String streetAddress;

  /// Logo oficial. Vazio não desenha marca.
  final String logoAsset;

  /// Logo claro, que precisa de fundo escuro.
  final bool logoOnDark;

  /// Página oficial. A vitrine do banco não tem essa coluna, então o modo
  /// real deixa vazio e a tela não desenha o link.
  final String website;

  /// Ponto da casa no mapa.
  final double latitude;
  final double longitude;

  /// Falso quando a casa aprovada ainda não tem subconta. A demonstração
  /// segue verdadeira para não esconder sala de exemplo.
  final bool receivesPayments;

  /// Falso sem conta PagBank. A casa continua na vitrine.
  final bool financeReady;

  /// Ordem de destaque escolhida no Admin. Nulo fica na ordem comum.
  final int? featuredRank;

  /// Capa da casa: asset local (`assets/...`) ou caminho no bucket
  /// `venue-covers` (`<id>/cover.jpg`). Vazio usa a capa institucional.
  final String coverImagePath;

  /// URL assinada da capa no Storage. Vazio quando a capa é asset local
  /// ou quando a casa ainda não tem capa própria.
  final String coverUrl;

  EscapeHouse copyWith({
    bool? receivesPayments,
    bool? financeReady,
    String? coverImagePath,
    String? coverUrl,
  }) {
    return EscapeHouse(
      id: id,
      cityId: cityId,
      name: name,
      neighborhood: neighborhood,
      latitude: latitude,
      longitude: longitude,
      streetAddress: streetAddress,
      logoAsset: logoAsset,
      logoOnDark: logoOnDark,
      website: website,
      receivesPayments: receivesPayments ?? this.receivesPayments,
      financeReady: financeReady ?? this.financeReady,
      featuredRank: featuredRank,
      coverImagePath: coverImagePath ?? this.coverImagePath,
      coverUrl: coverUrl ?? this.coverUrl,
    );
  }
}

/// Texto do cartão e do botão enquanto não dá para reservar.
/// Vale para a parceira sem PagBank e para a sala sem preço.
const reservasEmBreveLabel = 'Reservas em breve';

/// A vitrine sem a coluna continua visível. `false` tira a casa da criação
/// de grupo e da cobrança. A casa parceira continua no catálogo.
bool venueReceivesGroups(Map<dynamic, dynamic> row) {
  if (!row.containsKey('receives_payments')) return true;
  return row['receives_payments'] != false;
}

/// Casa que o jogador vê na Home e na busca.
///
/// Entra a parceira aprovada, mesmo sem PagBank. Ficam de fora a suspensa,
/// a pendente, a de teste e a que o catálogo nacional ainda não marcou
/// como parceira. Sem a coluna `is_partner`, a linha antiga continua visível.
bool venueListedForPlayers(Map<dynamic, dynamic> row) {
  if (row['is_partner'] == false) return false;
  if (row['is_test'] == true) return false;
  final status = row['status'];
  if (status != null && status != 'approved') return false;
  if (row['suspended_at'] != null) return false;
  return true;
}

/// Sem a coluna, a demonstração segue podendo pagar. No banco, basta a
/// conta PagBank da casa.
bool venueFinanceReady(Map<dynamic, dynamic> row) {
  if (!row.containsKey('finance_ready')) return venueReceivesGroups(row);
  return row['finance_ready'] == true;
}
