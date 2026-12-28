import 'dart:math';

import 'package:dominio/dominio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/cities/domain/city.dart';
import 'package:scapematch_admin/admin_format.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final adminApiProvider = Provider<AdminApi>((ref) {
  if (!scapeUsesLiveBackend) {
    throw StateError('O Admin real ainda não ligou o Supabase.');
  }
  return SupabaseAdminApi(scapeSupabase);
});

abstract class AdminApi {
  Future<AdminWho> whoami();
  Future<VenueBoard> venues({String? status, String? query});
  Future<VenueProfile> venue(String id);
  Future<ReviewResult> reviewVenue(String id, String decision);
  Future<void> suspendVenue(String id, bool suspended);
  Future<VenueProfile> updateVenue(String id, Map<String, Object?> patch);

  /// Municípios de uma UF, do catálogo do servidor (public.cities).
  Future<List<City>> cities(String stateCode);
  Future<void> setCommission({String? venueId, required int bps});
  Future<List<PlayerRow>> players(String? query);
  Future<PlayerProfile> player(String id);
  Future<void> suspendPlayer(String id, bool suspended);
  Future<List<ReviewRow>> referralQueue();
  Future<void> decideReferral({
    String? userId,
    String? venueId,
    required String decision,
  });
  Future<Map<String, Object?>> rewardSettings();
  Future<Map<String, Object?>> saveRewardSettings(Map<String, Object?> patch);
  Future<List<Map<String, Object?>>> rewardHistory();
  Future<Map<String, Object?>> passportSettings();
  Future<Map<String, Object?>> savePassportSettings(Map<String, Object?> patch);
  Future<EarningsReport> earnings({
    DateTime? from,
    DateTime? to,
    String? venueId,
    bool includeTest = false,
  });
  Future<PlayerPage> searchPlayers({
    String? query,
    bool includeTest = false,
    int limit = 40,
    int offset = 0,
  });
  Future<JsonPage> searchAudit({
    String? action,
    String? actor,
    DateTime? from,
    DateTime? to,
    int limit = 40,
    int offset = 0,
  });
  Future<JsonPage> commissionHistory({int limit = 40, int offset = 0});
  Future<JsonPage> ruleHistory({String? table, int limit = 40, int offset = 0});
  Future<CheckoutSettings> checkoutSettings();
  Future<void> saveCheckout({
    required String confirm,
    required int maxInterestFree,
    required int pixFeeCents,
    required int cardFeeCents,
    required int cardFeeBps,
  });
  Future<ScapeLiability> scapeLiability();
  Future<HighlightsBoard> highlights();
  Future<void> setHighlight(String kind, String id, int? rank);
  Future<List<AuditRow>> audit();
  Future<String?> provisionWallet(String venueId);
  Future<List<VenueClaimRow>> venueClaims();
  Future<List<CatalogPlayRequestRow>> catalogPlayRequests();
  Future<List<CalendarUnmappedRow>> calendarUnmapped();
  Future<List<ReferralPayoutRow>> referralPayouts();
  Future<void> approveReferralPayout(String id);
  Future<void> reviewVenueClaim(String id, String decision);
  Future<void> setVenueContacts(String venueId, String email, String phone);
  Future<PaymentsBoard> payments();
  Future<PlatformCacReport> platformCac({
    required DateTime from,
    required DateTime to,
  });
  Future<bool> setVenuePayoutsEnabled(bool enabled);
  Future<PagbankSignupSettings> pagbankSignupSettings();
  Future<void> disablePagbankSignup();
  Future<void> releasePagbankSignupHold();
  Future<DivergenceBoard> divergences();
  Future<List<PartnerInvite>> listPartnerInvites();
  Future<PartnerInvite> createPartnerInvite({
    required String label,
    required String cityId,
    String? badge,
    String? prefix,
  });
  Future<FiscalAttentionBoard> fiscalAttention();
  Future<VenueTaxRegistration> venueTax(String venueId);
  Future<IntermediationReport> intermediationReport({
    required int year,
    required int month,
    String? venueId,
    int limit = intermediationReportPageSize,
    int offset = 0,
  });
}

/// O banco recusou o pedido. A mensagem é a do `raise` (SQLSTATE 22023).
class PartnerInvite {
  const PartnerInvite({
    required this.id,
    required this.code,
    required this.active,
    this.label,
    this.cityId,
    this.badge,
    this.codePrefix,
    this.createdAt,
  });

  final String id;
  final String code;
  final bool active;
  final String? label;
  final String? cityId;
  final String? badge;
  final String? codePrefix;
  final DateTime? createdAt;
}

class AdminRejected implements Exception {
  const AdminRejected(this.message);

  final String message;

  @override
  String toString() => message;
}

class AdminWho {
  const AdminWho({required this.name, required this.email});
  final String name;
  final String email;
}

class VenueBoard {
  const VenueBoard({required this.platformBps, required this.houses});
  final int platformBps;
  final List<VenueRow> houses;
}

class VenueRow {
  const VenueRow({
    required this.id,
    required this.name,
    required this.cityId,
    required this.status,
    required this.suspended,
    required this.hasWallet,
    required this.commissionBps,
    required this.commissionOverride,
  });
  final String id;
  final String name;
  final String cityId;
  final String status;
  final bool suspended;
  final bool hasWallet;
  final int commissionBps;
  final bool commissionOverride;
}

class VenueProfile {
  const VenueProfile({
    required this.id,
    required this.name,
    required this.cityId,
    required this.neighborhood,
    required this.streetAddress,
    required this.addressNumber,
    required this.postalCode,
    required this.phone,
    required this.category,
    required this.badge,
    required this.status,
    required this.suspended,
    required this.hasWallet,
    required this.documentKind,
    required this.documentLast4,
    required this.ownerName,
    required this.ownerEmail,
    required this.platformBps,
    required this.commissionBps,
    required this.commissionOverride,
    required this.rooms,
    required this.snapshots,
    this.cityName = '',
    this.cityStateCode = '',
    this.isTest = false,
    this.officialEmail = '',
    this.officialPhone = '',
    this.mergedInto = '',
  });
  final String id;
  final String name;
  final String cityId;
  final String cityName;
  final String cityStateCode;
  final bool isTest;
  final String officialEmail;
  final String officialPhone;
  final String mergedInto;
  final String neighborhood;
  final String streetAddress;
  final String addressNumber;
  final String postalCode;
  final String phone;
  final String category;
  final String badge;
  final String status;
  final bool suspended;
  final bool hasWallet;
  final String documentKind;
  final String documentLast4;
  final String ownerName;
  final String ownerEmail;
  final int platformBps;
  final int commissionBps;
  final bool commissionOverride;
  final List<NamedRank> rooms;
  final List<ChargeSnapshot> snapshots;
}

class ChargeSnapshot {
  const ChargeSnapshot({
    required this.id,
    required this.commissionBps,
    required this.status,
  });
  final String id;
  final int commissionBps;
  final String status;
}

class NamedRank {
  const NamedRank({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.rank,
  });
  final String id;
  final String name;
  final String subtitle;
  final int? rank;
}

class ReferralPayoutRow {
  const ReferralPayoutRow({
    required this.id,
    required this.venueName,
    required this.amountCents,
  });

  final String id;
  final String venueName;
  final int amountCents;
}

class CalendarUnmappedRow {
  const CalendarUnmappedRow({
    required this.id,
    required this.venueName,
    required this.title,
    required this.externalId,
    required this.fantasyName,
  });

  final String id;
  final String venueName;
  final String title;
  final String externalId;
  final String fantasyName;
}

class CatalogPlayRequestRow {
  const CatalogPlayRequestRow({
    required this.id,
    required this.name,
    required this.cityName,
    required this.interestCount,
  });

  final String id;
  final String name;
  final String cityName;
  final int interestCount;
}

class VenueClaimRow {
  const VenueClaimRow({
    required this.id,
    required this.venueId,
    required this.venueName,
    required this.claimantLabel,
    required this.createdAt,
    this.kind = 'reivindicacao',
    this.pendingCount = 1,
    this.duplicateName = '',
  });

  final String id;
  final String venueId;
  final String venueName;
  final String claimantLabel;
  final DateTime? createdAt;

  /// `reivindicacao` de uma casa que já existe, ou `nova`.
  final String kind;

  /// Pedidos pendentes na mesma casa. Mais de um é conflito.
  final int pendingCount;

  /// Casa parecida, quando o cadastro novo avisou duplicata.
  final String duplicateName;
}

class ReviewResult {
  const ReviewResult({required this.status, required this.needsSubaccount});
  final String status;
  final bool needsSubaccount;
}

class PlayerRow {
  const PlayerRow({
    required this.id,
    required this.name,
    required this.email,
    required this.suspended,
  });
  final String id;
  final String name;
  final String email;
  final bool suspended;
}

class PlayerProfile {
  const PlayerProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    required this.username,
    required this.suspended,
    required this.referralCode,
    required this.availablePoints,
    required this.pendingPoints,
    required this.pointValueCents,
    required this.tier,
    required this.tierBonusBps,
    required this.activeReferrals,
    required this.referredBy,
    required this.referralsMade,
    required this.reservations,
    required this.entries,
  });
  final String id;
  final String name;
  final String email;
  final String phone;
  final String username;
  final bool suspended;
  final String referralCode;
  final int availablePoints;
  final int pendingPoints;
  final int pointValueCents;
  final String tier;
  final int tierBonusBps;
  final int activeReferrals;
  final String referredBy;
  final List<String> referralsMade;
  final List<String> reservations;
  final List<String> entries;
}

class ReviewRow {
  const ReviewRow({
    required this.kind,
    required this.userId,
    required this.venueId,
    required this.label,
    required this.entryCount,
    required this.amountCents,
  });
  final String kind;
  final String? userId;
  final String? venueId;
  final String label;
  final int entryCount;
  final int amountCents;
}

class EarningsReport {
  const EarningsReport({
    required this.grossCommissionCents,
    required this.rewardsRedeemedCents,
    required this.cashbackIssuedCents,
    required this.cashbackPlatformCents,
    required this.openPoints,
    required this.openPointsCents,
    required this.pendingPoints,
    required this.pagbankFeeCents,
    required this.pagbankFeeRows,
    required this.byVenue,
    required this.openComponents,
    this.rewardsSubsidyCents = 0,
    this.rewardsPointsCents = 0,
  });
  final int grossCommissionCents;
  final int rewardsRedeemedCents;
  final int cashbackIssuedCents;
  final int cashbackPlatformCents;
  final int openPoints;
  final int openPointsCents;
  final int pendingPoints;
  final int? pagbankFeeCents;
  final int pagbankFeeRows;
  final List<VenueEarnings> byVenue;
  final List<OpenComponent> openComponents;
  final int rewardsSubsidyCents;
  final int rewardsPointsCents;
}

class PlayerPage {
  const PlayerPage({required this.total, required this.rows});
  final int total;
  final List<PlayerRow> rows;
}

class JsonPage {
  const JsonPage({required this.total, required this.rows});
  final int total;
  final List<Map<String, Object?>> rows;
}

class CheckoutSettings {
  const CheckoutSettings({
    required this.maxInterestFree,
    required this.pixFeeCents,
    required this.cardFeeCents,
    required this.cardFeeBps,
    required this.chargeReadsConfig,
  });
  final int maxInterestFree;
  final int pixFeeCents;
  final int cardFeeCents;
  final int cardFeeBps;
  final bool chargeReadsConfig;
}

class VenueEarnings {
  const VenueEarnings({
    required this.venueId,
    required this.name,
    required this.grossCommissionCents,
    required this.rewardsRedeemedCents,
    required this.cashbackIssuedCents,
    required this.openDebtCents,
  });
  final String venueId;
  final String name;
  final int grossCommissionCents;
  final int rewardsRedeemedCents;
  final int cashbackIssuedCents;
  final int openDebtCents;
}

class OpenComponent {
  const OpenComponent({
    required this.venueName,
    required this.kind,
    required this.direction,
    required this.openCents,
    required this.allOrNothing,
  });
  final String venueName;
  final String kind;
  final String direction;
  final int openCents;
  final bool allOrNothing;
}

class HighlightsBoard {
  const HighlightsBoard({
    required this.venues,
    required this.rooms,
    required this.news,
  });
  final List<NamedRank> venues;
  final List<NamedRank> rooms;
  final List<NamedRank> news;
}

class PaymentLine {
  const PaymentLine({
    required this.id,
    required this.title,
    required this.detail,
    required this.when,
  });

  final String id;
  final String title;
  final String detail;
  final DateTime? when;
}

class WebhookErrorLine {
  const WebhookErrorLine({
    required this.id,
    required this.source,
    required this.code,
    required this.providerRef,
    required this.when,
  });

  final String id;
  final String source;
  final String code;
  final String providerRef;
  final DateTime? when;
}

class PagbankSignupSettings {
  const PagbankSignupSettings({
    required this.apiEnabled,
    required this.heldOff,
    required this.lastProbeCode,
  });

  final bool apiEnabled;
  final bool heldOff;
  final String lastProbeCode;

  static const off = PagbankSignupSettings(
    apiEnabled: false,
    heldOff: false,
    lastProbeCode: '',
  );
}

class PaymentsBoard {
  const PaymentsBoard({
    required this.pagbankToken,
    required this.pagbankBaseUrlProduction,
    required this.pagbankWebhookSecret,
    required this.pagbankWebhookEmail,
    required this.venueWithdrawalsSecret,
    required this.vaultUrl,
    required this.vaultSecret,
    required this.payoutsEnabled,
    required this.cronLastFailed,
    required this.cronFailureCode,
    required this.charges,
    required this.refunds,
    required this.withdrawals,
    required this.webhookErrors,
  });

  final bool? pagbankToken;
  final bool? pagbankBaseUrlProduction;
  final bool? pagbankWebhookSecret;
  final bool? pagbankWebhookEmail;
  final bool? venueWithdrawalsSecret;
  final bool vaultUrl;
  final bool vaultSecret;
  final bool payoutsEnabled;
  final bool? cronLastFailed;
  final String? cronFailureCode;
  final List<PaymentLine> charges;
  final List<PaymentLine> refunds;
  final List<PaymentLine> withdrawals;
  final List<WebhookErrorLine> webhookErrors;
}

class PlatformCacAlert {
  const PlatformCacAlert({
    required this.id,
    required this.venueName,
    required this.amountCents,
    required this.status,
    required this.lastError,
    required this.attempts,
  });

  final String id;
  final String venueName;
  final int amountCents;
  final String status;
  final String lastError;
  final int attempts;
}

class PlatformCacReport {
  const PlatformCacReport({
    required this.assumedCents,
    required this.paidCents,
    required this.pendingCents,
    required this.failedCents,
    required this.alerts,
  });

  final int assumedCents;
  final int paidCents;
  final int pendingCents;
  final int failedCents;
  final List<PlatformCacAlert> alerts;

  static const empty = PlatformCacReport(
    assumedCents: 0,
    paidCents: 0,
    pendingCents: 0,
    failedCents: 0,
    alerts: [],
  );
}

class DivergenceRow {
  const DivergenceRow({
    required this.kind,
    required this.providerRef,
    required this.localId,
    required this.expected,
    required this.actual,
    required this.when,
  });

  final String kind;
  final String providerRef;
  final String localId;
  final String expected;
  final String actual;
  final DateTime? when;
}

class DivergenceBoard {
  const DivergenceBoard({
    required this.startedAt,
    required this.paymentCount,
    required this.transferCount,
    required this.divergenceCount,
    required this.truncated,
    required this.rows,
  });

  final DateTime? startedAt;
  final int paymentCount;
  final int transferCount;
  final int divergenceCount;
  final bool truncated;
  final List<DivergenceRow> rows;

  static const empty = DivergenceBoard(
    startedAt: null,
    paymentCount: 0,
    transferCount: 0,
    divergenceCount: 0,
    truncated: false,
    rows: [],
  );
}

class AuditRow {
  const AuditRow({
    this.actorId = '',
    this.actorName = '',
    required this.action,
    required this.targetTable,
    required this.targetId,
    required this.createdAt,
    required this.before,
    required this.after,
  });
  final String actorId;
  final String actorName;
  final String action;
  final String targetTable;
  final String targetId;
  final DateTime? createdAt;
  final String before;
  final String after;
}

class SupabaseAdminApi implements AdminApi {
  SupabaseAdminApi(this._client);
  final SupabaseClient _client;

  Future<dynamic> _rpc(String name, [Map<String, dynamic>? params]) {
    return _client.rpc(name, params: params);
  }

  @override
  Future<AdminWho> whoami() async {
    final row = _map(await _rpc('admin_whoami'));
    return AdminWho(
      name: _text(row['display_name'], 'Admin'),
      email: _text(row['email']),
    );
  }

  @override
  Future<VenueBoard> venues({String? status, String? query}) async {
    final row = _map(
      await _rpc('admin_list_venues', {'p_status': status, 'p_query': query}),
    );
    return VenueBoard(
      platformBps: _int(row['platform_bps']),
      houses: [
        for (final item in _list(row['houses']))
          VenueRow(
            id: _text(item['id']),
            name: _text(item['name']),
            cityId: _text(item['city_id']),
            status: _text(item['status']),
            suspended: item['suspended'] == true,
            hasWallet: item['has_wallet'] == true,
            commissionBps: _int(item['commission_bps']),
            commissionOverride: item['commission_override'] == true,
          ),
      ],
    );
  }

  @override
  Future<VenueProfile> venue(String id) async {
    return _venue(_map(await _rpc('admin_venue', {'p_venue_id': id})));
  }

  VenueProfile _venue(Map<String, dynamic> row) {
    return VenueProfile(
      id: _text(row['id']),
      name: _text(row['name']),
      cityId: _text(row['city_id']),
      cityName: _text(row['city_name']),
      cityStateCode: _text(row['city_state_code']),
      isTest: row['is_test'] == true,
      officialEmail: _text(row['official_email']),
      officialPhone: _text(row['official_phone']),
      mergedInto: _text(row['merged_into']),
      neighborhood: _text(row['neighborhood']),
      streetAddress: _text(row['street_address']),
      addressNumber: _text(row['address_number']),
      postalCode: _text(row['postal_code']),
      phone: _text(row['phone']),
      category: _text(row['category']),
      badge: _text(row['badge']),
      status: _text(row['status']),
      suspended: row['suspended'] == true,
      hasWallet: row['has_wallet'] == true,
      documentKind: _text(row['document_kind']),
      documentLast4: _text(row['document_last4']),
      ownerName: _text(row['owner_name']),
      ownerEmail: _text(row['owner_email']),
      platformBps: _int(row['platform_bps']),
      commissionBps: _int(row['commission_bps']),
      commissionOverride: row['commission_override'] == true,
      rooms: [
        for (final item in _list(row['rooms']))
          NamedRank(
            id: _text(item['id']),
            name: _text(item['name']),
            subtitle: '',
            rank: _intOrNull(item['featured_rank']),
          ),
      ],
      snapshots: [
        for (final item in _list(row['snapshots']))
          ChargeSnapshot(
            id: _text(item['id']),
            commissionBps: _int(item['commission_bps']),
            status: _text(item['status']),
          ),
      ],
    );
  }

  @override
  Future<ReviewResult> reviewVenue(String id, String decision) async {
    final row = _map(
      await _rpc('admin_review_venue', {
        'p_venue_id': id,
        'p_decision': decision,
      }),
    );
    return ReviewResult(
      status: _text(row['status']),
      needsSubaccount: row['needs_subaccount'] == true,
    );
  }

  @override
  Future<void> suspendVenue(String id, bool suspended) async {
    await _rpc('admin_suspend_venue', {
      'p_venue_id': id,
      'p_suspended': suspended,
    });
  }

  @override
  Future<VenueProfile> updateVenue(
    String id,
    Map<String, Object?> patch,
  ) async {
    return _venue(
      _map(
        await _rpc('admin_update_venue', {'p_venue_id': id, 'p_patch': patch}),
      ),
    );
  }

  @override
  Future<List<City>> cities(String stateCode) async {
    // Uma UF tem no máximo 853 municípios (MG), abaixo do corte de 1000
    // linhas da API.
    final rows = await _client
        .from('cities')
        .select('id, name, state_code, state_name')
        .eq('state_code', stateCode.toUpperCase())
        .order('name');
    return [
      for (final row in rows)
        City(
          id: _text(row['id']),
          name: _text(row['name']),
          stateCode: _text(row['state_code']),
          stateName: _text(row['state_name']),
        ),
    ];
  }

  @override
  Future<void> setCommission({String? venueId, required int bps}) async {
    try {
      await _rpc('admin_set_commission', {
        'p_venue_id': venueId,
        'p_commission_bps': bps,
      });
    } on PostgrestException catch (error) {
      throw AdminRejected(error.message);
    }
  }

  @override
  Future<List<PlayerRow>> players(String? query) async {
    final rows = _list(await _rpc('admin_list_players', {'p_query': query}));
    return [
      for (final item in rows)
        PlayerRow(
          id: _text(item['id']),
          name: _text(item['display_name']),
          email: _text(item['email']),
          suspended: item['suspended'] == true,
        ),
    ];
  }

  @override
  Future<PlayerProfile> player(String id) async {
    final row = _map(await _rpc('admin_player', {'p_user_id': id}));
    final referred = row['referred_by'];
    return PlayerProfile(
      id: _text(row['id']),
      name: _text(row['display_name']),
      email: _text(row['email']),
      phone: _text(row['phone']),
      username: _text(row['username']),
      suspended: row['suspended'] == true,
      referralCode: _text(row['referral_code']),
      availablePoints: _int(row['available_points']),
      pendingPoints: _int(row['pending_points']),
      pointValueCents: _int(row['point_value_cents'], fallback: 1),
      tier: _text(row['tier'], 'inicial'),
      tierBonusBps: _int(row['tier_bonus_bps']),
      activeReferrals: _int(row['active_referrals']),
      referredBy: referred is Map
          ? _text(referred['code'], _text(referred['status']))
          : '',
      referralsMade: [
        for (final item in _list(row['referrals_made']))
          '${_text(item['status'])} · ${_text(item['subject_kind'])}',
      ],
      reservations: [
        for (final item in _list(row['reservations']))
          '${_text(item['room_name'])} · ${_text(item['venue_name'])} · ${whenLabel(DateTime.tryParse(_text(item['starts_at'])))} · ${_text(item['payment_status'])}',
      ],
      entries: [
        for (final item in _list(row['entries']))
          '${_text(item['kind'])} ${_int(item['points'])} pts · ${_text(item['program'])} · ${_text(item['review_status'], 'livre')}',
      ],
    );
  }

  @override
  Future<void> suspendPlayer(String id, bool suspended) async {
    await _rpc('admin_suspend_player', {
      'p_user_id': id,
      'p_suspended': suspended,
    });
  }

  @override
  Future<List<ReviewRow>> referralQueue() async {
    return [
      for (final item in _list(await _rpc('admin_referral_queue')))
        ReviewRow(
          kind: _text(item['subject_kind']),
          userId: _text(item['subject_user_id']).isEmpty
              ? null
              : _text(item['subject_user_id']),
          venueId: _text(item['subject_venue_id']).isEmpty
              ? null
              : _text(item['subject_venue_id']),
          label: _text(item['label']),
          entryCount: _int(item['entry_count']),
          amountCents: _int(item['amount_cents']),
        ),
    ];
  }

  @override
  Future<void> decideReferral({
    String? userId,
    String? venueId,
    required String decision,
  }) async {
    await _rpc('admin_decide_referral_account', {
      'p_subject_user_id': userId,
      'p_subject_venue_id': venueId,
      'p_decision': decision,
    });
  }

  @override
  Future<Map<String, Object?>> rewardSettings() async {
    return _map(await _rpc('admin_reward_settings'));
  }

  @override
  Future<Map<String, Object?>> saveRewardSettings(
    Map<String, Object?> patch,
  ) async {
    try {
      return _map(await _rpc('admin_save_reward_settings', {'p_patch': patch}));
    } on PostgrestException catch (error) {
      throw AdminRejected(error.message);
    }
  }

  @override
  Future<List<Map<String, Object?>>> rewardHistory() async {
    return _list(await _rpc('admin_reward_history'));
  }

  @override
  Future<Map<String, Object?>> passportSettings() async {
    return _map(await _rpc('admin_passport_settings'));
  }

  @override
  Future<Map<String, Object?>> savePassportSettings(
    Map<String, Object?> patch,
  ) async {
    try {
      return _map(
        await _rpc('admin_save_passport_settings', {'p_patch': patch}),
      );
    } on PostgrestException catch (error) {
      throw AdminRejected(error.message);
    }
  }

  @override
  Future<EarningsReport> earnings({
    DateTime? from,
    DateTime? to,
    String? venueId,
    bool includeTest = false,
  }) async {
    final row = _map(
      await _rpc('admin_earnings_report', {
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
        'p_venue_id': venueId,
        'p_include_test': includeTest,
      }),
    );
    return _earnings(row);
  }

  @override
  Future<ScapeLiability> scapeLiability() async {
    return ScapeLiability.fromJson(_map(await _rpc('admin_scape_liability')));
  }

  EarningsReport _earnings(Map<String, dynamic> row) {
    return EarningsReport(
      grossCommissionCents: _int(row['gross_commission_cents']),
      rewardsRedeemedCents: _int(row['rewards_redeemed_cents']),
      cashbackIssuedCents: _int(row['cashback_issued_cents']),
      cashbackPlatformCents: _int(row['cashback_platform_cents']),
      openPoints: _int(row['open_points']),
      openPointsCents: _int(row['open_points_cents']),
      pendingPoints: _int(row['pending_points']),
      pagbankFeeCents: _intOrNull(row['provider_fee_cents']),
      pagbankFeeRows: _int(row['pagbank_fee_rows']),
      rewardsSubsidyCents: _int(row['rewards_subsidy_cents']),
      rewardsPointsCents: _int(row['rewards_points_cents']),
      byVenue: [
        for (final item in _list(row['by_venue']))
          VenueEarnings(
            venueId: _text(item['venue_id']),
            name: _text(item['name']),
            grossCommissionCents: _int(item['gross_commission_cents']),
            rewardsRedeemedCents: _int(item['rewards_redeemed_cents']),
            cashbackIssuedCents: _int(item['cashback_issued_cents']),
            openDebtCents: _int(item['open_debt_cents']),
          ),
      ],
      openComponents: [
        for (final item in _list(row['open_components']))
          OpenComponent(
            venueName: _text(item['venue_name']),
            kind: _text(item['kind']),
            direction: _text(item['direction']),
            openCents: _int(item['open_cents']),
            allOrNothing: item['all_or_nothing'] == true,
          ),
      ],
    );
  }

  @override
  Future<HighlightsBoard> highlights() async {
    final row = _map(await _rpc('admin_highlights'));
    List<NamedRank> ranks(String key, String rankKey, String subtitleKey) {
      return [
        for (final item in _list(row[key]))
          NamedRank(
            id: _text(item['id']),
            name: _text(item['name'] ?? item['title']),
            subtitle: _text(item[subtitleKey]),
            rank: _intOrNull(item[rankKey]),
          ),
      ];
    }

    return HighlightsBoard(
      venues: ranks('venues', 'featured_rank', 'city_id'),
      rooms: ranks('rooms', 'featured_rank', 'venue_name'),
      news: ranks('news', 'carousel_rank', 'venue_name'),
    );
  }

  @override
  Future<void> setHighlight(String kind, String id, int? rank) async {
    await _rpc('admin_set_highlight', {
      'p_kind': kind,
      'p_id': id,
      'p_rank': rank,
    });
  }

  @override
  Future<List<AuditRow>> audit() async {
    final page = await searchAudit();
    return [
      for (final item in page.rows)
        AuditRow(
          actorId: _text(item['actor_id']),
          actorName: _text(item['actor_name']),
          action: _text(item['action']),
          targetTable: _text(item['target_table']),
          targetId: _text(item['target_id']),
          createdAt: DateTime.tryParse(_text(item['created_at'])),
          before: _text(item['before']),
          after: _text(item['after']),
        ),
    ];
  }

  JsonPage _jsonPage(dynamic raw) {
    final row = _map(raw);
    return JsonPage(
      total: _int(row['total']),
      rows: [
        for (final item in _list(row['rows'])) Map<String, Object?>.from(item),
      ],
    );
  }

  @override
  Future<PlayerPage> searchPlayers({
    String? query,
    bool includeTest = false,
    int limit = 40,
    int offset = 0,
  }) async {
    final page = _jsonPage(
      await _rpc('admin_search_players', {
        'p_query': query,
        'p_include_test': includeTest,
        'p_limit': limit,
        'p_offset': offset,
      }),
    );
    return PlayerPage(
      total: page.total,
      rows: [
        for (final item in page.rows)
          PlayerRow(
            id: _text(item['id']),
            name: _text(item['display_name']),
            email: _text(item['email']),
            suspended: item['suspended'] == true,
          ),
      ],
    );
  }

  @override
  Future<JsonPage> searchAudit({
    String? action,
    String? actor,
    DateTime? from,
    DateTime? to,
    int limit = 40,
    int offset = 0,
  }) async {
    final page = _jsonPage(
      await _rpc('admin_search_audit', {
        'p_action': action,
        'p_actor': actor,
        'p_from': from?.toUtc().toIso8601String(),
        'p_to': to?.toUtc().toIso8601String(),
        'p_limit': limit,
        'p_offset': offset,
      }),
    );
    return JsonPage(
      total: page.total,
      rows: [
        for (final item in page.rows)
          {
            'actor_id': _text(item['actor_id']),
            'actor_name': _text(item['actor_name']),
            'action': _text(item['action']),
            'target_table': _text(item['target_table']),
            'target_id': _text(item['target_id']),
            'created_at': _text(item['created_at']),
            'before': '${item['before_state'] ?? ''}',
            'after': '${item['after_state'] ?? ''}',
          },
      ],
    );
  }

  @override
  Future<JsonPage> commissionHistory({int limit = 40, int offset = 0}) async {
    return _jsonPage(
      await _rpc('admin_commission_history', {
        'p_limit': limit,
        'p_offset': offset,
      }),
    );
  }

  @override
  Future<JsonPage> ruleHistory({
    String? table,
    int limit = 40,
    int offset = 0,
  }) async {
    return _jsonPage(
      await _rpc('admin_rule_history', {
        'p_table': table,
        'p_limit': limit,
        'p_offset': offset,
      }),
    );
  }

  @override
  Future<CheckoutSettings> checkoutSettings() async {
    final row = _map(await _rpc('admin_checkout_settings'));
    return CheckoutSettings(
      maxInterestFree: _int(row['max_interest_free_installments']),
      pixFeeCents: _int(row['pix_receipt_fee_cents']),
      cardFeeCents: _int(row['card_receipt_fee_cents']),
      cardFeeBps: _int(row['card_receipt_fee_bps']),
      chargeReadsConfig: row['charge_function_reads_config'] == true,
    );
  }

  @override
  Future<void> saveCheckout({
    required String confirm,
    required int maxInterestFree,
    required int pixFeeCents,
    required int cardFeeCents,
    required int cardFeeBps,
  }) async {
    try {
      await _rpc('admin_save_checkout', {
        'p_confirm': confirm,
        'p_max_interest_free': maxInterestFree,
        'p_pix_receipt_fee_cents': pixFeeCents,
        'p_card_receipt_fee_cents': cardFeeCents,
        'p_card_receipt_fee_bps': cardFeeBps,
      });
    } on PostgrestException catch (error) {
      throw AdminRejected(error.message);
    }
  }

  @override
  Future<List<VenueClaimRow>> venueClaims() async {
    return [
      for (final item in _list(await _rpc('admin_list_venue_claims')))
        VenueClaimRow(
          id: _text(item['id']),
          venueId: _text(item['venue_id']),
          venueName: _text(item['venue_name']),
          claimantLabel: _text(item['claimant_label']),
          createdAt: DateTime.tryParse(_text(item['created_at'])),
          kind: _text(item['kind']).isEmpty
              ? 'reivindicacao'
              : _text(item['kind']),
          pendingCount: item['pending_count'] is num
              ? (item['pending_count'] as num).toInt()
              : 1,
          duplicateName: _text(item['duplicate_name']),
        ),
    ];
  }

  @override
  Future<List<CalendarUnmappedRow>> calendarUnmapped() async {
    return [
      for (final item in _list(await _rpc('admin_list_calendar_unmapped')))
        CalendarUnmappedRow(
          id: _text(item['id']),
          venueName: _text(item['venue_name']),
          title: _text(item['title']),
          externalId: _text(item['external_id']),
          fantasyName: _text(item['fantasy_name']),
        ),
    ];
  }

  @override
  Future<List<CatalogPlayRequestRow>> catalogPlayRequests() async {
    return [
      for (final item in _list(await _rpc('admin_catalog_play_requests')))
        CatalogPlayRequestRow(
          id: _text(item['id']),
          name: _text(item['name']),
          cityName: _text(item['city_name']),
          interestCount: item['interest_count'] is num
              ? (item['interest_count'] as num).toInt()
              : 0,
        ),
    ];
  }

  @override
  Future<List<ReferralPayoutRow>> referralPayouts() async {
    return [
      for (final item in _list(await _rpc('admin_house_referral_payouts')))
        ReferralPayoutRow(
          id: _text(item['id']),
          venueName: _text(item['venue_name']),
          amountCents: item['amount_cents'] is num
              ? (item['amount_cents'] as num).toInt()
              : 0,
        ),
    ];
  }

  @override
  Future<void> approveReferralPayout(String id) async {
    await _rpc('admin_approve_house_referral_payout', {'p_id': id});
  }

  @override
  Future<void> reviewVenueClaim(String id, String decision) async {
    await _rpc('admin_review_venue_claim', {
      'p_claim_id': id,
      'p_decision': decision,
    });
  }

  @override
  Future<void> setVenueContacts(
    String venueId,
    String email,
    String phone,
  ) async {
    try {
      await _rpc('admin_set_venue_contacts', {
        'p_venue_id': venueId,
        'p_email': email,
        'p_phone': phone,
      });
    } on PostgrestException catch (error) {
      throw AdminRejected(error.message);
    }
  }

  @override
  Future<PaymentsBoard> payments() async {
    final row = _map(await _rpc('admin_payments_board'));
    final ready = _map(row['readiness']);
    var pagbankToken = _optionalBool(null);
    var pagbankBase = _optionalBool(null);
    var pagbankWebhook = _optionalBool(null);
    var pagbankEmail = _optionalBool(null);
    var withdrawalsSecret = _optionalBool(null);
    try {
      final response = await _client.functions.invoke('payments-readiness');
      final data = response.data;
      if (data is Map) {
        pagbankToken = _optionalBool(data['pagbank_api_key']);
        pagbankBase = _optionalBool(data['pagbank_base_url_production']);
        pagbankWebhook = _optionalBool(data['pagbank_webhook_token']);
        pagbankEmail = _optionalBool(data['pagbank_webhook_email']);
        withdrawalsSecret = _optionalBool(data['venue_withdrawals_secret']);
      }
    } on Object {
      // A função ainda pode não estar publicada. O RPC cobre o Vault e a flag.
    }
    if (ready['vault_venue_withdrawals_secret'] == true) {
      withdrawalsSecret = true;
    }
    return PaymentsBoard(
      pagbankToken: pagbankToken,
      pagbankBaseUrlProduction: pagbankBase,
      pagbankWebhookSecret: pagbankWebhook,
      pagbankWebhookEmail: pagbankEmail,
      venueWithdrawalsSecret: withdrawalsSecret,
      vaultUrl: ready['vault_venue_withdrawals_url'] == true,
      vaultSecret: ready['vault_venue_withdrawals_secret'] == true,
      payoutsEnabled: ready['venue_payouts_enabled'] == true,
      cronLastFailed: _optionalBool(ready['cron_last_failed']),
      cronFailureCode: ready['cron_failure_code'] == null
          ? null
          : _text(ready['cron_failure_code']),
      charges: _paymentLines(_list(row['charges'])),
      refunds: _paymentLines(_list(row['refunds'])),
      withdrawals: [
        for (final item in _list(row['withdrawals']))
          PaymentLine(
            id: _text(item['id']),
            title: _text(item['venue_name'], 'Casa'),
            detail:
                '${_text(item['status'])} · ${_text(item['source'])} · ${reais(_int(item['amount_cents']))}',
            when: DateTime.tryParse(_text(item['created_at'])),
          ),
      ],
      webhookErrors: [
        for (final item in _list(row['webhook_errors']))
          WebhookErrorLine(
            id: _text(item['id']),
            source: _text(item['source']),
            code: _text(item['code']),
            providerRef: _text(item['provider_ref']),
            when: DateTime.tryParse(_text(item['created_at'])),
          ),
      ],
    );
  }

  @override
  Future<PlatformCacReport> platformCac({
    required DateTime from,
    required DateTime to,
  }) async {
    final row = _map(
      await _rpc('admin_platform_cac_report', {
        'p_from': _isoDay(from),
        'p_to': _isoDay(to),
      }),
    );
    return PlatformCacReport(
      assumedCents: _int(row['assumed_cents']),
      paidCents: _int(row['paid_cents']),
      pendingCents: _int(row['pending_cents']),
      failedCents: _int(row['failed_cents']),
      alerts: [
        for (final item in _list(row['alerts']))
          PlatformCacAlert(
            id: _text(item['id']),
            venueName: _text(item['venue_name'], 'Casa'),
            amountCents: _int(item['amount_cents']),
            status: _text(item['status']),
            lastError: _text(item['last_error']),
            attempts: _int(item['attempts']),
          ),
      ],
    );
  }

  List<PaymentLine> _paymentLines(List<Map<String, dynamic>> rows) {
    return [
      for (final item in rows)
        PaymentLine(
          id: _text(item['id']),
          title:
              '${_text(item['venue_name'], 'Casa')} · ${_text(item['billing_type'])}',
          detail:
              '${_text(item['status'])} · ${reais(_int(item['amount_cents']))}',
          when: DateTime.tryParse(_text(item['created_at'])),
        ),
    ];
  }

  @override
  Future<bool> setVenuePayoutsEnabled(bool enabled) async {
    final value = await _rpc('admin_set_venue_payouts_enabled', {
      'p_enabled': enabled,
    });
    return value == true;
  }

  @override
  Future<PagbankSignupSettings> pagbankSignupSettings() async {
    final row = _map(await _rpc('admin_pagbank_signup_settings'));
    return PagbankSignupSettings(
      apiEnabled: row['api_enabled'] == true,
      heldOff: row['held_off'] == true,
      lastProbeCode: _text(row['last_probe_code']),
    );
  }

  @override
  Future<void> disablePagbankSignup() async {
    await _rpc('admin_disable_pagbank_signup');
  }

  @override
  Future<void> releasePagbankSignupHold() async {
    await _rpc('admin_release_pagbank_signup_hold');
  }

  @override
  Future<DivergenceBoard> divergences() async {
    final row = _map(await _rpc('admin_payment_divergences'));
    final run = row['run'];
    final ready = run is Map ? _map(run) : <String, dynamic>{};
    return DivergenceBoard(
      startedAt: DateTime.tryParse(_text(ready['started_at'])),
      paymentCount: _int(ready['payment_count']),
      transferCount: _int(ready['transfer_count']),
      divergenceCount: _int(ready['divergence_count']),
      truncated: ready['truncated'] == true,
      rows: [
        for (final item in _list(row['rows']))
          DivergenceRow(
            kind: _text(item['kind']),
            providerRef: _text(item['provider_ref']),
            localId: _text(item['local_id']),
            expected: _text(item['expected']),
            actual: _text(item['actual']),
            when: DateTime.tryParse(_text(item['created_at'])),
          ),
      ],
    );
  }

  @override
  Future<String?> provisionWallet(String venueId) async {
    final FunctionResponse response;
    try {
      response = await _client.functions.invoke(
        'provision-venue-wallet',
        body: {'venue_id': venueId, 'surface': 'admin'},
      );
    } on FunctionException catch (error) {
      if (error.status == 409) return _accountExists;
      return 'A casa foi aprovada. A subconta PagBank não saiu nesta tentativa.';
    }
    final data = response.data;
    if (data is Map && data['error'] == 'pagbank_account_exists') {
      return _accountExists;
    }
    if (data is Map && data['error'] != null) {
      return 'A casa foi aprovada. A subconta PagBank não saiu nesta tentativa.';
    }
    final url = data is Map ? data['connect_url'] : null;
    if (url is String && url.startsWith('https://')) return url;
    return null;
  }

  @override
  Future<List<PartnerInvite>> listPartnerInvites() async {
    return [
      for (final item in _list(await _rpc('admin_list_partner_invites')))
        _partnerInvite(item),
    ];
  }

  @override
  Future<PartnerInvite> createPartnerInvite({
    required String label,
    required String cityId,
    String? badge,
    String? prefix,
  }) async {
    return _partnerInvite(
      _map(
        await _rpc('admin_create_partner_invite', {
          'p_label': label,
          'p_city_id': cityId,
          'p_badge': badge,
          'p_prefix': prefix,
        }),
      ),
    );
  }

  @override
  Future<FiscalAttentionBoard> fiscalAttention() async {
    return _fiscalAttention(_map(await _rpc('admin_fiscal_attention')));
  }

  @override
  Future<VenueTaxRegistration> venueTax(String venueId) async {
    final row = _map(await _rpc('admin_venue_tax', {'p_venue_id': venueId}));
    return VenueTaxRegistration(
      regime: taxRegimeFromWire(_text(row['regime'])),
      emitsFullOperationInvoice: row['emits_full_operation_invoice'] == true,
    );
  }

  @override
  Future<IntermediationReport> intermediationReport({
    required int year,
    required int month,
    String? venueId,
    int limit = intermediationReportPageSize,
    int offset = 0,
  }) async {
    final row = _map(
      await _rpc('admin_intermediation_report', {
        'p_year': year,
        'p_month': month,
        'p_venue_id': venueId,
        'p_limit': limit,
        'p_offset': offset,
      }),
    );
    return IntermediationReport(
      count: _int(row['count']),
      rows: [
        for (final item in _list(row['rows'])) _intermediation(item),
      ],
    );
  }
}

class FiscalAttentionHouse {
  const FiscalAttentionHouse({
    required this.venueId,
    required this.name,
    required this.documentKind,
    required this.documentLast4,
    required this.regime,
    required this.emitsFullOperationInvoice,
    required this.hasFiscalData,
    required this.reasons,
  });

  final String venueId;
  final String name;
  final String documentKind;
  final String documentLast4;
  final TaxRegime regime;
  final bool emitsFullOperationInvoice;
  final bool hasFiscalData;
  final List<String> reasons;
}

class UninvoicedOperation {
  const UninvoicedOperation({
    required this.chargeId,
    required this.venueId,
    required this.venueName,
    required this.paidOn,
    required this.totalCents,
    required this.billingType,
    required this.serviceStatus,
  });

  final String chargeId;
  final String venueId;
  final String venueName;
  final DateTime paidOn;
  final int totalCents;
  final String billingType;
  final String serviceStatus;
}

class FiscalAttentionBoard {
  const FiscalAttentionBoard({
    required this.houses,
    required this.operations,
    required this.operationCount,
  });

  final List<FiscalAttentionHouse> houses;
  final List<UninvoicedOperation> operations;
  final int operationCount;
}

class IntermediationReport {
  const IntermediationReport({required this.count, required this.rows});

  final int count;
  final List<IntermediationOperation> rows;

  bool get truncated => count > rows.length;
}

FiscalAttentionBoard _fiscalAttention(Map<String, dynamic> row) {
  return FiscalAttentionBoard(
    houses: [
      for (final item in _list(row['houses']))
        FiscalAttentionHouse(
          venueId: _text(item['venue_id']),
          name: _text(item['name']),
          documentKind: _text(item['document_kind']),
          documentLast4: _text(item['document_last4']),
          regime: taxRegimeFromWire(_text(item['regime'])),
          emitsFullOperationInvoice: item['emits_full_operation_invoice'] == true,
          hasFiscalData: item['has_fiscal_data'] == true,
          reasons: _strings(item['reasons']),
        ),
    ],
    operations: [
      for (final item in _list(row['operations']))
        UninvoicedOperation(
          chargeId: _text(item['charge_id']),
          venueId: _text(item['venue_id']),
          venueName: _text(item['venue_name']),
          paidOn: _calendarDay(item),
          totalCents: _int(item['total_cents']),
          billingType: _text(item['billing_type']),
          serviceStatus: _text(item['service_status']),
        ),
    ],
    operationCount: _int(row['operation_count']),
  );
}

IntermediationOperation _intermediation(Map<String, dynamic> row) {
  return IntermediationOperation(
    venueName: _text(row['venue_name']),
    documentKind: _text(row['document_kind']),
    documentNumber: _text(row['document_number']),
    paidAt: _calendarDay(row),
    totalCents: _int(row['total_cents']),
    billingType: _text(row['billing_type']),
    commissionCents: _int(row['commission_cents']),
    transferredCents: _int(row['transferred_cents']),
    commissionSource: _text(row['commission_source'], 'snapshot'),
  );
}

DateTime _calendarDay(Map<String, dynamic> row) {
  final parts = _text(row['paid_on']).split('-');
  if (parts.length == 3) {
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year != null && month != null && day != null) {
      return DateTime(year, month, day);
    }
  }
  return DateTime.tryParse(_text(row['paid_at']))?.toLocal() ??
      DateTime(2026, 1, 1);
}

PartnerInvite _partnerInvite(Map<String, dynamic> row) {
  return PartnerInvite(
    id: _text(row['id']),
    code: _text(row['code']),
    active: row['active'] != false,
    label: _text(row['label']).isEmpty ? null : _text(row['label']),
    cityId: _text(row['city_id']).isEmpty ? null : _text(row['city_id']),
    badge: _text(row['badge']).isEmpty ? null : _text(row['badge']),
    codePrefix: _text(row['code_prefix']).isEmpty
        ? null
        : _text(row['code_prefix']),
    createdAt: DateTime.tryParse(_text(row['created_at'])),
  );
}

const _accountExists =
    'A casa já tem uma conta PagBank conectada. Para trocar, desconecte a atual antes.';

class MemoryAdminApi implements AdminApi {
  MemoryAdminApi()
    : houses = [
        VenueProfile(
          id: 'casa-ninja',
          name: 'Ninja Escape',
          cityId: 'curitiba',
          cityName: 'Curitiba',
          cityStateCode: 'PR',
          neighborhood: 'Batel',
          streetAddress: 'Rua do Pinheiro',
          addressNumber: '20',
          postalCode: '80420010',
          phone: '4199990001',
          category: 'escape-room',
          badge: 'Parceira',
          status: 'approved',
          suspended: false,
          hasWallet: true,
          documentKind: 'cnpj',
          documentLast4: '0181',
          ownerName: 'Dona Ninja',
          ownerEmail: 'dona@ninja.exemplo',
          platformBps: 2500,
          commissionBps: 2000,
          commissionOverride: true,
          rooms: const [
            NamedRank(
              id: 'sala-cofre',
              name: 'O Cofre',
              subtitle: 'Ninja Escape',
              rank: 0,
            ),
          ],
          snapshots: const [
            ChargeSnapshot(
              id: 'cobranca-1',
              commissionBps: 2500,
              status: 'paid',
            ),
          ],
        ),
        VenueProfile(
          id: 'casa-pendente',
          name: 'Casa da Fila',
          cityId: 'curitiba',
          cityName: 'Curitiba',
          cityStateCode: 'PR',
          neighborhood: 'Centro',
          streetAddress: 'Rua da Fila',
          addressNumber: '11',
          postalCode: '80010000',
          phone: '4199990002',
          category: 'escape-room',
          badge: '',
          status: 'pending',
          suspended: false,
          hasWallet: false,
          documentKind: 'cnpj',
          documentLast4: '0199',
          ownerName: 'Dono Novo',
          ownerEmail: 'novo@casa.exemplo',
          platformBps: 2500,
          commissionBps: 2500,
          commissionOverride: false,
          rooms: const [],
          snapshots: const [],
        ),
      ],
      people = [
        PlayerProfile(
          id: 'jogador-1',
          name: 'Ana Jogadora',
          email: 'ana@jogador.exemplo',
          phone: '',
          username: 'ana',
          suspended: false,
          referralCode: 'ANA12345',
          availablePoints: 1800,
          pendingPoints: 200,
          pointValueCents: 1,
          tier: 'prata',
          tierBonusBps: 50,
          activeReferrals: 6,
          referredBy: 'NINJA01',
          referralsMade: const ['active · player'],
          reservations: const [
            'O Cofre · Ninja Escape · 01/12/2027 18:00 · paid',
          ],
          entries: const ['accrual 100 pts · c2c · livre'],
        ),
      ],
      queue = [
        const ReviewRow(
          kind: 'player',
          userId: 'jogador-revisao',
          venueId: null,
          label: 'Conta em revisão',
          entryCount: 2,
          amountCents: 450,
        ),
      ],
      settings = {
        'c2c_bps': 250,
        'b2c_bps': 500,
        'c2b_bps': 500,
        'b2b_bps': 500,
        'c2c_from_bps': 100,
        'c2c_mid_active': 5,
        'c2c_mid_bps': 250,
        'c2c_high_active': 8,
        'c2c_high_bps': 500,
        'point_value_cents': 1,
        'cashback_bps': 100,
        'redeem_min_points': 0,
        'redeem_max_bps': 10000,
        'welcome_points': 100,
        'empty_slot_house_share_bps': 5000,
        'tier_silver_active': 5,
        'tier_silver_bonus_bps': 50,
        'tier_gold_active': 15,
        'tier_gold_bonus_bps': 100,
        'tier_active_days': 90,
        'block_self_payer': true,
        'payer_referred_account_cap': 3,
        'same_device_review_threshold': 2,
        'hold_days': 30,
        'attribution_days': 365,
        'first_booking_discount_bps': 2000,
        'organic_first_booking_discount_bps': 1000,
        'cashback_min_bps': 50,
        'cashback_max_bps': 500,
        'cashback_ev_cap_bps': 100,
        'backed_full_slot_enabled': false,
      },
      passport = {
        'passport_enabled': false,
        'passport_rooms_5': 5,
        'passport_points_5': 500,
        'passport_rooms_10': 10,
        'passport_points_10': 1000,
        'passport_rooms_25': 25,
        'passport_points_25': 3000,
        'passport_house_points': 300,
      };

  final List<VenueProfile> houses;
  final List<PlayerProfile> people;
  final List<ReviewRow> queue;
  final Map<String, Object?> settings;
  final Map<String, Object?> passport;
  final List<VenueClaimRow> claims = [
    VenueClaimRow(
      id: 'claim-ninja',
      venueId: 'casa-ninja',
      venueName: 'Ninja Escape Room',
      claimantLabel: 'Dono novo',
      createdAt: DateTime.utc(2026, 11, 13),
    ),
  ];

  final List<Map<String, Object?>> history = [];
  final List<AuditRow> audits = [];
  int platformBps = 2500;
  int? feeCents = 321;

  VenueRow _row(VenueProfile house) {
    return VenueRow(
      id: house.id,
      name: house.name,
      cityId: house.cityId,
      status: house.status,
      suspended: house.suspended,
      hasWallet: house.hasWallet,
      commissionBps: house.commissionBps,
      commissionOverride: house.commissionOverride,
    );
  }

  VenueProfile _copy(
    VenueProfile house, {
    String? status,
    bool? suspended,
    bool? hasWallet,
    String? name,
    String? neighborhood,
    String? streetAddress,
    String? addressNumber,
    String? postalCode,
    String? phone,
    String? category,
    String? badge,
    String? cityId,
    String? cityName,
    String? cityStateCode,
    bool? isTest,
    String? officialEmail,
    String? officialPhone,
    String? mergedInto,
    int? commissionBps,
    bool? commissionOverride,
    List<NamedRank>? rooms,
  }) {
    return VenueProfile(
      id: house.id,
      name: name ?? house.name,
      cityId: cityId ?? house.cityId,
      cityName:
          cityName ?? (cityId == null ? house.cityName : _cityName(cityId)),
      cityStateCode:
          cityStateCode ??
          (cityId == null ? house.cityStateCode : _cityState(cityId)),
      isTest: isTest ?? house.isTest,
      officialEmail: officialEmail ?? house.officialEmail,
      officialPhone: officialPhone ?? house.officialPhone,
      mergedInto: mergedInto ?? house.mergedInto,
      neighborhood: neighborhood ?? house.neighborhood,
      streetAddress: streetAddress ?? house.streetAddress,
      addressNumber: addressNumber ?? house.addressNumber,
      postalCode: postalCode ?? house.postalCode,
      phone: phone ?? house.phone,
      category: category ?? house.category,
      badge: badge ?? house.badge,
      status: status ?? house.status,
      suspended: suspended ?? house.suspended,
      hasWallet: hasWallet ?? house.hasWallet,
      documentKind: house.documentKind,
      documentLast4: house.documentLast4,
      ownerName: house.ownerName,
      ownerEmail: house.ownerEmail,
      platformBps: platformBps,
      commissionBps: commissionBps ?? house.commissionBps,
      commissionOverride: commissionOverride ?? house.commissionOverride,
      rooms: rooms ?? house.rooms,
      snapshots: house.snapshots,
    );
  }

  void _replace(VenueProfile next) {
    final index = houses.indexWhere((house) => house.id == next.id);
    houses[index] = next;
  }

  void markTest(String id, bool enabled) {
    final index = houses.indexWhere((house) => house.id == id);
    if (index < 0) return;
    houses[index] = _copy(houses[index], isTest: enabled);
  }

  void markMerged(String sourceId, String targetId) {
    final index = houses.indexWhere((house) => house.id == sourceId);
    if (index < 0) return;
    if (!houses.any((house) => house.id == targetId)) {
      throw const AdminRejected('casa de destino nao encontrada');
    }
    houses[index] = _copy(
      houses[index],
      status: 'merged',
      mergedInto: targetId,
    );
  }

  void markOfficialCommission(String id) {
    final index = houses.indexWhere((house) => house.id == id);
    if (index < 0) return;
    houses[index] = _copy(
      houses[index],
      commissionBps: platformBps,
      commissionOverride: false,
    );
  }

  @override
  Future<AdminWho> whoami() async {
    return const AdminWho(name: 'Nícolas', email: 'admin@scapematch.exemplo');
  }

  @override
  Future<VenueBoard> venues({String? status, String? query}) async {
    final needle = (query ?? '').trim().toLowerCase();
    final rows = [
      for (final house in houses)
        if ((status == null ||
                status.isEmpty ||
                (status == 'suspended' && house.suspended) ||
                (status != 'suspended' && house.status == status)) &&
            (needle.isEmpty || house.name.toLowerCase().contains(needle)))
          _row(house),
    ];
    return VenueBoard(platformBps: platformBps, houses: rows);
  }

  @override
  Future<VenueProfile> venue(String id) async {
    return houses.firstWhere((house) => house.id == id);
  }

  @override
  Future<ReviewResult> reviewVenue(String id, String decision) async {
    final house = await venue(id);
    _replace(_copy(house, status: decision));
    _note('review_venue', id, decision);
    return ReviewResult(
      status: decision,
      needsSubaccount: decision == 'approved' && !house.hasWallet,
    );
  }

  @override
  Future<void> suspendVenue(String id, bool suspended) async {
    final house = await venue(id);
    _replace(_copy(house, suspended: suspended));
    _note('suspend_venue', id, '$suspended');
  }

  @override
  Future<VenueProfile> updateVenue(
    String id,
    Map<String, Object?> patch,
  ) async {
    final house = await venue(id);
    final postal = patch['postal_code'] as String? ?? house.postalCode;
    final phone = patch['phone'] as String? ?? house.phone;
    final city = patch['city_id'] as String? ?? house.cityId;
    if (!RegExp(r'^[0-9]{8}$').hasMatch(postal)) {
      throw const AdminRejected('CEP: 8 números, sem hífen.');
    }
    if (!RegExp(r'^[0-9]{10,13}$').hasMatch(phone)) {
      throw const AdminRejected(
        'Telefone: de 10 a 13 números, com DDD e sem símbolos.',
      );
    }
    if (_cityName(city).isEmpty) {
      throw const AdminRejected(
        'Cidade inválida: escolha uma cidade da lista.',
      );
    }
    final next = _copy(
      house,
      name: patch['name'] as String? ?? house.name,
      neighborhood: patch['neighborhood'] as String? ?? house.neighborhood,
      streetAddress: patch['street_address'] as String? ?? house.streetAddress,
      addressNumber: patch['address_number'] as String? ?? house.addressNumber,
      postalCode: postal,
      phone: phone,
      category: patch['category'] as String? ?? house.category,
      badge: patch['badge'] as String? ?? house.badge,
      cityId: city,
    );
    _replace(next);
    _note('update_venue', id, '$patch');
    return next;
  }

  /// Catálogo mínimo de teste, no formato do servidor ({slug}-{uf}).
  static const memoryCities = <City>[
    City(
      id: 'curitiba',
      name: 'Curitiba',
      stateCode: 'PR',
      stateName: 'Paraná',
    ),
    City(
      id: 'arapoti-pr',
      name: 'Arapoti',
      stateCode: 'PR',
      stateName: 'Paraná',
    ),
    City(
      id: 'londrina-pr',
      name: 'Londrina',
      stateCode: 'PR',
      stateName: 'Paraná',
    ),
    City(
      id: 'sao-paulo',
      name: 'São Paulo',
      stateCode: 'SP',
      stateName: 'São Paulo',
    ),
    City(
      id: 'sao-jose-do-rio-preto-sp',
      name: 'São José do Rio Preto',
      stateCode: 'SP',
      stateName: 'São Paulo',
    ),
  ];

  String _cityName(String id) {
    for (final city in memoryCities) {
      if (city.id == id) return city.name;
    }
    return '';
  }

  String _cityState(String id) {
    for (final city in memoryCities) {
      if (city.id == id) return city.stateCode;
    }
    return '';
  }

  @override
  Future<List<City>> cities(String stateCode) async {
    return [
      for (final city in memoryCities)
        if (city.stateCode == stateCode.toUpperCase()) city,
    ];
  }

  @override
  Future<void> setCommission({String? venueId, required int bps}) async {
    if (bps < 0 || bps > 3000) {
      throw const AdminRejected('A comissão fica entre 0% e 30%.');
    }
    if (venueId == null) {
      platformBps = bps;
    } else {
      final house = await venue(venueId);
      _replace(_copy(house, commissionBps: bps, commissionOverride: true));
    }
    _note('set_commission', venueId ?? 'platform', '$bps');
  }

  @override
  Future<List<PlayerRow>> players(String? query) async {
    final needle = (query ?? '').trim().toLowerCase();
    return [
      for (final player in people)
        if (needle.isEmpty ||
            player.name.toLowerCase().contains(needle) ||
            player.email.toLowerCase().contains(needle))
          PlayerRow(
            id: player.id,
            name: player.name,
            email: player.email,
            suspended: player.suspended,
          ),
    ];
  }

  @override
  Future<PlayerProfile> player(String id) async {
    return people.firstWhere((player) => player.id == id);
  }

  @override
  Future<void> suspendPlayer(String id, bool suspended) async {
    final index = people.indexWhere((player) => player.id == id);
    final player = people[index];
    people[index] = PlayerProfile(
      id: player.id,
      name: player.name,
      email: player.email,
      phone: player.phone,
      username: player.username,
      suspended: suspended,
      referralCode: player.referralCode,
      availablePoints: player.availablePoints,
      pendingPoints: player.pendingPoints,
      pointValueCents: player.pointValueCents,
      tier: player.tier,
      tierBonusBps: player.tierBonusBps,
      activeReferrals: player.activeReferrals,
      referredBy: player.referredBy,
      referralsMade: player.referralsMade,
      reservations: player.reservations,
      entries: player.entries,
    );
    _note('suspend_player', id, '$suspended');
  }

  @override
  Future<List<ReviewRow>> referralQueue() async => List.of(queue);

  @override
  Future<void> decideReferral({
    String? userId,
    String? venueId,
    required String decision,
  }) async {
    queue.removeWhere((row) => row.userId == userId && row.venueId == venueId);
    _note('decide_referral_account', userId ?? venueId ?? '', decision);
  }

  @override
  Future<Map<String, Object?>> rewardSettings() async => Map.of(settings);

  @override
  Future<Map<String, Object?>> saveRewardSettings(
    Map<String, Object?> patch,
  ) async {
    final before = Map<String, Object?>.of(settings);
    settings.addAll(patch);
    history.insert(0, {'before': before, 'after': Map.of(settings)});
    _note('save_reward_settings', '1', '$patch');
    return Map.of(settings);
  }

  @override
  Future<List<Map<String, Object?>>> rewardHistory() async => List.of(history);

  @override
  Future<Map<String, Object?>> passportSettings() async => Map.of(passport);

  @override
  Future<Map<String, Object?>> savePassportSettings(
    Map<String, Object?> patch,
  ) async {
    final next = Map<String, Object?>.of(passport)..addAll(patch);
    final rooms5 = next['passport_rooms_5'] as int? ?? 0;
    final rooms10 = next['passport_rooms_10'] as int? ?? 0;
    final rooms25 = next['passport_rooms_25'] as int? ?? 0;
    if (rooms10 <= rooms5 || rooms25 <= rooms10) {
      throw AdminRejected('os marcos de salas precisam crescer');
    }
    passport
      ..clear()
      ..addAll(next);
    _note('save_passport_settings', '1', '$patch');
    return Map.of(passport);
  }

  @override
  Future<EarningsReport> earnings({
    DateTime? from,
    DateTime? to,
    String? venueId,
    bool includeTest = false,
  }) async {
    return EarningsReport(
      grossCommissionCents: 25000,
      rewardsRedeemedCents: 1000,
      rewardsSubsidyCents: 1000,
      rewardsPointsCents: 800,
      cashbackIssuedCents: 900,
      cashbackPlatformCents: 400,
      openPoints: 1800,
      openPointsCents: 1800,
      pendingPoints: 200,
      pagbankFeeCents: feeCents,
      pagbankFeeRows: feeCents == null ? 0 : 4,
      byVenue: [
        for (final house in houses)
          if (house.status == 'approved' &&
              (venueId == null || house.id == venueId))
            VenueEarnings(
              venueId: house.id,
              name: house.name,
              grossCommissionCents: 25000,
              rewardsRedeemedCents: 1000,
              cashbackIssuedCents: 900,
              openDebtCents: house.id == 'casa-ninja' ? 5000 : 0,
            ),
      ],
      openComponents: const [
        OpenComponent(
          venueName: 'Ninja Escape',
          kind: 'clawback',
          direction: 'debt',
          openCents: 5000,
          allOrNothing: true,
        ),
      ],
    );
  }

  @override
  Future<ScapeLiability> scapeLiability() async {
    return const ScapeLiability(
      unusedPoints: 2000,
      unusedCents: 2000,
      pendingPoints: 200,
      availablePoints: 1800,
      venueCreditPendingCents: 4500,
    );
  }

  @override
  Future<HighlightsBoard> highlights() async {
    return HighlightsBoard(
      venues: [
        for (final house in houses)
          if (house.status == 'approved')
            NamedRank(
              id: house.id,
              name: house.name,
              subtitle: house.cityId,
              rank: house.id == 'casa-ninja' ? 0 : null,
            ),
      ],
      rooms: [for (final house in houses) ...house.rooms],
      news: const [
        NamedRank(
          id: 'noticia-1',
          name: 'Noite de estreia',
          subtitle: 'Ninja Escape',
          rank: 0,
        ),
      ],
    );
  }

  @override
  Future<void> setHighlight(String kind, String id, int? rank) async {
    _note('set_highlight', id, '$kind:$rank');
  }

  @override
  Future<List<AuditRow>> audit() async => List.of(audits.reversed);

  @override
  Future<PlayerPage> searchPlayers({
    String? query,
    bool includeTest = false,
    int limit = 40,
    int offset = 0,
  }) async {
    final rows = await players(query);
    final page = rows.skip(offset).take(limit).toList();
    return PlayerPage(total: rows.length, rows: page);
  }

  @override
  Future<JsonPage> searchAudit({
    String? action,
    String? actor,
    DateTime? from,
    DateTime? to,
    int limit = 40,
    int offset = 0,
  }) async {
    final needle = (action ?? '').trim().toLowerCase();
    final who = (actor ?? '').trim().toLowerCase();
    final kept = [
      for (final row in audits.reversed)
        if ((needle.isEmpty || row.action.toLowerCase().contains(needle)) &&
            (who.isEmpty ||
                row.actorName.toLowerCase().contains(who) ||
                row.actorId.toLowerCase().contains(who)))
          {
            'actor_id': row.actorId,
            'actor_name': row.actorName,
            'action': row.action,
            'target_table': row.targetTable,
            'target_id': row.targetId,
            'created_at': row.createdAt?.toIso8601String() ?? '',
            'before': row.before,
            'after': row.after,
          },
    ];
    return JsonPage(
      total: kept.length,
      rows: kept.skip(offset).take(limit).toList(),
    );
  }

  @override
  Future<JsonPage> commissionHistory({int limit = 40, int offset = 0}) async {
    final rows = [
      {
        'venue_name': 'plataforma',
        'before_bps': 1000,
        'after_bps': platformBps,
        'actor_name': 'Nícolas',
        'created_at': '2026-11-09T12:00:00Z',
      },
    ];
    return JsonPage(
      total: rows.length,
      rows: rows.skip(offset).take(limit).toList(),
    );
  }

  @override
  Future<JsonPage> ruleHistory({
    String? table,
    int limit = 40,
    int offset = 0,
  }) async {
    final rows = [
      {
        'table_name': 'admin_checkout_config',
        'operation': 'INSERT',
        'actor_name': '',
        'actor_id': '',
        'created_at': '2026-11-25T12:00:00Z',
        'after_state': {'max_interest_free_installments': 3},
      },
    ];
    final kept = [
      for (final row in rows)
        if (table == null || table.isEmpty || row['table_name'] == table) row,
    ];
    return JsonPage(
      total: kept.length,
      rows: kept.skip(offset).take(limit).toList(),
    );
  }

  CheckoutSettings _checkout = const CheckoutSettings(
    maxInterestFree: 3,
    pixFeeCents: 199,
    cardFeeCents: 49,
    cardFeeBps: 299,
    chargeReadsConfig: false,
  );

  @override
  Future<CheckoutSettings> checkoutSettings() async => _checkout;

  @override
  Future<void> saveCheckout({
    required String confirm,
    required int maxInterestFree,
    required int pixFeeCents,
    required int cardFeeCents,
    required int cardFeeBps,
  }) async {
    if (confirm != 'CONFIG') throw const AdminRejected('confirmacao');
    _checkout = CheckoutSettings(
      maxInterestFree: maxInterestFree,
      pixFeeCents: pixFeeCents,
      cardFeeCents: cardFeeCents,
      cardFeeBps: cardFeeBps,
      chargeReadsConfig: false,
    );
    _note('save_checkout', '1', '$maxInterestFree');
  }

  @override
  Future<String?> provisionWallet(String venueId) async {
    final house = await venue(venueId);
    _replace(_copy(house, hasWallet: true));
    return null;
  }

  @override
  Future<List<VenueClaimRow>> venueClaims() async => List.of(claims);

  final List<CatalogPlayRequestRow> playRequests = [];
  final List<CalendarUnmappedRow> unmappedActivities = [];
  final List<ReferralPayoutRow> referralPayoutsQueue = [];

  @override
  Future<List<CalendarUnmappedRow>> calendarUnmapped() async {
    return List.of(unmappedActivities);
  }

  @override
  Future<List<CatalogPlayRequestRow>> catalogPlayRequests() async {
    return List.of(playRequests);
  }

  @override
  Future<List<ReferralPayoutRow>> referralPayouts() async {
    return List.of(referralPayoutsQueue);
  }

  @override
  Future<void> approveReferralPayout(String id) async {
    referralPayoutsQueue.removeWhere((row) => row.id == id);
  }

  @override
  Future<void> reviewVenueClaim(String id, String decision) async {
    if (decision != 'approved' && decision != 'rejected') {
      throw const AdminRejected('decisao invalida');
    }
    claims.removeWhere((claim) => claim.id == id);
    _note('review_venue_claim', id, decision);
  }

  @override
  Future<void> setVenueContacts(
    String venueId,
    String email,
    String phone,
  ) async {
    final house = await venue(venueId);
    _replace(
      _copy(
        house,
        officialEmail: email.trim().toLowerCase(),
        officialPhone: phone.replaceAll(RegExp(r'\D'), ''),
      ),
    );
    _note(
      'set_venue_contacts',
      venueId,
      '${email.isNotEmpty}:${phone.isNotEmpty}',
    );
  }

  bool payoutsEnabled = false;
  PaymentsBoard? paymentsFixture;
  PlatformCacReport cacFixture = PlatformCacReport.empty;
  DivergenceBoard divergenceFixture = DivergenceBoard.empty;

  final List<PartnerInvite> invites = [
    PartnerInvite(
      id: 'invite-exemplo',
      code: 'exemplo-abcdefghij',
      active: true,
      label: 'Casa de exemplo',
      cityId: 'curitiba',
      badge: 'Parceira',
      codePrefix: 'exemplo',
    ),
  ];

  final Random _inviteRandom = Random();

  @override
  Future<PaymentsBoard> payments() async {
    final fixture = paymentsFixture;
    if (fixture != null) {
      return PaymentsBoard(
        pagbankToken: fixture.pagbankToken,
        pagbankBaseUrlProduction: fixture.pagbankBaseUrlProduction,
        pagbankWebhookSecret: fixture.pagbankWebhookSecret,
        pagbankWebhookEmail: fixture.pagbankWebhookEmail,
        venueWithdrawalsSecret: fixture.venueWithdrawalsSecret,
        vaultUrl: fixture.vaultUrl,
        vaultSecret: fixture.vaultSecret,
        payoutsEnabled: payoutsEnabled,
        cronLastFailed: fixture.cronLastFailed,
        cronFailureCode: fixture.cronFailureCode,
        charges: fixture.charges,
        refunds: fixture.refunds,
        withdrawals: fixture.withdrawals,
        webhookErrors: fixture.webhookErrors,
      );
    }
    return PaymentsBoard(
      pagbankToken: null,
      pagbankBaseUrlProduction: null,
      pagbankWebhookSecret: null,
      pagbankWebhookEmail: null,
      venueWithdrawalsSecret: null,
      vaultUrl: false,
      vaultSecret: false,
      payoutsEnabled: payoutsEnabled,
      cronLastFailed: null,
      cronFailureCode: null,
      charges: const [],
      refunds: const [],
      withdrawals: const [],
      webhookErrors: const [],
    );
  }

  @override
  Future<PlatformCacReport> platformCac({
    required DateTime from,
    required DateTime to,
  }) async {
    if (to.isBefore(from)) return PlatformCacReport.empty;
    return cacFixture;
  }

  @override
  Future<bool> setVenuePayoutsEnabled(bool enabled) async {
    payoutsEnabled = enabled;
    _note('set_venue_payouts_enabled', '1', 'enabled:$enabled');
    return enabled;
  }

  PagbankSignupSettings signupSettings = PagbankSignupSettings.off;

  @override
  Future<PagbankSignupSettings> pagbankSignupSettings() async => signupSettings;

  @override
  Future<void> disablePagbankSignup() async {
    signupSettings = PagbankSignupSettings(
      apiEnabled: false,
      heldOff: true,
      lastProbeCode: signupSettings.lastProbeCode,
    );
    _note('disable_pagbank_signup', '1', 'held_off');
  }

  @override
  Future<void> releasePagbankSignupHold() async {
    signupSettings = PagbankSignupSettings(
      apiEnabled: true,
      heldOff: false,
      lastProbeCode: signupSettings.lastProbeCode,
    );
    _note('release_pagbank_signup_hold', '1', 'api_enabled');
  }

  @override
  Future<DivergenceBoard> divergences() async => divergenceFixture;

  @override
  Future<List<PartnerInvite>> listPartnerInvites() async => List.of(invites);

  @override
  Future<PartnerInvite> createPartnerInvite({
    required String label,
    required String cityId,
    String? badge,
    String? prefix,
  }) async {
    final trimmed = label.trim();
    if (trimmed.length < 2 || trimmed.length > 80) {
      throw const AdminRejected('label_invalido');
    }
    final normalized = _normalizeInvitePrefix(prefix);
    const alphabet = 'abcdefghijklmnopqrstuvwxyz234567';
    final suffix = String.fromCharCodes([
      for (var i = 0; i < 12; i++)
        alphabet.codeUnitAt(_inviteRandom.nextInt(32)),
    ]);
    final code = normalized == null ? suffix : '$normalized-$suffix';
    final invite = PartnerInvite(
      id: 'invite-${invites.length + 1}',
      code: code,
      active: true,
      label: trimmed,
      cityId: cityId,
      badge: badge == null || badge.trim().isEmpty ? null : badge.trim(),
      codePrefix: normalized,
    );
    invites.add(invite);
    return invite;
  }

  String? _normalizeInvitePrefix(String? raw) {
    if (raw == null) return null;
    final cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (cleaned.isEmpty || cleaned.length > 27) return null;
    return cleaned;
  }

  @override
  Future<FiscalAttentionBoard> fiscalAttention() async {
    return FiscalAttentionBoard(
      operationCount: 1,
      houses: [
        FiscalAttentionHouse(
          venueId: 'casa-pendente',
          name: 'Casa da Fila',
          documentKind: 'cnpj',
          documentLast4: '0199',
          regime: TaxRegime.naoInformado,
          emitsFullOperationInvoice: false,
          hasFiscalData: false,
          reasons: ['regime_nao_informado'],
        ),
        FiscalAttentionHouse(
          venueId: 'casa-joao',
          name: 'Sala do João',
          documentKind: 'cpf',
          documentLast4: '4705',
          regime: TaxRegime.cpf,
          emitsFullOperationInvoice: false,
          hasFiscalData: false,
          reasons: ['regime_cpf', 'sem_cnpj_sem_dados_fiscais'],
        ),
      ],
      operations: [
        UninvoicedOperation(
          chargeId: 'cobranca-sem-nota',
          venueId: 'casa-joao',
          venueName: 'Sala do João',
          paidOn: DateTime(2026, 12, 4),
          totalCents: 9000,
          billingType: 'PIX',
          serviceStatus: 'sem_emissao',
        ),
      ],
    );
  }

  @override
  Future<VenueTaxRegistration> venueTax(String venueId) async {
    final known = houses.any((house) => house.id == venueId);
    if (!known && venueId != 'casa-joao') {
      throw const AdminRejected('casa nao encontrada');
    }
    if (venueId == 'casa-ninja') {
      return const VenueTaxRegistration(
        regime: TaxRegime.simplesHibrido,
        emitsFullOperationInvoice: true,
      );
    }
    return defaultVenueTaxRegistration;
  }

  @override
  Future<IntermediationReport> intermediationReport({
    required int year,
    required int month,
    String? venueId,
    int limit = intermediationReportPageSize,
    int offset = 0,
  }) async {
    final rows = <({String venueId, IntermediationOperation op})>[
      (
        venueId: 'casa-ninja',
        op: IntermediationOperation(
          venueName: 'Ninja Escape',
          documentKind: 'cnpj',
          documentNumber: '12345678000190',
          paidAt: DateTime(2026, 12, 3),
          totalCents: 16000,
          billingType: 'PIX',
          commissionCents: 4000,
          transferredCents: 12000,
          commissionSource: 'ledger',
        ),
      ),
      (
        venueId: 'casa-joao',
        op: IntermediationOperation(
          venueName: 'Sala do João',
          documentKind: 'cpf',
          documentNumber: '39053344705',
          paidAt: DateTime(2026, 12, 10),
          totalCents: 8000,
          billingType: 'CREDIT_CARD',
          commissionCents: 2000,
          transferredCents: 6000,
          commissionSource: 'snapshot',
        ),
      ),
    ];
    final visible = [
      for (final row in rows)
        if (row.op.paidAt.year == year &&
            row.op.paidAt.month == month &&
            (venueId == null || venueId.isEmpty || row.venueId == venueId))
          row.op,
    ];
    final start = offset < 0 ? 0 : offset;
    if (start >= visible.length || limit < 1) {
      return IntermediationReport(count: visible.length, rows: const []);
    }
    final end = start + limit;
    return IntermediationReport(
      count: visible.length,
      rows: visible.sublist(start, end > visible.length ? visible.length : end),
    );
  }

  void _note(String action, String id, String after) {
    audits.add(
      AuditRow(
        action: action,
        targetTable: 'admin',
        targetId: id,
        createdAt: DateTime.utc(2026, 11, 9, 12),
        before: '',
        after: after,
      ),
    );
  }
}

Map<String, dynamic> _map(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return {};
}

List<String> _strings(Object? value) {
  if (value is! List) return const [];
  return [for (final item in value) item.toString()];
}

List<Map<String, dynamic>> _list(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is Map<String, dynamic>)
        item
      else if (item is Map)
        Map<String, dynamic>.from(item),
  ];
}

String _isoDay(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '${value.year}-$month-$day';
}

String _text(Object? value, [String fallback = '']) {
  if (value == null) return fallback;
  final text = value.toString();
  return text.isEmpty ? fallback : text;
}

int _int(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value == null) return fallback;
  return int.tryParse(value.toString()) ?? fallback;
}

int? _intOrNull(Object? value) {
  if (value == null) return null;
  return _int(value);
}

bool? _optionalBool(Object? value) {
  if (value == true) return true;
  if (value == false) return false;
  return null;
}
