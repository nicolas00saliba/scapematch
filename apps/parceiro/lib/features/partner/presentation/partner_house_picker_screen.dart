import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch_parceiro/features/partner/domain/venue_catalog.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_venue_signup_screen.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Primeiro passo do cadastro: achar a casa no catálogo ou abrir uma nova.
class PartnerHousePickerScreen extends ConsumerStatefulWidget {
  const PartnerHousePickerScreen({super.key});

  @override
  ConsumerState<PartnerHousePickerScreen> createState() =>
      _PartnerHousePickerScreenState();
}

class _PartnerHousePickerScreenState
    extends ConsumerState<PartnerHousePickerScreen> {
  final _query = TextEditingController();
  CatalogHouse? _selected;
  var _sent = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final houses = ref.watch(venueCatalogProvider);
    final results = searchVenueCatalog(houses, _query.text);
    return Scaffold(
      appBar: AppBar(title: const Text(PartnerMessages.whichHouse)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Text(
              PartnerMessages.whichHouseBody,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
            ),
            const SizedBox(height: 16),
            TextField(
              key: PartnerKeys.catalogSearch,
              controller: _query,
              decoration: const InputDecoration(
                labelText: PartnerMessages.catalogSearch,
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (_) => setState(() => _selected = null),
            ),
            const SizedBox(height: 12),
            if (_sent)
              Text(
                PartnerMessages.catalogClaimSent,
                key: PartnerKeys.catalogClaimSent,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              )
            else ...[
              for (final house in results)
                ListTile(
                  key: PartnerKeys.catalogHit(house.id),
                  title: Text(house.name),
                  subtitle: Text(
                    house.address.isEmpty
                        ? house.place
                        : '${house.place} · ${house.address}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => setState(() => _selected = house),
                ),
              if (_selected != null) ...[
                const SizedBox(height: 8),
                Material(
                  color: theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          PartnerMessages.claimOfferTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${_selected!.name} · ${_selected!.place}. '
                          '${PartnerMessages.catalogClaimBody}',
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          key: PartnerKeys.catalogClaim,
                          onPressed: () => setState(() => _sent = true),
                          child: const Text(PartnerMessages.claimOfferButton),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              OutlinedButton(
                key: PartnerKeys.partnerNewHouse,
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) => const PartnerVenueSignupScreen(),
                    ),
                  );
                },
                child: const Text(PartnerMessages.houseNotListed),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
