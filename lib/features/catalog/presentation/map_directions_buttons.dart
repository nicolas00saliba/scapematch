import 'package:flutter/material.dart';
import 'package:scapematch/core/sharing/external_places.dart';
import 'package:scapematch/core/sharing/external_url.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';

/// Google Maps e Waze lado a lado, com o mesmo alvo de toque.
class MapDirectionsButtons extends StatelessWidget {
  const MapDirectionsButtons({super.key, required this.query});

  final String query;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 48),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      foregroundColor: scheme.primary,
      side: BorderSide(color: scheme.outline),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: AppKeys.openMaps,
            style: style,
            onPressed: () => openExternalUrl(googleMapsUri(query)),
            icon: const Icon(Icons.map_outlined, size: 20),
            label: const Text(
              GroupMessages.openMaps,
              maxLines: 2,
              textAlign: TextAlign.center,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            key: AppKeys.openWaze,
            style: style,
            onPressed: () => openExternalUrl(wazeUri(query)),
            icon: const Icon(Icons.navigation_outlined, size: 20),
            label: const Text(
              GroupMessages.openWaze,
              maxLines: 2,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }
}
