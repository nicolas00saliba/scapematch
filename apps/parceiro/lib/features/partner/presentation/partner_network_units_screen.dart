import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/data/network_unit_client.dart';
import 'package:scapematch_parceiro/features/partner/domain/network_unit.dart';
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
    final units = _units ?? const <NetworkUnitOffer>[];
    if (units.isEmpty || dismissed) {
      return widget.child;
    }
    return PartnerNetworkUnitsScreen(
      sourceVenueId: widget.venueId,
      units: units,
      onDone: () async {
        ref.read(networkOfferDismissedProvider.notifier).dismiss();
        ref.read(networkOfferConfirmedProvider.notifier).show();
        await ref.read(partnerSessionProvider.notifier).reload();
      },
      onSkip: () {
        ref.read(networkOfferDismissedProvider.notifier).dismiss();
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
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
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
              style: TextStyle(color: houseInk, height: 1.45, fontSize: 16),
            ),
            const SizedBox(height: 20),
            for (final unit in widget.units) ...[
              _UnitTile(
                unit: unit,
                selected: _selected[unit.venueId] == true,
                cep: _cep[unit.venueId]!,
                phone: _phone[unit.venueId]!,
                enabled: !_busy,
                onChanged: (value) {
                  setState(() => _selected[unit.venueId] = value);
                },
              ),
              const SizedBox(height: 12),
            ],
            if (_error != null) ...[
              Text(
                _error!,
                key: PartnerKeys.partnerNetworkError,
                style: const TextStyle(color: Color(0xFF9B2C2C)),
              ),
              const SizedBox(height: 12),
            ],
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
            const SizedBox(height: 8),
            TextButton(
              key: PartnerKeys.partnerNetworkSkip,
              onPressed: _busy ? null : widget.onSkip,
              child: const Text(PartnerMessages.networkSkip),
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
    required this.enabled,
    required this.onChanged,
  });

  final NetworkUnitOffer unit;
  final bool selected;
  final TextEditingController cep;
  final TextEditingController phone;
  final bool enabled;
  final ValueChanged<bool> onChanged;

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
