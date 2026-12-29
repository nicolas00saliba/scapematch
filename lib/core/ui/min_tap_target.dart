import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Deixa o filho receber toque fora do próprio tamanho.
///
/// [Align], [Row] e [Wrap] recusam o toque fora deles. Este pai pergunta
/// ao filho mesmo assim, para a área extra de [MinTapTarget] valer.
class OverflowHitBox extends SingleChildRenderObjectWidget {
  const OverflowHitBox({super.key, required super.child});

  @override
  RenderOverflowHitBox createRenderObject(BuildContext context) {
    return RenderOverflowHitBox();
  }
}

class RenderOverflowHitBox extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    if (_hitMinTap(child, position, result) ||
        child.hitTest(result, position: position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }

  bool _hitMinTap(RenderBox box, Offset position, BoxHitTestResult result) {
    if (box is RenderMinTapTarget) {
      return box.hitTest(result, position: position);
    }
    var hit = false;
    box.visitChildren((node) {
      if (hit || node is! RenderBox) return;
      final transform = node.getTransformTo(box);
      final inverse = Matrix4.tryInvert(transform);
      if (inverse == null) return;
      final local = MatrixUtils.transformPoint(inverse, position);
      if (_hitMinTap(node, local, result)) hit = true;
    });
    return hit;
  }
}

/// Amplia a área de toque até [minSize] sem mudar o tamanho do layout.
///
/// O retângulo extra fica dentro de cada ancestral. Um filho não recebe
/// toque fora do pai, então o excesso que não cabe no cartão é deslocado
/// para o lado em que ainda há espaço.
class MinTapTarget extends SingleChildRenderObjectWidget {
  const MinTapTarget({super.key, required super.child, this.minSize = 48});

  final double minSize;

  @override
  RenderMinTapTarget createRenderObject(BuildContext context) {
    return RenderMinTapTarget(minSize: minSize);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderMinTapTarget renderObject,
  ) {
    renderObject.minSize = minSize;
  }
}

class RenderMinTapTarget extends RenderProxyBox {
  RenderMinTapTarget({required this.minSize});

  double minSize;

  /// Retângulo de toque em coordenadas locais, já contido nos ancestrais.
  Rect get hitRect => _fittedHitRect();

  Rect _fittedHitRect() {
    final width = math.max(size.width, minSize);
    final height = math.max(size.height, minSize);
    var rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: width,
      height: height,
    );

    // Do pai mais distante para o mais perto. A janela de rolagem não
    // pode desfazer o ajuste do cartão, que é o limite real do toque.
    final ancestors = <RenderBox>[];
    RenderObject? ancestor = parent;
    while (ancestor != null) {
      if (ancestor is RenderBox && ancestor.hasSize) {
        ancestors.add(ancestor);
      }
      ancestor = ancestor.parent;
    }
    for (final ancestor in ancestors.reversed) {
      final toAncestor = getTransformTo(ancestor);
      final toLocal = Matrix4.tryInvert(toAncestor);
      if (toLocal == null) continue;
      var inAncestor = MatrixUtils.transformRect(toAncestor, rect);
      final bounds = Offset.zero & ancestor.size;
      var dx = 0.0;
      var dy = 0.0;
      if (inAncestor.width <= bounds.width + 0.01) {
        if (inAncestor.left < bounds.left) {
          dx = bounds.left - inAncestor.left;
        } else if (inAncestor.right > bounds.right) {
          dx = bounds.right - inAncestor.right;
        }
      }
      if (inAncestor.height <= bounds.height + 0.01) {
        if (inAncestor.top < bounds.top) {
          dy = bounds.top - inAncestor.top;
        } else if (inAncestor.bottom > bounds.bottom) {
          dy = bounds.bottom - inAncestor.bottom;
        }
      }
      if (dx != 0 || dy != 0) {
        inAncestor = inAncestor.shift(Offset(dx, dy));
        rect = MatrixUtils.transformRect(toLocal, inAncestor);
      }
    }
    return rect;
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!hitRect.contains(position)) return false;
    final clamped = Offset(
      position.dx.clamp(0.0, math.max(0.0, size.width - 0.01)),
      position.dy.clamp(0.0, math.max(0.0, size.height - 0.01)),
    );
    if (hitTestChildren(result, position: clamped) || hitTestSelf(position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}
