import 'package:dominio/dominio.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TaxSaveException implements Exception {
  const TaxSaveException(this.message);

  final String message;
}

/// Grava o regime na casa. Na demonstração não há tabela: a tela guarda
/// a escolha na sessão.
Future<void> saveVenueTaxRegistration({
  required String venueId,
  required VenueTaxRegistration registration,
}) async {
  if (!scapeUsesLiveBackend) return;
  try {
    await scapeSupabase.from('venue_tax_registrations').upsert({
      'venue_id': venueId,
      'regime': taxRegimeWire(registration.regime),
      'emits_full_operation_invoice': registration.emitsFullOperationInvoice,
    });
  } on PostgrestException catch (error) {
    final text = error.message.toLowerCase();
    if (text.contains('does not exist') || text.contains('schema cache')) {
      throw const TaxSaveException(
        'O cadastro fiscal ainda não está no banco.',
      );
    }
    throw const TaxSaveException('Não foi possível gravar o regime fiscal.');
  }
}
