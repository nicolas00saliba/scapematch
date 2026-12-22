import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/example_data_banner.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/core/ui/scape_grid.dart';
import 'package:scapematch/core/ui/status_views.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/auth/presentation/auth_return.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/presentation/my_group_card.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:dominio/dominio.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/presentation/invite_sheet.dart';
import 'package:scapematch/features/groups/presentation/my_groups_view_model.dart';
import 'package:scapematch/features/reviews/data/venue_staff_gateway.dart';
import 'package:scapematch/features/reviews/presentation/room_review_form.dart';
import 'package:scapematch/features/reviews/presentation/venue_invite_banner.dart';
import 'package:scapematch/providers/repositories.dart';

Future<String?> _answerInvite(
  WidgetRef ref,
  VenueInvite invite, {
  required bool accept,
}) async {
  final gateway = ref.read(venueStaffGatewayProvider);
  final failure = accept
      ? await gateway.accept(invite.venueId)
      : await gateway.decline(invite.venueId);
  ref.invalidate(venueInvitesProvider);
  return failure;
}

class MyGroupsScreen extends ConsumerWidget {
  const MyGroupsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider);
    if (session == null) {
      return AppScaffold(
        desktopMaxWidth: AppScaffold.listingMax,
        appBar: AppBar(title: const Text('Meus grupos')),
        body: EmptyView(
          title: GroupMessages.signInToSeeGroups,
          message: GroupMessages.signInToSeeGroupsBody,
          icon: Icons.lock_outline,
          actionKey: AppKeys.myGroupsSignIn,
          actionLabel: GroupMessages.signIn,
          onAction: () => context.push(loginLocation('/groups/mine')),
        ),
      );
    }
    final groups = ref.watch(myGroupsViewModelProvider);
    final now = ref.watch(clockProvider).now();
    final userId = session.id;
    final reviewsOn = ref.watch(reviewsEnabledProvider).asData?.value ?? false;
    final invites =
        ref.watch(venueInvitesProvider).asData?.value ?? const <VenueInvite>[];

    return AppScaffold(
      desktopMaxWidth: AppScaffold.listingMax,
      appBar: AppBar(title: const Text('Meus grupos')),
      body: groups.when(
        skipError: true,
        loading: () => const LoadingView(message: 'Carregando seus grupos...'),
        error: (error, stackTrace) => ErrorView(
          message: 'Não foi possível carregar seus grupos.',
          onRetry: () => ref.invalidate(myGroupsViewModelProvider),
        ),
        data: (items) {
          final split = splitMyGroups(groups: items, userId: userId, now: now);
          return DefaultTabController(
            length: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                VenueInviteBanner(
                  invites: invites,
                  onAccept: (invite) =>
                      _answerInvite(ref, invite, accept: true),
                  onDecline: (invite) =>
                      _answerInvite(ref, invite, accept: false),
                ),
                const TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    Tab(key: AppKeys.myGroupsUpcoming, text: 'Próximos'),
                    Tab(key: AppKeys.myGroupsPast, text: 'Passados'),
                    Tab(key: AppKeys.myGroupsCancelled, text: 'Cancelados'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _GroupList(
                        groups: split.upcoming,
                        userId: userId,
                        emptyTitle: 'Nenhum grupo marcado',
                        emptyMessage: 'Você ainda não tem grupos marcados. Encontre um ou crie o seu.',
                      ),
                      _GroupList(
                        groups: split.past,
                        userId: userId,
                        now: now,
                        reviewsOn: reviewsOn,
                        emptyTitle: 'Nenhuma sessão passada',
                        emptyMessage: 'Quando uma sessão terminar sem ser cancelada, ela aparece aqui.',
                      ),
                      _GroupList(
                        groups: split.cancelled,
                        userId: userId,
                        emptyTitle: 'Nenhum cancelamento',
                        emptyMessage: 'Grupos excluídos e saídas aparecem aqui, com o reembolso simulado.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _GroupList extends ConsumerWidget {
  const _GroupList({
    required this.groups,
    required this.userId,
    required this.emptyTitle,
    required this.emptyMessage,
    this.now,
    this.reviewsOn = false,
  });

  final List<Group> groups;
  final String userId;
  final String emptyTitle;
  final String emptyMessage;
  final DateTime? now;
  final bool reviewsOn;

  bool _canReview(Group group) {
    final moment = now;
    final member = group.participantForUser(userId);
    if (!reviewsOn || moment == null || member == null) return false;
    return reviewInviteOpen(
      groupCancelled: group.isCancelled,
      seatActive: member.occupiesSeat,
      paid: member.payment == PaymentStatus.paid,
      refunded: member.refund == RefundStatus.refunded,
      endsAt: group.endsAt,
      now: moment,
    );
  }

  /// Puxar para atualizar: relê os grupos da conta e os convites de equipe,
  /// com as fotos assinadas de novo.
  Future<void> _reload(WidgetRef ref) {
    return reloadProviders(ref, [
      myGroupsViewModelProvider.future,
      venueInvitesProvider.future,
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (groups.isEmpty) {
      return PullToRefresh(
        onRefresh: () => _reload(ref),
        child: PullableFill(
          child: EmptyView(title: emptyTitle, message: emptyMessage),
        ),
      );
    }
    return PullToRefresh(
      onRefresh: () => _reload(ref),
      child: ListView(
        physics: pullToRefreshPhysics,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          const ExampleDataBanner(),
          const SizedBox(height: 12),
          ScapeWrapGrid(
            maxColumns: 2,
            children: [
              for (final group in groups)
                MyGroupCard(
                  group: group,
                  member: group.participantForUser(userId),
                  onTap: () => context.push('/groups/${group.id}'),
                  onHouse: () => openHouseProfile(context, group.houseId),
                  onInvite: () => showInviteSheet(context, group),
                  onReview: _canReview(group)
                      ? () => showRoomReviewSheet(
                          context: context,
                          ref: ref,
                          groupId: group.id,
                          roomName: group.roomName,
                          houseName: group.houseName,
                          houseId: group.houseId,
                        )
                      : null,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
