import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:scapematch/core/ui/app_keys.dart';

/// Abre o perfil da casa. Se já estiver nele, não empilha de novo.
void openHouseProfile(BuildContext context, String houseId) {
  if (houseId.isEmpty) return;
  final target = '/casa/$houseId';
  if (GoRouterState.of(context).uri.path == target) return;
  context.push(target);
}

/// Nome (e, se houver, a logo) da casa. O toque vai para o perfil.
///
/// O resto do cartão continua com o gesto do pai: este botão fica só na
/// faixa do nome, com no mínimo 48 px.
class HouseLink extends StatelessWidget {
  const HouseLink({
    super.key,
    required this.houseId,
    required this.label,
    required this.scope,
    this.style,
    this.leading,
    this.maxLines = 1,
  });

  final String houseId;
  final String label;

  /// Diferencia dois links da mesma casa na mesma tela.
  final String scope;
  final TextStyle? style;
  final Widget? leading;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    if (houseId.isEmpty) return text;
    // Sem Expanded quando não há logo: o cartão do grupo mede a altura
    // intrínseca e um flex aqui estoura essa medida.
    final Widget body = leading == null
        ? text
        : Row(
            children: [
              leading!,
              const SizedBox(width: 10),
              Expanded(child: text),
            ],
          );
    return Semantics(
      button: true,
      label: 'Perfil da casa $label',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: AppKeys.houseLink(scope, houseId),
          onTap: () => openHouseProfile(context, houseId),
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Align(alignment: Alignment.centerLeft, child: body),
          ),
        ),
      ),
    );
  }
}

/// Marca da casa. Sem arquivo, não desenha nada.
class HouseLogo extends StatelessWidget {
  const HouseLogo({
    super.key,
    required this.asset,
    required this.onDark,
    this.size = 36,
    this.package,
  });

  final String asset;
  final bool onDark;
  final double size;

  /// Pacote Flutter quando a logo vem do app do jogador (Parceiro).
  final String? package;

  @override
  Widget build(BuildContext context) {
    if (asset.isEmpty) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: onDark ? const Color(0xFF0E1716) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Image.asset(
          asset,
          package: package,
          width: size,
          height: size,
          fit: BoxFit.contain,
          semanticLabel: 'Logo da casa',
        ),
      ),
    );
  }
}
