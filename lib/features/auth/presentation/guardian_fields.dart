import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/app_keys.dart';

/// Nome, contato e confirmação do responsável. Aparece só entre 13 e 17 anos.
class GuardianFields extends StatelessWidget {
  const GuardianFields({
    super.key,
    required this.name,
    required this.contact,
    required this.confirmed,
    required this.enabled,
    required this.onConfirmed,
  });

  final TextEditingController name;
  final TextEditingController contact;
  final bool confirmed;
  final bool enabled;
  final ValueChanged<bool> onConfirmed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Text(
          'De 13 a 17 anos, a conta pede o responsável legal. Guardamos só o nome e um contato dele, e a confirmação de que ele autorizou a conta e está ciente dos pagamentos.',
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
        ),
        const SizedBox(height: 12),
        TextField(
          key: AppKeys.guardianName,
          controller: name,
          enabled: enabled,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Nome do responsável',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          key: AppKeys.guardianContact,
          controller: contact,
          enabled: enabled,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'E-mail ou telefone do responsável',
            helperText: 'Telefone com DDD, ou e-mail.',
            border: OutlineInputBorder(),
          ),
        ),
        CheckboxListTile(
          key: AppKeys.guardianConfirm,
          contentPadding: EdgeInsets.zero,
          value: confirmed,
          onChanged: enabled ? (value) => onConfirmed(value ?? false) : null,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text(
            'O responsável autorizou esta conta e está ciente dos pagamentos.',
          ),
        ),
      ],
    );
  }
}
