import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch_parceiro/features/partner/data/venue_payout_repository.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_account_mfa_dialog.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Status da subconta de cada casa e a nova tentativa de criação.
class VenuePayoutPanel extends ConsumerStatefulWidget {
  const VenuePayoutPanel({super.key});

  @override
  ConsumerState<VenuePayoutPanel> createState() => _VenuePayoutPanelState();
}

class _VenuePayoutPanelState extends ConsumerState<VenuePayoutPanel> {
  List<VenuePayoutStatus> _rows = const [];
  String? _error;
  var _loading = true;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ref.read(venuePayoutRepositoryProvider).list();
      if (!mounted) return;
      setState(() {
        _rows = rows;
        _loading = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Não foi possível ler as subcontas.';
      });
    }
  }

  Future<void> _retry(String venueId) async {
    final confirmed = await confirmPartnerAccountChange(context);
    if (!confirmed || !mounted) return;
    setState(() => _busyId = venueId);
    final error = await ref.read(venuePayoutRepositoryProvider).retry(venueId);
    if (!mounted) return;
    setState(() => _busyId = null);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(partnerPullGenerationProvider, (previous, next) {
      if (_busyId == null) _load();
    });
    final theme = Theme.of(context);
    return Column(
      key: PartnerKeys.venuePayouts,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Subcontas',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) Text(_error!),
        for (final row in _rows) ...[
          Text(row.name, style: theme.textTheme.titleSmall),
          Text(
            row.receivesPayments
                ? 'Subconta pronta'
                : 'Conta de recebimento pendente',
          ),
          if (row.status == 'approved' && !row.receivesPayments) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                key: PartnerKeys.retryVenueWallet(row.id),
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed: _busyId == row.id ? null : () => _retry(row.id),
                child: const Text('Tentar criar subconta de novo'),
              ),
            ),
          ],
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// Faixa da casa que ainda não recebe pagamento. O toque abre Receber.
class PayoutPendingBanner extends ConsumerWidget {
  const PayoutPendingBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme.titleSmall
        ?.copyWith(color: scheme.onErrorContainer, fontWeight: FontWeight.w800);
    return Semantics(
      button: true,
      label: 'Conta de recebimento pendente. Abre a aba Receber.',
      child: SizedBox(
        width: double.infinity,
        child: Material(
          key: PartnerKeys.payoutPending,
          color: scheme.errorContainer,
          child: InkWell(
            onTap: () {
              ref
                  .read(partnerSectionProvider.notifier)
                  .select(PartnerSection.withdrawals);
            },
            child: ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Conta de recebimento pendente',
                          style: text,
                        ),
                      ),
                      Icon(Icons.chevron_right, color: scheme.onErrorContainer),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
