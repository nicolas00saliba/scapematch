import 'package:flutter/material.dart';
import 'package:scapematch/core/sharing/external_url_launch.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';

/// Tela cheia quando a versão instalada ficou abaixo do mínimo.
class ForceUpdateScreen extends StatelessWidget {
  const ForceUpdateScreen({super.key, required this.minVersion, this.storeUrl});

  final String minVersion;
  final String? storeUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = storeUrl?.trim();
    final hasStore = url != null && url.isNotEmpty;
    return AppScaffold(
      key: AppKeys.forceUpdateScreen,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 48, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Atualize o app',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Esta versão do EscapeMatch não pode continuar. '
              'Atualize para a $minVersion ou mais nova.',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 28),
            if (hasStore)
              FilledButton(
                key: AppKeys.forceUpdateStore,
                onPressed: () => launchExternalUrl(Uri.parse(url)),
                child: const Text('Abrir a loja'),
              )
            else
              Text(
                'Abra a loja do aparelho e atualize o EscapeMatch.',
                style: theme.textTheme.bodyMedium,
              ),
          ],
        ),
      ),
    );
  }
}
