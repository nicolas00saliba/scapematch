import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/data/venue_adoption_client.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_adoption.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_catalog.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_draft.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_existing_venue.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_venue_screen.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Primeira tela do cadastro, depois que a conta existe.
///
/// A lista das casas já cadastradas fica na frente. Cadastrar uma nova
/// é o caminho de baixo.
class PartnerHouseStart extends ConsumerStatefulWidget {
  const PartnerHouseStart({super.key});

  @override
  ConsumerState<PartnerHouseStart> createState() => _PartnerHouseStartState();
}

class _PartnerHouseStartState extends ConsumerState<PartnerHouseStart> {
  final _query = TextEditingController();
  final _neighborhood = TextEditingController();
  final _street = TextEditingController();
  final _number = TextEditingController();
  final _cep = TextEditingController();
  final _phone = TextEditingController();
  final _document = TextEditingController();
  final _income = TextEditingController();
  final _code = TextEditingController();
  CatalogHouse? _selected;
  VenueDraft? _draft;
  AdoptCodeChallenge? _challenge;
  AdoptionResult? _done;
  List<CatalogHouse>? _remote;
  String? _error;
  var _loading = false;
  var _busy = false;
  var _accepted = false;
  var _kind = 'cnpj';
  var _generation = 0;

  @override
  void initState() {
    super.initState();
    if (scapeUsesLiveBackend) {
      _loading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load(''));
    }
  }

  @override
  void dispose() {
    _query.dispose();
    _neighborhood.dispose();
    _street.dispose();
    _number.dispose();
    _cep.dispose();
    _phone.dispose();
    _document.dispose();
    _income.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _load(String query) async {
    final generation = ++_generation;
    setState(() {
      _loading = _remote == null;
      _error = null;
    });
    try {
      final houses = await ref.read(partnerHouseLoaderProvider)(query);
      if (!mounted || generation != _generation) return;
      setState(() {
        _remote = houses;
        _loading = false;
      });
    } on Object {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = PartnerMessages.houseListError;
      });
    }
  }

  List<CatalogHouse> _catalog() {
    if (scapeUsesLiveBackend) return _remote ?? const [];
    return ref.read(partnerHouseCatalogProvider);
  }

  Future<void> _ok() async {
    final house = _selected;
    if (house == null) return;
    final draft = VenueDraft(
      name: house.name,
      cityId: house.cityId,
      neighborhood: _neighborhood.text,
      street: _street.text,
      number: _number.text,
      postalCode: _cep.text,
      phone: _phone.text,
      documentKind: _kind,
      documentNumber: _document.text,
      category: 'escape-room',
      incomeReais: _income.text,
    );
    if (!_accepted) {
      setState(() => _error = PartnerMessages.houseTermsMissing);
      return;
    }
    final invalid = draft.validate();
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    if (house.ownedByOther) {
      await _finish(draft, house.id, code: null);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _draft = draft;
    });
    try {
      final challenge = await _sendCode(draft, house.id);
      if (!mounted) return;
      if (challenge.sentToAdmin) {
        setState(() {
          _busy = false;
          _done = AdoptionResult(
            outcome: 'admin',
            venueId: house.id,
            name: house.name,
            place: house.place,
            status: house.status,
            pendingAdmin: true,
          );
        });
        return;
      }
      if (challenge.waiting) {
        setState(() {
          _busy = false;
          _error = PartnerMessages.claimRate;
        });
        return;
      }
      setState(() {
        _busy = false;
        _challenge = challenge;
        _code.clear();
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = adoptionFailureText(error);
      });
    }
  }

  Future<void> _finish(VenueDraft draft, String venueId, {String? code}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(venueAdoptionProvider)
          .adopt(draft: draft, venueId: venueId, code: code);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _done = result;
        _challenge = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = adoptionFailureText(error);
      });
    }
  }

  Future<void> _confirmCode() async {
    final draft = _draft;
    final house = _selected;
    if (draft == null || house == null) return;
    await _finish(draft, house.id, code: _code.text);
  }

  Future<void> _resend() async {
    final house = _selected;
    if (house == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final challenge = await _sendCode(_draft, house.id);
      if (!mounted) return;
      if (challenge.sentToAdmin) {
        setState(() {
          _busy = false;
          _challenge = null;
          _done = AdoptionResult(
            outcome: 'admin',
            venueId: house.id,
            name: house.name,
            place: house.place,
            status: house.status,
            pendingAdmin: true,
          );
        });
        return;
      }
      setState(() {
        _busy = false;
        _challenge = challenge;
        if (challenge.waiting) _error = PartnerMessages.claimRate;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = adoptionFailureText(error);
      });
    }
  }

  Future<void> _noAccess() async {
    final house = _selected;
    if (house == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _decline(house.id);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _done = result;
        _challenge = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = adoptionFailureText(error);
      });
    }
  }

  Future<AdoptCodeChallenge> _sendCode(VenueDraft? draft, String venueId) {
    return _withDraft(
      draft,
      () => ref.read(venueAdoptionProvider).sendCode(venueId: venueId),
    );
  }

  Future<AdoptionResult> _decline(String venueId) {
    return _withDraft(
      _draft,
      () => ref.read(venueAdoptionProvider).declineEmail(venueId: venueId),
    );
  }

  Future<T> _withDraft<T>(VenueDraft? draft, Future<T> Function() action) async {
    final previous = AdoptionRequest.draft;
    AdoptionRequest.draft = draft ?? previous;
    try {
      return await action();
    } finally {
      AdoptionRequest.draft = previous;
    }
  }

  void _openNewHouse() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (context) => const PartnerVenueScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final done = _done;
    final challenge = _challenge;
    if (challenge != null && challenge.needsCode && done == null) {
      return Scaffold(
        backgroundColor: housePaper,
        appBar: AppBar(
          backgroundColor: housePaper,
          foregroundColor: houseInk,
          elevation: 0,
          title: const Text(PartnerMessages.houseCodeTitle),
        ),
        body: SafeArea(
          top: false,
          child: HouseCodeStep(
            maskedEmail: challenge.maskedEmail,
            code: _code,
            busy: _busy,
            error: _error,
            onConfirm: _confirmCode,
            onResend: _resend,
            onNoAccess: _noAccess,
          ),
        ),
      );
    }
    if (done != null) {
      return Scaffold(
        backgroundColor: housePaper,
        body: SafeArea(
          child: HouseAdoptSuccess(
            result: done,
            onContinue: () async {
              final navigator = Navigator.of(context);
              if (navigator.canPop()) navigator.pop();
              await ref
                  .read(partnerSessionProvider.notifier)
                  .reload(venueId: done.venueId);
            },
          ),
        ),
      );
    }

    final source = scapeUsesLiveBackend
        ? (_remote ?? const <CatalogHouse>[])
        : ref.watch(partnerHouseCatalogProvider);
    final houses = listedHouses(source, _query.text);
    final selected = _selected;
    final countLabel = houses.length == 1
        ? '1 casa nesta lista'
        : '${houses.length} casas nesta lista';
    return Theme(
      data: Theme.of(context).copyWith(
        scaffoldBackgroundColor: housePaper,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          labelStyle: const TextStyle(color: houseInk),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFFD9D1C5)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFFD9D1C5)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: houseTeal, width: 1.6),
          ),
        ),
      ),
      child: Scaffold(
        backgroundColor: housePaper,
        appBar: AppBar(
          backgroundColor: housePaper,
          foregroundColor: houseInk,
          elevation: 0,
          title: const Text(PartnerMessages.houseListTitle),
          actions: [
            TextButton(
              onPressed: () =>
                  ref.read(partnerSessionProvider.notifier).signOut(),
              style: TextButton.styleFrom(foregroundColor: houseInk),
              child: const Text(PartnerMessages.signOut),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            scrollCacheExtent: const ScrollCacheExtent.pixels(8000),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              const Text(
                PartnerMessages.houseListKicker,
                style: TextStyle(
                  color: houseClay,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                PartnerMessages.houseListTitle,
                style: TextStyle(
                  color: houseInk,
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                PartnerMessages.houseListBody,
                style: TextStyle(color: houseInk, height: 1.4, fontSize: 15),
              ),
              const SizedBox(height: 16),
              TextField(
                key: PartnerKeys.catalogSearch,
                controller: _query,
                style: const TextStyle(color: houseInk),
                decoration: const InputDecoration(
                  hintText: PartnerMessages.catalogSearch,
                  prefixIcon: Icon(Icons.search, color: houseTeal),
                ),
                onChanged: (value) {
                  setState(() {
                    if (selected != null &&
                        !listedHouses(
                          _catalog(),
                          value,
                        ).any((house) => house.id == selected.id)) {
                      _selected = null;
                    }
                  });
                  if (scapeUsesLiveBackend) _load(value);
                },
              ),
              const SizedBox(height: 14),
              Text(
                _loading ? PartnerMessages.houseListLoading : countLabel,
                style: const TextStyle(
                  color: houseTeal,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (_error != null && selected == null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: const TextStyle(color: Color(0xFF8C2F39))),
              ],
              const SizedBox(height: 8),
              for (final house in houses)
                _HouseCard(
                  house: house,
                  selected: selected?.id == house.id,
                  onTap: () => setState(() {
                    _selected = house;
                    _error = null;
                    _done = null;
                  }),
                ),
              if (!_loading && houses.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    PartnerMessages.houseListEmpty,
                    style: TextStyle(color: houseInk, height: 1.35),
                  ),
                ),
              if (selected != null) ...[
                const SizedBox(height: 8),
                _ConfirmCard(
                  house: selected,
                  kind: _kind,
                  accepted: _accepted,
                  busy: _busy,
                  error: _error,
                  neighborhood: _neighborhood,
                  street: _street,
                  number: _number,
                  cep: _cep,
                  phone: _phone,
                  document: _document,
                  income: _income,
                  onKind: (value) => setState(() => _kind = value),
                  onAccepted: (value) => setState(() {
                    _accepted = value;
                    _error = null;
                  }),
                  onOk: _busy ? null : _ok,
                ),
              ],
              const SizedBox(height: 22),
              const Divider(color: Color(0xFFD3CBBF), height: 1),
              const SizedBox(height: 16),
              const Text(
                PartnerMessages.houseListNewHint,
                style: TextStyle(color: houseInk, height: 1.35, fontSize: 14),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                key: PartnerKeys.partnerNewHouse,
                onPressed: _openNewHouse,
                style: OutlinedButton.styleFrom(
                  foregroundColor: houseInk,
                  side: const BorderSide(color: houseInk),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(PartnerMessages.houseListNew),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final partnerHouseCatalogProvider = Provider<List<CatalogHouse>>(
  (ref) => partnerCatalogSample,
);

class _HouseCard extends StatelessWidget {
  const _HouseCard({
    required this.house,
    required this.selected,
    required this.onTap,
  });

  final CatalogHouse house;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = house.address.isEmpty
        ? house.place
        : '${house.place} · ${house.address}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: PartnerKeys.catalogHit(house.id),
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected ? houseClay : const Color(0xFFE4DDD2),
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 42,
                    decoration: BoxDecoration(
                      color: selected ? houseClay : houseTeal,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          house.name,
                          style: const TextStyle(
                            color: houseInk,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            color: Color(0xFF4E4943),
                            height: 1.3,
                          ),
                        ),
                        if (house.ownedByOther)
                          const Padding(
                            padding: EdgeInsets.only(top: 4),
                            child: Text(
                              'Já tem dono · o pedido vai ao Admin',
                              style: TextStyle(
                                color: houseClay,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(
                    selected ? Icons.check_circle : Icons.chevron_right,
                    color: selected ? houseClay : houseTeal,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConfirmCard extends StatelessWidget {
  const _ConfirmCard({
    required this.house,
    required this.kind,
    required this.accepted,
    required this.busy,
    required this.error,
    required this.neighborhood,
    required this.street,
    required this.number,
    required this.cep,
    required this.phone,
    required this.document,
    required this.income,
    required this.onKind,
    required this.onAccepted,
    required this.onOk,
  });

  final CatalogHouse house;
  final String kind;
  final bool accepted;
  final bool busy;
  final String? error;
  final TextEditingController neighborhood;
  final TextEditingController street;
  final TextEditingController number;
  final TextEditingController cep;
  final TextEditingController phone;
  final TextEditingController document;
  final TextEditingController income;
  final ValueChanged<String> onKind;
  final ValueChanged<bool> onAccepted;
  final VoidCallback? onOk;

  @override
  Widget build(BuildContext context) {
    final note = house.ownedByOther
        ? PartnerMessages.houseConfirmOther
        : house.status == 'approved'
        ? PartnerMessages.houseConfirmFree
        : PartnerMessages.houseConfirmPending;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              PartnerMessages.houseConfirmTitle,
              style: TextStyle(
                color: houseInk,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${house.name} · ${house.place}',
              style: const TextStyle(
                color: houseTeal,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(note, style: const TextStyle(color: houseInk, height: 1.4)),
            const SizedBox(height: 8),
            const Text(
              PartnerMessages.houseFiscalHint,
              style: TextStyle(color: houseInk, height: 1.35),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: neighborhood,
              decoration: const InputDecoration(labelText: 'Bairro'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: street,
              decoration: const InputDecoration(labelText: 'Rua'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: number,
                    decoration: const InputDecoration(labelText: 'Número'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: cep,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'CEP'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Telefone'),
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'cnpj', label: Text('CNPJ')),
                ButtonSegment(value: 'cpf', label: Text('CPF')),
              ],
              selected: {kind},
              onSelectionChanged: busy ? null : (value) => onKind(value.first),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: document,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: kind == 'cpf' ? 'CPF' : 'CNPJ',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: income,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Renda mensal (R\$)',
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: accepted,
              onChanged: busy ? null : (value) => onAccepted(value ?? false),
              title: const Text(
                PartnerMessages.houseTerms,
                style: TextStyle(color: houseInk, fontSize: 14),
              ),
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  error!,
                  style: const TextStyle(color: Color(0xFF8C2F39)),
                ),
              ),
            FilledButton(
              key: PartnerKeys.partnerHouseOk,
              onPressed: onOk,
              style: FilledButton.styleFrom(
                backgroundColor: houseTeal,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontFamily: 'Roboto',
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: const Text(PartnerMessages.houseOk),
            ),
          ],
        ),
      ),
    );
  }
}
