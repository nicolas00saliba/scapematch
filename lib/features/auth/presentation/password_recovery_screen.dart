import 'package:flutter/material.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/features/auth/data/password_recovery.dart';
import 'package:scapematch/features/auth/data/password_strength.dart';
import 'package:scapematch/features/auth/presentation/password_field.dart';

/// Senha nova depois do link, ou o aviso quando o link não abre.
class PasswordRecoveryScreen extends StatefulWidget {
  const PasswordRecoveryScreen({
    super.key,
    required this.phase,
    required this.savePassword,
    required this.requestReset,
    required this.onContinue,
    this.initialEmail = '',
  });

  final PasswordRecoveryPhase phase;
  final Future<String?> Function(String password) savePassword;
  final Future<String?> Function(String email) requestReset;
  final VoidCallback onContinue;
  final String initialEmail;

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _email = TextEditingController();
  String? _error;
  String? _notice;
  var _busy = false;
  var _saved = false;

  @override
  void initState() {
    super.initState();
    _email.text = widget.initialEmail.trim();
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final rule = passwordRuleError(_password.text);
    if (rule != null) {
      setState(() {
        _busy = false;
        _error = rule;
        _notice = null;
      });
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() {
        _busy = false;
        _error = passwordMismatchMessage;
        _notice = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final failure = await widget.savePassword(_password.text);
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _busy = false;
        _error = failure;
      });
      return;
    }
    setState(() {
      _busy = false;
      _saved = true;
    });
  }

  Future<void> _requestAnother() async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final failure = await widget.requestReset(_email.text);
    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _busy = false;
        _error = failure;
      });
      return;
    }
    setState(() {
      _busy = false;
      _notice = scapeUsesLiveBackend ? resetSentLive : resetSentExample;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_saved) return _savedView(context);
    if (widget.phase == PasswordRecoveryPhase.choosePassword) {
      return _chooseView(context);
    }
    return _failedView(context);
  }

  Widget _savedView(BuildContext context) {
    return AppScaffold(
      desktopMaxWidth: AppScaffold.formMax,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 28),
        children: [
          Text(
            passwordRecoverySavedMessage,
            key: AppKeys.recoverySaved,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: AppKeys.recoveryContinue,
            onPressed: widget.onContinue,
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
  }

  Widget _chooseView(BuildContext context) {
    return AppScaffold(
      desktopMaxWidth: AppScaffold.formMax,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 28),
        children: [
          Text(
            recoveryChooseTitle,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          const Text(recoveryChooseBody, key: AppKeys.recoveryRule),
          const SizedBox(height: 8),
          const Text(recoveryLeakNote),
          const SizedBox(height: 16),
          SecretPasswordField(
            fieldKey: AppKeys.recoveryPassword,
            controller: _password,
            label: 'Nova senha',
            helperText: passwordRuleMessage,
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 12),
          SecretPasswordField(
            fieldKey: AppKeys.recoveryPasswordConfirm,
            controller: _confirm,
            label: 'Confirmar senha',
            autofillHints: const [AutofillHints.newPassword],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (!_busy) _save();
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              key: AppKeys.recoveryError,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: AppKeys.recoverySubmit,
            onPressed: _busy ? null : _save,
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }

  Widget _failedView(BuildContext context) {
    final otherDevice = widget.phase == PasswordRecoveryPhase.otherDevice;
    final theme = Theme.of(context);
    return AppScaffold(
      desktopMaxWidth: AppScaffold.formMax,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 32, 20, 28),
        children: [
          Text(
            otherDevice ? recoveryOtherDeviceTitle : recoveryExpiredTitle,
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          Text(otherDevice ? recoveryOtherDeviceBody : recoveryExpiredBody),
          const SizedBox(height: 16),
          TextField(
            key: AppKeys.recoveryEmail,
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'E-mail',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              key: AppKeys.recoveryError,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ],
          if (_notice != null) ...[
            const SizedBox(height: 12),
            Text(_notice!, key: AppKeys.recoveryNotice),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: AppKeys.recoveryRequestAnother,
            onPressed: _busy ? null : _requestAnother,
            child: const Text('Pedir outro link'),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: AppKeys.recoveryBack,
            onPressed: _busy ? null : widget.onContinue,
            child: const Text('Voltar ao login'),
          ),
        ],
      ),
    );
  }
}
