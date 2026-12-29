import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/groups/data/group_rpc_errors.dart';

void main() {
  test('bloqueio na lista de espera tem recado próprio em português', () {
    expect(
      waitlistError('blocked'),
      'Alguém deste grupo bloqueou a sua conta. Não dá para entrar na lista de espera.',
    );
    expect(waitlistError('already joined'), 'Você já está neste grupo.');
  });
}
