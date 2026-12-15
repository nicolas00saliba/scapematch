/// Anúncio de que o EscapeMatch chega às lojas.
///
/// Para mudar a data ou ligar as fichas, edite [StoreLaunchConfig.standard].
/// Antes de [StoreLaunchConfig.liveOn] o aviso fica na Home, com os selos
/// oficiais e sem link. A partir desse dia, se houver URL, os selos passam
/// a abrir a ficha. Sem URL, o aviso some.
class StoreLaunchConfig {
  const StoreLaunchConfig({
    required this.liveOn,
    this.googlePlayUrl,
    this.appStoreUrl,
  });

  /// O que está no ar. Nulo significa que a ficha ainda não existe.
  static final StoreLaunchConfig standard = StoreLaunchConfig(
    liveOn: DateTime(2027, 2, 1),
  );

  /// Início do dia 1º de fevereiro de 2027 no fuso do aparelho.
  /// A partir daí o aviso de “em breve” não aparece mais.
  final DateTime liveOn;

  /// Ficha da Google Play. Nulo enquanto ela não existir.
  final String? googlePlayUrl;

  /// Ficha da App Store. Nulo enquanto ela não existir.
  final String? appStoreUrl;

  static const announceHeadline =
      'O EscapeMatch chega à Google Play e à App Store em 1º de fevereiro de 2027.';

  static const announceSubline = 'Até lá, jogue pela web.';

  static const soonLabel = 'Em breve';

  static const liveHeadline =
      'O EscapeMatch está na Google Play e na App Store.';

  static const liveSubline = 'Também dá para jogar pela web.';

  bool isBeforeLaunch(DateTime now) => now.isBefore(liveOn);

  bool get hasStoreUrl => _filled(googlePlayUrl) || _filled(appStoreUrl);

  /// Aviso de lançamento, ainda sem link.
  bool announcesAt(DateTime now) => isBeforeLaunch(now);

  /// Selos com link, no lugar do aviso.
  bool linksAt(DateTime now) => !isBeforeLaunch(now) && hasStoreUrl;

  bool isVisible(DateTime now) => announcesAt(now) || linksAt(now);

  String? urlForGoogle() => _filled(googlePlayUrl) ? googlePlayUrl : null;

  String? urlForApple() => _filled(appStoreUrl) ? appStoreUrl : null;

  static bool _filled(String? url) => url != null && url.trim().isNotEmpty;
}
