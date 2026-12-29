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
    this.postalCode = '',
    this.phone = '',
  });

  final String venueId;
  final String name;
  final String cityName;
  final String stateCode;
  final String neighborhood;
  final bool needsPostalCode;
  final bool needsPhone;
  final String postalCode;
  final String phone;

  String get place {
    if (cityName.isEmpty) return neighborhood;
    if (stateCode.isEmpty) return cityName;
    return '$cityName/$stateCode';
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
      postalCode: '${json['postal_code'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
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
