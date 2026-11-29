import 'package:flutter_test/flutter_test.dart';
import 'package:dominio/dominio.dart';
import 'package:scapematch/core/sharing/site_links.dart';
import 'package:scapematch/features/scape_points/domain/scape_wallet.dart';

void main() {
  test('o convite B2B usa o percentual da config', () {
    const rules = PublicRewardRules(b2bBps: 500);
    expect(
      venueB2bPassCodeInvite(rules),
      'Passe este código a outras casas e ganhe 5% da receita delas na EscapeMatch.',
    );
    const other = PublicRewardRules(b2bBps: 700);
    expect(venueB2bPassCodeInvite(other), contains('7%'));
    expect(venueB2bPassCodeInvite(other), isNot(contains('5%')));
  });

  test('o destaque do cadastro de casa usa o percentual da config e não inventa desconto de comissão', () {
    const rules = PublicRewardRules(b2bBps: 500);
    final text = venueReferralSignupHighlight(rules);
    expect(text, contains('5%'));
    expect(text.toLowerCase(), contains('casa parceira'));
    // A comissão da indicada não cai de 25% para 20% no backend nem
    // na config; o texto não pode prometer isso.
    expect(text, isNot(contains('20%')));
    expect(text, isNot(contains('25%')));
  });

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

  test('o texto de compartilhar traz o código, o percentual e o link', () {
    const rules = PublicRewardRules(b2bBps: 500);
    final text = venueReferralShareText(
      'ABCD12EF',
      rules,
      page: Uri.parse('https://parceiro.escapematch.com.br/'),
    );
    expect(text, contains('ABCD12EF'));
    expect(text, contains('5%'));
    expect(text, contains('indicacao=ABCD12EF'));
  });
}
