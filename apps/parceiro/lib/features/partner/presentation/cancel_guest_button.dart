import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/group_dialogs.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Botão da casa, um por convidado, antes da sessão começar.
class CancelGuestButton extends ConsumerWidget {
  const CancelGuestButton({
    super.key,
    required this.houseId,
    required this.group,
    required this.person,
    required this.now,
  });

  final String houseId;
  final Group group;
  final Participant person;
  final DateTime now;

  bool get _visible {
    return person.isGuest &&
        person.occupiesSeat &&
        !group.isCancelled &&
        now.isBefore(group.startsAt);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_visible) return const SizedBox.shrink();
    return TextButton(
      key: PartnerKeys.cancelGuest(group.id, person.id),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        minimumSize: const Size(0, 32),
      ),
      onPressed: () => _cancel(context, ref),
      child: const Text(GroupMessages.cancelGuestRefund),
    );
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final desk = ref.read(partnerRepositoryProvider);
    final paid = person.payment == PaymentStatus.paid;
    final reserved = person.payment == PaymentStatus.reserved;
    final cents = paid
        ? await desk.previewGuestRefund(groupId: group.id, memberId: person.id)
        : null;
    if (!context.mounted) return;
    final accepted = await showCancelGuestDialog(
      context,
      name: person.displayName,
      paid: paid,
      refunds: paid,
      reserved: reserved,
      refundCents: cents,
    );
    if (!accepted || !context.mounted) return;
    final error = await desk.cancelGuest(
      houseId: houseId,
      groupId: group.id,
      memberId: person.id,
    );
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (error != null) {
      messenger.showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    ref.read(partnerRevisionProvider.notifier).bump();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          GroupMessages.guestCancelled(
            name: person.displayName,
            paid: paid,
            refunds: paid,
            refundCents: cents,
          ),
        ),
      ),
    );
  }
}
