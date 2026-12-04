import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/data/password_recovery.dart';

/// Pede o e-mail do link de senha. Verdadeiro quando o pedido foi aceito.
Future<bool> showPasswordResetDialog({
  required BuildContext context,
  required String initialEmail,
  required Future<String?> Function(String email) requestReset,
}) async {
  final sent = await showDialog<bool>(
    context: context,
    builder: (context) => _PasswordResetDialog(
      initialEmail: initialEmail,
      requestReset: requestReset,
    ),
  );
  return sent == true;
}

class _PasswordResetDialog extends StatefulWidget {
  const _PasswordResetDialog({
    required this.initialEmail,
    required this.requestReset,
  });

  final String initialEmail;
  final Future<String?> Function(String email) requestReset;

  @override
  State<_PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<_PasswordResetDialog> {
  late final TextEditingController _email = TextEditingController(
    text: widget.initialEmail.trim(),
  );
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await widget.requestReset(_email.text);
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _busy = false;
        _error = failure;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nova senha'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(resetAskBody),
          const SizedBox(height: 12),
          TextField(
            key: AppKeys.resetEmail,
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'E-mail',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[const SizedBox(height: 12), Text(_error!)],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: AppKeys.resetSubmit,
          onPressed: _busy ? null : _send,
          child: const Text('Enviar'),
        ),
      ],
    );
  }
}
