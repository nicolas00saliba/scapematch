import 'package:flutter_test/flutter_test.dart';
import 'package:scapematch/core/sharing/external_url_launch.dart';
import 'package:scapematch/core/sharing/safe_external_url.dart';

void main() {
  group('isSafeExternalWebUrl', () {
    test('aceita http e https com host', () {
      expect(
        isSafeExternalWebUrl(Uri.parse('http://casa.example/sala')),
        isTrue,
      );
      expect(
        isSafeExternalWebUrl(Uri.parse('https://casa.example/sala?a=1')),
        isTrue,
      );
      expect(
        isSafeExternalWebUrl(Uri.parse('HTTPS://Casa.Example/sala')),
        isTrue,
      );
    });

    test('recusa javascript, intent, file e data', () {
      expect(isSafeExternalWebUrl(Uri.parse('javascript:alert(1)')), isFalse);
      expect(
        isSafeExternalWebUrl(
          Uri.parse('javascript://casa.example/%0Aalert(1)'),
        ),
        isFalse,
      );
      expect(
        isSafeExternalWebUrl(
          Uri.parse('intent://casa.example/#Intent;scheme=https;end'),
        ),
        isFalse,
      );
      expect(
        isSafeExternalWebUrl(Uri.parse('intent:#Intent;scheme=https;end')),
        isFalse,
      );
      expect(isSafeExternalWebUrl(Uri.parse('file:///etc/passwd')), isFalse);
      expect(
        isSafeExternalWebUrl(Uri.parse('file://localhost/etc/passwd')),
        isFalse,
      );
      expect(isSafeExternalWebUrl(Uri.parse('data:text/html,oi')), isFalse);
      expect(
        isSafeExternalWebUrl(
          Uri(scheme: 'data', host: 'casa.example', path: '/plain'),
        ),
        isFalse,
      );
    });

    test('recusa http e https sem host', () {
      expect(isSafeExternalWebUrl(Uri.parse('https://')), isFalse);
      expect(isSafeExternalWebUrl(Uri.parse('http://')), isFalse);
      expect(isSafeExternalWebUrl(Uri.parse('http:///so-caminho')), isFalse);
      expect(isSafeExternalWebUrl(Uri.parse('/relativo')), isFalse);
    });
  });

  test('o launch ignora esquema fora de http(s) sem estourar', () async {
    expect(
      await launchExternalUrl(Uri.parse('javascript://casa.example/x')),
      isFalse,
    );
    expect(
      await launchExternalUrl(Uri.parse('intent://casa.example/x')),
      isFalse,
    );
    expect(
      await launchExternalUrl(Uri.parse('file://localhost/etc/passwd')),
      isFalse,
    );
    expect(await launchExternalUrl(Uri.parse('data:text/html,oi')), isFalse);
    expect(await launchExternalUrl(Uri.parse('https://')), isFalse);
    expect(
      await launchPagbankConnect(Uri.parse('javascript:alert(1)')),
      isFalse,
    );
  });
}
