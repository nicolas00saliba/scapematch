import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/data/venue_tax_client.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_existing_venue.dart';

/// Regime fiscal da casa, na tela de dados do Parceiro.
class PartnerHouseDataScreen extends StatefulWidget {
  const PartnerHouseDataScreen({
    super.key,
    required this.houseName,
    required this.initial,
    required this.onSave,
    this.embedded = false,
  });

  final String houseName;
  final VenueTaxRegistration initial;
  final Future<void> Function(VenueTaxRegistration registration) onSave;

  /// Dentro da aba Casa, que já rola. A tela sozinha continua rolando.
  final bool embedded;

  @override
  State<PartnerHouseDataScreen> createState() => _PartnerHouseDataScreenState();
}

class _PartnerHouseDataScreenState extends State<PartnerHouseDataScreen> {
  late TaxRegime _regime;
  late bool _emitsFull;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _regime = widget.initial.regime;
    _emitsFull = widget.initial.emitsFullOperationInvoice;
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;
    return ListView(
      key: const Key('partner-dados-casa'),
      shrinkWrap: widget.embedded,
      physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
      padding: widget.embedded
          ? const EdgeInsets.fromLTRB(0, 8, 0, 8)
          : EdgeInsets.fromLTRB(wide ? 32 : 16, 20, wide ? 32 : 16, 32),
      children: [
        _Header(houseName: widget.houseName),
        const SizedBox(height: 18),
        Text(
          'Regime fiscal',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: houseInk,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Escolha o enquadramento desta casa. Dá para mudar depois.',
          style: TextStyle(color: houseInk, height: 1.35),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 680 ? 2 : 1;
            final tileWidth =
                (constraints.maxWidth - (columns - 1) * 12) / columns;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final regime in TaxRegime.values)
                  SizedBox(
                    width: tileWidth,
                    child: _RegimeTile(
                      regime: regime,
                      selected: _regime == regime,
                      onTap: _busy
                          ? null
                          : () => setState(() => _regime = regime),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        _EmitCard(
          value: _emitsFull,
          enabled: !_busy,
          onChanged: (value) => setState(() => _emitsFull = value),
        ),
        const SizedBox(height: 18),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton(
            key: const Key('partner-salvar-regime'),
            style: FilledButton.styleFrom(
              backgroundColor: houseTeal,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            onPressed: _busy ? null : _save,
            child: Text(_busy ? 'Gravando…' : 'Salvar regime'),
          ),
        ),
      ],
    );
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    final next = VenueTaxRegistration(
      regime: _regime,
      emitsFullOperationInvoice: _emitsFull,
    );
    try {
      await widget.onSave(next);
    } on TaxSaveException catch (error) {
      if (!mounted) return;
      _snack(error.message);
      return;
    } on Object {
      if (!mounted) return;
      _snack('Não foi possível gravar o regime fiscal.');
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    _snack(
      scapeUsesLiveBackend
          ? 'Regime fiscal gravado.'
          : 'Regime salvo nesta sessão.',
    );
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.houseName});

  final String houseName;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: houseInk,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'CADASTRO FISCAL',
              style: TextStyle(
                color: houseClay,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              houseName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'A EscapeMatch precisa do regime para o informe da reforma tributária. Salvar aqui não emite nota. A nota do serviço continua nos dados fiscais, e a nota da comissão segue desligada.',
              style: TextStyle(color: Color(0xFFE7E1D6), height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _RegimeTile extends StatelessWidget {
  const _RegimeTile({
    required this.regime,
    required this.selected,
    required this.onTap,
  });

  final TaxRegime regime;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? houseTeal : housePaper,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: Key('partner-regime-${taxRegimeWire(regime)}'),
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      taxRegimeLabel(regime),
                      style: TextStyle(
                        color: selected ? Colors.white : houseInk,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  if (selected)
                    const Icon(Icons.check_circle, color: houseClay, size: 18),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                taxRegimeHint(regime),
                style: TextStyle(
                  color: selected ? housePaper : const Color(0xFF3A3834),
                  height: 1.3,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmitCard extends StatelessWidget {
  const _EmitCard({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: housePaper,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: SwitchListTile(
        key: const Key('partner-emite-nota-total'),
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return houseClay;
          return null;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return houseTeal;
          return null;
        }),
        value: value,
        onChanged: enabled ? onChanged : null,
        title: const Text(
          'A casa emite a nota pelo valor total da operação',
          style: TextStyle(
            color: houseInk,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: const Text(
          'Marque se a NFS-e do jogo sai pelo valor cheio, e não só por uma parte. É uma declaração: não dispara a nota.',
          style: TextStyle(color: houseInk, height: 1.35),
        ),
      ),
    );
  }
}
