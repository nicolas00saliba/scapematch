import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scapematch/features/account/data/profile_photo_service.dart';
import 'package:scapematch/features/auth/data/fake_auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _uid = 'a1a1a1a1-a1a1-41a1-81a1-a1a1a1a1a1a1';
const _random = '0123456789abcdef0123456789abcdef.jpg';

/// Storage falso: lista [listed] e apaga só o que está em [deletes].
({
  SupabaseProfilePhotoService service,
  List<String> reports,
  List<List<String>> asked,
})
_setup({required List<String> listed, required List<String> deletes}) {
  final reports = <String>[];
  final asked = <List<String>>[];
  final client = SupabaseClient(
    'https://eujlhicairvksvmssruz.supabase.co',
    'anon-key',
    httpClient: MockClient((request) async {
      final path = request.url.path;
      if (request.method == 'POST' && path.endsWith('/object/list/avatars')) {
        return http.Response(
          jsonEncode([
            for (final name in listed) {'name': name, 'id': name},
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.method == 'DELETE' && path.endsWith('/object/avatars')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        asked.add([for (final p in body['prefixes'] as List) p as String]);
        return http.Response(
          jsonEncode([
            for (final name in deletes) {'name': '$_uid/$name', 'id': name},
          ]),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    }),
  );
  final service = SupabaseProfilePhotoService(
    client: client,
    auth: FakeAuthRepository(),
    userId: _uid,
    report: (error, stack) async => reports.add('$error'),
  );
  return (service: service, reports: reports, asked: asked);
}

void main() {
  test('avatar.jpg legado que existe e não sai vai para o Sentry', () async {
    final s = _setup(listed: ['avatar.jpg', _random], deletes: [_random]);
    await s.service.remove();
    expect(s.asked.single, containsAll(['$_uid/avatar.jpg', '$_uid/$_random']));
    expect(s.reports, hasLength(1));
    expect(s.reports.single, contains('1 arquivo(s)'));
    expect(s.reports.single, isNot(contains(_uid)));
    expect(s.reports.single, isNot(contains('avatar.jpg')));
  });

  test('avatar.jpg legado sozinho que não sai também vai', () async {
    final s = _setup(listed: ['avatar.jpg'], deletes: []);
    await s.service.remove();
    expect(s.reports, hasLength(1));
  });

  test('legado que não existe não gera alerta', () async {
    final s = _setup(listed: [_random], deletes: [_random]);
    await s.service.remove();
    expect(s.asked.single, contains('$_uid/avatar.jpg'));
    expect(s.reports, isEmpty);
  });

  test('tudo apagado, inclusive o legado, não gera alerta', () async {
    final s = _setup(
      listed: ['avatar.jpg', _random],
      deletes: ['avatar.jpg', _random],
    );
    await s.service.remove();
    expect(s.reports, isEmpty);
  });
}
