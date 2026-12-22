import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/app_keys.dart';

/// Ações de um diálogo de confirmação, uma em cima da outra.
///
/// O tema deixa o [FilledButton] com largura mínima infinita. No
/// [AlertDialog] isso empurra o cancelar para a linha de cima, e um
/// [TextButton] fica pequeno e alinhado à direita. Aqui o cancelar é um
/// [OutlinedButton] da mesma largura, altura e canto do botão de baixo.
class StackedConfirmActions extends StatelessWidget {
  const StackedConfirmActions({
    super.key,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.onCancel,
    required this.onConfirm,
    this.destructive = false,
    this.cancelKey = AppKeys.dialogCancel,
    this.confirmKey = AppKeys.dialogConfirm,
  });

  final String cancelLabel;
  final String confirmLabel;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;
  final bool destructive;
  final Key? cancelKey;
  final Key? confirmKey;

  static const double height = 52;
  static const double gap = 12;
  static final OutlinedBorder shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(22),
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton(
          key: cancelKey,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(height),
            shape: shape,
            foregroundColor: scheme.onSurface,
            side: BorderSide(color: scheme.outline),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              fontFamily: 'Roboto',
            ),
          ),
          onPressed: onCancel,
          child: Text(cancelLabel),
        ),
        const SizedBox(height: gap),
        FilledButton(
          key: confirmKey,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(height),
            shape: shape,
            backgroundColor: destructive ? scheme.error : null,
            foregroundColor: destructive ? scheme.onError : null,
          ),
          onPressed: onConfirm,
          child: Text(confirmLabel),
        ),
      ],
    );
  }
}
