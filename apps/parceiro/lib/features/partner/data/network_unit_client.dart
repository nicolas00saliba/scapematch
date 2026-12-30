import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/domain/network_unit.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_draft.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

class NetworkUnitFailure implements Exception {
  const NetworkUnitFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

String networkUnitFailureText(Object error) {
  if (error is NetworkUnitFailure) return error.message;
  final text = error is PostgrestException
      ? error.message.toLowerCase()
      : error.toString().toLowerCase();
  if (text.contains('dados incompletos')) {
    return 'Faltam dados fiscais, CEP, telefone ou endereço de alguma unidade.';
  }
  if (text.contains('documento invalido')) {
    return 'Confira o CNPJ ou o CPF de cada unidade.';
  }
  if (text.contains('not owner') || text.contains('casa nao reivindicada')) {
    return 'Só o dono da unidade já reivindicada pode trazer as outras.';
  }
  if (text.contains('casa nao encontrada') || text.contains('casa sem rede')) {
    return 'Não encontrei outras unidades desta rede.';
  }
  return 'Não foi possível trazer as unidades. Tente de novo.';
}

abstract class NetworkUnitClient {
  Future<List<NetworkUnitOffer>> list(String venueId);
  Future<int> adopt({
    required String sourceVenueId,
    required List<Map<String, String>> units,
  });
}

class LiveNetworkUnitClient implements NetworkUnitClient {
  const LiveNetworkUnitClient();

  @override
  Future<List<NetworkUnitOffer>> list(String venueId) async {
    if (!scapeUsesLiveBackend) return const [];
    try {
      final raw = await scapeSupabase.rpc<Object?>(
        'list_unclaimed_network_units',
        params: {'p_venue_id': venueId},
      );
      return networkUnitsFromRpc(raw);
    } on Object catch (error) {
      throw NetworkUnitFailure(networkUnitFailureText(error));
    }
  }

  @override
  Future<int> adopt({
    required String sourceVenueId,
    required List<Map<String, String>> units,
  }) async {
    if (!scapeUsesLiveBackend) return units.length;
    try {
      final raw = await scapeSupabase.rpc<Object?>(
        'adopt_network_units',
        params: {
          'p_source_venue_id': sourceVenueId,
          'p_units': [
            for (final unit in units)
              {
                'venue_id': unit['venue_id'],
                if ((unit['postal_code'] ?? '').isNotEmpty)
                  'postal_code': VenueDraft.digits(unit['postal_code']!),
                if ((unit['phone'] ?? '').isNotEmpty)
                  'phone': VenueDraft.digits(unit['phone']!),
                if ((unit['street_address'] ?? '').isNotEmpty)
                  'street_address': unit['street_address'],
                if ((unit['address_number'] ?? '').isNotEmpty)
                  'address_number': unit['address_number'],
                if ((unit['document_mode'] ?? '').isNotEmpty)
                  'document_mode': unit['document_mode'],
                if ((unit['document_number'] ?? '').isNotEmpty)
                  'document_number': VenueDraft.digits(
                    unit['document_number']!,
                  ),
                if ((unit['document_kind'] ?? '').isNotEmpty)
                  'document_kind': unit['document_kind'],
                if ((unit['income_value'] ?? '').isNotEmpty)
                  'income_value': unit['income_value'],
                if ((unit['company_type'] ?? '').isNotEmpty)
                  'company_type': unit['company_type'],
              },
          ],
        },
      );
      if (raw is Map && raw['count'] is num) {
        return (raw['count'] as num).toInt();
      }
      return units.length;
    } on Object catch (error) {
      throw NetworkUnitFailure(networkUnitFailureText(error));
    }
  }
}

final networkUnitClientProvider = Provider<NetworkUnitClient>(
  (ref) => const LiveNetworkUnitClient(),
);

/// Unidades cuja oferta já foi dispensada nesta sessão.
/// Trocar de unidade no seletor não reabre as mesmas fichas.
/// Unidade nova da rede, que entra depois, volta a aparecer.
class NetworkOfferDismissed extends Notifier<Set<String>> {
  @override
  Set<String> build() => <String>{};

  void dismiss() {
    state = {...state, '*'};
  }

  void dismissIds(Iterable<String> ids) {
    state = {...state, ...ids};
  }

  bool hides(String venueId) => state.contains('*') || state.contains(venueId);
}

final networkOfferDismissedProvider =
    NotifierProvider<NetworkOfferDismissed, Set<String>>(
      NetworkOfferDismissed.new,
    );

/// Confirmação depois de trazer unidades. Fica no provider para sobreviver
/// ao reload da sessão.
class NetworkOfferConfirmed extends Notifier<bool> {
  @override
  bool build() => false;

  void show() {
    state = true;
  }

  void clear() {
    state = false;
  }
}

final networkOfferConfirmedProvider =
    NotifierProvider<NetworkOfferConfirmed, bool>(NetworkOfferConfirmed.new);
