import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';
import 'package:scapematch/core/imaging/stock_photo.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';

/// Capa institucional: fundo da marca e a logo da casa no centro.
/// Sem logo, as iniciais. Nunca usa foto de sala.
class HouseInstitutionalCover extends StatelessWidget {
  const HouseInstitutionalCover({
    super.key,
    required this.house,
    this.logoSize = 88,
    this.assetPackage,
  });

  final EscapeHouse house;
  final double logoSize;
  final String? assetPackage;

  static const brandFill = Color(0xFF0F4C4A);

  @override
  Widget build(BuildContext context) {
    final logo = realPhotoAsset(house.logoAsset);
    return ColoredBox(
      key: const Key('house-institutional-cover'),
      color: brandFill,
      child: Center(
        child: logo.isEmpty
            ? Text(
                houseInitials(house.name),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 36,
                  letterSpacing: 1.2,
                ),
              )
            : HouseLogo(
                asset: logo,
                onDark: true,
                size: logoSize,
                package: assetPackage,
              ),
      ),
    );
  }
}

/// Banner da casa: capa própria (asset ou Storage) ou a institucional.
class HouseCoverBanner extends StatelessWidget {
  const HouseCoverBanner({
    super.key,
    required this.house,
    this.asset = '',
    this.url = '',
    this.bytes,
    this.assetPackage,
  });

  final EscapeHouse house;
  final String asset;
  final String url;
  final List<int>? bytes;
  final String? assetPackage;

  @override
  Widget build(BuildContext context) {
    final local = realPhotoAsset(asset);
    final remote = url.startsWith('https://') ? url : '';
    final memory = bytes;
    final hasCover =
        (memory != null && memory.isNotEmpty) ||
        remote.isNotEmpty ||
        local.isNotEmpty;
    if (!hasCover) {
      return HouseInstitutionalCover(house: house, assetPackage: assetPackage);
    }
    final keepFull = local.endsWith('60minutos-cover.jpg');
    final photo = ScapePhoto(
      asset: local,
      url: remote,
      bytes: memory == null ? null : Uint8List.fromList(memory),
      semanticLabel: house.name,
      placeholder: MediaPlaceholderKind.house,
      assetPackage: assetPackage,
      fit: keepFull ? BoxFit.contain : BoxFit.cover,
    );
    if (!keepFull) return photo;
    return ColoredBox(color: const Color(0xFF000000), child: photo);
  }
}
