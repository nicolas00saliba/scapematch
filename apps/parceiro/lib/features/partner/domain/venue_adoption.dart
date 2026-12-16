import 'package:scapematch_parceiro/features/partner/domain/venue_draft.dart';

/// Casa que o cadastro reconheceu. Sem documento e sem telefone da ficha.
class ExistingVenue {
  const ExistingVenue({
    required this.id,
    required this.name,
    required this.place,
    required this.relation,
    this.status = 'approved',
    this.address = '',
  });

  final String id;
  final String name;
  final String place;

  /// `free` (sem dono ou conta da plataforma), `other` ou `yours`.
  final String relation;
  final String status;
  final String address;

  bool get ownedByOther => relation == 'other';
  bool get alreadyYours => relation == 'yours';
}

/// Resultado do OK. Não cria outra casa.
class AdoptionResult {
  const AdoptionResult({
    required this.outcome,
    required this.venueId,
    required this.name,
    required this.place,
    required this.status,
    required this.pendingAdmin,
  });

  /// `adopted`, `admin` ou `already_yours`.
  final String outcome;
  final String venueId;
  final String name;
  final String place;
  final String status;
  final bool pendingAdmin;

  bool get adopted => outcome == 'adopted';
  bool get sentToAdmin => outcome == 'admin';
  bool get alreadyYours => outcome == 'already_yours';
}

/// Acha a ficha pré-criada e junta os dados dela à conta logada.
abstract class VenueAdoption {
  Future<ExistingVenue?> find(VenueDraft draft);

  Future<AdoptionResult> adopt({required VenueDraft draft, String? venueId});
}
