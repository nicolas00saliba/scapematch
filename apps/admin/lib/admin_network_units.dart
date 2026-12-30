import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_admin/admin_api.dart';
import 'package:scapematch_admin/admin_confirm.dart';
import 'package:scapematch_admin/admin_errors.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminNetworkUnit {
  const AdminNetworkUnit({
    required this.venueId,
    required this.name,
    required this.cityName,
    required this.needsPostalCode,
    required this.needsPhone,
  });

  final String venueId;
  final String name;
  final String cityName;
  final bool needsPostalCode;
  final bool needsPhone;

  String get label => cityName.isEmpty ? name : '$name · $cityName';
}

abstract class AdminNetworkUnitsApi {
  Future<List<AdminNetworkUnit>> list(String venueId);
  Future<void> adopt(String sourceVenueId, List<Map<String, String>> units);
}

class SupabaseAdminNetworkUnitsApi implements AdminNetworkUnitsApi {
  SupabaseAdminNetworkUnitsApi(this.client);

  final SupabaseClient client;

  @override
  Future<List<AdminNetworkUnit>> list(String venueId) async {
    final raw = await client.rpc(
      'list_unclaimed_network_units',
      params: {'p_venue_id': venueId},
    );
    if (raw is! List) return const [];
    return [
      for (final row in raw)
        if (row is Map && row['venue_id'] is String)
          AdminNetworkUnit(
            venueId: row['venue_id'] as String,
            name: '${row['venue_name'] ?? ''}',
            cityName: '${row['city_name'] ?? ''}',
            needsPostalCode: row['needs_postal_code'] == true,
            needsPhone: row['needs_phone'] == true,
          ),
    ];
  }

  @override
  Future<void> adopt(
    String sourceVenueId,
    List<Map<String, String>> units,
  ) async {
    try {
      await client.rpc(
        'adopt_network_units',
        params: {'p_source_venue_id': sourceVenueId, 'p_units': units},
      );
    } on PostgrestException catch (error) {
      throw AdminRejected(error.message);
    }
  }
}

final adminNetworkUnitsApiProvider = Provider<AdminNetworkUnitsApi>((ref) {
  if (!scapeUsesLiveBackend) {
    throw StateError('O Admin real ainda não ligou o Supabase.');
  }
  return SupabaseAdminNetworkUnitsApi(scapeSupabase);
});

/// Junta unidades pré-cadastradas da mesma rede na conta desta casa.
class AdminNetworkUnitsCard extends ConsumerStatefulWidget {
  const AdminNetworkUnitsCard({
    super.key,
    required this.venueId,
    this.onChanged,
  });

  final String venueId;
  final VoidCallback? onChanged;

  @override
  ConsumerState<AdminNetworkUnitsCard> createState() =>
      _AdminNetworkUnitsCardState();
}

class _AdminNetworkUnitsCardState extends ConsumerState<AdminNetworkUnitsCard> {
  List<AdminNetworkUnit>? _units;
  final _selected = <String, bool>{};
  final _cep = <String, TextEditingController>{};
  final _phone = <String, TextEditingController>{};
  String? _message;
  var _error = false;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in _cep.values) {
      controller.dispose();
    }
    for (final controller in _phone.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final units = await ref
          .read(adminNetworkUnitsApiProvider)
          .list(widget.venueId);
      if (!mounted) return;
      for (final controller in _cep.values) {
        controller.dispose();
      }
      for (final controller in _phone.values) {
        controller.dispose();
      }
      _cep
        ..clear()
        ..addEntries([
          for (final unit in units)
            MapEntry(unit.venueId, TextEditingController()),
        ]);
      _phone
        ..clear()
        ..addEntries([
          for (final unit in units)
            MapEntry(unit.venueId, TextEditingController()),
        ]);
      setState(() {
        _units = units;
        _selected
          ..clear()
          ..addEntries([
            for (final unit in units) MapEntry(unit.venueId, true),
          ]);
      });
    } on Object {
      if (!mounted) return;
      setState(() => _units = const []);
    }
  }

  Future<void> _join() async {
    final units = _units ?? const <AdminNetworkUnit>[];
    final chosen = [
      for (final unit in units)
        if (_selected[unit.venueId] == true) unit,
    ];
    if (chosen.isEmpty) return;
    for (final unit in chosen) {
      final cep = (_cep[unit.venueId]?.text ?? '').replaceAll(
        RegExp(r'[^0-9]'),
        '',
      );
      final phone = (_phone[unit.venueId]?.text ?? '').replaceAll(
        RegExp(r'[^0-9]'),
        '',
      );
      if (unit.needsPostalCode && cep.length != 8) {
        setState(() {
          _message = 'Informe o CEP de ${unit.name}.';
          _error = true;
        });
        return;
      }
      if (unit.needsPhone && (phone.length < 10 || phone.length > 13)) {
        setState(() {
          _message = 'Informe o telefone de ${unit.name}.';
          _error = true;
        });
        return;
      }
    }
    final ok = await confirmTyped(
      context,
      title: 'Juntar unidades da rede?',
      body: 'As unidades marcadas passam para o mesmo login desta casa. Sem CNPJ próprio no pedido, documento, renda e tipo de empresa vêm desta unidade. CEP, telefone e endereço continuam os de cada ficha. A conta PagBank da casa passa a receber pelas unidades adotadas.\n\nDigite JUNTAR para confirmar.',
      word: 'JUNTAR',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref.read(adminNetworkUnitsApiProvider).adopt(widget.venueId, [
        for (final unit in chosen)
          {
            'venue_id': unit.venueId,
            'postal_code': _cep[unit.venueId]?.text ?? '',
            'phone': _phone[unit.venueId]?.text ?? '',
          },
      ]);
      await _load();
      if (!mounted) return;
      setState(() {
        _message = 'Unidades da rede juntadas nesta conta.';
        _error = false;
      });
      widget.onChanged?.call();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _message = adminErrorText(error);
        _error = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final units = _units;
    final theme = Theme.of(context);
    if (units == null || units.isEmpty) {
      if (_message == null) return const SizedBox.shrink();
      return Card(
        key: const Key('admin-rede-unidades'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            _message!,
            key: const Key('admin-rede-aviso'),
            style: TextStyle(color: _error ? theme.colorScheme.error : null),
          ),
        ),
      );
    }
    return Card(
      key: const Key('admin-rede-unidades'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Unidades da mesma rede', style: theme.textTheme.titleMedium),
            const Text(
              'Estas fichas foram pré-cadastradas na mesma rede e ainda não têm dono. Juntar coloca todas no login desta casa.',
            ),
            for (final unit in units) ...[
              CheckboxListTile(
                key: Key('admin-rede-${unit.venueId}'),
                value: _selected[unit.venueId] == true,
                onChanged: _busy
                    ? null
                    : (value) {
                        setState(
                          () => _selected[unit.venueId] = value ?? false,
                        );
                      },
                title: Text(unit.label),
              ),
              if (_selected[unit.venueId] == true && unit.needsPostalCode)
                TextField(
                  key: Key('admin-rede-cep-${unit.venueId}'),
                  controller: _cep[unit.venueId],
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'CEP da unidade',
                  ),
                ),
              if (_selected[unit.venueId] == true && unit.needsPhone)
                TextField(
                  key: Key('admin-rede-phone-${unit.venueId}'),
                  controller: _phone[unit.venueId],
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Telefone da unidade',
                  ),
                ),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton(
                key: const Key('admin-juntar-rede'),
                onPressed: _busy ? null : _join,
                child: const Text('Juntar unidades da rede'),
              ),
            ),
            if (_message != null)
              Text(
                _message!,
                key: const Key('admin-rede-aviso'),
                style: TextStyle(
                  color: _error ? theme.colorScheme.error : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
