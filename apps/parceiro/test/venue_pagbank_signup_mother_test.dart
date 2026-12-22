import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch_parceiro/features/partner/data/pagbank_signup_repository.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/venue_pagbank_signup_card.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

void main() {
  test('mensagens separam campo, indisponível e falha temporária', () {
    expect(pagbankSignupMessage('mae'), 'Confira o nome da mãe.');
    expect(
      pagbankSignupMessage('pagbank_campo_mae'),
      'Confira o nome da mãe.',
    );
    expect(
      pagbankSignupMessage('pagbank_cadastro_indisponivel'),
      'A criação de conta PagBank não está disponível agora.',
    );
    expect(
      pagbankSignupMessage('pagbank_unavailable'),
      'A PagBank não concluiu o cadastro. Tente de novo em instantes.',
    );
    expect(
      pagbankSignupMessage('atualizar_pagina'),
      'Atualize a página para continuar o cadastro da conta PagBank.',
    );
    expect(
      PartnerMessages.pagbankSignupBcProtege,
      'Se o BC Protege+ estiver ativado no CNPJ ou no CPF dos sócios e representantes, desative em Meu BC, no site do Banco Central, antes de abrir a conta. Quem já tem conta PagBank pode só conectar.',
    );
    expect(
      signupFailureCode({
        'error': 'pagbank_campo',
        'field': 'mae',
      }),
      'pagbank_campo_mae',
    );
  });

  testWidgets('formulário pede o nome da mãe e envia no cadastro', (
    tester,
  ) async {
    final repo = MemoryPagbankSignupRepository(apiEnabled: true);
    await _pump(tester, repo);
    await tester.tap(find.byKey(PartnerKeys.pagbankNoAccount));
    await tester.pumpAndSettle();
    await _openPersonStep(tester);

    expect(find.text('Nome da mãe'), findsOneWidget);
    expect(find.byKey(PartnerKeys.pagbankSignupMother), findsOneWidget);

    await tester.tap(find.byKey(PartnerKeys.pagbankSignupContinue));
    await tester.pumpAndSettle();
    expect(find.text('Confira o nome da mãe.'), findsOneWidget);

    await _fillFromPerson(tester);
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupSubmit));
    await tester.pumpAndSettle();
    expect(repo.created, hasLength(1));
    expect(repo.created.single.motherName, 'Maria Souza');
    expect(repo.created.single.toCreateJson('casa')['mother_name'], 'Maria Souza');
  });

  testWidgets('400 de campo preserva o digitado e oferece Entrar no PagBank', (
    tester,
  ) async {
    final repo = MemoryPagbankSignupRepository(
      apiEnabled: true,
      createError: const PagbankSignupException('pagbank_campo_mae'),
    );
    await _pump(tester, repo);
    await tester.tap(find.byKey(PartnerKeys.pagbankNoAccount));
    await tester.pumpAndSettle();
    await _fillAll(tester);
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupSubmit));
    await tester.pumpAndSettle();

    expect(find.text('Confira o nome da mãe.'), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankHaveAccount), findsOneWidget);
    expect(find.byKey(PartnerKeys.pagbankSignupEnterExisting), findsOneWidget);
    expect(find.byKey(PartnerKeys.pagbankSignupBcProtege), findsNothing);
    expect(find.text('Rua das Salas'), findsOneWidget);
    expect(find.byKey(PartnerKeys.pagbankSignupForm), findsOneWidget);

    await tester.tap(find.byKey(PartnerKeys.pagbankSignupEnterExisting));
    await tester.pumpAndSettle();
    expect(find.text(PartnerMessages.pagbankConnectTitle), findsOneWidget);
  });

  testWidgets('401 ou 403 oferece Entrar no PagBank e não pede para tentar de novo', (
    tester,
  ) async {
    final repo = MemoryPagbankSignupRepository(
      apiEnabled: true,
      createError: const PagbankSignupException(
        'pagbank_cadastro_indisponivel',
      ),
    );
    await _pump(tester, repo);
    await tester.tap(find.byKey(PartnerKeys.pagbankNoAccount));
    await tester.pumpAndSettle();
    await _fillAll(tester);
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupSubmit));
    await tester.pumpAndSettle();

    expect(
      find.text('A criação de conta PagBank não está disponível agora.'),
      findsOneWidget,
    );
    expect(
      find.text('A PagBank não concluiu o cadastro. Tente de novo em instantes.'),
      findsNothing,
    );
    expect(find.byKey(PartnerKeys.pagbankSignupEnterExisting), findsOneWidget);
    expect(find.byKey(PartnerKeys.pagbankSignupBcProtege), findsOneWidget);
    expect(find.text(PartnerMessages.pagbankSignupBcProtege), findsOneWidget);
    expect(find.text('ana@casa.example'), findsNothing);
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupBack));
    await tester.pumpAndSettle();
    expect(find.text('Ana Souza'), findsOneWidget);
    expect(find.text('Maria Souza'), findsOneWidget);
  });

  testWidgets('falha temporária pede para tentar de novo e guarda o formulário', (
    tester,
  ) async {
    final repo = MemoryPagbankSignupRepository(
      apiEnabled: true,
      createError: const PagbankSignupException('pagbank_unavailable'),
    );
    await _pump(tester, repo);
    await tester.tap(find.byKey(PartnerKeys.pagbankNoAccount));
    await tester.pumpAndSettle();
    await _fillAll(tester);
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupSubmit));
    await tester.pumpAndSettle();

    expect(
      find.text('A PagBank não concluiu o cadastro. Tente de novo em instantes.'),
      findsOneWidget,
    );
    expect(find.byKey(PartnerKeys.pagbankSignupEnterExisting), findsNothing);
    expect(find.byKey(PartnerKeys.pagbankSignupBcProtege), findsNothing);
    expect(find.text('Rua das Salas'), findsOneWidget);
  });

  testWidgets('400 sem campo identificado mostra o aviso do BC Protege+', (
    tester,
  ) async {
    final repo = MemoryPagbankSignupRepository(
      apiEnabled: true,
      createError: const PagbankSignupException('pagbank_campo'),
    );
    await _pump(tester, repo);
    await tester.tap(find.byKey(PartnerKeys.pagbankNoAccount));
    await tester.pumpAndSettle();
    await _fillAll(tester);
    await tester.tap(find.byKey(PartnerKeys.pagbankSignupSubmit));
    await tester.pumpAndSettle();

    expect(
      find.text('A PagBank recusou um dado do cadastro. Confira os dados informados.'),
      findsOneWidget,
    );
    expect(find.text(PartnerMessages.pagbankSignupBcProtege), findsOneWidget);
    expect(find.byKey(PartnerKeys.pagbankSignupEnterExisting), findsOneWidget);
    expect(find.text('Rua das Salas'), findsOneWidget);
  });
}

Future<void> _pump(
  WidgetTester tester,
  MemoryPagbankSignupRepository repo,
) async {
  tester.view.physicalSize = const Size(500, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [pagbankSignupRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: [
              VenuePagbankSignupCard(
                venueId: 'casa',
                today: () => DateTime.utc(2026, 11, 24),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openPersonStep(WidgetTester tester) async {
  await _type(tester, PartnerKeys.pagbankSignupDocument, '52998224725');
  await tester.ensureVisible(find.byKey(PartnerKeys.pagbankSignupContinue));
  await tester.tap(find.byKey(PartnerKeys.pagbankSignupContinue));
  await tester.pumpAndSettle();
  await _type(tester, PartnerKeys.pagbankSignupCompany, 'Casa Escape');
  await _type(tester, PartnerKeys.pagbankSignupName, 'Ana Souza');
  await _type(tester, PartnerKeys.pagbankSignupBirth, '1991-10-10');
  await _type(tester, PartnerKeys.pagbankSignupPhone, '11987654321');
  await _type(tester, PartnerKeys.pagbankSignupEmail, 'ana@casa.example');
  final category = find.byKey(PartnerKeys.pagbankSignupCategory);
  await tester.ensureVisible(category);
  await tester.tap(category);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Serviços de recreação e lazer').last);
  await tester.pumpAndSettle();
}

Future<void> _fillFromPerson(WidgetTester tester) async {
  await _type(tester, PartnerKeys.pagbankSignupMother, 'Maria Souza');
  await tester.ensureVisible(find.byKey(PartnerKeys.pagbankSignupContinue));
  await tester.tap(find.byKey(PartnerKeys.pagbankSignupContinue));
  await tester.pumpAndSettle();
  await _type(tester, PartnerKeys.pagbankSignupStreet, 'Rua das Salas');
  await _type(tester, PartnerKeys.pagbankSignupNumber, '10');
  await _type(tester, PartnerKeys.pagbankSignupLocality, 'Centro');
  await _type(tester, PartnerKeys.pagbankSignupCity, 'Curitiba');
  await _type(tester, PartnerKeys.pagbankSignupPostal, '80010010');
  await _type(tester, PartnerKeys.pagbankSignupRegion, 'PR');
  await tester.ensureVisible(find.byKey(PartnerKeys.pagbankSignupTerms));
  await tester.tap(find.byKey(PartnerKeys.pagbankSignupTerms));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(PartnerKeys.pagbankSignupSubmit));
}

Future<void> _fillAll(WidgetTester tester) async {
  await _openPersonStep(tester);
  await _fillFromPerson(tester);
}

Future<void> _type(WidgetTester tester, Key key, String value) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.enterText(find.byKey(key), value);
}
