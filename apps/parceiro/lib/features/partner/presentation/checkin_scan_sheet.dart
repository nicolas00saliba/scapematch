import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/presentation/checkin_camera.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

const checkinInk = Color(0xFF161513);
const checkinPaper = Color(0xFFE7E1D6);
const checkinTeal = Color(0xFF0F4C4A);
const checkinAccent = Color(0xFFF08A4B);

Future<void> showCheckinScanSheet(
  BuildContext context, {
  required String houseId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => CheckinScanSheet(houseId: houseId),
  );
}

class CheckinScanSheet extends ConsumerStatefulWidget {
  const CheckinScanSheet({
    super.key,
    required this.houseId,
    this.onRedeem,
  });

  final String houseId;

  /// Teste injeta o resultado. Sem isto, a casa valida no repositório.
  final Future<CheckinRedeemResult> Function(String code)? onRedeem;

  @override
  ConsumerState<CheckinScanSheet> createState() => _CheckinScanSheetState();
}

class _CheckinScanSheetState extends ConsumerState<CheckinScanSheet> {
  final _code = TextEditingController();
  CheckinRedeemResult? _result;
  var _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottom),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            PartnerMessages.scanCheckinTitle,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: checkinInk,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            PartnerMessages.scanCheckinBody,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
          ),
          const SizedBox(height: 16),
          DecoratedBox(
            decoration: BoxDecoration(
              color: checkinPaper,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: CheckinCamera(onCode: _applyCode),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            key: PartnerKeys.checkinCode,
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Código curto',
              hintText: 'AB23CD45',
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: PartnerKeys.checkinSubmit,
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? 'Validando...' : PartnerMessages.scanCheckinSubmit),
          ),
          if (_result != null) ...[
            const SizedBox(height: 14),
            _ResultBanner(result: _result!),
          ],
        ],
      ),
    );
  }

  void _applyCode(String code) {
    _code.text = code;
    _submit();
  }

  Future<void> _submit() async {
    final code = _code.text.trim();
    if (code.isEmpty || _busy) {
      return;
    }
    setState(() => _busy = true);
    final redeem = widget.onRedeem;
    final result = redeem != null
        ? await redeem(code)
        : await ref
              .read(partnerRepositoryProvider)
              .redeemCheckin(houseId: widget.houseId, code: code);
    if (!mounted) {
      return;
    }
    setState(() {
      _busy = false;
      _result = result;
    });
    if (result.status == CheckinRedeemStatus.checkedIn ||
        result.status == CheckinRedeemStatus.already) {
      ref.read(partnerRevisionProvider.notifier).bump();
    }
  }
}

class _ResultBanner extends StatelessWidget {
  const _ResultBanner({required this.result});

  final CheckinRedeemResult result;

  @override
  Widget build(BuildContext context) {
    final ok =
        result.status == CheckinRedeemStatus.checkedIn ||
        result.status == CheckinRedeemStatus.already;
    final background = ok ? checkinTeal : const Color(0xFFF8EBE3);
    final foreground = ok ? Colors.white : checkinInk;
    return DecoratedBox(
      key: PartnerKeys.checkinResult,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Text(
          result.message,
          style: TextStyle(
            color: foreground,
            fontWeight: FontWeight.w800,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}
