import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/scape_logo.dart';

/// ESCAPEMATCH-APP-H: o flutter_svg manda o loader para um isolate em
/// release. O loader da tela não pode capturar State, Completer nem
/// o callback que chama setState.
void main() {
  test('o loader do pin da marca atravessa um isolate sem Completer', () async {
    final loader = quietPinLoaderForTest(ScapeLogo.markAsset);
    final hash = await Isolate.run(() => loader.hashCode);
    expect(hash, loader.hashCode);
  });

  test('o loader do pin claro também atravessa um isolate', () async {
    final loader = quietPinLoaderForTest(ScapeLogo.markOnDarkAsset);
    final hash = await Isolate.run(() => loader.hashCode);
    expect(hash, loader.hashCode);
  });
}
