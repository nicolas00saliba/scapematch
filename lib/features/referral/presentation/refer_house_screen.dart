import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/referral/domain/house_referral.dart';
import 'package:scapematch/providers/repositories.dart';

final houseReferralPanelProvider =
    FutureProvider.autoDispose<HouseReferralPanel?>((ref) {
      return ref.watch(houseReferralRepositoryProvider).current();
    });

/// Página pública. Quem já entrou vê o código. Quem não entrou pede o e-mail.
class ReferHouseScreen extends ConsumerStatefulWidget {
  const ReferHouseScreen({super.key, this.initialCode = ''});

  final String initialCode;

  @override
  ConsumerState<ReferHouseScreen> createState() => _ReferHouseScreenState();
}

class _ReferHouseScreenState extends ConsumerState<ReferHouseScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  var _sent = false;
  var _sending = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final error = await ref
        .read(authRepositoryProvider)
        .requestHouseReferralCode(name: _name.text, email: _email.text);
    if (!mounted) return;
    setState(() {
      _sending = false;
      _sent = error == null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider);
    final panel = ref.watch(houseReferralPanelProvider);
    final theme = Theme.of(context);
    return AppScaffold(
      appBar: AppBar(
        leading: const ScapeBackButton(),
        title: const Text(referHouseTitle),
      ),
      body: ListView(
        key: const Key('refer-house'),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(referHouseRules, style: theme.textTheme.bodyLarge),
          const SizedBox(height: 16),
          if (session == null) ...[
            TextField(
              key: const Key('refer-name'),
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Nome',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('refer-email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'E-mail',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Text(referHouseIntro, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, key: const Key('refer-error')),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('refer-submit'),
              onPressed: _sent || _sending ? null : _sendCode,
              child: Text(_sent ? 'Confira seu e-mail' : 'Receber o código'),
            ),
          ] else
            panel.when(
              loading: () => const LinearProgressIndicator(),
              error: (error, stackTrace) =>
                  const Text('Não foi possível abrir o painel.'),
              data: (found) {
                if (found == null) {
                  return _EnsureReferrer(name: session.displayName);
                }
                return _Panel(panel: found);
              },
            ),
        ],
      ),
    );
  }
}

class _Panel extends ConsumerWidget {
  const _Panel({required this.panel});

  final HouseReferralPanel panel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Column(
      key: const Key('refer-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(panel.displayName, style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        Text('Código ${panel.code}', key: const Key('refer-code')),
        const SizedBox(height: 4),
        Text(panel.link),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: panel.link)),
          child: const Text('Copiar link'),
        ),
        const SizedBox(height: 8),
        Text(
          'Parte acumulada: R\$ ${(panel.commissionCents / 100).toStringAsFixed(2)}',
        ),
        const SizedBox(height: 12),
        _PayoutPicker(panel: panel),
        const SizedBox(height: 16),
        for (final house in panel.houses)
          Text('${house.name} · ${_status(house.status)}'),
      ],
    );
  }
}

class _EnsureReferrer extends ConsumerStatefulWidget {
  const _EnsureReferrer({required this.name});

  final String name;

  @override
  ConsumerState<_EnsureReferrer> createState() => _EnsureReferrerState();
}

class _EnsureReferrerState extends ConsumerState<_EnsureReferrer> {
  @override
  void initState() {
    super.initState();
    Future.microtask(_ensure);
  }

  Future<void> _ensure() async {
    await ref.read(houseReferralRepositoryProvider).ensure(widget.name);
    ref.invalidate(houseReferralPanelProvider);
  }

  @override
  Widget build(BuildContext context) {
    return const LinearProgressIndicator(key: Key('refer-ensuring'));
  }
}

class _PayoutPicker extends ConsumerStatefulWidget {
  const _PayoutPicker({required this.panel});

  final HouseReferralPanel panel;

  @override
  ConsumerState<_PayoutPicker> createState() => _PayoutPickerState();
}

class _PayoutPickerState extends ConsumerState<_PayoutPicker> {
  final _pixKey = TextEditingController();
  var _askingPix = false;
  String? _pixError;

  @override
  void dispose() {
    _pixKey.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selected = _askingPix ? 'pix' : widget.panel.payoutKind;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<String>(
          key: const Key('refer-payout'),
          segments: const [
            ButtonSegment(value: 'points', label: Text(referPayoutPoints)),
            ButtonSegment(value: 'pix', label: Text(referPayoutPix)),
          ],
          selected: {selected},
          onSelectionChanged: (value) async {
            if (value.first == 'pix') {
              setState(() => _askingPix = true);
              return;
            }
            setState(() => _askingPix = false);
            await ref.read(houseReferralRepositoryProvider).setPayout('points');
            ref.invalidate(houseReferralPanelProvider);
          },
        ),
        if (_askingPix) ...[
          const SizedBox(height: 12),
          TextField(
            key: const Key('refer-pix-key'),
            controller: _pixKey,
            decoration: const InputDecoration(
              labelText: 'Chave Pix',
              border: OutlineInputBorder(),
            ),
          ),
          if (_pixError != null) ...[
            const SizedBox(height: 8),
            Text(_pixError!, key: const Key('refer-pix-error')),
          ],
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('refer-pix-save'),
            onPressed: _savePix,
            child: const Text('Usar esta chave'),
          ),
        ],
      ],
    );
  }

  Future<void> _savePix() async {
    final key = _pixKey.text.trim();
    if (!pixKeyLooksValid(key)) {
      setState(() => _pixError = referPixInvalid);
      return;
    }
    setState(() => _pixError = null);
    await ref
        .read(houseReferralRepositoryProvider)
        .setPayout('pix', pixKey: key, holderName: widget.panel.displayName);
    if (!mounted) return;
    setState(() => _askingPix = false);
    ref.invalidate(houseReferralPanelProvider);
  }
}

extension on _Panel {
  String _status(String status) {
    return switch (status) {
      'confirmed' => 'Confirmada',
      'rejected' => 'Não confirmada',
      _ => 'Aguardando a casa',
    };
  }
}
