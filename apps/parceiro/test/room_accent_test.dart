import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/features/catalog/data/supabase_catalog_repository.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/escape_room.dart';
import 'package:scapematch/features/catalog/domain/room_accent.dart';
import 'package:scapematch/features/catalog/domain/room_category.dart';
import 'package:scapematch_parceiro/features/partner/data/supabase_partner_repository.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_palette.dart';

void main() {
  test('cores da agenda cabem no int4 e voltam iguais na leitura', () {
    expect(roomAccentInt4Max, 2147483647);
    expect(agendaPalette, hasLength(8));

    for (final color in agendaPalette) {
      final stored =
          roomTablePayload(
                name: 'Sala',
                theme: 'Uma história da casa.',
                category: RoomCategory.mystery,
                capacity: 6,
                minimumPlayers: 2,
                durationMinutes: 60,
                difficulty: Difficulty.medium,
                priceCents: 10900,
                accent: color,
              )['accent']!
              as int;

      expect(stored, greaterThan(0));
      expect(stored, lessThanOrEqualTo(2147483647));
      expect(stored, color & 0xFFFFFF);

      expect(roomFromRow(_row(stored)).accent, color);
      expect(roomFromRow(_row(color)).accent, color);
      expect(roomAccentFromColumn(color.toSigned(32)), color);
      expect(roomColor(_room(stored), 0), Color(color));
      expect(roomColor(_room(color), 0), Color(color));
    }

    expect(
      roomTablePayload(
        name: 'Sala',
        theme: 'Uma história da casa.',
        category: RoomCategory.mystery,
        capacity: 6,
        minimumPlayers: 2,
        durationMinutes: 60,
        difficulty: Difficulty.medium,
        priceCents: 10900,
        accent: 0,
      )['accent'],
      0,
    );
    expect(roomFromRow(_row(0)).accent, 0);
    expect(roomColor(_room(0), 0), Color(agendaPalette.first));
    expect(roomAccentFromColumn(4287248971), 0xFF8A3A4B);
    expect(agendaPalette, contains(0xFF8A3A4B));
  });
}

Map<String, Object> _row(int accent) => {'id': 'sala-1', 'accent': accent};

EscapeRoom _room(int accent) {
  return EscapeRoom(
    id: 'sala-1',
    houseId: 'casa-1',
    name: 'Sala',
    theme: 'Tema',
    category: RoomCategory.mystery,
    capacity: 6,
    durationMinutes: 60,
    difficulty: Difficulty.medium,
    priceCents: 10900,
    accent: accent,
  );
}
