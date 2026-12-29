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
    return 'Faltam CEP ou telefone de alguma unidade.';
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

/// A oferta da rede foi adiada nesta sessão, para a conta inteira.
/// Trocar de unidade no seletor não reabre o passo.
class NetworkOfferDismissed extends Notifier<bool> {
  @override
  bool build() => false;

  void dismiss() {
    state = true;
  }
}

final networkOfferDismissedProvider =
    NotifierProvider<NetworkOfferDismissed, bool>(NetworkOfferDismissed.new);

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
