import 'package:flutter/material.dart';
import 'package:scapematch/core/imaging/avatar_url.dart';
import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/core/ui/capped_decode.dart';
import 'package:scapematch/core/ui/capped_network.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';

/// Foto da pessoa, ou o boneco branco quando não há foto válida.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.radius = 14,
    this.imageUrl,
    this.image,
  });

  final String name;
  final double radius;

  /// URL https da foto. Vazia, nula ou que não carrega vira o boneco.
  final String? imageUrl;

  /// Provedor já montado. Os testes usam para simular falha de rede.
  final ImageProvider? image;

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    final url = trustedAvatarUrl(imageUrl) ?? '';
    final provider = image ??
        (url.isNotEmpty
            ? cappedNetworkImage(
                url,
                maxWidth: photoDecodeWidth(
                  size,
                  MediaQuery.devicePixelRatioOf(context),
                ),
              )
            : null);
    return Semantics(
      label: name,
      image: true,
      child: SizedBox(
        width: size,
        height: size,
        child: ClipOval(
          child: provider == null
              ? MediaPlaceholder(
                  kind: MediaPlaceholderKind.person,
                  iconSize: radius,
                )
              : Image(
                  image: provider,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (context, error, stackTrace) {
                    return MediaPlaceholder(
                      kind: MediaPlaceholderKind.person,
                      iconSize: radius,
                    );
                  },
                ),
        ),
      ),
    );
  }
}

/// Nome antigo do avatar. O retrato sorteado por nome saiu.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    this.radius = 14,
    this.imageUrl,
    this.image,
    this.portrait,
  });

  final String name;
  final double radius;
  final String? imageUrl;
  final ImageProvider? image;

  /// Ignorado. Existia para escolher um rosto de banco de imagens.
  final int? portrait;

  @override
  Widget build(BuildContext context) {
    final url = imageUrl;
    return UserAvatar(
      name: name,
      radius: radius,
      imageUrl: url != null && isGenericStockAsset(url) ? null : url,
      image: image,
    );
  }
}
