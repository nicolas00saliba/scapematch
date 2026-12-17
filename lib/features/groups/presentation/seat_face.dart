import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/person_avatar.dart';
import 'package:scapematch/features/groups/domain/participant.dart';

/// Rosto da cadeira. Sem foto própria, o boneco branco.
class SeatFace extends StatelessWidget {
  const SeatFace({
    super.key,
    required this.person,
    this.radius = 18,
  });

  final Participant person;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return UserAvatar(
      name: person.displayName,
      radius: radius,
      imageUrl: person.isGuest ? null : person.avatarUrl,
    );
  }
}
