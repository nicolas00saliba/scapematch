import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/scape_points/data/player_wallet_gateway.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';
import 'package:scapematch/features/scape_points/presentation/reward_rules_controller.dart';
import 'package:scapematch/features/scape_points/presentation/rewards_program_view.dart';

/// Cartaz do jogador, com o nível real quando o app fala com o servidor.
class RewardsProgramPage extends ConsumerStatefulWidget {
  const RewardsProgramPage({super.key, this.preview, this.rules});

  final ScapeWallet? preview;
  final PublicRewardRules? rules;

  @override
  ConsumerState<RewardsProgramPage> createState() => _RewardsProgramPageState();
}

class _RewardsProgramPageState extends ConsumerState<RewardsProgramPage> {
  ScapeWallet? _wallet;
  var _loading = false;

  @override
  void initState() {
    super.initState();
    if (widget.preview != null || !scapeUsesLiveBackend) return;
    _loading = true;
    Future<void>(() async {
      final gateway = ref.read(playerWalletGatewayProvider);
      if (!gateway.signedIn) {
        if (!mounted) return;
        setState(() {
          _wallet = ScapeWallet.empty;
          _loading = false;
        });
        return;
      }
      try {
        final data = await gateway.myScapeWallet();
        if (!mounted) return;
        setState(() {
          _wallet = data == null
              ? ScapeWallet.empty
              : ScapeWallet.fromJson(data);
          _loading = false;
        });
      } on Object {
        if (!mounted) return;
        setState(() {
          _wallet = ScapeWallet.empty;
          _loading = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final PublicRewardRules rules =
        widget.rules ?? ref.watch(rewardRulesProvider);
    final wallet =
        widget.preview ??
        (!scapeUsesLiveBackend ? ScapeWallet.sample : _wallet);
    if (_loading || wallet == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return RewardsProgramView(
      rules: rules,
      activeFriendReferrals: wallet.activeReferrals,
      onIndicateFriends: () => context.go('/account/referral'),
      onIndicateHouse: () => context.push('/indicar'),
    );
  }
}
