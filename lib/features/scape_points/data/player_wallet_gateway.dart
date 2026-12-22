import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';

/// Chamada de RPC do jogador. O teste troca por um registro.
typedef PlayerRpcCall = Future<dynamic> Function(
  String function, {
  Map<String, dynamic>? params,
});

/// Passaporte e carteira. Sem sessão, devolve vazio e não chama o
/// servidor: visitante não gera 401 de `my_passport` nem `my_scape_wallet`.
class PlayerWalletGateway {
  const PlayerWalletGateway({required this.signedIn, required this.rpc});

  final bool signedIn;
  final PlayerRpcCall rpc;

  Future<Map<String, dynamic>?> myPassport() => _map('my_passport');

  Future<Map<String, dynamic>?> myScapeWallet() => _map('my_scape_wallet');

  Future<Map<String, dynamic>?> _map(String function) async {
    if (!signedIn) return null;
    final data = await rpc(function);
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    return null;
  }
}

final playerRpcProvider = Provider<PlayerRpcCall>((ref) {
  return (function, {params}) {
    return scapeSupabase.rpc(function, params: params);
  };
});

final playerWalletGatewayProvider = Provider<PlayerWalletGateway>((ref) {
  return PlayerWalletGateway(
    signedIn: ref.watch(authSessionProvider.select((user) => user != null)),
    rpc: ref.watch(playerRpcProvider),
  );
});
