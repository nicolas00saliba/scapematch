import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';

Future<bool> showLeaveDialog(
  BuildContext context, {
  required bool refunds,
  required bool paid,
  bool reserved = false,
  int? refundCents,
  int hours = 2,
}) {
  if (reserved) {
    return _showConfirmDialog(
      context,
      title: GroupMessages.leaveWithRefundTitle,
      body: GroupMessages.holdReleased,
      confirmLabel: 'Sair',
      destructive: false,
    );
  }
  if (!paid) {
    return _showConfirmDialog(
      context,
      title: GroupMessages.leaveWithRefundTitle,
      body: GroupMessages.leaveUnpaidBody,
      confirmLabel: 'Sair',
      destructive: false,
    );
  }
  return _showConfirmDialog(
    context,
    title: refunds
        ? GroupMessages.leaveWithRefundTitle
        : GroupMessages.leaveWithoutRefundTitle,
    body: refunds
        ? (refundCents == null
              ? GroupMessages.leaveRefundUnknown
              : GroupMessages.leaveRefundAmount(refundCents))
        : GroupMessages.leaveWithoutRefundBodyFor(hours),
    confirmLabel: refunds
        ? GroupMessages.leaveWithRefundAction
        : GroupMessages.leaveWithoutRefundAction,
    destructive: !refunds,
  );
}

Future<bool> showCloseDialog(BuildContext context, {required int seated}) {
  return _showConfirmDialog(
    context,
    title: GroupMessages.closeWith(seated),
    body: GroupMessages.closeBody,
    confirmLabel: 'Fechar grupo',
    destructive: false,
  );
}

Future<bool> showDeleteDialog(BuildContext context, {int hours = 2}) {
  return _showConfirmDialog(
    context,
    title: GroupMessages.deleteTitle,
    body: GroupMessages.deleteBodyFor(hours),
    confirmLabel: GroupMessages.deleteAction,
    destructive: true,
  );
}

Future<bool> showCancelGuestDialog(
  BuildContext context, {
  required String name,
  required bool paid,
  required bool refunds,
  bool reserved = false,
  int? refundCents,
  int hours = 2,
}) {
  final String body;
  if (reserved) {
    body = GroupMessages.guestCancelReserved(name);
  } else if (!paid) {
    body = GroupMessages.guestCancelUnpaid(name);
  } else if (!refunds) {
    body = GroupMessages.guestCancelNoRefund(name, hours: hours);
  } else if (refundCents == null) {
    body = GroupMessages.guestCancelRefundUnknown(name);
  } else {
    body = GroupMessages.guestCancelRefund(name, refundCents);
  }
  return _showConfirmDialog(
    context,
    title: GroupMessages.guestCancelTitle(name),
    body: body,
    confirmLabel: refunds ? GroupMessages.cancelGuestRefund : 'Cancelar vaga',
    destructive: !refunds && paid,
  );
}

Future<bool> showRemoveDialog(BuildContext context, {required String name}) {
  return _showConfirmDialog(
    context,
    title: GroupMessages.removeTitle(name),
    body: GroupMessages.removeBody(name),
    confirmLabel: GroupMessages.removeAction,
    destructive: true,
  );
}

Future<bool> _showConfirmDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  required bool destructive,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: Text(body, key: AppKeys.refundWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text(GroupMessages.keepSeatAction),
          ),
          FilledButton(
            key: AppKeys.dialogConfirm,
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(context, true),
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
