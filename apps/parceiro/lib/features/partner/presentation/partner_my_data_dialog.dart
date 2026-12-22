import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/sharing/save_bytes.dart';
import 'package:scapematch/features/account/data/account_data_rights.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// A conta da casa usa o mesmo `export_my_data` do jogador: a função
/// lê `auth.uid()` e não pede migration.
Future<void> showPartnerMyDataDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (context) => const PartnerMyDataDialog(),
  );
}

class PartnerMyDataDialog extends ConsumerStatefulWidget {
  const PartnerMyDataDialog({super.key});

  @override
  ConsumerState<PartnerMyDataDialog> createState() =>
      _PartnerMyDataDialogState();
}

class _PartnerMyDataDialogState extends ConsumerState<PartnerMyDataDialog> {
  String? _json;
  String? _error;
  var _loading = false;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final json = await ref.read(accountDataRightsProvider).exportJson();
      if (!mounted) return;
      setState(() => _json = json);
    } on AccountDataUnavailable {
      if (!mounted) return;
      setState(
        () => _error = 'Não deu para buscar agora. Tente de novo em instantes.',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final json = _json;
    if (json == null) return;
    final saved = await saveBytes(
      filename: 'meus-dados-escapematch.json',
      bytes: utf8.encode(json),
      mime: 'application/json',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved ? 'Arquivo salvo.' : 'Este aparelho não salva arquivo daqui. Abra o app pelo navegador para baixar.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final json = _json;
    return RepaintBoundary(
      key: PartnerKeys.partnerMyDataDialog,
      child: AlertDialog(
        title: const Text('Meus dados'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Veja o que o servidor guarda desta conta: cadastro, CPF, sessões, pagamentos, pontos, avaliações e aceites. Cartão salvo aparece só com bandeira e final. Senha e token de cartão não saem do servidor.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  key: PartnerKeys.partnerMyDataView,
                  onPressed: _loading ? null : _load,
                  child: Text(_loading ? 'Buscando…' : 'Ver meus dados'),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                if (json != null) ...[
                  const SizedBox(height: 16),
                  OutlinedButton(
                    key: PartnerKeys.partnerMyDataSave,
                    onPressed: _save,
                    child: const Text('Baixar arquivo (JSON)'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Na tela o CPF aparece parcial. O arquivo baixado traz os dados completos: guarde em lugar seguro.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  SelectableText(
                    maskedExportForScreen(json),
                    key: PartnerKeys.partnerMyDataJson,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }
}
