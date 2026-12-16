import 'package:flutter/material.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_adoption.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

const housePaper = Color(0xFFE7E1D6);
const houseInk = Color(0xFF161513);
const houseTeal = Color(0xFF0F4C4A);
const houseClay = Color(0xFFF08A4B);

/// Cartão escuro do "esta casa já existe", com o OK em destaque.
class ExistingVenueNotice extends StatelessWidget {
  const ExistingVenueNotice({
    super.key,
    required this.name,
    required this.place,
    required this.ownedByOther,
    required this.alreadyYours,
    required this.busy,
    required this.onOk,
    required this.onBack,
  });

  final String name;
  final String place;
  final bool ownedByOther;
  final bool alreadyYours;
  final bool busy;
  final VoidCallback? onOk;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final label = alreadyYours
        ? 'SUA CASA'
        : ownedByOther
        ? 'JÁ TEM DONO'
        : 'JÁ EXISTE';
    final body = alreadyYours
        ? 'Esta casa já está na sua conta. OK segue sem abrir outra.'
        : ownedByOther
        ? PartnerMessages.houseExistingOther
        : PartnerMessages.houseExistingFree;
    return Material(
      color: houseInk,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: houseClay,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              PartnerMessages.houseExistingTitle,
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (place.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                place,
                style: const TextStyle(color: housePaper, fontSize: 14),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              body,
              style: const TextStyle(
                color: housePaper,
                height: 1.4,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: PartnerKeys.partnerExistingOk,
              onPressed: busy ? null : onOk,
              style: FilledButton.styleFrom(
                backgroundColor: houseClay,
                foregroundColor: houseInk,
                disabledBackgroundColor: const Color(0xFF8A5A32),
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
            TextButton(
              onPressed: busy ? null : onBack,
              style: TextButton.styleFrom(foregroundColor: housePaper),
              child: const Text(PartnerMessages.houseBack),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tela depois do OK. O texto deixa claro quando ainda falta o Admin.
class HouseAdoptSuccess extends StatelessWidget {
  const HouseAdoptSuccess({
    super.key,
    required this.result,
    required this.onContinue,
  });

  final AdoptionResult result;
  final VoidCallback? onContinue;

  @override
  Widget build(BuildContext context) {
    final title = result.sentToAdmin
        ? PartnerMessages.houseSuccessAdmin
        : result.alreadyYours
        ? PartnerMessages.houseSuccessYoursAlready
        : result.pendingAdmin
        ? PartnerMessages.houseSuccessPending
        : PartnerMessages.houseSuccessYours;
    final body = result.sentToAdmin
        ? PartnerMessages.houseSuccessAdminBody
        : result.alreadyYours
        ? PartnerMessages.houseSuccessYoursAlreadyBody
        : result.pendingAdmin
        ? PartnerMessages.houseSuccessPendingBody
        : PartnerMessages.houseSuccessYoursBody;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 36, 24, 32),
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: houseTeal,
              shape: BoxShape.circle,
            ),
            child: Icon(
              result.sentToAdmin ? Icons.schedule_rounded : Icons.check_rounded,
              color: Colors.white,
              size: 36,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          title,
          key: PartnerKeys.partnerAdoptSuccess,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: houseInk,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            height: 1.15,
          ),
        ),
        if (result.name.isNotEmpty) ...[
          const SizedBox(height: 14),
          Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Text(
                  result.place.isEmpty
                      ? result.name
                      : '${result.name} · ${result.place}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: houseInk,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          body,
          textAlign: TextAlign.center,
          style: const TextStyle(color: houseInk, height: 1.45, fontSize: 16),
        ),
        const SizedBox(height: 24),
        FilledButton(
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
    );
  }
}
