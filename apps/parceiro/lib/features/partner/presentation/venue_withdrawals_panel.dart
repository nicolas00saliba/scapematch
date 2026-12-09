import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/sharing/external_url_launch.dart';
import 'package:scapematch_parceiro/features/partner/data/venue_documents_repository.dart';
import 'package:scapematch_parceiro/features/partner/data/venue_withdrawal_repository.dart';
import 'package:scapematch_parceiro/features/partner/presentation/pagbank_share_offer.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_reauth_dialog.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/features/partner/presentation/venue_documents_card.dart';
import 'package:scapematch_parceiro/features/partner/presentation/venue_pagbank_signup_card.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Explica que o valor fica na conta PagBank. Não há saque automático.
///
/// Não pede conta, chave Pix nem valor de saque. O cadastro da conta e os
/// documentos continuam aqui.
class VenueWithdrawalsPanel extends ConsumerStatefulWidget {
  const VenueWithdrawalsPanel({
    super.key,
    required this.venueId,
    this.email,
    this.onOpenPagBank,
    this.receivesPayments = false,
  });

  final String venueId;
  final String? email;
  final void Function(Uri uri)? onOpenPagBank;
  final bool receivesPayments;

  static final pagBankUri = Uri.parse(PartnerMessages.receivePagBankUrl);

  @override
  ConsumerState<VenueWithdrawalsPanel> createState() =>
      _VenueWithdrawalsPanelState();
}

class _VenueWithdrawalsPanelState extends ConsumerState<VenueWithdrawalsPanel> {
  VenueDocumentsView _documents = VenueDocumentsView.hidden;
  var _busy = false;
  String? _error;
  var _pagbankRound = 0;

  @override
  void initState() {
    super.initState();
    _loadDocuments();
  }

  Future<void> _loadDocuments() async {
    final documents = await _readDocuments();
    if (!mounted) return;
    setState(() => _documents = documents);
  }

  Future<VenueDocumentsView> _readDocuments() async {
    try {
      return await ref
          .read(venueDocumentsRepositoryProvider)
          .load(widget.venueId);
    } on VenueDocumentsFailure catch (error) {
      if (error.code == 'not owner') return VenueDocumentsView.hidden;
      return VenueDocumentsView.unavailable;
    } on Object {
      return VenueDocumentsView.unavailable;
    }
  }

  /// Puxar para atualizar: lê os documentos de novo. Se a leitura falhar e já
  /// há documentos na tela, eles ficam como estão.
  Future<void> _pullDocuments() async {
    final documents = await _readDocuments();
    if (!mounted) return;
    final failed = identical(documents, VenueDocumentsView.unavailable);
    if (failed && _documents.known) return;
    setState(() => _documents = documents);
  }

  Future<void> _refreshDocuments() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final documents = await _readDocuments();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _documents = documents;
    });
  }

  Future<void> _uploadDocument(VenueDocumentItem item) async {
    final file = await ref.read(venueDocumentPickerProvider).pick();
    if (file == null || !mounted) return;
    if (!await _guard()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final documents = await ref
          .read(venueDocumentsRepositoryProvider)
          .upload(
            venueId: widget.venueId,
            documentId: item.id,
            bytes: file.bytes,
          );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _documents = documents;
      });
    } on VenueDocumentsFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = venueDocumentFailureMessage(error.code);
      });
    }
  }

  Future<bool> _guard() async {
    final repo = ref.read(venueWithdrawalRepositoryProvider);
    final email = widget.email ?? ref.read(partnerSessionProvider)?.email ?? '';
    final totp = await repo.needsTotp();
    if (!mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => PartnerReauthDialog(
        needsTotp: totp,
        onSubmit: (password, code) =>
            repo.reauthenticate(email: email, password: password, totp: code),
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(partnerPullGenerationProvider, (previous, next) {
      if (!_busy) _pullDocuments();
    });
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    assert(widget.venueId.isNotEmpty || widget.email == null);
    return Column(
      key: PartnerKeys.withdrawals,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PagbankShareOffer(
          key: ValueKey('pagbank-share-${widget.venueId}-$_pagbankRound'),
          venueId: widget.venueId,
          onShared: () => setState(() => _pagbankRound++),
        ),
        VenuePagbankSignupCard(
          key: ValueKey('pagbank-card-${widget.venueId}-$_pagbankRound'),
          venueId: widget.venueId,
          onOpen: widget.onOpenPagBank,
          receivesPayments:
              widget.receivesPayments ||
              (_documents.known && _documents.approved),
          inReview:
              _documents.known &&
              !_documents.approved &&
              !widget.receivesPayments,
        ),
        const SizedBox(height: 28),
        Text(
          PartnerMessages.withdrawalsTitle,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          PartnerMessages.withdrawalsBody,
          style: theme.textTheme.bodyLarge?.copyWith(height: 1.35),
        ),
        const SizedBox(height: 20),
        Text(
          PartnerMessages.receiveStepsTitle,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 12),
        for (final step in const [
          PartnerMessages.receiveStepAccount,
          PartnerMessages.receiveStepMenu,
          PartnerMessages.receiveStepDestination,
          PartnerMessages.receiveStepEnable,
        ]) ...[
          Text(step, style: theme.textTheme.bodyLarge?.copyWith(height: 1.4)),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: PartnerKeys.receiveOpenPagBank,
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () {
              final open = widget.onOpenPagBank ?? launchExternalUrl;
              open(VenueWithdrawalsPanel.pagBankUri);
            },
            icon: Icon(Icons.open_in_new, color: scheme.onPrimary),
            label: const Text(PartnerMessages.receiveOpenPagBank),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: scheme.error)),
        ],
        const SizedBox(height: 20),
        VenueDocumentsCard(
          view: _documents,
          busy: _busy,
          onOpen: launchExternalUrl,
          onUpload: _uploadDocument,
          onRefresh: _refreshDocuments,
        ),
      ],
    );
  }
}
