import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_account_loader.dart';

void main() {
  group('partnerInviteIdFromRpc', () {
    test('convite válido devolve o id', () {
      expect(
        partnerInviteIdFromRpc([
          {
            'valid': true,
            'badge': 'Parceira Fundadora',
            'invite_id': 'c0de0000-0000-4000-8000-000000000001',
          },
        ]),
        'c0de0000-0000-4000-8000-000000000001',
      );
    });

    test('aceita uma linha solta, sem lista', () {
      expect(
        partnerInviteIdFromRpc({'valid': true, 'invite_id': 'abc'}),
        'abc',
      );
    });

    test('convite inválido, inativo ou inexistente não devolve id', () {
      expect(
        partnerInviteIdFromRpc([
          {'valid': false, 'badge': null, 'invite_id': null},
        ]),
        isNull,
      );
      expect(
        partnerInviteIdFromRpc({'valid': false, 'invite_id': 'abc'}),
        isNull,
      );
    });

    test('resposta vazia ou estranha não devolve id', () {
      expect(partnerInviteIdFromRpc(null), isNull);
      expect(partnerInviteIdFromRpc(<Object?>[]), isNull);
      expect(partnerInviteIdFromRpc('valid'), isNull);
      expect(partnerInviteIdFromRpc({'valid': true}), isNull);
      expect(partnerInviteIdFromRpc({'valid': true, 'invite_id': ''}), isNull);
    });
  });

  test('o limite de tentativas tem mensagem própria', () {
    expect(partnerInviteTooManyAttempts, contains('Muitas tentativas'));
    expect(partnerInviteTooManyAttempts, isNot(contains('não encontrado')));
  });

  test('o app do Parceiro não lê partner_invites direto', () {
    final offenders = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.readAsStringSync().contains("'partner_invites'")) {
        offenders.add(file.path);
      }
    }
    expect(offenders, isEmpty);
  });
}
