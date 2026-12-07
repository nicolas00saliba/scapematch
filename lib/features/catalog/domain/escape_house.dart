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
}

/// A vitrine sem a coluna continua visível. `false` tira a casa da criação.
bool venueReceivesGroups(Map<dynamic, dynamic> row) {
  if (!row.containsKey('receives_payments')) return true;
  return row['receives_payments'] != false;
}

/// Sem a coluna, a demonstração segue podendo pagar. No banco, basta a
/// conta PagBank da casa.
bool venueFinanceReady(Map<dynamic, dynamic> row) {
  if (!row.containsKey('finance_ready')) return venueReceivesGroups(row);
  return row['finance_ready'] == true;
}
