import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_draft.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

class UnitHouseProfile {
  const UnitHouseProfile({
    required this.venueId,
    required this.postalCode,
    required this.phone,
    required this.streetAddress,
    required this.addressNumber,
    required this.documentKind,
    required this.documentNumber,
    required this.incomeValue,
    required this.companyType,
    required this.cancelWindowMinutes,
    this.networkCancelWindowMinutes,
    this.cancelWindowOverride = false,
    this.networkKey = '',
    this.headquartersDocument = '',
    this.pagbankTokenVenueId = '',
    this.status = '',
    this.returnedToReview = false,
    this.suspended = false,
    this.deactivated = false,
  });

  final String venueId;
  final String postalCode;
  final String phone;
  final String streetAddress;
  final String addressNumber;
  final String documentKind;
  final String documentNumber;
  final String incomeValue;
  final String companyType;
  final int cancelWindowMinutes;
  final int? networkCancelWindowMinutes;
  final bool cancelWindowOverride;
  final String networkKey;
  final String headquartersDocument;
  final String pagbankTokenVenueId;
  final String status;
  final bool returnedToReview;
  final bool suspended;
  final bool deactivated;

  bool get unavailable => suspended || deactivated;

  static UnitHouseProfile? fromJson(Map<String, dynamic> json) {
    final id = '${json['venue_id'] ?? ''}'.trim();
    if (id.isEmpty) return null;
    return UnitHouseProfile(
      venueId: id,
      postalCode: '${json['postal_code'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      streetAddress: '${json['street_address'] ?? ''}',
      addressNumber: '${json['address_number'] ?? ''}',
      documentKind: '${json['document_kind'] ?? 'cnpj'}',
      documentNumber: '${json['document_number'] ?? ''}',
      incomeValue: '${json['income_value'] ?? ''}',
      companyType: '${json['company_type'] ?? 'LIMITED'}',
      cancelWindowMinutes:
          (json['cancel_window_minutes'] as num?)?.toInt() ?? 120,
      networkCancelWindowMinutes:
          (json['network_cancel_window_minutes'] as num?)?.toInt(),
      cancelWindowOverride: json['cancel_window_override'] == true,
      networkKey: '${json['network_key'] ?? ''}',
      headquartersDocument: '${json['headquarters_document'] ?? ''}',
      pagbankTokenVenueId: '${json['pagbank_token_venue_id'] ?? ''}',
      status: '${json['status'] ?? ''}',
      returnedToReview: json['returned_to_review'] == true,
      suspended: json['suspended'] == true,
      deactivated: json['deactivated'] == true,
    );
  }
}

abstract class UnitHouseProfileClient {
  Future<UnitHouseProfile?> load(String venueId);
  Future<UnitHouseProfile?> saveFiscal({
    required String venueId,
    required String postalCode,
    required String phone,
    required String streetAddress,
    required String addressNumber,
    required String documentKind,
    required String documentNumber,
    required String incomeValue,
    required String companyType,
  });
  Future<UnitHouseProfile?> saveCancelWindow({
    required String venueId,
    required int minutes,
    required bool useNetwork,
  });
}

class LiveUnitHouseProfileClient implements UnitHouseProfileClient {
  const LiveUnitHouseProfileClient();

  @override
  Future<UnitHouseProfile?> load(String venueId) async {
    if (!scapeUsesLiveBackend) return null;
    final raw = await scapeSupabase.rpc<Object?>(
      'my_unit_house_profile',
      params: {'p_venue_id': venueId},
    );
    if (raw is Map) {
      return UnitHouseProfile.fromJson(Map<String, dynamic>.from(raw));
    }
    return null;
  }

  @override
  Future<UnitHouseProfile?> saveFiscal({
    required String venueId,
    required String postalCode,
    required String phone,
    required String streetAddress,
    required String addressNumber,
    required String documentKind,
    required String documentNumber,
    required String incomeValue,
    required String companyType,
  }) async {
    if (!scapeUsesLiveBackend) return null;
    final income = double.tryParse(incomeValue.trim().replaceAll(',', '.'));
    final raw = await scapeSupabase.rpc<Object?>(
      'update_my_unit_fiscal',
      params: {
        'p_venue_id': venueId,
        'p_postal_code': VenueDraft.digits(postalCode),
        'p_phone': VenueDraft.digits(phone),
        'p_street_address': streetAddress.trim(),
        'p_address_number': addressNumber.trim(),
        'p_document_kind': documentKind,
        'p_document_number': VenueDraft.digits(documentNumber),
        'p_income_value': income,
        'p_company_type': companyType,
      },
    );
    if (raw is Map) {
      return UnitHouseProfile.fromJson(Map<String, dynamic>.from(raw));
    }
    return load(venueId);
  }

  @override
  Future<UnitHouseProfile?> saveCancelWindow({
    required String venueId,
    required int minutes,
    required bool useNetwork,
  }) async {
    if (!scapeUsesLiveBackend) return null;
    final raw = await scapeSupabase.rpc<Object?>(
      'set_my_unit_cancel_window',
      params: {
        'p_venue_id': venueId,
        'p_minutes': minutes,
        'p_use_network': useNetwork,
      },
    );
    if (raw is Map) {
      return UnitHouseProfile.fromJson(Map<String, dynamic>.from(raw));
    }
    return load(venueId);
  }
}

String unitHouseProfileFailureText(Object error) {
  final text = error is PostgrestException
      ? error.message.toLowerCase()
      : error.toString().toLowerCase();
  if (text.contains('dados incompletos') ||
      text.contains('documento invalido')) {
    return 'Confira CEP, telefone, endereço, documento e renda desta unidade.';
  }
  if (text.contains('janela invalida')) {
    return 'A janela vai de 0 a 48 horas e vale só para reservas novas.';
  }
  if (text.contains('casa indisponivel')) {
    return PartnerMessages.unitUnavailable;
  }
  if (text.contains('not owner')) {
    return 'Só o dono desta unidade pode alterar estes dados.';
  }
  return 'Não foi possível salvar. Tente de novo.';
}

final unitHouseProfileClientProvider = Provider<UnitHouseProfileClient>(
  (ref) => const LiveUnitHouseProfileClient(),
);
