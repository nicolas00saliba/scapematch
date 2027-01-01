import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/legal/legal_documents.dart';

void main() {
  final privacy = LegalDocuments.privacyBody;

  test('a política identifica a empresa e tem um encarregado de verdade', () {
    expect(privacy, contains('70.100.608/0001-73'));
    expect(privacy, contains('contato@escapematch.com.br'));
    expect(privacy, isNot(contains('exemplo.invalid')));
    expect(privacy, isNot(contains('placeholder')));
  });

  test('a política declara o CPF, o aparelho e os terceiros', () {
    expect(privacy, contains('CPF é pedido só para pagar'));
    expect(privacy, contains('identificador da instalação'));
    for (final provider in ['PagBank', 'Supabase', 'Cloudflare', 'Sentry']) {
      expect(privacy, contains(provider), reason: provider);
    }
    expect(privacy, contains('a partir de 13 anos'));
    expect(privacy, contains('mostra menos de 13 anos'));
    expect(privacy, contains('responsável legal'));
    expect(privacy, contains('não conferimos documento'));
    expect(privacy, contains('só o primeiro nome e a inicial do sobrenome, sem foto'));
    expect(privacy, isNot(contains('nem dados de cartão')));
  });

  test('a política descreve a exclusão e o que a lei manda guardar', () {
    expect(privacy, contains('Meus dados'));
    expect(privacy, contains('registro financeiro e fiscal'));
    expect(privacy, contains('reembolso a caminho'));
  });
}
