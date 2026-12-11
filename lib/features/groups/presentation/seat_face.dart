import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/person_avatar.dart';
import 'package:scapematch/features/groups/domain/participant.dart';

/// Rosto da cadeira. Convidado usa a foto, se houver, ou as iniciais.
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
    final bytes = person.avatarBytes;
    final url = person.avatarUrl;
    ImageProvider<Object>? image;
    if (bytes != null && bytes.isNotEmpty) {
      image = MemoryImage(bytes);
    } else if (url != null && url.isNotEmpty) {
      image = NetworkImage(url);
    }
    final letter = person.displayName.trim().isEmpty
        ? '?'
        : person.displayName.trim()[0].toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: scheme.primaryContainer,
      foregroundColor: scheme.onPrimaryContainer,
      backgroundImage: image,
      child: image == null
          ? Text(
              letter,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: radius * 0.8,
              ),
            )
          : null,
    );
  }
}
