import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/auth/domain/guardian_consent.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/auth/presentation/guardian_fields.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';

const _monthNames = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

/// Data por extenso, em português: "15 de janeiro de 1990".
String formatBirthDateLong(DateTime date) {
  return '${date.day} de ${_monthNames[date.month - 1]} de ${date.year}';
}

/// No modo ao vivo, pede a data de nascimento antes de entrar ou criar
/// grupo quando o perfil ainda não tem uma. No modo de exemplo não bloqueia:
/// o usuário de amostra não informa data e os testes de widget dependem disso.
Future<bool> ensureAdultBirthDate(BuildContext context, WidgetRef ref) async {
  if (!scapeUsesLiveBackend) return true;
  final user = ref.read(authSessionProvider);
  if (user == null) return true;
  final now = ref.read(clockProvider).now();
  if (user.birthDate != null && !user.missingGuardian(now)) return true;
  final saved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const BirthDateGateDialog(),
  );
  return saved == true;
}

class BirthDateGateDialog extends ConsumerStatefulWidget {
  const BirthDateGateDialog({super.key});

  @override
  ConsumerState<BirthDateGateDialog> createState() =>
      _BirthDateGateDialogState();
}

class _BirthDateGateDialogState extends ConsumerState<BirthDateGateDialog> {
  final _day = TextEditingController();
  final _month = TextEditingController();
  final _year = TextEditingController();
  final _guardianName = TextEditingController();
  final _guardianContact = TextEditingController();
  var _guardianConfirmed = false;
  String? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    final birth = ref.read(authSessionProvider)?.birthDate;
    if (birth != null) {
      _day.text = '${birth.day}';
      _month.text = '${birth.month}';
      _year.text = '${birth.year}';
    }
  }

  @override
  void dispose() {
    _day.dispose();
    _month.dispose();
    _year.dispose();
    _guardianName.dispose();
    _guardianContact.dispose();
    super.dispose();
  }

  DateTime? _birthDate() {
    final day = int.tryParse(_day.text.trim());
    final month = int.tryParse(_month.text.trim());
    final year = int.tryParse(_year.text.trim());
    if (day == null || month == null || year == null) {
      return null;
    }
    if (month < 1 || month > 12 || day < 1 || day > 31 || year < 1900) {
      return null;
    }
    final date = DateTime(year, month, day);
    if (date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  DateTime? _savedBirthDate() => ref.read(authSessionProvider)?.birthDate;

  bool _needsGuardian() {
    final birth = _savedBirthDate() ?? _birthDate();
    if (birth == null) return false;
    return GroupRules.needsGuardian(
      birthDate: birth,
      now: ref.read(clockProvider).now(),
    );
  }

  Future<void> _confirm() async {
    final existing = _savedBirthDate();
    final date = existing ?? _birthDate();
    if (date == null) {
      setState(() => _error = 'Informe uma data de nascimento válida.');
      return;
    }
    final now = ref.read(clockProvider).now();
    final ageError = accountAgeError(
      birthDate: date,
      now: now,
      guardian: GuardianConsent(
        name: _guardianName.text,
        contact: _guardianContact.text,
        confirmed: _guardianConfirmed,
      ),
    );
    if (ageError != null) {
      setState(() => _error = ageError);
      return;
    }
    final locked = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          title: const Text('Confirmar data de nascimento'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatBirthDateLong(date),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              const Text('Esta data não poderá ser alterada depois.'),
            ],
          ),
          actions: [
            TextButton(
              key: AppKeys.birthGateLockBack,
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Corrigir'),
            ),
            FilledButton(
              key: AppKeys.birthGateLockConfirm,
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Confirmar'),
            ),
          ],
        );
      },
    );
    if (!mounted || locked != true) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ref
        .read(authSessionProvider.notifier)
        .saveBirthDate(
          birthDate: date,
          guardianName: _guardianName.text,
          guardianContact: _guardianContact.text,
          guardianConfirmed: _guardianConfirmed,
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
    final dateLocked = _savedBirthDate() != null;
    final fieldsEnabled = !_busy && !dateLocked;
    return AlertDialog(
      title: const Text('Data de nascimento'),
      content: SingleChildScrollView(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(GroupMessages.birthDateRequiredToJoin),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: AppKeys.birthGateDay,
                  controller: _day,
                  enabled: fieldsEnabled,
                  readOnly: dateLocked,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Dia',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: AppKeys.birthGateMonth,
                  controller: _month,
                  enabled: fieldsEnabled,
                  readOnly: dateLocked,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Mês',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: AppKeys.birthGateYear,
                  controller: _year,
                  enabled: fieldsEnabled,
                  readOnly: dateLocked,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Ano',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          if (_needsGuardian())
            GuardianFields(
              name: _guardianName,
              contact: _guardianContact,
              confirmed: _guardianConfirmed,
              enabled: !_busy,
              onConfirmed: (value) => setState(() => _guardianConfirmed = value),
            ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
        ),
      ),
      actions: [
        TextButton(
          key: AppKeys.birthGateCancel,
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Agora não'),
        ),
        FilledButton(
          key: AppKeys.birthGateConfirm,
          onPressed: _busy ? null : _confirm,
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}
