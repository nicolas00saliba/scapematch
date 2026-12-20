import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/catalog/domain/house_listing.dart';
import 'package:scapematch/features/catalog/presentation/house_cover.dart';
import 'package:scapematch_parceiro/features/partner/data/photo_picker.dart';
import 'package:scapematch_parceiro/features/partner/domain/partner_snapshot.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_cover.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_session.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Campo Capa da casa: envio, troca, remoção e prévia fiel.
class PartnerVenueCoverCard extends ConsumerStatefulWidget {
  const PartnerVenueCoverCard({super.key, required this.snapshot});

  final PartnerSnapshot snapshot;

  @override
  ConsumerState<PartnerVenueCoverCard> createState() =>
      _PartnerVenueCoverCardState();
}

class _PartnerVenueCoverCardState extends ConsumerState<PartnerVenueCoverCard> {
  var _busy = false;
  String? _error;
  Uint8List? _draft;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final house = widget.snapshot.house;
    final bytes = _draft ?? widget.snapshot.coverBytes;
    return Card(
      key: PartnerKeys.venueCoverCard,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              PartnerMessages.venueCoverTitle,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              PartnerMessages.venueCoverBody,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
            ),
            const SizedBox(height: 16),
            Text(
              PartnerMessages.venueCoverPreviewPhone,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            _Preview(
              key: PartnerKeys.venueCoverPreviewPhone,
              house: house,
              bytes: bytes,
              width: 360,
              desktop: false,
              assetPackage: 'scapematch',
            ),
            const SizedBox(height: 16),
            Text(
              PartnerMessages.venueCoverPreviewDesktop,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            _Preview(
              key: PartnerKeys.venueCoverPreviewDesktop,
              house: house,
              bytes: bytes,
              width: 560,
              desktop: true,
              assetPackage: 'scapematch',
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                key: PartnerKeys.venueCoverError,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  key: PartnerKeys.venueCoverPick,
                  onPressed: _busy ? null : _pick,
                  child: Text(
                    house.coverImagePath.isEmpty && bytes == null
                        ? PartnerMessages.venueCoverSend
                        : PartnerMessages.venueCoverReplace,
                  ),
                ),
                if (house.coverImagePath.isNotEmpty || bytes != null)
                  OutlinedButton(
                    key: PartnerKeys.venueCoverRemove,
                    onPressed: _busy ? null : _remove,
                    child: const Text(PartnerMessages.venueCoverRemove),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pick() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final picked = await ref.read(photoPickerProvider).pick();
      if (picked.photos.isEmpty) {
        setState(() => _error = picked.error);
        return;
      }
      final jpeg = picked.photos.first;
      final invalid = validateVenueCoverJpeg(jpeg);
      if (invalid != null) {
        setState(() => _error = invalid);
        return;
      }
      final error = await ref
          .read(partnerRepositoryProvider)
          .saveVenueCover(houseId: widget.snapshot.house.id, jpeg: jpeg);
      if (error != null) {
        setState(() => _error = error);
        return;
      }
      setState(() => _draft = jpeg);
      ref.read(partnerRevisionProvider.notifier).bump();
    } on RoomPhotoReadException catch (failure) {
      setState(() => _error = failure.message);
    } on Object {
      setState(() => _error = PartnerMessages.venueCoverSaveError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final error = await ref
          .read(partnerRepositoryProvider)
          .clearVenueCover(houseId: widget.snapshot.house.id);
      if (error != null) {
        setState(() => _error = error);
        return;
      }
      setState(() => _draft = null);
      ref.read(partnerRevisionProvider.notifier).bump();
    } on Object {
      setState(() => _error = PartnerMessages.venueCoverSaveError);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    super.key,
    required this.house,
    required this.bytes,
    required this.width,
    required this.desktop,
    this.assetPackage,
  });

  final EscapeHouse house;
  final Uint8List? bytes;
  final double width;
  final bool desktop;
  final String? assetPackage;

  @override
  Widget build(BuildContext context) {
    final height = houseCoverBannerHeight(width: width, desktop: desktop);
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: width,
        height: height,
        child: HouseCoverBanner(
          house: house,
          asset: houseCoverAssetOf(house),
          url: houseCoverUrlOf(house),
          bytes: bytes,
          assetPackage: 'scapematch',
        ),
      ),
    );
  }
}
