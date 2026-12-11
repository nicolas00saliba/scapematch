import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/person_avatar.dart';
import 'package:scapematch/features/groups/domain/participant.dart';

/// Rosto da cadeira. Convidado aparece sempre com as iniciais.
class SeatFace extends StatelessWidget {
  const SeatFace({
    super.key,
    required this.person,
    this.radius = 18,
    this.portrait,
  });

  final Participant person;
  final double radius;
  final int? portrait;

  @override
  Widget build(BuildContext context) {
    if (!person.isGuest) {
      return PersonAvatar(
        name: person.displayName,
        radius: radius,
        portrait: portrait,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final trimmed = person.displayName.trim();
    final letter = trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      child: Text(
        letter,
        style: TextStyle(fontWeight: FontWeight.w800, fontSize: radius * 0.8),
      ),
    );
  }
}
