import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/legal/legal_documents.dart';

/// Dados mínimos do responsável legal, só para quem tem de 13 a 17 anos.
class GuardianConsent {
  const GuardianConsent({
    required this.name,
    required this.contact,
    required this.confirmed,
  });

  final String name;
  final String contact;
  final bool confirmed;
}

/// Nulo quando a idade e, se couber, o responsável estão em ordem.
String? accountAgeError({
  required DateTime birthDate,
  required DateTime now,
  GuardianConsent? guardian,
}) {
  if (!GroupRules.meetsMinimumAge(birthDate: birthDate, now: now)) {
    return LegalDocuments.under18;
  }
  if (!GroupRules.needsGuardian(birthDate: birthDate, now: now)) {
    return null;
  }
  final name = guardian?.name.trim() ?? '';
  final contact = guardian?.contact.trim() ?? '';
  if (name.length < 2 || name.length > 80) {
    return LegalDocuments.guardianRequired;
  }
  if (!_guardianContactOk(contact)) {
    return 'Informe o e-mail ou o telefone com DDD do responsável.';
  }
  if (guardian?.confirmed != true) {
    return LegalDocuments.guardianRequired;
  }
  return null;
}

bool _guardianContactOk(String contact) {
  if (contact.length < 5 || contact.length > 120) return false;
  if (contact.contains('@')) {
    final parts = contact.split('@');
    return parts.length == 2 && parts[0].isNotEmpty && parts[1].contains('.');
  }
  final digits = contact.replaceAll(RegExp(r'\D'), '');
  return RegExp(r'^[0-9]{10,13}$').hasMatch(digits);
}

/// Contato gravado: e-mail como veio, telefone só com dígitos.
String normalizeGuardianContact(String contact) {
  final trimmed = contact.trim();
  if (trimmed.contains('@')) return trimmed;
  return trimmed.replaceAll(RegExp(r'\D'), '');
}
