import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/auth/data/google_oauth.dart';
import 'package:scapematch/features/groups/data/group_rpc_errors.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/social/data/supabase_social_repository.dart';
import 'package:scapematch/features/social/domain/social_models.dart';

void main() {
  test('limite de grupo chega em português na criação', () {
    expect(
      createGroupFailure(
        'P0001 Você atingiu o limite de grupos desta hora. Tente de novo mais tarde.',
      ),
      CreateGroupFailureReason.rateLimited,
    );
    expect(
      GroupMessages.createFailure(CreateGroupFailureReason.rateLimited),
      'Você atingiu o limite de grupos desta hora. Tente de novo mais tarde.',
    );
  });

  test('limite de indicação tem frase própria', () {
    expect(
      referralClaimMessage('rate_limited'),
      'Você atingiu o limite de códigos de indicação desta hora. Tente de novo mais tarde.',
    );
  });

  test('limite de amizade e de equipe não vaza o erro cru', () async {
    final social = SupabaseSocialRepository((function, args) async {
      throw Exception(
        'Você atingiu o limite de pedidos de amizade desta hora. Tente de novo mais tarde.',
      );
    });
    final friend = await social.requestByUsername(
      actorId: 'local',
      username: 'ana',
    );
    expect(
      friend,
      isA<SocialFailure>().having(
        (failure) => failure.message,
        'message',
        'Você atingiu o limite de pedidos de amizade desta hora. Tente de novo mais tarde.',
      ),
    );

    final crewSocial = SupabaseSocialRepository((function, args) async {
      throw Exception(
        'Você atingiu o limite de equipes desta hora. Tente de novo mais tarde.',
      );
    });
    final crew = await crewSocial.createCrew(
      actorId: 'local',
      name: 'Turma',
      friendIds: const ['amigo'],
    );
    expect(
      crew,
      isA<SocialFailure>().having(
        (failure) => failure.message,
        'message',
        'Você atingiu o limite de equipes desta hora. Tente de novo mais tarde.',
      ),
    );
  });
}
