import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';

void main() {
  test('diálogo de exclusão respeita o prazo e não promete exclusão tardia', () {
    final two = GroupMessages.deleteBodyFor(2);
    final six = GroupMessages.deleteBodyFor(6);
    expect(GroupMessages.deleteBody, two);
    expect(two, contains('até 2 horas antes'));
    expect(six, contains('até 6 horas antes'));
    expect(six, contains('valor cobrado'));
    expect(six, isNot(contains('EscapeMatch')));
    expect(six, isNot(contains('No instante exato')));
    expect(six, isNot(contains('mesmo que falte menos')));
    expect(six, isNot(contains('menos a taxa')));
    expect(two, isNot(contains('mesmo que falte menos')));
  });

  test('falha de exclusão usa o prazo do grupo e o padrão continua 2 h', () {
    expect(
      GroupMessages.deleteFailure(DeleteGroupFailureReason.tooCloseToDelete),
      'Exclusão bloqueada (menos de 2 h)',
    );
    expect(
      GroupMessages.deleteFailure(
        DeleteGroupFailureReason.tooCloseToDelete,
        hours: 2,
      ),
      GroupMessages.cannotDeleteYet,
    );
    expect(
      GroupMessages.deleteFailure(
        DeleteGroupFailureReason.tooCloseToDelete,
        hours: 6,
      ),
      'Exclusão bloqueada (menos de 6 h)',
    );
  });
}
