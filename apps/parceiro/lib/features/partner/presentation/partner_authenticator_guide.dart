import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:scapematch/core/sharing/external_url_launch.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_account_mfa.dart';
import 'package:scapematch_parceiro/features/partner/presentation/partner_messages.dart';
import 'package:scapematch_parceiro/partner_keys.dart';

/// Cores do guia. Texto usa só pares com contraste de pelo menos 4,5:1.
/// O laranja [accent] é fundo do selo "Exemplo", nunca texto sobre o papel.
abstract final class AuthenticatorGuideColors {
  static const ink = Color(0xFF161513);
  static const paper = Color(0xFFE7E1D6);
  static const sand = Color(0xFFF3EFE7);
  static const card = Color(0xFFFFFBF7);
  static const teal = Color(0xFF0F4C4A);
  static const onTeal = Color(0xFFFFFFFF);
  static const accent = Color(0xFFF08A4B);
  static const danger = Color(0xFF8C1D18);
  static const line = Color(0xFFC9C1B4);
}

const authenticatorGuideTextPairs = <(Color, Color)>[
  (AuthenticatorGuideColors.ink, AuthenticatorGuideColors.paper),
  (AuthenticatorGuideColors.ink, AuthenticatorGuideColors.sand),
  (AuthenticatorGuideColors.ink, AuthenticatorGuideColors.card),
  (AuthenticatorGuideColors.ink, AuthenticatorGuideColors.accent),
  (AuthenticatorGuideColors.teal, AuthenticatorGuideColors.paper),
  (AuthenticatorGuideColors.teal, AuthenticatorGuideColors.sand),
  (AuthenticatorGuideColors.teal, AuthenticatorGuideColors.card),
  (AuthenticatorGuideColors.onTeal, AuthenticatorGuideColors.teal),
  (AuthenticatorGuideColors.danger, AuthenticatorGuideColors.paper),
  (AuthenticatorGuideColors.danger, AuthenticatorGuideColors.card),
  (AuthenticatorGuideColors.onTeal, AuthenticatorGuideColors.danger),
];

/// Contraste WCAG entre duas cores opacas.
double authenticatorGuideContrast(Color foreground, Color background) {
  double linear(double channel) {
    return channel <= 0.04045
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  double luminance(Color color) {
    return 0.2126 * linear(color.r) +
        0.7152 * linear(color.g) +
        0.0722 * linear(color.b);
  }

  final lighter = math.max(luminance(foreground), luminance(background));
  final darker = math.min(luminance(foreground), luminance(background));
  return (lighter + 0.05) / (darker + 0.05);
}

/// SVG do `qr_code` do Supabase. Nulo quando o valor não é um SVG.
/// Não registrar [qrCode] em log: ele contém a chave.
String? svgMarkupFromTotpQr(String qrCode) {
  var raw = qrCode.trim();
  if (raw.isEmpty) return null;
  const utf8Prefix = 'data:image/svg+xml;utf-8,';
  const base64Prefix = 'data:image/svg+xml;base64,';
  if (raw.startsWith(utf8Prefix)) {
    raw = raw.substring(utf8Prefix.length);
  } else if (raw.startsWith(base64Prefix)) {
    try {
      raw = utf8.decode(base64Decode(raw.substring(base64Prefix.length)));
    } on Object {
      return null;
    }
  }
  if (!raw.startsWith('<')) {
    try {
      final decoded = Uri.decodeFull(raw);
      if (decoded.startsWith('<')) raw = decoded;
    } on Object {
      return null;
    }
  }
  if (!raw.contains('<svg')) return null;
  return raw;
}

class _StoreApp {
  const _StoreApp({
    required this.name,
    required this.line,
    required this.play,
    required this.ios,
    required this.icon,
    this.recommended = false,
  });

  final String name;
  final String line;
  final String play;
  final String ios;
  final Widget icon;
  final bool recommended;
}

const _inkText = TextStyle(
  color: AuthenticatorGuideColors.ink,
  fontSize: 15,
  height: 1.4,
);

/// Guia do cadastro do autenticador. A chave e a URI não aparecem em log.
class PartnerAuthenticatorGuide extends StatefulWidget {
  const PartnerAuthenticatorGuide({
    super.key,
    required this.enrollment,
    required this.code,
    required this.onCopySecret,
    required this.copyNotice,
  });

  final PartnerTotpEnrollment enrollment;
  final TextEditingController code;
  final VoidCallback onCopySecret;
  final String? copyNotice;

  @override
  State<PartnerAuthenticatorGuide> createState() =>
      _PartnerAuthenticatorGuideState();
}

class _PartnerAuthenticatorGuideState extends State<PartnerAuthenticatorGuide> {
  var _qrOpen = false;
  String? _storeNote;

  static final _apps = <_StoreApp>[
    _StoreApp(
      name: PartnerMessages.pagbankMfaAppGoogle,
      line: PartnerMessages.pagbankMfaAppGoogleLine,
      play: 'https://play.google.com/store/apps/details?id=com.google.android.apps.authenticator2',
      ios: 'https://apps.apple.com/app/google-authenticator/id388497605',
      icon: const _GoogleMark(),
      recommended: true,
    ),
    _StoreApp(
      name: PartnerMessages.pagbankMfaAppMicrosoft,
      line: PartnerMessages.pagbankMfaAppMicrosoftLine,
      play: 'https://play.google.com/store/apps/details?id=com.azure.authenticator',
      ios: 'https://apps.apple.com/app/microsoft-authenticator/id983156458',
      icon: const _MicrosoftMark(),
    ),
    _StoreApp(
      name: PartnerMessages.pagbankMfaAppAuthy,
      line: PartnerMessages.pagbankMfaAppAuthyLine,
      play: 'https://play.google.com/store/apps/details?id=com.authy.authy',
      ios: 'https://apps.apple.com/app/id494168017',
      icon: const _AuthyMark(),
    ),
  ];

  Future<void> _openStore(String url) async {
    final opened = await launchExternalUrl(Uri.parse(url));
    if (!mounted) return;
    setState(() {
      _storeNote = opened ? null : PartnerMessages.pagbankMfaStoreFailed;
    });
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle.merge(
      style: _inkText,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 700;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                PartnerMessages.pagbankMfaEnrollIntro,
                style: TextStyle(
                  color: AuthenticatorGuideColors.ink,
                  fontSize: 16,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              const Text(PartnerMessages.pagbankMfaEnrollBody),
              const SizedBox(height: 22),
              _stepApps(wide),
              const SizedBox(height: 22),
              _stepSecret(wide),
              const SizedBox(height: 22),
              _stepCode(),
            ],
          );
        },
      ),
    );
  }

  Widget _stepApps(bool wide) {
    final cards = [
      for (final app in _apps) _AppCard(app: app, onOpen: _openStore),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepHeading(PartnerMessages.pagbankMfaStepApps),
        const SizedBox(height: 12),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: cards[i]),
              ],
            ],
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                cards[i],
              ],
            ],
          ),
        const SizedBox(height: 10),
        const _Note(PartnerMessages.pagbankMfaIphonePasswords),
        if (_storeNote != null) ...[
          const SizedBox(height: 8),
          Text(
            _storeNote!,
            style: const TextStyle(color: AuthenticatorGuideColors.danger),
          ),
        ],
      ],
    );
  }

  Widget _stepSecret(bool wide) {
    final instructions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          PartnerMessages.pagbankMfaSamePhone,
          style: TextStyle(
            color: AuthenticatorGuideColors.teal,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          PartnerMessages.pagbankMfaSecret,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: AuthenticatorGuideColors.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AuthenticatorGuideColors.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AuthenticatorGuideColors.line),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectableText(
                widget.enrollment.secret,
                key: PartnerKeys.pagbankMfaSecret,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontFamilyFallback: ['Roboto'],
                  color: AuthenticatorGuideColors.ink,
                  fontSize: 16,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Tooltip(
          message: PartnerMessages.pagbankMfaCopySecretTooltip,
          child: FilledButton.icon(
            key: PartnerKeys.pagbankMfaCopySecret,
            onPressed: widget.onCopySecret,
            style: FilledButton.styleFrom(
              backgroundColor: AuthenticatorGuideColors.teal,
              foregroundColor: AuthenticatorGuideColors.onTeal,
              minimumSize: const Size.fromHeight(52),
            ),
            icon: _CopyMark(
              done: widget.copyNotice == PartnerMessages.pagbankMfaSecretCopied,
            ),
            label: const Text(PartnerMessages.pagbankMfaCopySecret),
          ),
        ),
        if (widget.copyNotice != null) ...[
          const SizedBox(height: 8),
          _CopyNotice(message: widget.copyNotice!),
        ],
        const SizedBox(height: 14),
        _IllustratedStep(
          art: const _PlusArt(),
          text: PartnerMessages.pagbankMfaGuidePlus,
        ),
        _IllustratedStep(
          art: const _MenuArt(),
          text: PartnerMessages.pagbankMfaGuideManual,
        ),
        _IllustratedStep(
          art: const _AccountArt(),
          text: PartnerMessages.pagbankMfaGuideSave,
        ),
      ],
    );
    final qr = _QrPanel(enrollment: widget.enrollment, open: wide || _qrOpen);
    if (wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _StepHeading(PartnerMessages.pagbankMfaStepAdd),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: instructions),
              const SizedBox(width: 16),
              Expanded(flex: 2, child: qr),
            ],
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepHeading(PartnerMessages.pagbankMfaStepAdd),
        const SizedBox(height: 12),
        instructions,
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _qrOpen = !_qrOpen),
            style: TextButton.styleFrom(
              foregroundColor: AuthenticatorGuideColors.teal,
            ),
            child: Text(
              _qrOpen ? 'Ocultar QR Code' : PartnerMessages.pagbankMfaScanQr,
            ),
          ),
        ),
        if (_qrOpen) qr,
      ],
    );
  }

  Widget _stepCode() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _StepHeading(PartnerMessages.pagbankMfaStepCode),
        const SizedBox(height: 12),
        const _CodeSample(),
        const SizedBox(height: 8),
        const Text(PartnerMessages.pagbankMfaCodeSampleNote),
        const SizedBox(height: 4),
        const Text(
          PartnerMessages.pagbankMfaCodeSampleCaption,
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        TextField(
          key: PartnerKeys.withdrawalTotp,
          controller: widget.code,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          style: const TextStyle(
            color: AuthenticatorGuideColors.ink,
            fontSize: 22,
            letterSpacing: 4,
            fontWeight: FontWeight.w700,
          ),
          decoration: InputDecoration(
            labelText: PartnerMessages.withdrawalTotp,
            hintText: PartnerMessages.pagbankMfaCodeHint,
            filled: true,
            fillColor: AuthenticatorGuideColors.card,
            floatingLabelBehavior: FloatingLabelBehavior.always,
            labelStyle: const TextStyle(
              fontFamily: 'Roboto',
              color: AuthenticatorGuideColors.ink,
            ),
            hintStyle: const TextStyle(
              fontFamily: 'Roboto',
              color: AuthenticatorGuideColors.ink,
              letterSpacing: 4,
              fontWeight: FontWeight.w600,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: AuthenticatorGuideColors.teal,
                width: 1.4,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: AuthenticatorGuideColors.teal,
                width: 2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StepHeading extends StatelessWidget {
  const _StepHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AuthenticatorGuideColors.ink,
        fontSize: 18,
        height: 1.25,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AuthenticatorGuideColors.sand,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(padding: const EdgeInsets.all(12), child: Text(text)),
    );
  }
}

class _AppCard extends StatelessWidget {
  const _AppCard({required this.app, required this.onOpen});

  final _StoreApp app;
  final Future<void> Function(String url) onOpen;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AuthenticatorGuideColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: app.recommended
              ? AuthenticatorGuideColors.teal
              : AuthenticatorGuideColors.line,
          width: app.recommended ? 1.6 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (app.recommended)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: _AccentTag('Mais simples'),
              ),
            Row(
              children: [
                app.icon,
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        app.name,
                        style: const TextStyle(
                          color: AuthenticatorGuideColors.ink,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        app.line,
                        style: const TextStyle(
                          color: AuthenticatorGuideColors.teal,
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _StoreButton(
                  label: PartnerMessages.pagbankMfaPlay,
                  semantics: '${app.name} na Google Play',
                  onPressed: () => onOpen(app.play),
                ),
                _StoreButton(
                  label: PartnerMessages.pagbankMfaAppStore,
                  semantics: '${app.name} na App Store',
                  onPressed: () => onOpen(app.ios),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AccentTag extends StatelessWidget {
  const _AccentTag(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AuthenticatorGuideColors.accent,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Text(
          text,
          style: const TextStyle(
            color: AuthenticatorGuideColors.ink,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _StoreButton extends StatelessWidget {
  const _StoreButton({
    required this.label,
    required this.semantics,
    required this.onPressed,
  });

  final String label;
  final String semantics;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semantics,
      button: true,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AuthenticatorGuideColors.teal,
          backgroundColor: AuthenticatorGuideColors.card,
          side: const BorderSide(color: AuthenticatorGuideColors.teal),
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: 'Roboto',
            color: AuthenticatorGuideColors.teal,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _IllustratedStep extends StatelessWidget {
  const _IllustratedStep({required this.art, required this.text});

  final Widget art;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AuthenticatorGuideColors.card,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final copy = Text(text);
              if (constraints.maxWidth < 420) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [art, const SizedBox(height: 8), copy],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(width: 180, child: art),
                  const SizedBox(width: 12),
                  Expanded(child: copy),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PlusArt extends StatelessWidget {
  const _PlusArt();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 56,
      child: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: AuthenticatorGuideColors.sand,
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
            child: SizedBox(
              width: 56,
              height: 56,
              child: Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AuthenticatorGuideColors.teal,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox(
                    width: 32,
                    height: 32,
                    child: CustomPaint(painter: _PlusPainter()),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlusPainter extends CustomPainter {
  const _PlusPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AuthenticatorGuideColors.onTeal;
    final t = size.width * 0.18;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width / 2, size.height / 2),
          width: t,
          height: size.height * 0.62,
        ),
        Radius.circular(t),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width / 2, size.height / 2),
          width: size.width * 0.62,
          height: t,
        ),
        Radius.circular(t),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MenuArt extends StatelessWidget {
  const _MenuArt();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MenuRow('Escanear código', false),
        SizedBox(height: 4),
        _MenuRow('Inserir chave de configuração', true),
        SizedBox(height: 4),
        _MenuRow('Digitar chave', false),
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.label, this.selected);

  final String label;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: selected
            ? AuthenticatorGuideColors.teal
            : AuthenticatorGuideColors.sand,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text(
          label,
          style: TextStyle(
            color: selected
                ? AuthenticatorGuideColors.onTeal
                : AuthenticatorGuideColors.ink,
            fontSize: 12,
            height: 1.2,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _AccountArt extends StatelessWidget {
  const _AccountArt();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Nome da conta',
          style: TextStyle(
            color: AuthenticatorGuideColors.teal,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: 4),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AuthenticatorGuideColors.sand,
            borderRadius: BorderRadius.all(Radius.circular(8)),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Text(
              'EscapeMatch',
              style: TextStyle(
                color: AuthenticatorGuideColors.ink,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CodeSample extends StatelessWidget {
  const _CodeSample();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AuthenticatorGuideColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuthenticatorGuideColors.line),
      ),
      child: const Padding(
        padding: EdgeInsets.all(14),
        child: Row(
          children: [
            _GoogleMark(small: true),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _AccentTag('Exemplo'),
                  SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'EscapeMatch · 482 910',
                      style: TextStyle(
                        color: AuthenticatorGuideColors.ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.3,
                        height: 1.1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 8),
            _TimerMark(),
          ],
        ),
      ),
    );
  }
}

class _TimerMark extends StatelessWidget {
  const _TimerMark();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 48,
      height: 48,
      child: CustomPaint(
        painter: _TimerPainter(),
        child: Center(
          child: Text(
            '30s',
            style: TextStyle(
              color: AuthenticatorGuideColors.ink,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

class _TimerPainter extends CustomPainter {
  const _TimerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 3;
    final track = Paint()
      ..color = AuthenticatorGuideColors.sand
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    final head = Paint()
      ..color = AuthenticatorGuideColors.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, track);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      math.pi * 1.35,
      false,
      head,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _QrPanel extends StatelessWidget {
  const _QrPanel({required this.enrollment, required this.open});

  final PartnerTotpEnrollment enrollment;
  final bool open;

  @override
  Widget build(BuildContext context) {
    if (!open) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AuthenticatorGuideColors.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AuthenticatorGuideColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              PartnerMessages.pagbankMfaScanQr,
              style: TextStyle(
                color: AuthenticatorGuideColors.ink,
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 6),
            const Text(PartnerMessages.pagbankMfaScanQrHelp),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final size = math.min(
                  200.0,
                  math.max(120.0, constraints.maxWidth - 8),
                );
                return Center(
                  child: _TotpQr(enrollment: enrollment, size: size),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TotpQr extends StatelessWidget {
  const _TotpQr({required this.enrollment, required this.size});

  final PartnerTotpEnrollment enrollment;
  final double size;

  @override
  Widget build(BuildContext context) {
    final markup = svgMarkupFromTotpQr(enrollment.qrCode ?? '');
    final Widget picture;
    if (markup != null) {
      picture = SvgPicture.string(
        markup,
        width: size,
        height: size,
        fit: BoxFit.contain,
      );
    } else {
      final uri = enrollment.setupUri;
      if (uri == null) {
        return const Text(
          'Não foi possível mostrar o QR Code. Copie a chave acima.',
        );
      }
      picture = QrImageView(
        data: uri,
        size: size,
        backgroundColor: const Color(0xFFFFFFFF),
        padding: const EdgeInsets.all(8),
        semanticsLabel: 'QR Code do autenticador',
        eyeStyle: const QrEyeStyle(
          eyeShape: QrEyeShape.square,
          color: AuthenticatorGuideColors.ink,
        ),
        dataModuleStyle: const QrDataModuleStyle(
          dataModuleShape: QrDataModuleShape.square,
          color: AuthenticatorGuideColors.ink,
        ),
      );
    }
    return Semantics(
      label: 'QR Code do autenticador',
      child: ExcludeSemantics(
        child: ColoredBox(color: const Color(0xFFFFFFFF), child: picture),
      ),
    );
  }
}

class _CopyNotice extends StatelessWidget {
  const _CopyNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final copied = message == PartnerMessages.pagbankMfaSecretCopied;
    final background = copied
        ? AuthenticatorGuideColors.teal
        : AuthenticatorGuideColors.danger;
    final foreground = copied
        ? AuthenticatorGuideColors.onTeal
        : const Color(0xFFFFFFFF);
    return Semantics(
      liveRegion: true,
      child: Material(
        key: PartnerKeys.pagbankMfaCopied,
        color: background,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(message, style: TextStyle(color: foreground)),
        ),
      ),
    );
  }
}

class _CopyMark extends StatelessWidget {
  const _CopyMark({required this.done});

  final bool done;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(18, 18),
      painter: done ? const _CheckPainter() : const _SheetsPainter(),
    );
  }
}

class _SheetsPainter extends CustomPainter {
  const _SheetsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AuthenticatorGuideColors.onTeal
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(4, 1, size.width - 5, size.height - 6),
        const Radius.circular(2),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(1, 4, size.width - 5, size.height - 6),
        const Radius.circular(2),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AuthenticatorGuideColors.onTeal
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(size.width * 0.15, size.height * 0.52)
      ..lineTo(size.width * 0.4, size.height * 0.76)
      ..lineTo(size.width * 0.86, size.height * 0.24);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GoogleMark extends StatelessWidget {
  const _GoogleMark({this.small = false});

  final bool small;

  @override
  Widget build(BuildContext context) {
    final side = small ? 36.0 : 44.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: const Color(0xFFFFFFFF),
        child: CustomPaint(
          size: Size.square(side),
          painter: const _PinwheelPainter(),
        ),
      ),
    );
  }
}

class _PinwheelPainter extends CustomPainter {
  const _PinwheelPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.36;
    const colors = [
      Color(0xFF4285F4),
      Color(0xFFEA4335),
      Color(0xFFFBBC05),
      Color(0xFF34A853),
    ];
    for (var i = 0; i < 4; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2 + i * math.pi / 2,
        math.pi / 2,
        true,
        Paint()..color = colors[i],
      );
    }
    canvas.drawCircle(
      center,
      radius * 0.42,
      Paint()..color = const Color(0xFFFFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MicrosoftMark extends StatelessWidget {
  const _MicrosoftMark();

  @override
  Widget build(BuildContext context) {
    return const ClipRRect(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      child: ColoredBox(
        color: Color(0xFFFFFFFF),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Padding(
            padding: EdgeInsets.all(7),
            child: CustomPaint(painter: _MicrosoftPainter()),
          ),
        ),
      ),
    );
  }
}

class _MicrosoftPainter extends CustomPainter {
  const _MicrosoftPainter();

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [
      Color(0xFFF25022),
      Color(0xFF7FBA00),
      Color(0xFF00A4EF),
      Color(0xFFFFB900),
    ];
    const gap = 3.0;
    final cell = (size.shortestSide - gap) / 2;
    for (var i = 0; i < 4; i++) {
      final dx = (i % 2) * (cell + gap);
      final dy = (i ~/ 2) * (cell + gap);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(dx, dy, cell, cell),
          const Radius.circular(2),
        ),
        Paint()..color = colors[i],
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AuthyMark extends StatelessWidget {
  const _AuthyMark();

  @override
  Widget build(BuildContext context) {
    return const ClipRRect(
      borderRadius: BorderRadius.all(Radius.circular(12)),
      child: ColoredBox(
        color: Color(0xFF9B0E16),
        child: SizedBox(
          width: 44,
          height: 44,
          child: CustomPaint(painter: _ShieldPainter()),
        ),
      ),
    );
  }
}

class _ShieldPainter extends CustomPainter {
  const _ShieldPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFFFFFFF);
    final path = Path()
      ..moveTo(size.width * 0.5, size.height * 0.22)
      ..lineTo(size.width * 0.72, size.height * 0.32)
      ..lineTo(size.width * 0.68, size.height * 0.58)
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height * 0.78,
        size.width * 0.32,
        size.height * 0.58,
      )
      ..lineTo(size.width * 0.28, size.height * 0.32)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
