import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_metrics_gateway.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_metrics.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

class PartnerStatsSection extends StatefulWidget {
  const PartnerStatsSection({super.key, required this.snapshot, this.gateway});

  final PartnerSnapshot snapshot;
  final PartnerMetricsGateway? gateway;

  @override
  State<PartnerStatsSection> createState() => _PartnerStatsSectionState();
}

class _PartnerStatsSectionState extends State<PartnerStatsSection> {
  late final PartnerMetricsGateway _gateway =
      widget.gateway ?? partnerMetricsGatewayFor(widget.snapshot);
  var _days = 30;
  var _loading = true;
  String? _error;
  PartnerMetrics? _metrics;
  List<VenueApiKeyInfo> _keys = const [];
  String? _freshKey;

  DateTime get _to {
    final now = widget.snapshot.now;
    return DateTime(now.year, now.month, now.day);
  }

  DateTime get _from => _to.subtract(Duration(days: _days - 1));

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final metrics = await _gateway.load(
        venueId: widget.snapshot.house.id,
        from: _from,
        to: _to,
      );
      final keys = await _gateway.listKeys(widget.snapshot.house.id);
      if (!mounted) return;
      setState(() {
        _metrics = metrics;
        _keys = keys;
        _loading = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = PartnerMessages.statsLoadError;
      });
    }
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(PartnerMessages.statsCopied)));
  }

  Future<void> _createKey() async {
    try {
      final created = await _gateway.createKey(widget.snapshot.house.id);
      if (!mounted) return;
      setState(() => _freshKey = created.plaintextOnce);
      await _reload();
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(PartnerMessages.statsKeyError)),
      );
    }
  }

  Future<void> _revoke(VenueApiKeyInfo key) async {
    await _gateway.revokeKey(widget.snapshot.house.id, key.id);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _metrics == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _metrics == null) {
      return Center(child: Text(_error!));
    }
    final metrics = _metrics ?? PartnerMetrics.empty(_from, _to);
    final summary = metrics.summary;
    return Material(
      color: Colors.transparent,
      child: PullToRefresh(
        onRefresh: _reload,
        child: ListView(
          key: PartnerKeys.statsScreen,
          physics: pullToRefreshPhysics,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Text(
              PartnerMessages.statsTitle,
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(PartnerMessages.statsIntro),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                for (final days in const [7, 30, 90])
                  ChoiceChip(
                    key: PartnerKeys.statsPeriod(days),
                    label: Text(PartnerMessages.statsPeriod(days)),
                    selected: _days == days,
                    onSelected: (_) {
                      setState(() => _days = days);
                      _reload();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _Kpi(
                  label: PartnerMessages.statsViews,
                  value: '${summary.venueViews}',
                ),
                _Kpi(
                  label: PartnerMessages.statsRoomViews,
                  value: '${summary.roomViews}',
                ),
                _Kpi(
                  label: PartnerMessages.statsNewsClicks,
                  value: '${summary.newsClicks}',
                ),
                _Kpi(
                  label: PartnerMessages.statsBookingClicks,
                  value: '${summary.bookingClicks}',
                ),
                _Kpi(
                  label: PartnerMessages.statsGroups,
                  value: '${summary.groupsCreated}',
                ),
                _Kpi(
                  label: PartnerMessages.statsConfirmed,
                  value: '${summary.confirmedPlayers}',
                ),
                _Kpi(
                  label: PartnerMessages.statsCheckins,
                  value: '${summary.checkins}',
                ),
                _Kpi(
                  label: PartnerMessages.statsConversion,
                  value: _pct(summary.conversionBookingToGroup),
                ),
                _Kpi(
                  label: PartnerMessages.statsRevenue,
                  value: formatPrice(summary.grossCents),
                ),
                _Kpi(
                  label: PartnerMessages.statsCommission,
                  value: formatPrice(summary.commissionCents),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              PartnerMessages.statsFunnel,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            for (final step in metrics.funnel)
              _FunnelRow(step: step, max: metrics.funnel.first.count),
            const SizedBox(height: 24),
            Text(
              PartnerMessages.statsRooms,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            _RoomsTable(rooms: metrics.rooms),
            const SizedBox(height: 24),
            Text(
              PartnerMessages.statsEvents,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            _EventsTable(events: metrics.events),
            const SizedBox(height: 32),
            Text(
              PartnerMessages.statsApiTitle,
              key: PartnerKeys.statsApiSection,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(PartnerMessages.statsApiIntro),
            const SizedBox(height: 12),
            if (partnerMetricsRestUrl != null &&
                partnerMetricsMcpUrl != null) ...[
              _CopyLine(
                label: PartnerMessages.statsRestUrl,
                value: partnerMetricsRestUrl!,
                copyKey: PartnerKeys.statsCopyRest,
                onCopy: _copy,
              ),
              _CopyLine(
                label: PartnerMessages.statsMcpUrl,
                value: partnerMetricsMcpUrl!,
                copyKey: PartnerKeys.statsCopyMcp,
                onCopy: _copy,
              ),
              const SizedBox(height: 8),
              Text(PartnerMessages.statsClaudeHint),
            ] else
              const Text(PartnerMessages.statsApiDemo),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                key: PartnerKeys.statsCreateKey,
                onPressed: _createKey,
                child: const Text(PartnerMessages.statsCreateKey),
              ),
            ),
            if (_freshKey != null) ...[
              const SizedBox(height: 12),
              Card(
                key: PartnerKeys.statsFreshKey,
                child: ListTile(
                  title: const Text(PartnerMessages.statsKeyOnce),
                  subtitle: SelectableText(_freshKey!),
                  trailing: IconButton(
                    key: PartnerKeys.statsCopyKey,
                    tooltip: PartnerMessages.statsCopy,
                    onPressed: () => _copy(_freshKey!),
                    icon: const Icon(Icons.copy),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            if (_keys.isEmpty)
              const Text(PartnerMessages.statsNoKeys)
            else
              for (final key in _keys)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${key.label} · ${key.prefix}'),
                  subtitle: Text(
                    key.revoked
                        ? PartnerMessages.statsKeyRevoked
                        : PartnerMessages.statsKeyActive,
                  ),
                  trailing: key.revoked
                      ? null
                      : TextButton(
                          key: PartnerKeys.statsRevokeKey(key.id),
                          onPressed: () => _revoke(key),
                          child: const Text(PartnerMessages.statsRevoke),
                        ),
                ),
          ],
        ),
      ),
    );
  }
}

String _pct(double value) => '${(value * 100).toStringAsFixed(1)}%';

class _Kpi extends StatelessWidget {
  const _Kpi({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 4),
              Text(
                value,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FunnelRow extends StatelessWidget {
  const _FunnelRow({required this.step, required this.max});

  final PartnerFunnelStep step;
  final int max;

  @override
  Widget build(BuildContext context) {
    final width = max <= 0 ? 0.0 : (step.count / max).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${PartnerMessages.statsFunnelStep(step.step)} · ${step.count}'),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: width == 0 ? 0 : width),
        ],
      ),
    );
  }
}

class _RoomsTable extends StatelessWidget {
  const _RoomsTable({required this.rooms});

  final List<PartnerRoomPerformance> rooms;

  @override
  Widget build(BuildContext context) {
    if (rooms.isEmpty) return const Text(PartnerMessages.statsEmptyPeriod);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text(PartnerMessages.statsColRoom)),
          DataColumn(label: Text(PartnerMessages.statsRoomViews)),
          DataColumn(label: Text(PartnerMessages.statsBookingClicks)),
          DataColumn(label: Text(PartnerMessages.statsGroups)),
          DataColumn(label: Text(PartnerMessages.statsCheckins)),
          DataColumn(label: Text(PartnerMessages.statsConversion)),
        ],
        rows: [
          for (final room in rooms)
            DataRow(
              cells: [
                DataCell(Text(room.name)),
                DataCell(Text('${room.roomViews}')),
                DataCell(Text('${room.bookingClicks}')),
                DataCell(Text('${room.groupsCreated}')),
                DataCell(Text('${room.checkins}')),
                DataCell(Text(_pct(room.conversion))),
              ],
            ),
        ],
      ),
    );
  }
}

class _EventsTable extends StatelessWidget {
  const _EventsTable({required this.events});

  final List<PartnerEventPerformance> events;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const Text(PartnerMessages.statsEmptyPeriod);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columns: const [
          DataColumn(label: Text(PartnerMessages.statsColEvent)),
          DataColumn(label: Text(PartnerMessages.statsColClicks)),
          DataColumn(label: Text(PartnerMessages.statsConversion)),
        ],
        rows: [
          for (final event in events)
            DataRow(
              cells: [
                DataCell(Text(event.title)),
                DataCell(Text('${event.clicks}')),
                DataCell(Text(_pct(event.conversion))),
              ],
            ),
        ],
      ),
    );
  }
}

class _CopyLine extends StatelessWidget {
  const _CopyLine({
    required this.label,
    required this.value,
    required this.copyKey,
    required this.onCopy,
  });

  final String label;
  final String value;
  final Key copyKey;
  final Future<void> Function(String value) onCopy;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: SelectableText(value),
      trailing: IconButton(
        key: copyKey,
        tooltip: PartnerMessages.statsCopy,
        onPressed: () => onCopy(value),
        icon: const Icon(Icons.copy),
      ),
    );
  }
}
