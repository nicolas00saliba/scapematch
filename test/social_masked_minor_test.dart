import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/social/data/supabase_social_repository.dart';
import 'package:scapematch/features/social/domain/social_models.dart';

/// O servidor devolve user_id e username nulos quando o outro é menor e
/// ainda não tem vínculo com quem olha (pedido pendente, convite de turma).
void main() {
  Future<SocialView> viewWith({
    required List<Map<String, dynamic>> friends,
    required List<Map<String, dynamic>> crews,
  }) {
    Future<dynamic> rpc(String function, Map<String, dynamic> args) async {
      return switch (function) {
        'list_my_friends' => friends,
        'list_my_crews' => crews,
        _ => 'codigo-1',
      };
    }

    return SupabaseSocialRepository(rpc).viewFor('eu', username: 'eu_mesmo');
  }

  test('pedido de menor sem vínculo chega sem id e sem username', () async {
    final view = await viewWith(
      friends: [
        {
          'friendship_id': 'f1',
          'user_id': null,
          'username': null,
          'display_name': 'Bia R.',
          'status': 'pending',
          'incoming': true,
          'avatar_url': null,
        },
        {
          'friendship_id': 'f2',
          'user_id': null,
          'username': null,
          'display_name': 'Nina C.',
          'status': 'pending',
          'incoming': false,
          'avatar_url': null,
        },
        {
          'friendship_id': 'f3',
          'user_id': 'u-bloq',
          'username': null,
          'display_name': 'Leo M.',
          'status': 'blocked',
          'incoming': false,
          'avatar_url': null,
        },
      ],
      crews: const [],
    );
    expect(view.incoming.single.userId, isEmpty);
    expect(view.incoming.single.username, isEmpty);
    expect(view.incoming.single.friendshipId, 'f1');
    expect(view.outgoing.single.userId, isNot('null'));
    expect(view.outgoing.single.userId, isEmpty);
    expect(view.blocked.single.userId, 'u-bloq');
    expect(view.blocked.single.username, isEmpty);
    expect(view.friendIds, isEmpty);
  });

  test('membro de turma sem id não vira companhia', () async {
    Map<String, dynamic> row(String? id, String name, String status) => {
      'crew_id': 'c1',
      'crew_name': 'Turma',
      'photo_path': null,
      'created_by': 'eu',
      'my_status': 'accepted',
      'member_id': id,
      'member_name': name,
      'member_username': id == null ? null : name.toLowerCase(),
      'member_status': status,
      'member_avatar_url': null,
    };
    final view = await viewWith(
      friends: const [],
      crews: [
        row('eu', 'Eu', 'accepted'),
        row('u-ana', 'Ana', 'accepted'),
        row(null, 'Bia R.', 'accepted'),
      ],
    );
    final crew = view.crews.single;
    expect(crew.people, hasLength(3));
    expect(crew.people.where((person) => person.userId == 'null'), isEmpty);
    expect(
      [for (final person in crew.companionsOf('eu')) person.userId],
      ['u-ana'],
    );
  });

  test('criador menor sem vínculo chega sem id e não vira "null"', () async {
    final view = await viewWith(
      friends: const [],
      crews: [
        {
          'crew_id': 'c2',
          'crew_name': 'Turma da Bia',
          'photo_path': null,
          'created_by': null,
          'my_status': 'invited',
          'member_id': null,
          'member_name': 'Bia R.',
          'member_username': null,
          'member_status': 'accepted',
          'member_avatar_url': null,
        },
      ],
    );
    final crew = view.crews.single;
    expect(crew.createdBy, isEmpty);
    expect(crew.iAmCreator, isFalse);
    expect(crew.people.single.userId, isEmpty);
    expect(crew.people.single.username, isEmpty);
  });
}
