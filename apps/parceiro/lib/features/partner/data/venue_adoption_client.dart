import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_adoption.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_catalog.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_draft.dart';

final venueAdoptionProvider = Provider<VenueAdoption>(
  (ref) => const LiveVenueAdoption(),
);

final partnerHouseLoaderProvider =
    Provider<Future<List<CatalogHouse>> Function(String query)>(
      (ref) => loadPartnerHouses,
    );

/// Casas já cadastradas. Fora do ar de verdade, a amostra do app.
Future<List<CatalogHouse>> loadPartnerHouses(String query) async {
  if (!scapeUsesLiveBackend) return partnerCatalogSample;
  final raw = await scapeSupabase.rpc<Object?>(
    'list_partner_houses',
    params: {'p_query': query},
  );
  return partnerHousesFromRpc(raw);
}

List<CatalogHouse> partnerHousesFromRpc(Object? raw) {
  if (raw is! List) return const [];
  final houses = <CatalogHouse>[];
  for (final row in raw) {
    if (row is! Map) continue;
    final id = '${row['id'] ?? ''}'.trim();
    final name = '${row['name'] ?? ''}'.trim();
    if (id.isEmpty || name.isEmpty) continue;
    houses.add(
      CatalogHouse(
        id: id,
        name: name,
        cityName: '${row['city_name'] ?? ''}',
        stateCode: '${row['state_code'] ?? ''}',
        cityId: '${row['city_id'] ?? ''}',
        address: '${row['address'] ?? ''}',
        ownedByOther: row['owned_by_other'] == true,
        status: '${row['status'] ?? 'approved'}',
      ),
    );
  }
  return houses;
}

ExistingVenue? existingVenueFromRpc(Object? raw) {
  final row = _firstMap(raw);
  if (row == null) return null;
  final id = '${row['venue_id'] ?? ''}'.trim();
  final name = '${row['venue_name'] ?? ''}'.trim();
  if (id.isEmpty || name.isEmpty) return null;
  return ExistingVenue(
    id: id,
    name: name,
    place: '${row['place'] ?? ''}',
    relation: '${row['relation'] ?? 'free'}',
    status: '${row['venue_status'] ?? 'approved'}',
  );
}

AdoptionResult adoptionFromRpc(Object? raw) {
  final row = _firstMap(raw);
  if (row == null) {
    throw const AdoptionFailure('Não foi possível seguir com esta casa.');
  }
  final id = '${row['venue_id'] ?? ''}'.trim();
  if (id.isEmpty) {
    throw const AdoptionFailure('Não foi possível seguir com esta casa.');
  }
  final outcome = '${row['outcome'] ?? ''}';
  if (outcome.startsWith('code_')) {
    throw AdoptionFailure(
      outcome == 'code_required'
          ? 'Falta o código do e-mail oficial.'
          : 'Código incorreto ou vencido.',
    );
  }
  return AdoptionResult(
    outcome: outcome,
    venueId: id,
    name: '${row['venue_name'] ?? ''}',
    place: '${row['place'] ?? ''}',
    status: '${row['venue_status'] ?? ''}',
    pendingAdmin: row['pending_admin'] == true,
  );
}

Map<String, dynamic>? _firstMap(Object? raw) {
  if (raw is Map) return Map<String, dynamic>.from(raw);
  if (raw is List && raw.isNotEmpty && raw.first is Map) {
    return Map<String, dynamic>.from(raw.first as Map);
  }
  return null;
}

class AdoptionFailure implements Exception {
  const AdoptionFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

Map<String, Object?>? _fiscalBody(VenueDraft? draft) {
  if (draft == null) return null;
  return draft.fiscalClaimFields();
}

Map<String, Object?> _fiscalRpc(VenueDraft draft) {
  final fields = draft.fiscalClaimFields();
  return {
    'p_document': fields['document_number'],
    'p_phone': fields['phone'],
    'p_postal_code': fields['postal_code'],
    'p_income': fields['income_value'],
    'p_address_number': fields['address_number'],
  };
}

String adoptionFailureText(Object error) {
  if (error is AdoptionFailure) return error.message;
  final text = error.toString().toLowerCase();
  if (text.contains('dados incompletos')) {
    return 'Faltam telefone, CEP, documento ou renda para completar a ficha.';
  }
  if (text.contains('too many attempts')) {
    return 'Espere um pouco antes de tentar de novo.';
  }
  if (text.contains('casa nao encontrada')) {
    return 'Não encontrei essa casa.';
  }
  return 'Não foi possível seguir com esta casa. Tente de novo.';
}

class LiveVenueAdoption implements VenueAdoption {
  const LiveVenueAdoption();

  @override
  Future<ExistingVenue?> find(VenueDraft draft) async {
    if (!scapeUsesLiveBackend) return null;
    try {
      final raw = await scapeSupabase.rpc<Object?>(
        'match_precreated_venue',
        params: {
          'p_name': draft.name.trim(),
          'p_city_id': draft.cityId,
          'p_document': draft.documentNumber,
        },
      );
      return existingVenueFromRpc(raw);
    } on Object catch (error) {
      throw AdoptionFailure(adoptionFailureText(error));
    }
  }

  @override
  Future<AdoptCodeChallenge> sendCode({required String venueId}) async {
    if (!scapeUsesLiveBackend) {
      return const AdoptCodeChallenge(
        status: 'otp',
        maskedEmail: 'm***@minos.example',
      );
    }
    try {
      final response = await scapeSupabase.functions.invoke(
        'venue-claim',
        body: {
          'action': 'adopt-send',
          'venue_id': venueId,
          ...?_fiscalBody(AdoptionRequest.draft),
        },
      );
      final data = response.data;
      if (data is! Map) {
        throw const AdoptionFailure('Não foi possível enviar o código.');
      }
      return AdoptCodeChallenge(
        status: '${data['status'] ?? 'not_found'}',
        maskedEmail: '${data['hint'] ?? ''}',
      );
    } on AdoptionFailure {
      rethrow;
    } on Object catch (error) {
      throw AdoptionFailure(adoptionFailureText(error));
    }
  }

  @override
  Future<AdoptionResult> adopt({
    required VenueDraft draft,
    String? venueId,
    String? code,
  }) async {
    if (!scapeUsesLiveBackend) {
      return AdoptionResult(
        outcome: 'adopted',
        venueId: venueId ?? 'demo',
        name: draft.name.trim().isEmpty ? 'Sua casa' : draft.name.trim(),
        place: '',
        status: 'approved',
        pendingAdmin: false,
      );
    }
    final income = double.tryParse(
      draft.incomeReais.trim().replaceAll(',', '.'),
    );
    try {
      final raw = await scapeSupabase.rpc<Object?>(
        'adopt_precreated_venue',
        params: {
          'p_venue_id': venueId,
          'p_name': draft.name.trim(),
          'p_city_id': draft.cityId,
          'p_neighborhood': draft.neighborhood.trim(),
          'p_street': draft.street.trim(),
          'p_address_number': draft.number.trim(),
          'p_postal_code': draft.postalCode,
          'p_phone': draft.phone,
          'p_document': draft.documentNumber,
          'p_income': income,
          'p_code': code,
        },
      );
      return adoptionFromRpc(raw);
    } on AdoptionFailure {
      rethrow;
    } on Object catch (error) {
      throw AdoptionFailure(adoptionFailureText(error));
    }
  }

  @override
  Future<AdoptionResult> declineEmail({required String venueId}) async {
    if (!scapeUsesLiveBackend) {
      return AdoptionResult(
        outcome: 'admin',
        venueId: venueId,
        name: '',
        place: '',
        status: 'approved',
        pendingAdmin: true,
      );
    }
    final draft = AdoptionRequest.draft;
    try {
      final raw = await scapeSupabase.rpc<Object?>(
        draft == null ? 'decline_adopt_email' : 'decline_adopt_email_fiscal',
        params: {
          'p_venue_id': venueId,
          if (draft != null) ..._fiscalRpc(draft),
        },
      );
      return adoptionFromRpc(raw);
    } on AdoptionFailure {
      rethrow;
    } on Object catch (error) {
      throw AdoptionFailure(adoptionFailureText(error));
    }
  }
}
