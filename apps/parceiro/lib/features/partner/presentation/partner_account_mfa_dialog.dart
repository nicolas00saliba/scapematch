import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_account_mfa.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_reauth_dialog.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Pede o autenticador antes de desconectar ou abrir o PagBank Connect.
/// Sem fator verificado, o cadastro acontece aqui e a ação não segue.
Future<bool> confirmPartnerAccountChange(BuildContext context) async {
  final container = ProviderScope.containerOf(context);
  final mfa = container.read(partnerAccountMfaProvider);
  final enrolled = await mfa.hasVerifiedTotp();
  if (!context.mounted) return false;
  if (!enrolled) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => _EnrollDialog(mfa: mfa),
    );
    return ok == true;
  }
  final email = _email(container);
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => PartnerReauthDialog(
      needsTotp: true,
      title: PartnerMessages.pagbankMfaTitle,
      onSubmit: (password, code) => mfa.reauthenticate(
        email: email,
        password: password,
        totp: code ?? '',
      ),
    ),
  );
  return ok == true;
}

String _email(ProviderContainer container) {
  final session = container.read(partnerSessionProvider)?.email ?? '';
  if (session.isNotEmpty) return session;
  if (!scapeUsesLiveBackend) return '';
  return scapeSupabase.auth.currentUser?.email ?? '';
}

class _EnrollDialog extends StatefulWidget {
  const _EnrollDialog({required this.mfa});

  final PartnerAccountMfa mfa;

  @override
  State<_EnrollDialog> createState() => _EnrollDialogState();
}

class _EnrollDialogState extends State<_EnrollDialog> {
  final _code = TextEditingController();
  PartnerTotpEnrollment? _enrollment;
  String? _error;
  var _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final enrollment = await widget.mfa.beginEnroll();
    if (!mounted) return;
    if (enrollment == null) {
      setState(() {
        _busy = false;
        _error = PartnerMessages.pagbankMfaUnavailable;
      });
      return;
    }
    setState(() {
      _busy = false;
      _enrollment = enrollment;
    });
  }

  Future<void> _confirm() async {
    final enrollment = _enrollment;
    if (enrollment == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.mfa.confirmEnroll(
      factorId: enrollment.factorId,
      code: _code.text,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final enrollment = _enrollment;
    return AlertDialog(
      key: PartnerKeys.pagbankMfaEnroll,
      title: const Text(PartnerMessages.pagbankMfaEnrollTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(PartnerMessages.pagbankMfaEnrollBody),
          if (enrollment != null) ...[
            const SizedBox(height: 12),
            Text(
              PartnerMessages.pagbankMfaSecret,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 4),
            SelectableText(
              enrollment.secret,
              key: PartnerKeys.pagbankMfaSecret,
            ),
            const SizedBox(height: 12),
            TextField(
              key: PartnerKeys.withdrawalTotp,
              controller: _code,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: PartnerMessages.withdrawalTotp,
              ),
            ),
          ],
          if (_error != null) ...[const SizedBox(height: 8), Text(_error!)],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text(PartnerMessages.pagbankSwapCancel),
        ),
        FilledButton(
          key: enrollment == null
              ? PartnerKeys.pagbankMfaEnrollStart
              : PartnerKeys.withdrawalConfirm,
          onPressed: _busy
              ? null
              : enrollment == null
              ? _start
              : _confirm,
          child: Text(
            enrollment == null
                ? PartnerMessages.pagbankMfaEnrollStart
                : PartnerMessages.withdrawalConfirm,
          ),
        ),
      ],
    );
  }
}
