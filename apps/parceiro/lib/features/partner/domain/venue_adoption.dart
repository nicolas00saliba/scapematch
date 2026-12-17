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

/// Pedido do código. O e-mail inteiro e o código não vêm para o app.
class AdoptCodeChallenge {
  const AdoptCodeChallenge({required this.status, this.maskedEmail = ''});

  /// `otp`, `manual` ou `rate`.
  final String status;
  final String maskedEmail;

  bool get needsCode => status == 'otp';
  bool get sentToAdmin => status == 'manual';
  bool get waiting => status == 'rate';
}

/// Rascunho do OK que está em curso.
///
/// [VenueAdoption.sendCode] e [VenueAdoption.declineEmail] não mudam de
/// assinatura. A implementação ao vivo lê este rascunho e manda os dados
/// fiscais no pedido. Quem só implementa a interface continua igual.
class AdoptionRequest {
  static VenueDraft? draft;
}

/// Acha a ficha pré-criada e junta os dados dela à conta logada.
abstract class VenueAdoption {
  Future<ExistingVenue?> find(VenueDraft draft);

  /// Manda o código para o e-mail oficial. Não devolve o código.
  Future<AdoptCodeChallenge> sendCode({required String venueId});

  /// Sem um código que o servidor reconheça, a casa não muda de dono.
  Future<AdoptionResult> adopt({
    required VenueDraft draft,
    String? venueId,
    String? code,
  });

  /// Quem não tem o e-mail oficial pede ao Admin. Não vira dono.
  Future<AdoptionResult> declineEmail({required String venueId});
}
