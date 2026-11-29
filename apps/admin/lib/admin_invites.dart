import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch_admin/admin_api.dart';
import 'package:scapematch_admin/admin_errors.dart';
import 'package:scapematch_admin/admin_pages.dart';

/// Lista e cria convites de casa. Os códigos só aparecem aqui, depois do MFA.
class ConvitesPage extends ConsumerStatefulWidget {
  const ConvitesPage({super.key});

  @override
  ConsumerState<ConvitesPage> createState() => _ConvitesPageState();
}

class _ConvitesPageState extends ConsumerState<ConvitesPage> {
  List<PartnerInvite> _invites = const [];
  String? _error;
  var _loading = true;
  final _label = TextEditingController();
  final _cityId = TextEditingController(text: 'curitiba');
  final _badge = TextEditingController();
  final _prefix = TextEditingController();
  var _creating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _label.dispose();
    _cityId.dispose();
    _badge.dispose();
    _prefix.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await ref.read(adminApiProvider).listPartnerInvites();
      if (!mounted) return;
      setState(() {
        _invites = rows;
        _error = null;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = adminErrorText(error);
        _loading = false;
      });
    }
  }

  Future<void> _create() async {
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      await ref
          .read(adminApiProvider)
          .createPartnerInvite(
            label: _label.text,
            cityId: _cityId.text.trim(),
            badge: _badge.text,
            prefix: _prefix.text,
          );
      if (!mounted) return;
      _label.clear();
      _badge.clear();
      _prefix.clear();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Convite criado. Reenvie o código à casa.'),
        ),
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = adminErrorText(error));
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _copy(PartnerInvite invite) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    await Clipboard.setData(ClipboardData(text: invite.code));
    if (!mounted) return;
    messenger.showSnackBar(const SnackBar(content: Text('Código copiado.')));
  }

  @override
  Widget build(BuildContext context) {
    return AdminFrame(
      title: 'Convites',
      key: const Key('admin-convites'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Os códigos novos só aparecem nesta tela, que pede MFA. '
            'Depois de aplicar a migration e o deploy, reenvie o código '
            'atual a cada casa. Os códigos antigos deixam de valer.',
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('admin-convite-label'),
            controller: _label,
            decoration: const InputDecoration(
              labelText: 'Rótulo',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('admin-convite-cidade'),
            controller: _cityId,
            decoration: const InputDecoration(
              labelText: 'Cidade (id)',
              helperText: 'Ex.: curitiba',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('admin-convite-selo'),
            controller: _badge,
            decoration: const InputDecoration(
              labelText: 'Selo (opcional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('admin-convite-prefixo'),
            controller: _prefix,
            decoration: const InputDecoration(
              labelText: 'Prefixo legível (opcional)',
              helperText: 'O sufixo aleatório é gerado no servidor.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              key: const Key('admin-criar-convite'),
              onPressed: _creating ? null : _create,
              child: Text(_creating ? 'Criando…' : 'Criar convite'),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 24),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_invites.isEmpty)
            const Text('Nenhum convite ainda.')
          else
            for (final invite in _invites)
              Card(
                key: Key('admin-convite-${invite.id}'),
                child: ListTile(
                  title: SelectableText(invite.code),
                  subtitle: Text(
                    [
                      if (invite.label != null && invite.label!.isNotEmpty)
                        invite.label!,
                      if (invite.cityId != null) invite.cityId!,
                      invite.active ? 'ativo' : 'inativo',
                    ].join(' · '),
                  ),
                  trailing: IconButton(
                    key: Key('admin-copiar-convite-${invite.id}'),
                    tooltip: 'Copiar código',
                    onPressed: () => _copy(invite),
                    icon: const Icon(Icons.copy),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
