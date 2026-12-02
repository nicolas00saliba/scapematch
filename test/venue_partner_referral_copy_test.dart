import 'package:flutter_test/flutter_test.dart';
import 'package:dominio/dominio.dart';
import 'package:scapematch/core/sharing/site_links.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';

void main() {
  test(
    'o convite B2B usa o percentual da config e sai da comissão da EscapeMatch',
    () {
      const rules = PublicRewardRules(b2bBps: 500);
      expect(
        venueB2bPassCodeInvite(rules),
        'Passe este código a outras casas e ganhe 5% da receita delas. '
        'Esse crédito sai da comissão da EscapeMatch, não do líquido da casa indicada.',
      );
      const other = PublicRewardRules(b2bBps: 700);
      expect(venueB2bPassCodeInvite(other), contains('7%'));
      expect(venueB2bPassCodeInvite(other), isNot(contains('5%')));
      expect(
        venueB2bPassCodeInvite(other),
        contains('comissão da EscapeMatch'),
      );
    },
  );

  test(
    'o destaque do cadastro de casa usa o desconto de comissão da config',
    () {
      const rules = PublicRewardRules(referredVenueCommissionDiscountBps: 500);
      final text = venueReferralSignupHighlight(rules);
      expect(text, contains('comissão 5 pontos menor'));
      expect(text.toLowerCase(), contains('casa parceira'));
      const other = PublicRewardRules(referredVenueCommissionDiscountBps: 700);
      expect(venueReferralSignupHighlight(other), contains('7 pontos menor'));
      expect(venueReferralSignupHighlight(other), isNot(contains('5 pontos')));
    },
  );

  test('o link do cadastro leva o código e o formulário lê de volta', () {
    final uri = partnerReferralSignupUri(
      'abcd12ef',
      page: Uri.parse('https://parceiro.escapematch.com.br/'),
    );
    expect(uri.queryParameters['indicacao'], 'ABCD12EF');
    expect(uri.toString(), startsWith('https://parceiro.escapematch.com.br/'));
    expect(referralCodeFromUri(uri), 'ABCD12EF');
    expect(
      referralCodeFromUri(
        Uri.parse('https://parceiro.escapematch.com.br/?indicacao=ZZZZYYYY'),
      ),
      'ZZZZYYYY',
    );
    expect(
      referralCodeFromUri(
        Uri.parse('https://parceiro.escapematch.com.br/?codigo=ABCD1234'),
      ),
      'ABCD1234',
    );
    expect(
      referralCodeFromUri(
        Uri.parse('https://parceiro.escapematch.com.br/?indicacao=curto'),
      ),
      isNull,
    );
    expect(
      referralCodeFromUri(
        Uri.parse(
          'https://parceiro.escapematch.com.br/?indicacao=convite-teste',
        ),
      ),
      isNull,
    );
    expect(
      referralCodeFromUri(Uri.parse('https://parceiro.escapematch.com.br/')),
      isNull,
    );
  });

  test('o texto de compartilhar traz o código, o benefício e o link', () {
    const rules = PublicRewardRules(referredVenueCommissionDiscountBps: 500);
    final text = venueReferralShareText(
      'ABCD12EF',
      rules,
      page: Uri.parse('https://parceiro.escapematch.com.br/'),
    );
    expect(text, contains('ABCD12EF'));
    expect(text, contains('comissão 5 pontos menor'));
    expect(text, contains('indicacao=ABCD12EF'));
  });
}
