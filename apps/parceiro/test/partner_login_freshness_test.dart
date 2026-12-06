import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch_parceiro/features/partner/data/partner_login_freshness.dart';

const _now = 1700000000;

String _jwt(Map<String, Object?> claims) {
  final payload = base64Url
      .encode(utf8.encode(jsonEncode(claims)))
      .replaceAll('=', '');
  return 'h.$payload.s';
}

void main() {
  test('senha recente libera e iat renovado não', () {
    expect(
      freshPrimaryLogin(
        _jwt({
          'amr': [
            {'method': 'password', 'timestamp': _now - 20},
          ],
        }),
        nowSec: _now,
      ),
      isTrue,
    );
    expect(
      freshPrimaryLogin(
        _jwt({
          'iat': _now,
          'amr': [
            {'method': 'password', 'timestamp': _now - 301},
            {'method': 'totp', 'timestamp': _now - 10},
          ],
        }),
        nowSec: _now,
      ),
      isFalse,
    );
    expect(
      freshPrimaryLogin(
        _jwt({
          'auth_time': _now - 10,
          'amr': [
            {'method': 'password', 'timestamp': _now - 301},
          ],
        }),
        nowSec: _now,
      ),
      isTrue,
    );
    expect(
      freshPrimaryLogin(
        _jwt({
          'amr': [
            {'method': 'oauth', 'timestamp': _now - 30},
          ],
        }),
        nowSec: _now,
      ),
      isTrue,
    );
    expect(
      freshPrimaryLogin(
        _jwt({
          'amr': [
            {'method': 'totp', 'timestamp': _now - 10},
          ],
        }),
        nowSec: _now,
      ),
      isFalse,
    );
  });

  test('trinta segundos de relógio adiantado ainda contam', () {
    expect(
      freshPrimaryLogin(
        _jwt({
          'amr': [
            {'method': 'oauth', 'timestamp': _now + 30},
          ],
        }),
        nowSec: _now,
      ),
      isTrue,
    );
    expect(
      freshPrimaryLogin(
        _jwt({
          'auth_time': _now + 31,
          'amr': [
            {'method': 'password', 'timestamp': _now - 301},
          ],
        }),
        nowSec: _now,
      ),
      isFalse,
    );
    expect(
      freshPrimaryLogin(
        _jwt({
          'amr': [
            {'method': 'password', 'timestamp': _now - 301},
          ],
        }),
        nowSec: _now,
      ),
      isFalse,
    );
  });

  test('o Google novo é estritamente posterior ao visto', () {
    expect(oauthReauthAdvanced(seen: 10, current: 11), isTrue);
    expect(oauthReauthAdvanced(seen: 10, current: 10), isFalse);
    expect(oauthReauthAdvanced(seen: null, current: 11), isFalse);
    expect(
      oauthTimestamp(
        _jwt({
          'amr': [
            {'method': 'oauth', 'timestamp': 40},
            {'method': 'oauth', 'timestamp': 15},
          ],
        }),
      ),
      40,
    );
  });
}
