import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/community/domain/safety_messages.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/legal/legal_documents.dart';

void main() {
  test('a denúncia recusada fala em português, sem o texto cru', () {
    expect(
      reportFailureMessage(Exception('duplicate report')),
      'Você já denunciou esta pessoa neste grupo.',
    );
    expect(
      reportFailureMessage(Exception('too many reports')),
      'Você enviou denúncias demais nesta hora. Tente de novo mais tarde.',
    );
    expect(
      reportFailureMessage(Exception('not in group')),
      'Só dá para denunciar quem está neste grupo.',
    );
    expect(
      reportFailureMessage(Exception('PostgrestException(message: boom)')),
      'Não foi possível enviar a denúncia. Tente de novo.',
    );
    expect(
      reportFailureMessage(Exception('duplicate report')),
      isNot(contains('duplicate')),
    );
  });

  test('o bloqueio recusado fala em português', () {
    expect(
      blockFailureMessage('invalid user'),
      'Não dá para bloquear esta conta.',
    );
    expect(
      blockFailureMessage('user not found'),
      'Não encontramos essa pessoa.',
    );
    expect(
      blockFailureMessage('not authenticated'),
      'Entre na conta para bloquear.',
    );
    expect(blockFailureMessage('falhou'), GroupMessages.actionFailed);
    expect(
      blockFailureMessage('Você não pode bloquear a própria conta.'),
      'Você não pode bloquear a própria conta.',
    );
  });

  test('a privacidade diz que a denúncia fica depois da exclusão', () {
    expect(LegalDocuments.privacyBody, contains('para moderação'));
    expect(LegalDocuments.privacyBody, contains('mesmo depois da exclusão'));
  });
}
