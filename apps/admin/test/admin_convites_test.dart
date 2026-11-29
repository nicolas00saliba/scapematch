import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/app/retry.dart';
import 'package:scapematch_admin/admin_api.dart';
import 'package:scapematch_admin/admin_app.dart';
import 'package:scapematch_admin/admin_session.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('cria convite com prefixo e sufixo aleatório longo', () async {
    final api = MemoryAdminApi();
    final invite = await api.createPartnerInvite(
      label: 'Casa Nova',
      cityId: 'curitiba',
      prefix: 'Casa Nova!',
    );
    expect(invite.active, isTrue);
    expect(invite.label, 'Casa Nova');
    expect(invite.codePrefix, 'casa-nova');
    expect(invite.code, matches(RegExp(r'^casa-nova-[a-z2-7]{12}$')));
    expect(invite.code, isNot('exemplo-abcdefghij'));
    final listed = await api.listPartnerInvites();
    expect(listed.map((item) => item.code), contains(invite.code));
  });

  testWidgets('a tela lista, cria e copia o código sem falhar', (tester) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = MemoryAdminApi();
    await tester.pumpWidget(
      ProviderScope(
        retry: noAutomaticRetry,
        overrides: [
          adminApiProvider.overrideWithValue(api),
          adminSessionProvider.overrideWith(_Ready.new),
        ],
        child: const AdminApp(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Convites'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('admin-convites')), findsOneWidget);
    expect(find.text('exemplo-abcdefghij'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('admin-convite-label')),
      'Casa Nova',
    );
    await tester.enterText(
      find.byKey(const Key('admin-convite-prefixo')),
      'casa-nova',
    );
    await tester.tap(find.byKey(const Key('admin-criar-convite')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final created = api.invites.last;
    expect(created.code, matches(RegExp(r'^casa-nova-[a-z2-7]{12}$')));
    expect(find.text(created.code), findsOneWidget);
    expect(
      find.text('Convite criado. Reenvie o código à casa.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 4));

    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') return null;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.ensureVisible(
      find.byKey(Key('admin-copiar-convite-${created.id}')),
    );
    await tester.tap(find.byKey(Key('admin-copiar-convite-${created.id}')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Código copiado.'), findsOneWidget);
  });
}

class _Ready extends AdminSessionController {
  @override
  AdminSession build() {
    return const AdminSession(
      phase: AdminPhase.ready,
      name: 'Nícolas',
      email: 'admin@scapematch.exemplo',
    );
  }
}
