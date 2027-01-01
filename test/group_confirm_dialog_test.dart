import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/theme.dart';
import 'package:scapematch/core/ui/app_keys.dart';
import 'package:scapematch/features/groups/presentation/group_dialogs.dart';
import 'package:scapematch/features/groups/presentation/group_messages.dart';

void main() {
  testWidgets(
    'Excluir grupo empilha Voltar em largura cheia acima do botão vermelho',
    (tester) async {
      await _openDeleteDialog(tester);

      expect(find.text(GroupMessages.deleteTitle), findsOneWidget);
      expect(find.text(GroupMessages.keepSeatAction), findsOneWidget);
      expect(find.text(GroupMessages.deleteAction), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextButton),
        ),
        findsNothing,
      );
      expect(
        find.widgetWithText(OutlinedButton, GroupMessages.keepSeatAction),
        findsOneWidget,
      );

      final back = tester.getRect(find.byKey(AppKeys.dialogCancel));
      final confirm = tester.getRect(find.byKey(AppKeys.dialogConfirm));

      expect(back.bottom, lessThan(confirm.top));
      expect(confirm.top - back.bottom, closeTo(12, 0.5));
      expect(back.left, closeTo(confirm.left, 0.5));
      expect(back.right, closeTo(confirm.right, 0.5));
      expect(back.width, closeTo(confirm.width, 0.5));
      // 390 px de tela, menos a margem do diálogo e o recuo do conteúdo.
      expect(back.width, greaterThan(240));
      expect(back.height, greaterThanOrEqualTo(48));
      expect(confirm.height, greaterThanOrEqualTo(48));
      expect(back.height, closeTo(confirm.height, 0.5));
    },
  );

  testWidgets('Voltar fecha Excluir grupo sem confirmar', (tester) async {
    final result = await _openDeleteDialog(tester);
    await tester.tap(find.byKey(AppKeys.dialogCancel));
    await tester.pumpAndSettle();

    expect(find.text(GroupMessages.deleteTitle), findsNothing);
    expect(await result, isFalse);
  });

  testWidgets('Excluir grupo confirma a exclusão', (tester) async {
    final result = await _openDeleteDialog(tester);
    await tester.tap(find.byKey(AppKeys.dialogConfirm));
    await tester.pumpAndSettle();

    expect(find.text(GroupMessages.deleteTitle), findsNothing);
    expect(await result, isTrue);
  });

  testWidgets('Remover pessoa usa o mesmo Voltar de largura cheia', (
    tester,
  ) async {
    late Future<bool> result;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                result = showRemoveDialog(context, name: 'Bia');
              },
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();

    final back = tester.getRect(find.byKey(AppKeys.dialogCancel));
    final confirm = tester.getRect(find.byKey(AppKeys.dialogConfirm));
    expect(find.text(GroupMessages.keepSeatAction), findsOneWidget);
    expect(find.text(GroupMessages.removeAction), findsOneWidget);
    expect(back.bottom, lessThan(confirm.top));
    expect(back.width, closeTo(confirm.width, 0.5));
    expect(back.height, greaterThanOrEqualTo(48));

    await tester.tap(find.byKey(AppKeys.dialogCancel));
    await tester.pumpAndSettle();
    expect(await result, isFalse);
  });
}

Future<Future<bool>> _openDeleteDialog(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  late Future<bool> result;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(Brightness.light),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () {
              result = showDeleteDialog(context);
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return result;
}
