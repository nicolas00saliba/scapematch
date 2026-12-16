import 'package:flutter/material.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/sharing/external_url_launch.dart';
import 'package:scapematch/core/sharing/public_origins.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/features/legal/legal_documents.dart';

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.document});

  final String document;

  @override
  Widget build(BuildContext context) {
    final (title, body) = switch (document) {
      'privacidade' => (
        LegalDocuments.privacyTitle,
        LegalDocuments.privacyBody,
      ),
      'reembolso' => (LegalDocuments.refundTitle, LegalDocuments.refundBody),
      _ => (LegalDocuments.termsTitle, LegalDocuments.termsBody),
    };
    final theme = Theme.of(context);
    final status = ScapeStatusColors.of(context);
    return AppScaffold(
      desktopMaxWidth: AppScaffold.readingMax,
      appBar: AppBar(leading: const ScapeBackButton(), title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Text(
            LegalDocuments.reviewBanner,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: status.onAlertContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          Text(body.trim(), style: theme.textTheme.bodyLarge),
          if (document == 'privacidade') ...[
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => launchExternalUrl(Uri.parse(privacyPolicyUrl)),
              child: const Text(privacyPolicyUrl),
            ),
            TextButton(
              onPressed: () => launchExternalUrl(Uri.parse(accountDeletionUrl)),
              child: const Text(accountDeletionUrl),
            ),
          ],
        ],
      ),
    );
  }
}
