import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/data/network_unit_client.dart';
import 'package:scapematch_parceiro/features/partner/domain/network_unit.dart';
import 'package:scapematch_parceiro/features/partner/domain/document_digits.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_draft.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_existing_venue.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Depois da primeira reivindicação, oferece as outras unidades da rede.
class PartnerNetworkOfferGate extends ConsumerStatefulWidget {
  const PartnerNetworkOfferGate({
    super.key,
    required this.venueId,
    required this.child,
  });

  final String venueId;
  final Widget child;

  @override
  ConsumerState<PartnerNetworkOfferGate> createState() =>
      _PartnerNetworkOfferGateState();
}

class _PartnerNetworkOfferGateState
    extends ConsumerState<PartnerNetworkOfferGate> {
  List<NetworkUnitOffer>? _units;
  var _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PartnerNetworkOfferGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.venueId != widget.venueId) {
      _load();
    }
  }

  Future<void> _load() async {
    if (!scapeUsesLiveBackend) {
      setState(() {
        _units = const [];
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final units = await ref
          .read(networkUnitClientProvider)
          .list(widget.venueId);
      if (!mounted) return;
      setState(() {
        _units = units;
        _loading = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _units = const [];
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dismissed = ref.watch(networkOfferDismissedProvider);
    final confirmed = ref.watch(networkOfferConfirmedProvider);
    if (confirmed) {
      return _NetworkAdoptedNotice(
        onContinue: () {
          ref.read(networkOfferConfirmedProvider.notifier).clear();
        },
      );
    }
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final units = [
      for (final unit in _units ?? const <NetworkUnitOffer>[])
        if (!dismissed.contains('*') && !dismissed.contains(unit.venueId)) unit,
    ];
    if (units.isEmpty) {
      return widget.child;
    }
    return PartnerNetworkUnitsScreen(
      sourceVenueId: widget.venueId,
      units: units,
      onDone: () async {
        ref
            .read(networkOfferDismissedProvider.notifier)
            .dismissIds(units.map((unit) => unit.venueId));
        ref.read(networkOfferConfirmedProvider.notifier).show();
        await ref.read(partnerSessionProvider.notifier).reload();
      },
      onSkip: () {
        ref
            .read(networkOfferDismissedProvider.notifier)
            .dismissIds(units.map((unit) => unit.venueId));
      },
    );
  }
}

class PartnerNetworkUnitsScreen extends ConsumerStatefulWidget {
  const PartnerNetworkUnitsScreen({
    super.key,
    required this.sourceVenueId,
    required this.units,
    required this.onDone,
    required this.onSkip,
  });

  final String sourceVenueId;
  final List<NetworkUnitOffer> units;
  final Future<void> Function() onDone;
  final VoidCallback onSkip;

  @override
  ConsumerState<PartnerNetworkUnitsScreen> createState() =>
      _PartnerNetworkUnitsScreenState();
}

class _PartnerNetworkUnitsScreenState
    extends ConsumerState<PartnerNetworkUnitsScreen> {
  late final Map<String, bool> _selected;
  late final Map<String, TextEditingController> _cep;
  late final Map<String, TextEditingController> _phone;
  late final Map<String, TextEditingController> _street;
  late final Map<String, TextEditingController> _number;
  late final Map<String, TextEditingController> _document;
  late final Map<String, TextEditingController> _income;
  late final Map<String, bool> _ownDocument;
  String? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _selected = {for (final unit in widget.units) unit.venueId: true};
    _cep = {
      for (final unit in widget.units)
        unit.venueId: TextEditingController(text: unit.postalCode),
    };
    _phone = {
      for (final unit in widget.units)
        unit.venueId: TextEditingController(text: unit.phone),
    };
    _street = {
      for (final unit in widget.units)
        unit.venueId: TextEditingController(text: unit.streetAddress),
    };
    _number = {
      for (final unit in widget.units)
        unit.venueId: TextEditingController(text: unit.addressNumber),
    };
    _document = {
      for (final unit in widget.units)
        unit.venueId: TextEditingController(text: unit.documentNumber),
    };
    _income = {
      for (final unit in widget.units)
        unit.venueId: TextEditingController(text: unit.incomeValue),
    };
    _ownDocument = {
      for (final unit in widget.units)
        unit.venueId: unit.documentNumber.isNotEmpty,
    };
  }

  @override
  void dispose() {
    for (final controller in [
      ..._cep.values,
      ..._phone.values,
      ..._street.values,
      ..._number.values,
      ..._document.values,
      ..._income.values,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _confirm() async {
    final chosen = [
      for (final unit in widget.units)
        if (_selected[unit.venueId] == true) unit,
    ];
    if (chosen.isEmpty) {
      widget.onSkip();
      return;
    }
    for (final unit in chosen) {
      if (unit.needsPostalCode &&
          VenueDraft.digits(_cep[unit.venueId]!.text).length != 8) {
        setState(() => _error = PartnerMessages.networkNeedCep(unit.name));
        return;
      }
      final phone = VenueDraft.digits(_phone[unit.venueId]!.text);
      if (unit.needsPhone && (phone.length < 10 || phone.length > 13)) {
        setState(() => _error = PartnerMessages.networkNeedPhone(unit.name));
        return;
      }
      if (unit.needsAddress && _street[unit.venueId]!.text.trim().length < 2) {
        setState(() => _error = PartnerMessages.networkNeedAddress(unit.name));
        return;
      }
      if (_ownDocument[unit.venueId] == true) {
        final document = VenueDraft.digits(_document[unit.venueId]!.text);
        final kind = document.length == 11 ? 'cpf' : 'cnpj';
        if ((document.length != 11 && document.length != 14) ||
            !documentCheckDigitsOk(kind, document)) {
          setState(
            () => _error = PartnerMessages.networkNeedDocument(unit.name),
          );
          return;
        }
        final income = double.tryParse(
          _income[unit.venueId]!.text.trim().replaceAll(',', '.'),
        );
        if (income == null || income <= 0) {
          setState(() => _error = PartnerMessages.networkNeedIncome(unit.name));
          return;
        }
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(networkUnitClientProvider)
          .adopt(
            sourceVenueId: widget.sourceVenueId,
            units: [
              for (final unit in chosen)
                {
                  'venue_id': unit.venueId,
                  'postal_code': _cep[unit.venueId]!.text,
                  'phone': _phone[unit.venueId]!.text,
                  'street_address': _street[unit.venueId]!.text,
                  'address_number': _number[unit.venueId]!.text,
                  'document_mode': _ownDocument[unit.venueId] == true
                      ? 'own'
                      : 'headquarters',
                  if (_ownDocument[unit.venueId] == true) ...{
                    'document_number': _document[unit.venueId]!.text,
                    'document_kind':
                        VenueDraft.digits(_document[unit.venueId]!.text)
                                .length ==
                            11
                        ? 'cpf'
                        : 'cnpj',
                    'income_value': _income[unit.venueId]!.text
                        .trim()
                        .replaceAll(',', '.'),
                    'company_type': unit.headquartersCompanyType,
                  },
                },
            ],
          );
      if (!mounted) return;
      await widget.onDone();
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = networkUnitFailureText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: PartnerKeys.partnerNetworkOffer,
      backgroundColor: housePaper,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
                children: [
                  const Text(
                    PartnerMessages.networkOfferTitle,
                    key: PartnerKeys.partnerNetworkTitle,
                    style: TextStyle(
                      color: houseInk,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    PartnerMessages.networkOfferBody,
                    style: TextStyle(
                      color: houseInk,
                      height: 1.45,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (final unit in widget.units) ...[
                    _UnitTile(
                      unit: unit,
                      selected: _selected[unit.venueId] == true,
                      cep: _cep[unit.venueId]!,
                      phone: _phone[unit.venueId]!,
                      street: _street[unit.venueId]!,
                      number: _number[unit.venueId]!,
                      document: _document[unit.venueId]!,
                      income: _income[unit.venueId]!,
                      ownDocument: _ownDocument[unit.venueId] == true,
                      enabled: !_busy,
                      onChanged: (value) {
                        setState(() => _selected[unit.venueId] = value);
                      },
                      onOwnDocument: (value) {
                        setState(() => _ownDocument[unit.venueId] = value);
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (_error != null) ...[
                    Text(
                      _error!,
                      key: PartnerKeys.partnerNetworkError,
                      style: const TextStyle(color: Color(0xFF9B2C2C)),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    key: PartnerKeys.partnerNetworkConfirm,
                    onPressed: _busy ? null : _confirm,
                    style: FilledButton.styleFrom(
                      backgroundColor: houseTeal,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: Text(
                      _busy
                          ? PartnerMessages.networkSaving
                          : PartnerMessages.networkConfirm,
                    ),
                  ),
                  TextButton(
                    key: PartnerKeys.partnerNetworkSkip,
                    onPressed: _busy ? null : widget.onSkip,
                    child: const Text(PartnerMessages.networkSkip),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnitTile extends StatelessWidget {
  const _UnitTile({
    required this.unit,
    required this.selected,
    required this.cep,
    required this.phone,
    required this.street,
    required this.number,
    required this.document,
    required this.income,
    required this.ownDocument,
    required this.enabled,
    required this.onChanged,
    required this.onOwnDocument,
  });

  final NetworkUnitOffer unit;
  final bool selected;
  final TextEditingController cep;
  final TextEditingController phone;
  final TextEditingController street;
  final TextEditingController number;
  final TextEditingController document;
  final TextEditingController income;
  final bool ownDocument;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  final ValueChanged<bool> onOwnDocument;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CheckboxListTile(
              key: PartnerKeys.partnerNetworkUnit(unit.venueId),
              value: selected,
              onChanged: enabled ? (value) => onChanged(value ?? false) : null,
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              visualDensity: VisualDensity.compact,
              title: Text(
                unit.name,
                style: const TextStyle(
                  color: houseInk,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(unit.locationLabel),
            ),
            if (selected && unit.needsPostalCode)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 4, 8),
                child: TextField(
                  key: PartnerKeys.partnerNetworkCep(unit.venueId),
                  controller: cep,
                  enabled: enabled,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: PartnerMessages.networkCepLabel,
                  ),
                ),
              ),
            if (selected && unit.needsPhone)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
                child: TextField(
                  key: PartnerKeys.partnerNetworkPhone(unit.venueId),
                  controller: phone,
                  enabled: enabled,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: PartnerMessages.networkPhoneLabel,
                  ),
                ),
              ),
            if (selected && unit.needsAddress) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
                child: TextField(
                  key: PartnerKeys.partnerNetworkStreet(unit.venueId),
                  controller: street,
                  enabled: enabled,
                  decoration: const InputDecoration(
                    labelText: PartnerMessages.networkStreetLabel,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
                child: TextField(
                  controller: number,
                  enabled: enabled,
                  decoration: const InputDecoration(
                    labelText: PartnerMessages.networkNumberLabel,
                  ),
                ),
              ),
            ],
            if (selected) ...[
              SwitchListTile(
                key: PartnerKeys.partnerNetworkDocumentMode(unit.venueId),
                contentPadding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
                dense: true,
                value: ownDocument,
                onChanged: enabled ? onOwnDocument : null,
                title: const Text(PartnerMessages.networkDocumentOwn),
                subtitle: Text(
                  ownDocument
                      ? PartnerMessages.networkDocumentOwn
                      : PartnerMessages.networkDocumentHeadquarters,
                ),
              ),
              if (ownDocument) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
                  child: TextField(
                    key: PartnerKeys.partnerNetworkDocument(unit.venueId),
                    controller: document,
                    enabled: enabled,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: PartnerMessages.networkDocumentLabel,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 4, 0),
                  child: TextField(
                    controller: income,
                    enabled: enabled,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: PartnerMessages.networkIncomeLabel,
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _NetworkAdoptedNotice extends StatelessWidget {
  const _NetworkAdoptedNotice({required this.onContinue});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: PartnerKeys.partnerNetworkSuccess,
      backgroundColor: housePaper,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 36, 24, 32),
          children: [
            const Text(
              PartnerMessages.networkAdoptedTitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: houseInk,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              PartnerMessages.networkAdoptedBody,
              textAlign: TextAlign.center,
              style: TextStyle(color: houseInk, height: 1.45, fontSize: 16),
            ),
            const SizedBox(height: 24),
            FilledButton(
              key: PartnerKeys.partnerNetworkContinue,
              onPressed: onContinue,
              style: FilledButton.styleFrom(
                backgroundColor: houseTeal,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(PartnerMessages.houseContinue),
            ),
          ],
        ),
      ),
    );
  }
}
