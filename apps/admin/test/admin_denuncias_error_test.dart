import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_admin/admin_api.dart';
import 'package:scapematch_admin/admin_reports.dart';

void main() {
  testWidgets('a fila de denúncias não mostra o erro cru do servidor', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [adminApiProvider.overrideWithValue(_FailingReportsApi())],
        child: const MaterialApp(home: Scaffold(body: DenunciasPage())),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(
      find.text('Não foi possível carregar as denúncias. Tente de novo.'),
      findsOneWidget,
    );
    expect(find.textContaining('permission denied'), findsNothing);
    expect(find.textContaining('user_reports'), findsNothing);
  });
}

class _FailingReportsApi extends MemoryAdminApi {
  @override
  Future<List<UserReportRow>> userReports() async {
    throw StateError('permission denied for table user_reports');
  }
}
