import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_account_mfa.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_authenticator_guide.dart';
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
  final email = _email(container);
  if (!enrolled) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => _EnrollDialog(mfa: mfa, email: email),
    );
    return ok == true;
  }
  if (await mfa.googleOnly()) {
    if (!context.mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => _GoogleChangeDialog(mfa: mfa, email: email),
    );
    return ok == true;
  }
  if (!context.mounted) return false;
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

enum _ChangeGate { loading, google, code }

/// Conta só Google, com autenticador. O mesmo login Google do cadastro,
/// e em seguida o código. Sem senha.
class _GoogleChangeDialog extends StatefulWidget {
  const _GoogleChangeDialog({required this.mfa, required this.email});

  final PartnerAccountMfa mfa;
  final String email;

  @override
  State<_GoogleChangeDialog> createState() => _GoogleChangeDialogState();
}

class _GoogleChangeDialogState extends State<_GoogleChangeDialog> {
  final _code = TextEditingController();
  String? _error;
  var _busy = false;
  var _gate = _ChangeGate.loading;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ready = await widget.mfa.googleReauthReady();
    if (!mounted) return;
    setState(() {
      _gate = ready ? _ChangeGate.code : _ChangeGate.google;
    });
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.mfa.signInWithGoogle();
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    final ready = await widget.mfa.googleReauthReady();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _gate = ready ? _ChangeGate.code : _ChangeGate.google;
      if (!ready) _error = PartnerMessages.pagbankMfaGoogleBody;
    });
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.mfa.reauthenticate(
      email: widget.email,
      password: '',
      totp: _code.text,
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
    final code = _gate == _ChangeGate.code;
    return AlertDialog(
      scrollable: true,
      title: const Text(PartnerMessages.pagbankMfaTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_gate != _ChangeGate.loading)
            Text(
              code
                  ? PartnerMessages.pagbankMfa
                  : PartnerMessages.pagbankMfaGoogleBody,
            ),
          if (code) ...[
            const SizedBox(height: 8),
            const Text(PartnerMessages.pagbankMfaCodeHelp),
            const SizedBox(height: 12),
            TextField(
              key: PartnerKeys.withdrawalTotp,
              controller: _code,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: PartnerMessages.withdrawalTotp,
                hintText: PartnerMessages.pagbankMfaCodeHint,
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
          key: code
              ? PartnerKeys.withdrawalConfirm
              : PartnerKeys.pagbankMfaGoogle,
          onPressed: _busy || _gate == _ChangeGate.loading
              ? null
              : code
              ? _confirm
              : _google,
          child: Text(
            code
                ? PartnerMessages.withdrawalConfirm
                : PartnerMessages.pagbankMfaEnrollGoogleButton,
          ),
        ),
      ],
    );
  }
}

enum _EnrollGate { loading, password, google, ready }

class _EnrollDialog extends StatefulWidget {
  const _EnrollDialog({required this.mfa, required this.email});

  final PartnerAccountMfa mfa;
  final String email;

  @override
  State<_EnrollDialog> createState() => _EnrollDialogState();
}

class _EnrollDialogState extends State<_EnrollDialog> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  PartnerTotpEnrollment? _enrollment;
  String? _error;
  var _busy = false;
  var _gate = _EnrollGate.loading;
  String? _copyNotice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final google = await widget.mfa.googleOnly();
    final ready = google && await widget.mfa.googleReauthReady();
    if (!mounted) return;
    setState(() {
      _gate = !google
          ? _EnrollGate.password
          : ready
          ? _EnrollGate.ready
          : _EnrollGate.google;
    });
  }

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.mfa.reauthenticateForEnroll(
      email: widget.email,
      password: _password.text,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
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

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.mfa.signInWithGoogle();
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    final ready = await widget.mfa.googleReauthReady();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _gate = ready ? _EnrollGate.ready : _EnrollGate.google;
      if (!ready) _error = PartnerMessages.pagbankMfaEnrollGoogleBody;
    });
  }

  /// Copia a chave do autenticador e confirma com um aviso curto dentro do
  /// próprio diálogo, logo abaixo da chave (um aviso da página ficaria
  /// escondido atrás da janela). A chave não vai para log.
  Future<void> _copySecret() async {
    final secret = _enrollment?.secret ?? '';
    if (secret.isEmpty) return;
    var copied = true;
    try {
      await Clipboard.setData(ClipboardData(text: secret));
    } on Object {
      copied = false;
    }
    if (!mounted) return;
    setState(() {
      _copyNotice = copied
          ? PartnerMessages.pagbankMfaSecretCopied
          : PartnerMessages.pagbankMfaSecretCopyFailed;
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
    if (enrollment != null) return _guideDialog(context, enrollment);
    return _gateDialog(context);
  }

  Widget _gateDialog(BuildContext context) {
    final google = _gate == _EnrollGate.google;
    final password = _gate == _EnrollGate.password;
    final body = google
        ? PartnerMessages.pagbankMfaEnrollGoogleBody
        : _gate == _EnrollGate.ready
        ? PartnerMessages.pagbankMfaEnrollBody
        : PartnerMessages.pagbankMfaEnrollPasswordBody;
    final startLabel = _gate == _EnrollGate.ready
        ? PartnerMessages.pagbankMfaEnrollStart
        : PartnerMessages.pagbankMfaEnrollContinue;
    return AlertDialog(
      key: PartnerKeys.pagbankMfaEnroll,
      scrollable: true,
      backgroundColor: AuthenticatorGuideColors.paper,
      surfaceTintColor: Colors.transparent,
      title: const Text(PartnerMessages.pagbankMfaEnrollTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_gate != _EnrollGate.loading)
            Text(
              body,
              style: const TextStyle(color: AuthenticatorGuideColors.ink),
            ),
          if (password) ...[
            const SizedBox(height: 12),
            TextField(
              key: PartnerKeys.withdrawalPassword,
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: PartnerMessages.withdrawalPassword,
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: const TextStyle(color: AuthenticatorGuideColors.danger),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text(PartnerMessages.pagbankSwapCancel),
        ),
        FilledButton(
          key: google
              ? PartnerKeys.pagbankMfaGoogle
              : PartnerKeys.pagbankMfaEnrollStart,
          onPressed: _busy || _gate == _EnrollGate.loading
              ? null
              : google
              ? _google
              : _unlock,
          child: Text(
            google ? PartnerMessages.pagbankMfaEnrollGoogleButton : startLabel,
          ),
        ),
      ],
    );
  }

  /// Painel largo, com a rolagem só no miolo. O [AlertDialog] mede a largura
  /// intrínseca e estoura com o QR e os cards lado a lado.
  Widget _guideDialog(BuildContext context, PartnerTotpEnrollment enrollment) {
    final media = MediaQuery.sizeOf(context);
    final gutterH = media.width < 480 ? 10.0 : 28.0;
    final gutterV = media.height < 720 ? 10.0 : 24.0;
    final maxWidth = media.width >= 960 ? 1040.0 : 560.0;
    final width = math.min(maxWidth, media.width - gutterH * 2);
    final height = media.height - gutterV * 2;
    return Dialog(
      key: PartnerKeys.pagbankMfaEnroll,
      insetPadding: EdgeInsets.symmetric(
        horizontal: gutterH,
        vertical: gutterV,
      ),
      backgroundColor: AuthenticatorGuideColors.paper,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: SizedBox(
        width: width,
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 22, 24, 0),
              child: Text(
                PartnerMessages.pagbankMfaEnrollTitle,
                style: TextStyle(
                  color: AuthenticatorGuideColors.ink,
                  fontSize: 22,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PartnerAuthenticatorGuide(
                      enrollment: enrollment,
                      code: _code,
                      onCopySecret: _copySecret,
                      copyNotice: _copyNotice,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: const TextStyle(
                          color: AuthenticatorGuideColors.danger,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                runSpacing: 4,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: AuthenticatorGuideColors.teal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text(PartnerMessages.pagbankSwapCancel),
                  ),
                  FilledButton(
                    key: PartnerKeys.withdrawalConfirm,
                    style: FilledButton.styleFrom(
                      backgroundColor: AuthenticatorGuideColors.teal,
                      foregroundColor: AuthenticatorGuideColors.onTeal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      minimumSize: const Size(0, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _busy ? null : _confirm,
                    child: const Text(PartnerMessages.withdrawalConfirm),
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
