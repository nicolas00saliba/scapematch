import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/motion.dart';
import 'package:scapematch/core/ui/status_views.dart';
import 'package:scapematch/core/ui/window_class.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/cities/presentation/cities_provider.dart';
import 'package:scapematch/features/cities/presentation/selected_city_controller.dart';
import 'package:scapematch/features/community/domain/community_board.dart';
import 'package:scapematch/features/groups/domain/game_type.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/presentation/find_groups_view_model.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/groups/presentation/home_grid_slots.dart';
import 'package:scapematch/features/groups/presentation/invite_sheet.dart';
import 'package:scapematch/features/groups/presentation/selected_game_type_controller.dart';
import 'package:scapematch/features/social/domain/social_models.dart';
import 'package:scapematch/features/social/domain/social_rules.dart';
import 'package:scapematch/features/social/presentation/social_providers.dart';
import 'package:scapematch/providers/repositories.dart';

/// Busca de grupo comprimida, no topo da Home.
class FindGroupsSection extends ConsumerStatefulWidget {
  const FindGroupsSection({super.key, this.belowSearch});

  /// Entra entre a busca e os grupos. No site, promoções e novidades.
  final Widget? belowSearch;

  @override
  ConsumerState<FindGroupsSection> createState() => _FindGroupsSectionState();
}

const _searchPrefixSlot = 28.0;
const _searchEndPad = 4.0;

class _FindGroupsSectionState extends ConsumerState<FindGroupsSection> {
  late final TextEditingController _search;

  @override
  void initState() {
    super.initState();
    _search = TextEditingController();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cityId = ref.watch(selectedCityIdProvider);
    final query = ref.watch(groupSearchQueryProvider);
    final gameTypeId = ref.watch(selectedGameTypeIdProvider);
    final groups = ref.watch(filteredGroupsProvider);
    final cityName = _cityName(ref, cityId);

    return Column(
      key: AppKeys.findGroup,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            return _searchBar(context, constraints.maxWidth);
          },
        ),
        const _CrewVacancyFilter(),
        if (widget.belowSearch == null)
          const SizedBox(height: 8)
        else ...[
          const SizedBox(height: 12),
          widget.belowSearch!,
          const SizedBox(height: 12),
        ],
        KeyedSubtree(
          key: AppKeys.groupResults,
          child: _list(context, ref, cityName, query, gameTypeId, groups),
        ),
      ],
    );
  }

  Widget _searchBar(BuildContext context, double width) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final hintStyle =
        theme.textTheme.bodyLarge ?? const TextStyle(fontSize: 16);
    final buttonStyle =
        theme.filledButtonTheme.style?.textStyle?.resolve({}) ??
        const TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
    final hintWidth = _textWidth('Buscar sala ou casa', hintStyle, scaler);
    final labelWidth = _textWidth('Criar grupo', buttonStyle, scaler);
    // O ícone de busca fica estreito de propósito: o hint precisa caber
    // inteiro numa tela de 390px, e o prefixo padrão come essa largura.
    const fieldChrome = _searchPrefixSlot + _searchEndPad + 4;
    const gap = 8.0;
    const labeledChrome = 18.0 + 8.0 + 24.0;
    const iconButton = 48.0;
    final withLabel =
        fieldChrome + hintWidth + gap + labeledChrome + labelWidth;
    final withIcon = fieldChrome + hintWidth + gap + iconButton;
    final field = Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: _searchField(),
      ),
    );
    if (withLabel <= width) {
      return Row(
        children: [
          Expanded(child: field),
          const SizedBox(width: gap),
          _labeledCreate(context),
        ],
      );
    }
    if (withIcon <= width) {
      return Row(
        children: [
          Expanded(child: field),
          const SizedBox(width: gap),
          _iconCreate(context),
        ],
      );
    }
    final create = labelWidth + labeledChrome <= width
        ? _labeledCreate(context)
        : _iconCreate(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field,
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerLeft, child: create),
      ],
    );
  }

  Widget _searchField() {
    final scheme = Theme.of(context).colorScheme;
    return TextField(
      key: AppKeys.groupSearch,
      controller: _search,
      textInputAction: TextInputAction.search,
      onChanged: (value) {
        ref.read(groupSearchQueryProvider.notifier).setQuery(value);
      },
      decoration: InputDecoration(
        isDense: true,
        hintText: 'Buscar sala ou casa',
        prefixIcon: const Icon(Icons.search, size: 20),
        prefixIconConstraints: const BoxConstraints(
          minWidth: _searchPrefixSlot,
          minHeight: 40,
        ),
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.fromLTRB(0, 10, _searchEndPad, 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outline),
        ),
      ),
    );
  }

  Widget _labeledCreate(BuildContext context) {
    return FilledButton.tonalIcon(
      key: AppKeys.createGroup,
      style: FilledButton.styleFrom(
        minimumSize: const Size(44, 48),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      onPressed: () => context.push('/groups/new'),
      icon: const Icon(Icons.add, size: 18),
      label: const Text(
        'Criar grupo',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _iconCreate(BuildContext context) {
    return IconButton.filledTonal(
      key: AppKeys.createGroup,
      tooltip: 'Criar grupo',
      onPressed: () => context.push('/groups/new'),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        fixedSize: const Size(48, 48),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: const Icon(Icons.add),
    );
  }

  double _textWidth(String text, TextStyle style, TextScaler scaler) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    return painter.width;
  }

  String? _cityName(WidgetRef ref, String cityId) {
    final cities = ref.watch(citiesProvider).value;
    if (cities == null) {
      return null;
    }
    for (final city in cities) {
      if (city.id == cityId) {
        return city.name;
      }
    }
    return null;
  }

  Widget _list(
    BuildContext context,
    WidgetRef ref,
    String? cityName,
    String query,
    String gameTypeId,
    AsyncValue<List<Group>> groups,
  ) {
    return groups.when(
      skipError: true,
      skipLoadingOnReload: true,
      loading: () =>
          const InlineNotice(message: 'Carregando grupos...', loading: true),
      error: (error, stackTrace) => InlineNotice(
        message: 'Não foi possível carregar os grupos.',
        actionKey: AppKeys.retry,
        onAction: () => ref.invalidate(findGroupsViewModelProvider),
      ),
      data: (items) {
        final viewer = ref.watch(authSessionProvider);
        ref.watch(communityTickProvider);
        final board = ref.watch(communityBoardProvider);
        final social = ref.watch(socialViewProvider).asData?.value;
        final friendIds = social?.friendIds ?? const <String>{};
        final crewId = ref.watch(crewSpotFilterProvider);
        final crewSeats = _crewSeats(social, crewId);
        final visible = [
          for (final group in items)
            if (viewer == null || !board.hiddenFromHome(viewer.id, group))
              if (crewSeats == null ||
                  SocialRules.groupFitsCrew(
                    openSeats: group.openSeats,
                    crewSeats: crewSeats,
                  ))
                group,
        ];
        final now = ref.watch(clockProvider).now();
        final desktop = isScapeDesktop(context);
        final text = query.trim();
        // No celular, sem texto de busca, só quem ainda vai jogar e falta
        // 1 ou 2 pessoas. Sem ninguém assim, a faixa some.
        final shown = !desktop && text.isEmpty
            ? filterGroupsHappeningAndClosing(visible, now)
            : visible;
        if (shown.isEmpty && (text.isNotEmpty || !desktop)) {
          if (!desktop && text.isEmpty) {
            return const SizedBox.shrink();
          }
          return InlineNotice(
            message: crewSeats == null
                ? _emptyMessage(cityName, query, gameTypeId)
                : 'Nenhum grupo com vagas para a sua turma.',
          );
        }
        void open(Group group) => context.push('/groups/${group.id}');
        void invite(Group group) => showInviteSheet(context, group);
        bool hasFriend(Group group) =>
            SocialRules.groupHasFriend(group, friendIds);
        if (desktop) {
          final messages = shown.isEmpty && text.isEmpty;
          return HomeGroupGrid(
            gap: 16,
            minRows: messages ? 0 : 1,
            placeholderBuilder: (index) => StaggerIn(
              index: shown.length + index,
              child: homeGridSlotIsMessage(index)
                  ? HomeGridSlotCard(
                      key: AppKeys.homeGridSlot(index),
                      kind: homeGridSlotKind(index),
                      cityName: cityName,
                      gameTypeId: gameTypeId,
                    )
                  : const SizedBox.shrink(),
            ),
            children: [
              if (messages)
                for (var index = 0; index < 4; index++)
                  StaggerIn(
                    index: index,
                    child: HomeGridSlotCard(
                      key: AppKeys.homeGridSlot(index),
                      kind: homeGridSlotKind(index),
                      cityName: cityName,
                      gameTypeId: gameTypeId,
                    ),
                  )
              else
                for (var index = 0; index < shown.length; index++)
                  StaggerIn(
                    index: index,
                    child: GroupCard(
                      now: now,
                      group: shown[index],
                      dense: true,
                      friendInside: hasFriend(shown[index]),
                      onTap: () => open(shown[index]),
                      onInvite: () => invite(shown[index]),
                    ),
                  ),
            ],
          );
        }
        return _GroupWindow(
          groups: shown,
          now: now,
          maxHeight: groupWindowHeightFor(shown.length),
          onOpen: open,
          onInvite: invite,
          hasFriend: hasFriend,
        );
      },
    );
  }

  int? _crewSeats(SocialView? social, String? crewId) {
    if (crewId == null || social == null) {
      return null;
    }
    for (final crew in social.readyCrews) {
      if (crew.id == crewId) {
        return crew.acceptedCount;
      }
    }
    return null;
  }

  String _emptyMessage(String? cityName, String query, String gameTypeId) {
    final place = cityName ?? 'esta cidade';
    final text = query.trim();
    final kind = gameTypeId == GameTypes.all
        ? ''
        : ' de ${GameTypes.labelOf(gameTypeId)}';
    if (text.isNotEmpty) {
      return 'Nenhum grupo$kind com “$text” em $place.';
    }
    final ofExample = ref.watch(backendPlanProvider).loadsSampleDatabase
        ? ' de exemplo'
        : '';
    return 'Ainda não há grupos$ofExample$kind em $place.';
  }
}

/// Teto da janela. Cabe um cartão inteiro, com respiro, e o começo do
/// seguinte. A barra só entra quando o conteúdo passa desse teto.
const groupWindowMaxHeight = 340.0;

/// Até três cartões ficam inteiros. A partir daí a janela usa o teto
/// e a barra aparece.
double groupWindowHeightFor(int visibleCount) {
  if (visibleCount <= 3) {
    return double.infinity;
  }
  return groupWindowMaxHeight;
}

/// Controller próprio da janela. A rolagem da página continua sendo a primária.
final class GroupWindowController extends ScrollController {}

class _GroupWindow extends StatefulWidget {
  const _GroupWindow({
    required this.groups,
    required this.now,
    required this.maxHeight,
    required this.onOpen,
    required this.onInvite,
    required this.hasFriend,
  });

  final List<Group> groups;
  final DateTime now;
  final double maxHeight;
  final ValueChanged<Group> onOpen;
  final ValueChanged<Group> onInvite;
  final bool Function(Group group) hasFriend;

  @override
  State<_GroupWindow> createState() => _GroupWindowState();
}

class _GroupWindowState extends State<_GroupWindow> {
  final _scroll = GroupWindowController();
  var _overflows = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncOverflow);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncOverflow());
  }

  @override
  void didUpdateWidget(_GroupWindow oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncOverflow());
  }

  @override
  void dispose() {
    _scroll.removeListener(_syncOverflow);
    _scroll.dispose();
    super.dispose();
  }

  void _syncOverflow() {
    if (!mounted || !_scroll.hasClients) {
      return;
    }
    final overflows = _scroll.position.maxScrollExtent > 1;
    if (overflows == _overflows) {
      return;
    }
    setState(() => _overflows = overflows);
  }

  @override
  Widget build(BuildContext context) {
    return _CapHeight(
      key: AppKeys.groupWindow,
      maxHeight: widget.maxHeight,
      child: NotificationListener<OverscrollNotification>(
        onNotification: _chainOverscrollToPage,
        child: Scrollbar(
          controller: _scroll,
          thumbVisibility: _overflows,
          child: SingleChildScrollView(
            controller: _scroll,
            primary: false,
            physics: const ClampingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var index = 0; index < widget.groups.length; index++) ...[
                  if (index > 0) const SizedBox(height: 10),
                  StaggerIn(
                    index: index,
                    child: GroupCard(
                      now: widget.now,
                      group: widget.groups[index],
                      friendInside: widget.hasFriend(widget.groups[index]),
                      onTap: () => widget.onOpen(widget.groups[index]),
                      onInvite: () => widget.onInvite(widget.groups[index]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// O arrasto que passa do fim (ou do começo) da janela segue na página.
  /// Sem isso, um toque que começa dentro da janela nunca move o resto da Home.
  bool _chainOverscrollToPage(OverscrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) {
      return false;
    }
    // O scroll da página esconde o PrimaryScrollController dos filhos.
    // O contexto da janela está fora da rolagem interna, então o ancestral
    // vertical é a página.
    final page = Scrollable.maybeOf(context, axis: Axis.vertical);
    if (page == null || !page.position.hasContentDimensions) {
      return false;
    }
    final position = page.position;
    final target = (position.pixels + notification.overscroll).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (target != position.pixels) {
      position.jumpTo(target);
    }
    return true;
  }
}

/// Fica da altura do conteúdo, até [maxHeight]. Acima disso, o filho rola.
class _CapHeight extends SingleChildRenderObjectWidget {
  const _CapHeight({super.key, required this.maxHeight, required super.child});

  final double maxHeight;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return _RenderCapHeight(maxHeight);
  }

  @override
  void updateRenderObject(BuildContext context, _RenderCapHeight renderObject) {
    renderObject.maxHeight = maxHeight;
  }
}

class _CrewVacancyFilter extends ConsumerWidget {
  const _CrewVacancyFilter();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final social = ref.watch(socialViewProvider).asData?.value;
    final crews = social?.readyCrews ?? const <CrewView>[];
    if (crews.isEmpty) {
      return const SizedBox.shrink();
    }
    final selected = ref.watch(crewSpotFilterProvider);
    CrewView? chosen;
    for (final crew in crews) {
      if (crew.id == selected) {
        chosen = crew;
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FilterChip(
          key: AppKeys.crewVacancyFilter,
          label: const Text('Vagas para minha turma'),
          selected: chosen != null,
          onSelected: (_) {
            final notifier = ref.read(crewSpotFilterProvider.notifier);
            if (chosen != null) {
              notifier.select(null);
              return;
            }
            var best = crews.first;
            for (final crew in crews) {
              if (crew.acceptedCount > best.acceptedCount) {
                best = crew;
              }
            }
            notifier.select(best.id);
          },
        ),
      ),
    );
  }
}

class _RenderCapHeight extends RenderProxyBox {
  _RenderCapHeight(this._maxHeight);

  double _maxHeight;

  set maxHeight(double value) {
    if (_maxHeight == value) {
      return;
    }
    _maxHeight = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = Size(constraints.maxWidth, 0);
      return;
    }
    final width = constraints.maxWidth;
    child.layout(
      BoxConstraints(minWidth: width, maxWidth: width),
      parentUsesSize: true,
    );
    final natural = child.size.height;
    final height = math.min(natural, _maxHeight);
    if (natural > _maxHeight) {
      child.layout(BoxConstraints.tightFor(width: width, height: height));
    }
    size = Size(width, height);
  }
}
