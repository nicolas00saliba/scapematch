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

  test('erro de pedido de amizade chega em português', () async {
    Future<SocialFailure> fail(String status) async {
      final social = SupabaseSocialRepository((function, args) async => status);
      final result = await social.requestByUsername(
        actorId: 'local',
        username: 'ana',
      );
      return result as SocialFailure;
    }

    expect(
      (await fail('user_not_found')).message,
      'Não encontramos esse usuário.',
    );
    expect(
      (await fail('invite_not_found')).message,
      'Esse convite não existe.',
    );
    expect(
      (await fail('invalid_username')).message,
      'O usuário precisa ter de 3 a 20 letras, números ou _.',
    );
    expect(
      (await fail('cannot_friend_self')).message,
      'Você não pode adicionar a própria conta.',
    );
    expect((await fail('already_friends')).message, 'Vocês já são amigos.');
    expect(
      (await fail('already_requested')).message,
      'O pedido já foi enviado.',
    );
    expect(
      (await fail('relation friendships does not exist')).message,
      'Não foi possível enviar o pedido de amizade.',
    );

    final blocked = SupabaseSocialRepository((function, args) async {
      return 'user_not_found';
    });
    final blockedResult = await blocked.requestByInvite(
      actorId: 'local',
      code: 'abcd',
    );
    expect(
      (blockedResult as SocialFailure).message,
      'Não encontramos esse usuário.',
    );

    final unexpected = SupabaseSocialRepository((function, args) async {
      throw Exception('PostgrestException: JWT expired');
    });
    final unexpectedResult = await unexpected.requestByUsername(
      actorId: 'local',
      username: 'ana',
    );
    expect(
      (unexpectedResult as SocialFailure).message,
      'Não foi possível enviar o pedido de amizade.',
    );
  });
}
