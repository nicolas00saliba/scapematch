import 'dart:convert';

import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/sharing/save_bytes.dart';
import 'package:scapematch_admin/admin_api.dart';
import 'package:scapematch_admin/admin_format.dart';
import 'package:scapematch_admin/admin_pages.dart';
import 'package:scapematch_admin/admin_theme.dart';

const fiscalPaper = Color(0xFFE7E1D6);
const fiscalInk = Color(0xFF161513);
const fiscalClay = Color(0xFFF08A4B);

const _months = [
  'Janeiro',
  'Fevereiro',
  'Março',
  'Abril',
  'Maio',
  'Junho',
  'Julho',
  'Agosto',
  'Setembro',
  'Outubro',
  'Novembro',
  'Dezembro',
];

/// Alerta fiscal e o informe mensal da intermediação.
class FiscalPage extends ConsumerStatefulWidget {
  const FiscalPage({super.key});

  @override
  ConsumerState<FiscalPage> createState() => _FiscalPageState();
}

class _FiscalPageState extends ConsumerState<FiscalPage> {
  FiscalAttentionBoard? _attention;
  IntermediationReport? _report;
  List<VenueRow> _venues = const [];
  String? _error;
  var _busyReport = false;
  late int _year;
  late int _month;
  String? _venueId;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = now.month;
    _load();
  }

  Future<void> _load() async {
    try {
      final api = ref.read(adminApiProvider);
      final attention = await api.fiscalAttention();
      final board = await api.venues();
      final report = await api.intermediationReport(
        year: _year,
        month: _month,
        venueId: _venueId,
      );
      if (!mounted) return;
      setState(() {
        _attention = attention;
        _venues = board.houses;
        _report = report;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    }
  }

  Future<void> _loadReport() async {
    setState(() => _busyReport = true);
    try {
      final report = await ref.read(adminApiProvider).intermediationReport(
        year: _year,
        month: _month,
        venueId: _venueId,
      );
      if (!mounted) return;
      setState(() {
        _report = report;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busyReport = false);
    }
  }

  Future<void> _export() async {
    final shown = _report;
    if (shown == null || shown.rows.isEmpty || _busyReport) return;
    setState(() => _busyReport = true);
    late final List<IntermediationOperation> rows;
    try {
      rows = await allIntermediationRows(
        load: (offset, limit) async {
          final page = await ref.read(adminApiProvider).intermediationReport(
            year: _year,
            month: _month,
            venueId: _venueId,
            limit: limit,
            offset: offset,
          );
          return IntermediationSlice(count: page.count, rows: page.rows);
        },
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
      return;
    } finally {
      if (mounted) setState(() => _busyReport = false);
    }
    if (!mounted || rows.isEmpty) return;
    final name = intermediationCsvFilename(_year, _month);
    final saved = await saveBytes(
      filename: name,
      bytes: utf8.encode(intermediationCsv(rows)),
      mime: 'text/csv;charset=utf-8',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'Arquivo $name baixado.'
              : 'O navegador não iniciou o download de $name.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final attention = _attention;
    return AdminFrame(
      key: const Key('admin-fiscal'),
      title: 'Fiscal',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Intro(),
          const SizedBox(height: 18),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: Color(0xFF8C2F2F))),
          if (attention == null && _error == null)
            const Text('Lendo o cadastro fiscal…')
          else if (attention != null) ...[
            _AlertBlock(board: attention),
            const SizedBox(height: 28),
            _ReportBlock(
              year: _year,
              month: _month,
              venueId: _venueId,
              venues: _venues,
              report: _report,
              busy: _busyReport,
              onYear: (value) {
                setState(() => _year = value);
                _loadReport();
              },
              onMonth: (value) {
                setState(() => _month = value);
                _loadReport();
              },
              onVenue: (value) {
                setState(() => _venueId = value);
                _loadReport();
              },
              onExport: _report == null || _report!.rows.isEmpty
                  ? null
                  : _export,
            ),
          ],
        ],
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fiscalInk,
        borderRadius: BorderRadius.circular(24),
      ),
      child: const Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'REFORMA TRIBUTÁRIA',
              style: TextStyle(
                color: fiscalClay,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'O que a plataforma precisa enxergar',
              style: TextStyle(
                color: Colors.white,
                fontSize: 26,
                fontWeight: FontWeight.w600,
                height: 1.15,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Casas sem regime, sem CNPJ ou sem dados para a nota do serviço. E as operações pagas que ainda não têm NFS-e de serviço registrada. O informe mensal prepara a obrigação de informar.',
              style: TextStyle(color: fiscalPaper, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlertBlock extends StatelessWidget {
  const _AlertBlock({required this.board});

  final FiscalAttentionBoard board;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Casas para completar',
                key: Key('admin-fiscal-casas'),
                style: TextStyle(
                  color: adminTeal,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _Count(value: board.houses.length),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Entra quem está em CPF ou ainda não informou o regime, e quem não tem CNPJ nem dados fiscais.',
          style: TextStyle(height: 1.35),
        ),
        const SizedBox(height: 12),
        if (board.houses.isEmpty)
          const Text('Nenhuma casa nessa situação.')
        else
          for (final house in board.houses) ...[
            _HouseCard(house: house),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 8),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Pagas sem NFS-e de serviço',
                key: Key('admin-fiscal-operacoes'),
                style: TextStyle(
                  color: adminTeal,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _Count(value: board.operationCount),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          board.operationCount == 0
              ? 'Toda cobrança paga tem nota de serviço autorizada ou simulada.'
              : 'Autorizada ou simulada conta como registrada. Agendada, com erro ou sem emissão não.',
          style: const TextStyle(height: 1.35),
        ),
        const SizedBox(height: 12),
        if (board.operations.isEmpty && board.operationCount > 0)
          Text('${board.operationCount} operações. A lista mostra as mais recentes.')
        else
          for (final operation in board.operations) ...[
            _OperationCard(operation: operation),
            const SizedBox(height: 8),
          ],
        if (board.operationCount > board.operations.length)
          Text(
            'Mostrando ${board.operations.length} de ${board.operationCount}.',
          ),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.value});

  final int value;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: value == 0 ? adminTeal : fiscalClay,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          '$value',
          style: TextStyle(
            color: value == 0 ? Colors.white : fiscalInk,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _HouseCard extends StatelessWidget {
  const _HouseCard({required this.house});

  final FiscalAttentionHouse house;

  @override
  Widget build(BuildContext context) {
    final reasons = house.reasons.map(fiscalAttentionLabel).join(' · ');
    final note = house.emitsFullOperationInvoice
        ? 'Declarou nota pelo valor total.'
        : 'Não declarou nota pelo valor total.';
    return Container(
      key: Key('admin-fiscal-casa-${house.venueId}'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE7E0D8)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 6,
              decoration: const BoxDecoration(
                color: fiscalClay,
                borderRadius: BorderRadius.horizontal(left: Radius.circular(16)),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      house.name,
                      style: const TextStyle(
                        color: fiscalInk,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${house.documentKind.toUpperCase()} final ${house.documentLast4}'
                      ' · ${taxRegimeLabel(house.regime)}',
                    ),
                    Text(reasons, style: const TextStyle(color: Color(0xFF6B3A1F))),
                    Text(note, style: const TextStyle(color: Color(0xFF4E4A45))),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OperationCard extends StatelessWidget {
  const _OperationCard({required this.operation});

  final UninvoicedOperation operation;

  @override
  Widget build(BuildContext context) {
    final status = _serviceStatusLabel(operation.serviceStatus);
    return Text(
      '${operation.venueName} · ${csvDate(operation.paidOn)} · '
      '${reais(operation.totalCents)} · '
      '${paymentMethodLabel(operation.billingType)} · $status',
      key: Key('admin-fiscal-op-${operation.chargeId}'),
    );
  }
}

String _serviceStatusLabel(String status) {
  return switch (status) {
    '' => 'Nota de serviço não gerada',
    'sem_emissao' => 'Sem emissão',
    'error' => 'Emissão com erro',
    'scheduled' => 'Agendada, ainda sem registro',
    'processing' => 'Em processamento',
    'canceled' => 'Cancelada',
    _ => status,
  };
}

class _ReportBlock extends StatelessWidget {
  const _ReportBlock({
    required this.year,
    required this.month,
    required this.venueId,
    required this.venues,
    required this.report,
    required this.busy,
    required this.onYear,
    required this.onMonth,
    required this.onVenue,
    required this.onExport,
  });

  final int year;
  final int month;
  final String? venueId;
  final List<VenueRow> venues;
  final IntermediationReport? report;
  final bool busy;
  final ValueChanged<int> onYear;
  final ValueChanged<int> onMonth;
  final ValueChanged<String?> onVenue;
  final VoidCallback? onExport;

  @override
  Widget build(BuildContext context) {
    final years = <int>{
      for (var value = year - 2; value <= year + 1; value++) value,
      2026,
      year,
    }.toList()..sort();
    return Column(
      key: const Key('admin-informe'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Informe mensal',
          style: TextStyle(
            color: adminTeal,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Operações pagas no mês, por casa. O valor total é o da operação: o bruto, quando a cobrança guardou, senão o que foi pago. Comissão e repasse saem do livro. Sem lançamento, a conta usa a taxa fotografada na cobrança. O padrão da plataforma é 25%.',
          style: TextStyle(height: 1.4),
        ),
        const SizedBox(height: 8),
        const Text(
          intermediationLayoutNotice,
          key: Key('admin-informe-leiaute'),
          style: TextStyle(color: fiscalInk, height: 1.4, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _Drop<int>(
              fieldKey: const Key('admin-informe-mes'),
              label: 'Mês',
              value: month,
              items: [
                for (var index = 0; index < _months.length; index++)
                  DropdownMenuItem(value: index + 1, child: Text(_months[index])),
              ],
              onChanged: onMonth,
            ),
            _Drop<int>(
              fieldKey: const Key('admin-informe-ano'),
              label: 'Ano',
              value: year,
              items: [
                for (final value in years)
                  DropdownMenuItem(value: value, child: Text('$value')),
              ],
              onChanged: onYear,
            ),
            _Drop<String?>(
              fieldKey: const Key('admin-informe-casa'),
              label: 'Casa',
              value: venueId,
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Todas'),
                ),
                for (final house in venues)
                  DropdownMenuItem(value: house.id, child: Text(house.name)),
              ],
              onChanged: onVenue,
            ),
            FilledButton(
              key: const Key('admin-informe-csv'),
              style: FilledButton.styleFrom(
                backgroundColor: adminTeal,
                foregroundColor: Colors.white,
              ),
              onPressed: onExport,
              child: const Text('Baixar CSV'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (busy) const Text('Atualizando o mês…'),
        if (report == null)
          const SizedBox.shrink()
        else if (report!.rows.isEmpty)
          const Text('Nenhuma operação paga neste mês.')
        else ...[
          Text(
            report!.truncated
                ? '${report!.rows.length} de ${report!.count} operações nesta tela. O CSV baixa o mês inteiro.'
                : '${report!.count} operações.',
          ),
          if (report!.rows.any((row) => row.commissionSource == 'snapshot'))
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Onde o livro não tem comissão, o valor usou a taxa da cobrança.',
              ),
            ),
          const SizedBox(height: 10),
          for (var index = 0; index < report!.rows.length; index++)
            _ReportRow(index: index, row: report!.rows[index]),
        ],
      ],
    );
  }
}

class _Drop<T> extends StatelessWidget {
  const _Drop({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final Key fieldKey;
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: fieldKey,
      width: 220,
      child: DropdownButtonFormField<T>(
        key: ValueKey('$label-$value'),
        initialValue: value,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: fiscalPaper,
          border: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
            borderSide: BorderSide.none,
          ),
        ),
        items: items,
        onChanged: (next) {
          if (next != null || null is T) onChanged(next as T);
        },
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({required this.index, required this.row});

  final int index;
  final IntermediationOperation row;

  @override
  Widget build(BuildContext context) {
    final document = formatTaxDocument(row.documentKind, row.documentNumber);
    return Container(
      key: Key('admin-informe-linha-$index'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: fiscalPaper,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            row.venueName,
            style: const TextStyle(
              color: fiscalInk,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$document · ${csvDate(row.paidAt)} · '
            '${paymentMethodLabel(row.billingType)}',
          ),
          Text(
            'Total ${reais(row.totalCents)} · '
            'comissão ${reais(row.commissionCents)} · '
            'repassado ${reais(row.transferredCents)}',
          ),
        ],
      ),
    );
  }
}

/// Regime da casa, só leitura, na ficha do Admin.
class AdminVenueTaxCard extends StatelessWidget {
  const AdminVenueTaxCard({
    super.key,
    required this.registration,
    required this.failed,
  });

  final VenueTaxRegistration? registration;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final tax = registration;
    final body = failed || tax == null
        ? 'Não deu para ler o regime fiscal.'
        : '${taxRegimeLabel(tax.regime)}. '
              '${tax.emitsFullOperationInvoice ? 'Emite a nota pelo valor total da operação.' : 'Não declarou nota pelo valor total.'}';
    return Container(
      key: const Key('admin-casa-regime'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: fiscalPaper,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Regime fiscal',
            style: TextStyle(
              color: adminTeal,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(body, style: const TextStyle(color: fiscalInk, height: 1.35)),
        ],
      ),
    );
  }
}
