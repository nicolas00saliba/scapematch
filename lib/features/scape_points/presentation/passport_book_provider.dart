import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/scape_points/data/player_wallet_gateway.dart';
import 'package:scapematch/features/scape_points/domain/passport_book.dart';
import 'package:scapematch/providers/repositories.dart';

/// Caderno do passaporte. Na demonstração é o exemplo marcado.
/// No app real lê `my_passport`: flag desligada chega fechada e o
/// destaque some. Falha de rede não inventa progresso.
final passportBookProvider = FutureProvider<PassportBook?>((ref) async {
  final live = ref.watch(backendPlanProvider).connectsSupabase;
  if (!live || !scapeUsesLiveBackend) {
    return live ? null : PassportBook.sample;
  }
  try {
    final data = await ref.watch(playerWalletGatewayProvider).myPassport();
    if (data != null) {
      return PassportBook.fromJson(data);
    }
  } on Object {
    return null;
  }
  return null;
});
