import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Marca do jogador aprovada em 2026-12-22. O Parceiro segue no pin anterior.
///
/// [ScapeLogoVariant.full] é o símbolo mais o letreiro. Cabe no topo largo
/// e na introdução. [ScapeLogoVariant.mark] é só o pin, para a barra do
/// celular, o favicon e os ícones. O app da casa usa o pin com um selo.
///
/// O SVG completo escreve o letreiro com a fonte Poppins. O widget desenha
/// essas letras aqui, em Poppins 500, para o texto não depender da fonte
/// instalada no aparelho. O desenho do pin continua o do arquivo.
enum ScapeLogoVariant { full, mark }

/// A partir desta largura o topo mostra o logo completo.
const scapeWideLogoWidth = 960.0;

class ScapeLogo extends StatelessWidget {
  const ScapeLogo({
    super.key,
    this.variant = ScapeLogoVariant.full,
    this.height = 40,
    this.onDark,
    this.onTap,
    this.wordmarkAbsorb = 0,
    this.markImage,
    this.pinArt,
  });

  final ScapeLogoVariant variant;
  final double height;

  /// Versão clara, para foto escura. Nulo segue o tema.
  final bool? onDark;
  final VoidCallback? onTap;

  /// 0 deixa o letreiro ao lado do símbolo. 1 já o enfiou no pin.
  /// No meio, o letreiro desliza para a esquerda e some na silhueta verde,
  /// como um trem entrando. A folga transparente do viewBox não corta as
  /// letras. O pin não muda de tamanho nem de proporção.
  final double wordmarkAbsorb;

  /// Pin em arquivo, no lugar do SVG. O Parceiro usa o logo com fundo
  /// preto. Nulo mantém o desenho compartilhado do jogador. A caixa
  /// continua [markAspectWidth] por [markAspectHeight].
  final ImageProvider? markImage;

  /// Pin já decodificado. A abertura usa isto para o letreiro e o símbolo
  /// nascerem no mesmo frame: [SvgPicture] e [Image] só pintam no frame
  /// seguinte ao futuro do arquivo.
  final ScapePinArt? pinArt;

  /// Preto do arquivo do Parceiro, #111111. A abertura usa esta cor na tela
  /// inteira. O pin transparente não leva um quadrado por cima.
  static const markImageBackground = Color(0xFF111111);

  static const pin = Color(0xFF0F4C4A);
  static const copper = Color(0xFFD2642A);
  static const pinOnDark = Color(0xFFF4F1EA);

  static const markAsset = 'assets/brand/logo_simbolo.svg';
  static const markOnDarkAsset = 'assets/brand/logo_simbolo_claro.svg';

  /// Pin desenhado quando o SVG não abre. A introdução continua de pé.
  static const pinFallbackKey = Key('scape-pin-fallback');

  /// O Parceiro carrega o mesmo caminho pelo pacote. Enquanto isso for
  /// verdade, ele continua no viewBox e no desenho anteriores.
  static bool legacyPartnerMark = false;

  /// viewBox do símbolo. A largura e a altura do pin usam esta razão:
  /// outra razão estica o disco branco.
  static double get markAspectWidth => legacyPartnerMark ? 200.0 : 198.0;
  static double get markAspectHeight => legacyPartnerMark ? 260.0 : 263.546;

  static Future<void> bindMarkForBundle([AssetBundle? bundle]) async {
    final assets = bundle ?? rootBundle;
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(assets);
      legacyPartnerMark =
          manifest.getAssetVariants(
            ScapePinLoader.packagedKey(markAsset),
          ) !=
          null;
    } on Object {
      legacyPartnerMark = false;
    }
  }

  /// Folga à direita do letreiro para o texto medido não ser cortado.
  static const wordmarkSlack = 16.0;

  static double pinWidthFor(double height) =>
      height * markAspectWidth / markAspectHeight;

  static double wordmarkGapFor(double height) => height * 0.18;

  static double wordmarkWidthFor(BuildContext context, double height) {
    final painter = TextPainter(
      text: TextSpan(text: 'EscapeMatch', style: _Wordmark.styleFor(height)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    return painter.width;
  }

  /// Largura do pin, do vão e do letreiro. Não muda enquanto o trem entra,
  /// para o pin não saltar no centro da tela.
  static double lockupWidthFor(BuildContext context, double height) {
    return pinWidthFor(height) +
        wordmarkGapFor(height) +
        wordmarkWidthFor(context, height) +
        wordmarkSlack;
  }

  bool _onDark(BuildContext context) {
    return onDark ?? Theme.of(context).brightness == Brightness.dark;
  }

  Widget _pin(bool dark) {
    final width = pinWidthFor(height);
    final ready = pinArt;
    if (ready != null) {
      return ready.build(width: width, height: height);
    }
    final image = markImage;
    if (image != null) {
      return Image(
        image: image,
        height: height,
        width: width,
        fit: BoxFit.contain,
        alignment: Alignment.center,
        excludeFromSemantics: true,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
      );
    }
    return _SafePin(
      assetName: dark ? markOnDarkAsset : markAsset,
      width: width,
      height: height,
      onDark: dark,
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = _onDark(context);
    final logo = variant == ScapeLogoVariant.mark
        ? _pin(dark)
        : _fullLogo(context, dark);
    final labeled = Semantics(
      label: variant == ScapeLogoVariant.mark ? 'EscapeMatch' : null,
      child: logo,
    );
    if (onTap == null) {
      return labeled;
    }
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: labeled,
      ),
    );
  }

  Widget _fullLogo(BuildContext context, bool dark) {
    final pinW = pinWidthFor(height);
    final width = lockupWidthFor(context, height);
    final gap = wordmarkGapFor(height);
    final absorb = wordmarkAbsorb.clamp(0.0, 1.0);
    final lane = width - pinW;
    final train = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(width: gap),
        _Wordmark(height: height, onDark: dark),
      ],
    );
    // A caixa não encolhe: o pin fica no lugar. O letreiro passa por baixo
    // do SVG, então some nos pixels verdes e não na folga do viewBox.
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (absorb <= 0)
            Positioned(
              left: pinW,
              top: 0,
              width: lane,
              height: height,
              child: Align(alignment: Alignment.centerLeft, child: train),
            )
          else if (absorb < 1)
            Positioned(
              left: 0,
              top: 0,
              width: width,
              height: height,
              child: ClipPath(
                clipper: _WordmarkTrainClipper(
                  pinWidth: pinW,
                  logoHeight: height,
                ),
                child: Transform.translate(
                  offset: Offset(pinW - absorb * lane, 0),
                  child: Align(alignment: Alignment.centerLeft, child: train),
                ),
              ),
            ),
          Positioned(
            left: 0,
            top: 0,
            width: pinW,
            height: height,
            child: _pin(dark),
          ),
        ],
      ),
    );
  }
}

/// Esconde o que já passou da silhueta, à esquerda.
///
/// O viewBox é 200×260 e o círculo verde vai de x=10 a x=190 (centro 100,
/// raio 90; o pescoço do path está em y=154 e a ponta em y=250). A faixa
/// entre o verde e a caixa é transparente. Recortar na borda da caixa faz
/// as letras sumirem nessa faixa, que no branco da splash parece um halo.
///
/// O desenho do pin fica por cima e cobre as letras nos pixels opacos.
/// Aqui o recorte só fecha a saída esquerda, para o começo do letreiro não
/// reaparecer na folga transparente do outro lado. Ele entra um pixel no
/// verde para o antialiasing da borda não deixar um fiapo de letra.
class _WordmarkTrainClipper extends CustomClipper<Path> {
  const _WordmarkTrainClipper({
    required this.pinWidth,
    required this.logoHeight,
  });

  final double pinWidth;
  final double logoHeight;

  static const _tuck = 1.0;
  static const _cx = 100.0;
  static const _cy = 100.0;
  static const _radius = 90.0;
  static const _neckY = 154.0;
  static const _neckLeft = 28.0;
  static const _tipY = 250.0;
  static const _tipX = 100.0;

  double _leftEdge(double y) {
    if (!ScapeLogo.legacyPartnerMark) {
      return _leftEdgeNew(y);
    }
    final sx = pinWidth / ScapeLogo.markAspectWidth;
    final sy = logoHeight / ScapeLogo.markAspectHeight;
    final yb = sy == 0 ? 0.0 : y / sy;
    final top = _cy - _radius;
    if (yb <= top || yb >= _tipY) {
      return pinWidth;
    }
    final double xVb;
    if (yb <= _neckY) {
      final dy = yb - _cy;
      final rest = _radius * _radius - dy * dy;
      final dx = rest <= 0 ? 0.0 : math.sqrt(rest);
      xVb = _cx - dx;
    } else {
      final t = (yb - _neckY) / (_tipY - _neckY);
      xVb = _neckLeft + (_tipX - _neckLeft) * t;
    }
    return xVb * sx + _tuck;
  }

  /// Silhueta aprovada em 2026-12-22. O viewBox começa em (10, 10).
  double _leftEdgeNew(double y) {
    const vbX = 1.0;
    const vbY = 1.0;
    const vbW = 198.0;
    const vbH = 263.546;
    final sx = pinWidth / vbW;
    final sy = logoHeight / vbH;
    final yb = vbY + (sy == 0 ? 0.0 : y / sy);
    const cy = 100.001;
    const radius = 90.0;
    const tipY = 255.546;
    if (yb <= cy - radius || yb >= tipY) {
      return pinWidth;
    }
    final double xAbs;
    if (yb <= cy) {
      final dy = yb - cy;
      final rest = radius * radius - dy * dy;
      final dx = rest <= 0 ? 0.0 : math.sqrt(rest);
      xAbs = 100.0 - dx;
    } else {
      xAbs = _cubicLeftX(yb);
    }
    return (xAbs - vbX) * sx + _tuck;
  }

  /// Lado esquerdo, da cintura até a ponta.
  static double _cubicLeftX(double y) {
    const y0 = 100.001;
    const y1 = 149.177;
    const y2 = 181.814;
    const y3 = 255.546;
    const x0 = 10.0;
    const x1 = 10.001;
    const x2 = 50.278;
    const x3 = 100.0;
    var low = 0.0;
    var high = 1.0;
    for (var i = 0; i < 18; i++) {
      final t = (low + high) / 2;
      final u = 1 - t;
      final yy = u * u * u * y0 + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t * y3;
      if (yy < y) {
        low = t;
      } else {
        high = t;
      }
    }
    final t = (low + high) / 2;
    final u = 1 - t;
    return u * u * u * x0 + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t * x3;
  }

  @override
  Path getClip(Size size) {
    final path = Path()..moveTo(size.width, 0);
    const samples = 96;
    for (var i = 0; i <= samples; i++) {
      final y = size.height * i / samples;
      path.lineTo(_leftEdge(y), y);
    }
    path
      ..lineTo(size.width, size.height)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant _WordmarkTrainClipper oldDelegate) {
    return oldDelegate.pinWidth != pinWidth ||
        oldDelegate.logoHeight != logoHeight;
  }
}

/// Abre o SVG do pin no jogador e no Parceiro.
///
/// O jogador é o próprio pacote `scapematch`. O bundle dele registra
/// `assets/brand/logo_simbolo.svg` (e o claro). O Parceiro depende do
/// pacote, então o mesmo arquivo entra como
/// `packages/scapematch/assets/brand/...`.
///
/// `SvgPicture.asset(..., package: 'scapematch')` pede sempre a chave com
/// prefixo. No bundle do jogador — inclusive no build web — essa chave não
/// existe: o SVG não pinta e sobra o letreiro, que é texto. A caixa do pin
/// continua no [Stack]; o buraco é o desenho que não carregou.
///
/// O arquivo do próprio app vem primeiro. O Jogador publica o pin novo.
/// O Parceiro guarda o pin anterior em `assets/brand/` e não herda o novo.
class ScapePinLoader extends SvgAssetLoader {
  const ScapePinLoader(super.assetName, {super.assetBundle});

  static const sharedPackage = 'scapematch';

  static String packagedKey(String assetName) =>
      'packages/$sharedPackage/$assetName';

  @override
  Future<ByteData?> prepareMessage(BuildContext? context) async {
    final bundle = _bundle(context);
    // O arquivo do próprio app ganha. O Jogador publica o pin novo em
    // assets/brand. O Parceiro guarda o pin anterior no mesmo caminho e
    // não herda o arquivo novo do pacote.
    if (await _has(bundle, assetName)) {
      return bundle.load(assetName);
    }
    final packaged = packagedKey(assetName);
    if (await _has(bundle, packaged)) {
      return bundle.load(packaged);
    }
    throw FlutterError('Unable to load asset: $assetName');
  }

  /// Bytes do SVG na chave que este bundle realmente tem.
  @visibleForTesting
  Future<ByteData> readSvg() async {
    final bytes = await prepareMessage(null);
    if (bytes == null) {
      throw FlutterError('Unable to load asset: $assetName');
    }
    return bytes;
  }

  AssetBundle _bundle(BuildContext? context) {
    if (assetBundle != null) {
      return assetBundle!;
    }
    if (context != null) {
      return DefaultAssetBundle.of(context);
    }
    return rootBundle;
  }

  static Future<bool> _has(AssetBundle bundle, String key) async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(bundle);
      return manifest.getAssetVariants(key) != null;
    } on Object {
      try {
        await bundle.load(key);
        return true;
      } on FlutterError {
        return false;
      }
    }
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.height, required this.onDark});

  final double height;
  final bool onDark;

  static TextStyle styleFor(double height) {
    final size = height * 0.52;
    // O SVG usa letter-spacing -1 em 128px.
    return TextStyle(
      fontFamily: 'Poppins',
      fontWeight: FontWeight.w500,
      fontSize: size,
      letterSpacing: size * -1 / 128,
      height: 1,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: height * 0.08),
      child: Text.rich(
        TextSpan(
          style: styleFor(height),
          children: [
            TextSpan(
              text: 'Escape',
              style: TextStyle(
                color: onDark ? ScapeLogo.pinOnDark : ScapeLogo.pin,
              ),
            ),
            const TextSpan(
              text: 'Match',
              style: TextStyle(color: ScapeLogo.copper),
            ),
          ],
        ),
      ),
    );
  }
}

/// Carrega o SVG sem deixar o erro subir ao Sentry. Se o arquivo falha,
/// o fallback pinta o pin e a tela segue.
class _SafePin extends StatefulWidget {
  const _SafePin({
    required this.assetName,
    required this.width,
    required this.height,
    required this.onDark,
  });

  final String assetName;
  final double width;
  final double height;
  final bool onDark;

  @override
  State<_SafePin> createState() => _SafePinState();
}

class _SafePinState extends State<_SafePin> {
  var _failed = false;

  var _probing = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _probe();
  }

  @override
  void didUpdateWidget(covariant _SafePin oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetName != widget.assetName) {
      _failed = false;
      _probing = false;
      _probe();
    }
  }

  /// O flutter_svg manda o loader para um isolate. O aviso de falha fica
  /// neste State, fora do objeto que atravessa o isolate. O bundle é o
  /// mesmo da tela: o teste troca o arquivo pelo [DefaultAssetBundle].
  Future<void> _probe() async {
    if (_probing || _failed) {
      return;
    }
    _probing = true;
    final assetName = widget.assetName;
    final bundle = DefaultAssetBundle.of(context);
    try {
      await ScapePinLoader(assetName, assetBundle: bundle).readSvg();
    } on Object {
      if (!mounted || _failed || widget.assetName != assetName) {
        return;
      }
      setState(() {
        _failed = true;
      });
    } finally {
      _probing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return ScapePinFallback(
        width: widget.width,
        height: widget.height,
        onDark: widget.onDark,
      );
    }
    // O primeiro quadro já monta o SvgPicture: testes e o layout medem o pin
    // antes do arquivo voltar. O loader da tela engole a falha para o erro
    // não subir ao Sentry; [ScapePinLoader.readSvg] continua denunciando
    // arquivo ausente.
    return SvgPicture(
      _QuietPinLoader(widget.assetName),
      height: widget.height,
      width: widget.width,
      fit: BoxFit.contain,
      alignment: Alignment.center,
      excludeFromSemantics: true,
      errorBuilder: (context, error, stackTrace) {
        return ScapePinFallback(
          width: widget.width,
          height: widget.height,
          onDark: widget.onDark,
        );
      },
    );
  }
}

/// SVG mínimo só para o [SvgPicture] não estourar quando o arquivo falta.
const _missingPinSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="1 1 198 263.546"></svg>';

/// Loader da tela: só o nome do arquivo, para o isolate do flutter_svg
/// não receber o State.
@visibleForTesting
SvgAssetLoader quietPinLoaderForTest(String assetName) =>
    _QuietPinLoader(assetName);

class _QuietPinLoader extends ScapePinLoader {
  const _QuietPinLoader(super.assetName);

  @override
  Future<ByteData?> prepareMessage(BuildContext? context) async {
    try {
      return await super.prepareMessage(context);
    } on Object {
      final units = _missingPinSvg.codeUnits;
      return ByteData.sublistView(Uint8List.fromList(units));
    }
  }
}

/// Pin mínimo quando o SVG não carrega. Mantém a caixa e as cores da marca
/// para o letreiro não ficar sozinho e a tela não cair.
class ScapePinFallback extends StatelessWidget {
  const ScapePinFallback({
    super.key = ScapeLogo.pinFallbackKey,
    required this.width,
    required this.height,
    required this.onDark,
  });

  final double width;
  final double height;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _PinFallbackPainter(onDark: onDark),
      ),
    );
  }
}

class _PinFallbackPainter extends CustomPainter {
  const _PinFallbackPainter({required this.onDark});

  final bool onDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) {
      return;
    }
    final fill = Paint()
      ..color = onDark ? ScapeLogo.pinOnDark : ScapeLogo.pin
      ..style = PaintingStyle.fill;
    final disc = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final copper = Paint()
      ..color = ScapeLogo.copper
      ..style = PaintingStyle.fill;
    final cx = size.width / 2;
    final cy = size.height * 100 / 263.546;
    final radius = size.width * 90 / 198;
    final path = Path()
      ..moveTo(cx, size.height * 0.97)
      ..cubicTo(
        size.width * 0.78,
        size.height * 0.68,
        size.width * 0.96,
        size.height * 0.56,
        size.width * 0.96,
        cy,
      )
      ..arcToPoint(
        Offset(size.width * 0.04, cy),
        radius: Radius.circular(radius),
        clockwise: false,
      )
      ..cubicTo(
        size.width * 0.04,
        size.height * 0.56,
        size.width * 0.22,
        size.height * 0.68,
        cx,
        size.height * 0.97,
      )
      ..close();
    canvas.drawPath(path, fill);
    canvas.drawCircle(Offset(cx, cy), size.width * 64 / 198, disc);
    canvas.drawCircle(
      Offset(size.width * 64 / 198, size.height * 78 / 263.546),
      size.width * 11 / 198,
      copper,
    );
    canvas.drawCircle(
      Offset(size.width * 136 / 198, size.height * 78 / 263.546),
      size.width * 11 / 198,
      copper,
    );
  }

  @override
  bool shouldRepaint(covariant _PinFallbackPainter oldDelegate) {
    return oldDelegate.onDark != onDark;
  }
}

/// Caixa do pin na proporção do viewBox. O retângulo não muda quando o
/// desenho chega: só o conteúdo.
class ScapePinBox extends StatelessWidget {
  const ScapePinBox({
    super.key,
    required this.assetName,
    required this.width,
    required this.height,
    required this.child,
  });

  final String assetName;
  final double width;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(width: width, height: height, child: child);
  }
}

/// Pin já pronto para pintar, sem outro futuro no meio.
///
/// O [SvgPicture] mostra um [SizedBox] vazio até o arquivo voltar. O
/// letreiro é [Text] e pinta nesse intervalo. A abertura espera esta
/// arte e só então monta os dois.
///
/// No web, `drawPicture` do SVG ainda aparece um quadro depois do texto,
/// mesmo com o picture já em mãos. O Parceiro não sofre isso porque o
/// pin é um bitmap. O SVG do jogador é rasterizado aqui, na mesma
/// proporção do viewBox, e pintado com [RawImage].
class ScapePinArt {
  ScapePinArt._({this.image, required this.assetName});

  final ui.Image? image;
  final String assetName;

  static Future<ScapePinArt> load(
    BuildContext context, {
    ImageProvider? markImage,
    bool onDark = false,
  }) async {
    if (markImage != null) {
      final resolved = await _resolve(context, markImage);
      return ScapePinArt._(
        image: resolved,
        assetName: markImage is AssetImage ? markImage.assetName : '$markImage',
      );
    }
    final asset = onDark ? ScapeLogo.markOnDarkAsset : ScapeLogo.markAsset;
    final rasterScale = _splashRasterScale(context);
    final info = await vg.loadPicture(ScapePinLoader(asset), context);
    try {
      final image = await _rasterizePin(info, rasterScale);
      return ScapePinArt._(image: image, assetName: asset);
    } finally {
      info.picture.dispose();
    }
  }

  /// Buraco do tamanho do pin, quando o arquivo falha. O letreiro ainda
  /// entra, e a abertura não fica presa.
  factory ScapePinArt.missing({required String assetName}) {
    return ScapePinArt._(assetName: assetName);
  }

  var _disposed = false;

  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    image?.dispose();
  }

  Widget build({required double width, required double height}) {
    final raster = image;
    Widget child = raster == null
        ? const SizedBox.expand()
        : RawImage(
            image: raster,
            width: width,
            height: height,
            fit: BoxFit.contain,
            alignment: Alignment.center,
            filterQuality: FilterQuality.medium,
          );
    return ScapePinBox(
      assetName: assetName,
      width: width,
      height: height,
      child: child,
    );
  }
}

/// Pico do giro da splash em que o pin ainda está opaco. O bitmap cobre
/// esse tamanho em pixels físicos. Não importa [SplashGate] daqui.
const _splashSpinScale = 2.55;

double _splashRasterScale(BuildContext context) {
  final view = View.maybeOf(context);
  if (view == null) {
    return 4;
  }
  final dpr = view.devicePixelRatio == 0 ? 1.0 : view.devicePixelRatio;
  final logicalShort =
      math.min(view.physicalSize.width, view.physicalSize.height) / dpr;
  final scale =
      logicalShort * dpr * _splashSpinScale / ScapeLogo.markAspectHeight;
  return scale.clamp(2, 6);
}

/// Raster na proporção do viewBox. A mesma escala nos dois eixos deixa
/// o disco branco circular.
Future<ui.Image> _rasterizePin(PictureInfo info, double scale) async {
  final source = info.size;
  if (source.isEmpty) {
    scale = 4;
  }
  final width = math.max(1, (source.width * scale).round());
  final height = math.max(1, (source.height * scale).round());
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas
    ..scale(width / source.width, height / source.height)
    ..drawPicture(info.picture);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}

Future<ui.Image> _resolve(BuildContext context, ImageProvider provider) {
  final completer = Completer<ui.Image>();
  final stream = provider.resolve(createLocalImageConfiguration(context));
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      stream.removeListener(listener);
      if (!completer.isCompleted) {
        completer.complete(info.image.clone());
      }
    },
    onError: (error, stack) {
      stream.removeListener(listener);
      if (!completer.isCompleted) {
        completer.completeError(error, stack);
      }
    },
  );
  stream.addListener(listener);
  return completer.future;
}
