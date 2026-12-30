import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/groups/data/supabase_group_repository.dart';

void main() {
  test('a linha pública não carrega conta nem pagamento', () {
    final row = publicMemberRow({
      'group_id': 'g1',
      'display_name': 'Ana',
      'avatar': 'https://example.com/a.jpg',
      'user_id': 'nao-deve-passar',
      'payment_status': 'paid',
    }, 0);

    expect(row['display_name'], 'Ana');
    expect(row['profile_avatar_url'], 'https://example.com/a.jpg');
    expect(row.containsKey('user_id'), isFalse);
    expect(row.containsKey('payment_status'), isFalse);
    expect(row.containsKey('refund_status'), isFalse);
    expect(row.containsKey('invited_by'), isFalse);

    final person = participantFromRow(row, localUserId: 'eu');
    expect(person.displayName, 'Ana');
    expect(person.userId, isNull);
    expect(person.isLocalUser, isFalse);
  });
}
