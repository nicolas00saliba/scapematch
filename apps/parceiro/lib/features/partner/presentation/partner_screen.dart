import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_admin_screen.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_home_screen.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_google_account.dart';
import 'package:scapematch/features/auth/presentation/password_recovery_gate.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_password_reset.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_login_screen.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_pending_screen.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_venue_approval_screen.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_house_start.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_network_units_screen.dart';

/// Sem sessão, o login da casa. Com sessão, o painel.
class PartnerScreen extends ConsumerWidget {
  const PartnerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(partnerSessionProvider);
    final signedIn = session == null
        ? const PartnerLoginScreen()
        : PartnerGoogleAccountGate(child: _PartnerSignedIn(session: session));
    return PasswordRecoveryGate(
      requestReset: requestPartnerPasswordReset,
      child: signedIn,
    );
  }
}

class _PartnerSignedIn extends ConsumerWidget {
  const _PartnerSignedIn({required this.session});

  final PartnerAccount session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(partnerSessionNoticeProvider, (previous, next) {
      if (previous == next || next.text.isEmpty) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(next.text)));
    });
    if (session.venueStatus == 'loading') {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (session.venueStatus == partnerSessionFailed) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(PartnerMessages.couldNotOpen),
              const SizedBox(height: 12),
              FilledButton(
                key: AppKeys.retry,
                onPressed: () =>
                    ref.read(partnerSessionProvider.notifier).reload(),
                child: const Text(PartnerMessages.retry),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () =>
                    ref.read(partnerSessionProvider.notifier).signOut(),
                child: const Text(PartnerMessages.signOut),
              ),
            ],
          ),
        ),
      );
    }
    final preferDesk = ref.watch(partnerPreferDeskProvider);
    if (session.isAdmin && !preferDesk) {
      if (scapeUsesLiveBackend) return const PartnerAdminScreen();
      return const PartnerVenueApprovalScreen();
    }
    if (!session.hasApprovedHouse) {
      if (session.venueStatus == 'pending' ||
          session.venueStatus == 'rejected' ||
          session.venueStatus == partnerClaimUnderReview) {
        return PartnerPendingScreen(
          rejected: session.venueStatus == 'rejected',
          claimReview: session.venueStatus == partnerClaimUnderReview,
        );
      }
      return const PartnerHouseStart();
    }
    final desk = ref.watch(partnerDeskProvider);
    return desk.when(
      skipError: true,
      skipLoadingOnReload: true,
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, stack) => Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(PartnerMessages.couldNotOpen),
              const SizedBox(height: 12),
              FilledButton(
                key: AppKeys.retry,
                onPressed: () => ref.invalidate(partnerDeskProvider),
                child: const Text(PartnerMessages.retry),
              ),
            ],
          ),
        ),
      ),
      data: (snapshot) {
        if (snapshot == null) {
          return const PartnerLoginScreen();
        }
        // A chave refaz o painel ao trocar de unidade: nada de estado de uma
        // unidade (saldo, saques, código) fica na tela da outra.
        return PartnerNetworkOfferGate(
          venueId: session.houseId,
          child: PartnerHome(
            key: ValueKey('partner-home-${session.houseId}'),
            snapshot: snapshot,
          ),
        );
      },
    );
  }
}
