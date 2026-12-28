import 'package:dominio/dominio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scapematch/core/formatting/money_format.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/features/auth/presentation/auth_controller.dart';
import 'package:scapematch/features/scape_points/data/player_wallet_gateway.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/catalog/presentation/room_catalog_view_model.dart';
import 'package:scapematch/features/scape_points/domain/free_session_progress.dart';
import 'package:scapematch/features/scape_points/domain/passport_book.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';
import 'package:scapematch/features/scape_points/presentation/free_session_progress_bar.dart';
import 'package:scapematch/features/scape_points/presentation/passport_card.dart';
import 'package:scapematch/features/scape_points/presentation/reward_rules_controller.dart';

/// Saldo e extrato. No modo real lê `my_scape_wallet`. Na demonstração,
/// os números são de exemplo.
class ScapePointsBody extends ConsumerStatefulWidget {
  const ScapePointsBody({
    super.key,
    this.preview,
    this.passportPreview,
    this.rules,
    this.freeSessionQuote,
  });

  /// Quando preenchido, a tela não chama o servidor.
  final ScapeWallet? preview;

  /// Regra vigente. Sem isto, a prévia usa o cache ou o padrão.
  final PublicRewardRules? rules;

  /// Passaporte junto do preview. Nulo deixa a aba só com o extrato.
  final PassportBook? passportPreview;

  /// Meta da prévia. Fora da prévia, a tela lê o catálogo da cidade.
  final FreeSessionQuote? freeSessionQuote;

  @override
  ConsumerState<ScapePointsBody> createState() => _ScapePointsBodyState();
}

class _ScapePointsBodyState extends ConsumerState<ScapePointsBody> {
  ScapeWallet? _wallet;
  PassportBook? _passport;
  var _loading = false;
  String? _error;
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.preview != null || !scapeUsesLiveBackend) return;
    _loading = true;
    Future<void>(() async {
      if (ref.read(authSessionProvider) == null) {
        if (!mounted) return;
        setState(() => _loading = false);
        return;
      }
      await _load();
    });
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final gateway = ref.read(playerWalletGatewayProvider);
    if (!gateway.signedIn) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _wallet = null;
        _passport = null;
        _error = null;
      });
      return;
    }
    try {
      final data = await gateway.myScapeWallet();
      final book = await _readPassport(gateway);
      if (!mounted) return;
      setState(() {
        _wallet = data == null ? null : ScapeWallet.fromJson(data);
        _passport = book;
        _loading = false;
        _error = _wallet == null
            ? 'Não foi possível ler os Scape Points.'
            : null;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Não foi possível ler os Scape Points.';
      });
    }
  }

  Future<PassportBook?> _readPassport(PlayerWalletGateway gateway) async {
    try {
      final data = await gateway.myPassport();
      if (data != null) {
        return PassportBook.fromJson(data);
      }
    } on Object {
      return null;
    }
    return null;
  }

  Future<void> _claim() async {
    final code = _code.text.trim();
    if (code.isEmpty) return;
    try {
      final result = await scapeSupabase.rpc(
        'claim_referral_code',
        params: {'p_code': code},
      );
      if (!mounted) return;
      final message = switch (result) {
        'ok' => 'Código aplicado.',
        'blocked' => 'Este código não pode ser usado nesta conta.',
        'late' => 'O código só entra no cadastro.',
        'exists' => 'Esta conta já tem um código.',
        'self' => 'Use o código de outra pessoa.',
        'rate_limited' =>
          'Você atingiu o limite de códigos de indicação desta hora. Tente de novo mais tarde.',
        _ => 'Código não encontrado.',
      };
      setState(() => _error = result == 'ok' ? null : message);
      if (result == 'ok') await _load();
    } on Object {
      if (!mounted) return;
      setState(() => _error = 'Não foi possível aplicar o código.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final previewRules = widget.rules ?? PublicRewardRules.fallback;
    if (widget.preview != null) {
      return ScapePointsView(
        wallet: widget.preview!,
        sample: identical(widget.preview, ScapeWallet.sample),
        passport: widget.passportPreview,
        rules: previewRules,
        freeSessionQuote: widget.freeSessionQuote,
      );
    }
    if (scapeUsesLiveBackend && ref.watch(authSessionProvider) == null) {
      return Text(_error ?? 'Entre para ver seus Scape Points.');
    }
    if (!scapeUsesLiveBackend) {
      return ScapePointsView(
        wallet: ScapeWallet.sample,
        sample: true,
        passport: PassportBook.sample,
        rules: previewRules,
        freeSessionQuote: _quote(ScapeWallet.sample.pointValueCents),
      );
    }
    final liveRules = ref.watch(rewardRulesProvider);
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final wallet = _wallet;
    if (wallet == null) {
      return Text(_error ?? 'Não foi possível ler os Scape Points.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScapePointsView(
          wallet: wallet,
          sample: false,
          passport: _passport,
          rules: liveRules,
          freeSessionQuote: _quote(wallet.pointValueCents),
        ),
        if (wallet.canClaim) ...[
          const SizedBox(height: 16),
          TextField(
            key: AppKeys.scapeReferralClaim,
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Código de quem indicou',
              helperText: referralCodeHint(liveRules),
              helperMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton(
              onPressed: _claim,
              child: const Text('Aplicar código'),
            ),
          ),
        ],
        if (_error != null) ...[const SizedBox(height: 8), Text(_error!)],
      ],
    );
  }

  /// Sala mais barata da cidade selecionada. O preço é `price_cents`
  /// por pessoa, o mesmo que a vitrine já mostra. A conversão é
  /// [pointsFromCents] com o `point_value_cents` da carteira.
  FreeSessionQuote _quote(int pointValueCents) {
    final catalog = ref.watch(roomCatalogViewModelProvider);
    return catalog.when(
      loading: () => quoteFreeSession(
        read: RoomPriceRead.loading,
        priceCents: const [],
        pointValueCents: pointValueCents,
      ),
      error: (error, stackTrace) => quoteFreeSession(
        read: RoomPriceRead.failed,
        priceCents: const [],
        pointValueCents: pointValueCents,
      ),
      data: (rooms) => quoteFreeSession(
        read: RoomPriceRead.ready,
        priceCents: [for (final listing in rooms) listing.room.priceCents],
        pointValueCents: pointValueCents,
      ),
    );
  }
}

class ScapePointsView extends StatelessWidget {
  const ScapePointsView({
    super.key,
    required this.wallet,
    required this.sample,
    this.passport,
    this.rules = PublicRewardRules.fallback,
    this.freeSessionQuote,
  });

  final ScapeWallet wallet;
  final bool sample;
  final PassportBook? passport;
  final PublicRewardRules rules;

  /// Nulo esconde a barra. A prévia de teste passa a meta na mão.
  final FreeSessionQuote? freeSessionQuote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          key: AppKeys.scapePointsBalance,
          color: scheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Scape Points',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${formatPoints(wallet.availablePoints)} disponíveis',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(formatPrice(wallet.availableCents)),
                const SizedBox(height: 8),
                Text('${formatPoints(wallet.pendingPoints)} pontos chegando'),
                if (wallet.freeSlotEnabled) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${formatPoints(wallet.backedPoints)} pontos de indicação e de cashback podem cobrir a vaga. ${formatPoints(wallet.unbackedPoints)} pontos de boas-vindas e promoção ficam no teto atual.',
                  ),
                ],
                const SizedBox(height: 8),
                if (wallet.redeemMinPoints > 0 &&
                    wallet.availablePoints < wallet.redeemMinPoints) ...[
                  Text(
                    'Faltam ${formatPoints(wallet.redeemMinPoints - wallet.availablePoints)} pontos pra usar na sua próxima sala.',
                  ),
                ] else
                  const Text(
                    'Dá para pagar a sala em dinheiro, em pontos ou nos dois.',
                  ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  key: const Key('scape-level-progress'),
                  value: wallet.levelProgress,
                ),
                const SizedBox(height: 6),
                Text('Nível ${wallet.tierLabel}. ${wallet.tierProgress}'),
                const SizedBox(height: 8),
                Text(
                  rewardProgramLine(rules),
                  key: const Key('reward-program-line'),
                ),
                const SizedBox(height: 8),
                Text(
                  '100 pontos = ${formatPrice(rules.pointValueCents * 100)}. Não vencem e não sacam. Servem para pagar a sua parte da sala.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                if (sample) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Números de exemplo. Nada aqui é uma carteira real.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FreeSessionGoalView(
          points: wallet.availablePoints,
          quote: freeSessionQuote,
        ),
        const SizedBox(height: 12),
        _CodeRow(code: wallet.referralCode, rules: rules),
        if (passport != null) ...[
          const SizedBox(height: 16),
          PassportCard(book: passport!),
        ],
        const SizedBox(height: 16),
        Text(
          'Extrato',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        if (wallet.entries.isEmpty)
          const Text('Nenhum lançamento ainda.')
        else
          for (final entry in wallet.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.title),
                subtitle: Text(entry.detail),
                trailing: Text(
                  entry.kind == 'release'
                      ? 'liberado'
                      : '${entry.adds ? '+' : '−'}${formatPoints(entry.points)}',
                ),
              ),
            ),
      ],
    );
  }
}

class _CodeRow extends StatelessWidget {
  const _CodeRow({required this.code, required this.rules});

  final String code;
  final PublicRewardRules rules;

  @override
  Widget build(BuildContext context) {
    final shown = code.isEmpty
        ? 'Seu código aparece depois do cadastro.'
        : code;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Seu código: $shown', key: AppKeys.scapeReferralCode),
            ),
            if (code.isNotEmpty)
              IconButton(
                tooltip: 'Copiar código',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: code));
                },
                icon: const Icon(Icons.copy_outlined),
              ),
          ],
        ),
        Text(ownReferralHint(rules)),
      ],
    );
  }
}
