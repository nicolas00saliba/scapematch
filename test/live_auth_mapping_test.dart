import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/auth/data/auth_messages.dart';
import 'package:scapematch/features/groups/data/group_rpc_errors.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/legal/legal_documents.dart';
import 'package:scapematch/features/news/data/supabase_news_repository.dart';
import 'package:scapematch/features/news/domain/news_item.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('auth errors stay in Portuguese', () {
    expect(
      authErrorMessage(
        const AuthException('Invalid login credentials'),
        fallback: 'falha',
      ),
      'E-mail ou senha não conferem.',
    );
    expect(
      authErrorMessage(
        const AuthException('User already registered'),
        fallback: 'falha',
      ),
      'Esse e-mail já tem conta. Entre com ele.',
    );
    expect(
      authErrorMessage(Exception('socket'), fallback: 'sem rede'),
      'Sem conexão. Tente de novo.',
    );
    expect(
      authErrorMessage(
        const AuthException('Auth session missing!', code: 'session_missing'),
        fallback: 'falha',
      ),
      passwordRecoverySessionMessage,
    );
    expect(
      authErrorMessage(
        const AuthException(
          'Email link is invalid or has expired',
          code: 'otp_expired',
        ),
        fallback: 'falha',
      ),
      passwordRecoverySessionMessage,
    );
    expect(
      authErrorMessage(
        const AuthException(
          'New password should be different from the old password.',
          code: 'same_password',
        ),
        fallback: 'falha',
      ),
      passwordRecoverySameMessage,
    );
  });

  test('group function errors map to the screen reasons', () {
    expect(
      createGroupFailure('below room minimum'),
      CreateGroupFailureReason.belowRoomMinimum,
    );
    expect(
      createGroupFailure('duplicate session'),
      CreateGroupFailureReason.duplicateSession,
    );
    expect(joinFailure('group full'), JoinFailureReason.full);
    expect(joinFailure('offer expired'), JoinFailureReason.offerExpired);
    expect(joinFailure('seat reserved'), JoinFailureReason.seatReserved);
    expect(
      joinFailure('O prazo deste grupo acabou'),
      JoinFailureReason.deadlinePassed,
    );
    expect(
      joinFailure('P0001 birth_date_required'),
      JoinFailureReason.birthDateRequired,
    );
    expect(joinFailure('menor de 18 anos'), JoinFailureReason.under18);
    expect(
      createGroupFailure('birth_date_required'),
      CreateGroupFailureReason.birthDateRequired,
    );
    expect(
      createGroupFailure('menor de 18 anos'),
      CreateGroupFailureReason.under18,
    );
    expect(
      authErrorMessage(Exception('nascimento ja definido'), fallback: 'falha'),
      'A data de nascimento já foi definida e não pode ser alterada.',
    );
    expect(
      editFailure('exceeds room capacity'),
      EditGroupFailureReason.exceedsRoomCapacity,
    );
    expect(
      deleteFailure('too close to delete'),
      DeleteGroupFailureReason.tooCloseToDelete,
    );
    expect(waitlistError('already joined'), 'Você já está neste grupo.');
    expect(
      GroupMessages.joinFailure(JoinFailureReason.birthDateRequired),
      GroupMessages.birthDateRequiredToJoin,
    );
    expect(
      GroupMessages.createFailure(CreateGroupFailureReason.birthDateRequired),
      GroupMessages.birthDateRequiredToCreate,
    );
    expect(
      GroupMessages.joinFailure(JoinFailureReason.under18),
      LegalDocuments.under18,
    );
    expect(
      partyFailure('P0001 birth_date_required'),
      JoinFailureReason.companionBirthDateRequired,
    );
    expect(
      partyCreateFailure('birth_date_required'),
      CreateGroupFailureReason.companionBirthDateRequired,
    );
    expect(
      GroupMessages.joinFailure(JoinFailureReason.companionBirthDateRequired),
      GroupMessages.companionBirthDateRequiredToJoin,
    );
    expect(
      GroupMessages.createFailure(
        CreateGroupFailureReason.companionBirthDateRequired,
      ),
      GroupMessages.companionBirthDateRequiredToCreate,
    );
  });

  test('news categories use the database names', () {
    expect(newsCategoryOf('new_room'), NewsCategory.newRoom);
    expect(newsCategoryOf('promotion'), NewsCategory.promotion);
    expect(newsSourceOf('instagram'), NewsSourceKind.instagram);
  });
}
