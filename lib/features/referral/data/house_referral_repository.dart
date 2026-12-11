import 'package:scapematch/features/referral/domain/house_referral.dart';

abstract class HouseReferralRepository {
  Future<HouseReferralPanel?> current();
  Future<HouseReferralPanel> ensure(String displayName);
  Future<void> setPayout(String kind, {String? pixKey, String? holderName});
}

class FakeHouseReferralRepository implements HouseReferralRepository {
  FakeHouseReferralRepository({HouseReferralPanel? panel, bool empty = false})
    : panel = empty
          ? null
          : (panel ??
                const HouseReferralPanel(
                  displayName: 'Nícolas',
                  code: 'CASA7F3A',
                  payoutKind: 'points',
                  commissionCents: 1500,
                  houses: [
                    HouseReferralHouse(name: 'Escape 60', status: 'pending'),
                  ],
                ));

  HouseReferralPanel? panel;

  @override
  Future<HouseReferralPanel?> current() async => panel;

  @override
  Future<HouseReferralPanel> ensure(String displayName) async {
    ensureCalls += 1;
    panel = HouseReferralPanel(
      displayName: displayName.trim().isEmpty ? 'Nícolas' : displayName.trim(),
      code: panel?.code ?? 'CASA7F3A',
      payoutKind: panel?.payoutKind ?? 'points',
      commissionCents: panel?.commissionCents ?? 0,
      houses: panel?.houses ?? const [],
    );
    return panel!;
  }

  int ensureCalls = 0;
  int pixCalls = 0;

  @override
  Future<void> setPayout(
    String kind, {
    String? pixKey,
    String? holderName,
  }) async {
    if (kind == 'pix') pixCalls += 1;
    final currentPanel = panel;
    if (currentPanel == null) return;
    panel = HouseReferralPanel(
      displayName: currentPanel.displayName,
      code: currentPanel.code,
      payoutKind: kind,
      commissionCents: currentPanel.commissionCents,
      houses: currentPanel.houses,
    );
  }
}
