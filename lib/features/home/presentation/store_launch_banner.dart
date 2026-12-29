import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:scapematch/core/mode/app_mode.dart';
import 'package:scapematch/core/sharing/external_url_launch.dart';
import 'package:scapematch/core/supabase/scape_backend.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/core/ui/example_data_banner.dart';
import 'package:scapematch/features/home/domain/store_launch.dart';
import 'package:scapematch/providers/repositories.dart';

/// Configuração do aviso. Os testes trocam a data e as URLs.
final storeLaunchConfigProvider = Provider<StoreLaunchConfig>(
  (ref) => StoreLaunchConfig.standard,
);

/// Verdadeiro enquanto a faixa deve aparecer.
final storeLaunchVisibleProvider = Provider<bool>((ref) {
  final now = ref.watch(clockProvider).now();
  return ref.watch(storeLaunchConfigProvider).isVisible(now);
});

/// Cartão no topo da Home, separado do cabeçalho.
///
/// Não fecha: é curto, não cobre o conteúdo e some sozinho em
/// [StoreLaunchConfig.liveOn]. Guardar um “fechar” esconderia a data
/// de quem tocou sem querer.
///
/// No site o cartão abriga o selo de demonstração. A altura fica em
/// [desktopBandHeight] para a primeira fileira de grupos continuar
/// cabendo em 720px depois do respiro até o cabeçalho. No celular
/// o cartão fica acima do selo.
class StoreLaunchBanner extends ConsumerWidget {
  const StoreLaunchBanner({super.key, required this.embedDemoChip});

  /// No site, o selo de demonstração mora dentro da faixa.
  final bool embedDemoChip;

  static const petroleum = Color(0xFF0F4C4A);
  static const ink = Color(0xFFE7E1D6);
  static const orange = Color(0xFFF08A4B);

  /// Recuo lateral: o cartão alinha com o cabeçalho da Home.
  static const inset = 16.0;

  /// Canto do cartão, no mesmo raio dos blocos da sala.
  static const radius = 16.0;

  /// Respiro entre o cartão e o cabeçalho (logo, cidade, Todos).
  static const headerGap = 16.0;

  /// Altura visível dos selos no site. A Apple pede 40px na tela.
  static const desktopBadge = 40.0;

  /// No celular a faixa é estreita. A Apple aceita menos de 40px num
  /// banner curto, se o texto do selo continuar legível. A Google pede
  /// no mínimo 28px e um selo pelo menos do tamanho do outro.
  static const phoneBadge = 28.0;

  /// 7 + 28 + 7 + 28 + 7. A folga é um quarto da altura do selo.
  static const phoneBandHeight = 77.0;

  /// No site o selo da Apple continua com 40px. A faixa antiga tinha
  /// 60px; 52px, com o texto sem o vão de 2px, libera o respiro do
  /// cabeçalho sem cortar o selo nem empurrar a primeira fileira.
  static const desktopBandHeight = 52.0;

  /// Folga vertical do selo no site, dentro de [desktopBandHeight].
  static const desktopBadgeClear = 6.0;

  /// O PNG oficial tem 646×250. A arte opaca ocupa 192px de altura;
  /// o resto é transparência do arquivo, não um corte nosso.
  static const googleFileWidth = 646.0;
  static const googleFileHeight = 250.0;
  static const googleInkHeight = 192.0;

  static const appleFileWidth = 119.66407;
  static const appleFileHeight = 40.0;

  static const googleAsset = 'assets/brand/google_play_badge_pt_br.png';
  static const appleAsset = 'assets/brand/app_store_badge_pt_br.svg';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(storeLaunchConfigProvider);
    final now = ref.watch(clockProvider).now();
    if (!config.isVisible(now)) {
      return const SizedBox.shrink();
    }
    final announce = config.announcesAt(now);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: inset),
      child: Material(
        key: AppKeys.storeLaunchBanner,
        color: petroleum,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: DecoratedBox(
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: orange, width: 3)),
          ),
          child: embedDemoChip
              ? _DesktopBody(config: config, announce: announce)
              : _PhoneBody(config: config, announce: announce),
        ),
      ),
    );
  }
}

class _DesktopBody extends StatelessWidget {
  const _DesktopBody({required this.config, required this.announce});

  final StoreLaunchConfig config;
  final bool announce;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 13, right: 4),
      child: Row(
        children: [
          if (kShowDemoChrome && !scapeUsesLiveBackend) ...const [
            SizedBox(
              width: 168,
              height: StoreLaunchBanner.desktopBandHeight,
              child: Center(child: ExampleDataBanner()),
            ),
            SizedBox(width: 8),
          ],
          Expanded(
            child: _Copy(config: config, announce: announce, lineGap: 0),
          ),
          _Badges(
            config: config,
            announce: announce,
            visibleHeight: StoreLaunchBanner.desktopBadge,
          ),
        ],
      ),
    );
  }
}

class _PhoneBody extends StatelessWidget {
  const _PhoneBody({required this.config, required this.announce});

  final StoreLaunchConfig config;
  final bool announce;

  @override
  Widget build(BuildContext context) {
    final clear = StoreLaunchBanner.phoneBadge / 4;
    final badgeWidth =
        StoreLaunchBanner.phoneBadge *
        StoreLaunchBanner.googleFileWidth /
        StoreLaunchBanner.googleInkHeight;
    return SizedBox(
      height: StoreLaunchBanner.phoneBandHeight,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: clear),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textWidth = constraints.maxWidth - clear - badgeWidth;
            return Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: textWidth,
                      child: _Copy(
                        config: config,
                        announce: announce,
                        headlineSize: 14,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: clear),
                _StackedBadges(
                  config: config,
                  announce: announce,
                  visibleHeight: StoreLaunchBanner.phoneBadge,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _StackedBadges extends StatelessWidget {
  const _StackedBadges({
    required this.config,
    required this.announce,
    required this.visibleHeight,
  });

  final StoreLaunchConfig config;
  final bool announce;
  final double visibleHeight;

  @override
  Widget build(BuildContext context) {
    final clear = visibleHeight / 4;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _StoreBadge(
          visibleHeight: visibleHeight,
          label: announce ? 'App Store, em breve' : 'Abrir na App Store',
          url: announce ? null : config.urlForApple(),
          child: _AppStoreArt(visibleHeight: visibleHeight),
        ),
        SizedBox(height: clear),
        _StoreBadge(
          visibleHeight: visibleHeight,
          label: announce ? 'Google Play, em breve' : 'Abrir na Google Play',
          url: announce ? null : config.urlForGoogle(),
          child: _GooglePlayArt(visibleHeight: visibleHeight),
        ),
      ],
    );
  }
}

class _Copy extends StatelessWidget {
  const _Copy({
    required this.config,
    required this.announce,
    this.headlineSize = 14,
    this.lineGap = 2,
  });

  final StoreLaunchConfig config;
  final bool announce;
  final double headlineSize;
  final double lineGap;

  @override
  Widget build(BuildContext context) {
    final headline = announce
        ? StoreLaunchConfig.announceHeadline
        : StoreLaunchConfig.liveHeadline;
    final subline = announce
        ? StoreLaunchConfig.announceSubline
        : StoreLaunchConfig.liveSubline;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          headline,
          style: TextStyle(
            color: StoreLaunchBanner.ink,
            fontSize: headlineSize,
            height: 1.25,
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: lineGap),
        Text(
          announce ? '$subline ${StoreLaunchConfig.soonLabel}.' : subline,
          style: const TextStyle(
            color: StoreLaunchBanner.ink,
            fontSize: 12.5,
            height: 1.3,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _Badges extends StatelessWidget {
  const _Badges({
    required this.config,
    required this.announce,
    required this.visibleHeight,
  });

  final StoreLaunchConfig config;
  final bool announce;
  final double visibleHeight;

  @override
  Widget build(BuildContext context) {
    final clear = visibleHeight / 4;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: StoreLaunchBanner.desktopBadgeClear,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _StoreBadge(
            visibleHeight: visibleHeight,
            label: announce ? 'App Store, em breve' : 'Abrir na App Store',
            url: announce ? null : config.urlForApple(),
            child: _AppStoreArt(visibleHeight: visibleHeight),
          ),
          SizedBox(width: clear),
          _StoreBadge(
            visibleHeight: visibleHeight,
            label: announce ? 'Google Play, em breve' : 'Abrir na Google Play',
            url: announce ? null : config.urlForGoogle(),
            child: _GooglePlayArt(visibleHeight: visibleHeight),
          ),
        ],
      ),
    );
  }
}

class _StoreBadge extends StatelessWidget {
  const _StoreBadge({
    required this.visibleHeight,
    required this.label,
    required this.url,
    required this.child,
  });

  final double visibleHeight;
  final String label;
  final String? url;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final art = Semantics(
      image: true,
      label: label,
      link: url != null,
      button: url != null,
      child: child,
    );
    if (url == null) return art;
    return InkWell(onTap: () => launchExternalUrl(Uri.parse(url!)), child: art);
  }
}

class _GooglePlayArt extends StatelessWidget {
  const _GooglePlayArt({required this.visibleHeight});

  final double visibleHeight;

  @override
  Widget build(BuildContext context) {
    final width =
        visibleHeight *
        StoreLaunchBanner.googleFileWidth /
        StoreLaunchBanner.googleInkHeight;
    final height =
        visibleHeight *
        StoreLaunchBanner.googleFileHeight /
        StoreLaunchBanner.googleInkHeight;
    return SizedBox(
      width: width,
      height: visibleHeight,
      child: OverflowBox(
        alignment: Alignment.center,
        minWidth: 0,
        minHeight: 0,
        maxWidth: width,
        maxHeight: height,
        child: Image.asset(
          StoreLaunchBanner.googleAsset,
          width: width,
          height: height,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
          excludeFromSemantics: true,
        ),
      ),
    );
  }
}

class _AppStoreArt extends StatelessWidget {
  const _AppStoreArt({required this.visibleHeight});

  final double visibleHeight;

  @override
  Widget build(BuildContext context) {
    final width =
        visibleHeight *
        StoreLaunchBanner.appleFileWidth /
        StoreLaunchBanner.appleFileHeight;
    return SvgPicture.asset(
      StoreLaunchBanner.appleAsset,
      width: width,
      height: visibleHeight,
      fit: BoxFit.fill,
      excludeFromSemantics: true,
    );
  }
}
