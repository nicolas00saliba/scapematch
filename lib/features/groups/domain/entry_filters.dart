/// Critérios opcionais de quem pode entrar num grupo.
///
/// Sem nenhum critério, o grupo continua aberto. A idade sai da data de
/// nascimento que o perfil já guarda; gênero, experiência, idioma e ritmo
/// são opcionais e só entram quando a pessoa escolhe informar.
class GroupEntryRules {
  const GroupEntryRules({
    this.minAge,
    this.maxAge,
    this.genders = const [],
    this.experiences = const [],
    this.languages = const [],
    this.playStyles = const [],
  });

  final int? minAge;
  final int? maxAge;
  final List<String> genders;
  final List<String> experiences;
  final List<String> languages;
  final List<String> playStyles;

  static const open = GroupEntryRules();

  bool get isOpen =>
      minAge == null &&
      maxAge == null &&
      genders.isEmpty &&
      experiences.isEmpty &&
      languages.isEmpty &&
      playStyles.isEmpty;

  /// Texto curto para o cartão e o detalhe. Vazio quando o grupo está aberto.
  String get summary {
    if (isOpen) return '';
    final parts = <String>[];
    if (minAge != null || maxAge != null) {
      if (minAge != null && maxAge != null) {
        parts.add('$minAge a $maxAge anos');
      } else if (minAge != null) {
        parts.add('a partir de $minAge anos');
      } else {
        parts.add('até $maxAge anos');
      }
    }
    if (genders.isNotEmpty) {
      parts.add(genders.map(genderLabel).join(', '));
    }
    if (experiences.isNotEmpty) {
      parts.add(experiences.map(experienceLabel).join(', '));
    }
    if (languages.isNotEmpty) {
      parts.add(languages.map(languageLabel).join(', '));
    }
    if (playStyles.isNotEmpty) {
      parts.add(playStyles.map(playStyleLabel).join(', '));
    }
    return parts.join(' · ');
  }

  Map<String, Object?> toJson() => {
    'min_age': minAge,
    'max_age': maxAge,
    'genders': genders,
    'experiences': experiences,
    'languages': languages,
    'play_styles': playStyles,
  };

  factory GroupEntryRules.fromRow(Map<String, dynamic> row) {
    return GroupEntryRules(
      minAge: _intOrNull(row['entry_min_age']),
      maxAge: _intOrNull(row['entry_max_age']),
      genders: _stringList(row['entry_genders']),
      experiences: _stringList(row['entry_experiences']),
      languages: _stringList(row['entry_languages']),
      playStyles: _stringList(row['entry_play_styles']),
    );
  }

  GroupEntryRules copyWith({
    Object? minAge = _keep,
    Object? maxAge = _keep,
    List<String>? genders,
    List<String>? experiences,
    List<String>? languages,
    List<String>? playStyles,
  }) {
    return GroupEntryRules(
      minAge: identical(minAge, _keep) ? this.minAge : minAge as int?,
      maxAge: identical(maxAge, _keep) ? this.maxAge : maxAge as int?,
      genders: genders ?? this.genders,
      experiences: experiences ?? this.experiences,
      languages: languages ?? this.languages,
      playStyles: playStyles ?? this.playStyles,
    );
  }
}

/// O que o perfil guarda para conferir a entrada. Nada disto vai para
/// outras pessoas: a lista do grupo não mostra idade nem gênero.
class PlayProfile {
  const PlayProfile({
    this.birthDate,
    this.gender,
    this.experience,
    this.language,
    this.playStyle,
  });

  final DateTime? birthDate;
  final String? gender;
  final String? experience;
  final String? language;
  final String? playStyle;

  int? ageOn(DateTime now) {
    final birth = birthDate;
    if (birth == null) return null;
    var age = now.year - birth.year;
    final hadBirthday =
        now.month > birth.month ||
        (now.month == birth.month && now.day >= birth.day);
    if (!hadBirthday) age -= 1;
    return age;
  }

  PlayProfile copyWith({
    Object? birthDate = _keep,
    Object? gender = _keep,
    Object? experience = _keep,
    Object? language = _keep,
    Object? playStyle = _keep,
  }) {
    return PlayProfile(
      birthDate: identical(birthDate, _keep)
          ? this.birthDate
          : birthDate as DateTime?,
      gender: identical(gender, _keep) ? this.gender : gender as String?,
      experience: identical(experience, _keep)
          ? this.experience
          : experience as String?,
      language: identical(language, _keep)
          ? this.language
          : language as String?,
      playStyle: identical(playStyle, _keep)
          ? this.playStyle
          : playStyle as String?,
    );
  }
}

/// Busca de quem está olhando grupos. Não é a regra de entrada: só esconde
/// da lista o grupo que não combina com o que a pessoa pediu.
class GroupSearchFilters {
  const GroupSearchFilters({
    this.age,
    this.gender,
    this.experience,
    this.language,
    this.playStyle,
  });

  final int? age;
  final String? gender;
  final String? experience;
  final String? language;
  final String? playStyle;

  static const empty = GroupSearchFilters();

  bool get isEmpty =>
      age == null &&
      gender == null &&
      experience == null &&
      language == null &&
      playStyle == null;

  /// Quantos critérios a busca está usando. A idade conta como um só.
  int get activeCount {
    var count = 0;
    if (age != null) count++;
    if (gender != null) count++;
    if (experience != null) count++;
    if (language != null) count++;
    if (playStyle != null) count++;
    return count;
  }

  bool matches(GroupEntryRules rules) {
    if (isEmpty) return true;
    if (rules.isOpen) return true;
    final wantedAge = age;
    if (wantedAge != null) {
      if (rules.minAge != null && wantedAge < rules.minAge!) return false;
      if (rules.maxAge != null && wantedAge > rules.maxAge!) return false;
    }
    if (!_allows(rules.genders, gender)) return false;
    if (!_allows(rules.experiences, experience)) return false;
    if (!_allows(rules.languages, language)) return false;
    if (!_allows(rules.playStyles, playStyle)) return false;
    return true;
  }
}

/// Por que a pessoa não entra. Nulo quando a regra deixa passar.
String? entryBlockReason({
  required GroupEntryRules rules,
  required PlayProfile profile,
  required DateTime now,
}) {
  if (rules.isOpen) return null;
  if (rules.minAge != null || rules.maxAge != null) {
    final age = profile.ageOn(now);
    if (age == null) return 'entry_age_required';
    if (age < 13) return 'menor de 13 anos';
    if (rules.minAge != null && age < rules.minAge!) {
      return 'entry_age_mismatch';
    }
    if (rules.maxAge != null && age > rules.maxAge!) {
      return 'entry_age_mismatch';
    }
  }
  final genderBlock = _fieldBlock(
    allowed: rules.genders,
    value: profile.gender,
    missing: 'entry_gender_required',
    mismatch: 'entry_gender_mismatch',
  );
  if (genderBlock != null) return genderBlock;
  final experienceBlock = _fieldBlock(
    allowed: rules.experiences,
    value: profile.experience,
    missing: 'entry_experience_required',
    mismatch: 'entry_experience_mismatch',
  );
  if (experienceBlock != null) return experienceBlock;
  final languageBlock = _fieldBlock(
    allowed: rules.languages,
    value: profile.language,
    missing: 'entry_language_required',
    mismatch: 'entry_language_mismatch',
  );
  if (languageBlock != null) return languageBlock;
  return _fieldBlock(
    allowed: rules.playStyles,
    value: profile.playStyle,
    missing: 'entry_style_required',
    mismatch: 'entry_style_mismatch',
  );
}

String? entryBlockMessage(String? code) {
  return switch (code) {
    'entry_age_required' => 'Este grupo pede a idade. Informe a data de nascimento no perfil. A data não aparece para as outras pessoas.',
    'entry_age_mismatch' => 'A idade do perfil não entra neste grupo.',
    'entry_gender_required' => 'Este grupo pede o gênero. Informe no perfil, se quiser. O dado fica só na sua conta.',
    'entry_gender_mismatch' => 'O gênero do perfil não entra neste grupo.',
    'entry_experience_required' =>
      'Este grupo pede a experiência com escape room. Informe no perfil.',
    'entry_experience_mismatch' =>
      'A experiência do perfil não entra neste grupo.',
    'entry_language_required' => 'Este grupo pede o idioma. Informe no perfil.',
    'entry_language_mismatch' => 'O idioma do perfil não entra neste grupo.',
    'entry_style_required' =>
      'Este grupo pede a preferência de jogo. Informe no perfil.',
    'entry_style_mismatch' =>
      'A preferência de jogo do perfil não entra neste grupo.',
    'menor de 13 anos' => 'A EscapeMatch é a partir de 13 anos.',
    'menor de 18 anos' => 'A EscapeMatch é a partir de 13 anos.',
    'responsavel_required' =>
      'De 13 a 17 anos, a conta precisa do responsável legal.',
    _ => null,
  };
}

const genderChoices = <(String, String)>[
  ('woman', 'Mulher'),
  ('man', 'Homem'),
  ('nonbinary', 'Não binário'),
  ('other', 'Outro'),
  ('prefer_not', 'Prefiro não informar'),
];

/// Gêneros aceitos no filtro do grupo. O perfil pode ficar em "prefiro não informar".
const groupGenderChoices = <(String, String)>[
  ('woman', 'Mulher'),
  ('man', 'Homem'),
  ('nonbinary', 'Não binário'),
  ('other', 'Outro'),
];

const experienceChoices = <(String, String)>[
  ('first_time', 'Primeira vez'),
  ('played_few', 'Já joguei algumas'),
  ('experienced', 'Experiente'),
];

const languageChoices = <(String, String)>[
  ('pt', 'Português'),
  ('en', 'Inglês'),
  ('es', 'Espanhol'),
  ('other', 'Outro'),
];

const playStyleChoices = <(String, String)>[
  ('relaxed', 'Tranquilo'),
  ('focused', 'Foco no desafio'),
  ('any', 'Tanto faz'),
];

String genderLabel(String id) => _label(genderChoices, id);
String experienceLabel(String id) => _label(experienceChoices, id);
String languageLabel(String id) => _label(languageChoices, id);
String playStyleLabel(String id) => _label(playStyleChoices, id);

/// Idade mínima do app. A faixa do grupo não desce disso.
const entryAgeFloor = 13;
const entryAgeCeiling = 99;

String? validateEntryRules(GroupEntryRules rules) {
  final minAge = rules.minAge;
  final maxAge = rules.maxAge;
  if (minAge != null && (minAge < entryAgeFloor || minAge > entryAgeCeiling)) {
    return 'A idade mínima fica entre 13 e 99.';
  }
  if (maxAge != null && (maxAge < entryAgeFloor || maxAge > entryAgeCeiling)) {
    return 'A idade máxima fica entre 13 e 99.';
  }
  if (minAge != null && maxAge != null && minAge > maxAge) {
    return 'A idade mínima não pode passar da máxima.';
  }
  if (!_known(rules.genders, groupGenderChoices) ||
      !_known(rules.experiences, experienceChoices) ||
      !_known(rules.languages, languageChoices) ||
      !_known(rules.playStyles, playStyleChoices)) {
    return 'Há um critério que o EscapeMatch não reconhece.';
  }
  return null;
}

/// Idade da busca. Campo vazio limpa só esse filtro.
sealed class SearchAgeInput {
  const SearchAgeInput();
}

final class SearchAgeCleared extends SearchAgeInput {
  const SearchAgeCleared();
}

final class SearchAgeValue extends SearchAgeInput {
  const SearchAgeValue(this.age);

  final int age;
}

final class SearchAgeInvalid extends SearchAgeInput {
  const SearchAgeInvalid(this.message);

  final String message;
}

SearchAgeInput parseSearchAge(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return const SearchAgeCleared();
  final age = int.tryParse(text);
  if (age == null || age < entryAgeFloor || age > entryAgeCeiling) {
    return const SearchAgeInvalid('A idade fica entre 13 e 99.');
  }
  return SearchAgeValue(age);
}

const _keep = Object();

bool _allows(List<String> allowed, String? wanted) {
  if (wanted == null || allowed.isEmpty) return true;
  return allowed.contains(wanted);
}

String? _fieldBlock({
  required List<String> allowed,
  required String? value,
  required String missing,
  required String mismatch,
}) {
  if (allowed.isEmpty) return null;
  if (value == null || value.isEmpty || value == 'prefer_not') return missing;
  if (!allowed.contains(value)) return mismatch;
  return null;
}

String _label(List<(String, String)> choices, String id) {
  for (final choice in choices) {
    if (choice.$1 == id) return choice.$2;
  }
  return id;
}

bool _known(List<String> values, List<(String, String)> choices) {
  final ids = {for (final choice in choices) choice.$1};
  for (final value in values) {
    if (!ids.contains(value)) return false;
  }
  return true;
}

int? _intOrNull(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item != null && item.toString().isNotEmpty) item.toString(),
  ];
}
