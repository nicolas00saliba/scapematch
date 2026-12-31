/// Unidade pré-cadastrada da mesma rede, ainda sem dono real.
class NetworkUnitOffer {
  const NetworkUnitOffer({
    required this.venueId,
    required this.name,
    required this.cityName,
    required this.stateCode,
    required this.neighborhood,
    required this.needsPostalCode,
    required this.needsPhone,
    this.needsAddress = false,
    this.postalCode = '',
    this.phone = '',
    this.streetAddress = '',
    this.addressNumber = '',
    this.documentNumber = '',
    this.incomeValue = '',
    this.headquartersDocument = '',
    this.headquartersIncome = '',
    this.headquartersCompanyType = 'LIMITED',
  });

  final String venueId;
  final String name;
  final String cityName;
  final String stateCode;
  final String neighborhood;
  final bool needsPostalCode;
  final bool needsPhone;
  final bool needsAddress;
  final String postalCode;
  final String phone;
  final String streetAddress;
  final String addressNumber;
  final String documentNumber;
  final String incomeValue;
  final String headquartersDocument;
  final String headquartersIncome;
  final String headquartersCompanyType;

  String get place {
    if (cityName.isEmpty) return '';
    if (stateCode.isEmpty) return cityName;
    return '$cityName/$stateCode';
  }

  /// Cidade e bairro, sem repetir o bairro quando a cidade não veio.
  String get locationLabel {
    final parts = <String>[
      if (place.isNotEmpty) place,
      if (neighborhood.isNotEmpty && neighborhood != place) neighborhood,
    ];
    return parts.join(' · ');
  }

  static NetworkUnitOffer? fromJson(Map<String, dynamic> json) {
    final id = '${json['venue_id'] ?? ''}'.trim();
    final name = '${json['venue_name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) return null;
    return NetworkUnitOffer(
      venueId: id,
      name: name,
      cityName: '${json['city_name'] ?? ''}',
      stateCode: '${json['state_code'] ?? ''}',
      neighborhood: '${json['neighborhood'] ?? ''}',
      needsPostalCode: json['needs_postal_code'] == true,
      needsPhone: json['needs_phone'] == true,
      needsAddress: json['needs_address'] == true,
      postalCode: '${json['postal_code'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      streetAddress: '${json['street_address'] ?? ''}',
      addressNumber: '${json['address_number'] ?? ''}',
      documentNumber: '${json['document_number'] ?? ''}',
      incomeValue: '${json['income_value'] ?? ''}',
      headquartersDocument: '${json['headquarters_document'] ?? ''}',
      headquartersIncome: '${json['headquarters_income'] ?? ''}',
      headquartersCompanyType:
          '${json['headquarters_company_type'] ?? 'LIMITED'}',
    );
  }
}

List<NetworkUnitOffer> networkUnitsFromRpc(Object? raw) {
  if (raw is! List) return const [];
  final units = <NetworkUnitOffer>[];
  for (final row in raw) {
    if (row is! Map) continue;
    final unit = NetworkUnitOffer.fromJson(Map<String, dynamic>.from(row));
    if (unit != null) units.add(unit);
  }
  return units;
}
