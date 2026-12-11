import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/sharing/external_url_launch.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/core/ui/scape_logo.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/auth/presentation/auth_return.dart';
import 'package:scapematch/features/catalog/domain/unclaimed_house.dart';
import 'package:scapematch/features/catalog/presentation/house_place_line.dart';
import 'package:scapematch/features/catalog/presentation/other_houses_section.dart';
import 'package:scapematch/features/referral/domain/house_referral.dart';
import 'package:scapematch/providers/repositories.dart';
import 'package:go_router/go_router.dart';

final unclaimedHouseProvider = FutureProvider.autoDispose
    .family<UnclaimedHouse?, String>((ref, id) {
      return ref.watch(catalogRepositoryProvider).findUnclaimed(id);
    });

/// Ficha de uma casa que ainda não entrou. Sem sala, preço ou reserva.
class UnclaimedHouseScreen extends ConsumerWidget {
  const UnclaimedHouseScreen({super.key, required this.catalogId});

  final String catalogId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final house = ref.watch(unclaimedHouseProvider(catalogId));
    return AppScaffold(
      appBar: AppBar(leading: const ScapeBackButton()),
      body: house.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) =>
            const Center(child: Text('Não foi possível abrir esta casa.')),
        data: (found) {
          if (found == null) {
            return const Center(child: Text('Esta casa não está na lista.'));
          }
          return _UnclaimedBody(house: found);
        },
      ),
    );
  }
}

class _UnclaimedBody extends ConsumerStatefulWidget {
  const _UnclaimedBody({required this.house});

  final UnclaimedHouse house;

  @override
  ConsumerState<_UnclaimedBody> createState() => _UnclaimedBodyState();
}

class _UnclaimedBodyState extends ConsumerState<_UnclaimedBody> {
  var _sending = false;

  @override
  Widget build(BuildContext context) {
    final house = widget.house;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final visit = house.visitUrl;
    return ListView(
      key: const Key('unclaimed-profile'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        const Center(
          child: ScapeLogo(variant: ScapeLogoVariant.mark, height: 72),
        ),
        const SizedBox(height: 16),
        Text(
          house.name,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        HousePlaceLine(city: house.cityName, neighborhood: ''),
        if (house.address.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            house.address,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          aindaNaoEstaLabel,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(pecaParaEntrarLabel, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 16),
        Text(
          pessoasQueremJogar(house.interestCount),
          key: Key('unclaimed-count-${house.id}'),
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: scheme.primary,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: AppKeys.unclaimedPlay(house.id),
          onPressed: house.requestedByMe || _sending ? null : _request,
          child: const Text(queroJogarAquiLabel),
        ),
        TextButton(
          key: const Key('unclaimed-refer'),
          onPressed: () => context.push('/indicar'),
          child: const Text(referHouseLinkLabel),
        ),
        if (visit != null) ...[
          const SizedBox(height: 8),
          TextButton(
            key: AppKeys.unclaimedVisit,
            onPressed: () => launchExternalUrl(Uri.parse(visit)),
            child: const Text(visitarACasaLabel),
          ),
        ],
      ],
    );
  }

  Future<void> _request() async {
    final house = widget.house;
    final session = ref.read(authSessionProvider);
    if (session == null) {
      context.push(loginLocation('/catalogo/${house.id}'));
      return;
    }
    setState(() => _sending = true);
    try {
      final updated = await ref
          .read(catalogRepositoryProvider)
          .requestCatalogPlay(house.id);
      ref.invalidate(unclaimedHouseProvider(house.id));
      ref.invalidate(otherHousesProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(pessoasQueremJogar(updated.interestCount))),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não deu para registrar agora. Tente de novo.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }
}
