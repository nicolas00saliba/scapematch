import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/data/unit_house_profile_client.dart';
import 'package:scapematch_parceiro/features/partner/domain/document_digits.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_draft.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/features/partner/presentation/company_type_field.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Dados fiscais, endereço e janela de cancelamento da unidade aberta.
class PartnerUnitHouseCard extends ConsumerStatefulWidget {
  const PartnerUnitHouseCard({super.key, required this.venueId});

  final String venueId;

  @override
  ConsumerState<PartnerUnitHouseCard> createState() =>
      _PartnerUnitHouseCardState();
}

class _PartnerUnitHouseCardState extends ConsumerState<PartnerUnitHouseCard> {
  final _cep = TextEditingController();
  final _phone = TextEditingController();
  final _street = TextEditingController();
  final _number = TextEditingController();
  final _document = TextEditingController();
  final _income = TextEditingController();
  final _hours = TextEditingController();
  String _kind = 'cnpj';
  String _companyType = 'LIMITED';
  UnitHouseProfile? _profile;
  String? _error;
  String? _saved;
  var _loading = true;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PartnerUnitHouseCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.venueId != widget.venueId) {
      _load();
    }
  }

  @override
  void dispose() {
    _cep.dispose();
    _phone.dispose();
    _street.dispose();
    _number.dispose();
    _document.dispose();
    _income.dispose();
    _hours.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!scapeUsesLiveBackend) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final profile = await ref
          .read(unitHouseProfileClientProvider)
          .load(widget.venueId);
      if (!mounted) return;
      _apply(profile);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = unitHouseProfileFailureText(error);
      });
    }
  }

  void _apply(UnitHouseProfile? profile) {
    _profile = profile;
    if (profile != null) {
      _cep.text = profile.postalCode;
      _phone.text = profile.phone;
      _street.text = profile.streetAddress;
      _number.text = profile.addressNumber;
      _document.text = profile.documentNumber;
      _income.text = profile.incomeValue;
      _kind = profile.documentKind == 'cpf' ? 'cpf' : 'cnpj';
      _companyType = profile.companyType;
      final hours = (profile.cancelWindowMinutes / 60);
      _hours.text = hours == hours.roundToDouble()
          ? '${hours.round()}'
          : hours.toStringAsFixed(1);
    }
    setState(() => _loading = false);
  }

  Future<void> _saveFiscal() async {
    if (!documentCheckDigitsOk(_kind, _document.text)) {
      setState(() => _error = PartnerMessages.unitDocumentInvalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _saved = null;
    });
    try {
      final profile = await ref
          .read(unitHouseProfileClientProvider)
          .saveFiscal(
            venueId: widget.venueId,
            postalCode: _cep.text,
            phone: _phone.text,
            streetAddress: _street.text,
            addressNumber: _number.text,
            documentKind: _kind,
            documentNumber: _document.text,
            incomeValue: _income.text,
            companyType: _companyType,
          );
      if (!mounted) return;
      _apply(profile);
      setState(() {
        _busy = false;
        _saved = profile?.returnedToReview == true
            ? PartnerMessages.unitFiscalReviewNotice
            : 'Dados desta unidade salvos.';
      });
      if (profile?.returnedToReview == true) {
        await ref.read(partnerSessionProvider.notifier).reload();
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = unitHouseProfileFailureText(error);
      });
    }
  }

  Future<void> _saveWindow({required bool useNetwork}) async {
    final hours = double.tryParse(_hours.text.trim().replaceAll(',', '.'));
    if (!useNetwork && (hours == null || hours < 0 || hours > 48)) {
      setState(() => _error = 'A janela vai de 0 a 48 horas.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _saved = null;
    });
    try {
      final profile = await ref
          .read(unitHouseProfileClientProvider)
          .saveCancelWindow(
            venueId: widget.venueId,
            minutes: ((hours ?? 2) * 60).round(),
            useNetwork: useNetwork,
          );
      if (!mounted) return;
      _apply(profile);
      setState(() {
        _busy = false;
        _saved = 'Janela desta unidade salva.';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = unitHouseProfileFailureText(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!scapeUsesLiveBackend) return const SizedBox.shrink();
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final profile = _profile;
    if (profile == null && _error == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Card(
      key: PartnerKeys.unitHouseProfile,
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              PartnerMessages.unitFiscalTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const Text(PartnerMessages.unitFiscalBody),
            if (profile?.pagbankTokenVenueId.isNotEmpty == true) ...[
              const SizedBox(height: 8),
              const Text(
                'Esta unidade recebe pela conta PagBank da casa. A nota sai pelo CNPJ dessa conta.',
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _cep,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: PartnerMessages.networkCepLabel,
              ),
            ),
            TextField(
              controller: _phone,
              enabled: !_busy,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: PartnerMessages.networkPhoneLabel,
              ),
            ),
            TextField(
              controller: _street,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: PartnerMessages.networkStreetLabel,
              ),
            ),
            TextField(
              controller: _number,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: PartnerMessages.networkNumberLabel,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('CNPJ'),
                  selected: _kind == 'cnpj',
                  onSelected: _busy
                      ? null
                      : (_) => setState(() => _kind = 'cnpj'),
                ),
                ChoiceChip(
                  label: const Text('CPF'),
                  selected: _kind == 'cpf',
                  onSelected: _busy
                      ? null
                      : (_) => setState(() => _kind = 'cpf'),
                ),
              ],
            ),
            TextField(
              controller: _document,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: PartnerMessages.networkDocumentLabel,
              ),
            ),
            TextField(
              controller: _income,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: PartnerMessages.networkIncomeLabel,
              ),
            ),
            CompanyTypeField(
              documentKind: _kind,
              value: _companyType,
              onChanged: (value) => setState(() => _companyType = value),
            ),
            if (profile != null &&
                profile.headquartersDocument.isNotEmpty &&
                profile.headquartersDocument !=
                    VenueDraft.digits(_document.text))
              TextButton(
                onPressed: _busy
                    ? null
                    : () {
                        setState(() {
                          _document.text = profile.headquartersDocument;
                          _kind = profile.headquartersDocument.length == 11
                              ? 'cpf'
                              : 'cnpj';
                        });
                      },
                child: const Text('Usar o CNPJ da matriz'),
              ),
            FilledButton(
              key: PartnerKeys.unitFiscalSave,
              onPressed: _busy ? null : _saveFiscal,
              child: const Text(PartnerMessages.unitFiscalSave),
            ),
            const SizedBox(height: 20),
            Text(
              PartnerMessages.unitCancelTitle,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const Text(PartnerMessages.unitCancelBody),
            const SizedBox(height: 4),
            const Text(PartnerMessages.unitCancelLimitHint),
            TextField(
              controller: _hours,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: PartnerMessages.unitCancelHoursLabel,
              ),
            ),
            const SizedBox(height: 8),
            FilledButton(
              key: PartnerKeys.unitCancelSave,
              onPressed: _busy ? null : () => _saveWindow(useNetwork: false),
              child: const Text(PartnerMessages.unitCancelSave),
            ),
            if (profile?.networkCancelWindowMinutes != null)
              TextButton(
                onPressed: _busy ? null : () => _saveWindow(useNetwork: true),
                child: const Text(PartnerMessages.unitCancelUseNetwork),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Color(0xFF9B2C2C))),
            ],
            if (_saved != null) ...[const SizedBox(height: 8), Text(_saved!)],
          ],
        ),
      ),
    );
  }
}
