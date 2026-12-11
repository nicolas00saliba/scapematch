import 'package:scapematch/features/payments/domain/player_charge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Pagamentos da conta logada. A função `my_payments` respeita o RLS.
abstract class PlayerPaymentsRepository {
  Future<List<PlayerCharge>> list();

  /// Status só dos ids pedidos. Não traz o histórico inteiro.
  /// Cobrança de outra conta não volta: o RLS esconde a linha.
  Future<Map<String, String>> statusesOf(Set<String> ids);
}

class EmptyPlayerPaymentsRepository implements PlayerPaymentsRepository {
  const EmptyPlayerPaymentsRepository();

  @override
  Future<List<PlayerCharge>> list() async => const [];

  @override
  Future<Map<String, String>> statusesOf(Set<String> ids) async => const {};
}

class MemoryPlayerPaymentsRepository implements PlayerPaymentsRepository {
  MemoryPlayerPaymentsRepository(this.charges);

  final List<PlayerCharge> charges;

  @override
  Future<List<PlayerCharge>> list() async => List.of(charges);

  @override
  Future<Map<String, String>> statusesOf(Set<String> ids) async {
    final found = <String, String>{};
    for (final charge in charges) {
      if (!ids.contains(charge.id)) continue;
      found[charge.id] = charge.refunded ? 'refunded' : charge.status;
    }
    return found;
  }
}

class SupabasePlayerPaymentsRepository implements PlayerPaymentsRepository {
  SupabasePlayerPaymentsRepository(this.client);

  final SupabaseClient client;

  @override
  Future<List<PlayerCharge>> list() async {
    final rows = await client.rpc('my_payments');
    if (rows is! List) return const [];
    final charges = <PlayerCharge>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final id = row['id']?.toString() ?? '';
      final chargedAt = DateTime.tryParse(row['charged_at']?.toString() ?? '');
      if (id.isEmpty || chargedAt == null) continue;
      charges.add(
        PlayerCharge(
          id: id,
          amountCents: _cents(row['amount_cents']),
          roomName: row['room_name']?.toString() ?? 'Sala',
          chargedAt: chargedAt.toLocal(),
          status: row['status']?.toString() ?? '',
          refunded: row['refunded'] == true,
        ),
      );
    }
    return charges;
  }

  @override
  Future<Map<String, String>> statusesOf(Set<String> ids) async {
    final wanted = ids.where((id) => id.isNotEmpty).toList();
    if (wanted.isEmpty) return const {};
    final rows = await client
        .from('payment_charges')
        .select('id, status, refunded_at')
        .inFilter('id', wanted);
    final found = <String, String>{};
    for (final row in rows) {
      final id = row['id']?.toString() ?? '';
      if (id.isEmpty || !ids.contains(id)) continue;
      final refunded = row['refunded_at'] != null;
      final status = row['status']?.toString() ?? '';
      found[id] = refunded ? 'refunded' : status;
    }
    return found;
  }
}

int _cents(Object? value) {
  if (value is int) return value;
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
