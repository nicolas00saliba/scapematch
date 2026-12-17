import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_account_loader.dart';
import 'package:scapematch_parceiro/features/partner/data/venue_adoption_client.dart';
import 'package:scapematch_parceiro/features/partner/data/venue_claim_client.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_account.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_venue_choice.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_adoption.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_draft.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_house_start.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_screen.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

void main() {
  setUp(() {
    scapeUsesLiveBackend = false;
    AdoptionRequest.draft = null;
  });

  test('a ficha vira documento, telefone, CEP, renda e número', () {
    const draft = VenueDraft(
      name: 'Minos Escape Room',
      cityId: 'curitiba',
      neighborhood: 'Centro',
      street: 'Av. Sete de Setembro',
      number: '120',
      postalCode: '80010-000',
      phone: '(41) 98888-1001',
      documentKind: 'cnpj',
      documentNumber: '19.000.000/0001-91',
      category: 'escape-room',
      incomeReais: '8000',
    );
    expect(draft.fiscalClaimFields(), {
      'document_number': '19000000000191',
      'phone': '41988881001',
      'postal_code': '80010000',
      'income_value': 8000,
      'address_number': '120',
    });
    expect(
      claimRequestBody(
        action: 'adopt-send',
        venueId: 'minos',
        draft: draft,
      )['document_number'],
      '19000000000191',
    );
  });

  test('sem casa e com pedido pendente a conta fica em análise', () {
    final pending = partnerAccountFromUnits(
      email: 'matheus@minos.example',
      userId: 'user-1',
      isAdmin: false,
      venues: const [],
      removed: const [],
      preferredId: null,
      pendingClaim: const PendingVenueClaim(
        venueId: 'minos',
        houseName: 'Minos Escape Room',
      ),
    );
    expect(pending.venueStatus, partnerClaimUnderReview);
    expect(pending.houseName, 'Minos Escape Room');
    expect(pending.hasApprovedHouse, isFalse);

    final empty = partnerAccountFromUnits(
      email: 'matheus@minos.example',
      userId: 'user-1',
      isAdmin: false,
      venues: const [],
      removed: const [],
      preferredId: null,
    );
    expect(empty.venueStatus, isNull);
    expect(empty.houseId, isEmpty);

    final owned = partnerAccountFromUnits(
      email: 'matheus@minos.example',
      userId: 'user-1',
      isAdmin: false,
      venues: const [
        PartnerVenueOption(
          id: 'ninja',
          name: 'Ninja',
          status: 'approved',
        ),
      ],
      removed: const [],
      preferredId: null,
      pendingClaim: const PendingVenueClaim(
        venueId: 'minos',
        houseName: 'Minos Escape Room',
      ),
    );
    expect(owned.venueStatus, 'approved');
    expect(owned.houseId, 'ninja');
  });

  testWidgets('pedido manual manda os dados fiscais e não abre casa nova', (
    tester,
  ) async {
    final adoption = _RecordingAdoption(manual: true);
    await _pumpHouse(tester, adoption);
    await _chooseMinos(tester);
    expect(find.text(PartnerMessages.houseFiscalHint), findsOneWidget);

    await tester.tap(find.byKey(PartnerKeys.partnerHouseOk));
    await tester.pumpAndSettle();

    expect(adoption.sent?.documentNumber, '19000000000191');
    expect(adoption.sent?.phone, '41988881001');
    expect(adoption.sent?.postalCode, '80010000');
    expect(adoption.sent?.incomeReais, '8000');
    expect(adoption.sent?.number, '120');
    expect(find.text(PartnerMessages.houseSuccessAdmin), findsOneWidget);
    expect(find.byKey(PartnerKeys.partnerNewHouse), findsNothing);
    expect(find.text(PartnerMessages.houseListTitle), findsNothing);
  });

  testWidgets('código por e-mail leva a mesma ficha fiscal', (tester) async {
    final adoption = _RecordingAdoption(manual: false);
    await _pumpHouse(tester, adoption);
    await _chooseMinos(tester);
    await tester.tap(find.byKey(PartnerKeys.partnerHouseOk));
    await tester.pumpAndSettle();

    expect(adoption.sent?.documentNumber, '19000000000191');
    expect(find.text('m***@minos.example'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '482193');
    await tester.tap(find.byKey(PartnerKeys.partnerAdoptConfirm));
    await tester.pumpAndSettle();

    expect(adoption.adopted?.documentNumber, '19000000000191');
    expect(adoption.adopted?.phone, '41988881001');
    expect(adoption.adopted?.postalCode, '80010000');
    expect(adoption.adopted?.incomeReais, '8000');
    expect(find.text(PartnerMessages.houseSuccessYours), findsOneWidget);
  });

  testWidgets('login com pedido pendente mostra análise, não o cadastro', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          partnerSessionProvider.overrideWith(_ClaimSession.new),
        ],
        child: const MaterialApp(home: PartnerScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(PartnerMessages.claimReviewTitle), findsOneWidget);
    expect(find.text(PartnerMessages.claimReviewBody), findsOneWidget);
    expect(find.text('Minos Escape Room'), findsOneWidget);
    expect(find.text(PartnerMessages.houseListTitle), findsNothing);
    expect(find.byKey(PartnerKeys.partnerNewHouse), findsNothing);
    expect(find.text(PartnerMessages.awaitingTitle), findsNothing);
  });
}

Future<void> _pumpHouse(WidgetTester tester, _RecordingAdoption adoption) async {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      retry: noAutomaticRetry,
      overrides: [
        partnerSessionProvider.overrideWith(_OpenSession.new),
        venueAdoptionProvider.overrideWithValue(adoption),
      ],
      child: const MaterialApp(home: PartnerHouseStart()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _chooseMinos(WidgetTester tester) async {
  await tester.tap(find.byKey(PartnerKeys.catalogHit('minos')));
  await tester.pumpAndSettle();
  const fields = <String, String>{
    'Bairro': 'Centro',
    'Rua': 'Av. Sete de Setembro',
    'Número': '120',
    'CEP': '80010000',
    'Telefone': '41988881001',
    'CNPJ': '19000000000191',
    'Renda mensal (R\$)': '8000',
  };
  for (final entry in fields.entries) {
    final field = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.labelText == entry.key,
      skipOffstage: false,
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, entry.value);
    await tester.pump();
  }
  final terms = find.text(PartnerMessages.houseTerms, skipOffstage: false);
  await tester.ensureVisible(terms);
  await tester.tap(terms);
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(PartnerKeys.partnerHouseOk));
}

class _OpenSession extends PartnerSessionController {
  @override
  PartnerAccount? build() {
    return const PartnerAccount(
      email: 'matheus@minos.example',
      houseId: '',
      houseName: '',
      userId: 'user-1',
    );
  }
}

class _ClaimSession extends PartnerSessionController {
  @override
  PartnerAccount? build() {
    return const PartnerAccount(
      email: 'matheus@minos.example',
      houseId: 'minos',
      houseName: 'Minos Escape Room',
      userId: 'user-1',
      venueStatus: partnerClaimUnderReview,
    );
  }
}

class _RecordingAdoption implements VenueAdoption {
  _RecordingAdoption({required this.manual});

  final bool manual;
  VenueDraft? sent;
  VenueDraft? adopted;

  @override
  Future<ExistingVenue?> find(VenueDraft draft) async => null;

  @override
  Future<AdoptCodeChallenge> sendCode({required String venueId}) async {
    sent = AdoptionRequest.draft;
    return AdoptCodeChallenge(
      status: manual ? 'manual' : 'otp',
      maskedEmail: 'm***@minos.example',
    );
  }

  @override
  Future<AdoptionResult> adopt({
    required VenueDraft draft,
    String? venueId,
    String? code,
  }) async {
    adopted = draft;
    return AdoptionResult(
      outcome: manual ? 'admin' : 'adopted',
      venueId: venueId ?? 'minos',
      name: 'Minos Escape Room',
      place: 'Curitiba/PR',
      status: 'approved',
      pendingAdmin: manual,
    );
  }

  @override
  Future<AdoptionResult> declineEmail({required String venueId}) async {
    return AdoptionResult(
      outcome: 'admin',
      venueId: venueId,
      name: 'Minos Escape Room',
      place: 'Curitiba/PR',
      status: 'approved',
      pendingAdmin: true,
    );
  }
}
