import 'dart:convert';

import 'package:dominio/dominio.dart';
import 'package:test/test.dart';

void main() {
  final token = 'ab' * 32;

  test('o QR e o código curto são os únicos formatos aceitos', () {
    final qr = parseCheckinCode('  EM1.$token  ');
    expect(qr?.token, token);
    expect(qr?.shortCode, isNull);
    expect(parseCheckinCode('em1.$token')?.token, token);
    expect(parseCheckinCode('ab23-cd45')?.shortCode, 'AB23CD45');
    expect(parseCheckinCode('ab23 cd45')?.shortCode, 'AB23CD45');
    expect(parseCheckinCode('EM1.curto'), isNull);
    expect(parseCheckinCode('ABC'), isNull);
    expect(parseCheckinCode('O0I1ABCD'), isNull);
    expect(parseCheckinCode(''), isNull);
  });

  test('o tempo da sessão sai como 45m 22s', () {
    expect(formatCheckinElapsed((45 * 60) + 22), '45m 22s');
    expect(formatCheckinElapsed(5), '0m 05s');
    expect(formatCheckinElapsed(0), '0m 00s');
  });

  test('a casa entende cada resultado do check-in', () {
    expect(
      checkinRedeemStatusFrom('checked_in'),
      CheckinRedeemStatus.checkedIn,
    );
    expect(checkinRedeemStatusFrom('wrong_house'), CheckinRedeemStatus.wrongHouse);
    expect(checkinRedeemStatusFrom('outra'), CheckinRedeemStatus.failed);
    expect(
      checkinRedeemMessage(
        CheckinRedeemStatus.already,
        playerName: 'Ana',
      ),
      'Check-in já feito para Ana.',
    );
    expect(
      checkinRedeemMessage(CheckinRedeemStatus.refunded),
      contains('estornada'),
    );
    expect(
      checkinRedeemMessage(CheckinRedeemStatus.wrongHouse),
      'Este código é de outra casa.',
    );
  });

  test('a lembrança é um PDF com o tempo e o resultado', () {
    final bytes = checkinSouvenirPdf(const [
      'EscapeMatch',
      'Tempo: 45m 22s',
      'Resultado: Escapou',
      'Sala: O Invernadeiro',
    ]);
    final text = ascii.decode(bytes);
    expect(text.startsWith('%PDF-1.4'), isTrue);
    expect(text, contains('45m 22s'));
    expect(text, contains('Escapou'));
    expect(text, contains('EscapeMatch'));
    expect(text, contains('%%EOF'));
  });
}
