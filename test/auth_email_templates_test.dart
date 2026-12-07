import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('auth email templates do not load remote assets', () {
    final files = Directory('supabase/templates')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.html'))
        .toList();
    expect(files, hasLength(6));
    for (final file in files) {
      final html = file.readAsStringSync();
      final lowered = html.toLowerCase();
      expect(lowered, isNot(contains('<img')), reason: file.path);
      expect(lowered, isNot(contains('https://')), reason: file.path);
      expect(lowered, isNot(contains('http://')), reason: file.path);
      expect(html, contains('app.escapematch.com.br'), reason: file.path);
      expect(html, contains('EscapeMatch'), reason: file.path);
      final name = file.uri.pathSegments.last;
      if (name == 'mfa_factor_enrolled_notification.html') {
        expect(
          html,
          contains(
            'Se não foi você, entre no app Parceiro em app.escapematch.com.br e fale com o suporte.',
          ),
          reason: file.path,
        );
      } else {
        expect(
          html,
          contains('O link leva a app.escapematch.com.br.'),
          reason: file.path,
        );
      }
    }
  });
}
