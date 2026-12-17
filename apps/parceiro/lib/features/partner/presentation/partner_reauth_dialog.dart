import 'package:flutter/material.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Senha e, quando há autenticador, o código. O saque e a troca da conta
/// PagBank usam o mesmo diálogo.
class PartnerReauthDialog extends StatefulWidget {
  const PartnerReauthDialog({
    super.key,
    required this.needsTotp,
    required this.onSubmit,
    this.title = PartnerMessages.withdrawalReauth,
  });

  final bool needsTotp;
  final Future<String?> Function(String password, String? totp) onSubmit;
  final String title;

  @override
  State<PartnerReauthDialog> createState() => _PartnerReauthDialogState();
}

class _PartnerReauthDialogState extends State<PartnerReauthDialog> {
  final _password = TextEditingController();
  final _totp = TextEditingController();
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _password.dispose();
    _totp.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.onSubmit(
      _password.text,
      widget.needsTotp ? _totp.text : null,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: PartnerKeys.withdrawalPassword,
            controller: _password,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: PartnerMessages.withdrawalPassword,
            ),
          ),
          if (widget.needsTotp) ...[
            const SizedBox(height: 12),
            const Text(PartnerMessages.pagbankMfaCodeHelp),
            const SizedBox(height: 8),
            TextField(
              key: PartnerKeys.withdrawalTotp,
              controller: _totp,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: PartnerMessages.withdrawalTotp,
                hintText: PartnerMessages.pagbankMfaCodeHint,
              ),
            ),
          ],
          if (_error != null) ...[const SizedBox(height: 8), Text(_error!)],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: PartnerKeys.withdrawalConfirm,
          onPressed: _busy ? null : _submit,
          child: const Text(PartnerMessages.withdrawalConfirm),
        ),
      ],
    );
  }
}
