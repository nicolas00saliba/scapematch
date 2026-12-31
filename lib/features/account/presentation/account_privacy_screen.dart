import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/sharing/external_url_launch.dart';
import 'package:scapematch/core/sharing/public_origins.dart';
import 'package:scapematch/core/sharing/save_bytes.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/account/data/account_data_rights.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/community/domain/community_board.dart';

class AccountDataScreen extends StatelessWidget {
  const AccountDataScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return scapeUsesLiveBackend
        ? const _LiveAccountData()
        : const _DemoAccountData();
  }
}

class _DemoAccountData extends ConsumerWidget {
  const _DemoAccountData();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authSessionProvider);
    final theme = Theme.of(context);
    return AppScaffold(
      desktopMaxWidth: AppScaffold.readingMax,
      appBar: AppBar(leading: ScapeBackButton(), title: Text('Meus dados')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text(
            'O que esta versão de exemplo guarda da sua conta.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Text('Nome: ${user?.displayName ?? 'Sem sessão'}'),
          const SizedBox(height: 8),
          Text('Id: ${user?.id ?? '—'}'),
          const SizedBox(height: 8),
          Text('Nascimento: ${_birthLabel(user?.birthDate)}'),
          if ((user?.guardianName ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Responsável: ${user!.guardianName}'),
            Text('Contato do responsável: ${user.guardianContact ?? '—'}'),
          ],
          const SizedBox(height: 8),
          const Text(
            'E-mail e data de nascimento ficam salvos na conta criada no cadastro. A senha não aparece aqui.',
          ),
        ],
      ),
    );
  }
}

class AccountDeletionScreen extends StatelessWidget {
  const AccountDeletionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return scapeUsesLiveBackend
        ? const _LiveAccountDeletion()
        : const _DemoAccountDeletion();
  }
}

class _DemoAccountDeletion extends ConsumerWidget {
  const _DemoAccountDeletion();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    ref.watch(communityTickProvider);
    final user = ref.watch(authSessionProvider);
    final board = ref.watch(communityBoardProvider);
    final requested = user != null && board.deletionRequested(user.id);
    return AppScaffold(
      desktopMaxWidth: AppScaffold.readingMax,
      appBar: AppBar(leading: ScapeBackButton(), title: Text('Excluir conta')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text(
            'O pedido fica registrado neste exemplo. A conta não é apagada de verdade e nada sai deste aparelho.',
            style: theme.textTheme.bodyLarge,
          ),
          if (requested) ...[
            const SizedBox(height: 12),
            const Text('Pedido já registrado.'),
          ],
          const SizedBox(height: 16),
          const AccountDeletionWebLink(),
          const SizedBox(height: 12),
          FilledButton(
            key: AppKeys.accountDeleteConfirm,
            onPressed: () {
              final session = ref.read(authSessionProvider);
              final memory = ref.read(communityBoardProvider);
              if (session != null && !memory.deletionRequested(session.id)) {
                memory.deletionRequests.add(session.id);
              }
              ref.read(communityTickProvider.notifier).bump();
              final stored =
                  session != null && memory.deletionRequested(session.id);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    stored
                        ? 'Pedido de exclusão registrado. A conta de exemplo continua.'
                        : 'Entre na conta para pedir a exclusão.',
                  ),
                ),
              );
            },
            child: const Text('Pedir exclusão da conta'),
          ),
        ],
      ),
    );
  }
}

/// Link da página pública, para quem pede a exclusão sem esta tela.
class AccountDeletionWebLink extends StatelessWidget {
  const AccountDeletionWebLink({super.key});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => launchExternalUrl(Uri.parse(accountDeletionUrl)),
      child: const Text(accountDeletionUrl),
    );
  }
}

String _birthLabel(DateTime? date) {
  if (date == null) {
    return 'não informada neste exemplo';
  }
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}

class _LiveAccountData extends ConsumerStatefulWidget {
  const _LiveAccountData();

  @override
  ConsumerState<_LiveAccountData> createState() => _LiveAccountDataState();
}

class _LiveAccountDataState extends ConsumerState<_LiveAccountData> {
  String? _json;
  String? _error;
  bool _loading = false;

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
    return AppScaffold(
      desktopMaxWidth: AppScaffold.readingMax,
      appBar: AppBar(leading: ScapeBackButton(), title: Text('Meus dados')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text(
            'Veja tudo o que guardamos da sua conta: cadastro, CPF, sessões, pagamentos, pontos, avaliações e aceites. Cartão salvo aparece só com bandeira e final. Senha e token de cartão não saem do servidor.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: AppKeys.accountDataExport,
            onPressed: _loading ? null : _load,
            child: Text(_loading ? 'Buscando…' : 'Ver meus dados'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          if (json != null) ...[
            const SizedBox(height: 16),
            OutlinedButton(
              key: AppKeys.accountDataSave,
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
              key: AppKeys.accountDataJson,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LiveAccountDeletion extends ConsumerStatefulWidget {
  const _LiveAccountDeletion();

  @override
  ConsumerState<_LiveAccountDeletion> createState() =>
      _LiveAccountDeletionState();
}

class _LiveAccountDeletionState extends ConsumerState<_LiveAccountDeletion> {
  final _confirm = TextEditingController();
  List<String> _blockers = const [];
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
      _blockers = const [];
    });
    try {
      await ref.read(accountDataRightsProvider).deleteAccount();
      await ref.read(authSessionProvider.notifier).signOut();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Conta excluída. Até a próxima.')),
      );
    } on AccountDeletionBlocked catch (blocked) {
      if (!mounted) return;
      setState(() => _blockers = blocked.blockers);
    } on AccountDataUnavailable {
      if (!mounted) return;
      setState(
        () => _error =
            'Não deu para concluir agora. Toque de novo para repetir o pedido.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ready = _confirm.text.trim() == 'EXCLUIR' && !_busy;
    return AppScaffold(
      desktopMaxWidth: AppScaffold.readingMax,
      appBar: AppBar(leading: ScapeBackButton(), title: Text('Excluir conta')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text(
            'A exclusão é de verdade e não tem volta. Apagamos seu nome, CPF, telefone, nascimento, apelido, cartões salvos, amigos e avisos, e o seu login deixa de existir.',
            style: theme.textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
          Text(
            'Pagamentos, pontos e aceites dos termos ficam guardados sem nome nem documento, porque a lei manda guardar o registro financeiro e fiscal. As denúncias feitas por você, e as feitas contra você, continuam guardadas com o texto e só com os identificadores da conta, para moderação, mesmo depois da exclusão.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: AppKeys.accountDeleteField,
            controller: _confirm,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Digite EXCLUIR para confirmar',
            ),
          ),
          if (_blockers.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Não dá para excluir agora:',
              style: theme.textTheme.titleSmall,
            ),
            for (final code in _blockers)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('• ${accountBlockerLabel(code)}'),
              ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: AppKeys.accountDeleteConfirm,
            onPressed: ready ? _delete : null,
            child: Text(_busy ? 'Excluindo…' : 'Excluir minha conta'),
          ),
          const SizedBox(height: 12),
          const AccountDeletionWebLink(),
        ],
      ),
    );
  }
}
