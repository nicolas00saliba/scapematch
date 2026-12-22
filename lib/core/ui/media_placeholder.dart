import 'package:flutter/material.dart';

/// O que o espaço vazio representa.
enum MediaPlaceholderKind { person, room, house, crew }

/// Fundo neutro e ícone branco. O mesmo desenho cobre perfil, sala e casa
/// quando não há foto real ou quando a foto não carrega.
class MediaPlaceholder extends StatelessWidget {
  const MediaPlaceholder({
    super.key,
    required this.kind,
    this.semanticLabel,
    this.iconSize = 28,
  });

  final MediaPlaceholderKind kind;
  final String? semanticLabel;
  final double iconSize;

  /// Papel quente, um passo abaixo de `#e7e1d6`, para o círculo ler no tema claro.
  static const fill = Color(0xFFD4CDC2);

  static const iconColor = Color(0xFFFFFFFF);

  @override
  Widget build(BuildContext context) {
    final label = semanticLabel;
    return Semantics(
      label: label,
      image: label != null && label.isNotEmpty,
      child: ColoredBox(
        color: fill,
        child: Center(
          child: Icon(_icon(kind), size: iconSize, color: iconColor),
        ),
      ),
    );
  }

  IconData _icon(MediaPlaceholderKind kind) {
    return switch (kind) {
      MediaPlaceholderKind.person => Icons.person,
      MediaPlaceholderKind.room => Icons.meeting_room_outlined,
      MediaPlaceholderKind.house => Icons.home_outlined,
      MediaPlaceholderKind.crew => Icons.groups_outlined,
    };
  }
}
