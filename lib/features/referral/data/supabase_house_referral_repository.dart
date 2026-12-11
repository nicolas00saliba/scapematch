import 'package:scapematch/features/referral/data/house_referral_repository.dart';
import 'package:scapematch/features/referral/domain/house_referral.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseHouseReferralRepository implements HouseReferralRepository {
  SupabaseHouseReferralRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<HouseReferralPanel?> current() async {
    final raw = await _client.rpc('my_house_referral_panel');
    if (raw is! Map || raw['code'] == null) return null;
    return _panel(raw);
  }

  @override
  Future<HouseReferralPanel> ensure(String displayName) async {
    await _client.rpc('ensure_house_referrer', params: {'p_name': displayName});
    final panel = await current();
    if (panel == null) {
      throw StateError('painel vazio');
    }
    return panel;
  }

  @override
  Future<void> setPayout(
    String kind, {
    String? pixKey,
    String? holderName,
  }) async {
    await _client.rpc(
      'set_house_referrer_payout',
      params: {
        'p_kind': kind,
        'p_pix_key': ?pixKey,
        'p_holder_name': ?holderName,
      },
    );
  }

  HouseReferralPanel _panel(Map raw) {
    final houses = raw['houses'];
    return HouseReferralPanel(
      displayName: '${raw['display_name'] ?? ''}',
      code: '${raw['code']}',
      payoutKind: '${raw['payout_kind'] ?? 'points'}',
      commissionCents: raw['commission_cents'] is num
          ? (raw['commission_cents'] as num).toInt()
          : 0,
      houses: [
        if (houses is List)
          for (final item in houses)
            if (item is Map)
              HouseReferralHouse(
                name: '${item['name'] ?? ''}',
                status: '${item['status'] ?? 'pending'}',
              ),
      ],
    );
  }
}
