import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/data/password_strength.dart';
import 'package:scapematch/features/auth/presentation/password_field.dart';

/// Pede a senha nova. [changePassword] devolve a frase de erro, ou nulo.
Future<void> showPasswordChangeDialog({
  required BuildContext context,
  required Future<String?> Function(String password) changePassword,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => _PasswordChangeDialog(changePassword: changePassword),
  );
}

class _PasswordChangeDialog extends StatefulWidget {
  const _PasswordChangeDialog({required this.changePassword});

  final Future<String?> Function(String password) changePassword;

  @override
  State<_PasswordChangeDialog> createState() => _PasswordChangeDialogState();
}

class _PasswordChangeDialogState extends State<_PasswordChangeDialog> {
  final _password = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await widget.changePassword(_password.text);
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _busy = false;
        _error = failure;
      });
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Trocar senha'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(passwordRuleMessage),
          const SizedBox(height: 4),
          const Text('Senhas que já vazaram não entram.'),
          const SizedBox(height: 12),
          SecretPasswordField(
            fieldKey: AppKeys.changePasswordField,
            controller: _password,
            label: 'Nova senha',
            helperText: passwordRuleMessage,
            autofillHints: const [AutofillHints.newPassword],
          ),
          if (_error != null) ...[const SizedBox(height: 12), Text(_error!)],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: AppKeys.changePasswordSubmit,
          onPressed: _busy ? null : _save,
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
