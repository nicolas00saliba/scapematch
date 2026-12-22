import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/ui/app_keys.dart';

/// O checkout abre sem forma marcada. Estes fluxos antigos pagam no Pix,
/// então escolhem Pix antes de cobrar.
Future<void> choosePixIfUnset(WidgetTester tester) async {
  if (find.byKey(const Key('pay-method-unset')).evaluate().isEmpty) return;
  await tester.tap(find.byKey(AppKeys.payMethodPix));
  await tester.pumpAndSettle();
}
