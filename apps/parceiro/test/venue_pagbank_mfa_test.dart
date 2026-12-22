import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch_parceiro/features/partner/data/pagbank_signup_repository.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_account_mfa.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/venue_pagbank_signup_card.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

import 'enter_partner_mfa.dart';

const _account = 'ACCO_F74B8490-77C0-4F9C-88EA-E98735B413CA';

void main() {
  test('o código mfa_enroll não vira só mfa', () {
    expect(signupErrorCode('{error: mfa_enroll}'), 'mfa_enroll');
    expect(signupErrorCode('{error: mfa, message: Informe}'), 'mfa');
    expect(pagbankSignupMessage('mfa'), PartnerMessages.pagbankMfa);
    expect(
      pagbankSignupMessage('mfa_enroll'),
      PartnerMessages.pagbankMfaEnroll,
    );
  });

  testWidgets('cancelar o autenticador não desconecta', (tester) async {
    final server = MemoryPagbankServer()..link(accountId: _account);
    final repo = MemoryPagbankSignupRepository(server: server);
    await _pump(tester, repo);

    await tester.tap(find.byKey(PartnerKeys.pagbankAccountSwap));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankAccountSwapConfirm));
    await tester.pumpAndSettle();
    expect(find.byKey(PartnerKeys.withdrawalTotp), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaTitle), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(server.account.connected, isTrue);
    expect(find.byKey(PartnerKeys.pagbankAccountCard), findsOneWidget);
  });

  testWidgets('sem autenticador o connect pede o cadastro e não abre o link', (
    tester,
  ) async {
    final repo = MemoryPagbankSignupRepository();
    final opened = <Uri>[];
    final mfa = MemoryPartnerAccountMfa(enrolled: false);
    await _pump(tester, repo, opened: opened, mfa: mfa);

    await tester.tap(find.byKey(PartnerKeys.pagbankHaveAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupConnect));
    await tester.pumpAndSettle();

    expect(find.text(PartnerMessages.pagbankMfaEnrollTitle), findsOneWidget);
    expect(
      find.text(PartnerMessages.pagbankMfaEnrollPasswordBody),
      findsOneWidget,
    );
    expect(find.byKey(PartnerKeys.pagbankMfaSecret), findsNothing);
    expect(opened, isEmpty);
    expect(find.text(_account), findsNothing);

    await tester.tap(find.byKey(PartnerKeys.pagbankMfaEnrollStart));
    await tester.pumpAndSettle();
    expect(find.text('TESTSECRETO'), findsNothing);
    expect(find.text('Informe a senha de novo.'), findsOneWidget);

    await tester.enterText(
      find.byKey(PartnerKeys.withdrawalPassword),
      'senha-da-casa',
    );
    await tester.tap(find.byKey(PartnerKeys.pagbankMfaEnrollStart));
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.pagbankMfaEnrollBody), findsOneWidget);
    expect(find.text('TESTSECRETO'), findsOneWidget);
    expect(find.textContaining('ACCO_'), findsNothing);

    await tester.ensureVisible(find.byKey(PartnerKeys.withdrawalTotp));
    await tester.enterText(find.byKey(PartnerKeys.withdrawalTotp), '123456');
    await tester.tap(find.byKey(PartnerKeys.withdrawalConfirm));
    await tester.pumpAndSettle();
    expect(opened, [repo.connectUri]);
    expect(mfa.enrolled, isTrue);
    expect(mfa.notices, 1);
  });

  testWidgets('conta só Google pede o Google antes da chave', (tester) async {
    final repo = MemoryPagbankSignupRepository();
    final opened = <Uri>[];
    final mfa = MemoryPartnerAccountMfa(
      enrolled: false,
      googleOnlyAccount: true,
    );
    await _pump(tester, repo, opened: opened, mfa: mfa);

    await tester.tap(find.byKey(PartnerKeys.pagbankHaveAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupConnect));
    await tester.pumpAndSettle();

    expect(
      find.text(PartnerMessages.pagbankMfaEnrollGoogleBody),
      findsOneWidget,
    );
    expect(find.byKey(PartnerKeys.withdrawalPassword), findsNothing);
    expect(find.byKey(PartnerKeys.pagbankMfaSecret), findsNothing);
    expect(opened, isEmpty);

    await tester.tap(find.byKey(PartnerKeys.pagbankMfaGoogle));
    await tester.pumpAndSettle();
    expect(find.text('TESTSECRETO'), findsNothing);

    await tester.tap(find.byKey(PartnerKeys.pagbankMfaEnrollStart));
    await tester.pumpAndSettle();
    expect(find.text('TESTSECRETO'), findsOneWidget);
    expect(opened, isEmpty);
  });

  testWidgets('conta só Google com autenticador conecta sem senha', (
    tester,
  ) async {
    final repo = MemoryPagbankSignupRepository();
    final opened = <Uri>[];
    final mfa = MemoryPartnerAccountMfa(
      enrolled: true,
      googleOnlyAccount: true,
    );
    await _pump(tester, repo, opened: opened, mfa: mfa);

    await tester.tap(find.byKey(PartnerKeys.pagbankHaveAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupConnect));
    await tester.pumpAndSettle();

    expect(find.text(PartnerMessages.pagbankMfaGoogleBody), findsOneWidget);
    expect(find.byKey(PartnerKeys.withdrawalPassword), findsNothing);
    expect(find.byKey(PartnerKeys.withdrawalTotp), findsNothing);
    expect(opened, isEmpty);

    await tester.tap(find.byKey(PartnerKeys.pagbankMfaGoogle));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(find.byKey(PartnerKeys.withdrawalPassword), findsNothing);
    expect(find.byKey(PartnerKeys.withdrawalTotp), findsOneWidget);

    await tester.enterText(find.byKey(PartnerKeys.withdrawalTotp), '123456');
    await tester.tap(find.byKey(PartnerKeys.withdrawalConfirm));
    await tester.pumpAndSettle();
    expect(opened, [repo.connectUri]);
  });

  testWidgets('conta só Google com autenticador desconecta sem senha', (
    tester,
  ) async {
    final server = MemoryPagbankServer()..link(accountId: _account);
    final repo = MemoryPagbankSignupRepository(server: server);
    final mfa = MemoryPartnerAccountMfa(
      enrolled: true,
      googleOnlyAccount: true,
    );
    await _pump(tester, repo, mfa: mfa);

    await tester.tap(find.byKey(PartnerKeys.pagbankAccountSwap));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankAccountSwapConfirm));
    await tester.pumpAndSettle();
    expect(find.byKey(PartnerKeys.withdrawalPassword), findsNothing);
    expect(find.text(PartnerMessages.pagbankMfaGoogleBody), findsOneWidget);

    await tester.tap(find.byKey(PartnerKeys.pagbankMfaGoogle));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(PartnerKeys.withdrawalTotp), '123456');
    await tester.tap(find.byKey(PartnerKeys.withdrawalConfirm));
    await tester.pumpAndSettle();
    expect(server.account.connected, isFalse);
  });

  testWidgets('com autenticador o connect pede o código antes do link', (
    tester,
  ) async {
    final repo = MemoryPagbankSignupRepository();
    final opened = <Uri>[];
    await _pump(tester, repo, opened: opened);

    await tester.tap(find.byKey(PartnerKeys.pagbankHaveAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupConnect));
    await tester.pump();
    expect(opened, isEmpty);
    expect(find.byKey(PartnerKeys.withdrawalTotp), findsOneWidget);

    await enterPartnerMfa(tester);
    expect(opened, [repo.connectUri]);
  });
}

Future<void> _pump(
  WidgetTester tester,
  MemoryPagbankSignupRepository repo, {
  List<Uri>? opened,
  PartnerAccountMfa? mfa,
}) async {
  tester.view.physicalSize = const Size(500, 2200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        pagbankSignupRepositoryProvider.overrideWithValue(repo),
        if (mfa != null) partnerAccountMfaProvider.overrideWithValue(mfa),
      ],
      child: MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: [
              VenuePagbankSignupCard(
                venueId: 'casa',
                onOpen: opened?.add,
                receivesPayments: opened == null,
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
