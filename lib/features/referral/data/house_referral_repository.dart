import 'package:scapematch/features/referral/domain/house_referral.dart';

abstract class HouseReferralRepository {
  Future<HouseReferralPanel?> current();
  Future<HouseReferralPanel> ensure(String displayName);
  Future<void> setPayout(String kind);
}

class FakeHouseReferralRepository implements HouseReferralRepository {
  HouseReferralPanel? panel = const HouseReferralPanel(
    displayName: 'Nícolas',
    code: 'CASA7F3A',
    payoutKind: 'points',
    commissionCents: 1500,
    houses: [HouseReferralHouse(name: 'Escape 60', status: 'pending')],
  );

  @override
  Future<HouseReferralPanel?> current() async => panel;

  @override
  Future<HouseReferralPanel> ensure(String displayName) async {
    panel = HouseReferralPanel(
      displayName: displayName.trim().isEmpty ? 'Nícolas' : displayName.trim(),
      code: panel?.code ?? 'CASA7F3A',
      payoutKind: panel?.payoutKind ?? 'points',
      commissionCents: panel?.commissionCents ?? 0,
      houses: panel?.houses ?? const [],
    );
    return panel!;
  }

  @override
  Future<void> setPayout(String kind) async {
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
