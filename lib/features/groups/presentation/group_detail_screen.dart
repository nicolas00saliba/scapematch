import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/app/app_shell.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/core/ui/window_class.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/sharing/external_places.dart';
import 'package:scapematch/core/sharing/external_url.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/auth/presentation/birth_date_gate.dart';
import 'package:scapematch/features/community/domain/community_board.dart';
import 'package:scapematch/features/community/domain/safety_messages.dart';
import 'package:scapematch/features/social/domain/social_models.dart';
import 'package:scapematch/core/formatting/session_format.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/core/ui/example_data_banner.dart';
import 'package:scapematch/core/ui/motion.dart';
import 'package:scapematch/features/catalog/domain/escape_house.dart';
import 'package:scapematch/features/fiscal/presentation/service_invoice_card.dart';
import 'package:scapematch/features/catalog/presentation/room_catalog_view_model.dart';
import 'package:scapematch/core/imaging/room_banner.dart';
import 'package:scapematch/features/catalog/presentation/room_labels.dart';
import 'package:scapematch/features/groups/presentation/my_groups_view_model.dart';
import 'package:scapematch/features/groups/presentation/pay_share_sheet.dart';
import 'package:scapematch/features/growth/domain/next_escape.dart';
import 'package:scapematch/features/scape_points/domain/free_session_progress.dart';
import 'package:scapematch/features/scape_points/data/player_wallet_gateway.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';
import 'package:scapematch/features/scape_points/presentation/passport_book_provider.dart';
import 'package:scapematch/core/ui/scape_photo.dart';
import 'package:scapematch/core/ui/status_views.dart';
import 'package:scapematch/features/catalog/presentation/house_link.dart';
import 'package:scapematch/core/ui/media_placeholder.dart';
import 'package:scapematch/features/account/presentation/cpf_screen.dart';
import 'package:scapematch/features/account/presentation/current_user_provider.dart';
import 'package:scapematch/features/catalog/domain/difficulty.dart';
import 'package:scapematch/features/catalog/domain/player_range.dart';
import 'package:scapematch/features/groups/domain/attendance.dart';
import 'package:scapematch/features/groups/domain/group.dart';
import 'package:scapematch/features/groups/domain/group_outcomes.dart';
import 'package:scapematch/features/groups/domain/group_rules.dart';
import 'package:scapematch/features/groups/domain/participant.dart';
import 'package:scapematch/features/groups/presentation/add_guest_sheet.dart';
import 'package:scapematch/features/groups/presentation/edit_group_sheet.dart';
import 'package:scapematch/features/groups/presentation/seat_face.dart';
import 'package:scapematch/features/home/presentation/home_cache.dart';
import 'package:scapematch/features/groups/presentation/checkin_pass_card.dart';
import 'package:scapematch/features/groups/presentation/group_card.dart';
import 'package:scapematch/features/account/presentation/play_profile_fields.dart';
import 'package:scapematch/features/groups/presentation/group_detail_view_model.dart';
import 'package:scapematch/features/groups/presentation/group_dialogs.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';
import 'package:scapematch/features/groups/presentation/group_room_photos.dart';
import 'package:scapematch/features/groups/presentation/payment_confirmed_view.dart';
import 'package:scapematch/features/payments/data/payment_confirmation_ledger.dart';
import 'package:scapematch/features/groups/presentation/pix_paid_watcher.dart';
import 'package:scapematch/features/groups/presentation/invite_sheet.dart';
import 'package:scapematch/features/social/presentation/party_join_sheet.dart';
import 'package:scapematch/features/social/presentation/social_providers.dart';
import 'package:scapematch/features/ranking/presentation/room_time_view.dart';
import 'package:scapematch/providers/repositories.dart';

class GroupDetailScreen extends ConsumerStatefulWidget {
  const GroupDetailScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends ConsumerState<GroupDetailScreen>
    with WidgetsBindingObserver {
  var _busy = false;

  /// Espera do Pix depois que a folha fecha. Só leitura do grupo.
  PixPaidWatcher? _pixWatch;
  int? _pixChargedCents;
  String? _openChargeId;
  var _shownNotice = false;

  /// Refund the leave dialog promised. Compared with the repository result
  /// after the person confirms, because the clock may have moved.
  bool? _leavePreview;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pixWatch?.stop();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pixWatch?.check();
      // Visitante e quem não sentou não recebem o realtime de group_members.
      // Ao voltar para a tela, a lista pública é lida de novo.
      unawaited(_reload());
    }
  }

  void _waitForPix(Group group) {
    final cents = _pixChargedCents;
    final chargeId = _openChargeId;
    if (cents == null || !mounted) return;
    _pixWatch?.stop();
    final model = groupDetailViewModelProvider(widget.groupId);
    _pixWatch = PixPaidWatcher(
      isPaid: () => ref.read(model.notifier).isMyShareSettled(),
      onPaid: () {
        _pixChargedCents = null;
        if (chargeId != null && _openChargeId == chargeId) {
          _openChargeId = null;
        }
        if (!mounted) return;
        if (chargeId != null &&
            !ref.read(paymentConfirmationLedgerProvider).claim(chargeId)) {
          return;
        }
        showPaymentConfirmed(
          context,
          amountLabel: formatPrice(cents),
          roomName: group.roomName,
          houseName: group.houseName,
          startsAt: group.startsAt,
        );
      },
    )..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final extra = GoRouterState.of(context).extra;
    if (_shownNotice || extra is! String || extra.isEmpty) {
      return;
    }
    _shownNotice = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _snack(extra);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final detail = ref.watch(groupDetailViewModelProvider(widget.groupId));
    final now = ref.watch(clockProvider).now();
    final userId = ref.watch(currentUserProvider).id;
    ref.watch(communityTickProvider);
    ref.watch(socialViewProvider);
    final page = AppScaffold(
      desktopMaxWidth: 1040,
      appBar: AppBar(
        leading: const ScapeBackButton(),
        title: const Text('Grupo'),
        actions: detail.maybeWhen(
          data: (group) => [
            if (_canEdit(group, userId, now))
              IconButton(
                key: AppKeys.editGroup,
                tooltip: 'Editar grupo',
                onPressed: _busy
                    ? null
                    : () => showEditGroupSheet(context, group: group),
                icon: const Icon(Icons.edit_outlined),
              ),
          ],
          orElse: () => const <Widget>[],
        ),
      ),
      body: detail.when(
        skipError: true,
        loading: () => const LoadingView(message: 'Carregando grupo...'),
        error: (error, stackTrace) => ErrorView(
          message: 'Não foi possível carregar este grupo.',
          onRetry: () =>
              ref.invalidate(groupDetailViewModelProvider(widget.groupId)),
        ),
        data: (group) => _content(group, now, userId),
      ),
      bottomBar: detail.maybeWhen(
        data: (group) => _bar(group, now),
        orElse: () => null,
      ),
    );
    return ScapeOutsideShellTabs(child: page);
  }

  /// Puxar para atualizar: relê o grupo e as fotos. Não mexe em nada
  /// enquanto uma ação (entrar, sair, pagar) ainda está em andamento.
  Future<void> _reload() async {
    if (_busy) {
      return;
    }
    await reloadProviders(ref, [
      groupDetailViewModelProvider(widget.groupId).future,
    ]);
  }

  bool _canEdit(Group group, String userId, DateTime now) {
    return group.createdBy(userId) &&
        !group.isCancelled &&
        !GroupRules.hasEnded(endsAt: group.endsAt, now: now);
  }

  Widget _content(Group group, DateTime now, String userId) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = ScapeStatusColors.of(context);
    final progress = group.totalSpots == 0
        ? 0.0
        : (group.filledSpots / group.totalSpots).clamp(0, 1).toDouble();
    final me = _local(group);
    final roster = group.isCancelled
        ? group.participants
        : group.participants.where((person) => person.occupiesSeat).toList();
    final started = !now.isBefore(group.startsAt);
    final addressQuery =
        '${group.streetAddress}, ${group.neighborhood}, ${group.cityName}';

    return PullToRefresh(
      onRefresh: _reload,
      child: ListView(
        physics: pullToRefreshPhysics,
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          _GroupCover(group: group),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ExampleDataBanner(),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: AppKeys.inviteGroup,
                  onPressed: () => showInviteSheet(context, group),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.secondary,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.ios_share),
                  label: const Text('Convidar'),
                ),
                if (group.isCancelled) ...[
                  const SizedBox(height: 12),
                  _Banner(
                    color: status.alertContainer,
                    foreground: status.onAlertContainer,
                    icon: Icons.event_busy,
                    text:
                        group.participants.any(
                          (person) =>
                              person.refundReason ==
                              RefundReason.groupDidNotClose,
                        )
                        ? GroupMessages.missedCloseBanner
                        : GroupMessages.cancelledBanner,
                  ),
                ],
                if (me != null && me.occupiesSeat && !group.isCancelled) ...[
                  const SizedBox(height: 12),
                  _Banner(
                    color: status.successContainer,
                    foreground: status.onSuccessContainer,
                    icon: Icons.check_circle,
                    text: GroupMessages.joinedBanner,
                  ),
                  if (me.payment == PaymentStatus.paid &&
                      me.refund != RefundStatus.refunded)
                    TeamNameSlot(groupId: group.id, canEdit: true),
                  if (me.payment == PaymentStatus.paid &&
                      me.refund == RefundStatus.none) ...[
                    const SizedBox(height: 12),
                    CheckinPassCard(group: group, seat: me),
                  ],
                ],
                if (_leaveMismatch(me) case final mismatch?) ...[
                  const SizedBox(height: 12),
                  _Banner(
                    color: status.alertContainer,
                    foreground: status.onAlertContainer,
                    icon: Icons.update,
                    text: mismatch,
                  ),
                ],
                const SizedBox(height: 16),
                _SectionCard(
                  icon: Icons.schedule,
                  title: 'Quando',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatSession(group.startsAt),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${group.durationMinutes} min · ${group.difficulty.labelPt}',
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        formatStartsIn(
                          startsAt: group.startsAt,
                          endsAt: group.endsAt,
                          now: now,
                        ),
                        key: AppKeys.countdown,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!group.entryRules.isOpen) ...[
                  const SizedBox(height: 12),
                  _SectionCard(
                    icon: Icons.tune,
                    title: 'Quem pode entrar',
                    child: Text(group.entryRules.summary),
                  ),
                ],
                const SizedBox(height: 12),
                _SectionCard(
                  icon: Icons.groups_outlined,
                  title: 'Vagas',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        GroupMessages.playerBand(
                          filled: group.filledSpots,
                          minimum: group.minimumSpots,
                          maximum: group.totalSpots,
                        ),
                        key: AppKeys.spotSummary,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          backgroundColor: scheme.primaryContainer,
                          color: group.isFull
                              ? scheme.onSurfaceVariant
                              : scheme.primary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        GroupMessages.phaseLabel(
                          group.phaseAt(now),
                          filled: group.filledSpots,
                          minimum: group.minimumSpots,
                          maximum: group.totalSpots,
                          confirmed: group.isConfirmed,
                          started: started,
                        ),
                        key: AppKeys.groupPhase,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: scheme.secondary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (group.showCloseDeadline(now))
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            GroupMessages.closesAtLabel(
                              formatSession(group.closesAtResolved),
                            ),
                            key: AppKeys.closeDeadline,
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        GroupMessages.roomBounds(
                          minimum: group.roomMinimum,
                          maximum: group.roomCapacity,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        GroupMessages.roomAccepts(
                          roomMinimum: group.roomMinimum,
                          roomMaximum: group.roomCapacity,
                          minimum: group.minimumSpots,
                          maximum: group.totalSpots,
                        ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.35,
                        ),
                      ),
                      if (me != null &&
                          me.occupiesSeat &&
                          !group.isCancelled &&
                          now.isBefore(group.startsAt))
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(GroupMessages.attendanceOptional),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        GroupMessages.confirmedCount(group.confirmedCount),
                        key: AppKeys.confirmedCount,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _SectionCard(
                  icon: Icons.payments_outlined,
                  title: 'Pagamento',
                  child: _PaymentCard(group: group, me: me),
                ),
                if (group.note.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _SectionCard(
                    icon: Icons.sticky_note_2_outlined,
                    title: 'Recado',
                    child: Text(
                      group.note,
                      key: AppKeys.groupNote,
                      style: theme.textTheme.bodyLarge?.copyWith(height: 1.35),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                _RoomProfile(group: group, addressQuery: addressQuery),
                const SizedBox(height: 20),
                _SectionCard(
                  icon: Icons.people_outline,
                  title: group.isCancelled ? 'Quem estava' : 'Quem já está',
                  child: Column(
                    children: [
                      for (final person in roster)
                        if (_visible(person)) ...[
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: SeatFace(
                              key: person.isGuest
                                  ? AppKeys.guestFace(person.id)
                                  : null,
                              person: person,
                              radius: 20,
                            ),
                            title: Text(person.displayName),
                            subtitle: Text(
                              _personSubtitle(
                                person,
                                hours: GroupMessages.cancelHours(
                                  group.cancelWindow,
                                ),
                                showPayment: me != null,
                              ),
                            ),
                            trailing: _rosterTrailing(
                              group,
                              userId,
                              now,
                              person,
                            ),
                          ),
                          if (_canPayGuest(group, userId, person) ||
                              _canRemoveGuest(group, userId, now, person))
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Wrap(
                                spacing: 8,
                                children: [
                                  if (_canPayGuest(group, userId, person))
                                    TextButton(
                                      key: AppKeys.payGuest(person.id),
                                      onPressed:
                                          _busy || !group.houseAcceptsPayment
                                          ? null
                                          : () => _payGuest(group, person),
                                      child: Text(
                                        group.houseAcceptsPayment
                                            ? 'Pagar vaga'
                                            : reservasEmBreveLabel,
                                      ),
                                    ),
                                  if (_canRemoveGuest(
                                    group,
                                    userId,
                                    now,
                                    person,
                                  ))
                                    TextButton(
                                      key: AppKeys.removeGuest(person.id),
                                      onPressed: _busy
                                          ? null
                                          : () => _removeGuest(group, person),
                                      child: const Text(
                                        GroupMessages.cancelGuestRefund,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                        ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _personSubtitle(
    Participant person, {
    required int hours,
    required bool showPayment,
  }) {
    final status = GroupMessages.participantSubtitle(person);
    if (!showPayment) {
      return status;
    }
    final refund = GroupMessages.refundLabel(person, hours: hours);
    if (refund != null) {
      return '$status · $refund';
    }
    if (!person.occupiesSeat) {
      return status;
    }
    return '$status · ${GroupMessages.paymentStatus(person.payment)}';
  }

  Future<PointSpendChoice?> _pointSpend(String groupId, int points) async {
    if (!scapeUsesLiveBackend || ref.read(authSessionProvider) == null) {
      return null;
    }
    try {
      final data = await scapeSupabase.rpc(
        'quote_my_point_subsidy',
        params: {'p_group_id': groupId, 'p_points': points},
      );
      if (data is! Map) return null;
      return PointSpendChoice.fromQuote(Map<String, dynamic>.from(data));
    } on Object {
      return null;
    }
  }

  Future<void> _addGuest(Group group) async {
    final draft = await showAddGuestSheet(context, rules: group.entryRules);
    if (draft == null || !mounted) return;
    setState(() => _busy = true);
    final reason = await ref
        .read(groupDetailViewModelProvider(widget.groupId).notifier)
        .addGuest(
          name: draft.name,
          guestAge: draft.age,
          guestGender: draft.gender,
          guestExperience: draft.experience,
          guestLanguage: draft.language,
          guestPlayStyle: draft.playStyle,
        );
    if (!mounted) return;
    setState(() => _busy = false);
    if (reason == null) {
      _snack(GroupMessages.guestAdded);
      return;
    }
    _snack(switch (reason) {
      AddGuestFailureReason.full => GroupMessages.guestFull,
      AddGuestFailureReason.invalidName => GroupMessages.guestNameInvalid,
      AddGuestFailureReason.entryMismatch =>
        'O convidado não entra neste grupo. Nada foi cobrado.',
      _ => 'Não foi possível adicionar o convidado.',
    });
  }

  Future<void> _removeGuest(Group group, Participant person) async {
    final paid = person.payment == PaymentStatus.paid;
    final reserved = person.payment == PaymentStatus.reserved;
    // remove_own_guest estorna a vaga paga sem a janela de quem sai do grupo.
    final refunds = paid;
    final refundCents = refunds
        ? await ref
              .read(groupRepositoryProvider)
              .previewGuestRefund(
                group.id,
                userId: ref.read(currentUserProvider).id,
                memberId: person.id,
              )
        : null;
    if (!mounted) return;
    final accepted = await showCancelGuestDialog(
      context,
      name: person.displayName,
      paid: paid,
      refunds: refunds,
      reserved: reserved,
      refundCents: refundCents,
      hours: GroupMessages.cancelHours(group.cancelWindow),
    );
    if (!accepted || !mounted) return;
    setState(() => _busy = true);
    final reason = await ref
        .read(groupDetailViewModelProvider(widget.groupId).notifier)
        .removeGuest(person.id);
    if (!mounted) return;
    setState(() => _busy = false);
    if (reason == null) {
      _snack(
        GroupMessages.guestCancelled(
          name: person.displayName,
          paid: paid,
          refunds: refunds,
          refundCents: refundCents,
        ),
      );
      return;
    }
    _snack(GroupMessages.removeFailure(reason));
  }

  Future<
    ({
      int? points,
      bool sample,
      FreeSessionQuote? quote,
      List<NextEscapeRoom> rooms,
    })
  >
  _paymentFollowUp(Group group) async {
    final live = ref.read(backendPlanProvider).connectsSupabase;
    int? points;
    var sample = false;
    var pointValue = ScapeWallet.sample.pointValueCents;
    if (!live) {
      points = ScapeWallet.sample.availablePoints;
      sample = true;
    } else if (scapeUsesLiveBackend && ref.read(authSessionProvider) != null) {
      try {
        final data = await ref
            .read(playerWalletGatewayProvider)
            .myScapeWallet();
        if (data != null) {
          final wallet = ScapeWallet.fromJson(data);
          points = wallet.availablePoints;
          pointValue = wallet.pointValueCents;
        }
      } on Object {
        points = null;
      }
    }
    final catalog = ref.read(roomCatalogViewModelProvider);
    final mine = ref.read(myGroupsViewModelProvider);
    FreeSessionQuote? quote;
    var rooms = const <NextEscapeRoom>[];
    if (catalog.hasValue) {
      final listings = catalog.requireValue;
      quote = quoteFreeSession(
        read: RoomPriceRead.ready,
        priceCents: [for (final listing in listings) listing.room.priceCents],
        pointValueCents: pointValue,
      );
      if (mine.hasValue) {
        final played = playedRoomIds(
          groups: mine.requireValue,
          now: ref.read(clockProvider).now(),
          passport: ref.read(passportBookProvider).asData?.value,
          userId: ref.read(authSessionProvider)?.id,
        );
        rooms = nextEscapeRooms(
          rooms: listings,
          playedRoomIds: played,
          skipRoomId: group.roomId,
        );
      }
    }
    return (points: points, sample: sample, quote: quote, rooms: rooms);
  }

  bool _guardianPays() {
    final birth = ref.read(authSessionProvider)?.birthDate;
    if (birth == null) return false;
    return GroupRules.needsGuardian(
      birthDate: birth,
      now: ref.read(clockProvider).now(),
    );
  }

  Future<void> _payGuest(Group group, Participant person) async {
    if (!await ensurePlayerCpf(context, ref) || !mounted) return;
    final follow = await _paymentFollowUp(group);
    if (!mounted) return;
    final model = groupDetailViewModelProvider(widget.groupId);
    final outcome = await showPayShareSheet(
      context: context,
      title: GroupMessages.payGuestTitle(person.displayName),
      guardianPaymentNotice: _guardianPays(),
      availablePoints: follow.points,
      pointsAreSample: follow.sample,
      freeSessionQuote: follow.quote,
      nextRooms: follow.rooms,
      onInvite: () => showInviteSheet(context, group),
      onOpenRoom: (roomId) {
        Navigator.of(context).pop();
        context.push('/sala/$roomId');
      },
      startsAt: group.startsAt,
      isShareSettled: scapeUsesLiveBackend
          ? () => ref.read(model.notifier).isGuestShareSettled(person.id)
          : null,
      onChargeWatch: (id) => _openChargeId = id,
      groupId: group.id,
      guestMemberId: person.id,
      amountCents: group.priceCents,
      reference: person.id,
      coverAsset: _payCover(group).asset,
      coverUrl: _payCover(group).url,
      houseName: group.houseName,
      houseId: group.houseId,
      roomName: group.roomName,
      quoteInstallments: (cents) {
        return ref.read(groupRepositoryProvider).quoteCardInstallments(cents);
      },
      onPay:
          (kind, {savedCardId, installments = 1, expectedAmountCents}) async {
            final result = await ref
                .read(model.notifier)
                .payGuestShare(
                  person.id,
                  kind,
                  savedCardId: savedCardId,
                  installments: installments,
                  expectedAmountCents: expectedAmountCents,
                );
            return ShareChargeView.fromResult(result);
          },
      onPayNewCard: (card, {installments = 1, expectedAmountCents}) async {
        final result = await ref
            .read(model.notifier)
            .payGuestWithNewCard(
              person.id,
              card,
              installments: installments,
              expectedAmountCents: expectedAmountCents,
            );
        return ShareChargeView.fromResult(result);
      },
    );
    if (!mounted) return;
    switch (outcome) {
      case PaySheetOutcome.reserved || PaySheetOutcome.paid:
        break;
      case PaySheetOutcome.dismissed:
        break;
    }
  }

  Future<void> _pay(Group group) async {
    if (!await ensurePlayerCpf(context, ref) || !mounted) return;
    final spend = await _pointSpend(group.id, 100000000);
    if (!mounted) return;
    final follow = await _paymentFollowUp(group);
    if (!mounted) return;
    _pixWatch?.stop();
    _pixChargedCents = null;
    _openChargeId = null;
    final model = groupDetailViewModelProvider(widget.groupId);
    final outcome = await showPayShareSheet(
      context: context,
      guardianPaymentNotice: _guardianPays(),
      startsAt: group.startsAt,
      isShareSettled: scapeUsesLiveBackend
          ? () => ref.read(model.notifier).isMyShareSettled()
          : null,
      onPixIssued: (cents) => _pixChargedCents = cents,
      onChargeWatch: (id) => _openChargeId = id,
      groupId: group.id,
      amountCents: group.priceCents,
      reference: group.id,
      coverAsset: _payCover(group).asset,
      coverUrl: _payCover(group).url,
      houseName: group.houseName,
      houseId: group.houseId,
      roomName: group.roomName,
      availablePoints: follow.points,
      pointsAreSample: follow.sample,
      freeSessionQuote: follow.quote,
      nextRooms: follow.rooms,
      onInvite: () => showInviteSheet(context, group),
      onOpenRoom: (roomId) {
        Navigator.of(context).pop();
        context.push('/sala/$roomId');
      },
      points: spend,
      discountCents: spend?.discountCents ?? 0,
      requotePoints: (points) => _pointSpend(group.id, points),
      quoteInstallments: (cents) {
        return ref.read(groupRepositoryProvider).quoteCardInstallments(cents);
      },
      onPay:
          (kind, {savedCardId, installments = 1, expectedAmountCents}) async {
            final result = await ref
                .read(groupDetailViewModelProvider(widget.groupId).notifier)
                .payShare(
                  kind,
                  savedCardId: savedCardId,
                  points: spend?.selected ?? 0,
                  installments: installments,
                  expectedAmountCents: expectedAmountCents,
                );
            return ShareChargeView.fromResult(result);
          },
      onPayNewCard: (card, {installments = 1, expectedAmountCents}) async {
        final result = await ref
            .read(groupDetailViewModelProvider(widget.groupId).notifier)
            .payWithNewCard(
              card,
              installments: installments,
              expectedAmountCents: expectedAmountCents,
              points: spend?.selected ?? 0,
            );
        return ShareChargeView.fromResult(result);
      },
    );
    if (!mounted) return;
    switch (outcome) {
      case PaySheetOutcome.reserved || PaySheetOutcome.paid:
        // O aviso de pagamento já apareceu na folha.
        _pixChargedCents = null;
      case PaySheetOutcome.dismissed:
        // Fechou com o Pix ainda no ar: a tela segue esperando a confirmação.
        _waitForPix(group);
    }
  }

  bool _visible(Participant person) {
    final viewer = ref.read(authSessionProvider);
    if (viewer == null) {
      return true;
    }
    final key = CommunityBoard.personKey(
      userId: person.userId,
      seatId: person.id,
    );
    if (ref.read(communityBoardProvider).isBlocked(viewer.id, key)) {
      return false;
    }
    final targetId = person.userId;
    if (targetId == null || targetId.isEmpty) {
      return true;
    }
    final blocked = ref.read(socialViewProvider).asData?.value?.blocked ?? [];
    return !blocked.any((card) => card.userId == targetId);
  }

  Widget? _rosterTrailing(
    Group group,
    String userId,
    DateTime now,
    Participant person,
  ) {
    if (_canModerate(person)) {
      return PopupMenuButton<String>(
        key: AppKeys.memberMenu(person.id),
        onSelected: (value) {
          if (value == 'block') {
            _block(person);
          } else {
            _report(person);
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'report', child: Text(GroupMessages.report)),
          PopupMenuItem(value: 'block', child: Text(GroupMessages.block)),
        ],
      );
    }
    if (_canRemove(group, userId, now, person)) {
      return TextButton(
        key: AppKeys.removeMember(person.id),
        onPressed: _busy ? null : () => _remove(person),
        child: const Text('Remover'),
      );
    }
    return null;
  }

  bool _canModerate(Participant person) {
    final viewer = ref.read(authSessionProvider);
    if (viewer == null || person.isGuest) {
      return false;
    }
    return person.userId != viewer.id;
  }

  Future<void> _block(Participant person) async {
    final viewer = ref.read(authSessionProvider);
    if (viewer == null) {
      return;
    }
    final live = ref.read(backendPlanProvider).connectsSupabase;
    final targetId = person.userId;
    if (live) {
      if (targetId == null || targetId.isEmpty) {
        return;
      }
      final result = await ref
          .read(socialRepositoryProvider)
          .blockUser(actorId: viewer.id, otherUserId: targetId);
      if (!mounted) {
        return;
      }
      if (result is SocialFailure) {
        _snack(blockFailureMessage(result.message));
        return;
      }
      ref.read(socialTickProvider.notifier).bump();
    }
    ref
        .read(communityBoardProvider)
        .block(
          viewer.id,
          CommunityBoard.personKey(userId: person.userId, seatId: person.id),
        );
    ref.read(communityTickProvider.notifier).bump();
    setState(() {});
    _snack(GroupMessages.blockedSnack);
  }

  Future<void> _report(Participant person) async {
    final viewer = ref.read(authSessionProvider);
    if (viewer == null) {
      return;
    }
    final reason = await showDialog<ReportReason>(
      context: context,
      builder: (context) {
        return SimpleDialog(
          title: const Text(GroupMessages.report),
          children: [
            for (final item in ReportReason.values)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, item),
                child: Text(_reportLabel(item)),
              ),
          ],
        );
      },
    );
    if (reason == null) {
      return;
    }
    final live = ref.read(backendPlanProvider).connectsSupabase;
    if (live) {
      final targetId = person.userId;
      if (targetId == null || targetId.isEmpty) {
        return;
      }
      try {
        await ref
            .read(userReportGatewayProvider)
            .reportUser(
              targetId: targetId,
              groupId: widget.groupId,
              reason: _reportLabel(reason),
            );
      } on Object catch (error) {
        if (mounted) {
          _snack(reportFailureMessage(error));
        }
        return;
      }
      if (mounted) {
        _snack(GroupMessages.reportedLiveSnack);
      }
      return;
    }
    ref
        .read(communityBoardProvider)
        .report(
          byUserId: viewer.id,
          targetKey: CommunityBoard.personKey(
            userId: person.userId,
            seatId: person.id,
          ),
          reason: reason,
          at: ref.read(clockProvider).now(),
        );
    if (mounted) {
      _snack(GroupMessages.reportedSnack);
    }
  }

  String _reportLabel(ReportReason reason) {
    return switch (reason) {
      ReportReason.harassment => 'Assédio',
      ReportReason.spam => 'Spam',
      ReportReason.noShow => 'Falta sem aviso',
      ReportReason.other => 'Outro motivo',
    };
  }

  bool _canPayGuest(Group group, String userId, Participant person) {
    return person.isGuest &&
        person.invitedBy == userId &&
        person.occupiesSeat &&
        person.payment == PaymentStatus.pending &&
        !group.isCancelled;
  }

  bool _canRemoveGuest(
    Group group,
    String userId,
    DateTime now,
    Participant person,
  ) {
    return person.isGuest &&
        person.invitedBy == userId &&
        person.occupiesSeat &&
        !group.isCancelled &&
        !GroupRules.hasStarted(startsAt: group.startsAt, now: now) &&
        !GroupRules.hasEnded(endsAt: group.endsAt, now: now);
  }

  bool _canRemove(
    Group group,
    String userId,
    DateTime now,
    Participant person,
  ) {
    return _canEdit(group, userId, now) &&
        !GroupRules.hasStarted(startsAt: group.startsAt, now: now) &&
        !person.isCreator &&
        person.occupiesSeat &&
        !person.isLocalUser;
  }

  Widget? _bar(Group group, DateTime now) {
    final me = _local(group);
    final userId = ref.read(currentUserProvider).id;
    final ended = GroupRules.hasEnded(endsAt: group.endsAt, now: now);
    final started = GroupRules.hasStarted(startsAt: group.startsAt, now: now);
    final buttons = <Widget>[];

    if (me != null && me.occupiesSeat && !group.isCancelled && !ended) {
      if (!started &&
          GroupRules.guestSeatOpen(
            totalSpots: group.totalSpots,
            people: group.participants,
            waitlistOffers: ref
                .read(communityBoardProvider)
                .openOfferCount(group.id, now, exceptUserId: userId),
          )) {
        buttons.add(
          OutlinedButton(
            key: AppKeys.addGuest,
            onPressed: _busy ? null : () => _addGuest(group),
            child: const Text(GroupMessages.addGuest),
          ),
        );
      }
      if (me.payment == PaymentStatus.pending) {
        buttons.add(
          Text(
            'Pague para entrar. Sem pagamento a vaga não é sua.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(height: 1.35),
          ),
        );
        buttons.add(
          FilledButton(
            key: AppKeys.payMyShare,
            onPressed: _busy || !group.houseAcceptsPayment
                ? null
                : () => _pay(group),
            child: Text(
              group.houseAcceptsPayment
                  ? GroupMessages.payMyShare(formatPrice(group.priceCents))
                  : reservasEmBreveLabel,
            ),
          ),
        );
      }
      if (me.isCreator) {
        if (started) {
          buttons.add(
            Text(
              GroupMessages.sessionAlreadyStarted,
              key: AppKeys.sessionStarted,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          );
        } else {
          final canDelete = GroupRules.canDeleteGroup(
            startsAt: group.startsAt,
            now: now,
            window: group.cancelWindow,
          );
          buttons.add(
            FilledButton(
              key: AppKeys.deleteGroup,
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              onPressed: _busy || !canDelete ? null : () => _delete(group),
              child: Text(
                canDelete
                    ? 'Excluir grupo'
                    : GroupMessages.cannotDeleteYetFor(
                        GroupMessages.cancelHours(group.cancelWindow),
                      ),
              ),
            ),
          );
        }
      } else {
        buttons.add(
          OutlinedButton(
            key: AppKeys.leaveGroup,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _busy ? null : () => _leave(group),
            child: const Text('Sair do grupo'),
          ),
        );
      }
    } else if (!group.isCancelled && !ended) {
      if (me != null && !me.occupiesSeat) {
        buttons.add(
          const FilledButton(
            onPressed: null,
            child: Text(GroupMessages.leftBanner),
          ),
        );
      } else if (_openOffer(group, now) != null) {
        buttons.add(
          FilledButton(
            key: AppKeys.waitlistAccept,
            onPressed: _busy ? null : () => _acceptOffer(group),
            child: const Text(GroupMessages.waitlistAccept),
          ),
        );
        buttons.add(
          OutlinedButton(
            key: AppKeys.waitlistDecline,
            onPressed: _busy ? null : () => _declineOffer(group),
            child: const Text(GroupMessages.waitlistDecline),
          ),
        );
      } else if (started) {
        buttons.add(
          const FilledButton(
            onPressed: null,
            child: Text('Este grupo já começou'),
          ),
        );
      } else if (_seatReserved(group, now)) {
        buttons.add(
          const FilledButton(
            onPressed: null,
            child: Text(GroupMessages.seatReserved),
          ),
        );
        buttons.add(
          OutlinedButton(
            key: AppKeys.joinWaitlist,
            onPressed: _busy ? null : () => _wait(group),
            child: const Text(GroupMessages.waitlistJoin),
          ),
        );
      } else if (group.isFull) {
        buttons.add(
          const FilledButton(
            key: AppKeys.joinButton,
            onPressed: null,
            child: Text('Lotado'),
          ),
        );
        buttons.add(
          OutlinedButton(
            key: AppKeys.joinWaitlist,
            onPressed: _busy ? null : () => _wait(group),
            child: const Text(GroupMessages.waitlistJoin),
          ),
        );
      } else {
        buttons.add(
          FilledButton(
            key: AppKeys.joinButton,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD2642A),
              foregroundColor: Colors.white,
            ),
            onPressed: _busy ? null : _join,
            child: _busy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                : const Text('Entrar no grupo'),
          ),
        );
        final friends = ref.watch(socialViewProvider).asData?.value?.friends;
        if (friends != null && friends.isNotEmpty) {
          buttons.add(
            OutlinedButton(
              key: AppKeys.joinWithCrew,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: _busy ? null : () => _joinWithCrew(group),
              child: const Text('Entrar com a turma'),
            ),
          );
        }
      }
    }

    if (buttons.isEmpty) {
      return null;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < buttons.length; index++) ...[
          if (index > 0) const SizedBox(height: 8),
          buttons[index],
        ],
      ],
    );
  }

  WaitlistEntry? _openOffer(Group group, DateTime now) {
    final session = ref.read(authSessionProvider);
    if (session == null) {
      return null;
    }
    final entry = ref
        .read(communityBoardProvider)
        .entryFor(group.id, session.id);
    if (entry == null ||
        !ref.read(communityBoardProvider).offerStillOpen(entry, now)) {
      return null;
    }
    return entry;
  }

  bool _seatReserved(Group group, DateTime now) {
    final session = ref.read(authSessionProvider);
    final held = ref
        .read(communityBoardProvider)
        .openOfferCount(group.id, now, exceptUserId: session?.id);
    return group.openSeats > 0 && group.openSeats <= held;
  }

  Future<void> _acceptOffer(Group group) async {
    final user = ref.read(authSessionProvider);
    if (user == null) {
      return;
    }
    await _run(() async {
      final result = await ref
          .read(groupRepositoryProvider)
          .acceptWaitlist(
            groupId: group.id,
            userId: user.id,
            displayName: user.displayName,
          );
      if (!mounted) {
        return;
      }
      ref.invalidate(groupDetailViewModelProvider(group.id));
      ref.refreshHomeAfterMembership();
      final message = switch (result) {
        JoinSuccess() => 'Você entrou no grupo.',
        JoinFailure(:final reason) => GroupMessages.joinFailure(reason),
      };
      _snack(message);
    });
  }

  Future<void> _declineOffer(Group group) async {
    final user = ref.read(authSessionProvider);
    if (user == null) {
      return;
    }
    await _run(() async {
      await ref
          .read(groupRepositoryProvider)
          .declineWaitlist(groupId: group.id, userId: user.id);
      if (!mounted) {
        return;
      }
      ref.read(communityTickProvider.notifier).bump();
      ref.invalidate(groupDetailViewModelProvider(group.id));
      _snack(GroupMessages.waitlistDeclined);
    });
  }

  Future<void> _wait(Group group) async {
    final user = ref.read(authSessionProvider);
    if (user == null) {
      return;
    }
    final message = await ref
        .read(groupRepositoryProvider)
        .joinWaitlist(
          groupId: group.id,
          userId: user.id,
          displayName: user.displayName,
        );
    if (!mounted) {
      return;
    }
    _snack(message ?? GroupMessages.waitlistJoined);
  }

  Future<void> _joinWithCrew(Group group) async {
    final allowed = await ensureAdultBirthDate(context, ref);
    if (!allowed || !mounted) {
      return;
    }
    final request = await showPartyJoinSheet(context, group: group);
    if (request == null || !mounted) {
      return;
    }
    if (request.choice == PartyChoice.solo) {
      await _join();
      return;
    }
    await _run(() async {
      final failure = await ref
          .read(groupDetailViewModelProvider(widget.groupId).notifier)
          .joinParty(request.companions);
      if (!mounted) {
        return;
      }
      final message = failure == null
          ? 'Vagas reservadas. Cada pessoa paga a própria parte.'
          : (failure.detail ?? GroupMessages.joinFailure(failure.reason));
      _snack(message);
    });
  }

  Future<void> _join() async {
    final allowed = await ensureAdultBirthDate(context, ref);
    if (!allowed || !mounted) {
      return;
    }
    final current = ref
        .read(groupDetailViewModelProvider(widget.groupId))
        .asData
        ?.value;
    if (current != null) {
      final ready = await ensurePlayProfileForGroup(
        context,
        ref,
        current.entryRules,
      );
      if (!ready || !mounted) {
        return;
      }
    }
    await _run(() async {
      final reason = await ref
          .read(groupDetailViewModelProvider(widget.groupId).notifier)
          .join();
      if (!mounted) {
        return;
      }
      final message = reason == null
          ? 'Você entrou. Pague a sua parte para a vaga valer.'
          : GroupMessages.joinFailure(reason);
      _snack(message);
    });
  }

  Future<void> _leave(Group group) async {
    final previewRefunds = GroupRules.refundsOnParticipantCancel(
      startsAt: group.startsAt,
      now: ref.read(clockProvider).now(),
      window: group.cancelWindow,
    );
    final me = _local(group);
    final paid = me != null && me.payment == PaymentStatus.paid;
    final reserved = me != null && me.payment == PaymentStatus.reserved;
    final expectsRefund = paid && previewRefunds;
    final refundCents = expectsRefund
        ? await ref
              .read(groupRepositoryProvider)
              .previewLeaveRefund(
                group.id,
                userId: ref.read(currentUserProvider).id,
              )
        : null;
    if (!mounted) {
      return;
    }
    final accepted = await showLeaveDialog(
      context,
      refunds: expectsRefund,
      paid: paid,
      reserved: reserved,
      refundCents: refundCents,
      hours: GroupMessages.cancelHours(group.cancelWindow),
    );
    if (!accepted || !mounted) {
      return;
    }
    setState(() => _leavePreview = expectsRefund);
    await _run(() async {
      final result = await ref
          .read(groupDetailViewModelProvider(widget.groupId).notifier)
          .leave();
      if (!mounted || result == null) {
        return;
      }
      final message = switch (result) {
        LeaveGroupSuccess(:final group) => _leaveSnack(
          group,
          previewRefunds: expectsRefund,
        ),
        LeaveGroupFailure() => GroupMessages.actionFailed,
      };
      _snack(message);
    });
  }

  String? _leaveMismatch(Participant? me) {
    final preview = _leavePreview;
    if (preview == null || me == null || me.occupiesSeat) {
      return null;
    }
    final refunded = _moneyBack(me.refund);
    if (refunded == preview) {
      return null;
    }
    return GroupMessages.leavePreviewChanged(refunded: refunded);
  }

  bool _moneyBack(RefundStatus? status) {
    return status == RefundStatus.refunded ||
        status == RefundStatus.refundPending;
  }

  Participant? _local(Group group) {
    for (final person in group.participants) {
      if (person.isLocalUser) {
        return person;
      }
    }
    return null;
  }

  String _leaveSnack(Group group, {required bool previewRefunds}) {
    final me = _local(group);
    if (me?.payment == PaymentStatus.released ||
        me?.refundReason == RefundReason.holdReleased) {
      return GroupMessages.holdReleased;
    }
    final refunded = _moneyBack(me?.refund);
    if (refunded != previewRefunds) {
      return GroupMessages.leavePreviewChanged(refunded: refunded);
    }
    return refunded ? GroupMessages.leaveRefunded : GroupMessages.leaveDenied;
  }

  Future<void> _delete(Group group) async {
    final accepted = await showDeleteDialog(
      context,
      hours: GroupMessages.cancelHours(group.cancelWindow),
    );
    if (!accepted || !mounted) {
      return;
    }
    await _run(() async {
      final reason = await ref
          .read(groupDetailViewModelProvider(widget.groupId).notifier)
          .deleteGroup();
      if (!mounted) {
        return;
      }
      _snack(
        reason == null
            ? GroupMessages.deletedSnack
            : GroupMessages.deleteFailure(
                reason,
                hours: GroupMessages.cancelHours(group.cancelWindow),
              ),
      );
    });
  }

  Future<void> _remove(Participant person) async {
    final accepted = await showRemoveDialog(context, name: person.displayName);
    if (!accepted || !mounted) {
      return;
    }
    await _run(() async {
      final reason = await ref
          .read(groupDetailViewModelProvider(widget.groupId).notifier)
          .removeMember(person.id);
      if (!mounted) {
        return;
      }
      _snack(
        reason == null
            ? GroupMessages.removedSnack
            : GroupMessages.removeFailure(reason),
      );
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        _snack(GroupMessages.actionFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _snack(String message) {
    final wide = isScapeDesktop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: wide ? 480 : null,
        content: Text(message, textAlign: TextAlign.center),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.color,
    required this.foreground,
    required this.icon,
    required this.text,
  });

  final Color color;
  final Color foreground;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: foreground, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

GroupRoomPhoto _payCover(Group group) {
  return (
    asset: roomLandscapeAsset(groupCoverAsset(group)),
    url: group.coverUrl,
  );
}

/// Capa da sala escolhida. O Hero continua a foto do cartão.
class _GroupCover extends StatelessWidget {
  const _GroupCover({required this.group});

  final Group group;

  static const height = 300.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = roomFramedAsset(
      roomLandscapeAsset(groupCoverAsset(group)),
      wide: isScapeDesktop(context),
    );
    final hasCover = cover.isNotEmpty || group.coverUrl.isNotEmpty;
    final photo = ScapePhoto(
      asset: cover,
      url: group.coverUrl,
      semanticLabel: group.roomName,
    );
    // O letreiro do banner fica na base da arte. A faixa de baixo da capa
    // recebe o degradê e o nome do grupo, então o banner sobe para o
    // título da sala continuar inteiro.
    final art = roomPhotoKeepsFullBanner(cover)
        ? Padding(padding: const EdgeInsets.only(bottom: 118), child: photo)
        : photo;
    final framed = !hasCover
        ? photo
        : HeroMode(
            enabled: scapeAnimationsEnabled(context),
            child: Hero(
              tag: groupHeroTag(group.id),
              child: Material(
                type: MaterialType.transparency,
                child: SizedBox.expand(child: art),
              ),
            ),
          );

    return SizedBox(
      key: AppKeys.groupCover,
      height: height,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          framed,
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x330E1716),
                  Color(0x000E1716),
                  Color(0xCC0E1716),
                  Color(0xF20E1716),
                ],
                stops: [0, 0.28, 0.62, 1],
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.roomName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                HouseLink(
                  houseId: group.houseId,
                  scope: 'capa-${group.id}',
                  label: '${group.houseName} · ${group.neighborhood}',
                  maxLines: 2,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.92),
                  ),
                ),
                Text(
                  group.cityName,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.84),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// Perfil da sala escolhida: fotos, história e a ficha, com o link completo.
class _RoomProfile extends StatelessWidget {
  const _RoomProfile({required this.group, required this.addressQuery});

  final Group group;
  final String addressQuery;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final address =
        '${group.streetAddress} · ${group.neighborhood} · ${group.cityName}';
    final shots = groupRoomPhotos(group);
    return _SectionCard(
      icon: Icons.meeting_room_outlined,
      title: 'Sobre a sala',
      child: Column(
        key: AppKeys.roomProfile,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            key: AppKeys.groupRoomGallery,
            height: 112,
            child: shots.isEmpty
                ? const Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 148,
                      child: ClipRRect(
                        borderRadius: BorderRadius.all(Radius.circular(16)),
                        child: MediaPlaceholder(
                          kind: MediaPlaceholderKind.room,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: shots.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final shot = shots[index];
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: SizedBox(
                          width: 148,
                          child: ScapePhoto(
                            asset: roomFramedAsset(
                              roomLandscapeAsset(shot.asset),
                              wide: isScapeDesktop(context),
                            ),
                            url: shot.url,
                            semanticLabel:
                                '${group.roomName}, foto ${index + 1}',
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 14),
          if (group.roomTheme.isNotEmpty) ...[
            Text(
              'História',
              style: theme.textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              group.roomTheme,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.35),
            ),
            const SizedBox(height: 8),
          ],
          _FactRow(
            icon: Icons.timer_outlined,
            label: 'Duração',
            value: '${group.durationMinutes} min',
          ),
          _FactRow(
            icon: Icons.speed,
            label: 'Dificuldade',
            value: group.difficulty.labelPt,
          ),
          _FactRow(
            icon: Icons.groups_outlined,
            label: 'Capacidade',
            value: playerRangeLabel(
              minimum: group.roomMinimum,
              maximum: group.roomCapacity,
            ),
          ),
          _FactRow(
            icon: Icons.payments_outlined,
            label: 'Preço',
            value: '${formatPrice(group.priceCents)} por pessoa',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.storefront_outlined,
                  size: 20,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Casa',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      HouseLink(
                        houseId: group.houseId,
                        scope: 'fato-${group.id}',
                        label: group.houseName,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (group.streetAddress.isNotEmpty) ...[
            _FactRow(
              icon: Icons.place_outlined,
              label: 'Endereço',
              value: address,
              valueKey: AppKeys.roomAddress,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: AppKeys.openMaps,
                  onPressed: () => openExternalUrl(googleMapsUri(addressQuery)),
                  icon: const Icon(Icons.map_outlined),
                  label: const Text(GroupMessages.openMaps),
                ),
                OutlinedButton.icon(
                  key: AppKeys.openWaze,
                  onPressed: () => openExternalUrl(wazeUri(addressQuery)),
                  icon: const Icon(Icons.navigation_outlined),
                  label: const Text(GroupMessages.openWaze),
                ),
              ],
            ),
          ],
          const SizedBox(height: 4),
          TextButton.icon(
            key: AppKeys.openRoomDetail,
            onPressed: () => context.push('/salas/${group.roomId}'),
            icon: const Icon(Icons.arrow_forward),
            label: const Text('Ver a sala completa'),
          ),
        ],
      ),
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueKey,
  });

  final IconData icon;
  final String label;
  final String value;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  value,
                  key: valueKey,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({required this.group, required this.me});

  final Group group;
  final Participant? me;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final seated = [
      for (final person in group.participants)
        if (person.occupiesSeat) person,
    ];
    final mine = me;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          formatPrice(group.priceCents),
          key: AppKeys.priceLabel,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Por pessoa · ${GroupMessages.chargeOnlyIfCloses}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          GroupMessages.shareProgress(
            closed: group.isFull && !group.isCancelled,
            paid: group.paidSeats,
            reserved: group.reservedSeats,
            seated: group.seatedCount,
          ),
          key: AppKeys.paidProgress,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: scheme.primary,
          ),
        ),
        if (mine != null && mine.occupiesSeat) ...[
          const SizedBox(height: 4),
          Text(
            GroupMessages.yourShare(mine.payment),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        if (mine != null &&
            GroupMessages.refundLabel(
                  mine,
                  hours: GroupMessages.cancelHours(group.cancelWindow),
                ) !=
                null) ...[
          const SizedBox(height: 4),
          if (GroupMessages.refundLabel(
                mine,
                hours: GroupMessages.cancelHours(group.cancelWindow),
              ) !=
              null)
            Text(
              GroupMessages.refundLabel(
                mine,
                hours: GroupMessages.cancelHours(group.cancelWindow),
              )!,
              key: AppKeys.refundStatus,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
        ],
        const SizedBox(height: 12),
        for (var index = 0; index < seated.length; index++) ...[
          if (index > 0) const SizedBox(height: 8),
          _PayerRow(person: seated[index]),
        ],
        if (mine != null) ...[
          const SizedBox(height: 12),
          _InvoiceSlot(group: group, seat: mine),
        ],
        const SizedBox(height: 10),
        Text(
          GroupMessages.paymentPolicy(
            closed: group.isFull && !group.isCancelled,
            hours: GroupMessages.cancelHours(group.cancelWindow),
          ),
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.35),
        ),
      ],
    );
  }
}

class _InvoiceSlot extends StatelessWidget {
  const _InvoiceSlot({required this.group, required this.seat});

  final Group group;
  final Participant seat;

  @override
  Widget build(BuildContext context) {
    final invoice = serviceInvoiceFor(group: group, seat: seat);
    if (invoice != null) {
      return ServiceInvoiceCard(invoice: invoice);
    }
    if (!seat.occupiesSeat) {
      return const SizedBox.shrink();
    }
    return Text(
      'A nota fiscal do serviço aparece quando a cobrança for confirmada.',
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.35),
    );
  }
}

class _PayerRow extends StatelessWidget {
  const _PayerRow({required this.person});

  final Participant person;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final paid = person.payment == PaymentStatus.paid;
    final tone = paid ? scheme.primary : scheme.secondary;
    return Row(
      children: [
        SeatFace(person: person, radius: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            person.displayName,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: tone.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            GroupMessages.paymentStatus(person.payment),
            style: theme.textTheme.labelMedium?.copyWith(
              color: tone,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}
