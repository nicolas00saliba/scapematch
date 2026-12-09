import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/app_scaffold.dart';
import 'package:scapematch/core/ui/pull_to_refresh.dart';
import 'package:scapematch/core/ui/scape_back_button.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/community/domain/community_board.dart';
import 'package:scapematch/providers/repositories.dart';

/// Gera os lembretes ao abrir Avisos, sem efeito colateral no build da tela.
class NoticeInbox extends AsyncNotifier<List<AppNotice>> {
  @override
  Future<List<AppNotice>> build() async {
    final session = ref.watch(authSessionProvider);
    ref.watch(communityTickProvider);
    if (session == null) {
      return const [];
    }
    final groups = await ref
        .watch(groupRepositoryProvider)
        .listForUser(session.id);
    final board = ref.read(communityBoardProvider);
    board.syncReminders(
      groups: groups,
      userId: session.id,
      now: ref.read(clockProvider).now(),
    );
    return board.visibleFor(session.id);
  }
}

final noticeInboxProvider = AsyncNotifierProvider<NoticeInbox, List<AppNotice>>(
  NoticeInbox.new,
);

class NoticeScreen extends ConsumerWidget {
  const NoticeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authSessionProvider);
    final inbox = ref.watch(noticeInboxProvider);
    final board = ref.watch(communityBoardProvider);
    final notices = inbox.asData?.value ?? const <AppNotice>[];
    final theme = Theme.of(context);
    return AppScaffold(
      desktopMaxWidth: AppScaffold.readingMax,
      appBar: AppBar(leading: ScapeBackButton(), title: Text('Avisos')),
      body: PullToRefresh(
        onRefresh: () => reloadProviders(ref, [noticeInboxProvider.future]),
        child: ListView(
          physics: pullToRefreshPhysics,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Text(
              'Os lembretes ficam neste aparelho. O aviso no celular chega quando houver conta de verdade.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            for (final kind in _accountPrefKinds) ...[
              SwitchListTile(
                key: AppKeys.noticePref(kind.name),
                contentPadding: EdgeInsets.zero,
                title: Text(_prefTitle(kind)),
                value: user == null || board.prefOn(user.id, kind),
                onChanged: user == null
                    ? null
                    : (value) {
                        board.setPref(user.id, kind, value);
                        ref.read(communityTickProvider.notifier).bump();
                      },
              ),
            ],
            const SizedBox(height: 12),
            if (inbox.isLoading && !inbox.hasValue)
              const Text('Carregando avisos...')
            else if (notices.isEmpty)
              const Text('Nenhum aviso agora.')
            else
              for (final notice in notices)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(notice.title),
                  subtitle: Text(notice.body),
                ),
          ],
        ),
      ),
    );
  }
}

/// Preferências que já existiam na tela de avisos. Os avisos de amigos
/// e turmas entram na lista, sem um interruptor novo para cada um.
const _accountPrefKinds = <NoticeKind>[
  NoticeKind.reminder24h,
  NoticeKind.reminder2h,
  NoticeKind.paymentDeadline,
  NoticeKind.waitlistOffer,
  NoticeKind.groupClosed,
  NoticeKind.noShowWarning,
];

String _prefTitle(NoticeKind kind) {
  return switch (kind) {
    NoticeKind.reminder24h => 'Lembrete 24 h antes',
    NoticeKind.reminder2h => 'Lembrete 2 h antes',
    NoticeKind.paymentDeadline => 'Prazo do grupo perto',
    NoticeKind.waitlistOffer => 'Vaga na lista de espera',
    NoticeKind.groupClosed => 'Grupo que não confirmou',
    NoticeKind.noShowWarning => 'Aviso de falta',
    NoticeKind.friendRequest => 'Pedido de amizade',
    NoticeKind.friendAccepted => 'Amizade aceita',
    NoticeKind.crewInvite => 'Convite de turma',
    NoticeKind.partySeat => 'Vaga reservada pela turma',
  };
}
