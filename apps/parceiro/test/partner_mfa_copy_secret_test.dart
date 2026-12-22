import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch_parceiro/features/partner/data/pagbank_signup_repository.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_account_mfa.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/venue_pagbank_signup_card.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

void main() {
  late List<String?> clipboard;

  setUp(() {
    clipboard = <String?>[];
  });

  void mockClipboard(WidgetTester tester, {bool fail = false}) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          if (fail) {
            throw PlatformException(code: 'copy_failed');
          }
          clipboard.add((call.arguments as Map)['text'] as String?);
        }
        return null;
      },
    );
    addTearDown(() {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
    });
  }

  Future<void> openSecret(WidgetTester tester, {Size? size}) async {
    tester.view.physicalSize = size ?? const Size(500, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pagbankSignupRepositoryProvider.overrideWithValue(
            MemoryPagbankSignupRepository(),
          ),
          partnerAccountMfaProvider.overrideWithValue(
            MemoryPartnerAccountMfa(enrolled: false),
          ),
        ],
        child: MaterialApp(
          theme: buildAppTheme(Brightness.light),
          home: Scaffold(
            body: ListView(
              children: const [
                VenuePagbankSignupCard(
                  venueId: 'casa',
                  receivesPayments: false,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankHaveAccount));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupConnect));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(PartnerKeys.withdrawalPassword),
      'senha-da-casa',
    );
    await tester.tap(find.byKey(PartnerKeys.pagbankMfaEnrollStart));
    await tester.pumpAndSettle();
    expect(find.text('TESTSECRETO'), findsOneWidget);
  }

  testWidgets('botão Copiar ao lado da chave copia e avisa "Código copiado"', (
    tester,
  ) async {
    mockClipboard(tester);
    await openSecret(tester);

    expect(find.byKey(PartnerKeys.pagbankMfaCopySecret), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaCopySecret), findsOneWidget);
    expect(find.byKey(PartnerKeys.pagbankMfaCopied), findsNothing);

    // A chave continua selecionável.
    expect(
      tester.widget(find.byKey(PartnerKeys.pagbankMfaSecret)),
      isA<SelectableText>(),
    );

    await tester.ensureVisible(find.byKey(PartnerKeys.pagbankMfaCopySecret));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankMfaCopySecret));
    await tester.pumpAndSettle();

    expect(clipboard, ['TESTSECRETO']);
    expect(find.byKey(PartnerKeys.pagbankMfaCopied), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankMfaSecretCopied), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(PartnerKeys.pagbankMfaEnroll),
        matching: find.byKey(PartnerKeys.pagbankMfaCopied),
      ),
      findsOneWidget,
    );
    // O diálogo continua aberto para digitar o código de 6 dígitos.
    expect(find.byKey(PartnerKeys.withdrawalTotp), findsOneWidget);
  });

  testWidgets('se a cópia falhar, avisa para selecionar a chave', (
    tester,
  ) async {
    mockClipboard(tester, fail: true);
    await openSecret(tester);

    await tester.ensureVisible(find.byKey(PartnerKeys.pagbankMfaCopySecret));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PartnerKeys.pagbankMfaCopySecret));
    await tester.pumpAndSettle();

    expect(clipboard, isEmpty);
    expect(
      find.text(PartnerMessages.pagbankMfaSecretCopyFailed),
      findsOneWidget,
    );
    expect(find.text(PartnerMessages.pagbankMfaSecretCopied), findsNothing);
  });

  testWidgets('em tela estreita de celular o botão Copiar não estoura', (
    tester,
  ) async {
    mockClipboard(tester);
    await openSecret(tester, size: const Size(320, 640));

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byKey(PartnerKeys.pagbankMfaCopySecret));
    await tester.pumpAndSettle();
    final button = tester.getRect(find.byKey(PartnerKeys.pagbankMfaCopySecret));
    expect(button.right, lessThanOrEqualTo(320));
    await tester.tap(find.byKey(PartnerKeys.pagbankMfaCopySecret));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(PartnerMessages.pagbankMfaSecretCopied), findsOneWidget);
  });
}
