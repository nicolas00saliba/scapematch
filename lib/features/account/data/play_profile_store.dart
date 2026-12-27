import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Preferências opcionais do perfil usadas só para filtro de grupo.
///
/// A data de nascimento continua no cadastro. Estes campos podem ficar
/// vazios. Outras contas não leem isto.
abstract class PlayProfileStore {
  Future<PlayProfile> load(String userId, {DateTime? birthDate});

  Future<void> save(String userId, PlayProfile profile);
}

class MemoryPlayProfileStore implements PlayProfileStore {
  final Map<String, PlayProfile> _byUser = {};

  @override
  Future<PlayProfile> load(String userId, {DateTime? birthDate}) async {
    final saved = _byUser[userId] ?? const PlayProfile();
    return saved.copyWith(birthDate: birthDate ?? saved.birthDate);
  }

  @override
  Future<void> save(String userId, PlayProfile profile) async {
    _byUser[userId] = profile;
  }
}

class SupabasePlayProfileStore implements PlayProfileStore {
  SupabasePlayProfileStore(this.client);

  final SupabaseClient client;

  @override
  Future<PlayProfile> load(String userId, {DateTime? birthDate}) async {
    try {
      final row = await client
          .from('profiles')
          .select(
            'birth_date, gender, escape_experience, play_language, play_style',
          )
          .eq('id', userId)
          .maybeSingle();
      if (row == null) {
        return PlayProfile(birthDate: birthDate);
      }
      final birth = row['birth_date'];
      return PlayProfile(
        birthDate: birth == null
            ? birthDate
            : DateTime.tryParse(birth.toString()) ?? birthDate,
        gender: row['gender'] as String?,
        experience: row['escape_experience'] as String?,
        language: row['play_language'] as String?,
        playStyle: row['play_style'] as String?,
      );
    } on Object {
      return PlayProfile(birthDate: birthDate);
    }
  }

  @override
  Future<void> save(String userId, PlayProfile profile) async {
    await client
        .from('profiles')
        .update({
          'gender': profile.gender,
          'escape_experience': profile.experience,
          'play_language': profile.language,
          'play_style': profile.playStyle,
        })
        .eq('id', userId);
  }
}

PlayProfileStore playProfileStoreForBackend() {
  if (!scapeUsesLiveBackend) {
    return MemoryPlayProfileStore();
  }
  return SupabasePlayProfileStore(scapeSupabase);
}
