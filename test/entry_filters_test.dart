import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/groups/domain/entry_filters.dart';

void main() {
  final now = DateTime(2026, 12, 27);

  test('grupo sem filtro aceita perfil vazio', () {
    expect(
      entryBlockReason(
        rules: GroupEntryRules.open,
        profile: const PlayProfile(),
        now: now,
      ),
      isNull,
    );
  });

  test('filtro de idade recusa quem não informou nascimento', () {
    expect(
      entryBlockReason(
        rules: const GroupEntryRules(minAge: 25, maxAge: 35),
        profile: const PlayProfile(),
        now: now,
      ),
      'entry_age_required',
    );
  });

  test('filtro de idade usa a data e respeita o mínimo de 18', () {
    expect(
      entryBlockReason(
        rules: const GroupEntryRules(minAge: 25),
        profile: PlayProfile(birthDate: DateTime(2004, 12, 28)),
        now: now,
      ),
      'entry_age_mismatch',
    );
    expect(
      entryBlockReason(
        rules: const GroupEntryRules(minAge: 18, maxAge: 40),
        profile: PlayProfile(birthDate: DateTime(1996, 1, 1)),
        now: now,
      ),
      isNull,
    );
  });

  test('gênero ausente ou prefiro não informar não entra em grupo filtrado', () {
    const rules = GroupEntryRules(genders: ['woman']);
    expect(
      entryBlockReason(rules: rules, profile: const PlayProfile(), now: now),
      'entry_gender_required',
    );
    expect(
      entryBlockReason(
        rules: rules,
        profile: const PlayProfile(gender: 'prefer_not'),
        now: now,
      ),
      'entry_gender_required',
    );
    expect(
      entryBlockReason(
        rules: rules,
        profile: const PlayProfile(gender: 'woman'),
        now: now,
      ),
      isNull,
    );
  });

  test('busca mostra grupo aberto e esconde o que não combina', () {
    const search = GroupSearchFilters(gender: 'woman', age: 30);
    expect(search.matches(GroupEntryRules.open), isTrue);
    expect(
      search.matches(const GroupEntryRules(genders: ['man'])),
      isFalse,
    );
    expect(
      search.matches(const GroupEntryRules(minAge: 25, maxAge: 35, genders: ['woman'])),
      isTrue,
    );
    expect(GroupSearchFilters.empty.matches(const GroupEntryRules(genders: ['man'])), isTrue);
  });

  test('faixa abaixo de 13 é inválida', () {
    expect(validateEntryRules(const GroupEntryRules(minAge: 12)), isNotNull);
    expect(validateEntryRules(const GroupEntryRules(minAge: 16)), isNull);
    expect(validateEntryRules(const GroupEntryRules(minAge: 30, maxAge: 20)), isNotNull);
    expect(validateEntryRules(GroupEntryRules.open), isNull);
  });
}
